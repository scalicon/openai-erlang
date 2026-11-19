%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_https_fixture_SUITE).
-moduledoc "Strict HTTPS scenarios, request assertions and independent fixture lifecycle.".
-include_lib("stdlib/include/assert.hrl").
-export([all/0, suite/0, init_per_suite/1, end_per_suite/1]).
-export([
    response_and_assertions/1,
    sequence/1,
    diagnostics/1,
    strict_routes/1,
    parallel_isolation/1,
    stop_cleanup/1,
    listener_cleanup/1,
    cleanup_race/1
]).

suite() -> [{timetrap, {seconds, 30}}].
all() ->
    [
        response_and_assertions,
        sequence,
        diagnostics,
        strict_routes,
        parallel_isolation,
        stop_cleanup,
        listener_cleanup,
        cleanup_race
    ].
init_per_suite(Config) ->
    {ok, _} = application:ensure_all_started(gun),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.
end_per_suite(_) -> ok.

response_and_assertions(_) ->
    Body = <<0, 255, "response">>,
    Step = (step(201, Body))#{
        expect => #{
            method => <<"POST">>,
            query => <<"tag=a&tag=b">>,
            headers => #{<<"authorization">> => <<"Bearer fake-key">>, <<"x-test">> => <<"value">>},
            body => <<"request">>
        }
    },
    with_fixture(#{routes => #{<<"/example">> => [Step]}, observer => self()}, fun(F) ->
        with_connection(F, fun(P) ->
            {201, Headers, Body} = request(
                P,
                <<"POST">>,
                <<"/example?tag=a&tag=b">>,
                [{<<"authorization">>, <<"Bearer fake-key">>}, {<<"x-test">>, <<"value">>}],
                <<"request">>
            ),
            ?assertEqual(
                <<"application/octet-stream">>,
                proplists:get_value(<<"content-type">>, Headers)
            ),
            receive
                {fixture_request, _, #{
                    method := <<"POST">>,
                    path := <<"/example">>,
                    query := <<"tag=a&tag=b">>,
                    body := <<"request">>,
                    headers := Observed
                }} ->
                    ?assertEqual(true, maps:is_key(<<"x-test">>, Observed))
            after 2000 -> error(no_request_observation)
            end
        end),
        ok = openai_https_fixture:assert_complete(F)
    end).

sequence(_) ->
    with_fixture(
        #{routes => #{<<"/retry">> => [step(429, <<"later">>), step(200, <<"done">>)]}},
        fun(F) ->
            with_connection(F, fun(P) ->
                %% Two explicit requests exercise the fixture, not SDK retries.
                {429, _, <<"later">>} = get(P, <<"/retry">>),
                {200, _, <<"done">>} = get(P, <<"/retry">>)
            end),
            ok = openai_https_fixture:assert_complete(F)
        end
    ).

diagnostics(_) ->
    Expected = #{
        method => <<"POST">>,
        query => <<"x=1">>,
        body => <<"expected-body">>,
        headers => #{
            <<"authorization">> => <<"Bearer fake-expected-secret">>,
            <<"cookie">> => <<"fake-cookie">>,
            <<"x-api-key">> => <<"fake-api-secret">>
        }
    },
    with_fixture(
        #{routes => #{<<"/check">> => [(step(200, <<"ok">>))#{expect => Expected}]}},
        fun(F) ->
            with_connection(F, fun(P) ->
                {500, _, Diagnostic} = request(
                    P,
                    <<"GET">>,
                    <<"/check?x=2">>,
                    [
                        {<<"authorization">>, <<"Bearer fake-actual-secret">>},
                        {<<"cookie">>, <<"fake-actual-cookie">>},
                        {<<"x-api-key">>, <<"fake-actual-api">>}
                    ],
                    <<"actual-body">>
                ),
                ?assertNotEqual(nomatch, binary:match(Diagnostic, <<"request_mismatch">>)),
                {fixture_scenario, #{
                    errors := [#{kind := request_mismatch, fields := Fields}],
                    remaining := #{<<"/check">> := 1}
                }} = completion_error(F),
                ?assertEqual(
                    lists:sort([
                        method,
                        query,
                        body,
                        {headers, <<"authorization">>},
                        {headers, <<"cookie">>},
                        {headers, <<"x-api-key">>}
                    ]),
                    lists:sort(Fields)
                ),
                assert_redacted([
                    Diagnostic,
                    completion_error(F),
                    sys:get_status(maps:get(scenario, F))
                ]),
                {200, _, <<"ok">>} = request(
                    P,
                    <<"POST">>,
                    <<"/check?x=1">>,
                    maps:to_list(maps:get(headers, Expected)),
                    <<"expected-body">>
                ),
                {500, _, Exhausted} = get(P, <<"/check">>),
                ?assertNotEqual(nomatch, binary:match(Exhausted, <<"exhausted_route">>))
            end),
            {fixture_scenario, #{
                errors := [
                    #{kind := request_mismatch},
                    #{kind := exhausted_route}
                ],
                remaining := Remaining
            }} = completion_error(F),
            ?assertEqual(#{}, Remaining)
        end
    ).

strict_routes(_) ->
    with_fixture(#{routes => #{}}, fun(F) ->
        with_connection(F, fun(P) ->
            %% A built-in path must not fall through in custom mode.
            {500, _, Body} = get(P, <<"/v1/echo">>),
            ?assertNotEqual(nomatch, binary:match(Body, <<"unknown_route">>))
        end),
        {fixture_scenario, #{errors := [#{kind := unknown_route}]}} = completion_error(F)
    end),
    with_fixture(#{routes => #{<<"/unused">> => [step(200, <<>>)]}}, fun(F) ->
        {fixture_scenario, #{errors := [], remaining := #{<<"/unused">> := 1}}} = completion_error(
            F
        )
    end).

parallel_isolation(_) ->
    with_fixture(
        #{routes => #{<<"/same">> => [step(201, <<"a1">>), step(202, <<"a2">>)]}},
        fun(A) ->
            with_fixture(
                #{routes => #{<<"/same">> => [step(203, <<"b1">>), step(204, <<>>)]}},
                fun(B) ->
                    ?assertNotEqual(maps:get(url, A), maps:get(url, B)),
                    Parent = self(),
                    {AP, AM} = parallel_client(Parent, A, 201, <<"a1">>, 202, <<"a2">>),
                    {BP, BM} = parallel_client(Parent, B, 203, <<"b1">>, 204, <<>>),
                    ready(AP),
                    ready(BP),
                    AP ! next,
                    normal_down(AM, AP),
                    ok = openai_https_fixture:assert_complete(A),
                    ok = openai_https_fixture:stop(A),
                    BP ! next,
                    normal_down(BM, BP),
                    ok = openai_https_fixture:assert_complete(B)
                end
            )
        end
    ).

stop_cleanup(_) ->
    F = openai_https_fixture:start(#{
        routes => #{<<"/ok">> => [step(200, <<"ok">>)]},
        observer => self()
    }),
    try
        with_connection(F, fun(P) ->
            {200, _, <<"ok">>} = get(P, <<"/ok">>),
            Peer =
                receive
                    {fixture_request, _, #{connection := C}} -> C
                after 2000 -> error(no_peer)
                end,
            Listener = ranch_server:get_listener_sup(maps:get(listener, F)),
            Resources = [{monitor(process, R), R} || R <- [Listener, Peer, maps:get(scenario, F)]],
            ok = openai_https_fixture:stop(F),
            lists:foreach(fun({M, R}) -> down(M, R) end, Resources),
            ?assertEqual({error, not_found}, cowboy:stop_listener(maps:get(listener, F)))
        end)
    after
        openai_https_fixture:stop(F)
    end.

listener_cleanup(_) ->
    with_fixture(#{routes => #{}}, fun(F) ->
        Scenario = maps:get(scenario, F),
        M = monitor(process, Scenario),
        ok = cowboy:stop_listener(maps:get(listener, F)),
        normal_down(M, Scenario)
    end).

cleanup_race(_) ->
    lists:foreach(fun cleanup_race_result/1, [normal, killed, timeout]).

cleanup_race_result(Outcome) ->
    with_fixture(#{routes => #{}}, fun(F) ->
        Scenario = maps:get(scenario, F),
        M = monitor(process, Scenario),
        Parent = self(),
        Gate = make_ref(),
        %% Hold the actual listener DOWN before the callback returns stop/normal.
        Debug = fun(State, Event, _) ->
            case Event of
                {in, {'DOWN', _, process, _, _}} ->
                    Parent ! {Gate, ready},
                    receive
                        {Gate, continue} -> State
                    after 5000 -> exit(cleanup_gate_timeout)
                    end;
                _ ->
                    State
            end
        end,
        ok = sys:install(Scenario, {Debug, waiting}),
        ok = cowboy:stop_listener(maps:get(listener, F)),
        receive
            {Gate, ready} -> ok
        after 3000 -> error(no_cleanup_gate)
        end,
        Ref = make_ref(),
        {Caller, CM} = spawn_monitor(fun() ->
            receive
                go -> ok
            end,
            Result =
                try
                    openai_https_fixture:stop(F)
                catch
                    exit:Reason -> {exit, Reason}
                end,
            Parent ! {Ref, Result}
        end),
        1 = erlang:trace(Caller, true, [send, {tracer, Parent}]),
        Caller ! go,
        try
            %% The system termination request must be queued behind listener DOWN.
            receive
                {trace, Caller, send, {system, _, {terminate, normal}}, Scenario} -> ok
            after 3000 -> error(no_termination_request)
            end,
            _ =
                case Outcome of
                    normal -> Scenario ! {Gate, continue};
                    killed -> exit(Scenario, kill);
                    timeout -> ok
                end,
            Result =
                receive
                    {Ref, R} -> R
                after 3000 -> error(no_cleanup_result)
                end,
            case Outcome of
                normal ->
                    ?assertEqual(ok, Result);
                killed ->
                    ?assertMatch(
                        {exit, {killed, {sys, terminate, [Scenario, normal, 1000]}}}, Result
                    );
                timeout ->
                    ?assertEqual({exit, timeout}, Result)
            end,
            normal_down(CM, Caller)
        after
            Scenario ! {Gate, continue}
        end,
        case Outcome of
            killed -> down(M, Scenario);
            _ -> normal_down(M, Scenario)
        end
    end).

step(Status, Body) ->
    #{
        response => #{
            status => Status,
            headers => #{<<"content-type">> => <<"application/octet-stream">>},
            body => Body
        }
    }.
with_fixture(Options, Fun) ->
    F = openai_https_fixture:start(Options),
    try
        _ = Fun(F),
        ok
    after
        ok = openai_https_fixture:stop(F)
    end.
with_connection(F, Fun) ->
    #{port := Port} = uri_string:parse(maps:get(url, F)),
    {ok, P} = gun:open("localhost", Port, #{
        transport => tls,
        protocols => [http],
        retry => 0,
        tls_opts => [
            {verify, verify_peer},
            {cacerts, maps:get(cacerts, F)},
            {server_name_indication, "localhost"}
        ]
    }),
    try
        {ok, http} = gun:await_up(P, 2000),
        _ = Fun(P),
        ok
    after
        M = monitor(process, P),
        ok = gun:shutdown(P),
        down(M, P)
    end.
get(P, Path) -> request(P, <<"GET">>, Path, [], <<>>).
request(P, Method, Path, Headers, Body) ->
    Ref = gun:request(P, Method, Path, Headers, Body),
    case gun:await(P, Ref, 2000) of
        {response, fin, Status, ResponseHeaders} ->
            {Status, ResponseHeaders, <<>>};
        {response, nofin, Status, ResponseHeaders} ->
            {ok, ResponseBody} = gun:await_body(P, Ref, 2000),
            {Status, ResponseHeaders, ResponseBody}
    end.
completion_error(F) ->
    try openai_https_fixture:assert_complete(F) of
        ok -> error(expected_scenario_error)
    catch
        error:{fixture_scenario, _} = Reason -> Reason
    end.
assert_redacted(Terms) ->
    Text = iolist_to_binary(io_lib:format("~p", [Terms])),
    lists:foreach(
        fun(Secret) -> ?assertEqual(nomatch, binary:match(Text, Secret)) end,
        [
            <<"fake-expected-secret">>,
            <<"fake-actual-secret">>,
            <<"fake-cookie">>,
            <<"fake-actual-cookie">>,
            <<"fake-api-secret">>,
            <<"fake-actual-api">>,
            <<"expected-body">>,
            <<"actual-body">>
        ]
    ).
parallel_client(Parent, F, FirstStatus, FirstBody, SecondStatus, SecondBody) ->
    spawn_monitor(fun() ->
        with_connection(F, fun(P) ->
            {FirstStatus, _, FirstBody} = get(P, <<"/same">>),
            Parent ! {ready, self()},
            receive
                next -> ok
            after 2000 -> error(no_next_request)
            end,
            {SecondStatus, _, SecondBody} = get(P, <<"/same">>)
        end)
    end).
ready(P) ->
    receive
        {ready, P} -> ok
    after 3000 -> error(no_parallel_request)
    end.
normal_down(M, P) ->
    receive
        {'DOWN', M, process, P, Reason} -> ?assertEqual(normal, Reason)
    after 3000 -> error(process_alive)
    end.
down(M, P) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 3000 -> error(process_alive)
    end.
