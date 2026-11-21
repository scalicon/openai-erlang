%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_transport_policy_SUITE).

-moduledoc "HTTPS URL, redirect, TLS and CONNECT policy regressions; fake credentials only.".

-include_lib("stdlib/include/assert.hrl").
-include_lib("public_key/include/public_key.hrl").

-export([
    all/0,
    init_per_testcase/2,
    end_per_testcase/2,
    connect_spike/1,
    absolute_query/1,
    foreign_credentials/1,
    redirects/1,
    redirect_origins/1,
    redirect_round_trip/1,
    redirect_bounds/1,
    redirect_cleanup/1,
    tls_configuration/1,
    mtls_isolation/1,
    proxy_requests/1,
    proxy_failures/1,
    proxy_cleanup/1,
    transport_options/1
]).

all() ->
    [
        connect_spike,
        absolute_query,
        foreign_credentials,
        redirects,
        redirect_origins,
        redirect_round_trip,
        redirect_bounds,
        redirect_cleanup,
        tls_configuration,
        mtls_isolation,
        proxy_requests,
        proxy_failures,
        proxy_cleanup,
        transport_options
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    application:stop(openai).

connect_spike(_) ->
    ?assertError(
        invalid_fixture_options, openai_https_fixture:start(#{proxy => #{}, routes => #{}})
    ),
    Target = openai_https_fixture:start(#{observer => self()}),
    Proxy = openai_https_fixture:start(#{
        observer => self(),
        proxy => #{
            target => maps:get(url, Target), authorization => <<"Basic ZmFrZTpmYWtl">>
        }
    }),
    #{port := Port} = uri_string:parse(maps:get(url, Proxy)),
    #{port := TargetPort} = uri_string:parse(maps:get(url, Target)),
    {ok, Gun} = gun:open("localhost", Port, #{
        transport => tls,
        protocols => [http],
        retry => 0,
        supervise => false,
        tls_opts => tls(Proxy)
    }),
    unlink(Gun),
    M = monitor(process, Gun),
    try
        {ok, http} = gun:await_up(Gun, 3000),
        Tunnel = gun:connect(
            Gun,
            #{
                host => "localhost",
                port => TargetPort,
                transport => tls,
                protocols => [http],
                tls_opts => tls(Target),
                tls_handshake_timeout => 2000
            },
            [{<<"proxy-authorization">>, <<"Basic ZmFrZTpmYWtl">>}]
        ),
        ProxyPid =
            receive
                {fixture_connect, Pid, true} -> Pid
            after 3000 -> error(proxy_not_connected)
            end,
        PM = monitor(process, ProxyPid),
        receive
            {gun_response, Gun, Tunnel, fin, 200, _} -> ok
        after 3000 -> error(connect_response_missing)
        end,
        receive
            {gun_tunnel_up, Gun, Tunnel, http} -> ok
        after 3000 -> error(tunnel_not_ready)
        end,
        Socket = maps:get(socket, gun:info(Gun)),
        ?assert(is_pid(Socket)),
        TM = monitor(process, Socket),
        lists:foreach(
            fun(_) ->
                Stream = gun:request(
                    Gun,
                    <<"GET">>,
                    <<"/v1/echo">>,
                    [],
                    <<>>,
                    #{tunnel => Tunnel}
                ),
                {response, nofin, 200, _} = gun:await(Gun, Stream, 3000),
                {ok, _} = gun:await_body(Gun, Stream, 3000),
                receive
                    {fixture_request, _, _} -> ok
                after 3000 -> error(no_target_request)
                end
            end,
            [first, reused]
        ),
        ok = gun:shutdown(Gun),
        down(M, Gun),
        down(TM, Socket),
        down(PM, ProxyPid)
    after
        exit(Gun, kill),
        ok = openai_https_fixture:stop(Proxy),
        ok = openai_https_fixture:stop(Target)
    end.

absolute_query(_) ->
    with_fixture(#{observer => self()}, fun(F) ->
        with_client(F, #{default_query => #{<<"default">> => <<"yes">>}}, fun(C, _) ->
            URL = <<(maps:get(url, F))/binary, "v1/echo?tag=a&tag=b&sig=a%2Fb">>,
            {ok, _} = call(C, get, URL, #{}),
            ?assertEqual(<<"tag=a&sig=a%2Fb&default=yes">>, maps:get(query, observed())),
            {ok, Clean} = openai:with_options(C, #{set_default_query => #{}}),
            {ok, _} = call(Clean, get, URL, #{}),
            ?assertEqual(<<"tag=a&tag=b&sig=a%2Fb">>, maps:get(query, observed())),
            {ok, _} = call(Clean, get, URL, #{query => [{<<"x">>, [<<"a">>, <<"b">>]}]}),
            ?assertEqual(<<"tag=a&sig=a%2Fb&x%5B%5D=a&x%5B%5D=b">>, maps:get(query, observed())),
            {ok, _} = call(
                Clean,
                get,
                <<"/echo?tag=a&tag=b">>,
                #{query => #{<<"tag">> => omit}}
            ),
            ?assertEqual(<<"tag=a&tag=b">>, maps:get(query, observed())),
            {ok, _} = call(
                Clean,
                get,
                <<"/echo?tag=a&tag=b">>,
                #{query => #{<<"tag">> => null}}
            ),
            ?assertEqual(<<>>, maps:get(query, observed()))
        end)
    end).

transport_options(_) ->
    with_fixture(
        #{
            observer => self(),
            routes => #{
                <<"/v1/start">> =>
                    [
                        step(302, #{<<"location">> => <<"/not-followed">>}),
                        step(302, #{<<"location">> => <<"/not-followed">>})
                    ]
            }
        },
        fun(F) ->
            with_client(F, #{}, fun(C, _) ->
                {ok, #{follow_redirects := true, max_redirects := 20}} = openai_client:config(C),
                {ok, NoFollow} = openai:with_options(C, #{
                    follow_redirects => false, max_redirects => 0
                }),
                {ok, Same} = openai:with_options(NoFollow, #{follow_redirects => undefined}),
                {ok, #{status := 302}} = call(Same, get, <<"/start">>, #{}),
                _ = observed(),
                {ok, Zero} = openai:with_options(C, #{max_redirects => 0}),
                ?assertMatch(
                    {error, #{kind := too_many_redirects}}, call(Zero, get, <<"/start">>, #{})
                ),
                _ = observed(),
                lists:foreach(
                    fun(Bad) ->
                        ?assertMatch(
                            {error, #{kind := invalid_argument}}, openai:with_options(C, Bad)
                        ),
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            openai:new(Bad#{api_key => <<"fake">>})
                        )
                    end,
                    [
                        #{follow_redirects => null},
                        #{follow_redirects => <<"true">>},
                        #{max_redirects => -1},
                        #{max_redirects => 1.0},
                        #{trust_env => null}
                    ]
                )
            end)
        end
    ).

foreign_credentials(_) ->
    with_fixture(#{observer => self()}, fun(Source) ->
        with_fixture(#{observer => self()}, fun(Target) ->
            Parent = self(),
            Tag = make_ref(),
            Provider = fun() ->
                Parent ! {provider, Tag},
                <<"fake-provider">>
            end,
            with_client(
                Source,
                #{
                    api_key => Provider,
                    organization => <<"fake-org">>,
                    project => <<"fake-project">>,
                    default_headers => [{<<"X-Account">>, <<"fake-secret">>}],
                    tls => #{cacerts => roots(Source, Target)}
                },
                fun(C, Coordinator) ->
                    URL = <<(maps:get(url, Target))/binary, "v1/echo?sig=a%2Fb">>,
                    lists:foreach(
                        fun(Headers) ->
                            ?assertMatch(
                                {error, #{kind := invalid_argument}},
                                call(C, get, URL, #{headers => Headers})
                            )
                        end,
                        [
                            [],
                            [{<<"authorization">>, <<"Bearer fake-override">>}],
                            [{<<"Authorization">>, omit}, {<<"authorization">>, <<"fake">>}]
                        ]
                    ),
                    receive
                        {provider, Tag} -> error(provider_called_for_denied_origin)
                    after 0 -> ok
                    end,
                    ?assertEqual(#{}, maps:get(connections, sys:get_state(Coordinator))),
                    ?assertEqual(0, accepted(Target)),
                    {ok, _} = call(C, get, URL, #{headers => [{<<"AuThOrIzAtIoN">>, omit}]}),
                    receive
                        {provider, Tag} -> ok
                    after 1000 -> error(provider_not_called)
                    end,
                    Info = observed(),
                    ?assertEqual(<<"sig=a%2Fb">>, maps:get(query, Info)),
                    lists:foreach(
                        fun(K) ->
                            ?assert(not maps:is_key(K, maps:get(headers, Info)))
                        end,
                        [
                            <<"authorization">>,
                            <<"openai-organization">>,
                            <<"openai-project">>,
                            <<"x-account">>
                        ]
                    ),
                    {ok, Failed} = openai:with_options(C, #{
                        api_key => fun provider_failure/0
                    }),
                    ?assertMatch(
                        {error, #{kind := credential_provider_failed}},
                        call(Failed, get, URL, #{headers => [{<<"authorization">>, omit}]})
                    ),
                    no_request()
                end
            )
        end)
    end).

redirects(_) ->
    lists:foreach(
        fun({Status, Method, Expected}) ->
            Routes = #{
                <<"/v1/start">> => [step(Status, #{<<"location">> => <<"../done?hop=1">>})],
                <<"/done">> => [step(200, #{})]
            },
            with_fixture(#{observer => self(), routes => Routes}, fun(F) ->
                Parent = self(),
                Tag = make_ref(),
                Provider = fun() ->
                    Parent ! {provider, Tag},
                    <<"fake-key">>
                end,
                with_client(
                    F,
                    #{api_key => Provider, default_query => #{<<"first">> => <<"yes">>}},
                    fun(C, _) ->
                        {ok, #{status := 200}} = call(C, Method, <<"/start">>, #{
                            body => <<"payload">>
                        }),
                        First = observed(),
                        Last = observed(),
                        ?assertEqual(<<"first=yes">>, maps:get(query, First)),
                        ?assertEqual(<<"/done">>, maps:get(path, Last)),
                        ?assertEqual(<<"hop=1">>, maps:get(query, Last)),
                        ?assertEqual(Expected, maps:get(method, Last)),
                        ?assertEqual(
                            case Expected of
                                <<"GET">> -> <<>>;
                                _ -> <<"payload">>
                            end,
                            maps:get(body, Last)
                        ),
                        ?assert(maps:get(authorization, Last) =:= <<"Bearer fake-key">>),
                        receive
                            {provider, Tag} -> ok
                        after 1000 -> error(missing_provider)
                        end,
                        receive
                            {provider, Tag} -> error(provider_repeated_on_redirect)
                        after 0 -> ok
                        end,
                        ok = openai_https_fixture:assert_complete(F)
                    end
                )
            end)
        end,
        [
            {301, post, <<"GET">>},
            {302, put, <<"GET">>},
            {303, patch, <<"GET">>},
            {307, post, <<"POST">>},
            {308, put, <<"PUT">>}
        ]
    ).

redirect_origins(_) ->
    with_fixture(#{observer => self()}, fun(Source) ->
        TargetRoutes = #{
            <<"/go">> => [
                step(
                    307,
                    #{<<"location">> => <<(maps:get(url, Source))/binary, "v1/echo">>}
                )
            ]
        },
        with_fixture(#{observer => self(), routes => TargetRoutes}, fun(Target) ->
            %% The built-in echo returns bytes, so provide the initial redirect via another route fixture.
            SourceRoutes = #{
                <<"/start">> => [
                    step(
                        302,
                        #{<<"location">> => <<(maps:get(url, Target))/binary, "go">>}
                    )
                ]
            },
            with_fixture(#{observer => self(), routes => SourceRoutes}, fun(Start) ->
                Parent = self(),
                Tag = make_ref(),
                with_client(
                    Start,
                    #{
                        api_key => fun() ->
                            Parent ! {provider, Tag},
                            <<"fake-key">>
                        end,
                        organization => <<"fake-org">>,
                        project => <<"fake-project">>,
                        default_headers => [{<<"X-Account">>, <<"fake-secret">>}],
                        tls => #{
                            cacerts => lists:usort(
                                roots(Start, Target) ++ maps:get(cacerts, Source)
                            )
                        }
                    },
                    fun(C, _) ->
                        {ok, #{status := 200}} = call(
                            C,
                            post,
                            <<(maps:get(url, Start))/binary, "start">>,
                            #{body => <<"payload">>}
                        ),
                        _ = observed(),
                        Foreign = observed(),
                        Last = observed(),
                        lists:foreach(
                            fun(Info) ->
                                Headers = maps:get(headers, Info),
                                lists:foreach(
                                    fun(K) ->
                                        ?assert(not maps:is_key(K, Headers))
                                    end,
                                    [
                                        <<"authorization">>,
                                        <<"openai-organization">>,
                                        <<"openai-project">>,
                                        <<"x-account">>
                                    ]
                                )
                            end,
                            [Foreign, Last]
                        ),
                        receive
                            {provider, Tag} -> ok
                        after 1000 -> error(missing_provider)
                        end,
                        receive
                            {provider, Tag} -> error(extra_provider)
                        after 0 -> ok
                        end
                    end
                )
            end)
        end)
    end).

redirect_round_trip(_) ->
    %% Resolve the ephemeral-port cycle before admitting any requests. This uses
    %% the existing test-only scenario process, without changing fixture/runtime APIs.
    with_fixture(#{observer => self(), routes => #{}}, fun(A) ->
        Back = <<(maps:get(url, A))/binary, "v1/returned">>,
        with_fixture(
            #{
                observer => self(),
                routes => #{
                    <<"/go">> =>
                        [step(307, #{<<"location">> => Back})]
                }
            },
            fun(B) ->
                Routes = #{
                    <<"/v1/start">> => [
                        step(302, #{
                            <<"location">> =>
                                <<(maps:get(url, B))/binary, "go">>
                        })
                    ],
                    <<"/v1/returned">> => [step(200, #{})]
                },
                _ = sys:replace_state(maps:get(scenario, A), fun(State) ->
                    State#{routes := Routes}
                end),
                Parent = self(),
                Tag = make_ref(),
                Calls = atomics:new(1, []),
                Provider = fun() ->
                    atomics:add(Calls, 1, 1),
                    Parent ! {round_trip_provider, Tag, self()},
                    <<"fake-round-trip-key">>
                end,
                with_client(
                    A,
                    #{
                        api_key => Provider,
                        organization => <<"fake-org">>,
                        project => <<"fake-project">>,
                        default_headers => [
                            {<<"X-Account">>, <<"fake-account">>},
                            {<<"X-Custom">>, <<"fake-custom">>}
                        ],
                        tls => #{cacerts => roots(A, B)}
                    },
                    fun(C, Coordinator) ->
                        {ok, Effective} = openai_client:config(C),
                        ?assertEqual(
                            <<(maps:get(url, A))/binary, "v1">>, maps:get(base_url, Effective)
                        ),
                        {ok, #{status := 200}} = call(C, post, <<"/start">>, #{
                            body => <<"payload">>
                        }),
                        First = observed(),
                        Foreign = observed(),
                        Returned = observed(),
                        ?assertEqual(
                            [<<"/v1/start">>, <<"/go">>, <<"/v1/returned">>],
                            [maps:get(path, Info) || Info <- [First, Foreign, Returned]]
                        ),
                        FirstHeaders = maps:get(headers, First),
                        ?assert(
                            maps:get(<<"authorization">>, FirstHeaders, undefined) =:=
                                <<"Bearer fake-round-trip-key">>
                        ),
                        Removed = [
                            <<"openai-organization">>,
                            <<"openai-project">>,
                            <<"x-account">>,
                            <<"x-custom">>
                        ],
                        lists:foreach(
                            fun(K) ->
                                ?assert(maps:is_key(K, FirstHeaders))
                            end,
                            Removed
                        ),
                        lists:foreach(
                            fun(Info) ->
                                Headers = maps:get(headers, Info),
                                lists:foreach(
                                    fun(K) ->
                                        ?assert(not maps:is_key(K, Headers))
                                    end,
                                    [<<"authorization">> | Removed]
                                )
                            end,
                            [Foreign, Returned]
                        ),
                        ?assertEqual(1, atomics:get(Calls, 1)),
                        ProviderPid =
                            receive
                                {round_trip_provider, Tag, Pid} -> Pid
                            after 1000 -> error(round_trip_provider_missing)
                            end,
                        ProviderMonitor = monitor(process, ProviderPid),
                        down(ProviderMonitor, ProviderPid),
                        ok = openai_https_fixture:assert_complete(A),
                        ok = openai_https_fixture:assert_complete(B),
                        %% Prior hops were retired before the final lease was acquired.
                        [Entry] = maps:values(maps:get(connections, sys:get_state(Coordinator))),
                        Resources =
                            [Coordinator, maps:get(worker, Entry), maps:get(gun, Entry)] ++
                                lists:usort([
                                    maps:get(connection, Info)
                                 || Info <- [First, Foreign, Returned]
                                ]),
                        Monitors = [{monitor(process, Pid), Pid} || Pid <- Resources],
                        ok = openai:close(C),
                        lists:foreach(
                            fun({M, Pid}) ->
                                down(M, Pid)
                            end,
                            Monitors
                        ),
                        ?assertMatch({error, #{kind := closed}}, openai_client:config(C)),
                        ok = openai:close(C)
                    end
                )
            end
        )
    end).

redirect_bounds(_) ->
    Last = openai_https_fixture:start(#{routes => #{<<"/v1/start">> => [step(200, #{})]}}),
    Chain = lists:foldl(
        fun(_, [Next | _] = Acc) ->
            [
                openai_https_fixture:start(#{
                    routes => #{
                        <<"/v1/start">> => [
                            step(
                                302,
                                #{<<"location">> => <<(maps:get(url, Next))/binary, "v1/start">>}
                            )
                        ]
                    }
                })
                | Acc
            ]
        end,
        [Last],
        lists:seq(1, 9)
    ),
    try
        with_client(
            hd(Chain),
            #{
                tls => #{
                    cacerts => lists:usort(
                        lists:append(
                            [maps:get(cacerts, F) || F <- Chain]
                        )
                    )
                }
            },
            fun(C, Coordinator) ->
                {ok, #{status := 200}} = call(C, get, <<"/start">>, #{}),
                ?assertEqual(1, map_size(maps:get(connections, sys:get_state(Coordinator))))
            end
        )
    after
        lists:foreach(
            fun(F) ->
                ok = openai_https_fixture:stop(F)
            end,
            Chain
        )
    end,
    lists:foreach(
        fun({Count, Expected}) ->
            Steps =
                lists:duplicate(Count, step(302, #{<<"location">> => <<"/v1/loop">>})) ++
                    [step(200, #{})],
            with_fixture(#{routes => #{<<"/v1/loop">> => Steps}}, fun(F) ->
                with_client(F, #{}, fun(C, _) ->
                    Result = call(C, get, <<"/loop">>, #{}),
                    case Expected of
                        ok -> ?assertMatch({ok, #{status := 200}}, Result);
                        error -> ?assertMatch({error, #{kind := too_many_redirects}}, Result)
                    end
                end)
            end)
        end,
        [{20, ok}, {21, error}]
    ),
    lists:foreach(
        fun(Location) ->
            with_fixture(
                #{routes => #{<<"/v1/start">> => [step(302, #{<<"location">> => Location})]}}, fun(
                    F
                ) ->
                    with_client(F, #{}, fun(C, _) ->
                        ?assertMatch(
                            {error, #{kind := invalid_redirect}}, call(C, get, <<"/start">>, #{})
                        )
                    end)
                end
            )
        end,
        [<<"http://localhost:1/forbidden">>, <<"https://user@localhost/forbidden">>]
    ).

redirect_cleanup(_) ->
    with_fixture(#{observer => self()}, fun(Target) ->
        with_fixture(
            #{
                observer => self(),
                routes => #{
                    <<"/v1/start">> => [
                        step(
                            307,
                            #{<<"location">> => <<(maps:get(url, Target))/binary, "v1/hold">>}
                        )
                    ]
                }
            },
            fun(Source) ->
                with_client(Source, #{tls => #{cacerts => roots(Source, Target)}}, fun(C, _) ->
                    Ref = make_ref(),
                    Parent = self(),
                    {Pid, M} = spawn_monitor(fun() ->
                        Parent !
                            {Ref,
                                openai_http:request(
                                    C,
                                    #{ref => Ref, method => get, path => <<"/start">>},
                                    #{timeout_ms => 3000}
                                )}
                    end),
                    _ = observed(),
                    _ = observed(),
                    ok = openai_http:cancel(C, Ref),
                    receive
                        {Ref, R} -> ?assertMatch({error, #{kind := cancelled}}, R)
                    after 3000 -> error(no_cancel_result)
                    end,
                    down(M, Pid)
                end)
            end
        )
    end).

tls_configuration(_) ->
    with_fixture(#{observer => self()}, fun(F) ->
        with_tls_files(F, fun(Files) ->
            OldFile = os:getenv("SSL_CERT_FILE"),
            OldDir = os:getenv("SSL_CERT_DIR"),
            try
                true = os:putenv("SSL_CERT_FILE", binary_to_list(maps:get(cacertfile, Files))),
                true = os:putenv("SSL_CERT_DIR", "/invalid-ignored-directory"),
                with_client(F, #{tls => #{}, trust_env => true}, fun(C, _) ->
                    {ok, _} = call(C, get, <<"/echo">>, #{}),
                    _ = observed(),
                    true = os:putenv("SSL_CERT_FILE", "/invalid-changed-file"),
                    {ok, Derived} = openai:with_options(C, #{}),
                    {ok, _} = call(Derived, get, <<"/echo">>, #{}),
                    _ = observed(),
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:new(#{
                            api_key => <<"fake">>, trust_env => true
                        })
                    ),
                    {ok, Explicit} = openai:with_options(C, #{
                        tls => #{
                            cacertfile => maps:get(cacertfile, Files)
                        }
                    }),
                    {ok, _} = call(Explicit, get, <<"/echo">>, #{}),
                    _ = observed()
                end),
                true = os:unsetenv("SSL_CERT_FILE"),
                true = os:putenv("SSL_CERT_DIR", binary_to_list(maps:get(directory, Files))),
                with_client(F, #{tls => #{}, trust_env => true}, fun(C, _) ->
                    {ok, _} = call(C, get, <<"/echo">>, #{}),
                    _ = observed()
                end)
            after
                restore("SSL_CERT_FILE", OldFile),
                restore("SSL_CERT_DIR", OldDir)
            end,
            lists:foreach(
                fun(Bad) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:new(#{
                            api_key => <<"fake">>,
                            tls => Bad,
                            trust_env => false
                        })
                    )
                end,
                [
                    #{verify => false},
                    #{certfile => <<"missing">>},
                    #{cacertfile => <<"missing">>},
                    #{cacerts => [<<"invalid DER">>]},
                    #{cacerts => maps:get(cacerts, F), cacertfile => maps:get(cacertfile, Files)}
                ]
            )
        end)
    end).

mtls_isolation(_) ->
    with_fixture(#{observer => self()}, fun(Source) ->
        with_fixture(#{observer => self(), client_auth => true}, fun(Target) ->
            with_tls_files(Target, fun(Files) ->
                ClientTLS = (maps:with([certfile, keyfile], Files))#{
                    cacerts => roots(Source, Target)
                },
                with_client(Source, #{tls => ClientTLS}, fun(C, _) ->
                    URL = <<(maps:get(url, Target))/binary, "v1/echo">>,
                    ?assertMatch(
                        {error, #{kind := connection_error}},
                        call(C, get, URL, #{headers => [{<<"authorization">>, omit}]})
                    ),
                    no_request(),
                    {ok, Trusted} = openai:with_options(C, #{base_url => maps:get(url, Target)}),
                    {ok, _} = call(Trusted, get, <<"/v1/echo">>, #{}),
                    _ = observed(),
                    {ok, Encrypted} = openai:with_options(Trusted, #{
                        tls => ClientTLS#{
                            keyfile => maps:get(encrypted_keyfile, Files),
                            password => <<"fake-password">>
                        }
                    }),
                    {ok, _} = call(Encrypted, get, <<"/v1/echo">>, #{}),
                    _ = observed(),
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:with_options(
                            Trusted,
                            #{
                                tls => ClientTLS#{
                                    keyfile => maps:get(encrypted_keyfile, Files),
                                    password => <<"wrong-fake-password">>
                                }
                            }
                        )
                    ),
                    {ok, Without} = openai:with_options(Trusted, #{
                        tls => #{cacerts => roots(Source, Target)}
                    }),
                    ?assertMatch(
                        {error, #{kind := connection_error}},
                        call(Without, get, <<"/v1/echo">>, #{})
                    ),
                    no_request(),
                    {ok, _} = call(Trusted, get, <<"/v1/echo">>, #{}),
                    _ = observed()
                end)
            end)
        end)
    end).

proxy_requests(_) ->
    with_fixture(#{observer => self()}, fun(Target) ->
        with_fixture(
            #{
                observer => self(),
                proxy => #{
                    target => maps:get(url, Target),
                    authorization => <<"Basic ZmFrZTpmYWtl">>
                }
            },
            fun(Proxy) ->
                with_client(Target, #{proxy => proxy_option(Proxy)}, fun(C, Coordinator) ->
                    {ok, _} = call(C, get, <<"/echo">>, #{}),
                    ProxyPid = proxy_connected(),
                    PM = monitor(process, ProxyPid),
                    First = observed(),
                    ?assert(not maps:is_key(<<"proxy-authorization">>, maps:get(headers, First))),
                    ?assert(maps:get(authorization, First) =:= <<"Bearer fake-key">>),
                    {ok, _} = call(C, get, <<"/echo">>, #{}),
                    ?assertEqual(maps:get(connection, First), maps:get(connection, observed())),
                    UserInfoURL = binary:replace(
                        maps:get(url, Proxy),
                        <<"https://">>,
                        <<"https://us%3Aer@">>
                    ),
                    EncodedOption = (maps:remove(auth, proxy_option(Proxy)))#{url := UserInfoURL},
                    {ok, Encoded} = openai:with_options(C, #{proxy => EncodedOption}),
                    {ok, EncodedConfig} = openai_client:config(Encoded),
                    EncodedProxy = maps:get(proxy, maps:get(transport, EncodedConfig)),
                    ?assert(
                        proplists:get_value(
                            <<"proxy-authorization">>, maps:get(headers, EncodedProxy)
                        ) =:=
                            <<"Basic dXM6ZXI6">>
                    ),
                    receive
                        {fixture_connect, _, _} -> error(proxy_not_reused)
                    after 0 -> ok
                    end,
                    {ok, Direct} = openai:with_options(C, #{proxy => null}),
                    {ok, _} = call(Direct, get, <<"/echo">>, #{}),
                    ?assertNotEqual(maps:get(connection, First), maps:get(connection, observed())),
                    [Proxied] = [
                        E
                     || E <- maps:values(maps:get(connections, sys:get_state(Coordinator))),
                        maps:is_key(tunnel, maps:get(route, E, #{}))
                    ],
                    TunnelProcess = maps:get(socket, gun:info(maps:get(gun, Proxied))),
                    ?assert(is_pid(TunnelProcess)),
                    TM = monitor(process, TunnelProcess),
                    ok = openai:close(C),
                    down(TM, TunnelProcess),
                    down(PM, ProxyPid)
                end)
            end
        )
    end).

proxy_failures(_) ->
    with_fixture(#{observer => self()}, fun(Target) ->
        with_fixture(
            #{
                observer => self(),
                proxy => #{
                    target => maps:get(url, Target),
                    authorization => <<"Basic ZmFrZTpmYWtl">>
                }
            },
            fun(Proxy) ->
                lists:foreach(
                    fun(Stage) ->
                        Option = proxy_option(Proxy),
                        {TargetCAs, ProxyConfig} =
                            case Stage of
                                proxy_tls ->
                                    {maps:get(cacerts, Target), Option#{
                                        tls => #{cacerts => maps:get(cacerts, Target)}
                                    }};
                                target_tls ->
                                    {maps:get(cacerts, Proxy), Option}
                            end,
                        with_client(
                            Target, #{tls => #{cacerts => TargetCAs}, proxy => ProxyConfig}, fun(
                                C, _
                            ) ->
                                ?assertMatch(
                                    {error, #{kind := connection_error}},
                                    call(C, get, <<"/echo">>, #{})
                                ),
                                case Stage of
                                    target_tls -> _ = proxy_connected();
                                    proxy_tls -> ok
                                end,
                                no_request(),
                                {ok, Direct} = openai:with_options(C, #{
                                    proxy => null,
                                    tls => #{cacerts => maps:get(cacerts, Target)}
                                }),
                                {ok, _} = call(Direct, get, <<"/echo">>, #{}),
                                _ = observed()
                            end
                        )
                    end,
                    [proxy_tls, target_tls]
                )
            end
        )
    end),
    lists:foreach(
        fun(Status) ->
            with_fixture(#{observer => self()}, fun(Target) ->
                with_fixture(
                    #{
                        observer => self(),
                        proxy => #{
                            target => maps:get(url, Target),
                            status => Status,
                            authorization => <<"Basic ZmFrZTpmYWtl">>
                        }
                    },
                    fun(Proxy) ->
                        with_client(Target, #{proxy => proxy_option(Proxy)}, fun(C, _) ->
                            ?assertMatch(
                                {error, #{kind := connection_error}}, call(C, get, <<"/echo">>, #{})
                            ),
                            _ = proxy_connected(),
                            no_request(),
                            {ok, Direct} = openai:with_options(C, #{proxy => null}),
                            {ok, _} = call(Direct, get, <<"/echo">>, #{}),
                            _ = observed()
                        end)
                    end
                )
            end)
        end,
        [407, 502]
    ),
    lists:foreach(
        fun(Proxy) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:new(#{api_key => <<"fake">>, proxy => Proxy})
            )
        end,
        [
            <<"http://localhost:8080">>,
            <<"socks5://localhost:8080">>,
            #{url => <<"https://localhost">>, headers => [{<<"Authorization">>, <<"fake">>}]}
        ]
    ).

proxy_cleanup(_) ->
    lists:foreach(
        fun(Action) ->
            with_fixture(#{observer => self()}, fun(Target) ->
                with_fixture(
                    #{
                        observer => self(),
                        proxy => #{
                            target => maps:get(url, Target),
                            hold => true,
                            authorization => <<"Basic ZmFrZTpmYWtl">>
                        }
                    },
                    fun(Proxy) ->
                        with_client(Target, #{proxy => proxy_option(Proxy)}, fun(C, Coordinator) ->
                            Parent = self(),
                            Ref = make_ref(),
                            Timeout =
                                case Action of
                                    timeout -> 200;
                                    _ -> 3000
                                end,
                            {Owner, OM} = spawn_monitor(fun() ->
                                Parent !
                                    {Ref,
                                        openai_http:request(
                                            C,
                                            #{
                                                ref => Ref,
                                                method => get,
                                                path => <<"/echo">>
                                            },
                                            #{timeout_ms => Timeout}
                                        )}
                            end),
                            Relay = proxy_connected(),
                            RM = monitor(process, Relay),
                            State = sys:get_state(Coordinator),
                            [Entry] = maps:values(maps:get(connections, State)),
                            Gun = maps:get(gun, Entry),
                            Worker = maps:get(worker, Entry),
                            GM = monitor(process, Gun),
                            WM = monitor(process, Worker),
                            [DriverEntry] = maps:values(maps:get(requests, State)),
                            Driver = maps:get(pid, DriverEntry),
                            DM = monitor(process, Driver),
                            case Action of
                                cancel ->
                                    ok = openai_http:cancel(C, Ref);
                                timeout ->
                                    ok;
                                close ->
                                    %% CONNECT may require the existing one-second escalation,
                                    %% equal to close's confirmation budget. Timeout is not cleanup.
                                    case openai:close(C) of
                                        ok -> ok;
                                        {error, #{kind := timeout, close_state := closing}} -> ok
                                    end;
                                coordinator ->
                                    exit(Coordinator, kill);
                                application ->
                                    ok = application:stop(openai);
                                owner ->
                                    exit(Owner, kill);
                                driver ->
                                    exit(Driver, kill)
                            end,
                            case Action of
                                owner ->
                                    ok;
                                _ ->
                                    receive
                                        {Ref, Result} -> ?assertMatch({error, _}, Result)
                                    after 4000 -> error(no_cleanup_result)
                                    end
                            end,
                            down(OM, Owner),
                            down(DM, Driver),
                            down(GM, Gun),
                            down(WM, Worker),
                            down(RM, Relay),
                            ok = openai:close(C),
                            no_request()
                        end)
                    end
                )
            end),
            {ok, _} = application:ensure_all_started(openai)
        end,
        [cancel, timeout, close, coordinator, application, owner, driver]
    ).

step(Status, Headers) ->
    #{response => #{status => Status, headers => Headers, body => <<"response">>}}.

-spec provider_failure() -> no_return().
provider_failure() ->
    error(private_reason).

with_fixture(Options, Fun) ->
    F = openai_https_fixture:start(Options),
    try
        Fun(F)
    after
        ok = openai_https_fixture:stop(F)
    end.

with_client(F, Options, Fun) ->
    Before = children(),
    {ok, C} = openai:new(
        maps:merge(
            #{
                api_key => <<"fake-key">>,
                max_retries => 0,
                base_url => <<(maps:get(url, F))/binary, "v1">>,
                trust_env => false,
                tls => #{cacerts => maps:get(cacerts, F)}
            },
            Options
        )
    ),
    [Coordinator] = children() -- Before,
    try
        Fun(C, Coordinator)
    after
        _ = openai:close(C)
    end.

children() ->
    [Pid || {_, Pid, _, _} <- supervisor:which_children(openai_sup), is_pid(Pid)].

call(C, Method, Path, Fields) ->
    openai_http:request(
        C,
        maps:merge(#{ref => make_ref(), method => Method, path => Path}, Fields),
        #{timeout_ms => 3000}
    ).

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 3000 -> error(no_request_observed)
    end.

no_request() ->
    receive
        {fixture_request, _, _} -> error(unexpected_request)
    after 0 -> ok
    end.

proxy_connected() ->
    receive
        {fixture_connect, Pid, true} -> Pid
    after 3000 -> error(no_proxy_connection)
    end.

proxy_option(F) ->
    #{
        url => maps:get(url, F),
        auth => {<<"fake">>, <<"fake">>},
        tls => #{cacerts => maps:get(cacerts, F)}
    }.

roots(A, B) ->
    lists:usort(maps:get(cacerts, A) ++ maps:get(cacerts, B)).

accepted(F) ->
    Metrics = maps:get(metrics, ranch:info(maps:get(listener, F))),
    lists:sum([N || {{conns_sup, _, accept}, N} <- maps:to_list(Metrics)]).

with_tls_files(F, Fun) ->
    Dir = filename:join(
        filename:join(project_dir(), "_checkout/tmp"),
        "tls-" ++ integer_to_list(erlang:unique_integer([positive]))
    ),
    ok = filelib:ensure_dir(Dir),
    ok = file:make_dir(Dir),
    CA = filename:join(Dir, "ca.pem"),
    Cert = filename:join(Dir, "cert.pem"),
    Key = filename:join(Dir, "key.pem"),
    Encrypted = filename:join(Dir, "encrypted.pem"),
    TLS = maps:get(tls, F),
    {Type, DER} = proplists:get_value(key, TLS),
    [Root | _] = maps:get(cacerts, F),
    #'OTPCertificate'{tbsCertificate = #'OTPTBSCertificate'{subject = Subject}} =
        public_key:pkix_decode_cert(Root, otp),
    HashFile = filename:join(Dir, public_key:short_name_hash(Subject) ++ ".0"),
    try
        ok = file:write_file(
            CA,
            public_key:pem_encode([
                {'Certificate', C, not_encrypted}
             || C <- maps:get(cacerts, F)
            ])
        ),
        ok = file:write_file(
            Cert,
            public_key:pem_encode([{'Certificate', proplists:get_value(cert, TLS), not_encrypted}])
        ),
        ok = file:write_file(Key, public_key:pem_encode([{Type, DER, not_encrypted}])),
        ok = file:write_file(
            HashFile, public_key:pem_encode([{'Certificate', Root, not_encrypted}])
        ),
        EncryptedEntry = public_key:pem_entry_encode(
            Type,
            public_key:der_decode(Type, DER),
            {{"AES-128-CBC", <<0:128>>}, "fake-password"}
        ),
        ok = file:write_file(Encrypted, public_key:pem_encode([EncryptedEntry])),
        Fun(#{
            cacertfile => list_to_binary(CA),
            certfile => list_to_binary(Cert),
            keyfile => list_to_binary(Key),
            encrypted_keyfile => list_to_binary(Encrypted),
            directory => list_to_binary(Dir)
        })
    after
        _ = file:delete(CA),
        _ = file:delete(Cert),
        _ = file:delete(Key),
        _ = file:delete(Encrypted),
        _ = file:delete(HashFile),
        ok = file:del_dir(Dir)
    end.

project_dir() ->
    filename:dirname(filename:dirname(filename:dirname(filename:dirname(code:lib_dir(openai))))).

restore(Name, false) ->
    os:unsetenv(Name);
restore(Name, Value) ->
    os:putenv(Name, Value).

tls(Fixture) ->
    [
        {verify, verify_peer},
        {cacerts, maps:get(cacerts, Fixture)},
        {server_name_indication, "localhost"},
        {customize_hostname_check, [{match_fun, public_key:pkix_verify_hostname_match_fun(https)}]}
    ].

down(M, Pid) ->
    receive
        {'DOWN', M, process, Pid, _} -> ok
    after 3000 -> error(resource_not_stopped)
    end.
