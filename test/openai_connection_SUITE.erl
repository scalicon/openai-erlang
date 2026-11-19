%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_connection_SUITE).

-moduledoc "Real Gun/Cowboy connection ownership tests, without sending SDK requests.".

-include_lib("stdlib/include/assert.hrl").

-export([
    all/0,
    suite/0,
    init_per_suite/1,
    end_per_suite/1,
    init_per_testcase/2,
    end_per_testcase/2
]).
-export([
    concurrent_capacity/1,
    cleanup_capacity/1,
    timeout_late_ready/1,
    cancel_pending/1,
    holder_death/1,
    pending_holder_death/1,
    tls_failures/1,
    worker_failure/1,
    startup_worker_failure/1,
    gun_failure/1,
    client_close/1,
    coordinator_normal_exit/1,
    coordinator_crash/1,
    application_shutdown/1,
    root_failure/1,
    close_shutdown_race/1,
    stale_events/1,
    empty_close_marker/1,
    dead_coordinator_close/1,
    interrupted_active_close/1,
    concurrent_close_timeouts/1,
    shutdown_escalation/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        concurrent_capacity,
        cleanup_capacity,
        timeout_late_ready,
        cancel_pending,
        holder_death,
        pending_holder_death,
        tls_failures,
        worker_failure,
        startup_worker_failure,
        gun_failure,
        client_close,
        coordinator_normal_exit,
        coordinator_crash,
        application_shutdown,
        root_failure,
        close_shutdown_race,
        stale_events,
        empty_close_marker,
        dead_coordinator_close,
        interrupted_active_close,
        concurrent_close_timeouts,
        shutdown_escalation
    ].

init_per_suite(Config) ->
    {ok, _} = application:ensure_all_started(ssl),
    {ok, _} = application:ensure_all_started(cowboy),
    [{fixture, openai_https_fixture:start()} | Config].

end_per_suite(Config) ->
    openai_https_fixture:stop(proplists:get_value(fixture, Config)).

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    Config.

end_per_testcase(_, _) ->
    application:stop(openai).

concurrent_capacity(Config) ->
    {Client, _} = client(Config),
    Holders = [acquiring(Client, 3000, trust(Config)) || _ <- lists:seq(1, 8)],
    Leases = [lease(H) || H <- Holders],
    ?assertEqual(8, length(lists:usort([maps:get(connection, L) || L <- Leases]))),
    ?assertMatch(
        {error, #{kind := capacity_exceeded}},
        openai_client:acquire(Client, make_ref(), 3000, trust(Config))
    ),
    lists:foreach(fun release/1, Leases),
    lists:foreach(fun finish/1, Holders),
    {ok, Fresh} = openai_client:acquire(Client, make_ref(), 3000, trust(Config)),
    release(Fresh),
    ok = openai:close(Client).

cleanup_capacity(Config) ->
    {Client, Coordinator} = client(Config),
    Leases = [
        begin
            {ok, L} = acquire(Client, Config),
            L
        end
     || _ <- lists:seq(1, 8)
    ],
    [First | Rest] = Leases,
    Worker = maps:get(worker, First),
    true = erlang:suspend_process(Worker),
    Ref = make_ref(),
    Parent = self(),
    spawn(fun() ->
        Parent ! {Ref, openai_client:release(First)}
    end),
    try
        %% A config RPC is a barrier after the release was accepted.
        await_stopping(Coordinator, maps:get(attempt, First)),
        ?assertMatch({error, #{kind := capacity_exceeded}}, acquire(Client, Config))
    after
        true = erlang:resume_process(Worker)
    end,
    ?assertEqual(ok, result(Ref)),
    {ok, Fresh} = acquire(Client, Config),
    release(Fresh),
    lists:foreach(fun release/1, Rest),
    ok = openai:close(Client).

timeout_late_ready(Config) ->
    {Client, Coordinator} = client(Config),
    Gate = registration_gate(Coordinator),
    H = acquiring(Client, 200, trust(Config)),
    {Worker, Gun, Attempt, LeaseRef} = gate(Gate),
    true = erlang:suspend_process(Worker),
    Coordinator ! {release_gate, Gate},
    try
        ?assertMatch({error, #{kind := timeout}}, result(element(3, H))),
        Coordinator ! {connection_ready, Attempt, LeaseRef, Worker, Gun},
        await_stopping(Coordinator, Attempt)
    after
        true = erlang:resume_process(Worker)
    end,
    wait_dead([Worker, Gun]),
    finish(H),
    {ok, Fresh} = acquire(Client, Config),
    release(Fresh),
    ok = openai:close(Client).

cancel_pending(Config) ->
    {Client, Coordinator} = client(Config),
    Gate = registration_gate(Coordinator),
    H = acquiring(Client, 3000, trust(Config)),
    {Worker, Gun, Attempt, _} = gate(Gate),
    true = erlang:suspend_process(Worker),
    Coordinator ! {release_gate, Gate},
    Ref = make_ref(),
    Parent = self(),
    spawn(fun() ->
        Parent ! {Ref, openai_client:cancel(Client, Attempt)}
    end),
    try
        ?assertMatch({error, #{kind := cancelled}}, result(element(3, H)))
    after
        true = erlang:resume_process(Worker)
    end,
    ?assertEqual(ok, result(Ref)),
    wait_dead([Worker, Gun]),
    finish(H),
    ok = openai:close(Client).

holder_death(Config) ->
    {Client, _} = client(Config),
    H = acquiring(Client, 3000, trust(Config)),
    L = lease(H),
    exit(element(1, H), kill),
    wait_dead([maps:get(worker, L), maps:get(connection, L)]),
    {ok, Fresh} = acquire(Client, Config),
    release(Fresh),
    ok = openai:close(Client).

pending_holder_death(Config) ->
    {Client, Coordinator} = client(Config),
    Gate = registration_gate(Coordinator),
    H = acquiring(Client, 3000, trust(Config)),
    {Worker, Gun, _, _} = gate(Gate),
    exit(element(1, H), kill),
    Coordinator ! {release_gate, Gate},
    wait_dead([Worker, Gun]),
    {ok, Fresh} = acquire(Client, Config),
    release(Fresh),
    ok = openai:close(Client).

tls_failures(Config) ->
    {Client, _} = client(Config),
    {ok, Neighbour} = acquire(Client, Config),
    ?assertMatch(
        {error, #{kind := connection_error}},
        openai_client:acquire(Client, make_ref(), 3000, [])
    ),
    Fixture = proplists:get_value(fixture, Config),
    {ok, WrongHost} = openai:with_options(Client, #{base_url => maps:get(wrong_host, Fixture)}),
    ?assertMatch({error, #{kind := connection_error}}, acquire(WrongHost, Config)),
    ?assertEqual(http, maps:get(protocol, gun:info(maps:get(connection, Neighbour)))),
    release(Neighbour),
    ok = openai:close(Client).

gun_failure(Config) ->
    {Client, Coordinator} = client(Config),
    Listener = maps:get(listener, proplists:get_value(fixture, Config)),
    Before = ranch:procs(Listener, connections),
    {ok, A} = acquire(Client, Config),
    Peer = await_peer(Listener, Before, erlang:monotonic_time(millisecond) + 2000),
    {ok, B} = acquire(Client, Config),
    M = monitors([maps:get(worker, A), maps:get(connection, A)]),
    %% Close the remote socket, exercising Gun's disconnect/retry path rather
    %% than just killing its process. retry=0 must terminate the original Gun.
    exit(Peer, kill),
    await_down(M),
    await_count(Coordinator, 1),
    ?assertEqual(http, maps:get(protocol, gun:info(maps:get(connection, B)))),
    release(B),
    ok = openai:close(Client).

startup_worker_failure(Config) ->
    {Client, Coordinator} = client(Config),
    {ok, Neighbour} = acquire(Client, Config),
    Gate = registration_gate(Coordinator),
    H = acquiring(Client, 3000, trust(Config)),
    {Worker, Gun, _, _} = gate(Gate),
    M = monitors([Worker, Gun]),
    %% Kill the opener while Gun init is awaiting registration acknowledgement.
    %% The linked Gun cannot escape registry/monitor accounting or start TLS.
    exit(Worker, kill),
    Coordinator ! {release_gate, Gate},
    ?assertMatch({error, #{kind := connection_error}}, result(element(3, H))),
    await_down(M),
    await_count(Coordinator, 1),
    finish(H),
    ?assertEqual(http, maps:get(protocol, gun:info(maps:get(connection, Neighbour)))),
    release(Neighbour),
    ok = openai:close(Client).

worker_failure(Config) ->
    {Client, Coordinator} = client(Config),
    {ok, A} = acquire(Client, Config),
    {ok, B} = acquire(Client, Config),
    Pids = [maps:get(worker, A), maps:get(connection, A)],
    Monitors = monitors(Pids),
    exit(maps:get(worker, A), kill),
    await_down(Monitors),
    %% Registry barrier: no replacement worker/connection is silently started.
    await_count(Coordinator, 1),
    ?assertEqual(http, maps:get(protocol, gun:info(maps:get(connection, B)))),
    release(B),
    ok = openai:close(Client).

client_close(Config) ->
    {Client, Coordinator} = client(Config),
    #{context := Context} = sys:get_state(Coordinator),
    CoordinatorM = monitor(process, Coordinator),
    {ok, Ready} = acquire(Client, Config),
    Gate = registration_gate(Coordinator),
    H = acquiring(Client, 3000, trust(Config)),
    {Worker, Gun, _, _} = gate(Gate),
    All = monitors([maps:get(worker, Ready), maps:get(connection, Ready), Worker, Gun]),
    true = erlang:suspend_process(Worker),
    Coordinator ! {release_gate, Gate},
    Parent = self(),
    Ref = make_ref(),
    spawn(fun() ->
        Parent ! {Ref, openai:close(Client)}
    end),
    try
        ?assertMatch({error, #{kind := closed}}, result(element(3, H)))
    after
        true = erlang:resume_process(Worker)
    end,
    ?assertEqual(ok, result(Ref)),
    closed_marker(CoordinatorM, Coordinator, Context),
    %% close's ok is after all resources died, not just cancellation admission.
    lists:foreach(
        fun({_, P}) ->
            ?assertEqual(false, is_process_alive(P))
        end,
        All
    ),
    await_down(All),
    finish(H).

empty_close_marker(Config) ->
    {Client, Coordinator} = client(Config),
    #{context := Context} = sys:get_state(Coordinator),
    M = monitor(process, Coordinator),
    ok = openai:close(Client),
    closed_marker(M, Coordinator, Context),
    ok = openai:close(Client).

dead_coordinator_close(Config) ->
    {Client, Coordinator} = client(Config),
    {ok, L} = acquire(Client, Config),
    Worker = maps:get(worker, L),
    Gun = maps:get(connection, L),
    M = monitors([Worker, Gun]),
    true = erlang:suspend_process(Worker),
    try
        ok = gen_server:stop(Coordinator, normal, 1000),
        ok = openai:close(Client),
        ok = openai:close(Client),
        %% noproc is an idempotent no-op, not historical cleanup evidence.
        ?assertEqual({status, suspended}, process_info(Worker, status)),
        ?assertEqual(http, maps:get(protocol, gun:info(Gun)))
    after
        resume_worker(Worker)
    end,
    await_down(M).

interrupted_active_close(Config) ->
    Reasons = [normal, shutdown, {shutdown, {client_closed, make_ref()}}],
    lists:foreach(
        fun(Reason) ->
            interrupted_close(Reason, Config)
        end,
        Reasons
    ).

interrupted_close(Reason, Config) ->
    {Client, Coordinator} = client(Config),
    {ok, L} = acquire(Client, Config),
    Worker = maps:get(worker, L),
    Gun = maps:get(connection, L),
    M = monitors([Worker, Gun]),
    true = erlang:suspend_process(Worker),
    Parent = self(),
    Ref = make_ref(),
    {Caller, CallerM} = spawn_monitor(fun() ->
        Parent ! {Ref, openai:close(Client)}
    end),
    try
        await_state(Coordinator, fun(#{status := Phase}) ->
            Phase =:= closing
        end),
        ok = gen_server:stop(Coordinator, Reason, 1000),
        ?assertMatch({error, #{kind := closed}}, result(Ref)),
        ?assertEqual(http, maps:get(protocol, gun:info(Gun))),
        ok = openai:close(Client)
    after
        resume_worker(Worker)
    end,
    await_down([{CallerM, Caller} | M]).

concurrent_close_timeouts(Config) ->
    {Client, Coordinator} = client(Config),
    #{context := Context} = sys:get_state(Coordinator),
    {ok, L} = acquire(Client, Config),
    Worker = maps:get(worker, L),
    CoordinatorM = monitor(process, Coordinator),
    Resources = monitors([Worker, maps:get(connection, L)]),
    true = erlang:suspend_process(Worker),
    try
        {Gate, First} = close_group(Client, Coordinator),
        ?assertEqual(ready, result(Gate)),
        lists:foreach(
            fun({_, _, Ref} = H) ->
                ?assertMatch(
                    {error, #{
                        kind := timeout,
                        phase := termination,
                        close_state := closing
                    }},
                    result(Ref)
                ),
                finish(H)
            end,
            First
        ),
        %% Earlier callers timed out; accepted closing still owns the resources.
        {NextGate, Next} = close_group(Client, Coordinator),
        ?assertEqual(ready, result(NextGate)),
        true = erlang:resume_process(Worker),
        lists:foreach(
            fun({_, _, Ref} = H) ->
                ?assertEqual(ok, result(Ref)),
                finish(H)
            end,
            Next
        )
    after
        resume_worker_if_suspended(Worker)
    end,
    closed_marker(CoordinatorM, Coordinator, Context),
    await_down(Resources),
    ok = openai:close(Client).

shutdown_escalation(Config) ->
    {Client, _} = client(Config),
    {ok, L} = acquire(Client, Config),
    Gun = maps:get(connection, L),
    GunM = monitor(process, Gun),
    ok = sys:suspend(Gun),
    try
        release(L)
    after
        try
            sys:resume(Gun)
        catch
            _:_ -> ok
        end
    end,
    receive
        {'DOWN', GunM, process, Gun, Reason} -> ?assertEqual(killed, Reason)
    after 5000 -> error(no_escalated_shutdown)
    end,
    ok = openai:close(Client).

closed_marker(Monitor, Coordinator, Context) ->
    receive
        {'DOWN', Monitor, process, Coordinator, Reason} ->
            ?assertEqual({shutdown, {client_closed, Context}}, Reason)
    after 5000 -> error(no_close_marker)
    end.

close_group(Client, Coordinator) ->
    Parent = self(),
    Gate = make_ref(),
    Fun = fun(Count, Event, _) ->
        case Event of
            {out, closing, _, _} ->
                case Count + 1 of
                    4 ->
                        Parent ! {Gate, ready},
                        ok;
                    _ ->
                        ok
                end,
                Count + 1;
            _ ->
                Count
        end
    end,
    ok = sys:install(Coordinator, {Fun, 0}),
    Callers = [
        begin
            Ref = make_ref(),
            {Pid, M} = spawn_monitor(fun() ->
                Parent ! {Ref, openai:close(Client)}
            end),
            {Pid, M, Ref}
        end
     || _ <- lists:seq(1, 4)
    ],
    {Gate, Callers}.

coordinator_normal_exit(Config) ->
    coordinator_exit(normal, Config).

coordinator_crash(Config) ->
    coordinator_exit(kill, Config).

coordinator_exit(Reason, Config) ->
    {Client, Coordinator} = client(Config),
    {Other, _} = client(Config),
    {ok, A} = acquire(Client, Config),
    {ok, B} = acquire(Other, Config),
    M = monitors([Coordinator, maps:get(worker, A), maps:get(connection, A)]),
    case Reason of
        normal -> ok = gen_server:stop(Coordinator, normal, 1000);
        kill -> exit(Coordinator, kill)
    end,
    await_down(M),
    ?assertMatch({ok, _}, openai_client:config(Other)),
    ?assertEqual(http, maps:get(protocol, gun:info(maps:get(connection, B)))),
    release(B),
    ok = openai:close(Other).

application_shutdown(Config) ->
    shutdown(application, Config).

root_failure(Config) ->
    shutdown(root, Config).

shutdown(Mode, Config) ->
    {Client, Coordinator} = client(Config),
    {ok, A} = acquire(Client, Config),
    Gate = registration_gate(Coordinator),
    H = acquiring(Client, 3000, trust(Config)),
    {Worker, Gun, _, _} = gate(Gate),
    M = monitors([Coordinator, maps:get(worker, A), maps:get(connection, A), Worker, Gun]),
    true = erlang:suspend_process(Worker),
    Coordinator ! {release_gate, Gate},
    try
        try
            case Mode of
                application ->
                    ok = application:stop(openai);
                root ->
                    Root = whereis(openai_sup),
                    RootM = monitor(process, Root),
                    exit(Root, kill),
                    await_down([{RootM, Root}])
            end
        after
            resume_worker(Worker)
        end,
        await_down(M)
    after
        _ = application:stop(openai),
        {ok, _} = application:ensure_all_started(openai)
    end,
    _ = result(element(3, H)),
    finish(H),
    ?assertMatch({error, #{kind := closed}}, openai_client:config(Client)).

close_shutdown_race(Config) ->
    {Client, Coordinator} = client(Config),
    {ok, L} = acquire(Client, Config),
    Worker = maps:get(worker, L),
    true = erlang:suspend_process(Worker),
    Parent = self(),
    Ref = make_ref(),
    M = monitors([Worker, maps:get(connection, L)]),
    spawn(fun() ->
        Parent ! {Ref, openai:close(Client)}
    end),
    try
        await_state(Coordinator, fun(#{status := Phase}) ->
            Phase =:= closing
        end),
        ok = application:stop(openai),
        %% A shutdown DOWN is not the explicit close's cleanup acknowledgement.
        ?assertMatch({error, #{kind := closed}}, result(Ref)),
        await_down(M)
    after
        resume_worker(Worker),
        _ = application:stop(openai),
        {ok, _} = application:ensure_all_started(openai)
    end.

stale_events(Config) ->
    {Client, Coordinator} = client(Config),
    {ok, Old} = acquire(Client, Config),
    release(Old),
    {ok, Fresh} = acquire(Client, Config),
    Coordinator !
        {connection_ready, maps:get(attempt, Old), maps:get(lease, Old), maps:get(worker, Old),
            maps:get(connection, Old)},
    Coordinator !
        {connection_ready, maps:get(attempt, Fresh), maps:get(lease, Old), maps:get(worker, Old),
            maps:get(connection, Old)},
    Coordinator ! {connect_timeout, maps:get(attempt, Fresh), maps:get(lease, Old)},
    ?assertEqual(ok, openai_client:cancel(Client, maps:get(attempt, Old))),
    ?assertEqual(ok, openai_client:release(Old)),
    ?assertEqual(ok, openai_client:release(Old#{attempt := maps:get(attempt, Fresh)})),
    ?assertEqual(http, maps:get(protocol, gun:info(maps:get(connection, Fresh)))),
    await_count(Coordinator, 1),
    release(Fresh),
    ok = openai:close(Client).

client(Config) ->
    Fixture = proplists:get_value(fixture, Config),
    Before = children(),
    {ok, Client} = openai:new(#{api_key => <<"fixture-key">>, base_url => maps:get(url, Fixture)}),
    [Coordinator] = children() -- Before,
    {Client, Coordinator}.

children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].

trust(Config) ->
    maps:get(cacerts, proplists:get_value(fixture, Config)).

acquire(Client, Config) ->
    openai_client:acquire(Client, make_ref(), 3000, trust(Config)).

-spec release(openai_client:lease()) -> ok.
release(Lease) ->
    M = monitors([maps:get(worker, Lease), maps:get(connection, Lease)]),
    ok = openai_client:release(Lease),
    lists:foreach(
        fun({_, P}) ->
            ?assertEqual(false, is_process_alive(P))
        end,
        M
    ),
    await_down(M).

acquiring(Client, Timeout, Trust) ->
    Parent = self(),
    Ref = make_ref(),
    Attempt = make_ref(),
    {Pid, M} = spawn_monitor(fun() ->
        Parent ! {Ref, openai_client:acquire(Client, Attempt, Timeout, Trust)},
        receive
            finish -> ok
        end
    end),
    {Pid, M, Ref}.

lease({_, _, Ref}) ->
    {ok, L} = result(Ref),
    L.

finish({Pid, M, _}) ->
    Pid ! finish,
    await_down([{M, Pid}]).

result(Ref) ->
    receive
        {Ref, Value} -> Value
    after 5000 -> error(no_result)
    end.

monitors(Pids) ->
    [{monitor(process, P), P} || P <- Pids].

wait_dead(Pids) ->
    await_down(monitors(Pids)).

resume_worker(Pid) ->
    try erlang:resume_process(Pid) of
        true -> ok
    catch
        error:badarg ->
            %% Application teardown may have already terminated the suspended worker.
            ?assertEqual(false, is_process_alive(Pid))
    end.

resume_worker_if_suspended(Pid) ->
    case process_info(Pid, status) of
        {status, suspended} -> resume_worker(Pid);
        _ -> ok
    end.

await_down(Monitors) ->
    lists:foreach(
        fun({M, P}) ->
            receive
                {'DOWN', M, process, P, _} -> ok
            after 5000 -> error({process_still_alive, P})
            end
        end,
        Monitors
    ).

%% OTP debug gate stops after Gun registration, before its init is acknowledged.
%% No sleeps, production hooks or parallel TLS server are needed.
registration_gate(Coordinator) ->
    Parent = self(),
    Gate = make_ref(),
    Fun = fun(DebugState, Event, _) ->
        case Event of
            {out, ok, _, #{connections := Entries}} when DebugState =:= waiting ->
                Pending = [
                    {A, E}
                 || {A, #{phase := connecting, gun := G} = E} <-
                        maps:to_list(Entries),
                    is_pid(G)
                ],
                case Pending of
                    [{Attempt, Entry} | _] ->
                        Parent !
                            {Gate, {
                                maps:get(worker, Entry),
                                maps:get(gun, Entry),
                                Attempt,
                                maps:get(lease, Entry)
                            }},
                        receive
                            {release_gate, Gate} -> done
                        after 5000 -> exit(registration_gate_timeout)
                        end;
                    [] ->
                        DebugState
                end;
            _ ->
                DebugState
        end
    end,
    ok = sys:install(Coordinator, {Fun, waiting}),
    Gate.

gate(Gate) ->
    result(Gate).

await_stopping(Coordinator, Attempt) ->
    await_state(Coordinator, fun(#{connections := E}) ->
        case maps:find(Attempt, E) of
            {ok, #{phase := stopping}} -> true;
            _ -> false
        end
    end).

await_count(Coordinator, Count) ->
    await_state(Coordinator, fun(#{connections := E}) ->
        map_size(E) =:= Count
    end).

await_state(Coordinator, Predicate) ->
    await_state(Coordinator, Predicate, erlang:monotonic_time(millisecond) + 2000).

await_state(Coordinator, Predicate, Deadline) ->
    State = sys:get_state(Coordinator),
    case Predicate(State) of
        true ->
            ok;
        false ->
            ?assert(erlang:monotonic_time(millisecond) < Deadline),
            erlang:yield(),
            await_state(Coordinator, Predicate, Deadline)
    end.

await_peer(Listener, Before, Deadline) ->
    case ranch:procs(Listener, connections) -- Before of
        [Peer] ->
            Peer;
        _ ->
            ?assert(erlang:monotonic_time(millisecond) < Deadline),
            erlang:yield(),
            await_peer(Listener, Before, Deadline)
    end.
