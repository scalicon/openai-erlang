%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_auth_cache).

-moduledoc "Internal context-owned auth views, single-flight jobs and monitored waiters.".

-export([
    new/0,
    get/4,
    result/3,
    selected/3,
    publish/2,
    down/2,
    timeout/3,
    settle/2,
    invalidate/3,
    close/1,
    active/1,
    permits/3,
    owns/3
]).

-export_type([cache/0]).

%% Waiter identity and total deadline are per caller, never cached credential
%% lifetime. reply_to is monitored; request_ref may be undefined for standalone auth.
-type auth_wait() :: #{
    view := reference(),
    target := {pid(), reference()},
    total_deadline := openai_timeout:deadline(),
    reply_to := gen_server:from(),
    request_ref := reference() | undefined
}.
%% Stale jobs must match all three fields; DOWN remains a separate acknowledgement.
-type job_identity() :: #{view := reference(), pid := pid(), request_ref := reference()}.

-type value() ::
    binary()
    | openai_sigv4:credentials()
    | #{
        google_token := binary(), quota_project := binary() | null, usage_metric => binary() | null
    }.
-type waiter() :: #{
    from := gen_server:from(),
    timer := reference() | undefined,
    request := reference() | undefined
}.
-type job() :: #{
    pid := pid(),
    monitor := reference(),
    ref := reference(),
    down := boolean(),
    abandoned := boolean(),
    owners := [reference()],
    result => {ok, map()} | {error, map()}
}.
-type entry() :: #{
    source := map(),
    source_state => map(),
    target := {pid(), reference()},
    token := value() | null,
    expires := integer() | infinity,
    refresh := integer() | infinity,
    job := job() | undefined,
    waiters := #{reference() => waiter()},
    closing := boolean()
}.
-doc "Refresh jobs and credential views scoped to one client context.".
-type cache() :: #{
    views := #{reference() => entry()},
    monitors := #{reference() => reference()},
    active := #{reference() => true}
}.

-doc "Start with no cached tokens, refresh jobs or waiting callers.".
-spec new() -> #{views := #{}, monitors := #{}, active := #{}}.
new() ->
    #{views => #{}, monitors => #{}, active => #{}}.

-doc "Use a cached token or join a refresh for the same source under the caller's budget.".
-spec get(map(), auth_wait(), cache(), integer()) ->
    {reply, {ok, value()} | {error, openai:error()}, cache()} | {noreply, cache()}.
get(
    Source,
    #{
        view := View,
        target := Target,
        total_deadline := TotalDeadline,
        reply_to := From,
        request_ref := Request
    },
    Cache,
    Now
) ->
    Entry = maps:get(View, maps:get(views, Cache), #{
        source => Source,
        target => Target,
        token => null,
        expires => 0,
        refresh => 0,
        job => undefined,
        waiters => #{},
        closing => false
    }),
    Deadline = google_lock_deadline(Source, Entry, TotalDeadline, Now),
    case {Deadline =< Now, fresh(Entry, Now), maps:get(closing, Entry)} of
        {true, _, _} ->
            {reply, failure(timeout), Cache};
        {_, _, true} ->
            {reply, failure(closed), Cache};
        {false, true, false} ->
            {reply, {ok, maps:get(token, Entry)}, Cache};
        _ ->
            M = monitor(process, element(1, From)),
            Timer =
                case Deadline of
                    infinity -> undefined;
                    _ -> erlang:send_after(max(0, Deadline - Now), self(), {auth_timeout, View, M})
                end,
            Waiters = (maps:get(waiters, Entry))#{
                M => #{from => From, timer => Timer, request => Request}
            },
            %% A refresh uses the initiating request's phases and retry deadline.
            %% Never reuse those from the request which populated the cache.
            Current =
                case Source of
                    #{kind := x509} -> Entry#{source := Source};
                    _ -> Entry
                end,
            New = ensure_job(View, Current#{waiters := Waiters}),
            {noreply, store(View, New, Cache)}
    end.

%% Native Vertex uses pool timeout for its credential lock, not an HTTP queue.
%% The lock holder's own I/O is governed by its connect/read/total budgets.
-spec google_lock_deadline(map(), entry(), openai_timeout:deadline(), integer()) ->
    openai_timeout:deadline().
google_lock_deadline(
    #{provider_definition := #{name := vertex}, timeout := Phases},
    #{job := Job},
    Deadline,
    Now
) when is_map(Job) ->
    case maps:get(pool, Phases) of
        null -> Deadline;
        MS -> min(Deadline, Now + MS)
    end;
google_lock_deadline(#{kind := native_google, timeout := Phases}, Entry, Deadline, Now) ->
    google_lock_deadline(
        #{provider_definition => #{name => vertex}, timeout => Phases}, Entry, Deadline, Now
    );
google_lock_deadline(_, _, Deadline, _) ->
    Deadline.

%% Check the token against the refresh window.
-spec fresh(entry(), integer()) -> boolean().
fresh(#{token := Token, expires := Expires, refresh := Refresh}, Now) ->
    Token =/= null andalso Expires > Now andalso Refresh > Now.

%% Start at most one refresh job for a source.
-spec ensure_job(reference(), entry()) -> entry().
ensure_job(View, #{job := undefined, closing := false} = Entry) ->
    Parent = self(),
    Source =
        case maps:find(source_state, Entry) of
            error -> maps:get(source, Entry);
            {ok, State} -> (maps:get(source, Entry))#{native_state => State}
        end,
    Target = maps:get(target, Entry),
    Ref = make_ref(),
    {Pid, M} = spawn_opt(
        fun() ->
            Result =
                try
                    openai_auth_exchange:refresh(
                        Source#{source_sink => {Parent, View, Ref}}, Target, View
                    )
                catch
                    _:_ -> failure(credential_provider_failed)
                end,
            Parent ! {auth_result, View, self(), Ref, Result}
        end,
        [link, monitor]
    ),
    Entry#{
        job := #{
            pid => Pid,
            monitor => M,
            ref => Ref,
            down => false,
            abandoned => false,
            owners => owners(Entry)
        }
    };
ensure_job(_, #{job := Job} = Entry) when is_map(Job) ->
    Entry#{job := Job#{owners := lists:usort(maps:get(owners, Job) ++ owners(Entry))}};
ensure_job(_, Entry) ->
    Entry.

%% Collect request references from waiters sharing the refresh.
-spec owners(entry()) -> [reference()].
owners(Entry) ->
    [R || #{request := R} <- maps:values(maps:get(waiters, Entry)), is_reference(R)].

-doc "Verify that the sender owns the refresh before accepting its result.".
-spec owns(reference(), reference(), cache()) -> boolean().
owns(View, Request, Cache) ->
    case maps:find(View, maps:get(views, Cache)) of
        {ok, E} ->
            lists:member(Request, owners(E)) orelse
                case maps:get(job, E) of
                    #{abandoned := true, owners := Owners} -> lists:member(Request, Owners);
                    _ -> false
                end;
        error ->
            false
    end.

-doc "Record the provider result for the matching refresh job.".
-spec result(job_identity(), {ok, map()} | {error, map()}, cache()) ->
    cache().
result(#{view := View, pid := Pid, request_ref := Ref}, Result, Cache) ->
    case maps:find(View, maps:get(views, Cache)) of
        {ok, #{job := #{pid := Pid, ref := Ref, abandoned := false} = Job} = E} ->
            store(View, E#{job := Job#{result => Result}}, Cache);
        _ ->
            Cache
    end.

%% Selection is state only, never a resource cleanup acknowledgement.
-doc "Make a completed refresh visible to its waiting callers.".
-spec publish({pid(), reference(), reference()} | undefined, map()) -> ok.
publish({Parent, View, Ref}, Selected) ->
    Parent ! {auth_source_selected, View, self(), Ref, Selected},
    ok;
publish(undefined, _) ->
    ok.

-doc "Check whether a waiter still selects this credential source.".
-spec selected(job_identity(), map(), cache()) -> cache().
selected(#{view := View, pid := Pid, request_ref := Ref}, Selected, Cache) ->
    case maps:find(View, maps:get(views, Cache)) of
        {ok,
            #{closing := false, job := #{pid := Pid, ref := Ref, down := false, abandoned := false}} =
                E} ->
            store(View, E#{source_state => Selected}, Cache);
        _ ->
            Cache
    end.

-doc "Remove a monitored caller or settle a terminated refresh job.".
-spec down(reference(), cache()) -> cache().
down(M, Cache) ->
    case maps:find(M, maps:get(monitors, Cache)) of
        error ->
            Cache;
        {ok, View} ->
            E = maps:get(View, maps:get(views, Cache)),
            Waiters = maps:get(waiters, E),
            E1 =
                case maps:take(M, Waiters) of
                    {W, Remaining} ->
                        cancel_timer(maps:get(timer, W)),
                        E#{waiters := Remaining};
                    error ->
                        E
                end,
            New =
                case maps:get(job, E1) of
                    #{monitor := M} = Job -> E1#{job := Job#{down := true}};
                    _ -> abandon_empty(E1)
                end,
            store(View, New, Cache)
    end.

-doc "Expire only the waiter identified by this timer.".
-spec timeout(reference(), reference(), cache()) -> cache().
timeout(View, M, Cache) ->
    case maps:find(View, maps:get(views, Cache)) of
        {ok, #{waiters := Waiters} = E} ->
            case maps:take(M, Waiters) of
                {W, Remaining} ->
                    finish_waiter(M, W, failure(timeout)),
                    store(View, abandon_empty(E#{waiters := Remaining}), Cache);
                error ->
                    Cache
            end;
        error ->
            Cache
    end.

%% Cancel refresh work that has lost its last consumer.
-spec abandon_empty(entry()) -> entry().
abandon_empty(#{waiters := Waiters, job := #{pid := Pid, abandoned := false} = Job} = E) when
    map_size(Waiters) =:= 0
->
    exit(Pid, kill),
    E#{job := Job#{abandoned := true}};
abandon_empty(E) ->
    E.

%% Job DOWN alone is insufficient: its owned HTTP resources must finish cleanup.
%% Inspect only active views, never every retained idle copy on each Gun DOWN.
-doc "Reconcile pending results and process termination before replying.".
-spec settle(cache(), [reference()]) -> cache().
settle(Cache, ActiveIO) ->
    lists:foldl(
        fun(View, Acc) ->
            E = maps:get(View, maps:get(views, Acc)),
            case maps:get(job, E) of
                #{down := true} = Job ->
                    case lists:member(View, ActiveIO) of
                        true ->
                            Acc;
                        false ->
                            case complete_job(View, Job, E) of
                                false -> erase_view(View, Acc);
                                {true, New} -> store(View, New, Acc)
                            end
                    end;
                _ ->
                    Acc
            end
        end,
        Cache,
        maps:keys(maps:get(active, Cache))
    ).

%% Update the cache and reply to callers sharing this refresh.
-spec complete_job(reference(), job(), entry()) -> false | {true, entry()}.
complete_job(_, _, #{closing := true}) ->
    false;
complete_job(View, #{abandoned := true}, E) ->
    Empty = E#{job := undefined},
    case map_size(maps:get(waiters, E)) of
        0 -> {true, Empty};
        _ -> {true, ensure_job(View, Empty)}
    end;
complete_job(_, Job, E) ->
    {New, Reply} =
        case maps:get(result, Job, failure(credential_provider_failed)) of
            {ok, #{token := Token, expires := Expires, refresh := Refresh} = Data} ->
                %% Native before_request flows may use their freshly acquired
                %% credential; workload get_token rechecks expiry after refresh.
                Stored = E#{token := Token, expires := Expires, refresh := Refresh},
                Selected =
                    case maps:find(source_state, Data) of
                        {ok, State} -> Stored#{source_state => State};
                        error -> Stored
                    end,
                TokenReply =
                    case usable_after_refresh(E, Expires) of
                        true -> {ok, Token};
                        false -> failure(credential_provider_failed)
                    end,
                {Selected, TokenReply};
            {error, _} = Error ->
                advisory_failure(E, Error)
        end,
    maps:foreach(
        fun(M, W) ->
            SafeReply =
                case Reply of
                    {error, Fault} -> {error, maps:remove(auth_transient, Fault)};
                    _ -> Reply
                end,
            finish_waiter(M, W, SafeReply)
        end,
        maps:get(waiters, E)
    ),
    {true, New#{job := undefined, waiters := #{}}}.

%% Check whether a token can still be used after the refresh attempt.
-spec usable_after_refresh(entry(), integer() | infinity) -> boolean().
usable_after_refresh(#{source := #{identity := _}}, Expires) ->
    Expires > erlang:monotonic_time(millisecond);
usable_after_refresh(_, _) ->
    true.

%% Retain usable credentials on an advisory refresh failure.
-spec advisory_failure(entry(), {error, openai:error()}) ->
    {entry(), {error, openai:error()} | {ok, value()}}.
advisory_failure(
    #{source := #{kind := x509}, token := Token, expires := Expires} = E,
    {error, #{auth_transient := true}} = Error
) ->
    Now = erlang:monotonic_time(millisecond),
    case Token =/= null andalso Expires > Now of
        true -> {E#{refresh := Now + 500}, {ok, Token}};
        false -> {E, Error}
    end;
advisory_failure(
    #{source_state := #{type := Type}, token := Token, expires := Expires} = E, Error
) when Type =:= aws_env; Type =:= aws_remote ->
    case
        is_number(Expires) andalso Token =/= null andalso
            Expires - erlang:monotonic_time(millisecond) > 600000
    of
        true -> {E, {ok, Token}};
        false -> {E, Error}
    end;
advisory_failure(E, Error) ->
    {E, Error}.

-doc "Discard credentials only if the failed request used the current view.".
-spec invalidate(reference(), binary() | null, cache()) -> cache().
invalidate(View, Expected, Cache) ->
    case maps:find(View, maps:get(views, Cache)) of
        {ok, #{token := Token} = E} when Expected =:= null; Expected =:= Token ->
            store(View, E#{token := null, expires := 0, refresh := 0}, Cache);
        _ ->
            Cache
    end.

-doc "Stop accepting refreshes and release outstanding waiters.".
-spec close(cache()) -> cache().
close(Cache) ->
    Active = maps:keys(maps:get(active, Cache)),
    lists:foldl(
        fun(View, Acc) ->
            E = maps:get(View, maps:get(views, Acc)),
            maps:foreach(
                fun(M, W) ->
                    finish_waiter(M, W, failure(closed))
                end,
                maps:get(waiters, E)
            ),
            store(View, abandon_empty(E#{closing := true, waiters := #{}, token := null}), Acc)
        end,
        Cache#{views := maps:with(Active, maps:get(views, Cache))},
        Active
    ).

-doc "Report whether refresh work still needs cleanup.".
-spec active(cache()) -> boolean().
active(Cache) ->
    map_size(maps:get(active, Cache)) > 0.

-doc "Check access to the requested authentication operation.".
-spec permits(reference(), pid(), cache()) -> boolean().
permits(View, Pid, Cache) ->
    case maps:find(View, maps:get(views, Cache)) of
        {ok, #{job := #{pid := Pid, abandoned := false, down := false}, closing := false}} -> true;
        _ -> false
    end.

%% Monitor indexing keeps ordinary lifecycle messages independent of idle-view count.
-spec store(reference(), entry(), cache()) -> cache().
store(View, Entry, #{views := Views, monitors := Index, active := Active} = Cache) ->
    Old =
        case maps:find(View, Views) of
            {ok, Previous} -> monitors(Previous);
            error -> []
        end,
    Clean = maps:without(Old, Index),
    NewIndex = lists:foldl(
        fun(M, Acc) ->
            Acc#{M => View}
        end,
        Clean,
        monitors(Entry)
    ),
    NewActive =
        case maps:get(job, Entry) of
            undefined -> maps:remove(View, Active);
            _ -> Active#{View => true}
        end,
    Cache#{views := Views#{View => Entry}, monitors := NewIndex, active := NewActive}.

%% Drop the cached credentials associated with a view.
-spec erase_view(reference(), cache()) -> cache().
erase_view(View, #{views := Views, monitors := Index, active := Active} = Cache) ->
    Entry = maps:get(View, Views),
    Cache#{
        views := maps:remove(View, Views),
        monitors := maps:without(monitors(Entry), Index),
        active := maps:remove(View, Active)
    }.

%% Collect monitor references for cleanup.
-spec monitors(entry()) -> [reference()].
monitors(#{waiters := Waiters, job := Job}) ->
    maps:keys(Waiters) ++
        case Job of
            #{down := false, monitor := M} -> [M];
            _ -> []
        end.

%% Cancel the waiter's timer and monitor before replying.
-spec finish_waiter(reference(), waiter(), {ok, term()} | {error, openai:error()}) -> ok.
finish_waiter(M, #{from := From, timer := Timer}, Reply) ->
    cancel_timer(Timer),
    _ = demonitor(M, [flush]),
    gen_server:reply(From, Reply).

%% Discard a pending timeout when its waiter finishes.
-spec cancel_timer(undefined | reference()) -> ok.
cancel_timer(undefined) ->
    ok;
cancel_timer(Timer) ->
    _ = erlang:cancel_timer(Timer),
    ok.

%% Build an authentication error without provider secrets.
-spec failure(closed | credential_provider_failed | timeout) ->
    {error, #{kind := closed | credential_provider_failed | timeout, message := <<_:248>>}}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Auth operation did not complete">>}}.
