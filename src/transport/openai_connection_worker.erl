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
    timeouts := openai_timeout:phases()
}.
-type websocket_init() :: #{
    owner_pid := pid(),
    request_ref := reference(),
    url := binary(),
    transport := openai_client:transport(),
    opening_budget_ms := pos_integer()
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
start_ws(#{
    owner_pid := Parent,
    request_ref := Ref,
    url := URL,
    transport := Transport,
    opening_budget_ms := Budget
}) ->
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
                transport => Transport#{ws => true}
            }
        ],
        2000
    ).

-doc false.
-spec init(connection_init()) -> no_return().
init(#{
    coordinator_pid := Coordinator,
    attempt_ref := Attempt,
    lease_ref := Lease,
    url := URL,
    timeouts := Timeout,
    transport := Trust
}) ->
    %% Trap both normal and abnormal coordinator link exits; never rely on
    %% terminate/2 for cleanup. The monitor also observes normal coordinator death.
    process_flag(trap_exit, true),
    Monitor = monitor(process, Coordinator),
    proc_lib:init_ack({ok, self()}),
    Transport = transport(Trust),
    Phases = openai_timeout:phases(Timeout),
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
                            timeouts => Phases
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
open(
    #{
        coordinator_pid := Coordinator,
        attempt_ref := Attempt,
        lease_ref := Lease,
        url := URL,
        timeouts := Timeout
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
    Connect = native_timeout(maps:get(connect, Timeout)),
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
        timeouts := Timeout
    },
    #{tls := TLS0, proxy := Proxy} = Transport
) ->
    Connect = native_timeout(maps:get(connect, Timeout)),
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
    gun:open(
        binary_to_list(Host),
        maps:get(port, URI, Port),
        maps:merge(Common#{protocols => OuterProtocols}, Socket)
    ).

-spec protocols(openai_client:transport()) -> nonempty_list(http | http2).
protocols(#{ws := true}) ->
    [http];
protocols(#{http2 := true}) ->
    [http2, http];
protocols(_) ->
    [http].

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
            case maps:get(proxy, maps:get(transport, State)) of
                null ->
                    Coordinator ! {connection_ready, Attempt, Lease, self(), Gun},
                    loop(State#{ready := true, phase_deadline := infinity});
                #{headers := Headers} ->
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
        {'DOWN', GunMonitor, process, Gun, _} ->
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
            exit(Gun, kill),
            loop(State);
        _ ->
            loop(State)
    after openai_timeout:wait(maps:get(phase_deadline, State)) ->
        loop(State)
    end.

native_timeout(null) ->
    infinity;
native_timeout(Value) when Value > 16#ffffffff ->
    infinity;
native_timeout(Value) ->
    Value.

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

expire(#{stopping := false, phase := Phase, phase_deadline := Deadline} = State) ->
    case openai_timeout:remaining(Deadline) of
        0 -> phase_expired(Phase, State);
        _ -> State
    end;
expire(State) ->
    State.

phase_expired(Phase, #{coordinator := C, attempt := A, lease := L} = State) ->
    C ! {connection_timeout, A, L, self(), Phase},
    stop(State).

-spec transport(openai_client:trust()) -> openai_client:transport().
transport(#{tls := _, proxy := _} = Options) ->
    Options;
transport(system) ->
    #{tls => [], proxy => null};
transport(Trust) ->
    #{tls => [{cacerts, Trust}], proxy => null}.

stop(#{stopping := true} = State) ->
    State;
stop(#{gun := Gun} = State) ->
    %% Unlike gun:close/1, shutdown also supports supervise=false. Its return
    %% only acknowledges the cast; retain the monitor and bounded escalation.
    ok = gun:shutdown(Gun),
    _ = erlang:send_after(1000, self(), {force_close, Gun}),
    State#{stopping := true, phase_deadline := infinity}.
