%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_connection_worker).

-moduledoc "Gun owner for leased HTTPS/CONNECT and independent direct WSS; never handles API payload.".

-export([start_link/1, init/1]).
-export([start_ws/1]).

%% Immutable startup identity. Coordinator/owner and Gun are monitored inside
%% init; no DNS/network precedes registration. Millisecond timeouts retain null/
%% infinity semantics; the finite shutdown budget remains independent.
-type connection_init() :: #{
    coordinator_pid := pid(),
    attempt_ref := reference(),
    lease_ref := reference(),
    url := binary(),
    timeouts := pos_integer() | openai_timeout:phases(),
    transport := openai_client:trust()
}.

-type opening_attempt() :: #{
    coordinator_pid := pid(),
    attempt_ref := reference(),
    lease_ref := reference(),
    url := binary(),
    timeouts := openai_timeout:phases(),
    websocket_options => gun:ws_opts()
}.

-type websocket_init() :: #{
    owner_pid := pid(),
    request_ref := reference(),
    url := binary(),
    transport := openai_client:transport(),
    opening_budget_ms := openai_timeout:duration(),
    websocket_options => gun:ws_opts()
}.

-type state() :: #{
    coordinator := pid(),
    monitor := reference(),
    attempt := reference(),
    lease := reference(),
    gun := pid(),
    gun_monitor := reference(),
    transport := openai_client:transport(),
    url := binary(),
    timeout := openai_timeout:phases(),
    phase := connect | read | write,
    phase_deadline := openai_timeout:deadline(),
    ready := boolean(),
    tunnel := undefined | gun:stream_ref(),
    tcp_socket => inet:socket(),
    stopping := boolean()
}.

-doc "Start a linked owner; only the worker performs Gun startup and TLS work.".
-spec start_link(connection_init()) -> {ok, pid()} | {error, term()}.
start_link(#{
    coordinator_pid := Coordinator,
    attempt_ref := Attempt,
    lease_ref := Lease,
    url := URL,
    timeouts := Timeout,
    transport := Trust
}) ->
    proc_lib:start_link(
        ?MODULE,
        init,
        [
            #{
                coordinator_pid => Coordinator,
                attempt_ref => Attempt,
                lease_ref => Lease,
                url => URL,
                timeouts => Timeout,
                transport => Trust
            }
        ],
        infinity
    ).

-doc "Start the same Gun owner for a dedicated WSS resource parent, outside HTTP leases.".
-spec start_ws(websocket_init()) ->
    {ok, pid()} | {error, term()}.
start_ws(
    #{
        owner_pid := Parent,
        request_ref := Ref,
        url := URL,
        transport := Transport,
        opening_budget_ms := Budget
    } = Init
) ->
    proc_lib:start_link(
        ?MODULE,
        init,
        [
            #{
                coordinator_pid => Parent,
                attempt_ref => Ref,
                lease_ref => Ref,
                url => URL,
                timeouts => openai_timeout:phases(Budget),
                transport => Transport#{ws => true},
                websocket_options => maps:get(websocket_options, Init, #{})
            }
        ],
        2000
    ).

%% Monitor the driver while negotiating the requested connection.
-doc false.
-spec init(connection_init()) -> no_return().
init(
    #{
        coordinator_pid := Coordinator,
        attempt_ref := Attempt,
        lease_ref := Lease,
        url := URL,
        timeouts := Timeouts,
        transport := Trust
    } = Init
) ->
    %% Trap both normal and abnormal coordinator link exits; never rely on
    %% terminate/2 for cleanup. The monitor also observes normal coordinator death.
    process_flag(trap_exit, true),
    Monitor = monitor(process, Coordinator),
    proc_lib:init_ack({ok, self()}),
    Transport0 = transport(Trust),
    Transport =
        case maps:get(ws, Transport0, false) of
            true -> maps:remove(http_client, Transport0);
            false -> Transport0
        end,
    Phases = openai_timeout:phases(Timeouts),
    Result =
        try
            case maps:get(connect, Phases) of
                0 ->
                    {error, {timeout, connect}};
                _ ->
                    open(
                        #{
                            coordinator_pid => Coordinator,
                            attempt_ref => Attempt,
                            lease_ref => Lease,
                            url => URL,
                            timeouts => Phases,
                            websocket_options => maps:get(websocket_options, Init, #{})
                        },
                        Transport
                    )
            end
        catch
            _:_ -> {error, startup_failed}
        end,
    case Result of
        {ok, Gun} ->
            loop(#{
                coordinator => Coordinator,
                monitor => Monitor,
                attempt => Attempt,
                lease => Lease,
                gun => Gun,
                gun_monitor => monitor(process, Gun),
                transport => Transport,
                url => URL,
                timeout => Phases,
                phase => connect,
                phase_deadline => infinity,
                ready => false,
                tunnel => undefined,
                stopping => false
            });
        {error, {timeout, Phase}} ->
            Coordinator ! {connection_timeout, Attempt, Lease, self(), Phase},
            exit(normal);
        {error, _} ->
            Coordinator ! {connection_failed, Attempt, Lease, self()},
            exit(normal)
    end.

%% Gun documents its startup error reason as any(); init deliberately maps that
%% opaque upstream reason to connection_failed without exposing options/credentials.
-spec open(opening_attempt(), openai_client:transport()) -> {ok, pid()} | {error, term()}.
open(Startup, #{http_client := Definition} = Transport) when
    Definition =/= null,
    not is_map_key(ws, Transport)
->
    openai_adapter_worker:start_link(
        Startup#{adapter_parent => self(), transport => Transport}, Definition
    );
open(
    #{
        coordinator_pid := Coordinator,
        attempt_ref := Attempt,
        lease_ref := Lease,
        url := URL,
        timeouts := Timeouts
    },
    #{metadata_peer := Peer, metadata_origin := {Host, Port}, proxy := null} = Transport
) ->
    Secure = maps:get(metadata_secure, Transport, false),
    Scheme =
        case Secure of
            true -> <<"https">>;
            false -> <<"http">>
        end,
    #{scheme := Scheme, host := Host, port := Port} = uri_string:parse(URL),
    Connect = native_timeout(maps:get(connect, Timeouts)),
    Options = #{
        protocols => [http],
        supervise => false,
        retry => 0,
        domain_lookup_timeout => Connect,
        connect_timeout => Connect,
        event_handler => {openai_connection_events, {Coordinator, Attempt, Lease, self()}}
    },
    SocketOptions =
        case Secure of
            false ->
                #{transport => tcp};
            true ->
                #{
                    transport => tls,
                    tls_opts => openai_tls:options(Host, maps:get(tls, Transport)),
                    tls_handshake_timeout => Connect
                }
        end,
    gun:open(Peer, Port, maps:merge(Options, SocketOptions));
open(
    #{
        coordinator_pid := Coordinator,
        attempt_ref := Attempt,
        lease_ref := Lease,
        url := URL,
        timeouts := Timeouts
    } = Startup,
    #{tls := TLS0, proxy := Proxy} = Transport
) ->
    Connect = native_timeout(maps:get(connect, Timeouts)),
    Common = #{
        supervise => false,
        retry => 0,
        domain_lookup_timeout => Connect,
        connect_timeout => Connect,
        event_handler =>
            {openai_connection_events,
                case maps:get(ws, Transport, false) of
                    true -> {ws, Coordinator, Attempt, Lease, self()};
                    false -> {Coordinator, Attempt, Lease, self()}
                end}
    },
    {Endpoint, TLS1} =
        case Proxy of
            null -> {URL, TLS0};
            #{url := ProxyURL, tls := ProxyTLS} -> {ProxyURL, ProxyTLS}
        end,
    #{host := Host, scheme := Scheme} = URI = uri_string:parse(Endpoint),
    Socket =
        case Scheme of
            <<"http">> ->
                #{transport => tcp};
            _ ->
                #{
                    transport => tls,
                    tls_opts => openai_tls:options(Host, TLS1),
                    tls_handshake_timeout => Connect
                }
        end,
    Port =
        case Scheme of
            <<"http">> -> 80;
            _ -> 443
        end,
    OuterProtocols =
        case Proxy of
            null -> protocols(Transport);
            _ -> [http]
        end,
    %% Gun uses an IPv6 tuple for both address selection and bracketed Host.
    Peer =
        case {Scheme, binary:match(Host, <<":">>)} of
            {<<"http">>, {_, _}} ->
                {ok, Address} = inet:parse_ipv6_address(binary_to_list(Host)),
                Address;
            _ ->
                binary_to_list(Host)
        end,
    gun:open(
        Peer,
        maps:get(port, URI, Port),
        maps:merge(
            Common#{
                protocols => OuterProtocols,
                http2_opts => #{notify_settings_changed => true},
                ws_opts => maps:get(websocket_options, Startup, #{})
            },
            Socket
        )
    ).

%% Select Gun protocols for the configured HTTP version policy.
-spec protocols(openai_client:transport()) -> nonempty_list(http | http2).
protocols(#{ws := true}) ->
    [http];
protocols(#{protocols := Protocols}) ->
    Protocols;
protocols(_) ->
    [http].

%% Forward readiness and connection termination to the coordinator.
-spec loop(state()) -> no_return().
loop(State0) ->
    State = expire(State0),
    #{
        coordinator := Coordinator,
        monitor := Monitor,
        attempt := Attempt,
        lease := Lease,
        gun := Gun,
        gun_monitor := GunMonitor,
        ready := Ready,
        stopping := Stopping
    } = State,
    receive
        {gun_up, Gun, Protocol} when (Protocol =:= http orelse Protocol =:= http2), not Stopping ->
            case
                {
                    maps:get(http_client, maps:get(transport, State), null),
                    maps:get(proxy, maps:get(transport, State))
                }
            of
                {Definition, _} when Definition =/= null ->
                    Coordinator !
                        {connection_ready, Attempt, Lease, self(), Gun, #{
                            adapter => true, protocol => http
                        }},
                    loop(State#{ready := true, phase_deadline := infinity});
                {null, null} ->
                    Coordinator !
                        case maps:get(ws, maps:get(transport, State), false) of
                            true ->
                                {connection_ready, Attempt, Lease, self(), Gun};
                            false ->
                                {connection_ready, Attempt, Lease, self(), Gun, #{
                                    protocol => Protocol
                                }}
                        end,
                    loop(State#{ready := true, phase_deadline := infinity});
                {null, #{headers := Headers}} ->
                    %% TODO Validate CONNECT blocked-send finite/null write timeout,
                    %% cancellation and confirmed cleanup through the SDK.
                    #{host := Host} = URI = uri_string:parse(maps:get(url, State)),
                    Tunnel = gun:connect(
                        Gun,
                        #{
                            host => binary_to_list(Host),
                            port => maps:get(port, URI, 443),
                            transport => tls,
                            protocols => protocols(maps:get(transport, State)),
                            tls_opts => openai_tls:options(
                                Host, maps:get(tls, maps:get(transport, State))
                            ),
                            tls_handshake_timeout => native_timeout(
                                maps:get(connect, maps:get(timeout, State))
                            )
                        },
                        Headers
                    ),
                    loop(State#{tunnel := Tunnel})
            end;
        {gun_tunnel_up, Gun, Tunnel, Protocol} when
            (Protocol =:= http orelse Protocol =:= http2),
            not Stopping,
            not Ready,
            Tunnel =:= map_get(tunnel, State)
        ->
            Coordinator ! {connection_ready, Attempt, Lease, self(), Gun, #{tunnel => Tunnel}},
            loop(State#{ready := true, phase_deadline := infinity});
        {gun_notify, Gun, settings_changed, Settings} ->
            Coordinator ! {connection_settings, Attempt, self(), Settings},
            loop(State);
        {stream_started, Gun, Stream, Holder} ->
            Coordinator ! {connection_stream, Attempt, self(), Holder, Stream},
            loop(State);
        {stream_sent, Gun, Stream} ->
            Coordinator ! {connection_stream_done, Attempt, self(), {sent, Stream}},
            loop(State);
        {stream_finished, Gun, Stream} ->
            Coordinator ! {connection_stream_done, Attempt, self(), {received, Stream}},
            loop(State);
        {stream_cancelled, Gun, Stream} ->
            Coordinator ! {connection_stream_done, Attempt, self(), {cancelled, Stream}},
            loop(State);
        {cancel_stream, Stream} ->
            ok = gun:cancel(Gun, Stream),
            loop(State);
        {gun_error, Gun, Stream, {badstate, "The stream cannot be found."}} when Ready ->
            %% Gun may already have removed a completed stream before cancel.
            Coordinator ! {connection_stream_done, Attempt, self(), {cancelled, Stream}},
            loop(State);
        {gun_response, Gun, _, _, Status, _} when Status < 200; Status >= 300 ->
            Coordinator ! {connection_failed, Attempt, Lease, self()},
            loop(stop(State));
        {gun_error, Gun, _, _} ->
            Coordinator ! {connection_failed, Attempt, Lease, self()},
            loop(stop(State));
        {gun_error, Gun, _} ->
            Coordinator ! {connection_failed, Attempt, Lease, self()},
            loop(stop(State));
        {http_phase, Gun, _, Phase, Action, At} when not Stopping, not Ready ->
            loop(phase(Phase, Action, At, State));
        {connection_socket, Gun, Socket} ->
            case Stopping of
                true -> close_socket(Socket);
                false -> ok
            end,
            loop(State#{tcp_socket => Socket});
        {'DOWN', GunMonitor, process, Gun, _} ->
            close_socket(maps:get(tcp_socket, State, undefined)),
            exit(normal);
        {'DOWN', Monitor, process, Coordinator, _} ->
            loop(stop(State));
        {'EXIT', Coordinator, _} ->
            loop(stop(State));
        {'EXIT', Gun, _} ->
            loop(State);
        stop ->
            loop(stop(State));
        {force_close, Gun} ->
            case maps:get(http_client, maps:get(transport, State), null) of
                null -> exit(Gun, kill);
                _ -> ok
            end,
            loop(State);
        _ ->
            loop(State)
    after openai_timeout:wait(maps:get(phase_deadline, State)) ->
        loop(State)
    end.

%% Convert an internal deadline to the timeout accepted by the transport.
-spec native_timeout(null | non_neg_integer()) -> infinity | non_neg_integer().
native_timeout(null) ->
    infinity;
native_timeout(Value) when Value > 16#ffffffff ->
    infinity;
native_timeout(Value) ->
    Value.

%% Track one negotiation phase within the original deadline.
-spec phase(atom(), atom(), integer(), state()) -> state().
phase(Phase, expired, _, State) ->
    phase_expired(Phase, State);
phase(write, stop, At, State) ->
    phase(read, start, At, State);
phase(Phase, stop, _, #{phase := Phase} = State) ->
    State#{phase_deadline := infinity};
phase(Phase, Action, At, #{timeout := Timeout} = State) when
    Action =:= start; Action =:= progress
->
    State#{phase := Phase, phase_deadline := openai_timeout:deadline(At, maps:get(Phase, Timeout))};
phase(_, _, _, State) ->
    State.

%% Handle an expired connection establishment budget.
-spec expire(state()) -> state().
expire(#{stopping := false, phase := Phase, phase_deadline := Deadline} = State) ->
    case openai_timeout:remaining(Deadline) of
        0 -> phase_expired(Phase, State);
        _ -> State
    end;
expire(State) ->
    State.

%% Report which connection phase timed out.
-spec phase_expired(atom(), state()) -> state().
phase_expired(Phase, #{coordinator := Coordinator, attempt := Attempt, lease := Lease} = State) ->
    Coordinator ! {connection_timeout, Attempt, Lease, self(), Phase},
    stop(State).

%% Select the socket transport for the current proxy or origin leg.
-spec transport(openai_client:trust()) -> openai_client:transport().
transport(#{tls := _, proxy := _} = Options) ->
    Options;
transport(system) ->
    #{tls => [], proxy => null};
transport(Trust) ->
    #{tls => [{cacerts, Trust}], proxy => null}.

%% Terminate connection establishment and release the socket.
-spec stop(state()) -> state().
stop(#{stopping := true} = State) ->
    State;
stop(#{gun := Gun} = State) ->
    %% Unlike gun:close/1, shutdown also supports supervise=false. Its return
    %% only acknowledges the cast; retain the monitor and bounded escalation.
    %% Closing the owned transport first interrupts native blocked TLS writes.
    %% This is physical retirement only; multiplexed stream cancellation does
    %% not enter this path while neighboring streams are active.
    close_socket(maps:get(tcp_socket, State, undefined)),
    ok = gun:shutdown(Gun),
    _ =
        case maps:get(tcp_socket, State, undefined) of
            undefined ->
                _ = erlang:send_after(1000, self(), {force_close, Gun});
            _ ->
                %% The physical socket has already been aborted. Waiting for Gun's
                %% graceful TLS alert can block behind the old send; it cannot make
                %% this retired connection reusable and must not delay Client.close.
                exit(Gun, kill)
        end,
    State#{stopping := true, phase_deadline := infinity}.

%% Close a partially established transport during cleanup.
-spec close_socket(undefined | inet:socket()) -> ok.
close_socket(undefined) ->
    ok;
close_socket(Socket) ->
    %% Retirement must discard queued bytes, not wait for an unresponsive peer
    %% to drain a blocked send. This option is set only after retirement begins.
    _ = inet:setopts(Socket, [{linger, {true, 0}}]),
    _ = gen_tcp:close(Socket),
    ok.
