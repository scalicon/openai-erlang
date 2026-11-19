%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_connection_worker).

-moduledoc "Internal permanent Gun owner for one exclusive connection lease; no requests.".

-export([start_link/6, init/6]).

-type state() :: #{
    coordinator := pid(),
    monitor := reference(),
    attempt := reference(),
    lease := reference(),
    gun := pid(),
    gun_monitor := reference(),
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
    Result =
        try
            open(Coordinator, Attempt, Lease, URL, Timeout, Trust)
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
                stopping => false
            });
        {error, _} ->
            Coordinator ! {connection_failed, Attempt, Lease, self()},
            exit(normal)
    end.

open(Coordinator, Attempt, Lease, URL, Timeout, Trust) ->
    #{host := Host} = Uri = uri_string:parse(URL),
    CAs =
        case Trust of
            system -> public_key:cacerts_get();
            _ -> Trust
        end,
    TLS = [
        {verify, verify_peer},
        {cacerts, CAs},
        {server_name_indication, binary_to_list(Host)},
        {customize_hostname_check, [{match_fun, public_key:pkix_verify_hostname_match_fun(https)}]}
    ],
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
            Coordinator ! {connection_ready, Attempt, Lease, self(), Gun},
            loop(State);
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

stop(#{stopping := true} = State) ->
    State;
stop(#{gun := Gun} = State) ->
    %% Unlike gun:close/1, shutdown also supports supervise=false. Its return
    %% only acknowledges the cast; retain the monitor and bounded escalation.
    ok = gun:shutdown(Gun),
    _ = erlang:send_after(1000, self(), {force_close, Gun}),
    State#{stopping := true}.
