%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_adapter_worker).

-moduledoc "Internal bridge from a trusted application HTTP adapter to the existing pull/cleanup driver. No alternative backend dependency or automatic WSS injection.".

-export([valid/1, start_link/2, init/2]).

-export_type([definition/0, control/0]).

-doc "Deadline, transport policy and cancellation checks for an adapter operation.".
-type control() :: #{
    cancelled := fun(() -> boolean()),
    deadline := openai_timeout:deadline(),
    timeouts := openai_timeout:phases(),
    protocols := [http],
    proxy := null | openai_proxy:resolved(),
    tls := [ssl:tls_client_option()]
}.

-doc "Application adapter callbacks and the policy for closing the driver.".
-type definition() :: #{
    ownership => owned | borrowed,
    driver := #{
        start := fun((map(), control()) -> {ok, term()} | {error, term()}),
        send := fun((term(), binary(), fin | nofin, control()) -> ok | {error, term()}),
        response := fun(
            (term(), control()) -> {ok, 200..599, [{binary(), binary()}]} | {error, term()}
        ),
        next := fun((term(), control()) -> {ok, binary()} | eof | {error, term()}),
        cancel := fun((term()) -> ok | {error, term()}),
        await_closed := fun((term(), 2000) -> ok | {error, term()}),
        close => fun(() -> ok | {error, term()})
    }
}.

-type state() :: #{
    startup := #{
        adapter_parent := pid(),
        attempt_ref := reference(),
        lease_ref := reference(),
        coordinator_pid := pid(),
        atom() => term()
    },
    parent := pid(),
    parent_monitor := reference(),
    driver := #{atom() => function()},
    cancel_flag := atomics:atomics_ref(),
    session := term(),
    closed := boolean(),
    flow => non_neg_integer(),
    headers => [{binary(), binary()}],
    stream => reference(),
    to => pid(),
    method => binary(),
    target => binary()
}.

-doc "Check the required callbacks and adapter ownership setting.".
-spec valid(term()) -> boolean().
valid(null) ->
    true;
valid(#{driver := Driver} = Definition) when is_map(Driver) ->
    maps:keys(Definition) -- [driver, ownership] =:= [] andalso
        lists:member(maps:get(ownership, Definition, borrowed), [owned, borrowed]) andalso
        lists:all(
            fun({Name, Arity}) -> is_function(maps:get(Name, Driver, undefined), Arity) end,
            [{start, 2}, {send, 4}, {response, 2}, {next, 2}, {cancel, 1}, {await_closed, 2}]
        ) andalso
        (maps:get(ownership, Definition, borrowed) =/= owned orelse
            is_function(maps:get(close, Driver, undefined), 0));
valid(_) ->
    false.

-doc "Start a linked worker for a single adapter attempt.".
-spec start_link(map(), definition()) -> {ok, pid()} | {error, term()}.
start_link(Startup, Definition) -> proc_lib:start_link(?MODULE, init, [Startup, Definition]).

-doc "Monitor the parent before invoking the adapter.".
-spec init(map(), definition()) -> no_return().
init(
    #{
        coordinator_pid := Coordinator,
        attempt_ref := Attempt,
        lease_ref := Lease,
        adapter_parent := Parent
    } = Startup,
    #{driver := Driver}
) ->
    process_flag(trap_exit, true),
    Monitor = monitor(process, Parent),
    proc_lib:init_ack({ok, self()}),
    ok = gen_server:call(
        Coordinator, {connection_started, Attempt, Lease, Parent, self()}, infinity
    ),
    Parent ! {gun_up, self(), http},
    try
        loop(#{
            startup => Startup,
            driver => Driver,
            parent => Parent,
            parent_monitor => Monitor,
            cancel_flag => atomics:new(1, []),
            session => undefined,
            closed => false
        })
    catch
        exit:normal ->
            exit(normal);
        Class:_:Stack ->
            Frames = [
                {Module, Function,
                    case Arity of
                        FrameArity when is_integer(FrameArity) -> FrameArity;
                        _ -> length(Arity)
                    end}
             || {Module, Function, Arity, _} <- Stack
            ],
            _ =
                case get('$adapter_reply') of
                    {To, Stream} ->
                        To ! {gun_error, self(), Stream, {adapter_failure, Class, Frames}};
                    _ ->
                        ok
                end,
            exit({shutdown, {adapter_failure, Class, Frames}})
    end.

%% Process pull and cancellation messages for the active session.
-spec loop(state()) -> no_return().
loop(State) ->
    receive
        {'$gen_call', From, {stream_info, Stream}} ->
            Info =
                case maps:get(stream, State, undefined) of
                    Stream -> #{ref => Stream};
                    _ -> undefined
                end,
            gen_statem:reply(From, {ok, Info}),
            loop(State);
        {adapter_control, Deadline, Timeouts} ->
            Startup = maps:get(startup, State),
            loop(State#{startup := Startup#{total_deadline => Deadline, timeouts := Timeouts}});
        {'$gen_cast', {request, To, Stream, Method, Target, Headers, Body, Flow}} ->
            loop(
                request(
                    #{
                        to => To,
                        stream => Stream,
                        method => Method,
                        target => Target,
                        headers => Headers,
                        flow => Flow
                    },
                    Body,
                    State
                )
            );
        {'$gen_cast', {headers, To, Stream, Method, Target, Headers, Flow}} ->
            loop(
                request(
                    #{
                        to => To,
                        stream => Stream,
                        method => Method,
                        target => Target,
                        headers => Headers,
                        flow => Flow
                    },
                    streaming,
                    State
                )
            );
        {'$gen_cast', {data, _, Stream, Fin, Bytes}} when Stream =:= map_get(stream, State) ->
            loop(send_data(iolist_to_binary(Bytes), Fin, State));
        {'$gen_cast', {update_flow, _, Stream, Flow}} when Stream =:= map_get(stream, State) ->
            loop(pull(State#{flow := maps:get(flow, State) + Flow}));
        {'$gen_cast', {cancel, _, Stream}} when Stream =:= map_get(stream, State) ->
            loop(cleanup(State));
        {'$gen_cast', shutdown} ->
            stop(State);
        {'DOWN', Monitor, process, _, _} when Monitor =:= map_get(parent_monitor, State) ->
            stop(State);
        {'EXIT', Parent, _} when Parent =:= map_get(parent, State) -> stop(State);
        _ ->
            loop(State)
    end.

%% Submit headers and the initial body to the adapter.
-spec request(#{flow := term(), atom() => term()}, term(), state()) -> state().
request(Details, Body, #{session := undefined, closed := false} = State) ->
    put('$adapter_reply', {maps:get(to, Details), maps:get(stream, Details)}),
    atomics:put(maps:get(cancel_flag, State), 1, 0),
    #{startup := #{url := URL}} = State,
    URI = uri_string:parse(URL),
    Target = maps:get(target, Details),
    Origin = uri_string:recompose((maps:with([scheme, host, port], URI))#{path => <<>>}),
    Wire = #{
        method => maps:get(method, Details),
        url => <<Origin/binary, Target/binary>>,
        headers => maps:get(headers, Details)
    },
    New = maps:merge(State, Details),
    _ = phase(write, start, New),
    case invoke(start, [Wire, control(New)], New) of
        {ok, Session} when Session =/= undefined ->
            status(active, New),
            Ready = New#{session := Session},
            case Body of
                streaming -> Ready;
                _ -> send_data(iolist_to_binary(Body), fin, Ready)
            end;
        _ ->
            failed(New)
    end;
request(Details, _, State) ->
    maps:get(to, Details) !
        {gun_error, self(), maps:get(stream, Details), {badstate, "Adapter is not reusable"}},
    State.

%% Pass an upload chunk and its completion flag to the adapter.
-spec send_data(binary(), fin | nofin, state()) -> state().
send_data(Bytes, Fin, #{session := Session} = State) when Session =/= undefined ->
    case invoke(send, [Session, Bytes, Fin, control(State)], State) of
        ok when Fin =:= nofin -> State;
        ok ->
            _ = phase(write, stop, State),
            case invoke(response, [Session, control(State)], State) of
                {ok, Code, Headers} when
                    is_integer(Code), Code >= 200, Code =< 599, is_list(Headers)
                ->
                    case openai_request:merge_headers([Headers]) of
                        {ok, Normalized} ->
                            maps:get(to, State) !
                                {gun_response, self(), maps:get(stream, State), nofin, Code,
                                    Normalized},
                            pull(State);
                        _ ->
                            failed(State)
                    end;
                _ ->
                    failed(State)
            end;
        _ ->
            failed(State)
    end;
send_data(_, _, State) ->
    failed(State).

%% Request the next response event when flow permits.
-spec pull(state()) -> state().
pull(#{session := undefined} = State) ->
    State;
pull(#{flow := 0} = State) ->
    State;
pull(#{session := Session} = State) ->
    case invoke(next, [Session, control(State)], State) of
        {ok, Bytes} when is_binary(Bytes), byte_size(Bytes) > 0 ->
            maps:get(to, State) ! {gun_data, self(), maps:get(stream, State), nofin, Bytes},
            pull(State#{flow := maps:get(flow, State) - 1});
        eof ->
            case cleanup(State) of
                #{session := undefined} = Closed ->
                    maps:get(to, State) ! {gun_data, self(), maps:get(stream, State), fin, <<>>},
                    Closed;
                Other ->
                    failed(Other)
            end;
        _ ->
            failed(State)
    end.

%% Report adapter failure without exposing its private state.
-spec failed(state()) -> state().
failed(State) ->
    _ =
        case maps:find(to, State) of
            {ok, To} -> To ! {gun_error, self(), maps:get(stream, State), adapter_failed};
            error -> ok
        end,
    cleanup(State).

%% Release the adapter session when the attempt finishes.
-spec cleanup(state()) -> state().
cleanup(#{session := undefined} = State) ->
    State;
cleanup(#{closed := true} = State) ->
    State;
cleanup(#{session := Session} = State) ->
    atomics:put(maps:get(cancel_flag, State), 1, 1),
    Cancel = invoke(cancel, [Session], State),
    Closed = invoke(await_closed, [Session, 2000], State),
    case {Cancel, Closed} of
        {ok, ok} ->
            status(clean, State),
            State#{session := undefined};
        _ ->
            status(unconfirmed, State),
            State#{closed := true}
    end.

%% Stop the attempt and clean up its session.
-spec stop(map()) -> no_return().
stop(#{closed := true}) ->
    exit(normal);
stop(State) ->
    case cleanup(State) of
        #{session := undefined} -> exit(normal);
        #{closed := true} -> exit(normal)
    end.

%% Expose cancellation and budget checks to the adapter.
-spec control(state()) -> control().
control(#{startup := Startup, cancel_flag := Flag, parent := Parent}) ->
    #{
        deadline => maps:get(total_deadline, Startup, infinity),
        timeouts => maps:get(timeouts, Startup),
        protocols => maps:get(protocols, maps:get(transport, Startup), [http]),
        proxy => maps:get(proxy, maps:get(transport, Startup), null),
        tls => openai_tls:options(
            maps:get(host, uri_string:parse(maps:get(url, Startup))),
            maps:get(tls, maps:get(transport, Startup))
        ),
        cancelled => fun() ->
            receive
                {'$gen_cast', shutdown} ->
                    atomics:put(Flag, 1, 1),
                    self() ! {'$gen_cast', shutdown};
                {'$gen_cast', {cancel, _, _}} ->
                    atomics:put(Flag, 1, 1)
            after 0 -> ok
            end,
            atomics:get(Flag, 1) =:= 1 orelse not is_process_alive(Parent)
        end
    }.

%% Invoke a driver operation and validate its reply.
-spec invoke(start | send | next | response | cancel | await_closed, [term()], state()) -> term().
invoke(Name, Arguments, #{driver := Driver} = State) ->
    Stop =
        case Name of
            cancel ->
                false;
            await_closed ->
                false;
            _ ->
                Control = control(State),
                (maps:get(cancelled, Control))() orelse
                    openai_timeout:remaining(maps:get(deadline, Control)) =:= 0
        end,
    case Stop of
        true ->
            {error, cancelled};
        false ->
            try
                erlang:apply(maps:get(Name, Driver), Arguments)
            catch
                _:_ -> {error, adapter_callback_failed}
            end
    end.

%% Report the adapter's HTTP status to the coordinator.
-spec status(active | clean | unconfirmed, state()) -> ok.
status(Status, #{startup := #{adapter_parent := Parent, coordinator_pid := Coordinator}}) ->
    %% Acknowledgement precedes first send and EOF/error delivery. Signals from
    %% the worker and driver must not race cleanup proof in the coordinator.
    ok = gen_server:call(Coordinator, {adapter_state, Parent, Status}, infinity).

%% Record an attempt phase transition for timeout accounting.
-spec phase(write, start | stop, #{to := pid(), stream := reference(), atom() => term()}) ->
    {http_phase, pid(), reference(), write, start | stop, integer()}.
phase(Phase, Action, #{to := To, stream := Stream}) ->
    To ! {http_phase, self(), Stream, Phase, Action, erlang:monotonic_time(millisecond)}.
