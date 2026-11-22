%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_google_auth_SUITE).

-include_lib("stdlib/include/assert.hrl").
-include_lib("public_key/include/public_key.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    service_account/1,
    authorized_user/1,
    external_account/1,
    external_user/1,
    impersonation/1,
    gdch/1,
    adc_file/1,
    unsupported_sources/1,
    expiry/1,
    certificate_source/1,
    shared_object/1,
    credential_lock/1,
    compute_engine/1,
    aws_federation/1,
    metadata_mtls_agent/1,
    universe_jwt/1,
    oauth_retries/1,
    workforce/1,
    compute_engine_refresh/1,
    metadata_default_fallback/1,
    adc_project/1,
    failed_refresh_snapshot/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        service_account,
        authorized_user,
        external_account,
        external_user,
        impersonation,
        gdch,
        adc_file,
        unsupported_sources,
        expiry,
        certificate_source,
        shared_object,
        credential_lock,
        compute_engine,
        aws_federation,
        metadata_mtls_agent,
        universe_jwt,
        oauth_retries,
        workforce,
        compute_engine_refresh,
        metadata_default_fallback,
        adc_project,
        failed_refresh_snapshot
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Names = [
        "GOOGLE_APPLICATION_CREDENTIALS",
        "GOOGLE_CLOUD_QUOTA_PROJECT",
        "CLOUDSDK_CONFIG",
        "SSL_CERT_FILE",
        "SSL_CERT_DIR",
        "OPENAI_CUSTOM_HEADERS",
        "GCE_METADATA_HOST",
        "GCE_METADATA_ROOT",
        "GCE_METADATA_IP",
        "GCE_METADATA_MTLS_MODE",
        "NO_GCE_CHECK",
        "GCE_METADATA_DETECT_RETRIES",
        "GCE_METADATA_TIMEOUT",
        "GOOGLE_API_CERTIFICATE_CONFIG",
        "CLOUDSDK_CONTEXT_AWARE_CERTIFICATE_CONFIG_FILE_PATH",
        "GOOGLE_API_ENABLE_RUNTIME_BOUND_TOKEN",
        "GOOGLE_API_PREVENT_AGENT_TOKEN_SHARING_FOR_GCP_SERVICES",
        "GOOGLE_API_USE_CLIENT_CERTIFICATE",
        "CLOUDSDK_CONTEXT_AWARE_USE_CLIENT_CERTIFICATE",
        "AWS_REGION",
        "AWS_DEFAULT_REGION",
        "AWS_ACCESS_KEY_ID",
        "AWS_SECRET_ACCESS_KEY",
        "AWS_SESSION_TOKEN"
    ],
    Saved = [{N, os:getenv(N)} || N <- Names],
    lists:foreach(
        fun(N) ->
            true = os:unsetenv(N)
        end,
        Names
    ),
    true = os:putenv("GOOGLE_API_ENABLE_RUNTIME_BOUND_TOKEN", "false"),
    [{environment, Saved} | Config].

end_per_testcase(_, Config) ->
    ok = application:stop(openai),
    lists:foreach(
        fun
            ({N, false}) ->
                true = os:unsetenv(N);
            ({N, V}) ->
                true = os:putenv(N, V)
        end,
        proplists:get_value(environment, Config)
    ),
    ok.

metadata_default_fallback(_) ->
    Routes = #{
        <<"/">> => [
            #{
                response => #{
                    status => 200, headers => #{<<"metadata-flavor">> => <<"Google">>}, body => <<>>
                }
            }
        ],
        <<"/computeMetadata/v1/project/project-id">> => [step(200, <<"fake-project">>)],
        <<"/computeMetadata/v1/instance/service-accounts/default/">> => [
            step(200, <<"{\"email\":\"fake@example.invalid\"}">>)
        ],
        <<"/computeMetadata/v1/instance/service-accounts/default/token">> => [
            token(<<"fallback-token">>)
        ]
    },
    Plain = openai_https_fixture:start(#{plain_http => true, observer => self(), routes => Routes}),
    Secure = openai_https_fixture:start(#{
        client_auth => true,
        observer => self(),
        routes => #{},
        dns_names => ["metadata.google.internal"]
    }),
    try
        with_fixture(#{}, fun(F, _, Dir) ->
            TLS = maps:get(tls, Secure),
            {KT, KD} = proplists:get_value(key, TLS),
            Combined = filename:join(Dir, "mds.pem"),
            WrongCA = filename:join(Dir, "wrong-ca.pem"),
            ok = file:write_file(Combined, [
                public_key:pem_encode([
                    {'Certificate', proplists:get_value(cert, TLS), not_encrypted}
                ]),
                public_key:pem_encode([{KT, KD, not_encrypted}])
            ]),
            ok = file:write_file(
                WrongCA,
                public_key:pem_encode([
                    {'Certificate', D, not_encrypted}
                 || D <- maps:get(cacerts, F)
                ])
            ),
            true = os:putenv("CLOUDSDK_CONFIG", Dir),
            true = os:putenv("GCE_METADATA_MTLS_MODE", "default"),
            #{port := HP} = uri_string:parse(maps:get(url, Plain)),
            #{port := SP} = uri_string:parse(maps:get(url, Secure)),
            Before = children(),
            {ok, P} = openai_providers:vertex(#{base_url => url(F, <<"v1">>)}),
            {ok, C} = openai:new(#{
                provider => P,
                trust_env => false,
                tls => #{cacerts => maps:get(cacerts, F)},
                total_timeout_ms => 5000
            }),
            [Pid] = children() -- Before,
            try
                _ = sys:replace_state(Pid, fun(State) ->
                    CC = maps:get(config, State),
                    R = maps:get(provider_runtime, CC),
                    Source = maps:get(source, R),
                    State#{
                        config := CC#{
                            provider_runtime := R#{
                                source := Source#{
                                    test_peer => #{
                                        <<"http">> => {{127, 0, 0, 1}, HP},
                                        <<"https">> => {{127, 0, 0, 1}, SP}
                                    },
                                    test_mds_files => {WrongCA, Combined}
                                }
                            }
                        }
                    }
                end),
                ?assertMatch({ok, #{}}, probe(C)),
                lists:foreach(
                    fun(_) ->
                        ?assertEqual(false, maps:get(client_certificate, observed()))
                    end,
                    lists:seq(1, 4)
                ),
                ?assertEqual(<<"Bearer fallback-token">>, maps:get(authorization, observed()))
            after
                ok = openai:close(C)
            end
        end),
        ok = openai_https_fixture:assert_complete(Plain),
        ok = openai_https_fixture:assert_complete(Secure)
    after
        ok = openai_https_fixture:stop(Secure),
        ok = openai_https_fixture:stop(Plain)
    end.

universe_jwt(_) ->
    Key = public_key:generate_key({rsa, 2048, 65537}),
    with_fixture(#{}, fun(F, O, _) ->
        Info = #{
            <<"type">> => <<"service_account">>,
            <<"universe_domain">> => <<"example.invalid">>,
            <<"client_email">> => <<"fake@example.invalid">>,
            <<"private_key">> => pem(Key),
            <<"token_uri">> => <<"https://never-request.invalid/">>
        },
        with_client(F, O#{info => Info}, fun(C, _) ->
            ?assertMatch({ok, #{}}, probe(C)),
            <<"Bearer ", JWT/binary>> = maps:get(authorization, observed()),
            [H, B, S] = binary:split(JWT, <<".">>, [global]),
            Claims = json:decode(unb64(B)),
            ?assertEqual(<<"fake@example.invalid">>, maps:get(<<"sub">>, Claims)),
            ?assertNot(maps:is_key(<<"aud">>, Claims)),
            ?assertEqual(
                <<"https://www.googleapis.com/auth/cloud-platform">>, maps:get(<<"scope">>, Claims)
            ),
            Public = #'RSAPublicKey'{
                modulus = Key#'RSAPrivateKey'.modulus,
                publicExponent = Key#'RSAPrivateKey'.publicExponent
            },
            ?assert(public_key:verify(<<H/binary, ".", B/binary>>, sha256, unb64(S), Public))
        end)
    end).

oauth_retries(_) ->
    with_fixture(
        #{
            <<"/token">> => [
                step(503, <<"{}">>),
                step(400, <<"{\"error\":\"temporarily_unavailable\"}">>),
                token(<<"refreshed-token">>)
            ]
        },
        fun(F, O, _) ->
            with_client(F, O#{info => user()}, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                Exchanges = [observed() || _ <- lists:seq(1, 3)],
                Bodies = [maps:get(body, E) || E <- Exchanges],
                ?assert(length(lists:usort(Bodies)) =:= 1),
                ?assertEqual(<<"Bearer refreshed-token">>, maps:get(authorization, observed()))
            end)
        end
    ).

workforce(_) ->
    lists:foreach(
        fun(Basic) ->
            with_fixture(#{<<"/sts">> => [token(<<"workforce-token">>)]}, fun(F, O, Dir) ->
                File = filename:join(Dir, "subject"),
                ok = file:write_file(File, <<"fake-subject">>),
                Base = #{
                    <<"type">> => <<"external_account">>,
                    <<"token_url">> => url(F, <<"sts">>),
                    <<"audience">> =>
                        <<"//iam.googleapis.com/locations/global/workforcePools/fake/providers/fake">>,
                    <<"subject_token_type">> => <<"urn:ietf:params:oauth:token-type:jwt">>,
                    <<"workforce_pool_user_project">> => <<"fake-project">>,
                    <<"credential_source">> => #{<<"file">> => list_to_binary(File)}
                },
                Info =
                    case Basic of
                        true ->
                            Base#{
                                <<"client_id">> => <<"fake-client">>,
                                <<"client_secret">> => <<"fake-secret">>
                            };
                        false ->
                            Base
                    end,
                with_client(F, O#{info => Info}, fun(C, _) ->
                    ?assertMatch({ok, #{}}, probe(C)),
                    R = observed(),
                    Fields = maps:from_list(uri_string:dissect_query(maps:get(body, R))),
                    case Basic of
                        false ->
                            ?assertEqual(
                                #{<<"userProject">> => <<"fake-project">>},
                                json:decode(maps:get(<<"options">>, Fields))
                            );
                        true ->
                            ?assertNot(maps:is_key(<<"options">>, Fields)),
                            ?assertEqual(
                                <<"Basic ZmFrZS1jbGllbnQ6ZmFrZS1zZWNyZXQ=">>,
                                maps:get(authorization, R)
                            )
                    end,
                    _ = observed()
                end)
            end)
        end,
        [false, true]
    ).

metadata_mtls_agent(_) ->
    true = os:putenv("GOOGLE_API_ENABLE_RUNTIME_BOUND_TOKEN", "true"),
    Routes = #{
        <<"/">> => [
            #{
                response => #{
                    status => 200,
                    headers => #{<<"metadata-flavor">> => <<"Google">>},
                    body => <<>>
                }
            }
        ],
        <<"/computeMetadata/v1/project/project-id">> => [step(200, <<"fake-project">>)],
        <<"/computeMetadata/v1/instance/service-accounts/default/">> => [
            step(200, <<"{\"email\":\"fake@example.invalid\"}">>)
        ],
        <<"/computeMetadata/v1/instance/service-accounts/default/token">> => [
            token(<<"bound-fake">>)
        ]
    },
    M = openai_https_fixture:start(#{
        client_auth => true,
        observer => self(),
        routes => Routes,
        dns_names => ["metadata.google.internal"],
        uri_names => ["spiffe://agents.global.proj-123.system.id.goog/fake"]
    }),
    try
        #{port := Port} = uri_string:parse(maps:get(url, M)),
        with_fixture(#{}, fun(F, _, Dir) ->
            TLS = maps:get(tls, M),
            {KeyType, KeyDER} = proplists:get_value(key, TLS),
            Cert = public_key:pem_encode([
                {'Certificate', proplists:get_value(cert, TLS), not_encrypted}
            ]),
            Combined = filename:join(Dir, "combined.pem"),
            CA = filename:join(Dir, "mds-ca.pem"),
            ConfigFile = filename:join(Dir, "certificate_config.json"),
            ok = file:write_file(Combined, [
                Cert, public_key:pem_encode([{KeyType, KeyDER, not_encrypted}])
            ]),
            ok = file:write_file(
                CA,
                public_key:pem_encode([
                    {'Certificate', D, not_encrypted}
                 || D <- maps:get(cacerts, M)
                ])
            ),
            ok = file:write_file(
                ConfigFile,
                json:encode(#{
                    <<"cert_configs">> => #{
                        <<"workload">> => #{<<"cert_path">> => list_to_binary(Combined)}
                    }
                })
            ),
            true = os:putenv("CLOUDSDK_CONFIG", Dir),
            true = os:putenv("GOOGLE_API_CERTIFICATE_CONFIG", ConfigFile),
            true = os:putenv("GCE_METADATA_MTLS_MODE", "strict"),
            Before = children(),
            {ok, P} = openai_providers:vertex(#{base_url => url(F, <<"v1">>)}),
            {ok, C} = openai:new(#{
                provider => P, trust_env => false, tls => #{cacerts => maps:get(cacerts, F)}
            }),
            [Pid] = children() -- Before,
            try
                _ = sys:replace_state(Pid, fun(S) ->
                    CC = maps:get(config, S),
                    R = maps:get(provider_runtime, CC),
                    Source = maps:get(source, R),
                    S#{
                        config := CC#{
                            provider_runtime := R#{
                                source := Source#{
                                    test_peer => {{127, 0, 0, 1}, Port},
                                    test_mds_files => {CA, Combined}
                                }
                            }
                        }
                    }
                end),
                ?assertMatch({ok, #{}}, probe(C)),
                [_Ping, _Project, _Info, TokenRequest] = [observed() || _ <- lists:seq(1, 4)],
                ?assertEqual(<<"POST">>, maps:get(method, TokenRequest)),
                ?assertEqual(true, maps:get(client_certificate, TokenRequest)),
                ?assertEqual(
                    crypto:hash(sha256, <<(string:trim(Cert, trailing))/binary, "\n">>),
                    crypto:hash(
                        sha256,
                        maps:get(<<"certificate_chain">>, json:decode(maps:get(body, TokenRequest)))
                    )
                ),
                API = observed(),
                ?assertEqual(false, maps:get(client_certificate, API)),
                ?assertEqual(<<"Bearer bound-fake">>, maps:get(authorization, API))
            after
                ok = openai:close(C)
            end
        end),
        ok = openai_https_fixture:assert_complete(M)
    after
        ok = openai_https_fixture:stop(M)
    end.

aws_federation(_) ->
    true = os:putenv("AWS_REGION", "us-east-1"),
    true = os:putenv("AWS_ACCESS_KEY_ID", "FAKEACCESS"),
    true = os:putenv("AWS_SECRET_ACCESS_KEY", "fake-secret"),
    with_fixture(#{<<"/sts">> => [token(<<"federated-token">>)]}, fun(F, O, _) ->
        Config = #{
            <<"type">> => <<"external_account">>,
            <<"audience">> => <<"fake-pool">>,
            <<"subject_token_type">> => <<"urn:ietf:params:aws:token-type:aws4_request">>,
            <<"token_url">> => url(F, <<"sts">>),
            <<"credential_source">> => #{
                <<"environment_id">> => <<"aws1">>,
                <<"regional_cred_verification_url">> =>
                    <<"https://sts.{region}.amazonaws.com?Action=GetCallerIdentity&Version=2011-06-15">>
            }
        },
        with_client(F, O#{info => Config}, fun(C, _) ->
            ?assertMatch({ok, #{}}, probe(C)),
            Fields = maps:from_list(uri_string:dissect_query(maps:get(body, observed()))),
            Assertion = json:decode(
                uri_string:percent_decode(maps:get(<<"subject_token">>, Fields))
            ),
            ?assertEqual(<<"POST">>, maps:get(<<"method">>, Assertion)),
            H = maps:from_list([
                {maps:get(<<"key">>, V), maps:get(<<"value">>, V)}
             || V <- maps:get(<<"headers">>, Assertion)
            ]),
            ?assertEqual(<<"fake-pool">>, maps:get(<<"x-goog-cloud-target-resource">>, H)),
            ?assertMatch(<<"AWS4-HMAC-SHA256 ", _/binary>>, maps:get(<<"authorization">>, H)),
            ?assertEqual(<<"Bearer federated-token">>, maps:get(authorization, observed()))
        end)
    end).

compute_engine(_) ->
    compute_engine_case(false).

compute_engine_refresh(_) ->
    compute_engine_case(true).

compute_engine_case(Refresh) ->
    Routes = #{
        <<"/">> => [
            #{
                response => #{
                    status => 200,
                    headers => #{<<"metadata-flavor">> => <<"Google">>},
                    body => <<>>
                }
            }
        ],
        <<"/computeMetadata/v1/project/project-id">> => [step(200, <<"fake-project">>)],
        <<"/computeMetadata/v1/instance/service-accounts/default/">> =>
            [step(200, <<"{\"email\":\"fake@example.invalid\"}">>)],
        <<"/computeMetadata/v1/instance/service-accounts/default/token">> =>
            case Refresh of
                false ->
                    [token(<<"gce-fake-token">>)];
                true ->
                    [
                        step(503, <<"{}">>),
                        step(200, <<"{\"access_token\":\"gce-fake-token\",\"expires_in\":0}">>),
                        token(<<"gce-fake-token">>)
                    ]
            end,
        <<"/computeMetadata/v1/instance/service-accounts/fake@example.invalid/">> =>
            case Refresh of
                false -> [];
                true -> [step(200, <<"{\"email\":\"fake@example.invalid\"}">>)]
            end
    },
    M = openai_https_fixture:start(#{plain_http => true, observer => self(), routes => Routes}),
    try
        #{port := Port} = uri_string:parse(maps:get(url, M)),
        with_fixture(#{<<"/v1/models">> => lists:duplicate(2, step(200, <<"{}">>))}, fun(F, _, Dir) ->
            true = os:putenv("CLOUDSDK_CONFIG", Dir),
            Before = children(),
            {ok, P} = openai_providers:vertex(#{base_url => url(F, <<"v1">>)}),
            {ok, C} = openai:new(#{
                provider => P, tls => #{cacerts => maps:get(cacerts, F)}, trust_env => false
            }),
            [Pid] = children() -- Before,
            try
                _ = sys:replace_state(Pid, fun(S) ->
                    Config = maps:get(config, S),
                    Runtime = maps:get(provider_runtime, Config),
                    Source = maps:get(source, Runtime),
                    S#{
                        config := Config#{
                            provider_runtime := Runtime#{
                                source := Source#{test_peer => {{127, 0, 0, 1}, Port}}
                            }
                        }
                    }
                end),
                ?assertMatch({ok, #{}}, probe(C)),
                [Ping, Project, Info, Token] = [observed() || _ <- lists:seq(1, 4)],
                case Refresh of
                    true -> _ = observed();
                    false -> ok
                end,
                lists:foreach(
                    fun(R) ->
                        ?assertEqual(undefined, maps:get(authorization, R)),
                        ?assertEqual(
                            <<"Google">>, maps:get(<<"metadata-flavor">>, maps:get(headers, R))
                        )
                    end,
                    [Ping, Project, Info, Token]
                ),
                ?assertEqual(<<"recursive=true">>, maps:get(query, Info)),
                ?assertEqual(
                    [{<<"scopes">>, <<"https://www.googleapis.com/auth/cloud-platform">>}],
                    uri_string:dissect_query(maps:get(query, Token))
                ),
                ?assertEqual(<<"Bearer gce-fake-token">>, maps:get(authorization, observed())),
                ?assertMatch({ok, #{}}, probe(C)),
                case Refresh of
                    true ->
                        NextInfo = observed(),
                        ?assertEqual(
                            <<"/computeMetadata/v1/instance/service-accounts/fake@example.invalid/">>,
                            maps:get(path, NextInfo)
                        ),
                        _ = observed();
                    false ->
                        ok
                end,
                ?assertEqual(<<"Bearer gce-fake-token">>, maps:get(authorization, observed()))
            after
                ok = openai:close(C)
            end
        end),
        ok = openai_https_fixture:assert_complete(M)
    after
        ok = openai_https_fixture:stop(M)
    end.

service_account(_) ->
    Key = public_key:generate_key({rsa, 2048, 65537}),
    with_fixture(#{<<"/oauth">> => [token(<<"service-token">>)]}, fun(F, O, _) ->
        Cfg = #{
            <<"type">> => <<"service_account">>,
            <<"client_email">> => <<"fake@example.invalid">>,
            <<"private_key">> => pem(Key),
            <<"private_key_id">> => <<"fake-kid">>,
            <<"token_uri">> => url(F, <<"oauth">>),
            <<"quota_project_id">> => <<"quota-fake">>
        },
        with_client(F, O#{info => Cfg}, fun(C, _) ->
            ?assertMatch({ok, #{}}, probe(C)),
            Exchange = observed(),
            API = observed(),
            Fields = maps:from_list(uri_string:dissect_query(maps:get(body, Exchange))),
            JWT = maps:get(<<"assertion">>, Fields),
            [H, B, Signature] = binary:split(JWT, <<".">>, [global]),
            Header = json:decode(unb64(H)),
            Claims = json:decode(unb64(B)),
            ?assertEqual(<<"RS256">>, maps:get(<<"alg">>, Header)),
            ?assertEqual(<<"fake-kid">>, maps:get(<<"kid">>, Header)),
            ?assertEqual(
                <<"cred-type/sa">>, maps:get(<<"x-goog-api-client">>, maps:get(headers, API))
            ),
            ?assertEqual(<<"https://oauth2.googleapis.com/token">>, maps:get(<<"aud">>, Claims)),
            ?assertEqual(
                <<"https://www.googleapis.com/auth/cloud-platform">>, maps:get(<<"scope">>, Claims)
            ),
            ?assertEqual(3600, maps:get(<<"exp">>, Claims) - maps:get(<<"iat">>, Claims)),
            Public = #'RSAPublicKey'{
                modulus = Key#'RSAPrivateKey'.modulus,
                publicExponent = Key#'RSAPrivateKey'.publicExponent
            },
            ?assert(
                public_key:verify(<<H/binary, ".", B/binary>>, sha256, unb64(Signature), Public)
            ),
            ?assertEqual(<<"Bearer service-token">>, maps:get(authorization, API)),
            ?assertEqual(
                <<"quota-fake">>, maps:get(<<"x-goog-user-project">>, maps:get(headers, API))
            )
        end)
    end).

authorized_user(_) ->
    with_fixture(
        #{
            <<"/token">> => [token(<<"user-one">>), token(<<"user-two">>)],
            <<"/v1/models">> => lists:duplicate(3, step(200, <<"{}">>))
        },
        fun(F, O, _) ->
            with_client(F, O#{info => user()}, fun(C, _) ->
                {ok, Copy} = openai:copy(C, #{}),
                ?assertMatch({ok, #{}}, probe(C)),
                Form = maps:from_list(uri_string:dissect_query(maps:get(body, observed()))),
                ?assertEqual(<<"refresh_token">>, maps:get(<<"grant_type">>, Form)),
                ?assertEqual(<<"fake-refresh">>, maps:get(<<"refresh_token">>, Form)),
                _ = observed(),
                ?assertMatch({ok, #{}}, probe(C)),
                _ = observed(),
                ?assertMatch({ok, #{}}, probe(Copy)),
                _ = observed(),
                ?assertEqual(<<"Bearer user-two">>, maps:get(authorization, observed()))
            end)
        end
    ).

external_account(_) ->
    with_fixture(#{<<"/sts">> => [token(<<"external-token">>)]}, fun(F, O, Dir) ->
        File = filename:join(Dir, "subject.json"),
        ok = file:write_file(File, <<"{\"jwt\":\"fake-subject\"}">>),
        Cfg = #{
            <<"type">> => <<"external_account">>,
            <<"audience">> => <<"fake-audience">>,
            <<"subject_token_type">> => <<"urn:ietf:params:oauth:token-type:jwt">>,
            <<"token_url">> => url(F, <<"sts">>),
            <<"credential_source">> => #{
                <<"file">> => list_to_binary(File),
                <<"format">> => #{
                    <<"type">> => <<"json">>, <<"subject_token_field_name">> => <<"jwt">>
                }
            }
        },
        with_client(F, O#{info => Cfg}, fun(C, _) ->
            ?assertMatch({ok, #{}}, probe(C)),
            Form = maps:from_list(uri_string:dissect_query(maps:get(body, observed()))),
            ?assertEqual(<<"fake-subject">>, maps:get(<<"subject_token">>, Form)),
            ?assertEqual(<<"fake-audience">>, maps:get(<<"audience">>, Form)),
            ?assertEqual(<<"Bearer external-token">>, maps:get(authorization, observed()))
        end)
    end).

external_user(_) ->
    with_fixture(#{<<"/external-user">> => [token(<<"external-user">>)]}, fun(F, O, _) ->
        Cfg = (user())#{
            <<"type">> := <<"external_account_authorized_user">>,
            <<"token_url">> => url(F, <<"external-user">>)
        },
        with_client(F, O#{info => Cfg}, fun(C, _) ->
            ?assertMatch({ok, #{}}, probe(C)),
            E = observed(),
            ?assertEqual(<<"Basic ZmFrZS1jbGllbnQ6ZmFrZS1zZWNyZXQ=">>, maps:get(authorization, E)),
            _ = observed()
        end)
    end).

impersonation(_) ->
    Expiry = unicode:characters_to_binary(
        calendar:system_time_to_rfc3339(
            erlang:system_time(second) + 3600, [{unit, second}, {offset, "Z"}]
        )
    ),
    Reply = step(
        200, json:encode(#{<<"accessToken">> => <<"impersonated">>, <<"expireTime">> => Expiry})
    ),
    with_fixture(
        #{<<"/token">> => [token(<<"source-token">>)], <<"/fake:generateAccessToken">> => [Reply]},
        fun(F, O, _) ->
            Cfg = #{
                <<"type">> => <<"impersonated_service_account">>,
                <<"source_credentials">> => user(),
                <<"service_account_impersonation_url">> => url(F, <<"fake:generateAccessToken">>),
                <<"delegates">> => [<<"delegate-fake">>]
            },
            with_client(F, O#{info => Cfg}, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                _ = observed(),
                E = observed(),
                ?assertEqual(<<"Bearer source-token">>, maps:get(authorization, E)),
                Body = json:decode(maps:get(body, E)),
                ?assertEqual(<<"3600s">>, maps:get(<<"lifetime">>, Body)),
                ?assertEqual([<<"delegate-fake">>], maps:get(<<"delegates">>, Body)),
                ?assertEqual(<<"Bearer impersonated">>, maps:get(authorization, observed()))
            end)
        end
    ).

gdch(_) ->
    Key = public_key:generate_key({namedCurve, ?'secp256r1'}),
    with_fixture(#{<<"/gdch">> => [token(<<"gdch-token">>)]}, fun(F, O, _) ->
        Cfg = #{
            <<"type">> => <<"gdch_service_account">>,
            <<"format_version">> => <<"1">>,
            <<"private_key_id">> => <<"fake-kid">>,
            <<"private_key">> => pem(Key),
            <<"project">> => <<"fake-project">>,
            <<"name">> => <<"fake-name">>,
            <<"token_uri">> => url(F, <<"gdch">>)
        },
        with_client(F, O#{info => Cfg}, fun(C, _) ->
            ?assertMatch({ok, #{}}, probe(C)),
            Body = json:decode(maps:get(body, observed())),
            ?assertEqual(null, maps:get(<<"audience">>, Body)),
            [H, B, S] = binary:split(maps:get(<<"subject_token">>, Body), <<".">>, [global]),
            ?assertEqual(<<"ES256">>, maps:get(<<"alg">>, json:decode(unb64(H)))),
            ?assertEqual(64, byte_size(unb64(S))),
            ?assertEqual(
                <<"system:serviceaccount:fake-project:fake-name">>,
                maps:get(<<"iss">>, json:decode(unb64(B)))
            ),
            ?assertEqual(<<"Bearer gdch-token">>, maps:get(authorization, observed()))
        end)
    end).

adc_project(_) ->
    with_fixture(
        #{
            <<"/sts">> => [token(<<"adc-project-token">>)],
            <<"/v1/projects/123">> => [step(403, <<"{}">>)],
            <<"/v1/models">> => lists:duplicate(2, step(200, <<"{}">>))
        },
        fun(F, O, Dir) ->
            Subject = filename:join(Dir, "subject"),
            File = filename:join(Dir, "adc.json"),
            ok = file:write_file(Subject, <<"fake-subject">>),
            Cfg = #{
                <<"type">> => <<"external_account">>,
                <<"audience">> =>
                    <<"//iam.googleapis.com/projects/123/locations/global/workloadIdentityPools/fake/providers/fake">>,
                <<"subject_token_type">> => <<"urn:ietf:params:oauth:token-type:jwt">>,
                <<"token_url">> => url(F, <<"sts">>),
                <<"quota_project_id">> => <<"file-quota">>,
                <<"credential_source">> => #{<<"file">> => list_to_binary(Subject)}
            },
            ok = file:write_file(File, json:encode(Cfg)),
            true = os:putenv("GOOGLE_APPLICATION_CREDENTIALS", File),
            true = os:putenv("GOOGLE_CLOUD_QUOTA_PROJECT", "env-quota"),
            Before = children(),
            {ok, P} = openai_providers:vertex(#{base_url => url(F, <<"v1">>)}),
            {ok, C} = openai:new(#{
                provider => P, tls => #{cacerts => maps:get(cacerts, F)}, trust_env => false
            }),
            [Pid] = children() -- Before,
            try
                _ = sys:replace_state(Pid, fun(S) ->
                    Config = maps:get(config, S),
                    Runtime = maps:get(provider_runtime, Config),
                    Source = maps:get(source, Runtime),
                    S#{
                        config := Config#{
                            provider_runtime := Runtime#{
                                source := Source#{test_default_options => O}
                            }
                        }
                    }
                end),
                ?assertMatch({ok, #{}}, probe(C)),
                _ = observed(),
                Project = observed(),
                ?assertEqual(<<"Bearer adc-project-token">>, maps:get(authorization, Project)),
                ?assertEqual(
                    <<"file-quota">>,
                    maps:get(<<"x-goog-user-project">>, maps:get(headers, Project))
                ),
                ?assertEqual(
                    <<"env-quota">>,
                    maps:get(<<"x-goog-user-project">>, maps:get(headers, observed()))
                ),
                ?assertMatch({ok, #{}}, probe(C)),
                _ = observed()
            after
                ok = openai:close(C)
            end
        end
    ).

failed_refresh_snapshot(_) ->
    with_fixture(
        #{
            <<"/token">> => [
                step(400, <<"{\"error\":\"invalid_grant\"}">>),
                token(<<"original-token">>),
                token(<<"copy-token">>)
            ],
            <<"/v1/models">> => lists:duplicate(2, step(200, <<"{}">>))
        },
        fun(F, O, Dir) ->
            File = filename:join(Dir, "user.json"),
            ok = file:write_file(File, json:encode(user())),
            with_client(F, O#{file => list_to_binary(File)}, fun(C, _) ->
                ?assertMatch({error, #{kind := credential_provider_failed}}, probe(C)),
                _ = observed(),
                ok = file:write_file(
                    File, json:encode((user())#{<<"client_id">> := <<"changed-client">>})
                ),
                ?assertMatch({ok, #{}}, probe(C)),
                Original = maps:from_list(uri_string:dissect_query(maps:get(body, observed()))),
                ?assertEqual(<<"fake-client">>, maps:get(<<"client_id">>, Original)),
                _ = observed(),
                {ok, Copy} = openai:copy(C, #{}),
                ?assertMatch({ok, #{}}, probe(Copy)),
                Changed = maps:from_list(uri_string:dissect_query(maps:get(body, observed()))),
                ?assertEqual(<<"changed-client">>, maps:get(<<"client_id">>, Changed)),
                _ = observed()
            end)
        end
    ).

adc_file(_) ->
    Key = public_key:generate_key({rsa, 2048, 65537}),
    with_fixture(
        #{
            <<"/adc">> => [token(<<"adc-one">>), token(<<"adc-two">>)],
            <<"/v1/models">> => lists:duplicate(3, step(200, <<"{}">>))
        },
        fun(F, _, Dir) ->
            Config = #{
                <<"type">> => <<"service_account">>,
                <<"client_email">> => <<"fake@example.invalid">>,
                <<"private_key">> => pem(Key),
                <<"token_uri">> => url(F, <<"adc">>)
            },
            File = filename:join(Dir, "adc.json"),
            CA = filename:join(Dir, "ca.pem"),
            ok = file:write_file(File, json:encode(Config)),
            ok = file:write_file(
                CA,
                public_key:pem_encode([
                    {'Certificate', D, not_encrypted}
                 || D <- maps:get(cacerts, F)
                ])
            ),
            true = os:putenv("GOOGLE_APPLICATION_CREDENTIALS", File),
            true = os:putenv("CLOUDSDK_CONFIG", Dir),
            true = os:putenv("SSL_CERT_FILE", CA),
            {ok, P} = openai_providers:vertex(#{base_url => url(F, <<"v1">>)}),
            {ok, C} = openai:new(#{
                provider => P, tls => #{cacerts => maps:get(cacerts, F)}, trust_env => false
            }),
            try
                {ok, Copy} = openai:copy(C, #{}),
                ?assertMatch({ok, #{}}, probe(C)),
                _ = observed(),
                _ = observed(),
                ?assertMatch({ok, #{}}, probe(C)),
                _ = observed(),
                ?assertMatch({ok, #{}}, probe(Copy)),
                _ = observed(),
                _ = observed()
            after
                ok = openai:close(C)
            end
        end
    ).

unsupported_sources(_) ->
    with_fixture(#{<<"/v1/models">> => []}, fun(F, O, _) ->
        Config = #{
            <<"type">> => <<"external_account">>,
            <<"credential_source">> => #{
                <<"executable">> => #{<<"command">> => <<"never-execute">>}
            }
        },
        with_client(F, O#{info => Config}, fun(C, _) ->
            ?assertMatch({error, #{kind := unsupported_option}}, probe(C))
        end)
    end).

user() ->
    #{
        <<"type">> => <<"authorized_user">>,
        <<"client_id">> => <<"fake-client">>,
        <<"client_secret">> => <<"fake-secret">>,
        <<"refresh_token">> => <<"fake-refresh">>
    }.

shared_object(_) ->
    with_fixture(
        #{
            <<"/token">> => [token(<<"shared-token">>)],
            <<"/v1/models">> => lists:duplicate(2, step(200, <<"{}">>))
        },
        fun(F, O, _) ->
            {ok, Auth} = openai_auth:new(#{google_credentials => O#{info => user()}}),
            try
                ?assertMatch({error, #{kind := invalid_argument}}, openai_auth:get_token(Auth)),
                ?assertMatch(
                    {error, #{kind := invalid_argument}}, openai:new(#{workload_identity => Auth})
                ),
                with_client(F, Auth, fun(C, _) ->
                    {ok, _Copy} = openai:copy(C, #{}),
                    receive
                        {fixture_request, _, _} -> error(eager_shared_auth)
                    after 0 -> ok
                    end,
                    ?assertMatch({ok, #{}}, probe(C)),
                    _ = observed(),
                    _ = observed()
                end),
                with_client(F, Auth, fun(C, _) ->
                    ?assertMatch({ok, #{}}, probe(C)),
                    _ = observed(),
                    ok = openai_auth:close(Auth),
                    ?assertEqual(false, openai:is_closed(C)),
                    ?assertMatch({error, #{kind := closed}}, probe(C))
                end)
            after
                ok = openai_auth:close(Auth)
            end
        end
    ).

credential_lock(_) ->
    with_fixture(#{<<"/token">> => [token(<<"lock-token">>)]}, fun(F, O, _) ->
        Proxy = openai_https_fixture:start(#{
            observer => self(),
            proxy => #{
                target => maps:get(url, F),
                authorities => [<<"oauth2.googleapis.com:443">>],
                hold => true
            }
        }),
        try
            Descriptor = O#{
                info => user(),
                proxy => #{
                    url => maps:get(url, Proxy),
                    tls => #{cacerts => maps:get(cacerts, Proxy)}
                }
            },
            with_client(F, Descriptor, fun(C, _) ->
                Parent = self(),
                {Caller, M} = spawn_monitor(fun() ->
                    Parent !
                        {done, self(),
                            openai:get(C, <<"/models">>, #{
                                response_mode => json,
                                timeout => null,
                                total_timeout_ms => null,
                                max_retries => 0
                            })}
                end),
                Handler =
                    receive
                        {fixture_connect, H, true} -> H
                    after 3000 -> error(no_lock_holder)
                    end,
                try
                    ?assertMatch(
                        {error, #{kind := timeout}},
                        openai:get(C, <<"/models">>, #{
                            response_mode => json,
                            timeout => #{connect => null, read => null, write => null, pool => 0},
                            total_timeout_ms => null,
                            max_retries => 0
                        })
                    ),
                    Handler ! proceed,
                    receive
                        {done, Caller, R} -> ?assertMatch({ok, #{}}, R)
                    after 3000 -> error(holder_failed)
                    end,
                    receive
                        {'DOWN', M, process, Caller, normal} -> ok
                    after 3000 -> error(holder_alive)
                    end,
                    _ = observed(),
                    _ = observed()
                after
                    Handler ! proceed
                end
            end)
        after
            ok = openai_https_fixture:stop(Proxy)
        end
    end).

certificate_source(_) ->
    lists:foreach(fun certificate_source_case/1, [explicit, environment, context, home, bundle]).

certificate_source_case(Mode) ->
    lists:foreach(
        fun(N) ->
            true = os:unsetenv(N)
        end,
        ["GOOGLE_API_CERTIFICATE_CONFIG", "CLOUDSDK_CONTEXT_AWARE_CERTIFICATE_CONFIG_FILE_PATH"]
    ),
    with_fixture(#{}, fun(F, O, Dir) ->
        MTLS = openai_https_fixture:start(#{
            observer => self(),
            client_auth => true,
            routes => #{<<"/sts">> => [token(<<"certificate-token">>)]}
        }),
        try
            TLS = maps:get(tls, MTLS),
            Cert = filename:join(Dir, "client.pem"),
            Key = filename:join(Dir, "key.pem"),
            Config = filename:join(Dir, "certificate.json"),
            Leaf = proplists:get_value(cert, TLS),
            {Type, DER} = proplists:get_value(key, TLS),
            ok = file:write_file(
                Cert, public_key:pem_encode([{'Certificate', Leaf, not_encrypted}])
            ),
            ok = file:write_file(Key, public_key:pem_encode([{Type, DER, not_encrypted}])),
            ok = file:write_file(
                Config,
                json:encode(#{
                    <<"cert_configs">> => #{
                        <<"workload">> => #{
                            <<"cert_path">> => list_to_binary(Cert),
                            <<"key_path">> => list_to_binary(Key)
                        }
                    }
                })
            ),
            HomeConfig = filename:join(Dir, "certificate_config.json"),
            true = os:putenv("CLOUDSDK_CONFIG", Dir),
            _ =
                case Mode of
                    environment ->
                        true = os:putenv("GOOGLE_API_CERTIFICATE_CONFIG", Config);
                    context ->
                        Other = filename:join(Dir, "other.json"),
                        ok = file:write_file(Other, <<"{\"cert_configs\":{}}">>),
                        true = os:putenv(
                            "CLOUDSDK_CONTEXT_AWARE_CERTIFICATE_CONFIG_FILE_PATH", Other
                        ),
                        {ok, _} = file:copy(Config, HomeConfig);
                    home ->
                        {ok, _} = file:copy(Config, HomeConfig);
                    bundle ->
                        ok = file:write_file(Key, [
                            public_key:pem_encode([{'Certificate', Leaf, not_encrypted}]),
                            public_key:pem_encode([{Type, DER, not_encrypted}])
                        ]);
                    explicit ->
                        ok
                end,
            CertOptions =
                case Mode of
                    explicit ->
                        #{
                            <<"certificate_config_location">> => list_to_binary(Config),
                            <<"trust_chain_path">> => list_to_binary(Cert)
                        };
                    _ ->
                        #{
                            <<"use_default_certificate_config">> => true,
                            <<"trust_chain_path">> => list_to_binary(Cert)
                        }
                end,
            Info = #{
                <<"type">> => <<"external_account">>,
                <<"audience">> => <<"fake-audience">>,
                <<"subject_token_type">> => <<"urn:ietf:params:oauth:token-type:mtls">>,
                <<"token_url">> => url(MTLS, <<"sts">>),
                <<"credential_source">> => #{
                    <<"certificate">> => CertOptions
                }
            },
            Descriptor = (maps:remove(proxy, O))#{
                info => Info, tls => #{cacerts => maps:get(cacerts, MTLS)}
            },
            with_client(F, Descriptor, fun(C, Pid) ->
                _ = sys:replace_state(Pid, fun(State) ->
                    CC = maps:get(config, State),
                    R = maps:get(provider_runtime, CC),
                    Source = maps:get(source, R),
                    State#{
                        config := CC#{
                            provider_runtime := R#{
                                source := Source#{test_gke_bundle => list_to_binary(Key)}
                            }
                        }
                    }
                end),
                ?assertMatch({ok, #{}}, probe(C)),
                Exchange = observed(),
                API = observed(),
                ?assertEqual(true, maps:get(client_certificate, Exchange)),
                ?assertEqual(false, maps:get(client_certificate, API)),
                Fields = maps:from_list(uri_string:dissect_query(maps:get(body, Exchange))),
                ?assertEqual(
                    [base64:encode(Leaf)], json:decode(maps:get(<<"subject_token">>, Fields))
                ),
                ?assertEqual(<<"Bearer certificate-token">>, maps:get(authorization, API))
            end),
            ok = openai_https_fixture:assert_complete(MTLS)
        after
            ok = openai_https_fixture:stop(MTLS)
        end
    end).

expiry(_) ->
    lists:foreach(
        fun(Fields) ->
            Reply = step(200, json:encode(Fields#{<<"access_token">> => <<"expiry-token">>})),
            with_fixture(#{<<"/token">> => [Reply]}, fun(F, O, _) ->
                with_client(F, O#{info => user()}, fun(C, _) ->
                    ?assertMatch({ok, #{}}, probe(C)),
                    _ = observed(),
                    ?assertEqual(<<"Bearer expiry-token">>, maps:get(authorization, observed()))
                end)
            end)
        end,
        [
            #{},
            #{<<"expires_in">> => null},
            #{<<"expires_in">> => <<"3600">>},
            #{<<"expires_in">> => 0},
            #{<<"expires_in">> => false}
        ]
    ).

pem(Key) ->
    public_key:pem_encode([public_key:pem_entry_encode(element(1, Key), Key)]).

unb64(B) ->
    base64:decode(B, #{mode => urlsafe, padding => false}).

probe(C) ->
    openai:get(C, <<"/models">>, #{response_mode => json, max_retries => 0}).

token(Token) ->
    step(200, json:encode(#{<<"access_token">> => Token, <<"expires_in">> => 3600})).

step(Status, Body) ->
    #{
        response => #{
            status => Status,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => iolist_to_binary(Body)
        }
    }.

with_client(F, Descriptor, Fun) ->
    Before = children(),
    {ok, P} = openai_providers:vertex(#{base_url => url(F, <<"v1">>), credentials => Descriptor}),
    {ok, C} = openai:new(#{
        provider => P, tls => #{cacerts => maps:get(cacerts, F)}, trust_env => false
    }),
    [Pid] = children() -- Before,
    try
        _ = Fun(C, Pid)
    after
        ok = openai:close(C)
    end.

with_fixture(AuthRoutes, Fun) ->
    Routes = maps:merge(#{<<"/v1/models">> => [step(200, <<"{}">>)]}, AuthRoutes),
    F = openai_https_fixture:start(#{
        observer => self(),
        routes => Routes,
        dns_names => ["localhost", "oauth2.googleapis.com", "cloudresourcemanager.googleapis.com"]
    }),
    Proxy = openai_https_fixture:start(#{
        observer => self(),
        proxy => #{
            target => maps:get(url, F),
            authorities => [
                <<"oauth2.googleapis.com:443">>,
                <<"cloudresourcemanager.googleapis.com:443">>,
                authority(maps:get(url, F))
            ]
        }
    }),
    Dir = filename:join(
        "_checkout/tmp", "google-auth-" ++ integer_to_list(erlang:unique_integer([positive]))
    ),
    ok = filelib:ensure_dir(filename:join(Dir, "placeholder")),
    try
        _ = Fun(
            F,
            #{
                tls => #{cacerts => maps:get(cacerts, F)},
                trust_env => false,
                proxy => #{
                    url => maps:get(url, Proxy), tls => #{cacerts => maps:get(cacerts, Proxy)}
                }
            },
            Dir
        ),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai_https_fixture:stop(Proxy),
        ok = openai_https_fixture:stop(F),
        ok = file:del_dir_r(Dir)
    end.

url(F, Path) ->
    <<(maps:get(url, F))/binary, Path/binary>>.

authority(URL) ->
    #{host := Host, port := Port} = uri_string:parse(URL),
    <<Host/binary, ":", (integer_to_binary(Port))/binary>>.

observed() ->
    receive
        {fixture_request, _, Info} -> Info;
        {fixture_connect, _, true} -> observed();
        {fixture_connect, _, false} -> error(proxy_auth_leak_or_authority)
    after 4000 -> error(missing_request)
    end.

children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].
