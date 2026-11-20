%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_connection_worker).

-moduledoc "Gun owner for leased direct/HTTPS CONNECT connections; never handles API payload.".

-export([start_link/6, init/6]).

-type state() :: #{
    coordinator := pid(),
    monitor := reference(),
    attempt := reference(),
    lease := reference(),
    gun := pid(),
    gun_monitor := reference(),
    transport := openai_client:transport(),
    url := binary(),
    timeout := pos_integer(),
    tunnel := undefined | gun:stream_ref(),
    stopping := boolean()
}.

-doc "Start a linked owner; only the worker performs Gun startup and TLS work.".
-spec start_link(
    pid(),
    reference(),
    reference(),
    binary(),
    pos_integer(),
    openai_client:trust()
) -> {ok, pid()} | {error, term()}.
start_link(Coordinator, Attempt, Lease, URL, Timeout, Trust) ->
    proc_lib:start_link(?MODULE, init, [Coordinator, Attempt, Lease, URL, Timeout, Trust], 1000).

-doc false.
-spec init(
    pid(),
    reference(),
    reference(),
    binary(),
    pos_integer(),
    openai_client:trust()
) -> no_return().
init(Coordinator, Attempt, Lease, URL, Timeout, Trust) ->
    %% Trap both normal and abnormal coordinator link exits; never rely on
    %% terminate/2 for cleanup. The monitor also observes normal coordinator death.
    process_flag(trap_exit, true),
    Monitor = monitor(process, Coordinator),
    proc_lib:init_ack({ok, self()}),
    Transport = transport(Trust),
    Result =
        try
            open(Coordinator, Attempt, Lease, URL, Timeout, Transport)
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
                timeout => Timeout,
                tunnel => undefined,
                stopping => false
            });
        {error, _} ->
            Coordinator ! {connection_failed, Attempt, Lease, self()},
            exit(normal)
    end.

open(Coordinator, Attempt, Lease, URL, Timeout, #{tls := TLS0, proxy := Proxy}) ->
    {Endpoint, TLS1} =
        case Proxy of
            null -> {URL, TLS0};
            #{url := ProxyURL, tls := ProxyTLS} -> {ProxyURL, ProxyTLS}
        end,
    #{host := Host} = Uri = uri_string:parse(Endpoint),
    TLS = openai_tls:options(Host, TLS1),
    gun:open(binary_to_list(Host), maps:get(port, Uri, 443), #{
        transport => tls,
        protocols => [http],
        supervise => false,
        retry => 0,
        domain_lookup_timeout => Timeout,
        connect_timeout => Timeout,
        tls_handshake_timeout => Timeout,
        tls_opts => TLS,
        event_handler => {openai_connection_events, {Coordinator, Attempt, Lease, self()}}
    }).

-spec loop(state()) -> no_return().
loop(
    #{
        coordinator := Coordinator,
        monitor := Monitor,
        attempt := Attempt,
        lease := Lease,
        gun := Gun,
        gun_monitor := GunMonitor,
        stopping := Stopping
    } = State
) ->
    receive
        {gun_up, Gun, http} when not Stopping ->
            case maps:get(proxy, maps:get(transport, State)) of
                null ->
                    Coordinator ! {connection_ready, Attempt, Lease, self(), Gun},
                    loop(State);
                #{headers := Headers} ->
                    #{host := Host} = URI = uri_string:parse(maps:get(url, State)),
                    Tunnel = gun:connect(
                        Gun,
                        #{
                            host => binary_to_list(Host),
                            port => maps:get(port, URI, 443),
                            transport => tls,
                            protocols => [http],
                            tls_opts => openai_tls:options(
                                Host, maps:get(tls, maps:get(transport, State))
                            ),
                            tls_handshake_timeout => maps:get(timeout, State)
                        },
                        Headers
                    ),
                    loop(State#{tunnel := Tunnel})
            end;
        {gun_tunnel_up, Gun, Tunnel, http} when not Stopping ->
            _ =
                case maps:get(tunnel, State) of
                    Tunnel ->
                        Coordinator !
                            {connection_ready, Attempt, Lease, self(), Gun, #{tunnel => Tunnel}};
                    _ ->
                        ok
                end,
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
    end.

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
    State#{stopping := true}.
