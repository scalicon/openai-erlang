%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_transcript_grouper).

-moduledoc "Live display-segment grouping with serialized callbacks and inactivity timers. Owns no transport, audio device or remote resource.".

-behaviour(gen_server).

-export([new/0, new/1, push/2, close/1, on/3, off/3, once/3]).
-export([
    start_link/1,
    init/1,
    handle_call/3,
    handle_cast/2,
    handle_info/2,
    terminate/2,
    format_status/1
]).

-export_type([grouper/0, options/0, event_name/0, handler/0]).

-doc "Transcript listener with serialized callback dispatch. Close it to release its timers.".
-opaque grouper() :: #{'$openai_transcript_grouper' := reference(), driver := pid()}.

-doc "Timing and acknowledgment settings used to group transcript updates.".
-type options() :: openai_live_transcript_grouping:options().
-doc "Transcript update or segment closure notification.".
-type event_name() :: 'segment.updated' | 'segment.closed'.
-doc "Application callback receiving one transcript update.".
-type handler() :: fun((map()) -> term()).
-type result() :: ok | {error, openai:error()}.

-type server_state() :: #{
    owner := pid(),
    monitor := reference(),
    ref := reference(),
    state := openai_live_transcript_state:state(),
    updates := [map()],
    handlers := map(),
    executor := none | {pid(), reference(), reference(), boolean()},
    timer := none | reference(),
    generation := non_neg_integer()
}.

-doc """
Create one session-local owner-bound grouper with pinned timing defaults, in milliseconds.
Equivalent to `new(#{})`.
""".
-spec new() -> {ok, grouper()} | {error, openai:error()}.
new() -> new(#{}).

-doc "Validate options before starting a temporary supervised timer owner. Call close on disconnect; transport is always borrowed.".
-spec new(options()) -> {ok, grouper()} | {error, openai:error()}.
new(Options) ->
    case openai_live_transcript_state:new(Options, fun clock_ms/0) of
        {ok, State} ->
            Ref = make_ref(),
            try
                supervisor:start_child(openai_sup, #{
                    id => Ref,
                    start => {?MODULE, start_link, [{self(), Ref, State}]},
                    restart => temporary,
                    shutdown => 5000,
                    type => worker,
                    modules => [?MODULE]
                })
            of
                {ok, Driver} -> {ok, handle(Driver, Ref)};
                _ -> failure(application_not_started)
            catch
                exit:_ -> failure(application_not_started)
            end;
        Error ->
            Error
    end.

-doc "Consume one public Live event; duplicates/unrelated events do not reschedule inactivity. Callbacks run outside the state owner, serialized across push, close and timers.".
-spec push(grouper(), map() | openai_response:response()) -> result().
push(Grouper, Event) ->
    case call(Grouper, {push, Event, clock_ms()}) of
        ok -> dispatch(Grouper);
        Error -> Error
    end.

-doc "Finalize exactly once and cancel timers. Running callbacks drain in order, including reentrant close; no transport operation. Repeated close is harmless.".
-spec close(grouper()) -> result().
close(Grouper) ->
    case call(Grouper, {close, clock_ms()}) of
        ok -> dispatch(Grouper);
        {error, #{kind := closed}} -> ok;
        Error -> Error
    end.

-doc "Append a callback; duplicate registrations are retained. Returns ok rather than Python's self/decorator forms.".
-spec on(grouper(), event_name(), handler()) -> result().
on(Grouper, Event, Handler) -> registration(Grouper, Event, Handler, false).

-doc "Remove the first matching callback registration without changing queued snapshots.".
-spec off(grouper(), event_name(), handler()) -> result().
off(Grouper, Event, Handler) when
    is_function(Handler, 1),
    (Event =:= 'segment.updated' orelse Event =:= 'segment.closed')
->
    call(Grouper, {remove, Event, Handler});
off(_, _, _) ->
    failure(invalid_argument).

-doc "Remove this registration before its first callback, including reentrant operations.".
-spec once(grouper(), event_name(), handler()) -> result().
once(Grouper, Event, Handler) -> registration(Grouper, Event, Handler, true).

%% Prepare a listener registration with the requested callbacks and timing options.
-spec registration(grouper(), event_name(), handler(), boolean()) -> result().
registration(Grouper, Event, Handler, Once) when
    is_function(Handler, 1),
    (Event =:= 'segment.updated' orelse Event =:= 'segment.closed')
->
    call(Grouper, {add, Event, Handler, Once});
registration(_, _, _, _) ->
    failure(invalid_argument).

%% Bind the grouping handle to its owner and registration.
-spec handle(pid(), reference()) -> grouper().
handle(Driver, Ref) -> #{'$openai_transcript_grouper' => Ref, driver => Driver}.

%% Forward a grouping request and handle a terminated owner.
-spec call(grouper(), term()) -> term().
call(#{'$openai_transcript_grouper' := Ref, driver := Driver}, Request) when
    is_reference(Ref), is_pid(Driver), node(Driver) =:= node()
->
    try
        gen_server:call(Driver, {Ref, Request}, infinity)
    catch
        exit:{noproc, _} -> failure(closed);
        exit:{normal, _} -> failure(closed);
        exit:_ -> failure(connection_error)
    end;
call(_, _) ->
    failure(invalid_argument).

%% Invoke callbacks for the updates ready to deliver.
-spec dispatch(grouper()) -> result().
dispatch(Grouper) ->
    case call(Grouper, claim) of
        {ok, Token} -> drain(Grouper, Token);
        busy -> ok;
        {error, #{kind := closed}} -> ok;
        Error -> Error
    end.

%% Process queued transcript updates in order.
-spec drain(grouper(), reference()) -> result().
drain(Grouper, Token) ->
    case call(Grouper, {next, Token}) of
        done ->
            ok;
        {ok, Update, Handlers} ->
            case callbacks(Handlers, Update) of
                ok ->
                    drain(Grouper, Token);
                Error ->
                    _ = call(Grouper, {release, Token}),
                    Error
            end;
        Error ->
            Error
    end.

%% Select callbacks for this kind of transcript update.
-spec callbacks([handler()], map()) -> result().
callbacks([], _) ->
    ok;
callbacks([Handler | Rest], Update) ->
    Result =
        try
            Handler(Update),
            ok
        catch
            _:_ -> failure(callback_failed)
        end,
    case Result of
        ok -> callbacks(Rest, Update);
        Error -> Error
    end.

%% Start the linked process that serializes transcript updates.
-doc false.
-spec start_link(tuple()) -> gen_server:start_ret().
start_link(Args) -> gen_server:start_link(?MODULE, Args, []).

%% Initialize owner monitoring, timers and grouping state.
-doc false.
-spec init({pid(), reference(), openai_live_transcript_state:state()}) -> {ok, server_state()}.
init({Owner, Ref, State}) ->
    {ok, #{
        owner => Owner,
        monitor => monitor(process, Owner),
        ref => Ref,
        state => State,
        updates => [],
        handlers => #{},
        executor => none,
        timer => none,
        generation => 0
    }}.

%% Validate the registration before handling the caller's request.
-doc false.
-spec handle_call(term(), gen_server:from(), map()) -> term().
handle_call({Ref, Request}, From, #{ref := Ref} = State) -> request(Request, From, State);
handle_call(_, _, State) -> {reply, failure(invalid_argument), State}.

%% Apply a supported transcript operation and return its updates.
-spec request(term(), gen_server:from(), server_state()) ->
    {reply, term(), server_state()} | {stop, normal, term(), server_state()}.
request({push, Event, Now}, _, State) ->
    case openai_live_transcript_state:push(maps:get(state, State), Event, Now) of
        {ok, ignored, _} -> {reply, ok, State};
        {ok, Updates, New} -> {reply, ok, schedule(append(Updates, State#{state := New}))};
        Error -> {reply, Error, State}
    end;
request({close, Now}, _, State) ->
    {ok, Updates, New} = openai_live_transcript_state:finish(maps:get(state, State), manual, Now),
    {reply, ok, clear_timer(append(Updates, State#{state := New}))};
request({add, Event, Handler, Once}, _, #{handlers := Registry} = State) ->
    {reply, ok, State#{
        handlers := Registry#{Event => maps:get(Event, Registry, []) ++ [{Handler, Once}]}
    }};
request({remove, Event, Handler}, _, #{handlers := Registry} = State) ->
    {reply, ok, State#{
        handlers := Registry#{Event => remove(Handler, maps:get(Event, Registry, []))}
    }};
request(claim, {Caller, _}, #{executor := none} = State) ->
    Token = make_ref(),
    {reply, {ok, Token}, State#{executor := {Caller, monitor(process, Caller), Token, false}}};
request(claim, _, State) ->
    {reply, busy, State};
request(
    {next, Token},
    {Caller, _},
    #{executor := {Caller, _, Token, _}, updates := [Update | Rest], handlers := Registry} = State
) ->
    Event =
        case maps:is_key(<<"segment">>, Update) of
            true -> 'segment.closed';
            false -> 'segment.updated'
        end,
    Entries = maps:get(Event, Registry, []),
    New = Registry#{Event => [Entry || {_, false} = Entry <- Entries]},
    {reply, {ok, Update, [Handler || {Handler, _} <- Entries]}, State#{
        updates := Rest, handlers := New
    }};
request(
    {next, Token}, {Caller, _}, #{executor := {Caller, Monitor, Token, _}, updates := []} = State
) ->
    _ = demonitor(Monitor, [flush]),
    New = State#{executor := none},
    case openai_live_transcript_state:is_closed(maps:get(state, New)) of
        true -> {stop, normal, done, New};
        false -> {reply, done, New}
    end;
request({release, Token}, {Caller, _}, #{executor := {Caller, Monitor, Token, _}} = State) ->
    _ = demonitor(Monitor, [flush]),
    {reply, ok, State#{executor := none}};
request(_, _, State) ->
    {reply, failure(invalid_argument), State}.

%% Append pending callback deliveries in emission order.
-spec append([map()], server_state()) -> server_state().
append(Updates, State) -> State#{updates := maps:get(updates, State) ++ Updates}.

%% Schedule the next grouping transition from the current clock.
-spec schedule(server_state()) -> server_state().
schedule(State0) ->
    State = clear_timer(State0),
    case openai_live_transcript_state:delay(maps:get(state, State), clock_ms()) of
        null ->
            State;
        Delay ->
            State#{timer := erlang:send_after(Delay, self(), {tick, maps:get(generation, State)})}
    end.

%% Cancel the current grouping timer.
-spec clear_timer(server_state()) -> server_state().
clear_timer(#{timer := Timer, generation := Generation} = State) ->
    case Timer of
        none ->
            ok;
        _ ->
            _ = erlang:cancel_timer(Timer),
            ok
    end,
    State#{timer := none, generation := Generation + 1}.

%% Handle asynchronous listener notifications.
-doc false.
-spec handle_cast(term(), map()) -> {noreply, map()}.
handle_cast(_, State) -> {noreply, State}.

%% Process timer and owner lifecycle messages.
-doc false.
-spec handle_info(term(), map()) -> term().
handle_info({'DOWN', Monitor, process, Owner, _}, #{owner := Owner, monitor := Monitor} = State) ->
    {stop, normal, State};
handle_info(
    {'DOWN', Monitor, process, Executor, _}, #{executor := {Executor, Monitor, _, _}} = State
) ->
    {noreply, State#{executor := none}};
handle_info({tick, Generation}, #{generation := Generation} = State) ->
    {ok, Updates, New} = openai_live_transcript_state:tick(maps:get(state, State), clock_ms()),
    {noreply, timer_dispatch(schedule(append(Updates, State#{state := New})))};
handle_info(_, State) ->
    {noreply, State}.

%% Dispatch pending updates after a timer transition.
-spec timer_dispatch(server_state()) -> server_state().
timer_dispatch(#{executor := none, updates := [_ | _], ref := Ref, owner := Owner} = State) ->
    Grouper = handle(self(), Ref),
    Token = make_ref(),
    {Worker, Monitor} = spawn_monitor(fun() ->
        receive
            start ->
                case drain(Grouper, Token) of
                    ok -> ok;
                    Error -> Owner ! {openai_transcript_error, Grouper, Error}
                end
        end
    end),
    Worker ! start,
    State#{executor := {Worker, Monitor, Token, true}};
timer_dispatch(State) ->
    State.

%% Release registration resources when the grouper terminates.
-doc false.
-spec terminate(term(), server_state()) -> ok.
terminate(_, State) ->
    _ = clear_timer(State),
    case maps:get(executor, State) of
        {Worker, _, _, true} -> exit(Worker, kill);
        _ -> ok
    end,
    ok.

%% Keep transcript contents out of OTP status reports.
-doc false.
-spec format_status(map()) -> map().
format_status(Status) -> maps:without([message, reason, log], Status#{state => redacted}).

%% Detach a registered callback from its event source.
-spec remove(handler(), [{handler(), boolean()}]) -> [{handler(), boolean()}].
remove(_, []) -> [];
remove(Handler, [{Handler, _} | Rest]) -> Rest;
remove(Handler, [First | Rest]) -> [First | remove(Handler, Rest)].

%% Read monotonic time in milliseconds for grouping deadlines.
-spec clock_ms() -> integer().
clock_ms() -> erlang:monotonic_time(millisecond).
%% Return a sanitized callback or grouping error.
-spec failure(
    application_not_started | callback_failed | closed | connection_error | invalid_argument
) ->
    {error, #{
        kind :=
            application_not_started
            | callback_failed
            | closed
            | connection_error
            | invalid_argument,
        message := <<_:288>>
    }}.
failure(Kind) -> {error, #{kind => Kind, message => <<"Transcript grouping operation failed">>}}.
