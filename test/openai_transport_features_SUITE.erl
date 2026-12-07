%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_transport_features_SUITE).

-moduledoc "Public Client limits, cookies, proxy and observational-hook contracts against controlled local TLS peers. Fake credentials only; no cloud, external proxy or native backend is used.".

-include_lib("stdlib/include/assert.hrl").

-export([
    resolver_snapshot/1,
    environment_proxy_reference/1,
    environment_proxy_copy/1,
    protocol_configuration/1,
    protocol_proxy_target/1
]).
-export([pool_origin_fairness/1, pool_idle_release/1]).
-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    proxy_modes/1,
    proxy_validation/1,
    pool_configuration/1,
    pool_fifo/1,
    pool_timeouts_and_death/1,
    pool_close/1,
    cookies_modes/1,
    cookies_redirect_and_isolation/1,
    cookies_scope_and_bounds/1,
    cookies_commit_clear/1,
    http2_negotiation/1,
    hooks_attempts/1,
    hooks_errors_and_cancellation/1,
    response_hook_cleanup/1
]).

-export([response_hook_deadlines/1, idle_expiry_before_timer/1]).

all() ->
    [
        resolver_snapshot,
        environment_proxy_reference,
        environment_proxy_copy,
        response_hook_deadlines,
        idle_expiry_before_timer,
        pool_origin_fairness,
        pool_idle_release,
        proxy_modes,
        proxy_validation,
        pool_configuration,
        pool_fifo,
        pool_timeouts_and_death,
        pool_close,
        cookies_modes,
        cookies_redirect_and_isolation,
        cookies_scope_and_bounds,
        cookies_commit_clear,
        http2_negotiation,
        protocol_configuration,
        protocol_proxy_target,
        hooks_attempts,
        hooks_errors_and_cancellation,
        response_hook_cleanup
    ].

suite() ->
    [{timetrap, {seconds, 60}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "HTTP/HTTPS CONNECT with fake optional authentication preserves target TLS and normal/raw/Body results; Clients and both peers are closed.".
proxy_modes(_) ->
    lists:foreach(
        fun({Scheme, Auth, Mode}) ->
            Target = openai_https_fixture:start(#{
                observer => self(),
                dns_names => ["target.invalid"],
                routes => #{
                    <<"/v1/probe">> => [
                        #{
                            response => #{
                                status => 200,
                                headers => #{
                                    <<"content-type">> => <<"application/json">>,
                                    <<"x-request-id">> => <<"req_connect_proxy">>
                                },
                                body => <<"{\"ok\":true}">>
                            }
                        }
                    ]
                }
            }),
            try
                IsSocks = Scheme =:= <<"socks5">> orelse Scheme =:= <<"socks5h">>,
                Base = #{
                    target => maps:get(url, Target), authorities => [<<"target.invalid:443">>]
                },
                ProxyOptions =
                    case {IsSocks, Auth} of
                        {true, true} ->
                            Base#{protocol => socks5, auth => {<<"fake">>, <<"password">>}};
                        {true, false} ->
                            Base#{protocol => socks5};
                        {false, true} ->
                            Base#{authorization => <<"Basic ZmFrZTpwYXNzd29yZA==">>};
                        {false, false} ->
                            Base
                    end,
                Proxy = openai_https_fixture:start(#{
                    proxy => ProxyOptions,
                    plain_proxy => Scheme =/= <<"https">>,
                    observer => self()
                }),
                try
                    #{port := Port} = uri_string:parse(maps:get(url, Proxy)),
                    Route0 = #{
                        url => <<Scheme/binary, "://localhost:", (integer_to_binary(Port))/binary>>
                    },
                    Route1 =
                        case Auth of
                            true -> Route0#{auth => {<<"fake">>, <<"password">>}};
                            false -> Route0
                        end,
                    Route =
                        case Scheme of
                            <<"https">> -> Route1#{tls => #{cacerts => maps:get(cacerts, Proxy)}};
                            _ -> Route1
                        end,
                    {ok, Client} = openai:new(#{
                        api_key => <<"fake-api-key">>,
                        base_url => <<"https://target.invalid/v1">>,
                        tls => #{cacerts => maps:get(cacerts, Target)},
                        proxy => Route,
                        trust_env => false,
                        max_retries => 0,
                        total_timeout_ms => 5000
                    }),
                    {ok, Coordinator, _, _} = openai_client:http_target(Client),
                    Monitor = monitor(process, Coordinator),
                    try
                        Cast =
                            case Mode of
                                normal -> json;
                                raw -> {raw, json};
                                body -> {body, json}
                            end,
                        {ok, Result} = openai:get(Client, <<"/probe">>, #{response_mode => Cast}),
                        case Mode of
                            normal ->
                                ?assertEqual(#{<<"ok">> => true}, Result);
                            raw ->
                                ?assertEqual(
                                    {ok, #{<<"ok">> => true}}, openai_response:parse(Result)
                                ),
                                ?assertEqual(
                                    openai_response:parse(Result), openai_response:parse(Result)
                                );
                            body ->
                                ?assertEqual({ok, #{<<"ok">> => true}}, openai_body:parse(Result)),
                                ?assertEqual(openai_body:parse(Result), openai_body:parse(Result)),
                                ok = openai_body:release(Result)
                        end,
                        Request =
                            receive
                                {fixture_request, _, Observed} -> Observed
                            after 2000 -> error(no_target_request)
                            end,
                        Headers = maps:get(headers, Request),
                        ?assertEqual(
                            <<"Bearer fake-api-key">>, maps:get(<<"authorization">>, Headers)
                        ),
                        ?assertEqual(false, maps:is_key(<<"proxy-authorization">>, Headers)),
                        case IsSocks of
                            true ->
                                receive
                                    {fixture_socks, _, #{
                                        address_type := 3, host := <<"target.invalid">>
                                    }} ->
                                        ok
                                after 2000 -> error(no_socks)
                                end;
                            false ->
                                receive
                                    {fixture_connect, _, true} -> ok
                                after 2000 -> error(no_connect)
                                end
                        end,
                        ok = openai_https_fixture:assert_complete(Target)
                    after
                        ok = openai:close(Client),
                        receive
                            {'DOWN', Monitor, process, Coordinator, _} -> ok
                        after 2000 -> error(cleanup_unconfirmed)
                        end
                    end
                after
                    ok = openai_https_fixture:stop(Proxy)
                end
            after
                ok = openai_https_fixture:stop(Target)
            end
        end,
        [
            {Scheme, Auth, Mode}
         || Scheme <- [<<"http">>, <<"https">>],
            Auth <- [false, true],
            Mode <- [normal, raw, body]
        ]
    ).

-doc "Unsupported schemes and unsafe proxy configuration fail locally before a connection or credential callback is needed.".
proxy_validation(_) ->
    lists:foreach(
        fun(Proxy) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:new(#{api_key => <<"fake">>, proxy => Proxy})
            )
        end,
        [
            <<"socks5://localhost">>,
            <<"socks5h://localhost">>,
            <<"ftp://localhost">>,
            <<"http://localhost/path">>,
            #{url => <<"http://localhost">>, headers => [{<<"api-key">>, <<"private">>}]},
            #{url => <<"socks5://localhost">>, auth => {<<>>, <<"private">>}},
            #{url => <<"http://localhost">>, tls => #{verify => verify_none}}
        ]
    ).

-doc "New-only limits accept1000 without preallocation, reject invalid/copy changes and preserve the original Client; local context cleanup is confirmed.".
pool_configuration(_) ->
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        transport_limits => #{max_requests => 1000, max_connections => 1000}
    }),
    try
        {ok, Config} = openai_client:config(Client),
        ?assertEqual(1000, maps:get(max_requests, maps:get(transport_limits, Config))),
        {ok, Coordinator, _, _} = openai_client:http_target(Client),
        ?assertEqual(#{}, maps:get(connections, sys:get_state(Coordinator))),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai:copy(Client, #{transport_limits => #{max_requests => 2}})
        ),
        ?assertEqual({ok, Config}, openai_client:config(Client)),
        {ok, Copy} = openai:copy(Client, #{}),
        {ok, CopyConfig} = openai_client:config(Copy),
        ?assertEqual(maps:get(transport_limits, Config), maps:get(transport_limits, CopyConfig))
    after
        ok = openai:close(Client)
    end,
    lists:foreach(
        fun(Limits) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:new(#{api_key => <<"fake">>, transport_limits => Limits})
            )
        end,
        [
            #{max_requests => 0},
            #{max_connections => -1},
            #{pool_wait => true},
            #{max_connections => 1, max_idle_connections => 2},
            #{keepalive_expiry_ms => -1}
        ]
    ).

-doc "A bounded request queue preserves FIFO and rejects overflow; controlled responses drain all workers and close the context.".
pool_fifo(_) ->
    pool_fixture(#{pool_wait => true, max_waiters => 2}, fun(Client, Coordinator) ->
        First = pool_start(Client, #{}),
        FirstHandler = pool_observe(),
        Second = pool_start(Client, #{}),
        pool_waiters(Coordinator, 1),
        Third = pool_start(Client, #{}),
        pool_waiters(Coordinator, 2),
        ?assertMatch({error, #{kind := pool_queue_full}}, pool_call(Client, #{})),
        FirstHandler ! release,
        pool_result(First),
        SecondHandler = pool_observe(),
        ?assertEqual(1, length(maps:get(pool_waiters, sys:get_state(Coordinator)))),
        SecondHandler ! release,
        pool_result(Second),
        ThirdHandler = pool_observe(),
        ThirdHandler ! release,
        pool_result(Third),
        pool_waiters(Coordinator, 0)
    end).

-doc "Immediate/total budgets and owner death remove waiters without consuming capacity; a neighboring request and cleanup succeed.".
pool_timeouts_and_death(_) ->
    pool_fixture(#{pool_wait => true, max_waiters => 3}, fun(Client, Coordinator) ->
        First = pool_start(Client, #{}),
        Handler = pool_observe(),
        Phases = #{connect => 5000, read => 5000, write => 5000, pool => 0},
        ?assertMatch(
            {error, #{kind := timeout, phase := pool}}, pool_call(Client, #{timeout => Phases})
        ),
        ?assertMatch(
            {error, #{kind := timeout, phase := total}},
            pool_call(Client, #{timeout => null, total_timeout_ms => 30})
        ),
        {Worker, Monitor, _} = pool_start(Client, #{}),
        pool_waiters(Coordinator, 1),
        exit(Worker, kill),
        receive
            {'DOWN', Monitor, process, Worker, killed} -> ok
        after 2000 -> error(no_owner_down)
        end,
        pool_waiters(Coordinator, 0),
        Handler ! release,
        pool_result(First),
        Next = pool_start(Client, #{}),
        NextHandler = pool_observe(),
        NextHandler ! release,
        pool_result(Next)
    end),
    pool_fixture(#{}, fun(Client, _) ->
        First = pool_start(Client, #{}),
        Handler = pool_observe(),
        ?assertMatch({error, #{kind := capacity_exceeded}}, pool_call(Client, #{})),
        Handler ! release,
        pool_result(First)
    end).

-doc "Client close rejects queued work while active I/O drains with the controlled peer; all correlated workers and context terminate.".
pool_close(_) ->
    pool_fixture(#{pool_wait => true, max_waiters => 1}, fun(Client, Coordinator) ->
        First = pool_start(Client, #{}),
        Handler = pool_observe(),
        Second = pool_start(Client, #{}),
        pool_waiters(Coordinator, 1),
        Monitor = monitor(process, Coordinator),
        Parent = self(),
        CloseRef = make_ref(),
        {Closer, CloserMonitor} = spawn_monitor(fun() ->
            Parent ! {CloseRef, openai:close(Client)}
        end),
        {QueuedWorker, QueuedMonitor, QueuedRef} = Second,
        receive
            {QueuedRef, QueuedResult} -> ?assertMatch({error, #{kind := closed}}, QueuedResult)
        after 2000 -> error(no_queued_close)
        end,
        receive
            {'DOWN', QueuedMonitor, process, QueuedWorker, normal} -> ok
        after 2000 -> error(no_queued_down)
        end,
        %% The controlled peer releases its outstanding response after the queue
        %% is rejected. This checks draining separately from Gun's grace period.
        Handler ! release,
        receive
            {CloseRef, CloseResult} -> ?assertEqual(ok, CloseResult)
        after 2000 -> error(no_close_ack)
        end,
        receive
            {'DOWN', CloserMonitor, process, Closer, normal} -> ok
        after 2000 -> error(no_closer_down)
        end,
        receive
            {'DOWN', Monitor, process, Coordinator, _} -> ok
        after 2000 -> error(no_context_down)
        end,
        lists:foreach(
            fun({Worker, WorkerMonitor, Ref}) ->
                receive
                    {Ref, Result} -> ?assertMatch({error, #{kind := closed}}, Result)
                after 2000 -> error(no_close_result)
                end,
                receive
                    {'DOWN', WorkerMonitor, process, Worker, normal} -> ok
                after 2000 -> error(no_worker_down)
                end
            end,
            [First]
        )
    end).

-doc "Normal/raw/Body responses commit shared cookies before return, preserve explicit request override and repeated parse, and release all owned resources.".
cookies_modes(_) ->
    lists:foreach(
        fun(Mode) ->
            Fixture = openai_https_fixture:start(#{
                observer => self(),
                routes => #{
                    <<"/v1/seed">> => [
                        #{
                            response => #{
                                status => 200,
                                headers => #{
                                    <<"content-type">> => <<"application/json">>,
                                    <<"x-request-id">> => <<"req_cookie">>,
                                    <<"set-cookie">> =>
                                        <<"session=fixture; Path=/v1; Secure; HttpOnly">>
                                },
                                body => <<"{\"ok\":true}">>
                            }
                        }
                    ],
                    <<"/v1/echo">> => lists:duplicate(4, #{
                        response => #{
                            status => 200,
                            headers => #{<<"content-type">> => <<"application/json">>},
                            body => <<"{}">>
                        }
                    })
                }
            }),
            {ok, Client} = fixture_client(Fixture),
            try
                {ok, Seed} = openai:get(Client, <<"/seed">>, #{response_mode => Mode}),
                case Mode of
                    json ->
                        ?assertEqual(#{<<"ok">> => true}, Seed);
                    {raw, json} ->
                        ?assertEqual({ok, #{<<"ok">> => true}}, openai_response:parse(Seed)),
                        ?assertEqual(openai_response:parse(Seed), openai_response:parse(Seed));
                    {body, json} ->
                        ?assertEqual({ok, #{<<"ok">> => true}}, openai_body:parse(Seed)),
                        ?assertEqual(openai_body:parse(Seed), openai_body:parse(Seed)),
                        ok = openai_body:release(Seed)
                end,
                _ = observed_request(),
                {ok, [Entry]} = openai_cookies:entries(Client),
                ?assertEqual(false, maps:is_key(value, Entry)),
                {ok, Copy} = openai:copy(Client, #{}),
                {ok, _} = openai:get(Copy, <<"/echo">>, #{response_mode => json}),
                ?assertEqual(
                    <<"session=fixture">>,
                    maps:get(<<"cookie">>, maps:get(headers, observed_request()))
                ),
                {ok, _} = openai:get(Client, <<"/echo">>, #{
                    response_mode => json, headers => [{<<"Cookie">>, <<"manual=current">>}]
                }),
                ?assertEqual(
                    <<"manual=current">>,
                    maps:get(<<"cookie">>, maps:get(headers, observed_request()))
                ),
                {ok, _} = openai:get(Client, <<"/echo">>, #{response_mode => json}),
                ?assertEqual(
                    <<"session=fixture">>,
                    maps:get(<<"cookie">>, maps:get(headers, observed_request()))
                ),
                ok = openai_cookies:clear(Copy),
                ?assertEqual({ok, []}, openai_cookies:entries(Client)),
                {ok, _} = openai:get(Client, <<"/echo">>, #{response_mode => json}),
                ?assertEqual(
                    false, maps:is_key(<<"cookie">>, maps:get(headers, observed_request()))
                ),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai:close(Client),
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [json, {raw, json}, {body, json}]
    ).

-doc "Redirect cookies apply to the next matching request while independent Client jars remain isolated; both contexts and peer are closed.".
cookies_redirect_and_isolation(_) ->
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/v1/start">> => [
                #{
                    response => #{
                        status => 302,
                        headers => #{
                            <<"location">> => <<"/v1/final">>,
                            <<"set-cookie">> => <<"redirect=fixture; Path=/; Secure">>
                        },
                        body => <<>>
                    }
                }
            ],
            <<"/v1/final">> => lists:duplicate(2, #{
                response => #{
                    status => 200,
                    headers => #{<<"content-type">> => <<"application/json">>},
                    body => <<"{}">>
                }
            })
        }
    }),
    {ok, Client} = fixture_client(Fixture),
    {ok, Independent} = fixture_client(Fixture),
    try
        {ok, _} = openai:get(Client, <<"/start">>, #{response_mode => json}),
        _ = observed_request(),
        ?assertEqual(
            <<"redirect=fixture">>, maps:get(<<"cookie">>, maps:get(headers, observed_request()))
        ),
        ?assertEqual({ok, []}, openai_cookies:entries(Independent)),
        {ok, _} = openai:get(Independent, <<"/final">>, #{response_mode => json}),
        ?assertEqual(false, maps:is_key(<<"cookie">>, maps:get(headers, observed_request()))),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai:close(Independent),
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "Domain/path/Secure/expiry and finite jar limits apply to fake cookies without HTTP or resource creation.".
cookies_scope_and_bounds(_) ->
    URL = <<"https://first.example.test/a/start">>,
    Jar0 = openai_cookies:new(),
    Jar = openai_cookies:store(
        URL,
        [
            {<<"set-cookie">>, <<"host=fixture; Path=/a; Secure">>},
            {<<"set-cookie">>, <<"domain=fixture; Domain=example.test; Path=/">>},
            {<<"set-cookie">>, <<"bad=fixture; Domain=other.test">>}
        ],
        Jar0
    ),
    {First, _} = openai_cookies:headers(URL, [], Jar),
    ?assertEqual(<<"host=fixture; domain=fixture">>, proplists:get_value(<<"cookie">>, First)),
    {OtherHost, _} = openai_cookies:headers(<<"https://second.example.test/a/start">>, [], Jar),
    ?assertEqual(<<"domain=fixture">>, proplists:get_value(<<"cookie">>, OtherHost)),
    {OtherPath, _} = openai_cookies:headers(<<"https://first.example.test/b">>, [], Jar),
    ?assertEqual(<<"domain=fixture">>, proplists:get_value(<<"cookie">>, OtherPath)),
    {Plain, _} = openai_cookies:headers(<<"http://first.example.test/a/start">>, [], Jar),
    ?assertEqual(<<"domain=fixture">>, proplists:get_value(<<"cookie">>, Plain)),
    {Foreign, _} = openai_cookies:headers(<<"https://other.test/a">>, [], Jar),
    ?assertEqual(undefined, proplists:get_value(<<"cookie">>, Foreign)),
    Deleted = openai_cookies:store(
        URL, [{<<"set-cookie">>, <<"host=gone; Path=/a; Max-Age=0">>}], Jar
    ),
    {Remaining, _} = openai_cookies:metadata(Deleted),
    ?assertEqual([<<"domain">>], [maps:get(name, Entry) || Entry <- Remaining]),
    Many = lists:foldl(
        fun(Index, Acc) ->
            openai_cookies:store(
                URL,
                [
                    {<<"set-cookie">>,
                        <<"c", (integer_to_binary(Index))/binary, "=fixture; Path=/">>}
                ],
                Acc
            )
        end,
        Jar0,
        lists:seq(1, 100)
    ),
    {Entries, _} = openai_cookies:metadata(Many),
    ?assertEqual(20, length(Entries)),
    Oversize = openai_cookies:store(
        URL, [{<<"set-cookie">>, <<"big=", (binary:copy(<<"x">>, 9000))/binary>>}], Jar0
    ),
    ?assertMatch({[], _}, openai_cookies:metadata(Oversize)).

-doc "Barriers order commit-before-clear and clear-before-later-commit across copies; requests finish and the shared context is closed.".
cookies_commit_clear(_) ->
    Parent = self(),
    Gate = make_ref(),
    Reply = #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"set-cookie">> => <<"ordered=fixture; Secure; Path=/">>
            },
            body => <<"{}">>
        }
    },
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/v1/seed">> => [Reply, Reply],
            <<"/v1/echo">> => [
                #{
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"application/json">>},
                        body => <<"{}">>
                    }
                }
            ]
        }
    }),
    {ok, Client} = fixture_client(Fixture),
    Hold = fun(_) ->
        Parent ! {Gate, self()},
        receive
            {Gate, continue} -> ok
        end
    end,
    try
        %% A response hook runs after the cookie commit. Clearing from a copy
        %% while it is blocked therefore removes that committed cookie.
        {ok, AfterCommit} = openai:copy(Client, #{event_hooks => #{response => [Hold]}}),
        {First, FirstMonitor} = spawn_monitor(fun() ->
            Parent ! {Gate, result, openai:get(AfterCommit, <<"/seed">>, #{response_mode => json})}
        end),
        ResponseHook =
            receive
                {Gate, Worker1} -> Worker1
            after 2000 -> error(no_response_barrier)
            end,
        ?assertMatch({ok, [#{name := <<"ordered">>}]}, openai_cookies:entries(Client)),
        ok = openai_cookies:clear(AfterCommit),
        ?assertEqual({ok, []}, openai_cookies:entries(Client)),
        ResponseHook ! {Gate, continue},
        receive
            {Gate, result, {ok, #{}}} -> ok
        after 2000 -> error(no_first_result)
        end,
        receive
            {'DOWN', FirstMonitor, process, First, normal} -> ok
        after 2000 -> error(no_first_down)
        end,
        _ = observed_request(),
        {ok, #{}} = openai:get(Client, <<"/echo">>, #{response_mode => json}),
        ?assertEqual(false, maps:is_key(<<"cookie">>, maps:get(headers, observed_request()))),
        %% A request hook runs before HTTP. A later response commit must survive
        %% a clear that completed while that request hook was blocked.
        {ok, BeforeRequest} = openai:copy(Client, #{event_hooks => #{request => [Hold]}}),
        {Second, SecondMonitor} = spawn_monitor(fun() ->
            Parent !
                {Gate, result, openai:get(BeforeRequest, <<"/seed">>, #{response_mode => json})}
        end),
        RequestHook =
            receive
                {Gate, Worker2} -> Worker2
            after 2000 -> error(no_request_barrier)
            end,
        ok = openai_cookies:clear(Client),
        RequestHook ! {Gate, continue},
        receive
            {Gate, result, {ok, #{}}} -> ok
        after 2000 -> error(no_second_result)
        end,
        receive
            {'DOWN', SecondMonitor, process, Second, normal} -> ok
        after 2000 -> error(no_second_down)
        end,
        _ = observed_request(),
        ?assertMatch({ok, [#{name := <<"ordered">>}]}, openai_cookies:entries(BeforeRequest)),
        ok = openai_cookies:clear(Client),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "Opt-in ALPN negotiates HTTP/2 or HTTP/1 fallback across result modes; no multiplexing is inferred and each context/peer is closed.".
http2_negotiation(_) ->
    lists:foreach(
        fun({Protocols, HTTP1Only, Version}) ->
            Fixture = openai_https_fixture:start(#{
                observer => self(),
                http1_only => HTTP1Only,
                routes => #{
                    <<"/v1/models">> => lists:duplicate(3, #{
                        response => #{
                            status => 200,
                            headers => #{<<"content-type">> => <<"application/json">>},
                            body => <<"{\"data\":[]}">>
                        }
                    })
                }
            }),
            {ok, Client} = openai:new(#{
                api_key => <<"fake">>,
                trust_env => false,
                max_retries => 0,
                protocols => Protocols,
                base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                tls => #{cacerts => maps:get(cacerts, Fixture)}
            }),
            try
                lists:foreach(
                    fun(Mode) ->
                        {ok, Result} = openai:get(Client, <<"/models">>, #{response_mode => Mode}),
                        case Mode of
                            json ->
                                ?assert(is_map(Result));
                            {raw, json} ->
                                ?assertMatch({ok, _}, openai_response:parse(Result)),
                                ?assertEqual(
                                    openai_response:parse(Result), openai_response:parse(Result)
                                );
                            {body, json} ->
                                ?assertMatch({ok, _}, openai_body:parse(Result)),
                                ?assertEqual(openai_body:parse(Result), openai_body:parse(Result)),
                                ok = openai_body:release(Result)
                        end,
                        ?assertEqual(Version, maps:get(version, observed_request()))
                    end,
                    [json, {raw, json}, {body, json}]
                )
            after
                ok = openai:close(Client),
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [
            {[http], false, 'HTTP/1.1'},
            {[http2], false, 'HTTP/2'},
            {[http, http2], false, 'HTTP/2'},
            {[http2, http], true, 'HTTP/1.1'}
        ]
    ).

-doc "Immutable redacted snapshots preserve callback order/count across retry and redirect without modifying wire data; owned resources are closed.".
hooks_attempts(_) ->
    Parent = self(),
    Gate = make_ref(),
    Hook = fun(Tag) ->
        fun(Snapshot) ->
            Parent ! {Gate, Tag, Snapshot},
            #{replace_wire => true}
        end
    end,
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/v1/probe">> => [
                #{
                    response => #{
                        status => 500,
                        headers => #{
                            <<"retry-after-ms">> => <<"0">>,
                            <<"set-cookie">> => <<"session=fixture; Path=/; Secure">>
                        },
                        body => <<"retry">>
                    }
                },
                #{
                    response => #{
                        status => 302, headers => #{<<"location">> => <<"/v1/final">>}, body => <<>>
                    }
                }
            ],
            <<"/v1/final">> => [
                #{
                    response => #{
                        status => 200,
                        headers => #{
                            <<"content-type">> => <<"application/json">>,
                            <<"x-request-id">> => <<"req_hooks">>
                        },
                        body => <<"{\"ok\":true}">>
                    }
                }
            ]
        }
    }),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-api-private">>,
        trust_env => false,
        max_retries => 1,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        event_hooks => #{request => [Hook(first), Hook(second)], response => [Hook(response)]}
    }),
    try
        {ok, #{<<"ok">> := true}} = openai:get(Client, <<"/probe?private_query=hidden">>, #{
            response_mode => json
        }),
        Events = [
            receive
                {Gate, Tag, Snapshot} -> {Tag, Snapshot}
            after 2000 -> error(no_hook_event)
            end
         || _ <- lists:seq(1, 9)
        ],
        ?assertEqual([first, second, response, first, second, response, first, second, response], [
            Tag
         || {Tag, _} <- Events
        ]),
        ?assertEqual([0, 0, 0, 1, 1, 1, 1, 1, 1], [
            maps:get(retry_count, Snapshot)
         || {_, Snapshot} <- Events
        ]),
        ?assertEqual([0, 0, 0, 0, 0, 0, 1, 1, 1], [
            maps:get(redirect_count, Snapshot)
         || {_, Snapshot} <- Events
        ]),
        ?assertEqual([500, 302, 200], [maps:get(status, Snapshot) || {response, Snapshot} <- Events]),
        lists:foreach(
            fun({_, Snapshot}) ->
                Bytes = term_to_binary(Snapshot),
                ?assertEqual(
                    nomatch,
                    binary:match(Bytes, [
                        <<"fake-api-private">>, <<"private_query">>, <<"session=fixture">>
                    ])
                ),
                ?assertEqual(false, maps:is_key(body, Snapshot)),
                ?assert(
                    lists:all(
                        fun({_, Value}) ->
                            Value =:= redacted
                        end,
                        maps:get(headers, Snapshot)
                    )
                )
            end,
            Events
        ),
        Requests = [observed_request() || _ <- lists:seq(1, 3)],
        ?assert(
            lists:all(
                fun(Request) ->
                    maps:get(authorization, Request) =:= <<"Bearer fake-api-private">>
                end,
                Requests
            )
        ),
        ?assertEqual(
            <<"session=fixture">>, maps:get(<<"cookie">>, maps:get(headers, lists:nth(2, Requests)))
        ),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "A request-hook exception is safe and owner death terminates its blocked worker without HTTP; context cleanup is confirmed.".
hooks_errors_and_cancellation(_) ->
    Parent = self(),
    Gate = make_ref(),
    Fixture = openai_https_fixture:start(#{observer => self(), routes => #{}}),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        event_hooks => #{
            request => [
                fun private_request_hook_failure/1
            ]
        }
    }),
    try
        {error, Error} = openai:get(Client, <<"/never">>, #{response_mode => json}),
        ?assertEqual(hook_failed, maps:get(kind, Error)),
        ?assertEqual(nomatch, binary:match(term_to_binary(Error), <<"private-callback-payload">>)),
        {ok, Copy} = openai:copy(Client, #{
            event_hooks => #{
                request => [
                    fun(_) ->
                        Parent ! {Gate, self()},
                        receive
                            never -> ok
                        end
                    end
                ]
            }
        }),
        {Owner, OwnerMonitor} = spawn_monitor(fun() ->
            openai:get(Copy, <<"/never">>, #{response_mode => json})
        end),
        Worker =
            receive
                {Gate, HookWorker} -> HookWorker
            after 2000 -> error(no_hook_worker)
            end,
        WorkerMonitor = monitor(process, Worker),
        exit(Owner, kill),
        receive
            {'DOWN', OwnerMonitor, process, Owner, killed} -> ok
        after 2000 -> error(no_request_owner_down)
        end,
        receive
            {'DOWN', WorkerMonitor, process, Worker, killed} -> ok
        after 2000 -> error(no_hook_cleanup)
        end,
        ok = openai:close(Client),
        receive
            {fixture_request, _, _} -> error(unexpected_http)
        after 0 -> ok
        end,
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "Response-hook exception/owner death release I/O and a neighboring request succeeds; hook workers, Client and peer are cleaned up.".
response_hook_cleanup(_) ->
    Parent = self(),
    Gate = make_ref(),
    Reply = #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_response_hook">>
            },
            body => <<"{\"neighbor\":true}">>
        }
    },
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/v1/probe">> => [Reply, Reply, Reply]
        }
    }),
    {ok, Client} = fixture_client(Fixture),
    try
        {ok, Failing} = openai:copy(Client, #{
            event_hooks => #{
                response => [
                    fun private_response_hook_failure/1
                ]
            }
        }),
        {error, Error} = openai:get(Failing, <<"/probe">>, #{response_mode => json}),
        ?assertEqual(hook_failed, maps:get(kind, Error)),
        ?assertEqual(nomatch, binary:match(term_to_binary(Error), <<"private-response-state">>)),
        _ = observed_request(),
        {ok, Held} = openai:copy(Client, #{
            event_hooks => #{
                response => [
                    fun(Snapshot) ->
                        Parent ! {Gate, self(), Snapshot},
                        receive
                            never -> ok
                        end
                    end
                ]
            }
        }),
        {Owner, OwnerMonitor} = spawn_monitor(fun() ->
            openai:get(Held, <<"/probe">>, #{response_mode => {body, json}})
        end),
        Worker =
            receive
                {Gate, HookWorker, #{status := 200, request_id := <<"req_response_hook">>}} ->
                    HookWorker
            after 2000 -> error(no_response_hook)
            end,
        WorkerMonitor = monitor(process, Worker),
        _ = observed_request(),
        exit(Owner, kill),
        receive
            {'DOWN', OwnerMonitor, process, Owner, killed} -> ok
        after 2000 -> error(no_owner_down)
        end,
        receive
            {'DOWN', WorkerMonitor, process, Worker, killed} -> ok
        after 2000 -> error(no_worker_down)
        end,
        %% The neighbor proves the failed/cancelled hook did not poison the
        %% shared context or consume its following response.
        ?assertEqual(
            {ok, #{<<"neighbor">> => true}},
            openai:get(Client, <<"/probe">>, #{response_mode => json})
        ),
        _ = observed_request(),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "An older incompatible origin is admitted before a younger reusable origin; connection retirement, FIFO and Client/fixture cleanup are verified.".
pool_origin_fairness(_) ->
    FirstFixture = openai_https_fixture:start(#{observer => self()}),
    SecondFixture = openai_https_fixture:start(#{observer => self()}),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        timeout => null,
        base_url => <<(maps:get(url, FirstFixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, FirstFixture) ++ maps:get(cacerts, SecondFixture)},
        transport_limits => #{
            max_requests => 3, max_connections => 1, pool_wait => true, max_waiters => 2
        }
    }),
    try
        {ok, OtherOrigin} = openai:copy(Client, #{
            base_url => <<(maps:get(url, SecondFixture))/binary, "v1">>
        }),
        {ok, Coordinator, _, _} = openai_client:http_target(Client),
        First = pool_start(Client, #{}),
        FirstHandler = pool_observe(),
        Older = pool_start(OtherOrigin, #{}),
        pool_waiters(Coordinator, 1),
        [#{kind := connection}] = maps:get(pool_waiters, sys:get_state(Coordinator)),
        Younger = pool_start(Client, #{}),
        pool_waiters(Coordinator, 2),
        ?assert(
            lists:all(
                fun(#{kind := Kind}) ->
                    Kind =:= connection
                end,
                maps:get(pool_waiters, sys:get_state(Coordinator))
            )
        ),
        FirstHandler ! release,
        pool_result(First),
        %% The younger origin could reuse the newly idle connection, but the
        %% older incompatible origin must be admitted first without starvation.
        OlderHandler = pool_observe_origin(SecondFixture),
        OlderHandler ! release,
        pool_result(Older),
        YoungerHandler = pool_observe_origin(FirstFixture),
        YoungerHandler ! release,
        pool_result(Younger),
        pool_waiters(Coordinator, 0)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(FirstFixture),
        ok = openai_https_fixture:stop(SecondFixture)
    end.

pool_observe_origin(Fixture) ->
    #{port := ExpectedPort} = uri_string:parse(maps:get(url, Fixture)),
    receive
        {fixture_request, Handler, #{path := <<"/v1/hold">>, headers := Headers}} ->
            #{port := Port} = uri_string:parse(
                <<"https://", (maps:get(<<"host">>, Headers))/binary>>
            ),
            ?assertEqual(ExpectedPort, Port),
            Handler
    after 2000 -> error(no_origin_request)
    end.

-doc "Zero idle retention and expiry release connection capacity after confirmed worker termination; a neighbor remains usable.".
pool_idle_release(_) ->
    lists:foreach(
        fun(Limits) ->
            pool_fixture(Limits, fun(Client, Coordinator) ->
                Request = pool_start(Client, #{}),
                Handler = pool_observe(),
                Handler ! release,
                pool_result(Request),
                pool_no_connections(Coordinator, erlang:monotonic_time(millisecond) + 2000),
                Neighbor = pool_start(Client, #{}),
                NeighborHandler = pool_observe(),
                NeighborHandler ! release,
                pool_result(Neighbor),
                pool_no_connections(Coordinator, erlang:monotonic_time(millisecond) + 2000)
            end)
        end,
        [#{max_idle_connections => 0}, #{keepalive_expiry_ms => 0}]
    ).

pool_no_connections(Coordinator, Deadline) ->
    case map_size(maps:get(connections, sys:get_state(Coordinator))) of
        0 ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            receive
            after 1 -> pool_no_connections(Coordinator, Deadline)
            end
    end.

pool_fixture(Limits, Check) ->
    Fixture = openai_https_fixture:start(#{observer => self()}),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        trust_env => false,
        max_retries => 0,
        timeout => null,
        transport_limits => maps:merge(#{max_requests => 1, max_connections => 1}, Limits)
    }),
    {ok, Coordinator, _, _} = openai_client:http_target(Client),
    try
        Check(Client, Coordinator)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

pool_start(Client, Options) ->
    Parent = self(),
    Ref = make_ref(),
    {Worker, Monitor} = spawn_monitor(fun() ->
        Parent ! {Ref, pool_call(Client, Options)}
    end),
    {Worker, Monitor, Ref}.

pool_result({Worker, Monitor, Ref}) ->
    receive
        {Ref, Result} -> ?assertMatch({ok, _}, Result)
    after 2000 -> error(no_pool_result)
    end,
    receive
        {'DOWN', Monitor, process, Worker, normal} -> ok
    after 2000 -> error(no_pool_down)
    end.

pool_observe() ->
    receive
        {fixture_request, Handler, #{path := <<"/v1/hold">>}} -> Handler
    after 2000 -> error(no_hold)
    end.

pool_waiters(Coordinator, Count) ->
    pool_waiters(Coordinator, Count, erlang:monotonic_time(millisecond) + 2000).

pool_waiters(Coordinator, Count, Deadline) ->
    case length(maps:get(pool_waiters, sys:get_state(Coordinator))) of
        Count ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            receive
            after 1 -> pool_waiters(Coordinator, Count, Deadline)
            end
    end.

pool_call(Client, Options) ->
    openai:get(Client, <<"/hold">>, Options#{response_mode => binary}).

-spec private_request_hook_failure(map()) -> no_return().
private_request_hook_failure(_) ->
    error(<<"private-callback-payload">>).

-spec private_response_hook_failure(map()) -> no_return().
private_response_hook_failure(_) ->
    error(<<"private-response-state">>).

fixture_client(Fixture) ->
    openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }).

observed_request() ->
    receive
        {fixture_request, _, Request} -> Request
    after 2000 -> error(no_fixture_request)
    end.

-doc "For fin/nofin headers a blocked response hook outlives the read budget, but total/cancellation/exception still stop it; after resume a fresh read budget governs remaining network I/O.".
response_hook_deadlines(_) ->
    lists:foreach(
        fun({Fin, Outcome}) ->
            hook_deadline_case(Fin, Outcome)
        end,
        [
            {Fin, Outcome}
         || Fin <- [fin, nofin], Outcome <- [success, exception, cancellation, total]
        ] ++ [{nofin, read_timeout}]
    ).

hook_deadline_case(Fin, Outcome) ->
    Parent = self(),
    Tag = make_ref(),
    Hook =
        fun(Snapshot) ->
            Parent ! {Tag, hook, self()},
            receive
                {Tag, release} ->
                    case Outcome of
                        exception -> private_response_hook_failure(Snapshot);
                        _ -> ok
                    end
            end
        end,
    Fixture = openai_https_fixture:start(#{observer => self()}),
    {ok, WarmClient} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        timeout => 5000
    }),
    %% Establish TLS and load the fixture before measuring a 25ms read phase.
    %% The actual hook request keeps its original short network budget.
    {ok, WarmResponse} = openai:get(WarmClient, <<"/empty">>, #{response_mode => binary}),
    ?assertEqual(<<>>, openai_response:body(WarmResponse)),
    _ = observed_request(),
    {ok, Client} = openai:copy(WarmClient, #{
        timeout => #{connect => 5000, read => 25, write => 5000, pool => 5000},
        total_timeout_ms => 1000,
        event_hooks => #{response => [Hook]}
    }),
    Path =
        case Fin of
            fin -> <<"/empty">>;
            nofin -> <<"/chunks">>
        end,
    {Owner, OwnerMonitor} = spawn_monitor(fun() ->
        Parent ! {Tag, result, openai:get(Client, Path, #{response_mode => binary})}
    end),
    try
        Peer =
            receive
                {fixture_request, Handler, _} -> Handler
            after 2000 -> error(no_hook_request)
            end,
        case Fin of
            nofin ->
                receive
                    {fixture_stream, Peer} -> ok
                after 2000 -> error(no_stream)
                end;
            fin ->
                ok
        end,
        case Outcome of
            exception ->
                ExceptionWorker =
                    receive
                        {Tag, hook, CallbackWorker} -> CallbackWorker
                    after 2000 -> error(no_exception_hook)
                    end,
                case Fin of
                    nofin ->
                        %% Bound the controlled peer's unfinished stream separately
                        %% from the callback error and SDK shutdown escalation.
                        PeerMonitor = monitor(process, Peer),
                        Peer ! abort,
                        receive
                            {'DOWN', PeerMonitor, process, Peer, _} -> ok
                        after 2000 -> error(no_exception_peer_cleanup)
                        end;
                    fin ->
                        ok
                end,
                ExceptionWorker ! {Tag, release},
                receive
                    {Tag, result, {error, #{kind := hook_failed}}} ->
                        ok;
                    {Tag, result, UnexpectedErrorResult} ->
                        error({unexpected_hook_error, Fin, UnexpectedErrorResult})
                after 2000 -> error(no_hook_error)
                end;
            _ ->
                Worker =
                    receive
                        {Tag, hook, HookWorker} ->
                            HookWorker;
                        {Tag, result, {error, EarlyError}} ->
                            error(
                                {hook_not_started, Fin, Outcome,
                                    maps:with([kind, phase, status], EarlyError)}
                            );
                        {Tag, result, {ok, _}} ->
                            error({hook_not_started_success, Fin, Outcome})
                    after 2000 -> error({no_hook_started, Fin, Outcome})
                    end,
                WorkerMonitor = monitor(process, Worker),
                case Outcome of
                    cancellation ->
                        {ok, Coordinator, _, _} = openai_client:http_target(Client),
                        Connections = maps:values(
                            maps:get(connections, sys:get_state(Coordinator))
                        ),
                        NetworkPids = lists:usort([
                            Pid
                         || Entry <- Connections,
                            Key <- [worker, gun, holder],
                            Pid <- [maps:get(Key, Entry)],
                            is_pid(Pid)
                        ]),
                        NetworkMonitors = [{Pid, monitor(process, Pid)} || Pid <- NetworkPids],
                        exit(Owner, kill),
                        receive
                            {'DOWN', WorkerMonitor, process, Worker, killed} -> ok
                        after 2000 -> error(no_hook_cancel_cleanup)
                        end,
                        lists:foreach(
                            fun({Pid, Monitor}) ->
                                receive
                                    {'DOWN', Monitor, process, Pid, _} -> ok
                                after 2000 -> error(no_hook_network_cleanup)
                                end
                            end,
                            NetworkMonitors
                        );
                    total ->
                        receive
                            {'DOWN', WorkerMonitor, process, Worker, _} -> ok
                        after 2000 -> error(no_total_cleanup)
                        end,
                        case Fin of
                            nofin -> Peer ! abort;
                            fin -> ok
                        end,
                        receive
                            {Tag, result, {error, #{kind := timeout, phase := total}}} -> ok
                        after 2000 -> error(no_total_timeout)
                        end;
                    _ ->
                        %% The configured read budget is25ms. The callback stays
                        %% blocked for100ms, without increasing that budget.
                        receive
                            {Tag, result, Unexpected} -> error({premature_hook_result, Unexpected})
                        after 100 -> ok
                        end,
                        ?assert(is_process_alive(Worker)),
                        Worker ! {Tag, release},
                        _ =
                            case {Fin, Outcome} of
                                {nofin, success} ->
                                    Peer ! {finish, <<"done">>};
                                {nofin, read_timeout} ->
                                    %% Let the unchanged25ms read budget expire before
                                    %% closing the controlled peer, independently of
                                    %% the1000ms graceful-shutdown escalation.
                                    receive
                                    after 100 -> ok
                                    end,
                                    Peer ! abort;
                                _ ->
                                    ok
                            end,
                        ExpectedKind =
                            case Outcome of
                                read_timeout -> timeout;
                                success -> ok
                            end,
                        receive
                            {Tag, result, Result} ->
                                case ExpectedKind of
                                    ok ->
                                        {ok, Response} = Result,
                                        ExpectedBytes =
                                            case Fin of
                                                fin -> <<>>;
                                                nofin -> <<"done">>
                                            end,
                                        ?assertEqual(ExpectedBytes, openai_response:body(Response));
                                    timeout ->
                                        ?assertMatch(
                                            {error, #{kind := timeout, phase := read}}, Result
                                        )
                                end
                        after 2000 -> error(no_resumed_result)
                        end,
                        receive
                            {'DOWN', WorkerMonitor, process, Worker, normal} -> ok
                        after 2000 -> error(no_hook_worker_down)
                        end
                end
        end,
        receive
            {'DOWN', OwnerMonitor, process, Owner, Reason} ->
                case Outcome of
                    cancellation -> ?assertEqual(killed, Reason);
                    _ -> ?assertEqual(normal, Reason)
                end
        after 2000 -> error(no_hook_owner_down)
        end
    after
        case is_process_alive(Owner) of
            true -> exit(Owner, kill);
            false -> ok
        end,
        demonitor(OwnerMonitor, [flush]),
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "An idle deadline is expired before its timer is delivered: checkout retires it, waits for DOWN to free capacity and preserves FIFO for following requests.".
idle_expiry_before_timer(_) ->
    Fixture = openai_https_fixture:start(#{observer => self()}),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        timeout => null,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        transport_limits => #{
            max_requests => 2,
            max_connections => 1,
            pool_wait => true,
            max_waiters => 2,
            keepalive_expiry_ms => 60000
        }
    }),
    try
        {ok, _} = openai:get(Client, <<"/echo">>, #{response_mode => json}),
        #{connection := OldPeer} = observed_request(),
        {ok, Coordinator, _, _} = openai_client:http_target(Client),
        #{connections := Entries} = sys:get_state(Coordinator),
        [#{phase := idle, worker := Worker, gun := Gun}] = maps:values(Entries),
        WorkerMonitor = monitor(process, Worker),
        GunMonitor = monitor(process, Gun),
        %% The original timer remains60s in the future. Moving only the
        %% deadline models delayed timer delivery without waiting on a race.
        _ = sys:replace_state(Coordinator, fun(#{connections := Current} = State) ->
            State#{
                connections := maps:map(
                    fun(_, Entry) ->
                        Entry#{idle_deadline := erlang:monotonic_time(millisecond) - 1}
                    end,
                    Current
                )
            }
        end),
        First = pool_start(Client, #{}),
        FirstHandler =
            receive
                {fixture_request, Handler, #{path := <<"/v1/hold">>, connection := Peer}} ->
                    ?assertNotEqual(OldPeer, Peer),
                    Handler
            after 2000 -> error(no_replacement_connection)
            end,
        receive
            {'DOWN', WorkerMonitor, process, Worker, _} -> ok
        after 2000 -> error(no_expired_worker_down)
        end,
        receive
            {'DOWN', GunMonitor, process, Gun, _} -> ok
        after 2000 -> error(no_expired_gun_down)
        end,
        Second = pool_start(Client, #{}),
        pool_waiters(Coordinator, 1),
        ?assertEqual(1, map_size(maps:get(connections, sys:get_state(Coordinator)))),
        FirstHandler ! release,
        pool_result(First),
        SecondHandler = pool_observe(),
        SecondHandler ! release,
        pool_result(Second),
        pool_waiters(Coordinator, 0)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "Frozen environment mounts match saved pinned CGI/case/NO_PROXY host, port, IPv4 and IPv6/CIDR vectors without DNS or HTTP; invalid bypass patterns are ignored.".
environment_proxy_reference(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "environment-proxy.json")
    ),
    lists:foreach(
        fun(
            #{
                <<"environment">> := Variables,
                <<"projection">> := Projection,
                <<"cases">> := Cases
            }
        ) ->
            Pairs = [
                {binary_to_list(Key), binary_to_list(Value)}
             || {Key, Value} <- maps:to_list(Variables)
            ],
            ?assertEqual(Projection, openai_proxy_routes:environment(Pairs)),
            Resolved = fun(_) -> {ok, openai_proxy_routes:mounts(Projection)} end,
            {ok, Client} = openai:new(#{
                api_key => <<"fake">>, trust_env => true, proxy_resolver => Resolved
            }),
            try
                {ok, #{transport := Transport}} = openai_client:config(Client),
                lists:foreach(
                    fun(#{<<"url">> := URL, <<"proxy">> := Expected}) ->
                        Selected = maps:get(proxy, openai_proxy_routes:select(URL, Transport)),
                        Actual =
                            case Selected of
                                null -> null;
                                #{url := ProxyURL} -> ProxyURL
                            end,
                        ?assertEqual(Expected, Actual)
                    end,
                    Cases
                )
            after
                ok = openai:close(Client)
            end
        end,
        json:decode(Bytes)
    ).

-doc "Client new snapshots environment once; copy inherits routes, null is direct, trust_env false disables discovery and a resolver cannot replace shared routing through copy.".
environment_proxy_copy(_) ->
    Names = [
        "http_proxy",
        "HTTP_PROXY",
        "https_proxy",
        "HTTPS_PROXY",
        "all_proxy",
        "ALL_PROXY",
        "no_proxy",
        "NO_PROXY"
    ],
    Saved = [{Name, os:getenv(Name)} || Name <- Names],
    try
        lists:foreach(fun(Name) -> os:unsetenv(Name) end, Names),
        os:putenv("https_proxy", "http://first.invalid:8080"),
        {ok, Client} = openai:new(#{api_key => <<"fake">>}),
        try
            os:putenv("https_proxy", "http://second.invalid:8080"),
            {ok, Copy} = openai:copy(Client, #{}),
            {ok, Direct} = openai:copy(Client, #{proxy => null}),
            lists:foreach(
                fun(View) ->
                    {ok, #{transport := Transport}} = openai_client:config(View),
                    ?assertMatch(
                        #{proxy := #{url := <<"http://first.invalid:8080">>}},
                        openai_proxy_routes:select(<<"https://target.invalid/">>, Transport)
                    )
                end,
                [Client, Copy]
            ),
            {ok, #{transport := DirectTransport}} = openai_client:config(Direct),
            ?assertMatch(
                #{proxy := null},
                openai_proxy_routes:select(<<"https://target.invalid/">>, DirectTransport)
            ),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:copy(Client, #{proxy_resolver => fun(_) -> {ok, []} end})
            ),
            {ok, Isolated} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
            try
                {ok, #{transport := IsolatedTransport}} = openai_client:config(Isolated),
                ?assertMatch(
                    #{proxy := null},
                    openai_proxy_routes:select(<<"https://target.invalid/">>, IsolatedTransport)
                )
            after
                ok = openai:close(Isolated)
            end
        after
            ok = openai:close(Client)
        end
    after
        lists:foreach(
            fun
                ({Name, false}) -> os:unsetenv(Name);
                ({Name, Value}) -> os:putenv(Name, Value)
            end,
            Saved
        )
    end.

-doc "Explicit null and trust_env=false bypass resolver discovery; an opt-in resolver runs once at new, copies retain frozen routes, and replacement by copy is rejected before callbacks.".
resolver_snapshot(_) ->
    Counter = atomics:new(1, []),
    Resolver = fun(#{platform := _, environment := _}) ->
        atomics:add(Counter, 1, 1),
        {ok, [#{match => <<"all://">>, proxy => <<"http://resolver.invalid:8080">>}]}
    end,
    lists:foreach(
        fun(Options) ->
            {ok, Client} = openai:new(Options#{api_key => <<"fake">>, proxy_resolver => Resolver}),
            try
                ?assertEqual(0, atomics:get(Counter, 1))
            after
                ok = openai:close(Client)
            end
        end,
        [#{trust_env => false}, #{proxy => null}]
    ),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, proxy_resolver => Resolver}),
    try
        ?assertEqual(1, atomics:get(Counter, 1)),
        {ok, Copy} = openai:copy(Client, #{}),
        {ok, #{transport := Transport}} = openai_client:config(Copy),
        ?assertMatch(
            #{proxy := #{url := <<"http://resolver.invalid:8080">>}},
            openai_proxy_routes:select(<<"https://target.invalid/">>, Transport)
        ),
        ?assertEqual(1, atomics:get(Counter, 1)),
        ?assertMatch(
            {error, #{kind := invalid_argument}}, openai:copy(Client, #{proxy_resolver => Resolver})
        ),
        ?assertEqual(1, atomics:get(Counter, 1))
    after
        ok = openai:close(Client)
    end.

-doc "Protocol sets validate across ordinary/Azure/Bedrock clients, normalize both orders to identical reuse, reject HTTP2-only WSS and never fall back to HTTP1 for an HTTP2-only target.".
protocol_configuration(_) ->
    Constructors = [
        fun(Options) -> openai:new(Options) end,
        fun(Options) -> openai_azure:new(Options#{api_version => <<"fixture">>}) end,
        fun(Options) -> openai_bedrock:new(Options#{aws_region => <<"us-east-1">>}) end
    ],
    lists:foreach(
        fun(New) ->
            Common = #{
                api_key => <<"fake">>, trust_env => false, base_url => <<"https://localhost/v1">>
            },
            lists:foreach(
                fun(Value) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}}, New(Common#{protocols => Value})
                    )
                end,
                [[], [http, http], [http2, http2], [unknown], null, true]
            ),
            {ok, Client} = New(Common),
            try
                {ok, Config} = openai_client:config(Client),
                ?assertEqual([http], maps:get(protocols, maps:get(transport, Config))),
                {ok, First} = openai:copy(Client, #{protocols => [http, http2]}),
                {ok, Second} = openai:copy(First, #{protocols => [http2, http]}),
                {ok, FirstConfig} = openai_client:config(First),
                {ok, SecondConfig} = openai_client:config(Second),
                ?assertEqual(maps:get(transport, FirstConfig), maps:get(transport, SecondConfig)),
                ?assertEqual({ok, Config}, openai_client:config(Client)),
                {ok, Strict} = openai:copy(Client, #{protocols => [http2]}),
                ?assertMatch(
                    {error, #{kind := unsupported_option}},
                    openai_realtime:connect(Strict, #{model => <<"fake">>})
                )
            after
                ok = openai:close(Client)
            end
        end,
        Constructors
    ),
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/v1/protocol">> => lists:duplicate(
                2,
                #{response => #{status => 200, headers => #{}, body => <<"ok">>}}
            )
        }
    }),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        protocols => [http, http2],
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    try
        {ok, _} = openai:get(Client, <<"/protocol">>, #{response_mode => binary}),
        FirstRequest = observed_request(),
        {ok, Copy} = openai:copy(Client, #{protocols => [http2, http]}),
        {ok, _} = openai:get(Copy, <<"/protocol">>, #{response_mode => binary}),
        SecondRequest = observed_request(),
        ?assertEqual('HTTP/2', maps:get(version, FirstRequest)),
        ?assertEqual(maps:get(connection, FirstRequest), maps:get(connection, SecondRequest))
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end,
    HTTP1 = openai_https_fixture:start(#{http1_only => true}),
    {ok, StrictClient} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        protocols => [http2],
        timeout => 1000,
        base_url => <<(maps:get(url, HTTP1))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, HTTP1)}
    }),
    try
        ?assertMatch(
            {error, _}, openai:get(StrictClient, <<"/models">>, #{response_mode => binary})
        )
    after
        ok = openai:close(StrictClient),
        ok = openai_https_fixture:stop(HTTP1)
    end.

-doc "HTTP1 CONNECT control negotiation is independent from target HTTP2-only TLS ALPN for plaintext and TLS proxies; no target protocol is silently replaced.".
protocol_proxy_target(_) ->
    lists:foreach(
        fun(Plain) ->
            Target = openai_https_fixture:start(#{
                observer => self(),
                dns_names => ["target.invalid"],
                routes => #{
                    <<"/v1/protocol">> => [
                        #{response => #{status => 200, headers => #{}, body => <<"target-h2">>}}
                    ]
                }
            }),
            Proxy = openai_https_fixture:start(#{
                plain_proxy => Plain,
                proxy => #{
                    target => maps:get(url, Target), authorities => [<<"target.invalid:443">>]
                }
            }),
            #{port := ProxyPort} = uri_string:parse(maps:get(url, Proxy)),
            ProxySettings =
                case Plain of
                    true ->
                        #{url => <<"http://localhost:", (integer_to_binary(ProxyPort))/binary>>};
                    false ->
                        #{
                            url => maps:get(url, Proxy),
                            tls => #{cacerts => maps:get(cacerts, Proxy)}
                        }
                end,
            {ok, Client} = openai:new(#{
                api_key => <<"fake">>,
                trust_env => false,
                max_retries => 0,
                timeout => 2000,
                protocols => [http2],
                base_url => <<"https://target.invalid/v1">>,
                tls => #{cacerts => maps:get(cacerts, Target)},
                proxy => ProxySettings
            }),
            try
                {ok, Response} = openai:get(Client, <<"/protocol">>, #{response_mode => binary}),
                ?assertEqual(<<"target-h2">>, openai_response:body(Response)),
                ?assertEqual('HTTP/2', maps:get(version, observed_request()))
            after
                ok = openai:close(Client),
                ok = openai_https_fixture:stop(Proxy),
                ok = openai_https_fixture:stop(Target)
            end
        end,
        [true, false]
    ).
