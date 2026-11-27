%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_timeout_SUITE).

-moduledoc "Phase and optional total timeouts against the existing HTTPS fixtures.".

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([admission/1]).
-export([read_lifecycle/1]).
-export([
    options/1,
    precedence/1,
    zero/1,
    read_progress/1,
    read_noise/1,
    total_progress/1,
    disabled_callback/1,
    disabled_connect/1,
    connect_timeout/1,
    connect_cancel/1,
    proxy_read/1,
    lifecycle/1,
    direct_write/1,
    direct_write_unwind/1,
    redirects/1
]).

suite() ->
    %% disabled_connect deliberately exceeds the removed 30-second SDK cap.
    [{timetrap, {seconds, 60}}].

all() ->
    [
        options,
        precedence,
        zero,
        read_progress,
        read_noise,
        total_progress,
        disabled_callback,
        admission,
        disabled_connect,
        connect_timeout,
        connect_cancel,
        proxy_read,
        lifecycle,
        read_lifecycle,
        direct_write,
        direct_write_unwind,
        redirects
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    F = openai_https_fixture:start(#{observer => self()}),
    [{fixture, F} | Config].

end_per_testcase(_, Config) ->
    ok = application:stop(openai),
    ok = openai_https_fixture:stop(fixture(Config)).

options(Config) ->
    with_client(Config, #{}, fun(C, _) ->
        {ok, Base} = openai_client:config(C),
        ?assertEqual(openai_timeout:default(), maps:get(timeout, Base)),
        ?assertEqual(null, maps:get(total_timeout_ms, Base)),
        {ok, A} = openai:with_options(C, #{timeout => 12345, total_timeout_ms => 23456}),
        {ok, B} = openai:with_options(A, #{timeout => undefined, total_timeout_ms => undefined}),
        {ok, BC} = openai_client:config(B),
        ?assertEqual(12345, maps:get(timeout, BC)),
        ?assertEqual(23456, maps:get(total_timeout_ms, BC)),
        M = phases(11, 22, 33, 44),
        {ok, D} = openai:with_options(B, #{timeout => M, total_timeout_ms => null}),
        {ok, DC} = openai_client:config(D),
        ?assertEqual(M, maps:get(timeout, DC)),
        ?assertEqual(null, maps:get(total_timeout_ms, DC)),
        {ok, Base} = openai_client:config(C),
        lists:foreach(
            fun(Bad) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai:new((client_options(fixture(Config)))#{timeout => Bad})
                ),
                ?assertMatch(
                    {error, #{kind := invalid_argument}}, openai:with_options(C, #{timeout => Bad})
                )
            end,
            [-1, 1.5, true, omit, #{read => 10}, M#{extra => 1}, M#{write => <<"private">>}]
        ),
        {ok, Unbounded} = openai:with_options(C, #{timeout => null}),
        {ok, Huge} = openai:with_options(Unbounded, #{total_timeout_ms => 1 bsl 40}),
        ?assertMatch({ok, #{status := 200}}, call(Huge, <<"/models">>, #{})),
        _ = observed()
    end).

precedence(Config) ->
    with_client(Config, #{timeout => 0, total_timeout_ms => 0}, fun(C, _) ->
        {ok, D} = openai:with_options(C, #{timeout => null, total_timeout_ms => null}),
        ?assertMatch({ok, #{status := 200}}, call(D, <<"/models">>, #{})),
        _ = observed(),
        ?assertMatch({error, #{kind := timeout, phase := total}}, call(C, <<"/models">>, #{})),
        ?assertMatch(
            {error, #{kind := timeout, phase := write}},
            call(C, <<"/models">>, #{timeout => undefined, total_timeout_ms => null})
        ),
        ?assertMatch(
            {ok, #{status := 200}},
            call(
                C,
                <<"/models">>,
                #{timeout => null, timeout_ms => 1000}
            )
        ),
        _ = observed()
    end).

zero(Config) ->
    Counts = atomics:new(1, []),
    Provider = fun() ->
        atomics:add(Counts, 1, 1),
        <<"fake-test-key">>
    end,
    lists:foreach(
        fun(Phase) ->
            with_client(Config, #{timeout => null, api_key => Provider}, fun(C, Coordinator) ->
                Before = atomics:get(Counts, 1),
                T = (phases(null, null, null, null))#{Phase := 0},
                ?assertMatch(
                    {error, #{kind := timeout, phase := Phase}},
                    call(C, <<"/models">>, #{timeout => T})
                ),
                ?assertEqual(Before + 1, atomics:get(Counts, 1)),
                ?assertEqual(0, map_size(maps:get(connections, sys:get_state(Coordinator)))),
                ?assertMatch({ok, #{status := 200}}, call(C, <<"/models">>, #{})),
                _ = observed()
            end)
        end,
        [connect, write, read]
    ),
    with_client(Config, #{api_key => Provider}, fun(C, _) ->
        Before = atomics:get(Counts, 1),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            call(
                C,
                <<"/models">>,
                #{timeout_ms => 1, total_timeout_ms => null}
            )
        ),
        ?assertMatch(
            {error, #{kind := timeout, phase := total}}, call(C, <<"/models">>, #{timeout_ms => 0})
        ),
        ?assertEqual(Before, atomics:get(Counts, 1))
    end).

admission(Config) ->
    _ = with_client(Config, #{timeout => null, total_timeout_ms => 80}, fun(C, Co) ->
        ok = sys:suspend(Co),
        try
            H = async(C, <<"/models">>, #{}),
            %% Admission is unknown until Co resumes: cleanup is unconfirmed.
            ?assertMatch({error, #{kind := cleanup_timeout}}, result(H))
        after
            ok = sys:resume(Co)
        end,
        ?assertEqual(#{}, maps:get(connections, sys:get_state(Co))),
        ?assertEqual(#{}, maps:get(requests, sys:get_state(Co))),
        ?assertMatch({ok, #{status := 200}}, call(C, <<"/models">>, #{total_timeout_ms => null})),
        _ = observed()
    end),
    with_client(Config, #{timeout => phases(null, null, null, 0)}, fun(C, Co) ->
        ok = sys:suspend(Co),
        H = {Owner, _, _} = async(C, <<"/models">>, #{}),
        try
            timer_event(1200),
            receive
                {http_result, Owner, _} -> error(hidden_admission_limit)
            after 0 -> ok
            end
        after
            ok = sys:resume(Co)
        end,
        ?assertMatch({ok, #{status := 200}}, result(H)),
        _ = observed()
    end).

read_progress(Config) ->
    with_client(Config, #{timeout => phases(null, 200, null, 1)}, fun(C, _) ->
        H = async(C, <<"/chunks">>, #{}),
        _ = observed(),
        Handler = stream(),
        %% The total transfer exceeds one read budget; every gap is shorter.
        lists:foreach(
            fun(N) ->
                timer_event(60),
                Handler ! {chunk, integer_to_binary(N)},
                barrier(Handler)
            end,
            lists:seq(1, 6)
        ),
        Handler ! {finish, <<"done">>},
        ?assertMatch({ok, #{body := <<"123456done">>}}, result(H))
    end).

read_noise(Config) ->
    with_client(Config, #{timeout => phases(null, 180, null, null)}, fun(C, Coordinator) ->
        H = async(C, <<"/hold">>, #{}),
        _ = observed(),
        Driver = driver(Coordinator),
        {ok, NeighborClient} = openai:with_options(C, #{timeout => null}),
        Neighbor = async(NeighborClient, <<"/hold">>, #{}),
        {NeighborHandler, _} = observed(),
        lists:foreach(
            fun(N) ->
                _ = erlang:send_after(N * 30, Driver, irrelevant_service_message)
            end,
            lists:seq(1, 12)
        ),
        ?assertMatch({error, #{kind := timeout, phase := read}}, result(H)),
        NeighborHandler ! release,
        ?assertMatch({ok, #{body := <<"released">>}}, result(Neighbor)),
        ?assertMatch({ok, #{status := 200}}, call(C, <<"/models">>, #{})),
        _ = observed()
    end).

total_progress(Config) ->
    with_client(Config, #{timeout => null, total_timeout_ms => 220}, fun(C, _) ->
        H = async(C, <<"/chunks">>, #{}),
        _ = observed(),
        Handler = stream(),
        lists:foreach(
            fun(T) ->
                _ = erlang:send_after(T, Handler, {chunk, <<"x">>})
            end,
            [50, 100, 150]
        ),
        ?assertMatch({error, #{kind := timeout, phase := total}}, result(H))
    end).

disabled_callback(Config) ->
    Parent = self(),
    Provider = fun() ->
        Parent ! {provider, self()},
        receive
            key -> <<"fake-test-key">>
        end
    end,
    with_client(Config, #{api_key => Provider, timeout => null}, fun(C, Coordinator) ->
        H = async(C, <<"/models">>, #{}),
        P = provider(),
        M = monitor(process, P),
        ?assertEqual(0, map_size(maps:get(connections, sys:get_state(Coordinator)))),
        timer_event(5100),
        ?assert(is_process_alive(P)),
        {ok, Neighbor} = openai:with_options(C, #{api_key => <<"fake-test-key">>}),
        ?assertMatch({ok, #{status := 200}}, call(Neighbor, <<"/models">>, #{})),
        _ = observed(),
        P ! key,
        ?assertMatch({ok, #{status := 200}}, result(H)),
        down(M, P),
        _ = observed()
    end).

disabled_connect(Config) ->
    with_proxy(Config, #{hold_handshake => true}, fun(C, Coordinator, _) ->
        H = async(C, <<"/models">>, #{}),
        Server = tls_waiting(),
        Resources = resources(Coordinator),
        timer_event(31000),
        ?assert(
            lists:all(
                fun({Pid, _}) ->
                    is_process_alive(Pid)
                end,
                Resources
            )
        ),
        Server ! proceed_tls,
        ?assertMatch({ok, #{status := 200}}, result(H)),
        _ = observed(),
        ok = openai:close(C),
        downs(Resources)
    end).

connect_timeout(Config) ->
    with_proxy(Config, #{hold_handshake => true}, fun(C, Coordinator, _) ->
        H = async(C, <<"/models">>, #{timeout => phases(180, null, null, null)}),
        _ = tls_waiting(),
        Resources = resources(Coordinator),
        [#{gun := Gun, worker := Worker}] = maps:values(
            maps:get(connections, sys:get_state(Coordinator))
        ),
        GunMonitor = monitor(process, Gun),
        true = erlang:suspend_process(Worker),
        try
            %% Native TLS timeout reaches the coordinator before the suspended
            %% worker can classify it. Gun DOWN alone must not win that race.
            down(GunMonitor, Gun),
            [Pending] = maps:values(maps:get(connections, sys:get_state(Coordinator))),
            ?assertNotEqual(undefined, maps:get(from, Pending))
        after
            true = erlang:resume_process(Worker)
        end,
        ?assertMatch({error, #{kind := timeout, phase := connect}}, result(H)),
        downs(Resources)
    end).

connect_cancel(Config) ->
    with_proxy(Config, #{hold_handshake => true}, fun(C, Coordinator, _) ->
        H = async(C, <<"/models">>, #{}),
        _ = tls_waiting(),
        Resources = resources(Coordinator),
        ok = openai_http:cancel(C, element(3, H)),
        ?assertMatch({error, #{kind := cancelled}}, result(H)),
        downs(Resources)
    end).

proxy_read(Config) ->
    with_proxy(Config, #{hold => true}, fun(C, Coordinator, _) ->
        H = async(C, <<"/models">>, #{timeout => phases(null, 180, null, null)}),
        receive
            {fixture_connect, _, true} -> ok
        after 3000 -> error(no_connect)
        end,
        Resources = resources(Coordinator),
        ?assertMatch({error, #{kind := timeout, phase := read}}, result(H)),
        downs(Resources)
    end).

lifecycle(Config) ->
    lists:foreach(
        fun(Action) ->
            Parent = self(),
            PFun = fun() ->
                Parent ! {provider, self()},
                receive
                    never -> <<"fake">>
                end
            end,
            with_client(Config, #{api_key => PFun, timeout => null}, fun(C, Coordinator) ->
                H = {Owner, OwnerM, Ref} = async(C, <<"/models">>, #{}),
                P = provider(),
                PM = monitor(process, P),
                Driver = driver(Coordinator),
                DM = monitor(process, Driver),
                case Action of
                    cancel -> ok = openai_http:cancel(C, Ref);
                    owner -> exit(Owner, kill);
                    client -> ok = openai:close(C);
                    driver -> exit(Driver, kill);
                    application -> ok = application:stop(openai)
                end,
                down(PM, P),
                down(DM, Driver),
                case Action of
                    owner -> down(OwnerM, Owner);
                    _ -> ?assertMatch({error, _}, result(H))
                end,
                {ok, _} = application:ensure_all_started(openai)
            end)
        end,
        [cancel, owner, client, driver, application]
    ).

read_lifecycle(Config) ->
    lists:foreach(
        fun(Action) ->
            with_client(Config, #{timeout => null}, fun(C, Coordinator) ->
                H = {Owner, OwnerM, Ref} = async(C, <<"/hold">>, #{}),
                {Handler, #{connection := Server}} = observed(),
                Driver = driver(Coordinator),
                CoMonitor = monitor(process, Coordinator),
                Resources =
                    resources(Coordinator) ++
                        [{P, monitor(process, P)} || P <- [Driver, Handler, Server]],
                case Action of
                    cancel ->
                        ok = openai_http:cancel(C, Ref);
                    owner ->
                        exit(Owner, kill);
                    client ->
                        case openai:close(C) of
                            ok ->
                                ok;
                            {error, #{
                                kind := timeout, phase := termination, close_state := closing
                            }} ->
                                ok
                        end;
                    driver ->
                        exit(Driver, kill);
                    application ->
                        ok = application:stop(openai)
                end,
                case Action of
                    owner -> down(OwnerM, Owner);
                    _ -> ?assertMatch({error, _}, result(H))
                end,
                downs(Resources),
                _ =
                    case Action of
                        client -> down(CoMonitor, Coordinator);
                        application -> down(CoMonitor, Coordinator);
                        _ -> demonitor(CoMonitor, [flush])
                    end,
                {ok, _} = application:ensure_all_started(openai),
                case Action of
                    client ->
                        ?assertMatch({error, #{kind := closed}}, call(C, <<"/models">>, #{}));
                    application ->
                        ?assertMatch({error, #{kind := closed}}, call(C, <<"/models">>, #{}));
                    _ ->
                        ?assertMatch({ok, #{status := 200}}, call(C, <<"/models">>, #{})),
                        _ = observed()
                end
            end)
        end,
        [cancel, owner, client, driver, application]
    ).

direct_write(Config) ->
    direct_write(Config, normal).

direct_write_unwind(Config) ->
    lists:foreach(
        fun(Outcome) ->
            ?assertError(injected_direct_write_assertion, direct_write(Config, Outcome))
        end,
        [setup_unwind, unwind]
    ).

direct_write(Config, Outcome) ->
    with_client(Config, #{timeout => phases(null, null, 180, null)}, fun(C, Coordinator) ->
        ?assertEqual({ok, 200}, direct_write_outcome(call(C, <<"/models">>, #{}))),
        {_, #{connection := Server}} = observed(),
        [#{gun := Gun, worker := Worker}] = maps:values(
            maps:get(connections, sys:get_state(Coordinator))
        ),
        #{socket := Socket} = gun:info(Gun),
        ?assertMatch({ok, _}, ssl:connection_information(Socket)),
        {monitored_by, Watchers} = process_info(Gun, monitored_by),
        [Receiver] = [P || P <- Watchers, tls_receiver(P)],
        {dictionary, Dictionary} = process_info(Receiver, dictionary),
        [Supervisor | _] = proplists:get_value('$ancestors', Dictionary),
        [Sender] = [
            P
         || {_, P, _, Modules} <- supervisor:which_children(Supervisor),
            is_pid(P),
            lists:member(tls_sender, Modules)
        ],
        Resources = resources(Coordinator),
        TLSResources = [
            {Role, P, monitor(process, P)}
         || {Role, P} <- [{receiver, Receiver}, {sender, Sender}, {server, Server}]
        ],
        {match_spec, SslPattern} = erlang:trace_info({ssl, send, 2}, match_spec),
        {match_spec, SendPattern} = erlang:trace_info(send, match_spec),
        %% Gate the caller so every assertion after suspension has an unwind path,
        %% including trace setup. No request may race ahead of the blocking setup.
        H = direct_write_owner(C),
        try
            true = erlang:suspend_process(Sender),
            try
                case Outcome of
                    setup_unwind -> error(injected_direct_write_assertion);
                    _ -> ok
                end,
                _ = erlang:trace_pattern({ssl, send, 2}, true, [local]),
                _ = erlang:trace_pattern(send, [{['_', stop], [], []}], []),
                1 = erlang:trace(Coordinator, true, [send, {tracer, self()}]),
                1 = erlang:trace(Gun, true, [call, arity, running, {tracer, self()}]),
                element(1, H) ! start,
                receive
                    {trace, Gun, call, {ssl, send, 2}} -> ok
                after 3000 -> error(no_transport_send)
                end,
                send_blocked(Gun),
                case Outcome of
                    unwind -> error(injected_direct_write_assertion);
                    normal -> ok
                end,
                1 = erlang:trace(Gun, false, [running, call]),
                receive
                    {trace, Coordinator, send, stop, Worker} -> ok
                after 2500 -> error(no_write_timeout_cleanup)
                end,
                ?assertEqual({error, timeout, write}, direct_write_outcome(result(H))),
                downs(Resources),
                %% Runtime evidence ends here. Resume, test-lease cancellation
                %% and explicit TLS close happen only in the following teardown.
                tls_diagnostics(runtime_proof_complete, TLSResources)
            after
                try
                    _ = erlang:trace_pattern({ssl, send, 2}, SslPattern, [local]),
                    _ = erlang:trace_pattern(send, SendPattern, []),
                    stop_tracing(Coordinator),
                    stop_tracing(Gun)
                after
                    %% Resume alone does not close a TLS connection. It may also
                    %% run the queued send after its Gun caller has already died.
                    try
                        resume_sender(Sender)
                    after
                        tls_diagnostics(test_teardown, TLSResources),
                        try
                            %% On unwind Gun can still own the socket. Quiesce
                            %% this test's leases through the existing SDK owner.
                            cancel_direct_write_connections(C, Coordinator)
                        after
                            case ssl:close(Socket, 0) of
                                ok ->
                                    ok;
                                {error, closed} ->
                                    ok;
                                {error, _} ->
                                    error({test_tls_close_failed, tls_summary(TLSResources)})
                            end,
                            tls_downs(TLSResources)
                        end
                    end
                end
            end
        after
            try
                finish_direct_write_owner(H)
            after
                lists:foreach(
                    fun({_, M}) ->
                        demonitor(M, [flush])
                    end,
                    Resources
                )
            end
        end,
        ?assertEqual({ok, 200}, direct_write_outcome(call(C, <<"/models">>, #{}))),
        _ = observed(),
        ok
    end).

direct_write_outcome({ok, #{status := Status}}) ->
    {ok, Status};
direct_write_outcome({error, #{kind := Kind} = Error}) ->
    {error, Kind, maps:get(phase, Error, undefined)};
direct_write_outcome(_) ->
    invalid_result.

cancel_direct_write_connections(Client, Coordinator) ->
    try sys:get_state(Coordinator) of
        #{connections := Connections} ->
            lists:foreach(
                fun(Attempt) ->
                    ok = openai_client:cancel(Client, Attempt)
                end,
                maps:keys(Connections)
            )
    catch
        exit:{noproc, _} -> ok
    end.

direct_write_owner(C) ->
    Parent = self(),
    Ref = make_ref(),
    {Pid, Monitor} = spawn_monitor(fun() ->
        receive
            start ->
                Result = openai_http:request(
                    C,
                    #{
                        ref => Ref, method => post, path => <<"/upload">>, body => <<"fake body">>
                    },
                    #{}
                ),
                Parent ! {http_result, self(), Result},
                receive
                    finish -> ok
                end;
            finish ->
                ok
        end
    end),
    {Pid, Monitor, Ref}.

finish_direct_write_owner({Pid, OriginalMonitor, _}) ->
    Monitor = monitor(process, Pid),
    Pid ! finish,
    down(Monitor, Pid),
    demonitor(OriginalMonitor, [flush]),
    receive
        {http_result, Pid, _} -> ok
    after 0 -> ok
    end.

stop_tracing(Pid) ->
    try erlang:trace(Pid, false, [all]) of
        _ -> ok
    catch
        error:badarg ->
            case process_info(Pid, status) of
                undefined -> ok;
                _ -> error(trace_cleanup_failed)
            end
    end.

resume_sender(Pid) ->
    try erlang:resume_process(Pid) of
        true -> ok
    catch
        error:badarg ->
            case process_info(Pid, status) of
                undefined -> ok;
                _ -> error({sender_resume_failed, tls_resource(sender, Pid)})
            end
    end.

tls_downs(Resources) ->
    lists:foreach(
        fun({Role, Pid, Monitor}) ->
            receive
                {'DOWN', Monitor, process, Pid, _} -> ok
            after 4000 ->
                error({tls_resource_still_alive, tls_resource(Role, Pid), tls_summary(Resources)})
            end
        end,
        Resources
    ).

tls_diagnostics(Stage, Resources) ->
    io:format("TLS test ~p: ~p~n", [Stage, tls_summary(Resources)]).

tls_summary(Resources) ->
    [tls_resource(Role, Pid) || {Role, Pid, _} <- Resources].

tls_resource(Role, Pid) ->
    case process_info(Pid, [status, current_function]) of
        undefined ->
            #{
                role => Role,
                pid => Pid,
                alive => false,
                status => undefined,
                current_function => undefined
            };
        Info ->
            #{
                role => Role,
                pid => Pid,
                alive => true,
                status => proplists:get_value(status, Info),
                current_function => proplists:get_value(current_function, Info)
            }
    end.

tls_receiver(Pid) ->
    case proc_lib:initial_call(Pid) of
        {tls_connection, _, _} -> true;
        {tls_connection_1_3, _, _} -> true;
        {ssl_gen_statem, _, _} -> true;
        _ -> false
    end.

send_blocked(Gun) ->
    receive
        {trace, Gun, out, _} ->
            case process_info(Gun, [status, current_stacktrace]) of
                [{status, waiting}, {current_stacktrace, Stack}] ->
                    case
                        lists:any(
                            fun({M, F, _, _}) ->
                                M =:= gun_http andalso F =:= send_request
                            end,
                            Stack
                        )
                    of
                        true -> ok;
                        false -> send_blocked(Gun)
                    end;
                _ ->
                    send_blocked(Gun)
            end;
        {trace, Gun, in, _} ->
            send_blocked(Gun)
    after 2500 -> error(blocked_send_not_observed)
    end.

redirects(Config) ->
    Location = <<(maps:get(url, fixture(Config)))/binary, "v1/hold">>,
    Step = #{
        response => #{
            status => 302,
            headers => #{<<"location">> => Location},
            body => <<>>
        }
    },
    F = openai_https_fixture:start(#{observer => self(), routes => #{<<"/v1/start">> => [Step]}}),
    Scenario = maps:get(scenario, F),
    try
        with_client(Config, #{timeout => null, total_timeout_ms => 650}, fun(C, _) ->
            {ok, D} = openai:with_options(C, #{
                base_url => <<(maps:get(url, F))/binary, "v1">>,
                tls => #{cacerts => maps:get(cacerts, F) ++ maps:get(cacerts, fixture(Config))}
            }),
            ok = sys:suspend(Scenario),
            H = async(D, <<"/start">>, #{}),
            _ = observed(),
            timer_event(350),
            ok = sys:resume(Scenario),
            {Handler, _} = observed(),
            _ = erlang:send_after(350, Handler, release),
            %% Both hops fit separately; their sum must use the original cap.
            ?assertMatch({error, #{kind := timeout, phase := total}}, result(H)),
            ok = openai_https_fixture:assert_complete(F)
        end)
    after
        try
            sys:resume(Scenario)
        catch
            exit:_ -> ok
        end,
        ok = openai_https_fixture:stop(F)
    end.

phases(C, R, W, P) ->
    #{connect => C, read => R, write => W, pool => P}.

fixture(Config) ->
    proplists:get_value(fixture, Config).

client_options(F) ->
    #{
        max_retries => 0,
        api_key => <<"fake-test-key">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        trust_env => false,
        tls => #{cacerts => maps:get(cacerts, F)}
    }.

with_client(Config, Options, Fun) ->
    Before = children(),
    {ok, C} = openai:new(maps:merge(client_options(fixture(Config)), Options)),
    [Coordinator] = children() -- Before,
    try
        Fun(C, Coordinator)
    after
        _ = openai:close(C)
    end.

children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].

with_proxy(Config, ProxyOptions, Fun) ->
    F = fixture(Config),
    Proxy = openai_https_fixture:start(#{
        observer => self(),
        proxy =>
            maps:merge(#{target => maps:get(url, F)}, ProxyOptions)
    }),
    try
        with_client(
            Config,
            #{
                timeout => null,
                proxy => #{
                    url => maps:get(url, Proxy),
                    tls => #{cacerts => maps:get(cacerts, Proxy)}
                }
            },
            fun(C, Co) ->
                Fun(C, Co, Proxy)
            end
        )
    after
        ok = openai_https_fixture:stop(Proxy)
    end.

call(C, Path, Options) ->
    openai_http:request(C, #{ref => make_ref(), method => get, path => Path}, Options).

async(C, Path, Options) ->
    async_request(C, #{ref => make_ref(), method => get, path => Path}, Options).

async_request(C, #{ref := Ref} = Request, Options) ->
    Parent = self(),
    {P, M} = spawn_monitor(fun() ->
        Result = openai_http:request(C, Request, Options),
        Parent ! {http_result, self(), Result},
        receive
            finish -> ok
        end
    end),
    {P, M, Ref}.

result({P, M, _}) ->
    receive
        {http_result, P, R} ->
            ?assertEqual({messages, []}, process_info(P, messages)),
            P ! finish,
            down(M, P),
            R
    after 5000 -> error(no_result)
    end.

observed() ->
    receive
        {fixture_request, H, Info} -> {H, Info}
    after 3000 -> error(no_observation)
    end.

stream() ->
    receive
        {fixture_stream, H} -> H
    after 3000 -> error(no_stream)
    end.

provider() ->
    receive
        {provider, P} -> P
    after 3000 -> error(no_provider)
    end.

tls_waiting() ->
    receive
        {fixture_tls_waiting, P} -> P
    after 3000 -> error(no_tls_handshake)
    end.

timer_event(Ms) ->
    T = erlang:start_timer(Ms, self(), clock_barrier),
    receive
        {timeout, T, clock_barrier} -> ok
    end.

barrier(H) ->
    R = make_ref(),
    H ! {barrier, R, self()},
    receive
        {fixture_waiting, H, R} -> ok
    after 2000 -> error(no_barrier)
    end.

driver(Coordinator) ->
    [#{pid := P}] = maps:values(maps:get(requests, sys:get_state(Coordinator))),
    P.

resources(Coordinator) ->
    Entries = maps:values(maps:get(connections, sys:get_state(Coordinator))),
    [
        {P, monitor(process, P)}
     || P <- lists:usort(
            lists:flatmap(
                fun(E) ->
                    [Pid || K <- [worker, gun], Pid <- [maps:get(K, E)], is_pid(Pid)]
                end,
                Entries
            )
        )
    ].

downs(Resources) ->
    lists:foreach(
        fun({P, M}) ->
            down(M, P)
        end,
        Resources
    ).

down(M, P) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 4000 -> error(resource_still_alive)
    end.
