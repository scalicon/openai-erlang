%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_ws).

-moduledoc "Internal independent direct-WSS driver. Gun payload never passes through Client coordinator.".

-behaviour(gen_server).

-export([connect/2, connect/3, send_raw/2, recv_bytes/2, close/2, start_link/1]).
-export([
    init/1,
    handle_continue/2,
    handle_call/3,
    handle_cast/2,
    handle_info/2,
    terminate/2,
    format_status/1
]).

-export_type([connection/0, message/0]).

-define(OPEN_MS, 10000).
-define(SEND_MS, 10000).
-define(CLOSE_MS, 10000).
-define(CLEANUP_MS, 2000).
-define(MAX_MESSAGE_BYTES, 1048576).
-define(MAX_RECEIVE_MESSAGES, 16).
-define(MAX_RECEIVE_BYTES, 1048576).
-define(MAX_SEND_MESSAGES, 8).
-define(MAX_SEND_BYTES, 1048576).

-opaque connection() :: #{driver := pid(), context := reference()}.

%% Supervisor startup is one immutable opening descriptor. Owner lifetime and
%% monotonic start time are unchanged; an open connection outlives `openai:close/1`.
-type ws_start() :: #{
    request_ref := reference(),
    owner_pid := pid(),
    config := openai_client:config(),
    prepared_request := openai_ws_request:prepared(),
    started_at_ms := integer()
}.

-type message() :: {text | binary, binary()}.

-type result() :: ok | {error, openai:error()}.

-type error_kind() ::
    application_not_started
    | body_too_large
    | busy
    | cancelled
    | capacity_exceeded
    | cleanup_timeout
    | closed
    | connection_error
    | credential_provider_failed
    | internal_error
    | invalid_argument
    | not_owner
    | timeout.

-type action() ::
    {noreply, state(), timeout()}
    | {stop, {shutdown, {ws_closed, reference()}} | {ws_failure, error | exit | throw, [mfa()]},
        state()}.

-type resource() :: {pid(), reference()}.

-type send_item() :: #{
    from := gen_server:from(),
    ref := reference(),
    monitor := reference(),
    frame := message(),
    bytes := non_neg_integer(),
    deadline := integer()
}.

-type state() :: #{
    ref := reference(),
    owner := pid(),
    owner_monitor := reference(),
    stage :=
        credentials
        | opening
        | open
        | peer_close
        | terminal
        | closing
        | reconnect_cleanup
        | reconnect_wait
        | reconnect_callback,
    auth_client => undefined | openai_client:client(),
    auth_initialized => boolean(),
    auth_cleanup => resource(),
    auth_context => resource(),
    reconnector => {pid(), reference(), reference(), non_neg_integer()},
    reconnect_total => openai_timeout:deadline(),
    reconnect_attempt => non_neg_integer(),
    reconnect_code => integer(),
    reconnect_result => term(),
    config => openai_client:config(),
    prepared => openai_ws_request:prepared(),
    awaited := boolean(),
    total := openai_timeout:deadline(),
    network := openai_timeout:deadline(),
    worker => resource(),
    gun => resource(),
    provider => {pid(), reference(), reference()},
    credential => binary() | map() | failed,
    stream => gun:stream_ref(),
    opening => gen_server:from(),
    receiver => {gen_server:from(), openai_timeout:deadline()},
    queue := [binary()],
    queue_bytes := non_neg_integer(),
    sends := [send_item()],
    active => send_item(),
    close_waiters := [gen_server:from()],
    error := {error, openai:error()},
    cleanup := openai_timeout:deadline(),
    escalated := boolean(),
    grace := openai_timeout:deadline(),
    rejected => #{status := integer(), headers := [{binary(), binary()}], body := binary()}
}.

-doc "Internal resource entry: snapshot live config, start a temporary independent root child, await upgrade.".
-spec connect(openai:client(), openai_ws_request:options()) ->
    {ok, connection()} | {error, openai:error()}.
connect(Client, Options) ->
    connect(Client, Options, realtime).

-doc false.
-spec connect(openai:client(), openai_ws_request:options(), realtime | responses) ->
    {ok, connection()} | {error, openai:error()}.
connect(Client, Options, Namespace) ->
    Started = now_ms(),
    case openai_client:config(Client) of
        {ok, Config} ->
            case openai_ws_request:prepare(Config, Options, Namespace) of
                {ok, Prepared} ->
                    Ref = make_ref(),
                    try
                        supervisor:start_child(openai_sup, #{
                            id => Ref,
                            start =>
                                {?MODULE, start_link, [
                                    #{
                                        request_ref => Ref,
                                        owner_pid => self(),
                                        config => Config,
                                        prepared_request => Prepared,
                                        started_at_ms => Started
                                    }
                                ]},
                            restart => temporary,
                            shutdown => 5000,
                            type => worker,
                            modules => [?MODULE]
                        })
                    of
                        {ok, Pid} -> call(#{driver => Pid, context => Ref}, await);
                        _ -> error_result(application_not_started)
                    catch
                        exit:_ -> error_result(application_not_started)
                    end;
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

-spec send_raw(connection(), message()) -> result().
send_raw(Connection, Message) ->
    call(Connection, {send, Message}).

-spec recv_bytes(connection(), openai_timeout:duration()) ->
    {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection, Timeout) ->
    call(Connection, {recv, Timeout}).

-spec close(connection(), #{code => integer(), reason => binary()}) -> result().
close(#{driver := Pid, context := Ref} = Connection, Options) when
    is_pid(Pid), node(Pid) =:= node(), is_reference(Ref)
->
    case close_frame(Options) of
        {ok, _} ->
            Monitor = monitor(process, Pid),
            try
                case call(Connection, {close, Options}) of
                    ok ->
                        receive
                            {'DOWN', Monitor, process, Pid, {shutdown, {ws_closed, Ref}}} -> ok;
                            {'DOWN', Monitor, process, Pid, noproc} -> ok;
                            {'DOWN', Monitor, process, Pid, _} -> error_result(connection_error)
                        after ?CLEANUP_MS -> error_result(cleanup_timeout)
                        end;
                    Error ->
                        Error
                end
            after
                _ = demonitor(Monitor, [flush])
            end;
        Error ->
            Error
    end;
close(_, _) ->
    error_result(invalid_argument).

-spec call(
    connection(),
    await
    | {send, message()}
    | {recv, openai_timeout:duration()}
    | {close, #{code => integer(), reason => binary()}}
) ->
    result() | {ok, connection() | binary()}.
call(#{driver := Pid, context := Ref}, Request) when
    is_pid(Pid), node(Pid) =:= node(), is_reference(Ref)
->
    try
        Budget =
            case Request of
                {send, _} -> ?SEND_MS + ?CLEANUP_MS;
                {close, _} -> ?CLOSE_MS + ?CLEANUP_MS + 1000;
                _ -> infinity
            end,
        gen_server:call(Pid, {Ref, Request}, Budget)
    catch
        exit:{noproc, _} when is_tuple(Request), element(1, Request) =:= close -> ok;
        exit:{{shutdown, {ws_closed, Ref}}, _} when
            is_tuple(Request), element(1, Request) =:= close
        ->
            ok;
        exit:{noproc, _} ->
            error_result(closed);
        exit:{{shutdown, {ws_closed, Ref}}, _} ->
            error_result(closed);
        exit:{timeout, _} when is_tuple(Request), element(1, Request) =:= send ->
            exit(Pid, kill),
            timeout_error(write);
        exit:{timeout, _} ->
            {error, E} = timeout_error(acceptance),
            {error, E#{close_state => unconfirmed}};
        exit:{normal, _} ->
            error_result(connection_error);
        exit:{shutdown, _} ->
            error_result(closed);
        exit:_ ->
            error_result(internal_error)
    end;
call(_, _) ->
    error_result(invalid_argument).

-spec start_link(ws_start()) ->
    {ok, pid()} | {error, term()}.
start_link(#{
    request_ref := Ref,
    owner_pid := Owner,
    config := Config,
    prepared_request := Prepared,
    started_at_ms := Started
}) ->
    gen_server:start_link(
        ?MODULE,
        #{
            request_ref => Ref,
            owner_pid => Owner,
            config => Config,
            prepared_request => Prepared,
            started_at_ms => Started
        },
        []
    ).

-doc false.
-spec init(ws_start()) ->
    {ok, state(), {continue, credentials}}.
init(#{
    request_ref := Ref,
    owner_pid := Owner,
    config := Config,
    prepared_request := Prepared,
    started_at_ms := Started
}) ->
    process_flag(trap_exit, true),
    {ok,
        #{
            ref => Ref,
            owner => Owner,
            owner_monitor => monitor(process, Owner),
            stage => credentials,
            reconnect_total => openai_timeout:deadline(Started, maps:get(total, Prepared)),
            reconnect_attempt => 0,
            config => Config,
            auth_client => undefined,
            auth_initialized => false,
            prepared => Prepared,
            total => openai_timeout:deadline(Started, maps:get(total, Prepared)),
            awaited => false,
            network => infinity,
            queue => [],
            queue_bytes => 0,
            sends => [],
            close_waiters => [],
            error => error_result(closed),
            cleanup => infinity,
            grace => infinity,
            escalated => false
        },
        {continue, credentials}}.

-doc false.
-spec handle_continue(credentials, state()) -> action().
handle_continue(credentials, S) ->
    safe(
        fun() ->
            continue_credentials(S)
        end,
        S
    ).

continue_credentials(S0) ->
    next(continue_credentials_state(tick(S0))).

continue_credentials_state(S0) ->
    %% Do not start a sibling context from init/1: its common supervisor is
    %% waiting for this child's init acknowledgement. Continue runs afterwards.
    S =
        case {maps:get(auth_initialized, S0, false), maps:get(stage, S0)} of
            {false, credentials} ->
                case openai_ws_auth:needs_context(maps:get(config, S0)) of
                    true ->
                        {ok, NewAuth} = openai_client:new_auth(self()),
                        {ok, AuthPid, _, _} = openai_client:http_target(NewAuth),
                        S0#{
                            auth_client := NewAuth,
                            auth_initialized := true,
                            auth_context => {AuthPid, monitor(process, AuthPid)}
                        };
                    false ->
                        S0#{auth_initialized := true}
                end;
            _ ->
                S0
        end,
    case maps:get(stage, S) of
        credentials ->
            Config = maps:get(config, S),
            case openai_ws_auth:asynchronous(Config) of
                true ->
                    Auth = maps:get(auth_client, S),
                    Deadline = maps:get(total, S),
                    S#{
                        provider => openai_credentials:start(
                            fun() ->
                                openai_ws_auth:credential(Config, Auth, Deadline)
                            end,
                            auth
                        )
                    };
                false ->
                    open(maps:get(api_key, Config), S)
            end;
        _ ->
            S
    end.

-doc false.
-spec handle_call(term(), gen_server:from(), state()) -> action().
handle_call(Request, From, S) ->
    safe(
        fun() ->
            call_request(Request, From, tick(S))
        end,
        S
    ).

call_request({connection_started, Ref, Ref, Worker, Gun}, From, S) ->
    case {maps:get(ref, S), maps:get(worker, S, undefined)} of
        {Ref, {Worker, _}} ->
            %% Track even a startup being refused after timeout/cancellation:
            %% init failure alone is not a monitor confirmation of Gun DOWN.
            New = S#{gun => {Gun, monitor(process, Gun)}},
            case maps:get(stage, S) of
                opening -> reply(ok, From, New);
                _ -> reply(error_result(closed), From, New)
            end;
        _ ->
            reply(error_result(closed), From, S)
    end;
call_request({Ref, Request}, From, #{ref := Ref} = S0) ->
    request(Request, From, S0);
call_request(_, From, S) ->
    reply(error_result(invalid_argument), From, S).

-doc false.
-spec handle_cast(term(), state()) -> action().
handle_cast(_, S) ->
    next(tick(S)).

-doc false.
-spec handle_info(term(), state()) -> action().
handle_info(Message, S0) ->
    safe(
        fun() ->
            next(event(Message, tick(S0)))
        end,
        S0
    ).

%% Crash diagnostics retain MFAs only, never exception arguments or input values.
safe(Fun, S) ->
    try
        Fun()
    catch
        Class:_:Stack ->
            Frames = [
                {M, F,
                    case A of
                        N when is_integer(N) -> N;
                        _ -> length(A)
                    end}
             || {M, F, A, _} <- Stack
            ],
            {stop, {ws_failure, Class, Frames}, S}
    end.

request(await, From, #{stage := open, ref := Ref} = S) ->
    reply({ok, #{driver => self(), context => Ref}}, From, S#{awaited := true});
request(await, From, #{stage := Stage} = S) when Stage =:= opening; Stage =:= credentials ->
    next(S#{opening => From, awaited := true});
request(await, From, S) ->
    case resources(S) of
        [] -> reply(maps:get(error, S), From, S#{awaited := true});
        _ -> next(S#{opening => From, awaited := true})
    end;
request({close, Options}, From, S) ->
    case close_frame(Options) of
        {ok, Frame} ->
            New = S#{close_waiters := [From | maps:get(close_waiters, S)]},
            case maps:get(stage, New) of
                open ->
                    #{gun := {Gun, _}, stream := Stream} = New,
                    ok = gun:ws_send(Gun, Stream, Frame),
                    %% Release credits held by discarded queued messages so a
                    %% paused receiver can still process the peer close frame.
                    ok = gun:update_flow(Gun, Stream, length(maps:get(queue, New)) + 1),
                    next(
                        fail_operations(error_result(closed), New#{
                            stage := peer_close,
                            grace := now_ms() + ?CLOSE_MS,
                            queue := [],
                            queue_bytes := 0
                        })
                    );
                peer_close ->
                    next(New);
                closing ->
                    case maps:get(cleanup, New) of
                        infinity -> reply(error_result(cleanup_timeout), From, S);
                        _ -> next(New)
                    end;
                _ ->
                    next(begin_close(error_result(closed), New))
            end;
        Error ->
            reply(Error, From, S)
    end;
request({recv, _}, From, #{owner := Owner} = S) when element(1, From) =/= Owner ->
    reply(error_result(not_owner), From, S);
request({recv, Timeout}, From, S) ->
    case openai_timeout:valid_duration(Timeout) of
        false -> reply(error_result(invalid_argument), From, S);
        true -> receive_request(Timeout, From, S)
    end;
request({send, Frame}, From, #{stage := open} = S) ->
    case frame_size(Frame) of
        invalid ->
            reply(error_result(invalid_argument), From, S);
        N when N > ?MAX_MESSAGE_BYTES -> reply(error_result(body_too_large), From, S);
        N ->
            Items = all_sends(S),
            case
                length(Items) >= ?MAX_SEND_MESSAGES orelse
                    N + lists:sum([maps:get(bytes, I) || I <- Items]) > ?MAX_SEND_BYTES
            of
                true ->
                    reply(error_result(capacity_exceeded), From, S);
                false ->
                    Item = #{
                        from => From,
                        ref => make_ref(),
                        monitor => monitor(process, element(1, From)),
                        frame => Frame,
                        bytes => N,
                        deadline => now_ms() + ?SEND_MS
                    },
                    next(start_send(S#{sends := maps:get(sends, S) ++ [Item]}))
            end
    end;
request(_, From, S) ->
    reply(maps:get(error, S), From, S).

receive_request(_, From, #{queue := [Body | Rest]} = S) ->
    credit(S),
    reply({ok, Body}, From, S#{
        queue := Rest, queue_bytes := maps:get(queue_bytes, S) - byte_size(Body)
    });
receive_request(_, From, #{stage := Stage} = S) when
    Stage =:= terminal; Stage =:= closing; Stage =:= peer_close
->
    reply(maps:get(error, S), From, S);
receive_request(_, From, #{receiver := _} = S) ->
    reply(error_result(busy), From, S);
receive_request(0, From, S) ->
    reply(timeout_error(read), From, S);
receive_request(Timeout, From, S) ->
    next(S#{receiver => {From, openai_timeout:deadline(now_ms(), Timeout)}}).

open(Key, S0) ->
    S = tick(S0),
    case maps:get(stage, S) of
        credentials ->
            case openai_ws_auth:headers(maps:get(config, S), Key, maps:get(prepared, S)) of
                {ok, Headers} ->
                    #{ref := Ref, config := Config, prepared := P} = S,
                    Network = now_ms() + ?OPEN_MS,
                    Remaining = openai_timeout:remaining(
                        openai_timeout:minimum(Network, maps:get(total, S))
                    ),
                    case Remaining of
                        0 ->
                            begin_close(timeout_error(total), S);
                        _ ->
                            case
                                openai_connection_worker:start_ws(#{
                                    owner_pid => self(),
                                    request_ref => Ref,
                                    url => maps:get(url, P),
                                    transport => maps:get(
                                        transport, P, maps:get(transport, Config)
                                    ),
                                    opening_budget_ms => Remaining
                                })
                            of
                                {ok, W} ->
                                    S#{
                                        worker => {W, monitor(process, W)},
                                        stage := opening,
                                        network := Network,
                                        prepared := P#{wire_headers => Headers}
                                    };
                                _ ->
                                    begin_close(error_result(connection_error), S)
                            end
                    end;
                Error ->
                    begin_close(Error, S)
            end;
        _ ->
            S
    end.

event({reconnect_result, Worker, Ref, Result}, #{reconnector := {Worker, _, Ref, _}} = S) ->
    S#{reconnect_result => Result};
event({'DOWN', Monitor, process, Worker, _}, #{reconnector := {Worker, Monitor, _, Delay}} = S) ->
    Ready = maps:remove(reconnector, S),
    case maps:get(stage, S) of
        reconnect_callback ->
            reconnect_override(maps:get(reconnect_result, S, failed), Delay, Ready);
        _ ->
            Ready
    end;
event({credential_result, P, R, Result}, #{provider := {P, _, R}} = S) ->
    S#{credential => Result};
event({'DOWN', M, process, P, _}, #{provider := {P, M, _}, stage := credentials} = S) ->
    New = maps:remove(provider, S),
    case maps:get(credential, New, failed) of
        Key when is_binary(Key); is_map(Key) -> open(Key, New);
        _ -> begin_close(error_result(credential_provider_failed), New)
    end;
event(
    {connection_ready, R, R, W, G},
    #{ref := R, worker := {W, _}, gun := {G, _}, stage := opening} = S
) ->
    upgrade(#{}, S);
event(
    {connection_ready, R, R, W, G, Route},
    #{ref := R, worker := {W, _}, gun := {G, _}, stage := opening} = S
) ->
    upgrade(Route, S);
event(
    {gun_upgrade, G, R, [<<"websocket">>], _}, #{gun := {G, _}, stream := R, stage := opening} = S
) ->
    case maps:find(opening, S) of
        {ok, F} -> gen_server:reply(F, {ok, #{driver => self(), context => maps:get(ref, S)}});
        error -> ok
    end,
    Opened = S#{stage := open, total := infinity, network := infinity},
    case maps:get(callback, maps:get(reconnect, maps:get(prepared, S)), null) of
        null -> maps:without([opening, config, prepared, credential], Opened);
        _ -> maps:without([opening, credential], Opened)
    end;
event({gun_response, G, R, Fin, Status, H}, #{gun := {G, _}, stream := R, stage := opening} = S) ->
    New = S#{rejected => #{status => Status, headers => H, body => <<>>}},
    case Fin of
        fin -> reject(New);
        nofin -> New
    end;
event({gun_data, G, R, Fin, Data}, #{gun := {G, _}, stream := R, rejected := HTTP} = S) ->
    Body = maps:get(body, HTTP),
    case byte_size(Body) + byte_size(Data) > ?MAX_MESSAGE_BYTES of
        true ->
            begin_close(error_result(body_too_large), S);
        false ->
            New = S#{rejected := HTTP#{body := <<Body/binary, Data/binary>>}},
            case Fin of
                fin -> reject(New);
                nofin -> New
            end
    end;
event({gun_ws, G, R, {Type, Body}}, #{gun := {G, _}, stream := R, stage := open} = S) when
    Type =:= text; Type =:= binary
->
    case byte_size(Body) > ?MAX_MESSAGE_BYTES of
        true -> terminal(error_result(body_too_large), S);
        false -> incoming(Body, recovered_message(Body, S))
    end;
event({gun_ws, G, R, {Type, _}}, #{gun := {G, _}, stream := R, stage := peer_close} = S) when
    Type =:= text; Type =:= binary
->
    ok = gun:update_flow(G, R, 1),
    S;
event({gun_ws, G, R, Close}, #{gun := {G, _}, stream := R} = S) when
    Close =:= close; is_tuple(Close), element(1, Close) =:= close
->
    E = peer_error(Close),
    case maps:get(stage, S) of
        peer_close -> begin_close(E, S);
        closing -> S;
        open -> maybe_reconnect(E, S);
        _ -> terminal(E, S)
    end;
event({ws_oversize, Ref, G, R}, #{ref := Ref, gun := {G, _}, stream := R, stage := open} = S) ->
    terminal(error_result(body_too_large), S);
event(
    {ws_sent, Ref, G, R},
    #{ref := Ref, gun := {G, _}, stream := R, active := Item, stage := open} = S
) ->
    finish_send(Item, ok),
    start_send(maps:remove(active, S));
event({'DOWN', M, process, P, _}, #{owner := P, owner_monitor := M} = S) ->
    begin_close(error_result(cancelled), S#{awaited := true});
event({'DOWN', M, process, P, Reason}, S) ->
    case remove_resource(P, M, S) of
        {true, New} ->
            case maps:get(stage, New) of
                Stage when
                    Stage =:= terminal;
                    Stage =:= closing;
                    Stage =:= reconnect_cleanup;
                    Stage =:= reconnect_wait;
                    Stage =:= reconnect_callback
                ->
                    New;
                peer_close ->
                    begin_close(maps:get(error, New), New);
                open ->
                    case maps:get(gun, S, undefined) of
                        {P, M} ->
                            transport_failure(Reason, New);
                        {Gun, _} ->
                            %% A worker's DOWN may overtake the independently
                            %% monitored Gun DOWN. Do not infer transient1006
                            %% before the authoritative transport reason arrives.
                            case is_process_alive(Gun) of
                                false -> New;
                                true -> begin_close(error_result(connection_error), New)
                            end;
                        _ ->
                            begin_close(error_result(connection_error), New)
                    end;
                _ ->
                    begin_close(error_result(connection_error), New)
            end;
        false ->
            S#{sends := [I || I <- maps:get(sends, S), maps:get(monitor, I) =/= M]}
    end;
event({connection_failed, Ref, Ref, _}, #{ref := Ref} = S) ->
    failure_event(S);
event({connection_timeout, Ref, Ref, _, _}, #{ref := Ref} = S) ->
    begin_close(timeout_error(connect), S);
event({gun_down, G, _, Reason, _}, #{gun := {G, _}} = S) ->
    transport_failure(Reason, S);
event({gun_error, G, _, Reason}, #{gun := {G, _}} = S) ->
    transport_failure(Reason, S);
event({gun_error, G, Reason}, #{gun := {G, _}} = S) ->
    transport_failure(Reason, S);
event(_, S) ->
    S.

recovered_message(Body, S) ->
    %% Pinned raw receivers reset recovery after a non-error event type, while
    %% returning the original bytes unchanged and leaving unknown/binary data raw.
    try json:decode(Body) of
        #{<<"type">> := Type} when is_binary(Type), Type =/= <<>>, Type =/= <<"error">> ->
            S#{reconnect_attempt := 0};
        _ ->
            S
    catch
        error:_ -> S
    end.

maybe_reconnect(Error, #{prepared := Prepared, stage := open} = S) ->
    Policy = maps:get(reconnect, Prepared),
    {error, Details} = Error,
    Code = maps:get(code, maps:get(ws_close, Details, #{}), 1006),
    case
        maps:get(callback, Policy) =/= null andalso openai_ws_reconnect:recoverable(Code) andalso
            maps:get(reconnect_attempt, S) < maps:get(max_attempts, Policy)
    of
        false ->
            terminal(Error, S);
        true ->
            %% Pending sends fail; none are replayed. A waiting receiver may
            %% continue on the new connection under its original read deadline.
            lists:foreach(fun(Item) -> finish_send(Item, Error) end, all_sends(S)),
            stop_resources(
                maps:remove(active, S#{
                    stage := reconnect_cleanup,
                    sends := [],
                    error := Error,
                    total := maps:get(reconnect_total, S),
                    network := infinity,
                    cleanup := now_ms() + ?CLEANUP_MS,
                    escalated := false,
                    reconnect_code => Code,
                    reconnect_attempt := maps:get(reconnect_attempt, S) + 1
                })
            )
    end;
maybe_reconnect(Error, S) ->
    terminal(Error, S).

reconnect_callback(S) ->
    Prepared = maps:get(prepared, S),
    Options = maps:get(original_options, Prepared),
    Policy = maps:get(reconnect, Prepared),
    Snapshot = #{
        attempt => maps:get(reconnect_attempt, S),
        max_attempts => maps:get(max_attempts, Policy),
        close_code => maps:get(reconnect_code, S),
        extra_query => maps:get(extra_query, Options, #{}),
        extra_headers => maps:get(extra_headers, Options, [])
    },
    S#{
        stage := reconnect_callback,
        reconnector => openai_ws_reconnect:start(Policy, Snapshot),
        cleanup := infinity,
        network := infinity
    }.

reconnect_override(Result, Delay, S) ->
    Prepared = maps:get(prepared, S),
    case openai_ws_reconnect:overrides(Result, maps:get(original_options, Prepared)) of
        {ok, Options} ->
            case
                openai_ws_request:prepare(
                    maps:get(config, S), Options, maps:get(namespace, Prepared)
                )
            of
                {ok, Next} ->
                    maps:remove(reconnect_result, S#{
                        stage := reconnect_wait,
                        prepared := Next,
                        network := now_ms() + Delay
                    });
                Error ->
                    begin_close(Error, S)
            end;
        abort ->
            begin_close(maps:get(error, S), S);
        error ->
            begin_close(error_result(invalid_argument), S)
    end.

failure_event(#{stage := Stage} = S) when
    Stage =:= closing; Stage =:= terminal; Stage =:= peer_close
->
    S;
failure_event(#{stage := open} = S) ->
    maybe_reconnect(error_result(connection_error), S);
failure_event(S) ->
    begin_close(error_result(connection_error), S).

reject(#{rejected := HTTP} = S) ->
    begin_close({error, openai_error:from_http(HTTP)}, S).

incoming(Body, S0) ->
    S = expire_receiver(S0),
    case maps:find(receiver, S) of
        {ok, {From, _}} ->
            gen_server:reply(From, {ok, Body}),
            credit(S),
            maps:remove(receiver, S);
        error ->
            case
                length(maps:get(queue, S)) >= ?MAX_RECEIVE_MESSAGES orelse
                    byte_size(Body) + maps:get(queue_bytes, S) > ?MAX_RECEIVE_BYTES
            of
                true ->
                    terminal(error_result(capacity_exceeded), S);
                false ->
                    S#{
                        queue := maps:get(queue, S) ++ [Body],
                        queue_bytes := maps:get(queue_bytes, S) + byte_size(Body)
                    }
            end
    end.

credit(#{gun := {G, _}, stream := R, stage := open}) ->
    gun:update_flow(G, R, 1);
credit(_) ->
    ok.

start_send(#{active := _} = S) ->
    S;
start_send(#{sends := [Item | Rest], gun := {G, _}, stream := R, stage := open} = S) ->
    ok = gun:ws_send(G, R, maps:get(frame, Item)),
    S#{active => Item, sends := Rest};
start_send(S) ->
    S.

all_sends(S) ->
    maps:get(sends, S) ++
        case maps:find(active, S) of
            {ok, I} -> [I];
            error -> []
        end.

finish_send(#{from := From, monitor := M}, Result) ->
    _ = demonitor(M, [flush]),
    gen_server:reply(From, Result).

fail_operations(Error, S) ->
    lists:foreach(
        fun(I) ->
            finish_send(I, Error)
        end,
        all_sends(S)
    ),
    case maps:find(receiver, S) of
        {ok, {F, _}} -> gen_server:reply(F, Error);
        error -> ok
    end,
    maps:without([active, receiver], S#{sends := [], error := Error}).

terminal(Error, S) ->
    stop_resources(
        fail_operations(Error, S#{
            stage := terminal,
            total := infinity,
            network := infinity,
            grace := infinity,
            cleanup := now_ms() + ?CLEANUP_MS,
            escalated := false
        })
    ).

begin_close(Error, #{stage := closing} = S) ->
    S#{error := Error};
begin_close(Error, S) ->
    stop_resources(
        fail_operations(Error, S#{
            stage := closing,
            total := infinity,
            network := infinity,
            grace := infinity,
            queue := [],
            queue_bytes := 0,
            cleanup := now_ms() + ?CLEANUP_MS,
            escalated := false
        })
    ).

stop_resources(S0) ->
    S =
        case
            {
                maps:get(stage, S0),
                maps:get(auth_client, S0, undefined),
                maps:is_key(auth_cleanup, S0)
            }
        of
            {Stage, Auth, false} when
                (Stage =:= closing orelse Stage =:= terminal), Auth =/= undefined
            ->
                {Pid, Monitor} = spawn_monitor(fun() -> openai_client:auth_close(Auth) end),
                S0#{auth_cleanup => {Pid, Monitor}};
            _ ->
                S0
        end,
    case maps:find(reconnector, S) of
        {ok, {CallbackWorker, _, _, _}} -> exit(CallbackWorker, kill);
        error -> ok
    end,
    case maps:find(provider, S) of
        {ok, {P, _, _}} -> exit(P, kill);
        error -> ok
    end,
    case maps:find(worker, S) of
        {ok, {W, _}} -> W ! stop;
        error -> ok
    end,
    case maps:find(gun, S) of
        {ok, {G, _}} -> ok = gun:shutdown(G);
        error -> ok
    end,
    S.

resources(S) ->
    lists:append([
        case maps:find(K, S) of
            {ok, {P, M, _, _}} -> [{P, M}];
            {ok, {P, M, _}} -> [{P, M}];
            {ok, {P, M}} -> [{P, M}];
            error -> []
        end
     || K <- resource_keys(S)
    ]).

resource_keys(#{stage := Stage}) when Stage =:= closing; Stage =:= terminal ->
    [provider, worker, gun, reconnector, auth_cleanup, auth_context];
resource_keys(_) ->
    [provider, worker, gun, reconnector, auth_cleanup].

remove_resource(P, M, S) ->
    case
        [
            K
         || K <- [provider, worker, gun, reconnector, auth_cleanup, auth_context],
            case maps:find(K, S) of
                {ok, {P, M}} -> true;
                {ok, {P, M, _}} -> true;
                _ -> false
            end
        ]
    of
        [auth_cleanup] -> {true, maps:remove(auth_cleanup, S)};
        [auth_context] -> {true, maps:remove(auth_context, S#{auth_client := undefined})};
        [Key] -> {true, maps:remove(Key, S)};
        _ -> false
    end.

tick(S0) ->
    S = expire_receiver(owner_cancellation(S0)),
    case maps:get(stage, S) of
        Stage when Stage =:= reconnect_cleanup; Stage =:= reconnect_callback ->
            case expired(maps:get(total, S)) of
                true -> begin_close(timeout_error(total), S);
                false -> cleanup_tick(S)
            end;
        reconnect_wait ->
            case {expired(maps:get(total, S)), expired(maps:get(network, S))} of
                {true, _} ->
                    begin_close(timeout_error(total), S);
                {false, true} ->
                    continue_credentials_state(S#{stage := credentials, network := infinity});
                _ ->
                    S
            end;
        Stage when Stage =:= credentials; Stage =:= opening ->
            case {expired(maps:get(total, S)), expired(maps:get(network, S))} of
                {true, _} -> begin_close(timeout_error(total), S);
                {_, true} -> begin_close(timeout_error(connect), S);
                _ -> S
            end;
        open ->
            case
                lists:any(
                    fun(I) ->
                        expired(maps:get(deadline, I))
                    end,
                    all_sends(S)
                )
            of
                true -> begin_close(timeout_error(write), S);
                false -> S
            end;
        peer_close ->
            case expired(maps:get(grace, S)) of
                true -> begin_close(error_result(closed), S);
                false -> S
            end;
        _ ->
            cleanup_tick(S)
    end.

%% Observe a queued owner DOWN before credential/network/send admission, not
%% merely an is_process_alive snapshot. The ordinary handle_info path also
%% handles the signal when it is the current event.
-spec owner_cancellation(state()) -> state().
owner_cancellation(#{owner := P, owner_monitor := M} = S) ->
    receive
        {'DOWN', M, process, P, _} -> begin_close(error_result(cancelled), S#{awaited := true})
    after 0 -> S
    end.

expire_receiver(#{receiver := {From, Deadline}} = S) ->
    case expired(Deadline) of
        true ->
            gen_server:reply(From, timeout_error(read)),
            maps:remove(receiver, S);
        false ->
            S
    end;
expire_receiver(S) ->
    S.

cleanup_tick(#{cleanup := Deadline, escalated := false} = S) when is_integer(Deadline) ->
    case now_ms() >= Deadline - 1000 of
        true ->
            lists:foreach(
                fun({P, _}) ->
                    case maps:get(auth_context, S, undefined) of
                        {P, _} -> ok;
                        _ -> exit(P, kill)
                    end
                end,
                resources(S)
            ),
            cleanup_tick(S#{escalated := true});
        false ->
            S
    end;
cleanup_tick(#{cleanup := Deadline} = S) ->
    case expired(Deadline) andalso resources(S) =/= [] of
        true ->
            lists:foreach(
                fun(F) ->
                    gen_server:reply(F, error_result(cleanup_timeout))
                end,
                maps:get(close_waiters, S)
            ),
            case maps:find(opening, S) of
                {ok, F} -> gen_server:reply(F, error_result(cleanup_timeout));
                error -> ok
            end,
            maps:remove(opening, S#{cleanup := infinity, close_waiters := []});
        false ->
            S
    end.

-spec next(state()) ->
    {noreply, state(), timeout()} | {stop, {shutdown, {ws_closed, reference()}}, state()}.
next(#{stage := reconnect_cleanup} = S) ->
    case resources(S) of
        [] -> next(reconnect_callback(S));
        _ -> {noreply, S, wait(S)}
    end;
next(S) ->
    Stage = maps:get(stage, S),
    case
        resources(S) =:= [] andalso maps:get(awaited, S) andalso
            (Stage =:= closing orelse Stage =:= terminal)
    of
        true when Stage =:= closing ->
            lists:foreach(
                fun(F) ->
                    gen_server:reply(F, ok)
                end,
                maps:get(close_waiters, S)
            ),
            case maps:find(opening, S) of
                {ok, F} -> gen_server:reply(F, maps:get(error, S));
                error -> ok
            end,
            {stop, {shutdown, {ws_closed, maps:get(ref, S)}}, S};
        _ ->
            {noreply, S, wait(S)}
    end.

wait(S) ->
    Receive =
        case maps:find(receiver, S) of
            {ok, {_, ReadDeadline}} -> ReadDeadline;
            error -> infinity
        end,
    Cleanup =
        case {maps:get(cleanup, S), maps:get(escalated, S), resources(S)} of
            {_, _, []} -> infinity;
            {D, false, _} when is_integer(D) -> D - 1000;
            {D, _, _} -> D
        end,
    openai_timeout:wait(
        lists:min([
            maps:get(total, S),
            maps:get(network, S),
            maps:get(grace, S),
            Receive,
            Cleanup
            | [maps:get(deadline, I) || I <- all_sends(S)]
        ])
    ).

reply(Result, From, S) ->
    gen_server:reply(From, Result),
    next(S).

expired(D) ->
    openai_timeout:remaining(D) =:= 0.

now_ms() ->
    erlang:monotonic_time(millisecond).

frame_size({Type, B}) when (Type =:= text orelse Type =:= binary), is_binary(B) ->
    case Type =:= binary orelse unicode:characters_to_binary(B) =:= B of
        true -> byte_size(B);
        false -> invalid
    end;
frame_size(_) ->
    invalid.

close_frame(Options) when is_map(Options) ->
    Code = maps:get(code, Options, 1000),
    Reason = maps:get(reason, Options, <<>>),
    case
        lists:all(
            fun(K) ->
                K =:= code orelse K =:= reason
            end,
            maps:keys(Options)
        ) andalso
            is_integer(Code) andalso
            (lists:member(Code, [
                1000, 1001, 1002, 1003, 1007, 1008, 1009, 1010, 1011, 1012, 1013, 1014
            ]) orelse
                (Code >= 3000 andalso Code =< 4999)) andalso is_binary(Reason) andalso
            byte_size(Reason) =< 123 andalso unicode:characters_to_binary(Reason) =:= Reason
    of
        true -> {ok, {close, Code, Reason}};
        false -> error_result(invalid_argument)
    end;
close_frame(_) ->
    error_result(invalid_argument).

peer_error(close) ->
    error_result(closed);
peer_error({close, Code, Reason}) ->
    {error, E} = error_result(
        case Code of
            1000 -> closed;
            1001 -> closed;
            _ -> connection_error
        end
    ),
    {error, E#{ws_close => #{code => Code, reason => Reason}}}.

timeout_error(Phase) ->
    {error, E} = error_result(timeout),
    {error, E#{phase => Phase}}.

-spec error_result(error_kind()) -> {error, openai:error()}.
error_result(Kind) ->
    {error, #{kind => Kind, message => <<"Realtime connection operation failed">>}}.

-doc false.
-spec terminate(term(), state()) -> ok.
terminate(_, S) ->
    _ = fail_operations(error_result(closed), S),
    Stopping = stop_resources(S#{stage := closing}),
    Protected =
        case maps:get(auth_context, Stopping, undefined) of
            {Pid, _} -> Pid;
            _ -> undefined
        end,
    cleanup_wait(resources(Stopping), now_ms() + ?CLEANUP_MS, false, Protected),
    ok.

cleanup_wait([], _, _, _) ->
    ok;
cleanup_wait(Resources, Deadline, Escalated, Protected) ->
    case now_ms() >= Deadline of
        true ->
            ok;
        false ->
            Kill = not Escalated andalso now_ms() >= Deadline - 1000,
            case Kill of
                true ->
                    lists:foreach(
                        fun({P, _}) ->
                            case P =:= Protected of
                                true -> ok;
                                false -> exit(P, kill)
                            end
                        end,
                        Resources
                    );
                false ->
                    ok
            end,
            receive
                {'DOWN', M, process, P, _} ->
                    cleanup_wait(
                        lists:delete({P, M}, Resources), Deadline, Escalated orelse Kill, Protected
                    )
            after erlang:min(100, openai_timeout:wait(Deadline)) ->
                cleanup_wait(Resources, Deadline, Escalated orelse Kill, Protected)
            end
    end.

-doc false.
-spec format_status(gen_server:format_status()) -> gen_server:format_status().
format_status(Status) ->
    maps:map(
        fun
            (state, #{stage := Stage, ref := Ref}) ->
                #{stage => Stage, context => Ref};
            (log, _) ->
                [];
            (_, _) ->
                redacted
        end,
        Status
    ).

%% A generic abnormal WebSocket close must not reclassify a known TLS failure
%% as transient. Preserve only the safe error category, never peer TLS terms.
transport_failure(Reason, S) ->
    case tls_failure(Reason) of
        true -> begin_close(error_result(connection_error), S);
        false -> failure_event(S)
    end.

tls_failure({tls_alert, _}) -> true;
tls_failure({tls_alert, _, _}) -> true;
tls_failure({error, Reason}) -> tls_failure(Reason);
tls_failure({shutdown, Reason}) -> tls_failure(Reason);
tls_failure({closed, Reason}) -> tls_failure(Reason);
tls_failure({connection_error, Reason, _}) -> tls_failure(Reason);
tls_failure(bad_cert) -> true;
tls_failure(hostname_check_failed) -> true;
tls_failure(_) -> false.

upgrade(Route, #{gun := {G, _}} = S) ->
    #{prepared := Prepared} = S,
    Stream = gun:ws_upgrade(
        G,
        maps:get(target, Prepared),
        maps:get(wire_headers, Prepared),
        maps:merge(
            #{
                reply_to => self(),
                flow => 1,
                compress => false,
                keepalive => 20000,
                closing_timeout => ?CLOSE_MS,
                max_frame_size => ?MAX_MESSAGE_BYTES
            },
            Route
        )
    ),
    S#{stream => Stream}.
