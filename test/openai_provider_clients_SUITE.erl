%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_provider_clients_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    azure_modes/1,
    azure_copy/1,
    azure_headers/1,
    azure_validation/1,
    common_null_options/1,
    azure_deployment_path/1,
    query_copy/1,
    mfa_mode_switch/1,
    pagination/1,
    option_matrix/1,
    bedrock_signing/1,
    credential_edges/1,
    stream_modes/1,
    callback_cleanup/1,
    azure_redirect/1,
    reference_vectors/1,
    azure_environment/1,
    bedrock_modes/1,
    bedrock_copy/1,
    inherited_methods/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        mfa_mode_switch,
        common_null_options,
        azure_deployment_path,
        query_copy,
        pagination,
        option_matrix,
        bedrock_signing,
        credential_edges,
        stream_modes,
        callback_cleanup,
        azure_redirect,
        reference_vectors,
        azure_modes,
        azure_copy,
        azure_headers,
        azure_validation,
        azure_environment,
        bedrock_modes,
        bedrock_copy,
        inherited_methods
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

query_copy(_) ->
    lists:foreach(
        fun(Adapter) ->
            Fixture = fixture(#{<<"/v1/probe">> => lists:duplicate(9, step(#{<<"ok">> => true}))}),
            try
                Specific =
                    case Adapter of
                        openai_azure -> #{api_version => <<"v1">>};
                        _ -> #{}
                    end,
                Base = maps:merge(
                    (options(Fixture))#{
                        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                        api_key => <<"fake">>,
                        default_query => #{
                            <<"purpose">> => <<"original">>,
                            <<"inherited">> => <<"kept">>,
                            <<"api-version">> => <<"default-v">>
                        }
                    },
                    Specific
                ),
                {ok, Client} = Adapter:new(Base),
                with_client(Client, fun() ->
                    {ok, Original} = openai_client:config(Client),
                    InitialVersion =
                        case Adapter of
                            openai_azure -> <<"v1">>;
                            _ -> <<"default-v">>
                        end,
                    {ok, Inherited} = Adapter:copy(Client, #{
                        default_query => #{
                            <<"purpose">> => undefined, <<"api-version">> => undefined
                        }
                    }),
                    assert_query(Inherited, #{
                        <<"purpose">> => <<"original">>,
                        <<"inherited">> => <<"kept">>,
                        <<"api-version">> => InitialVersion
                    }),
                    {ok, Omitted} = openai:copy(Inherited, #{
                        default_query => #{
                            <<"purpose">> => omit, <<"api-version">> => omit
                        }
                    }),
                    AzureVersion =
                        case Adapter of
                            openai_azure -> #{<<"api-version">> => <<"v1">>};
                            _ -> #{}
                        end,
                    assert_query(Omitted, AzureVersion#{<<"inherited">> => <<"kept">>}),
                    {ok, StillOmitted} = openai:with_options(Omitted, #{
                        default_query => #{
                            <<"purpose">> => undefined
                        }
                    }),
                    assert_query(StillOmitted, AzureVersion#{<<"inherited">> => <<"kept">>}),
                    {ok, Changed} = openai:copy(StillOmitted, #{
                        default_query => #{
                            <<"purpose">> => <<"changed">>, <<"api-version">> => <<"query-v">>
                        }
                    }),
                    ChangedVersion = maps:get(<<"api-version">>, AzureVersion, <<"query-v">>),
                    assert_query(Changed, #{
                        <<"purpose">> => <<"changed">>,
                        <<"inherited">> => <<"kept">>,
                        <<"api-version">> => ChangedVersion
                    }),
                    Replacement = #{
                        set_default_query => #{
                            <<"only">> => <<"set">>,
                            <<"purpose">> => undefined,
                            <<"api-version">> => undefined
                        }
                    },
                    NamedVersion =
                        case Adapter of
                            openai_azure -> #{api_version => <<"v2">>};
                            _ -> #{}
                        end,
                    {ok, Replaced} = openai:copy(Changed, maps:merge(Replacement, NamedVersion)),
                    NewAzureVersion =
                        case Adapter of
                            openai_azure -> #{<<"api-version">> => <<"v2">>};
                            _ -> #{}
                        end,
                    assert_query(Replaced, NewAzureVersion#{<<"only">> => <<"set">>}),
                    {ok, InheritedReplacement} = openai:copy(Replaced, #{
                        default_query => #{
                            <<"only">> => undefined
                        }
                    }),
                    assert_query(InheritedReplacement, NewAzureVersion#{<<"only">> => <<"set">>}),
                    {ok, Last} = openai:copy(InheritedReplacement, #{
                        set_default_query => #{
                            <<"last">> => <<"final">>, <<"api-version">> => <<"replacement">>
                        }
                    }),
                    LastVersion = maps:get(<<"api-version">>, NewAzureVersion, <<"replacement">>),
                    assert_query(Last, #{
                        <<"last">> => <<"final">>, <<"api-version">> => LastVersion
                    }),
                    {ok, Continued} = openai:copy(Last, #{
                        default_query => #{
                            <<"last">> => undefined, <<"purpose">> => <<"restored">>
                        }
                    }),
                    assert_query(Continued, #{
                        <<"last">> => <<"final">>,
                        <<"purpose">> => <<"restored">>,
                        <<"api-version">> => LastVersion
                    }),
                    assert_query(Client, #{
                        <<"purpose">> => <<"original">>,
                        <<"inherited">> => <<"kept">>,
                        <<"api-version">> => InitialVersion
                    }),
                    ?assertEqual({ok, Original}, openai_client:config(Client))
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [openai, openai_azure, openai_bedrock]
    ).

-spec assert_query(openai:client(), #{binary() => binary()}) -> ok.
assert_query(Client, Expected) ->
    {ok, #{<<"ok">> := true}} = openai:get(Client, <<"/probe">>, #{response_mode => json}),
    Request = observed(),
    ?assertEqual(Expected, maps:from_list(uri_string:dissect_query(maps:get(query, Request)))),
    ok.

common_null_options(_) ->
    lists:foreach(
        fun(Adapter) ->
            Fixture = fixture(#{<<"/v1/probe">> => lists:duplicate(2, step(#{<<"ok">> => true}))}),
            try
                Parent = self(),
                Callback = fun() ->
                    Parent ! common_credentials_called,
                    <<"fake">>
                end,
                Credentials =
                    case Adapter of
                        openai_azure -> #{api_version => <<"v">>, api_key => Callback};
                        openai_bedrock -> #{bedrock_token_provider => Callback}
                    end,
                Base = maps:merge(
                    (options(Fixture))#{
                        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                        timeout => 0,
                        total_timeout_ms => 0,
                        proxy => <<"https://unused.invalid:443">>
                    },
                    Credentials
                ),
                Clear = #{timeout => null, total_timeout_ms => null, proxy => null},
                {ok, Client} = Adapter:new(Base),
                with_client(Client, fun() ->
                    {ok, Original} = openai_client:config(Client),
                    ?assertMatch(
                        #{
                            timeout := 0,
                            total_timeout_ms := 0,
                            proxy := <<"https://unused.invalid:443">>
                        },
                        Original
                    ),
                    {ok, Copy} = openai:copy(Client, Clear),
                    {ok, Inherited} = Adapter:copy(Client, #{
                        timeout => undefined, total_timeout_ms => undefined, proxy => undefined
                    }),
                    {ok, InheritedConfig} = openai_client:config(Inherited),
                    ?assertMatch(
                        #{
                            timeout := 0,
                            total_timeout_ms := 0,
                            proxy := <<"https://unused.invalid:443">>
                        },
                        InheritedConfig
                    ),
                    lists:foreach(
                        fun(BadOptions) ->
                            ?assertMatch(
                                {error, #{kind := invalid_argument}},
                                Adapter:new(maps:merge(Base, BadOptions))
                            ),
                            ?assertMatch(
                                {error, #{kind := invalid_argument}},
                                Adapter:copy(Client, BadOptions)
                            )
                        end,
                        [
                            #{Key => null}
                         || Key <- [
                                max_retries, max_redirects, follow_redirects, trust_env, tls
                            ]
                        ] ++ [#{timeout => false}, #{total_timeout_ms => -1}, #{proxy => false}]
                    ),
                    {ok, NewNull} = Adapter:new(maps:merge(Base, Clear)),
                    with_client(NewNull, fun() ->
                        receive
                            common_credentials_called -> error(credentials_before_request)
                        after 0 -> ok
                        end,
                        lists:foreach(
                            fun(DirectClient) ->
                                {ok, Config} = openai_client:config(DirectClient),
                                ?assertMatch(
                                    #{
                                        timeout := null,
                                        total_timeout_ms := null,
                                        proxy := null,
                                        transport := #{proxy := null}
                                    },
                                    Config
                                ),
                                {ok, _} = openai:get(DirectClient, <<"/probe">>, #{
                                    response_mode => json
                                }),
                                _ = observed(),
                                receive
                                    common_credentials_called -> ok
                                after 2000 -> error(no_credentials_callback)
                                end
                            end,
                            [Copy, NewNull]
                        )
                    end),
                    ?assertEqual({ok, Original}, openai_client:config(Client))
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [openai_azure, openai_bedrock]
    ).

azure_deployment_path(_) ->
    lists:foreach(
        fun({Host, Routing, ChatPath, ResponsesPath}) ->
            Fixture = openai_https_fixture:start(#{
                observer => self(),
                dns_names => ["localhost", binary_to_list(Host)],
                routes => #{
                    ChatPath => [step(chat())],
                    ResponsesPath => [step(response())],
                    <<"/absolute">> => [step(#{<<"ok">> => true})]
                }
            }),
            try
                Proxy = openai_https_fixture:start(#{
                    proxy => #{
                        target => maps:get(url, Fixture), authorities => [<<Host/binary, ":443">>]
                    }
                }),
                try
                    {ok, Client} = openai_azure:new(
                        maps:merge(
                            (options(Fixture))#{
                                api_version => <<"v">>,
                                api_key => <<"fake">>,
                                proxy => #{
                                    url => maps:get(url, Proxy),
                                    tls => #{cacerts => maps:get(cacerts, Proxy)}
                                }
                            },
                            Routing
                        )
                    ),
                    with_client(Client, fun() ->
                        {ok, Chat} = openai_chat_completions:create(Client, #{
                            model => <<"model name">>, messages => []
                        }),
                        check_result(Chat, normal),
                        ?assertEqual(ChatPath, maps:get(path, observed())),
                        {ok, Response} = openai_responses:create(Client, #{
                            model => <<"model name">>, input => <<"hello">>
                        }),
                        check_result(Response, normal),
                        ?assertEqual(ResponsesPath, maps:get(path, observed())),
                        {ok, #{<<"ok">> := true}} = openai:get(
                            Client,
                            <<"https://", Host/binary, "/absolute">>,
                            #{response_mode => json}
                        ),
                        ?assertEqual(<<"/absolute">>, maps:get(path, observed()))
                    end),
                    ok = openai_https_fixture:assert_complete(Fixture)
                after
                    ok = openai_https_fixture:stop(Proxy)
                end
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [
            {<<"deployments-test.openai.azure.com">>,
                #{azure_endpoint => <<"https://deployments-test.openai.azure.com">>},
                <<"/openai/deployments/model%20name/chat/completions">>, <<"/openai/responses">>},
            {<<"ordinary-test.openai.azure.com">>,
                #{azure_endpoint => <<"https://ordinary-test.openai.azure.com">>},
                <<"/openai/deployments/model%20name/chat/completions">>, <<"/openai/responses">>},
            {<<"deployments-test.openai.azure.com">>,
                #{
                    base_url =>
                        <<"https://deployments-test.openai.azure.com/openai/deployments/fixed">>
                },
                <<"/openai/deployments/fixed/chat/completions">>,
                <<"/openai/deployments/fixed/responses">>}
        ]
    ).

azure_modes(_) ->
    lists:foreach(
        fun(Mode) ->
            Fixture = fixture(#{
                <<"/openai/deployments/model%20name/chat/completions">> => [step(chat())],
                <<"/openai/responses">> => [step(response())]
            }),
            try
                {ok, Client} = openai_azure:new((options(Fixture))#{
                    azure_endpoint => maps:get(url, Fixture),
                    api_version => <<"test-version">>,
                    api_key => <<"fake-key">>
                }),
                with_client(Client, fun() ->
                    {ok, Chat} = openai_chat_completions:create(
                        Client,
                        #{
                            model => <<"model name">>, messages => []
                        },
                        #{response_mode => cast(Mode, chat_completion)}
                    ),
                    check_result(Chat, Mode),
                    ChatRequest = observed(),
                    ?assertEqual(
                        <<"fake-key">>, maps:get(<<"api-key">>, maps:get(headers, ChatRequest))
                    ),
                    ?assertEqual(<<"api-version=test-version">>, maps:get(query, ChatRequest)),
                    ?assertEqual(undefined, maps:get(authorization, ChatRequest)),
                    ?assertEqual(
                        <<"model name">>,
                        maps:get(<<"model">>, json:decode(maps:get(body, ChatRequest)))
                    ),
                    {ok, Response} = openai_responses:create(Client, #{
                        model => <<"model">>, input => <<"hello">>
                    }),
                    ?assertEqual(
                        <<"response-test">>, maps:get(<<"id">>, openai_response:to_map(Response))
                    ),
                    _ = observed(),
                    ok
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [normal, raw, body]
    ).

mfa_mode_switch(_) ->
    Fixture = fixture(#{<<"/v1/probe">> => lists:duplicate(2, step(#{<<"ok">> => true}))}),
    try
        Parent = self(),
        Callback = fun(_) ->
            Parent ! unexpected_mfa,
            <<"123456">>
        end,
        {ok, Client} = openai_bedrock:new((options(Fixture))#{
            base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
            aws_region => <<"us-east-1">>,
            aws_profile => <<"not-read-until-request">>,
            mfa_token_provider => Callback
        }),
        with_client(Client, fun() ->
            {ok, Bearer} = openai:copy(Client, #{api_key => <<"fake-bearer">>}),
            {ok, _} = openai:get(Bearer, <<"/probe">>, #{response_mode => json}),
            ?assertEqual(<<"Bearer fake-bearer">>, maps:get(authorization, observed())),
            {ok, Static} = openai:copy(Client, #{
                aws_access_key_id => <<"FAKE58">>,
                aws_secret_access_key => <<"fake-secret">>
            }),
            {ok, _} = openai:get(Static, <<"/probe">>, #{response_mode => json}),
            ?assertNotEqual(
                nomatch, binary:match(maps:get(authorization, observed()), <<"Credential=FAKE58/">>)
            ),
            ?assertMatch(
                {error, _},
                openai:copy(Client, #{api_key => <<"fake">>, mfa_token_provider => Callback})
            ),
            {ok, Original} = openai_client:config(Client),
            ?assertEqual(
                Callback,
                maps:get(mfa_token_provider, maps:get(source, maps:get(provider_runtime, Original)))
            ),
            receive
                unexpected_mfa -> error(mfa_used_by_replaced_mode)
            after 0 -> ok
            end
        end),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end.

azure_copy(_) ->
    Fixture = fixture(#{
        <<"/openai/deployments/fixed/chat/completions">> => [step(chat())],
        <<"/openai/responses">> => lists:duplicate(3, step(response()))
    }),
    try
        Parent = self(),
        Callback = fun() ->
            Parent ! evaluated,
            <<"fresh-ad">>
        end,
        {ok, Client} = openai_azure:new((options(Fixture))#{
            azure_endpoint => maps:get(url, Fixture),
            azure_deployment => <<"fixed">>,
            api_version => <<"v1">>,
            api_key => <<"original">>,
            default_headers => [{<<"x-original">>, <<"kept">>}],
            default_query => #{<<"first">> => 1}
        }),
        with_client(Client, fun() ->
            {ok, Copy} = openai:copy(Client, #{
                azure_ad_token_provider => Callback,
                api_version => <<"v2">>,
                default_query => #{<<"second">> => 2}
            }),
            {ok, _} = openai_chat_completions:create(Copy, #{model => <<"ignored">>, messages => []}),
            evaluated =
                receive
                    evaluated -> evaluated
                after 1000 -> error(no_callback)
                end,
            First = observed(),
            ?assertEqual(<<"Bearer fresh-ad">>, maps:get(authorization, First)),
            ?assertEqual(<<"kept">>, maps:get(<<"x-original">>, maps:get(headers, First))),
            ?assertEqual(<<"api-version=v2&first=1&second=2">>, maps:get(query, First)),
            {ok, EmptyCopy} = openai:with_options(Copy, #{}),
            {ok, _} = openai_responses:create(EmptyCopy, #{model => <<"model">>, input => <<"x">>}),
            evaluated =
                receive
                    evaluated -> evaluated
                after 1000 -> error(no_callback)
                end,
            _ = observed(),
            {ok, _} = openai_responses:create(Client, #{model => <<"model">>, input => <<"x">>}),
            Original = observed(),
            ?assertEqual(<<"original">>, maps:get(<<"api-key">>, maps:get(headers, Original))),
            {ok, Replaced} = openai:copy(Client, #{
                base_url => <<(maps:get(url, Fixture))/binary, "openai">>,
                set_default_headers => [{<<"x-replaced">>, <<"yes">>}],
                set_default_query => #{}
            }),
            {ok, _} = openai_responses:create(Replaced, #{model => <<"model">>, input => <<"x">>}),
            Final = observed(),
            ?assertEqual(false, maps:is_key(<<"x-original">>, maps:get(headers, Final))),
            ?assertEqual(<<"api-version=v1">>, maps:get(query, Final)),
            ok = openai:close(Copy),
            ?assertEqual(true, openai:is_closed(Client))
        end),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end.

azure_headers(_) ->
    Fixture = fixture(#{<<"/openai/responses">> => lists:duplicate(4, step(response()))}),
    try
        Parent = self(),
        {ok, Client} = openai_azure:new((options(Fixture))#{
            azure_endpoint => maps:get(url, Fixture),
            api_version => <<"v">>,
            azure_ad_token_provider => fun() ->
                Parent ! evaluated,
                <<"ad">>
            end,
            default_headers => [{<<"AUTHORIZATION">>, <<"default">>}]
        }),
        with_client(Client, fun() ->
            lists:foreach(
                fun({Headers, Expected}) ->
                    {ok, _} = openai_responses:create(
                        Client,
                        #{model => <<"model">>, input => <<"x">>},
                        #{extra_headers => Headers}
                    ),
                    receive
                        evaluated -> ok
                    after 1000 -> error(no_callback)
                    end,
                    ?assertEqual(Expected, maps:get(authorization, observed()))
                end,
                [
                    {[], <<"Bearer ad">>},
                    {
                        [
                            {<<"Authorization">>, <<"early">>},
                            {<<"authorization">>, <<"late">>},
                            {<<"AUTHORIZATION">>, undefined}
                        ],
                        <<"late">>
                    },
                    {[{<<"Authorization">>, omit}], undefined},
                    {[{<<"Authorization">>, undefined}], <<"Bearer ad">>}
                ]
            )
        end),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end.

azure_validation(_) ->
    Parent = self(),
    Callback = fun() ->
        Parent ! evaluated,
        <<"fake">>
    end,
    Base = #{
        base_url => <<"https://fixture.invalid/openai">>,
        api_version => <<"v">>,
        api_key => Callback
    },
    lists:foreach(
        fun(Extra) ->
            ?assertMatch({error, _}, openai_azure:new(maps:merge(Base, Extra)))
        end,
        [
            #{azure_endpoint => <<"https://other.invalid">>},
            #{workload_identity => #{}},
            #{workload_identity => false},
            #{api_key => 1},
            #{api_version => 1},
            #{base_url => <<"http://fixture.invalid">>},
            #{azure_ad_token => <<"ad">>},
            #{unknown => true},
            #{http_client => #{}},
            #{provider => #{}}
        ]
    ),
    {ok, UppercaseClient} = openai_azure:new(Base#{
        api_key => <<"fake">>,
        base_url => <<"HTTPS://fixture.invalid/openai">>,
        trust_env => false,
        webhook_secret => <<>>
    }),
    with_client(UppercaseClient, fun() ->
        {ok, _} = openai_client:config(UppercaseClient)
    end),
    receive
        evaluated -> error(callback_before_request)
    after 0 -> ok
    end.

azure_environment(_) ->
    Variables = [
        "AZURE_OPENAI_API_KEY",
        "AZURE_OPENAI_AD_TOKEN",
        "AZURE_OPENAI_ENDPOINT",
        "OPENAI_API_VERSION"
    ],
    Saved = [{Name, os:getenv(Name)} || Name <- Variables],
    try
        true = os:putenv("AZURE_OPENAI_API_KEY", "environment-key"),
        true = os:putenv("AZURE_OPENAI_AD_TOKEN", "environment-ad"),
        true = os:putenv("AZURE_OPENAI_ENDPOINT", "https://environment.invalid"),
        true = os:putenv("OPENAI_API_VERSION", "environment-version"),
        {ok, Client} = openai_azure:new(#{}),
        with_client(Client, fun() ->
            {ok, Config} = openai_client:config(Client),
            ?assertMatch(
                #{provider_runtime := #{source := #{token := <<"environment-ad">>}}}, Config
            ),
            {ok, Copy} = openai:copy(Client, #{api_key => <<"explicit">>}),
            {ok, CopyConfig} = openai_client:config(Copy),
            ?assertMatch(
                #{
                    provider_runtime := #{
                        source := #{header := <<"api-key">>, token := <<"explicit">>}
                    }
                },
                CopyConfig
            )
        end)
    after
        lists:foreach(
            fun
                ({Name, false}) ->
                    os:unsetenv(Name);
                ({Name, Value}) ->
                    os:putenv(Name, Value)
            end,
            Saved
        )
    end.

bedrock_modes(_) ->
    lists:foreach(
        fun(Mode) ->
            Fixture = fixture(#{<<"/v1/responses">> => [step(response())]}),
            try
                {ok, Client} = openai_bedrock:new((options(Fixture))#{
                    base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                    api_key => <<"bedrock-key">>
                }),
                with_client(Client, fun() ->
                    {ok, Result} = openai_responses:create(
                        Client, #{model => <<"model">>, input => <<"x">>}, #{
                            response_mode => cast(Mode, responses)
                        }
                    ),
                    check_result(Result, Mode),
                    ?assertEqual(<<"Bearer bedrock-key">>, maps:get(authorization, observed()))
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [normal, raw, body]
    ).

pagination(_) ->
    lists:foreach(
        fun({Adapter, Mode}) ->
            Path =
                case Adapter of
                    openai_azure -> <<"/openai/models">>;
                    _ -> <<"/v1/models">>
                end,
            First = #{
                <<"object">> => <<"list">>,
                <<"data">> => [#{<<"id">> => <<"model-one">>}],
                <<"has_more">> => true
            },
            Last = #{
                <<"object">> => <<"list">>,
                <<"data">> => [#{<<"id">> => <<"model-two">>}],
                <<"has_more">> => false
            },
            Fixture = fixture(#{Path => [step(First), step(Last)]}),
            try
                Routing =
                    case Adapter of
                        openai_azure ->
                            #{
                                azure_endpoint => maps:get(url, Fixture),
                                azure_deployment => <<"fixed">>,
                                api_version => <<"v">>
                            };
                        _ ->
                            #{base_url => <<(maps:get(url, Fixture))/binary, "v1">>}
                    end,
                {ok, Client} = Adapter:new(
                    maps:merge((options(Fixture))#{api_key => <<"fake">>}, Routing)
                ),
                with_client(Client, fun() ->
                    {ok, Copy} = openai:copy(Client, #{
                        default_query => #{<<"purpose">> => <<"page">>}
                    }),
                    {ok, Result} = openai:get_api_list(
                        Copy,
                        <<"/models">>,
                        #{
                            page_kind => cursor,
                            item_mode => model,
                            response_mode => cast(Mode, page)
                        }
                    ),
                    Page = generic_result(Result, Mode),
                    ?assertEqual(true, openai_page:has_next_page(Page)),
                    ?assertMatch(#{request_id := <<"req_provider58">>}, openai_page:metadata(Page)),
                    _ = observed(),
                    {ok, NextResult} = openai_page:get_next_page(Page),
                    %% Continuations return an ordinary Page, including after
                    %% an initial raw/Body wrapper; preserve the shared contract.
                    Next = NextResult,
                    ?assertMatch(#{request_id := <<"req_provider58">>}, openai_page:metadata(Next)),
                    ?assertEqual(false, openai_page:has_next_page(Next)),
                    [Item] = openai_page:items(Next),
                    ?assertEqual(<<"model-two">>, maps:get(<<"id">>, openai_response:to_map(Item))),
                    Request = observed(),
                    Query = maps:from_list(uri_string:dissect_query(maps:get(query, Request))),
                    ?assertEqual(
                        false,
                        maps:is_key(<<"x-stainless-raw-response">>, maps:get(headers, Request))
                    ),
                    ?assertEqual(<<"model-one">>, maps:get(<<"after">>, Query)),
                    ?assertEqual(<<"page">>, maps:get(<<"purpose">>, Query)),
                    case Adapter of
                        openai_azure -> ?assertEqual(<<"v">>, maps:get(<<"api-version">>, Query));
                        _ -> ok
                    end,
                    ?assertEqual(
                        {params, #{<<"after">> => <<"model-two">>}},
                        openai_page:next_page_info(Next)
                    )
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [{Adapter, Mode} || Adapter <- [openai_azure, openai_bedrock], Mode <- [normal, raw, body]]
    ).

%% This callback deliberately never returns; the public result must stay redacted.
-spec callback_failure() -> no_return().
callback_failure() ->
    error({private, <<"never-reveal">>}).

bedrock_copy(_) ->
    Fixture = fixture(#{<<"/v1/probe">> => lists:duplicate(3, step(#{<<"ok">> => true}))}),
    Previous = os:getenv("AWS_BEARER_TOKEN_BEDROCK"),
    try
        true = os:putenv("AWS_BEARER_TOKEN_BEDROCK", "captured"),
        {ok, Client} = openai_bedrock:new((options(Fixture))#{
            base_url => <<(maps:get(url, Fixture))/binary, "v1">>
        }),
        with_client(Client, fun() ->
            true = os:putenv("AWS_BEARER_TOKEN_BEDROCK", "changed"),
            {ok, Copy} = openai:copy(Client, #{}),
            {ok, _} = openai:get(Copy, <<"/probe">>, #{response_mode => json}),
            ?assertEqual(<<"Bearer captured">>, maps:get(authorization, observed())),
            {ok, Other} = openai:copy(Copy, #{api_key => <<"replacement">>}),
            {ok, _} = openai:get(Other, <<"/probe">>, #{response_mode => json}),
            ?assertEqual(<<"Bearer replacement">>, maps:get(authorization, observed())),
            {ok, _} = openai:get(Client, <<"/probe">>, #{response_mode => json}),
            ?assertEqual(<<"Bearer captured">>, maps:get(authorization, observed())),
            lists:foreach(
                fun(Extra) ->
                    ?assertMatch({error, _}, openai:copy(Client, Extra))
                end,
                [
                    #{
                        api_key => fun() ->
                            <<"bad">>
                        end
                    },
                    #{provider => #{}},
                    #{workload_identity => #{}},
                    #{admin_api_key => <<"bad">>},
                    #{data_residency => <<"eu">>},
                    #{api_key => <<>>}
                ]
            )
        end),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        case Previous of
            false -> os:unsetenv("AWS_BEARER_TOKEN_BEDROCK");
            _ -> os:putenv("AWS_BEARER_TOKEN_BEDROCK", Previous)
        end,
        ok = openai_https_fixture:stop(Fixture)
    end.

inherited_methods(_) ->
    lists:foreach(
        fun(Adapter) ->
            Fixture = fixture(#{
                <<"/v1/echo">> => lists:duplicate(18, step(#{<<"ok">> => true})),
                <<"/v1/list">> => lists:duplicate(
                    3,
                    step(#{
                        <<"data">> => [#{<<"id">> => <<"model-one">>}], <<"object">> => <<"list">>
                    })
                )
            }),
            try
                Options = (options(Fixture))#{
                    base_url => <<(maps:get(url, Fixture))/binary, "v1">>, api_key => <<"fake">>
                },
                {ok, Client} = Adapter:new(
                    case Adapter of
                        openai_azure -> Options#{api_version => <<"v">>};
                        _ -> Options
                    end
                ),
                with_client(Client, fun() ->
                    lists:foreach(
                        fun(Mode) ->
                            lists:foreach(
                                fun(Verb) ->
                                    {ok, Result} = openai:Verb(Client, <<"/echo">>, #{
                                        response_mode => cast(Mode, json)
                                    }),
                                    ?assertEqual(#{<<"ok">> => true}, generic_result(Result, Mode)),
                                    ?assertEqual(
                                        string:uppercase(atom_to_binary(Verb)),
                                        maps:get(method, observed())
                                    )
                                end,
                                [get, post, put, patch, delete]
                            ),
                            {ok, RequestResult} = openai:request(
                                Client,
                                #{method => get, path => <<"/echo">>},
                                #{response_mode => cast(Mode, json)}
                            ),
                            ?assertEqual(#{<<"ok">> => true}, generic_result(RequestResult, Mode)),
                            _ = observed(),
                            {ok, PageResult} = openai:get_api_list(
                                Client,
                                <<"/list">>,
                                #{
                                    page_kind => cursor,
                                    item_mode => model,
                                    response_mode => cast(Mode, page)
                                }
                            ),
                            Page = generic_result(PageResult, Mode),
                            ?assertEqual(1, length(openai_page:items(Page))),
                            _ = observed()
                        end,
                        [normal, raw, body]
                    ),
                    ?assertEqual(false, openai:is_closed(Client)),
                    ?assert(is_list(openai:platform_headers()))
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [openai_azure, openai_bedrock]
    ).

fixture(Routes) ->
    openai_https_fixture:start(#{observer => self(), routes => Routes}).

options(Fixture) ->
    #{
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        trust_env => false,
        webhook_secret => <<>>,
        max_retries => 0,
        total_timeout_ms => 5000
    }.

step(Data) ->
    #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_provider58">>
            },
            body => iolist_to_binary(json:encode(Data))
        }
    }.

response() ->
    #{<<"id">> => <<"response-test">>, <<"object">> => <<"response">>, <<"output">> => []}.

chat() ->
    #{<<"id">> => <<"chat-test">>, <<"object">> => <<"chat.completion">>, <<"choices">> => []}.

check_result(Result, body) ->
    {ok, Parsed} = openai_body:parse(Result),
    ?assertEqual({ok, Parsed}, openai_body:parse(Result)),
    ?assertMatch(#{request_id := <<"req_provider58">>}, openai_body:metadata(Result)),
    ok = openai_body:release(Result),
    ?assertMatch({error, #{kind := closed}}, openai_body:parse(Result));
check_result(Result, raw) ->
    {ok, Parsed} = openai_response:parse(Result),
    ?assertEqual({ok, Parsed}, openai_response:parse(Result)),
    ?assertMatch(#{request_id := <<"req_provider58">>}, openai_response:metadata(Result));
check_result(Result, normal) ->
    ?assert(is_map(openai_response:to_map(Result))),
    ?assertMatch(#{request_id := <<"req_provider58">>}, openai_response:metadata(Result)).

cast(normal, Model) ->
    Model;
cast(raw, Model) ->
    {raw, Model};
cast(body, Model) ->
    {body, Model}.

with_client(Client, Fun) ->
    {ok, Coordinator, _, _} = openai_client:http_target(Client),
    Monitor = monitor(process, Coordinator),
    try
        Fun()
    after
        ok = openai:close(Client),
        ?assertEqual(true, openai:is_closed(Client)),
        receive
            {'DOWN', Monitor, process, Coordinator, _} -> ok
        after 2000 -> error(client_cleanup_unconfirmed)
        end
    end.

observed() ->
    receive
        {fixture_request, _, Request} -> Request
    after 2000 -> error(no_request)
    end.

%% All vectors are outputs of unchanged pinned sync and async SDK execution.
reference_vectors(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "reference-vectors.json")
    ),
    lists:foreach(
        fun(Vector) ->
            Expected = maps:get(<<"expected">>, Vector),
            Path = maps:get(<<"path">>, Expected),
            Fixture = fixture(#{Path => [step(response())]}),
            try
                Adapter =
                    case maps:get(<<"adapter">>, Vector) of
                        <<"azure">> -> openai_azure;
                        _ -> openai_bedrock
                    end,
                BaseOptions =
                    case Adapter of
                        openai_azure ->
                            #{
                                azure_endpoint => maps:get(url, Fixture),
                                api_version => <<"test-version">>
                            };
                        openai_bedrock ->
                            #{base_url => <<(maps:get(url, Fixture))/binary, "v1">>}
                    end,
                Constructor = maps:merge(
                    (options(Fixture))#{api_key => <<"fake-key">>},
                    maps:merge(BaseOptions, vector_options(maps:get(<<"options">>, Vector)))
                ),
                {ok, Client} = Adapter:new(Constructor),
                with_client(Client, fun() ->
                    Effective =
                        case maps:get(<<"copy">>, Vector) of
                            null ->
                                Client;
                            CopyOptions ->
                                {ok, Copy} = openai:copy(Client, vector_options(CopyOptions)),
                                Copy
                        end,
                    {ok, _} = vector_call(Effective, Vector),
                    Actual = observed(),
                    ?assertEqual(maps:get(<<"method">>, Expected), maps:get(method, Actual)),
                    ?assertEqual(Path, maps:get(path, Actual)),
                    ?assertEqual(
                        maps:get(<<"query">>, Expected),
                        maps:from_list(uri_string:dissect_query(maps:get(query, Actual)))
                    ),
                    ActualHeaders = maps:get(headers, Actual),
                    HeaderNames = [
                        <<"authorization">>, <<"api-key">>, <<"x-copy">>, <<"x-original">>
                    ],
                    ?assertEqual(
                        maps:get(<<"headers">>, Expected), maps:with(HeaderNames, ActualHeaders)
                    ),
                    ActualBody =
                        case maps:get(body, Actual) of
                            <<>> -> null;
                            Body -> json:decode(Body)
                        end,
                    ?assertEqual(maps:get(<<"json">>, Expected), ActualBody)
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        json:decode(Bytes)
    ).

vector_options(Options) ->
    maps:from_list([
        {
            binary_to_existing_atom(Key),
            case Key of
                <<"default_headers">> -> maps:to_list(Value);
                _ -> Value
            end
        }
     || {Key, Value} <- maps:to_list(Options)
    ]).

vector_call(Client, #{<<"method">> := <<"chat">>, <<"headers">> := Headers}) ->
    openai_chat_completions:create(Client, #{model => <<"model name">>, messages => []}, #{
        extra_headers => maps:to_list(Headers)
    });
vector_call(Client, #{<<"method">> := <<"responses">>, <<"headers">> := Headers}) ->
    openai_responses:create(Client, #{model => <<"model">>, input => <<"hello">>}, #{
        extra_headers => maps:to_list(Headers)
    });
vector_call(Client, #{<<"method">> := <<"request">>, <<"path">> := Path}) ->
    openai:request(Client, #{method => get, path => Path}, #{response_mode => json});
vector_call(Client, #{<<"method">> := Method, <<"path">> := Path}) ->
    Verb = binary_to_existing_atom(Method),
    openai:Verb(Client, Path, #{response_mode => json}).

stream_modes(_) ->
    lists:foreach(
        fun({Adapter, Mode}) ->
            Path =
                case Adapter of
                    openai_azure -> <<"/openai/responses">>;
                    _ -> <<"/v1/responses">>
                end,
            SSE =
                <<"data: {\"type\":\"response.output_text.delta\",\"delta\":\"hello\"}\n\ndata: [DONE]\n\n">>,
            Step = #{
                response => #{
                    status => 200,
                    headers => #{
                        <<"content-type">> => <<"text/event-stream">>,
                        <<"x-request-id">> => <<"req_provider58">>
                    },
                    body => SSE
                }
            },
            Fixture = fixture(#{Path => [Step, step(response())]}),
            try
                Routing =
                    case Adapter of
                        openai_azure ->
                            #{azure_endpoint => maps:get(url, Fixture), api_version => <<"v">>};
                        _ ->
                            #{base_url => <<(maps:get(url, Fixture))/binary, "v1">>}
                    end,
                {ok, Client} = Adapter:new(
                    maps:merge((options(Fixture))#{api_key => <<"fake">>}, Routing)
                ),
                with_client(Client, fun() ->
                    {ok, Result} = openai_responses:create(
                        Client,
                        #{model => <<"model">>, input => <<"x">>, stream => true},
                        #{response_mode => cast(Mode, responses)}
                    ),
                    Stream =
                        case Mode of
                            normal ->
                                Result;
                            raw ->
                                {ok, Parsed} = openai_response:parse(Result),
                                Parsed;
                            body ->
                                {ok, Parsed} = openai_body:parse(Result),
                                ?assertEqual({ok, Parsed}, openai_body:parse(Result)),
                                Parsed
                        end,
                    ?assertMatch(
                        #{request_id := <<"req_provider58">>}, openai_stream:metadata(Stream)
                    ),
                    ?assertMatch({ok, _}, openai_stream:next(Stream)),
                    ?assertEqual(eos, openai_stream:next(Stream)),
                    ok = openai_stream:close(Stream),
                    case Mode of
                        body -> ok = openai_body:release(Result);
                        _ -> ok
                    end,
                    _ = observed(),
                    {ok, _} = openai_responses:create(Client, #{
                        model => <<"model">>, input => <<"neighbor">>
                    }),
                    _ = observed()
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [{Adapter, Mode} || Adapter <- [openai_azure, openai_bedrock], Mode <- [normal, raw, body]]
    ).

callback_cleanup(_) ->
    Fixture = fixture(#{}),
    try
        Parent = self(),
        Callback = fun() ->
            Parent ! {credential_entered, self()},
            receive
                never -> <<"unused">>
            end
        end,
        {ok, Client} = openai_azure:new((options(Fixture))#{
            azure_endpoint => maps:get(url, Fixture),
            api_version => <<"v">>,
            azure_ad_token_provider => Callback
        }),
        with_client(Client, fun() ->
            {Caller, CallerMonitor} = spawn_monitor(fun() ->
                Parent !
                    {request_result, self(),
                        openai_responses:create(Client, #{model => <<"model">>, input => <<"x">>})}
            end),
            Worker =
                receive
                    {credential_entered, Pid} -> Pid
                after 2000 -> error(no_callback)
                end,
            WorkerMonitor = monitor(process, Worker),
            ok = openai:close(Client),
            receive
                {request_result, Caller, Result} -> ?assertMatch({error, _}, Result)
            after 2000 -> error(request_cleanup_timeout)
            end,
            receive
                {'DOWN', WorkerMonitor, process, Worker, _} -> ok
            after 2000 -> error(callback_cleanup_timeout)
            end,
            receive
                {'DOWN', CallerMonitor, process, Caller, _} -> ok
            after 2000 -> error(caller_cleanup_timeout)
            end
        end),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end.

azure_redirect(_) ->
    Destination = fixture(#{<<"/target">> => [step(response())]}),
    Redirect = #{
        response => #{
            status => 307,
            headers => #{
                <<"location">> =>
                    <<(maps:get(url, Destination))/binary, "target">>
            },
            body => <<>>
        }
    },
    Origin = fixture(#{<<"/openai/responses">> => [Redirect]}),
    try
        {ok, Client} = openai_azure:new((options(Origin))#{
            azure_endpoint => maps:get(url, Origin),
            api_version => <<"v">>,
            api_key => <<"must-not-leak">>,
            follow_redirects => true,
            tls => #{cacerts => maps:get(cacerts, Origin) ++ maps:get(cacerts, Destination)}
        }),
        with_client(Client, fun() ->
            {ok, _} = openai_responses:create(Client, #{model => <<"model">>, input => <<"x">>}),
            ?assertEqual(
                <<"must-not-leak">>, maps:get(<<"api-key">>, maps:get(headers, observed()))
            ),
            Headers = maps:get(headers, observed()),
            ?assertEqual(false, maps:is_key(<<"api-key">>, Headers)),
            ?assertEqual(false, maps:is_key(<<"authorization">>, Headers))
        end),
        ok = openai_https_fixture:assert_complete(Origin),
        ok = openai_https_fixture:assert_complete(Destination)
    after
        ok = openai_https_fixture:stop(Origin),
        ok = openai_https_fixture:stop(Destination)
    end.

credential_edges(_) ->
    Parent = self(),
    Empty = fun() ->
        Parent ! evaluated,
        <<>>
    end,
    Cases = [
        {#{api_key => Empty}, [], error},
        {
            #{api_key => Empty, default_headers => [{<<"api-key">>, <<"fallback">>}]},
            [],
            <<"fallback">>
        },
        {#{api_key => Empty}, [{<<"api-key">>, <<"explicit">>}], <<"explicit">>},
        {#{api_key => Empty}, [{<<"api-key">>, omit}], undefined},
        {#{azure_ad_token_provider => Empty}, [{<<"Authorization">>, <<"explicit">>}], error},
        {
            #{
                azure_ad_token_provider => fun callback_failure/0
            },
            [],
            error
        }
    ],
    lists:foreach(
        fun({CredentialOptions, Headers, Expected}) ->
            Steps =
                case Expected of
                    error -> [];
                    _ -> [step(response())]
                end,
            Fixture = fixture(#{<<"/openai/responses">> => Steps}),
            try
                {ok, Client} = openai_azure:new(
                    maps:merge(
                        (options(Fixture))#{
                            azure_endpoint => maps:get(url, Fixture), api_version => <<"v">>
                        },
                        CredentialOptions
                    )
                ),
                with_client(Client, fun() ->
                    Result = openai_responses:create(
                        Client, #{model => <<"model">>, input => <<"x">>}, #{
                            extra_headers => Headers
                        }
                    ),
                    case
                        maps:get(azure_ad_token_provider, CredentialOptions, undefined) =:=
                            fun callback_failure/0
                    of
                        true ->
                            ok;
                        false ->
                            receive
                                evaluated -> ok
                            after 2000 -> error(callback_missing)
                            end
                    end,
                    case Expected of
                        error ->
                            ?assertMatch({error, #{kind := credential_provider_failed}}, Result),
                            ?assertEqual(
                                nomatch, binary:match(term_to_binary(Result), <<"never-reveal">>)
                            );
                        _ ->
                            ?assertMatch({ok, _}, Result),
                            ?assertEqual(
                                Expected,
                                maps:get(<<"api-key">>, maps:get(headers, observed()), undefined)
                            )
                    end
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        Cases
    ),
    Fixture = fixture(#{}),
    try
        {ok, Client} = openai_azure:new((options(Fixture))#{
            azure_endpoint => maps:get(url, Fixture),
            api_version => <<"v">>,
            api_key => fun() ->
                Parent ! evaluated,
                <<"unused">>
            end
        }),
        with_client(Client, fun() ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:post(
                    Client,
                    <<"/chat/completions">>,
                    #{response_mode => json, json => #{<<"model">> => 42}}
                )
            ),
            receive
                evaluated -> error(callback_before_invalid_path)
            after 0 -> ok
            end
        end),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end.

generic_result(Result, normal) ->
    Result;
generic_result(Result, raw) ->
    {ok, Parsed} = openai_response:parse(Result),
    ?assertEqual({ok, Parsed}, openai_response:parse(Result)),
    ?assertMatch(#{request_id := <<"req_provider58">>}, openai_response:metadata(Result)),
    Parsed;
generic_result(Result, body) ->
    {ok, Parsed} = openai_body:parse(Result),
    ?assertEqual({ok, Parsed}, openai_body:parse(Result)),
    ?assertMatch(#{request_id := <<"req_provider58">>}, openai_body:metadata(Result)),
    ok = openai_body:release(Result),
    Parsed.

option_matrix(_) ->
    lists:foreach(
        fun(Adapter) ->
            Fixture = fixture(#{<<"/v1/probe">> => [step(#{<<"ok">> => true})]}),
            try
                Options = (options(Fixture))#{
                    base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                    api_key => <<"fake">>,
                    organization => <<"org-example">>,
                    project => <<"proj-example">>,
                    webhook_secret => <<"fake-signing-secret">>,
                    websocket_base_url => <<"wss://fixture.invalid/ws">>,
                    timeout => 1234,
                    default_query => #{<<"first">> => 1},
                    default_headers => [{<<"x-config">>, <<"original">>}]
                },
                Specific =
                    case Adapter of
                        openai_azure ->
                            #{api_version => <<"v">>, admin_api_key => <<"fake-admin">>};
                        _ ->
                            #{}
                    end,
                {ok, Client} = Adapter:new(maps:merge(Options, Specific)),
                with_client(Client, fun() ->
                    {ok, Config} = openai_client:config(Client),
                    ?assertEqual(1234, maps:get(timeout, Config)),
                    ?assertEqual(0, maps:get(max_retries, Config)),
                    ?assertEqual(<<"org-example">>, maps:get(organization, Config)),
                    ?assertEqual(<<"proj-example">>, maps:get(project, Config)),
                    ?assertEqual(
                        <<"wss://fixture.invalid/ws">>, maps:get(websocket_base_url, Config)
                    ),
                    ?assertEqual(
                        {ok, <<"fake-signing-secret">>}, openai_client:webhook_secret(Client)
                    ),
                    {ok, Copy} = openai:with_options(Client, #{
                        timeout => 2345,
                        api_key => <<"copied">>,
                        set_default_headers => [{<<"x-config">>, <<"replacement">>}],
                        set_default_query => #{<<"second">> => 2}
                    }),
                    {ok, CopyConfig} = openai_client:config(Copy),
                    ?assertEqual(2345, maps:get(timeout, CopyConfig)),
                    ?assertEqual(1234, maps:get(timeout, Config)),
                    {ok, _} = openai:get(Copy, <<"/probe">>, #{response_mode => json}),
                    Request = observed(),
                    ?assertEqual(
                        <<"replacement">>, maps:get(<<"x-config">>, maps:get(headers, Request))
                    ),
                    ?assertEqual(
                        false,
                        maps:is_key(
                            <<"first">>,
                            maps:from_list(uri_string:dissect_query(maps:get(query, Request)))
                        )
                    ),
                    ?assertEqual(
                        <<"org-example">>,
                        maps:get(<<"openai-organization">>, maps:get(headers, Request))
                    ),
                    lists:foreach(
                        fun(BadOptions) ->
                            ?assertMatch({error, _}, openai:copy(Client, BadOptions))
                        end,
                        [
                            #{default_headers => [], set_default_headers => []},
                            #{default_query => #{}, set_default_query => #{}},
                            #{unknown => null},
                            #{<<"api_key">> => <<"not-an-option">>},
                            #{http_client => #{}}
                        ]
                    ),
                    ok = openai:close(Client),
                    ?assertMatch({error, #{kind := closed}}, openai:copy(Client, #{}))
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [openai_azure, openai_bedrock]
    ).

bedrock_signing(_) ->
    lists:foreach(
        fun(Mode) ->
            Fixture = fixture(#{<<"/v1/responses">> => [step(response()), step(response())]}),
            try
                Parent = self(),
                Callback = fun() ->
                    Parent ! evaluated,
                    #{
                        access_key_id => <<"FAKE58">>,
                        secret_access_key => <<"fake-secret">>,
                        session_token => <<"fake-session">>
                    }
                end,
                {ok, Client} = openai_bedrock:new((options(Fixture))#{
                    base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                    aws_region => <<"us-east-1">>,
                    aws_credentials_provider => Callback
                }),
                with_client(Client, fun() ->
                    {ok, Result} = openai_responses:create(
                        Client,
                        #{model => <<"model">>, input => <<"x">>},
                        #{response_mode => cast(Mode, responses)}
                    ),
                    check_result(Result, Mode),
                    receive
                        evaluated -> ok
                    after 2000 -> error(no_callback)
                    end,
                    Request = observed(),
                    Headers = maps:get(headers, Request),
                    ?assertNotEqual(
                        nomatch,
                        binary:match(maps:get(authorization, Request), <<"Credential=FAKE58/">>)
                    ),
                    ?assertEqual(<<"fake-session">>, maps:get(<<"x-amz-security-token">>, Headers)),
                    ?assertEqual(
                        string:lowercase(
                            binary:encode_hex(crypto:hash(sha256, maps:get(body, Request)))
                        ),
                        maps:get(<<"x-amz-content-sha256">>, Headers)
                    ),
                    {ok, Copy} = openai:copy(Client, #{api_key => <<"new-bearer">>}),
                    {ok, _} = openai_responses:create(Copy, #{
                        model => <<"model">>, input => <<"x">>
                    }),
                    ?assertEqual(<<"Bearer new-bearer">>, maps:get(authorization, observed())),
                    receive
                        evaluated -> error(callback_from_replaced_mode)
                    after 0 -> ok
                    end
                end),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [normal, raw, body]
    ).
