%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_tool_lifecycle).

-moduledoc false.

-export([new/3, enter/2, finish/3, close/2, dispatch/3, down/2, request_options/3, new_records/0]).
-export([
    cursor/3,
    cursor_call/3,
    attach_worker/3,
    has_workers/1,
    cancelled_owners/1,
    owner_down_scopes/2,
    request_scopes/2,
    cancelled_scopes/1
]).
-export([validate/2, audio_operation/3]).

-export_type([handle/0, records/0]).

-doc "Client-bound tool registration. Only the matching helper may admit or close it.".
-opaque handle() :: #{client := openai:client(), ref := reference(), kind := atom()}.

-type entry() :: #{
    data := map(),
    kind := atom(),
    closed := boolean(),
    active :=
        undefined
        | #{
            token := reference(),
            owner := pid(),
            monitor := reference(),
            cursor => map(),
            generation => non_neg_integer(),
            stepping => boolean(),
            cancelled => boolean(),
            orphaned => boolean(),
            workers => #{reference() => pid()}
        }
}.

-doc "Tool registrations and outstanding operations owned by the client context.".
-type records() :: #{
    entries := #{reference() => entry()}, monitors := #{reference() => reference()}
}.

-type failure() :: {error, openai:error()}.

-doc "Initialize the per-client table of tool handles and active operations.".
-spec new_records() -> #{entries := #{}, monitors := #{}}.
new_records() ->
    #{entries => #{}, monitors => #{}}.

-doc "Register a handle with its client context and retain the borrowed definition.".
-spec new(openai:client(), atom(), map()) -> {ok, handle()} | failure().
new(Client, Kind, Data) when is_atom(Kind), is_map(Data) ->
    case call(Client, {new, Kind, Data}) of
        {ok, Ref} -> {ok, #{client => Client, ref => Ref, kind => Kind}};
        Error -> Error
    end;
new(_, _, _) ->
    failure(invalid_argument).

-doc "Check the expected kind before reserving an idle handle for the caller.".
-spec enter(handle(), atom()) -> {ok, reference(), map()} | failure().
enter(#{client := Client, ref := Ref, kind := Kind}, Kind) when is_reference(Ref), is_atom(Kind) ->
    call(Client, {enter, Ref, Kind});
enter(_, _) ->
    failure(invalid_argument).

-doc "Release the matching admission and finish any draining close.".
-spec finish(handle(), reference(), map()) -> ok | failure().
finish(#{client := Client, ref := Ref}, Token, Data) when is_reference(Ref), is_reference(Token) ->
    call(Client, {finish, Ref, Token, Data});
finish(_, _, _) ->
    failure(invalid_argument).

%% Cursor state and workers live in the existing context record. These internal
%% messages contain values only; the coordinator never executes a user callback.
-doc "Attach owner-bound pull state to the active admission.".
-spec cursor(handle(), reference(), map()) -> term().
cursor(Handle, Token, State) ->
    cursor_call(Handle, Token, {start, State}).

-doc "Send a cursor operation using its admission token.".
-spec cursor_call(handle(), reference(), term()) -> term().
cursor_call(#{client := Client, ref := Ref, kind := responses_runner}, Token, Action) when
    is_reference(Token)
->
    call(Client, {cursor, Ref, Token, Action});
cursor_call(_, _, _) ->
    failure(invalid_argument).

-doc "Monitor a worker under the current operation's lifetime.".
-spec attach_worker(handle(), reference(), pid()) -> term().
attach_worker(Handle, Token, Worker) ->
    cursor_call(Handle, Token, {worker, Worker}).

-doc "Check handle kind and prevent new work while active operations drain.".
-spec close(handle(), atom()) -> {ok, #{status := closed | draining}} | failure().
close(#{client := Client, ref := Ref, kind := Kind}, Kind) when is_reference(Ref), is_atom(Kind) ->
    call(Client, {close, Ref, Kind});
close(_, _) ->
    failure(invalid_argument).

-doc "Reject a mismatched or malformed handle before accessing its context.".
-spec validate(handle(), atom()) -> ok | failure().
validate(#{client := Client, ref := Ref, kind := Kind}, Kind) when
    is_reference(Ref), is_atom(Kind)
->
    call(Client, {validate, Ref, Kind});
validate(_, _) ->
    failure(invalid_argument).

%% Audio workers use the same context records and monitor index as runners.
%% The expected kind comes from the public helper, never from an untrusted handle.
-doc "Check the active audio operation and its worker before further input.".
-spec audio_operation(handle(), audio_input | audio_player, term()) -> term().
audio_operation(#{client := Client, ref := Ref, kind := Kind}, Kind, Action) when
    Kind =:= audio_input; Kind =:= audio_player
->
    call(Client, {audio, Ref, Kind, Action});
audio_operation(_, _, _) ->
    failure(invalid_argument).

%% Forward a tool lifecycle operation to the shared client context.
-spec call(openai:client(), term()) -> term().
call(Client, Request) ->
    case openai_client:http_target(Client) of
        {ok, Coordinator, Context, _} ->
            try
                gen_server:call(Coordinator, {tool_lifecycle, Context, Request}, infinity)
            catch
                exit:_ -> failure(closed)
            end;
        Error ->
            Error
    end.

%% Closed entries are removed. A well-shaped absent handle is stale/closed;
%% retaining a tombstone is unnecessary because it can never admit work.
-doc "Serialize handle admission, close and worker changes in the client.".
-spec dispatch(term(), pid(), records()) -> {term(), records()}.
dispatch({new, Kind, Data}, _, #{entries := Entries} = Records) when is_atom(Kind), is_map(Data) ->
    Ref = make_ref(),
    {{ok, Ref}, Records#{
        entries := Entries#{
            Ref => #{data => Data, kind => Kind, closed => false, active => undefined}
        }
    }};
dispatch({enter, Ref, Kind}, Owner, #{entries := Entries, monitors := Monitors} = Records) ->
    case maps:find(Ref, Entries) of
        error ->
            {failure(closed), Records};
        {ok, #{kind := Kind, closed := true}} ->
            {failure(closed), Records};
        {ok, #{kind := Kind, active := Active}} when Active =/= undefined ->
            {failure(busy), Records};
        {ok, #{kind := Kind, data := Data} = Entry} ->
            Token = make_ref(),
            Monitor = monitor(process, Owner),
            Active = #{token => Token, owner => Owner, monitor => Monitor},
            {{ok, Token, Data}, Records#{
                entries := Entries#{Ref := Entry#{active := Active}},
                monitors := Monitors#{Monitor => Ref}
            }};
        _ ->
            {failure(invalid_argument), Records}
    end;
dispatch({validate, Ref, Kind}, _, #{entries := Entries} = Records) ->
    case maps:find(Ref, Entries) of
        {ok, #{kind := Kind, closed := false}} -> {ok, Records};
        {ok, #{kind := Kind}} -> {failure(closed), Records};
        error -> {failure(closed), Records};
        _ -> {failure(invalid_argument), Records}
    end;
dispatch(
    {finish, Ref, Token, Data}, Owner, #{entries := Entries, monitors := Monitors} = Records
) when is_map(Data) ->
    case maps:find(Ref, Entries) of
        {ok, #{active := #{token := Token, owner := Owner, monitor := Monitor}} = Entry} ->
            Workers = maps:get(workers, maps:get(active, Entry), #{}),
            case lists:any(fun is_process_alive/1, maps:values(Workers)) of
                true ->
                    {failure(busy), Records};
                false ->
                    demonitor(Monitor, [flush]),
                    lists:foreach(
                        fun(WorkerMonitor) ->
                            demonitor(WorkerMonitor, [flush])
                        end,
                        maps:keys(Workers)
                    ),
                    Kept =
                        case maps:get(closed, Entry) of
                            true -> maps:remove(Ref, Entries);
                            false -> Entries#{Ref := Entry#{active := undefined, data := Data}}
                        end,
                    {ok, Records#{
                        entries := Kept,
                        monitors := maps:without([Monitor | maps:keys(Workers)], Monitors)
                    }}
            end;
        _ ->
            {failure(invalid_argument), Records}
    end;
dispatch({close, Ref, Kind}, _, #{entries := Entries} = Records) ->
    case maps:find(Ref, Entries) of
        error ->
            {{ok, #{status => closed}}, Records};
        {ok, #{kind := Kind, active := undefined}} ->
            {{ok, #{status => closed}}, Records#{entries := maps:remove(Ref, Entries)}};
        {ok, #{kind := Kind} = Entry} ->
            {{ok, #{status => draining}}, Records#{
                entries := Entries#{Ref := Entry#{closed := true}}
            }};
        _ ->
            {failure(invalid_argument), Records}
    end;
dispatch(
    {audio, Ref, Kind, Action}, Owner, #{entries := Entries, monitors := Monitors} = Records
) when
    Kind =:= audio_input; Kind =:= audio_player
->
    case maps:find(Ref, Entries) of
        {ok, #{kind := Kind, active := Active} = Entry} when is_map(Active) ->
            case Action of
                cancel ->
                    {ok, Records#{
                        entries := Entries#{Ref := Entry#{active := Active#{cancelled => true}}}
                    }};
                {check, Token} when Token =:= map_get(token, Active) ->
                    {{ok, maps:get(cancelled, Active, false)}, Records};
                {worker, Token, Worker} when
                    Token =:= map_get(token, Active),
                    Owner =:= map_get(owner, Active),
                    is_pid(Worker),
                    node(Worker) =:= node()
                ->
                    Monitor = monitor(process, Worker),
                    Workers = maps:get(workers, Active, #{}),
                    {ok, Records#{
                        entries := Entries#{
                            Ref := Entry#{active := Active#{workers => Workers#{Monitor => Worker}}}
                        },
                        monitors := Monitors#{Monitor => Ref}
                    }};
                _ ->
                    {failure(invalid_argument), Records}
            end;
        {ok, #{kind := Kind, active := undefined}} when Action =:= cancel -> {ok, Records};
        {ok, #{kind := Kind}} ->
            {failure(closed), Records};
        error ->
            {failure(closed), Records};
        _ ->
            {failure(invalid_argument), Records}
    end;
dispatch({cursor, Ref, Token, Action}, Owner, #{entries := Entries} = Records) ->
    case maps:find(Ref, Entries) of
        {ok, #{kind := responses_runner, active := #{token := Token} = Active} = Entry} ->
            case
                maps:get(owner, Active) =:= Owner orelse Action =:= cancel orelse Action =:= check
            of
                true ->
                    cursor_action(Action, #{ref => Ref, owner => Owner, entry => Entry}, Records);
                false ->
                    {failure(not_owner), Records}
            end;
        _ ->
            {failure(invalid_argument), Records}
    end;
dispatch(_, _, Records) ->
    {failure(invalid_argument), Records}.

%% Apply a cursor command only to the current operation.
-spec cursor_action(term(), #{ref := reference(), entry := entry(), atom() => term()}, records()) ->
    {ok | {ok, term()} | failure(), records()}.
cursor_action({start, State}, Identity, Records) when is_map(State) ->
    #{entry := #{active := Active}} = Identity,
    case maps:is_key(cursor, Active) of
        true ->
            {failure(busy), Records};
        false ->
            cursor_reply(
                ok,
                Active#{
                    cursor => State,
                    generation => 0,
                    stepping => false,
                    cancelled => false,
                    workers => #{}
                },
                Identity,
                Records
            )
    end;
cursor_action(
    {worker, Worker},
    #{ref := Ref, entry := #{active := Active}} = Identity,
    #{monitors := Monitors} = Records
) when is_pid(Worker), node(Worker) =:= node() ->
    case maps:get(cancelled, Active, false) of
        true ->
            {failure(cancelled), Records};
        false ->
            Monitor = monitor(process, Worker),
            Workers = maps:get(workers, Active, #{}),
            cursor_reply(ok, Active#{workers => Workers#{Monitor => Worker}}, Identity, Records#{
                monitors := Monitors#{Monitor => Ref}
            })
    end;
cursor_action(cancel, #{entry := #{active := Active}} = Identity, Records) ->
    cursor_reply(ok, Active#{cancelled => true}, Identity, Records);
cursor_action(check, #{entry := #{active := Active}}, Records) ->
    {{ok, maps:get(cancelled, Active, false)}, Records};
cursor_action(
    {take, Generation},
    #{
        entry := #{
            active := #{generation := Generation, cursor := State, stepping := false} = Active
        }
    } = Identity,
    Records
) ->
    cursor_reply({ok, State}, Active#{stepping := true}, Identity, Records);
cursor_action(
    {store, Generation, State},
    #{entry := #{active := #{generation := Generation, stepping := true} = Active}} = Identity,
    Records
) when is_map(State) ->
    cursor_reply(
        {ok, Generation + 1},
        Active#{cursor := State, generation := Generation + 1, stepping := false},
        Identity,
        Records
    );
cursor_action(
    {peek, Generation},
    #{entry := #{active := #{generation := Generation, cursor := State, stepping := false}}},
    Records
) ->
    {{ok, State}, Records};
cursor_action(
    {edit, Generation, Patch},
    #{
        entry := #{
            active := #{generation := Generation, cursor := State, stepping := false} = Active
        }
    } = Identity,
    Records
) when is_map(Patch) ->
    case maps:without([supplied, user_text], Patch) =:= #{} of
        true -> cursor_reply(ok, Active#{cursor := maps:merge(State, Patch)}, Identity, Records);
        false -> {failure(invalid_argument), Records}
    end;
cursor_action(_, _, Records) ->
    {failure(invalid_argument), Records}.

%% Store the next cursor generation and return its reply.
-spec cursor_reply(
    ok | {ok, term()}, map(), #{ref := reference(), entry := entry(), atom() => term()}, records()
) -> {ok | {ok, term()}, records()}.
cursor_reply(Reply, Active, #{ref := Ref, entry := Entry}, #{entries := Entries} = Records) ->
    {Reply, Records#{entries := Entries#{Ref := Entry#{active := Active}}}}.

-doc "Reconcile handle records when a monitored owner or worker exits.".
-spec down(reference(), records()) -> records().
down(Monitor, #{entries := Entries, monitors := Monitors} = Records) ->
    case maps:take(Monitor, Monitors) of
        error ->
            Records;
        {Ref, Remaining} ->
            case maps:find(Ref, Entries) of
                {ok, #{active := #{monitor := Monitor} = Active} = Entry} ->
                    Workers = maps:get(workers, Active, #{}),
                    case map_size(Workers) of
                        0 ->
                            Records#{entries := maps:remove(Ref, Entries), monitors := Remaining};
                        _ ->
                            Records#{
                                entries := Entries#{
                                    Ref := Entry#{
                                        closed := true,
                                        active := Active#{orphaned => true, cancelled => true}
                                    }
                                },
                                monitors := Remaining
                            }
                    end;
                {ok, #{active := Active} = Entry} when is_map(Active) ->
                    Workers = maps:remove(Monitor, maps:get(workers, Active, #{})),
                    case map_size(Workers) =:= 0 andalso maps:get(orphaned, Active, false) of
                        true ->
                            Records#{entries := maps:remove(Ref, Entries), monitors := Remaining};
                        false ->
                            Records#{
                                entries := Entries#{
                                    Ref := Entry#{active := Active#{workers => Workers}}
                                },
                                monitors := Remaining
                            }
                    end;
                _ ->
                    Records#{monitors := Remaining}
            end
    end.

-doc "Check whether a draining operation still has attached workers.".
-spec has_workers(records()) -> boolean().
has_workers(#{entries := Entries}) ->
    lists:any(
        fun
            (#{active := Active}) when is_map(Active) ->
                map_size(maps:get(workers, Active, #{})) > 0;
            (_) ->
                false
        end,
        maps:values(Entries)
    ).

-doc "Collect operation owners whose work must be cancelled.".
-spec cancelled_owners(records()) -> [pid()].
cancelled_owners(#{entries := Entries}) ->
    lists:append([
        case
            maps:get(cancelled, Active, false) andalso
                (maps:get(stepping, Active, false) orelse maps:get(orphaned, Active, false))
        of
            true -> [maps:get(owner, Active) | maps:values(maps:get(workers, Active, #{}))];
            false -> []
        end
     || #{active := Active} <- maps:values(Entries), is_map(Active)
    ]).

-doc "Associate outstanding requests with the selected tool operation.".
-spec request_scopes(pid(), records()) -> [reference()].
request_scopes(Owner, #{entries := Entries}) ->
    [
        maps:get(token, Active)
     || #{active := Active} <- maps:values(Entries),
        is_map(Active),
        maps:get(stepping, Active, false) orelse maps:get(orphaned, Active, false),
        maps:get(owner, Active) =:= Owner orelse
            lists:member(Owner, maps:values(maps:get(workers, Active, #{})))
    ].

-doc "Collect request scopes affected by cancellation.".
-spec cancelled_scopes(records()) -> [reference()].
cancelled_scopes(#{entries := Entries}) ->
    [
        maps:get(token, Active)
     || #{active := Active} <- maps:values(Entries),
        is_map(Active),
        maps:get(cancelled, Active, false),
        maps:get(stepping, Active, false) orelse maps:get(orphaned, Active, false)
    ].

-doc "Find scoped requests belonging to a terminated owner.".
-spec owner_down_scopes(reference(), records()) -> [reference()].
owner_down_scopes(Monitor, #{entries := Entries, monitors := Monitors}) ->
    case maps:find(Monitor, Monitors) of
        {ok, Ref} ->
            case maps:find(Ref, Entries) of
                {ok, #{active := #{monitor := Monitor, token := Token}}} ->
                    [Token];
                _ ->
                    []
            end;
        error ->
            []
    end.

%% Construct a lifecycle failure without private handle data.
-spec failure(invalid_argument | busy | closed | not_owner | cancelled) -> failure().
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Tool handle is unavailable for this operation">>}}.

%% Rotate only between logical steps, never between HTTP retries. Existing
%% ordered header merging decides whether an effective key exists at all.
-doc "Attach the current operation scope to request options for cancellation.".
-spec request_options(openai:client(), openai_request:resource_options(), non_neg_integer()) ->
    {ok, openai_request:resource_options()} | failure().
request_options(_, Options, 0) ->
    {ok, Options};
request_options(Client, Options, _) ->
    case openai_client:config(Client) of
        {ok, Config} ->
            Extra =
                case maps:get(extra_headers, Options, null) of
                    null -> [];
                    undefined -> [];
                    Values -> Values
                end,
            case openai_request:merge_headers([maps:get(default_headers, Config, []), Extra]) of
                {ok, Headers} ->
                    case proplists:is_defined(<<"idempotency-key">>, Headers) of
                        false ->
                            {ok, Options};
                        true ->
                            Key =
                                <<"stainless-erlang-retry-",
                                    (binary:encode_hex(crypto:strong_rand_bytes(16), lowercase))/binary>>,
                            Clean = [
                                {Name, Value}
                             || {Name, Value} <- Extra,
                                string:lowercase(Name) =/= <<"idempotency-key">>
                            ],
                            {ok, Options#{extra_headers => Clean ++ [{<<"Idempotency-Key">>, Key}]}}
                    end;
                _ ->
                    failure(invalid_argument)
            end;
        Error ->
            Error
    end.
