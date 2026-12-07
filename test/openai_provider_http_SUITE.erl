%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_provider_http_SUITE).

-include_lib("stdlib/include/assert.hrl").
-include_lib("kernel/include/file.hrl").
-include_lib("public_key/include/public_key.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    bearer_retry/1,
    signing/1,
    copies/1,
    preflight/1,
    callback_cleanup/1,
    native_environment/1,
    native_profile/1,
    executable_rejected/1,
    native_advisory_refresh/1,
    factory_identity/1,
    signing_callback_retry/1,
    provider_callback_failure/1,
    provider_redirects/1,
    native_legacy/1,
    native_role/1,
    native_web_identity/1,
    native_role_cycle/1,
    native_sso/1,
    native_metadata/1,
    native_login/1,
    vertex_callback_read/1,
    native_retry/1,
    native_ini/1,
    mfa_cancel/1,
    mfa_callback/1,
    mfa_gated/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        bearer_retry,
        signing,
        copies,
        preflight,
        callback_cleanup,
        native_environment,
        native_profile,
        executable_rejected,
        native_advisory_refresh,
        factory_identity,
        signing_callback_retry,
        provider_callback_failure,
        provider_redirects,
        native_legacy,
        native_role,
        native_web_identity,
        native_role_cycle,
        native_sso,
        native_metadata,
        native_login,
        vertex_callback_read,
        native_retry,
        native_ini,
        mfa_cancel,
        mfa_callback,
        mfa_gated
    ].

mfa_callback(_) ->
    lists:foreach(
        fun(Fails) ->
            native_files(fun(Directory) ->
                ok = file:write_file(
                    filename:join(Directory, "config"),
                    <<"[profile gated]\nrole_arn=arn:aws:iam::000000000000:role/fake\nsource_profile=base\nmfa_serial=arn:aws:iam::000000000000:mfa/fake\n">>
                ),
                ok = file:write_file(
                    filename:join(Directory, "credentials"),
                    <<"[base]\naws_access_key_id=FAKEBASE\naws_secret_access_key=fake-secret\n">>
                ),
                Responses =
                    case Fails of
                        true -> [];
                        false -> lists:duplicate(2, sts_response(<<"MFA_FAKE">>))
                    end,
                APIRequests =
                    case Fails of
                        true -> 0;
                        false -> 3
                    end,
                with_sts(Directory, Responses, APIRequests, fun(Fixture) ->
                    Parent = self(),
                    Callback = fun(Serial) ->
                        Parent ! {mfa_called, Serial},
                        case Fails of
                            true -> error({private_callback_data, <<"never-log">>});
                            false -> <<"123456">>
                        end
                    end,
                    Provider = provider(bedrock, Fixture, #{
                        region => <<"us-east-1">>,
                        profile => <<"gated">>,
                        api_key => null,
                        mfa_token_provider => Callback
                    }),
                    with_client(Provider, Fixture, #{}, fun(Client, _) ->
                        First = probe(Client),
                        receive
                            {mfa_called, Serial} ->
                                ?assertEqual(<<"arn:aws:iam::000000000000:mfa/fake">>, Serial)
                        after 2000 -> error(no_mfa_callback)
                        end,
                        case Fails of
                            true ->
                                ?assertMatch({error, #{kind := credential_provider_failed}}, First),
                                ?assertEqual(
                                    nomatch, binary:match(term_to_binary(First), <<"never-log">>)
                                ),
                                ?assertMatch(
                                    {error, #{kind := credential_provider_failed}}, probe(Client)
                                );
                            false ->
                                ?assertMatch({ok, #{}}, First),
                                STSRequest = observed(),
                                ?assertNotEqual(
                                    nomatch,
                                    binary:match(maps:get(body, STSRequest), <<"TokenCode=123456">>)
                                ),
                                ?assertNotEqual(
                                    nomatch,
                                    binary:match(maps:get(body, STSRequest), <<"SerialNumber=arn">>)
                                ),
                                assert_access(observed(), <<"MFA_FAKE">>),
                                ?assertMatch({ok, #{}}, probe(Client)),
                                assert_access(observed(), <<"MFA_FAKE">>),
                                {ok, Config} = openai_client:config(Client),
                                ok = openai_client:auth_invalidate(
                                    Client, maps:get(auth_view, Config), null
                                ),
                                ?assertMatch(
                                    {error, #{kind := credential_provider_failed}}, probe(Client)
                                ),
                                {ok, Copy} = openai:copy(Client, #{}),
                                ?assertMatch({ok, #{}}, probe(Copy)),
                                receive
                                    {mfa_called, _} -> ok
                                after 2000 -> error(no_copy_mfa_callback)
                                end,
                                _ = observed(),
                                assert_access(observed(), <<"MFA_FAKE">>)
                        end,
                        receive
                            {mfa_called, _} -> error(unexpected_mfa_repeat)
                        after 0 -> ok
                        end
                    end)
                end)
            end)
        end,
        [false, true]
    ).

mfa_cancel(_) ->
    native_files(fun(Directory) ->
        ok = file:write_file(
            filename:join(Directory, "config"),
            <<"[profile gated]\nrole_arn=arn:aws:iam::000000000000:role/fake\nsource_profile=base\nmfa_serial=arn:aws:iam::000000000000:mfa/fake\n">>
        ),
        ok = file:write_file(
            filename:join(Directory, "credentials"),
            <<"[base]\naws_access_key_id=FAKEBASE\naws_secret_access_key=fake-secret\n">>
        ),
        with_sts(Directory, [], 0, fun(Fixture) ->
            Parent = self(),
            Callback = fun(_) ->
                Parent ! {mfa_entered, self()},
                receive
                    never -> <<"unused">>
                end
            end,
            Provider = provider(bedrock, Fixture, #{
                region => <<"us-east-1">>,
                profile => <<"gated">>,
                api_key => null,
                mfa_token_provider => Callback
            }),
            with_client(Provider, Fixture, #{}, fun(Client, _) ->
                {Caller, CallerMonitor} = spawn_monitor(fun() ->
                    probe(Client)
                end),
                Worker =
                    receive
                        {mfa_entered, Pid} -> Pid
                    after 2000 -> error(no_mfa_entry)
                    end,
                WorkerMonitor = monitor(process, Worker),
                exit(Caller, kill),
                receive
                    {'DOWN', CallerMonitor, process, Caller, _} -> ok
                after 2000 -> error(caller_not_down)
                end,
                receive
                    {'DOWN', WorkerMonitor, process, Worker, _} -> ok
                after 2000 -> error(mfa_not_down)
                end,
                ?assertMatch({error, #{kind := credential_provider_failed}}, probe(Client)),
                receive
                    {mfa_entered, _} -> error(mfa_repeated_after_cancel)
                after 0 -> ok
                end
            end)
        end)
    end).

mfa_gated(_) ->
    native_files(fun(Dir) ->
        ok = file:write_file(
            filename:join(Dir, "config"),
            <<"[profile gated]\nrole_arn=arn:aws:iam::000000000000:role/fake\nsource_profile=base\nmfa_serial=arn:aws:iam::000000000000:mfa/fake\n">>
        ),
        ok = file:write_file(
            filename:join(Dir, "credentials"),
            <<"[base]\naws_access_key_id=FAKEBASE\naws_secret_access_key=fake-secret\n">>
        ),
        with_sts(Dir, [], 0, fun(F) ->
            P = provider(bedrock, F, #{
                region => <<"us-east-1">>, profile => <<"gated">>, api_key => null
            }),
            with_client(P, F, #{}, fun(C, Pid) ->
                ?assertMatch({error, #{kind := unsupported_option}}, probe(C)),
                ?assertEqual(0, map_size(maps:get(connections, sys:get_state(Pid))))
            end)
        end)
    end).

native_ini(_) ->
    native_files(fun(Dir) ->
        ConfigFile = filename:join(Dir, "config"),
        true = os:putenv("OPENAI_TEST_NATIVE_DIR", Dir),
        true = os:putenv("AWS_CONFIG_FILE", "${OPENAI_TEST_NATIVE_DIR}/config"),
        true = os:putenv("AWS_SHARED_CREDENTIALS_FILE", "$OPENAI_TEST_NATIVE_DIR/credentials"),
        SubjectFile = filename:join(Dir, "subject"),
        ok = file:write_file(SubjectFile, <<"fake-subject">>),
        with_sts(Dir, [sts_response(<<"INI_ASSUMED">>)], 1, fun(F) ->
            URL = <<(maps:get(url, F))/binary, "sts">>,
            ok = file:write_file(ConfigFile, [
                "[profile \"quoted name\"]\n    region=us-east-1\n    role_arn=arn:aws:iam::000000000000:role/fake\n",
                "    web_identity_token_file=",
                SubjectFile,
                "\n    services=fake\n",
                "    endpoint_url=https://must-not-use.invalid/\n[services fake]\nsts=\n    endpoint_url=",
                URL,
                "\n"
            ]),
            true = os:unsetenv("AWS_ENDPOINT_URL_STS"),
            P = provider(bedrock, F, #{
                region => <<"us-east-1">>, profile => <<"quoted name">>, api_key => null
            }),
            with_client(P, F, #{}, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                _ = observed(),
                assert_access(observed(), <<"INI_ASSUMED">>)
            end)
        end),
        ok = file:write_file(
            ConfigFile,
            <<"[profile \"quoted name\"]\nregion=us-east-1\naws_access_key_id=INI_ROOT\naws_secret_access_key=fake-secret\ns3=\n    aws_access_key_id=WRONG_NESTED\n    aws_secret_access_key=wrong-secret\n">>
        ),
        with_fixture([step(200)], fun(F) ->
            P = provider(bedrock, F, #{
                region => <<"us-east-1">>, profile => <<"quoted name">>, api_key => null
            }),
            with_client(P, F, #{}, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                assert_access(observed(), <<"INI_ROOT">>)
            end)
        end)
    end).

native_retry(_) ->
    native_files(fun(Dir) ->
        ?assertEqual({legacy, 5}, openai_aws_auth:retry_plan(#{})),
        ?assertEqual(
            {<<"https://sts.us-west-2.amazonaws.com/">>, <<"us-west-2">>},
            openai_aws_auth:endpoint(sts, <<"us-west-2">>, #{})
        ),
        ?assertEqual(
            {<<"https://sts.amazonaws.com/">>, <<"us-east-1">>},
            openai_aws_auth:endpoint(sts, <<"us-west-2">>, #{
                <<"sts_regional_endpoints">> => <<"legacy">>
            })
        ),
        ?assertEqual(
            {<<"https://sts-fips.us-west-2.api.aws/">>, <<"us-west-2">>},
            openai_aws_auth:endpoint(sts, <<"us-west-2">>, #{
                <<"use_fips_endpoint">> => <<"true">>, <<"use_dualstack_endpoint">> => <<"true">>
            })
        ),
        ?assertEqual(
            {<<"https://cn-north-1.signin.amazonaws.cn/">>, <<"cn-north-1">>},
            openai_aws_auth:endpoint(signin, <<"cn-north-1">>, #{})
        ),
        true = os:putenv("AWS_RETRY_MODE", "standard"),
        ?assertEqual({standard, 3}, openai_aws_auth:retry_plan(#{})),
        true = os:putenv("AWS_MAX_ATTEMPTS", "2"),
        ?assertEqual({standard, 2}, openai_aws_auth:retry_plan(#{})),
        ?assert(
            openai_aws_auth:retryable(
                standard,
                {ok, #{
                    status => 400,
                    headers => [],
                    trailers => [],
                    body => <<"{\"__type\":\"namespace#ThrottlingException\"}">>
                }}
            )
        ),
        ?assertNot(
            openai_aws_auth:retryable(standard, {error, #{kind => cancelled, message => <<>>}})
        ),
        ?assertNot(
            openai_aws_auth:retryable(
                standard, {error, #{kind => cleanup_timeout, message => <<>>}}
            )
        ),
        ?assertEqual(1020000, openai_aws_metadata:expiration(aws_imds, 100, 0, 120)),
        ?assertEqual(100, openai_aws_metadata:expiration(aws_ecs, 100, 0, 120)),
        File = filename:join(Dir, "subject"),
        ok = file:write_file(File, <<"fake-web-subject">>),
        true = os:putenv("AWS_WEB_IDENTITY_TOKEN_FILE", File),
        true = os:putenv("AWS_ROLE_ARN", "arn:aws:iam::000000000000:role/fake"),
        with_sts(Dir, [step(500), sts_response(<<"RETRIED_FAKE">>)], 1, fun(F) ->
            P = provider(bedrock, F, #{region => <<"us-east-1">>, api_key => null}),
            with_client(P, F, #{max_retries => 0}, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                First = observed(),
                Second = observed(),
                ?assert(maps:get(body, First) =:= maps:get(body, Second)),
                assert_access(observed(), <<"RETRIED_FAKE">>)
            end)
        end)
    end).

vertex_callback_read(_) ->
    F = openai_https_fixture:start(#{observer => self()}),
    try
        Owner = self(),
        P = provider(vertex, F, #{
            token_provider => fun() ->
                Owner ! {credential_entered, self()},
                receive
                    continue -> <<"fake-token">>
                end
            end
        }),
        with_client(
            P, F, #{timeout => #{connect => 5000, read => 0, write => 5000, pool => 5000}}, fun(
                C, _
            ) ->
                {Caller, CM} = spawn_monitor(fun() ->
                    Owner ! {callback_result, probe(C)}
                end),
                Worker =
                    receive
                        {credential_entered, W} -> W
                    after 3000 -> error(no_callback)
                    end,
                WM = monitor(process, Worker),
                try
                    ?assert(is_process_alive(Worker)),
                    Worker ! continue,
                    receive
                        {callback_result, Result} ->
                            ?assertMatch({error, #{kind := timeout}}, Result)
                    after 5000 -> error(no_callback_result)
                    end,
                    down(Caller, CM),
                    down(Worker, WM)
                after
                    Worker ! continue,
                    case is_process_alive(Caller) of
                        true -> exit(Caller, kill);
                        false -> ok
                    end
                end
            end
        )
    after
        ok = openai_https_fixture:stop(F)
    end.

native_login(_) ->
    lists:foreach(
        fun(Refresh) ->
            native_files(fun(Dir) ->
                Session = <<"fake-login-session">>,
                true = os:putenv("AWS_PROFILE", "login"),
                true = os:putenv("AWS_LOGIN_CACHE_DIRECTORY", Dir),
                ok = file:write_file(
                    filename:join(Dir, "config"),
                    <<"[profile login]\nlogin_session=fake-login-session\nregion=us-east-1\n">>
                ),
                Key = public_key:generate_key({namedCurve, ?secp256r1}),
                PEM = public_key:pem_encode([public_key:pem_entry_encode('ECPrivateKey', Key)]),
                Access = #{
                    <<"accessKeyId">> => <<"LOGIN_FAKE">>,
                    <<"secretAccessKey">> => <<"fake-secret">>,
                    <<"sessionToken">> => <<"fake-session">>,
                    <<"accountId">> => <<"000000000000">>,
                    <<"expiresAt">> =>
                        case Refresh of
                            true -> <<"2020-01-01T00:00:00Z">>;
                            false -> <<"2099-01-01T00:00:00Z">>
                        end
                },
                File = filename:join(
                    Dir,
                    binary_to_list(<<
                        (string:lowercase(binary:encode_hex(crypto:hash(sha256, Session))))/binary,
                        ".json"
                    >>)
                ),
                ok = file:write_file(
                    File,
                    json:encode(#{
                        <<"accessToken">> => Access,
                        <<"refreshToken">> => <<"fake-refresh">>,
                        <<"dpopKey">> => PEM,
                        <<"clientId">> => <<"fake-client">>
                    })
                ),
                Reply = #{
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"application/json">>},
                        body => iolist_to_binary(
                            json:encode(#{
                                <<"accessToken">> => maps:without(
                                    [<<"expiresAt">>, <<"accountId">>], Access
                                ),
                                <<"expiresIn">> => 3600,
                                <<"refreshToken">> => <<"rotated-refresh">>
                            })
                        )
                    }
                },
                F = openai_https_fixture:start(#{
                    observer => self(),
                    routes => #{
                        <<"/v1/token">> =>
                            case Refresh of
                                true -> [Reply];
                                false -> []
                            end,
                        <<"/v1/probe">> => [step(200)]
                    }
                }),
                try
                    CA = filename:join(Dir, "ca.pem"),
                    ok = file:write_file(
                        CA,
                        public_key:pem_encode([
                            {'Certificate', D, not_encrypted}
                         || D <- maps:get(cacerts, F)
                        ])
                    ),
                    true = os:putenv("AWS_CA_BUNDLE", CA),
                    true = os:putenv("AWS_ENDPOINT_URL_SIGNIN", binary_to_list(maps:get(url, F))),
                    P = provider(bedrock, F, #{
                        profile => <<"login">>, region => <<"us-east-1">>, api_key => null
                    }),
                    with_client(P, F, #{}, fun(C, _) ->
                        ?assertMatch({ok, #{}}, probe(C)),
                        case Refresh of
                            true ->
                                Request = observed(),
                                ?assertEqual(undefined, maps:get(authorization, Request)),
                                [H, B, S] = binary:split(
                                    maps:get(<<"dpop">>, maps:get(headers, Request)), <<".">>, [
                                        global
                                    ]
                                ),
                                Decode = fun(V) ->
                                    base64:decode(V, #{mode => urlsafe, padding => false})
                                end,
                                ?assertEqual(
                                    <<"dpop+jwt">>, maps:get(<<"typ">>, json:decode(Decode(H)))
                                ),
                                ?assertEqual(
                                    <<"POST">>, maps:get(<<"htm">>, json:decode(Decode(B)))
                                ),
                                <<R:256, SigS:256>> = Decode(S),
                                DER = public_key:der_encode(
                                    'ECDSA-Sig-Value', {'ECDSA-Sig-Value', R, SigS}
                                ),
                                ?assert(
                                    public_key:verify(<<H/binary, ".", B/binary>>, sha256, DER, {
                                        #'ECPoint'{point = Key#'ECPrivateKey'.publicKey},
                                        Key#'ECPrivateKey'.parameters
                                    })
                                );
                            false ->
                                ok
                        end,
                        assert_access(observed(), <<"LOGIN_FAKE">>)
                    end),
                    {ok, CacheBytes} = file:read_file(File),
                    case Refresh of
                        true ->
                            ?assertEqual(
                                <<"rotated-refresh">>,
                                maps:get(<<"refreshToken">>, json:decode(CacheBytes))
                            );
                        false ->
                            ok
                    end,
                    ok = openai_https_fixture:assert_complete(F)
                after
                    ok = openai_https_fixture:stop(F)
                end
            end)
        end,
        [false, true]
    ).

factory_identity(_) ->
    with_fixture(lists:duplicate(3, step(200)), fun(F) ->
        P = provider(bedrock, F, #{api_key => <<"fake">>}),
        DifferentObject = provider(bedrock, F, #{api_key => <<"fake">>}),
        with_client(P, F, #{default_headers => [{<<"X-Copy">>, <<"fake">>}]}, fun(C, _) ->
            {ok, Same} = openai:copy(C, #{provider => P}),
            {ok, Changed} = openai:copy(C, #{provider => DifferentObject}),
            lists:foreach(
                fun(Client) ->
                    ?assertMatch({ok, #{}}, probe(Client))
                end,
                [
                    Changed, Same, C
                ]
            ),
            [First, Second, Third] = [maps:get(headers, observed()) || _ <- [1, 2, 3]],
            ?assertNot(maps:is_key(<<"x-copy">>, First)),
            ?assert(maps:get(<<"x-copy">>, Second) =:= <<"fake">>),
            ?assert(maps:get(<<"x-copy">>, Third) =:= <<"fake">>)
        end)
    end).

signing_callback_retry(_) ->
    with_fixture([step(500), step(200)], fun(F) ->
        Counter = atomics:new(1, []),
        P = provider(bedrock, F, #{
            region => <<"us-east-1">>,
            credential_provider => fun() ->
                N = atomics:add_get(Counter, 1, 1),
                #{
                    access_key_id => <<"FAKE", (integer_to_binary(N))/binary>>,
                    secret_access_key => <<"fake-secret">>
                }
            end
        }),
        with_client(P, F, #{max_retries => 1}, fun(C, _) ->
            Body = <<"buffered-replay">>,
            ?assertMatch(
                {ok, #{}},
                openai:post(C, <<"/probe">>, #{
                    response_mode => json,
                    body => Body,
                    headers => [{<<"Idempotency-Key">>, <<"fake-stable">>}]
                })
            ),
            [First, Second] = [observed(), observed()],
            assert_access(First, <<"FAKE1">>),
            assert_access(Second, <<"FAKE2">>),
            ?assert(maps:get(body, First) =:= Body),
            ?assert(maps:get(body, Second) =:= Body),
            ?assertEqual(2, atomics:get(Counter, 1)),
            lists:foreach(
                fun(Request) ->
                    ?assert(
                        maps:get(<<"idempotency-key">>, maps:get(headers, Request)) =:=
                            <<"fake-stable">>
                    )
                end,
                [First, Second]
            )
        end)
    end).

provider_callback_failure(_) ->
    lists:foreach(
        fun(Value) ->
            with_fixture([], fun(F) ->
                Parent = self(),
                P = provider(vertex, F, #{
                    token_provider => fun() ->
                        Parent ! {credential_worker, self()},
                        receive
                            {value, V} -> V
                        end
                    end
                }),
                with_client(P, F, #{}, fun(C, Pid) ->
                    {Caller, M} = spawn_monitor(fun() ->
                        Parent ! {done, self(), probe(C)}
                    end),
                    W =
                        receive
                            {credential_worker, Worker} -> Worker
                        after 3000 -> error(no_callback)
                        end,
                    WM = monitor(process, W),
                    W ! {value, Value},
                    receive
                        {done, Caller, Result} ->
                            ?assertMatch({error, #{kind := credential_provider_failed}}, Result)
                    after 3000 -> error(no_failure_result)
                    end,
                    down(Caller, M),
                    down(W, WM),
                    ?assertNot(openai:is_closed(C)),
                    #{connections := Connections} = sys:get_state(Pid),
                    ?assertEqual(0, map_size(Connections))
                end)
            end)
        end,
        [<<>>, <<"space token">>, <<"日本"/utf8>>]
    ).

provider_redirects(_) ->
    Redirect = #{
        response => #{
            status => 302,
            headers => #{<<"location">> => <<"/v1/not-followed">>},
            body => <<>>
        }
    },
    lists:foreach(
        fun(Name) ->
            with_fixture([Redirect], fun(F) ->
                Options =
                    case Name of
                        vertex ->
                            #{
                                token_provider => fun() ->
                                    <<"fake">>
                                end
                            };
                        bedrock ->
                            #{
                                region => <<"us-east-1">>,
                                access_key_id => <<"FAKE">>,
                                secret_access_key => <<"fake">>
                            }
                    end,
                P = provider(Name, F, Options),
                with_client(P, F, #{}, fun(C, _) ->
                    ?assertMatch({error, #{status := 302}}, probe(C)),
                    _ = observed(),
                    receive
                        {fixture_request, _, _} -> error(followed_redirect)
                    after 0 -> ok
                    end
                end)
            end)
        end,
        [vertex, bedrock]
    ).

native_advisory_refresh(_) ->
    native_files(fun(_) ->
        true = os:putenv("AWS_ACCESS_KEY_ID", "EXPIRING_FAKE_ACCESS"),
        true = os:putenv("AWS_SECRET_ACCESS_KEY", "fake-secret"),
        Expires = calendar:system_time_to_rfc3339(
            erlang:system_time(second) + 3600,
            [{unit, second}, {offset, "Z"}]
        ),
        true = os:putenv("AWS_CREDENTIAL_EXPIRATION", Expires),
        with_fixture([step(200), step(200)], fun(F) ->
            P = provider(bedrock, F, #{region => <<"us-east-1">>, api_key => null}),
            with_client(P, F, #{}, fun(C, Pid) ->
                ?assertMatch({ok, #{}}, probe(C)),
                assert_access(observed(), <<"EXPIRING_FAKE_ACCESS">>),
                true = os:unsetenv("AWS_SECRET_ACCESS_KEY"),
                expire_native(Pid, 700000),
                ?assertMatch({ok, #{}}, probe(C)),
                assert_access(observed(), <<"EXPIRING_FAKE_ACCESS">>),
                expire_native(Pid, 1000),
                ?assertMatch({error, #{kind := credential_provider_failed}}, probe(C))
            end)
        end)
    end).

expire_native(Pid, Remaining) ->
    Now = erlang:monotonic_time(millisecond),
    _ = sys:replace_state(Pid, fun(#{auth := Cache} = State) ->
        State#{
            auth := Cache#{
                views := maps:map(
                    fun(_, Entry) ->
                        Entry#{expires := Now + Remaining, refresh := Now - 1}
                    end,
                    maps:get(views, Cache)
                )
            }
        }
    end),
    ok.

native_environment(_) ->
    native_files(fun(Dir) ->
        true = os:putenv("AWS_ACCESS_KEY_ID", "FIRST_FAKE_ACCESS"),
        true = os:putenv("AWS_SECRET_ACCESS_KEY", "fake-secret"),
        with_fixture([step(200), step(200), step(200)], fun(F) ->
            P = provider(bedrock, F, #{region => <<"us-east-1">>, api_key => null}),
            with_client(P, F, #{}, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                assert_access(observed(), <<"FIRST_FAKE_ACCESS">>),
                true = os:putenv("AWS_ACCESS_KEY_ID", "SECOND_FAKE_ACCESS"),
                ?assertMatch({ok, #{}}, probe(C)),
                assert_access(observed(), <<"FIRST_FAKE_ACCESS">>),
                {ok, D} = openai:copy(C, #{}),
                ?assertMatch({ok, #{}}, probe(D)),
                assert_access(observed(), <<"SECOND_FAKE_ACCESS">>)
            end)
        end),
        ?assert(filelib:is_dir(Dir))
    end).

native_profile(_) ->
    native_files(fun(Dir) ->
        ok = file:write_file(
            filename:join(Dir, "config"),
            <<"[profile test]\nregion = us-east-1\n">>
        ),
        ok = file:write_file(
            filename:join(Dir, "credentials"),
            <<"[test]\naws_access_key_id = PROFILE_FAKE_ACCESS\naws_secret_access_key = fake-secret\n">>
        ),
        %% Explicit profile removes the top-level Env provider, even when Env
        %% would be a malformed partial credential.
        true = os:putenv("AWS_ACCESS_KEY_ID", "PARTIAL_ENV"),
        with_fixture([step(200)], fun(F) ->
            P = provider(bedrock, F, #{profile => <<"test">>}),
            with_client(P, F, #{}, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                assert_access(observed(), <<"PROFILE_FAKE_ACCESS">>)
            end)
        end)
    end).

executable_rejected(_) ->
    native_files(fun(Dir) ->
        Program = filename:join(Dir, "credential-program"),
        Marker = filename:join(Dir, "launched"),
        ok = file:write_file(Program, <<"#!/bin/sh\nprintf launched > \"$1\"\nexit 42\n">>),
        ok = file:change_mode(Program, 8#700),
        ok = file:write_file(
            filename:join(Dir, "config"),
            iolist_to_binary([
                "[profile test]\nregion = us-east-1\ncredential_process = ",
                Program,
                " ",
                Marker,
                "\n"
            ])
        ),
        with_fixture([], fun(F) ->
            P = provider(bedrock, F, #{profile => <<"test">>}),
            with_client(P, F, #{}, fun(C, _) ->
                ?assertMatch({error, #{kind := unsupported_option}}, probe(C)),
                ?assertNot(filelib:is_file(Marker))
            end)
        end)
    end).

assert_access(Request, Expected) ->
    Authorization = maps:get(authorization, Request),
    ?assert(binary:match(Authorization, <<"Credential=", Expected/binary, "/">>) =/= nomatch).

native_files(Fun) ->
    Names = [
        "AWS_ACCESS_KEY_ID",
        "AWS_SECRET_ACCESS_KEY",
        "AWS_SESSION_TOKEN",
        "AWS_SECURITY_TOKEN",
        "AWS_CREDENTIAL_EXPIRATION",
        "AWS_REGION",
        "AWS_DEFAULT_REGION",
        "AWS_PROFILE",
        "AWS_DEFAULT_PROFILE",
        "AWS_CONFIG_FILE",
        "AWS_SHARED_CREDENTIALS_FILE",
        "AWS_BEARER_TOKEN_BEDROCK",
        "AWS_BEDROCK_BASE_URL",
        "AWS_WEB_IDENTITY_TOKEN_FILE",
        "AWS_ROLE_ARN",
        "AWS_CREDENTIAL_FILE",
        "BOTO_CONFIG",
        "AWS_ROLE_SESSION_NAME",
        "AWS_ENDPOINT_URL_STS",
        "AWS_ENDPOINT_URL",
        "AWS_CA_BUNDLE",
        "AWS_ENDPOINT_URL_SSO",
        "AWS_ENDPOINT_URL_SSO_OIDC",
        "AWS_CONTAINER_CREDENTIALS_RELATIVE_URI",
        "AWS_CONTAINER_CREDENTIALS_FULL_URI",
        "AWS_CONTAINER_AUTHORIZATION_TOKEN",
        "AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE",
        "AWS_EC2_METADATA_DISABLED",
        "AWS_EC2_METADATA_SERVICE_ENDPOINT",
        "AWS_EC2_METADATA_SERVICE_ENDPOINT_MODE",
        "AWS_EC2_METADATA_V1_DISABLED",
        "AWS_METADATA_SERVICE_TIMEOUT",
        "AWS_METADATA_SERVICE_NUM_ATTEMPTS",
        "AWS_LOGIN_CACHE_DIRECTORY",
        "AWS_ENDPOINT_URL_SIGNIN",
        "AWS_RETRY_MODE",
        "AWS_MAX_ATTEMPTS",
        "AWS_NEW_RETRIES_2026",
        "AWS_STS_REGIONAL_ENDPOINTS",
        "AWS_USE_FIPS_ENDPOINT",
        "AWS_USE_DUALSTACK_ENDPOINT",
        "AWS_IGNORE_CONFIGURED_ENDPOINT_URLS",
        "OPENAI_TEST_NATIVE_DIR"
    ],
    Previous = [{N, os:getenv(N)} || N <- Names],
    Dir = filename:absname(
        filename:join(
            "_checkout/tmp",
            "native-auth-" ++
                integer_to_list(erlang:unique_integer([positive, monotonic]))
        )
    ),
    ok = filelib:ensure_dir(filename:join(Dir, "placeholder")),
    try
        lists:foreach(
            fun(N) ->
                true = os:unsetenv(N)
            end,
            Names
        ),
        true = os:putenv("AWS_CONFIG_FILE", filename:join(Dir, "config")),
        true = os:putenv("AWS_SHARED_CREDENTIALS_FILE", filename:join(Dir, "credentials")),
        true = os:putenv("BOTO_CONFIG", filename:join(Dir, "boto")),
        true = os:putenv("AWS_EC2_METADATA_DISABLED", "true"),
        Fun(Dir)
    after
        lists:foreach(
            fun
                ({N, false}) ->
                    true = os:unsetenv(N);
                ({N, V}) ->
                    true = os:putenv(N, V)
            end,
            Previous
        ),
        ok = file:del_dir_r(Dir)
    end.

native_metadata(_) ->
    lists:foreach(
        fun(Kind) ->
            native_files(fun(_) ->
                Credentials = iolist_to_binary(
                    json:encode(#{
                        <<"Code">> => <<"Success">>,
                        <<"AccessKeyId">> => <<"METADATA_FAKE">>,
                        <<"SecretAccessKey">> => <<"fake-secret">>,
                        <<"Token">> => <<"fake-session">>,
                        <<"Expiration">> => <<"2099-01-01T00:00:00Z">>
                    })
                ),
                Response = fun(Body) ->
                    #{response => #{status => 200, headers => #{}, body => Body}}
                end,
                Routes =
                    case Kind of
                        ecs ->
                            #{<<"/credentials">> => [Response(Credentials)]};
                        imds ->
                            #{
                                <<"/latest/api/token">> => [Response(<<"fake-imds-token">>)],
                                <<"/latest/meta-data/iam/security-credentials/">> => [
                                    Response(<<"fake-role">>)
                                ],
                                <<"/latest/meta-data/iam/security-credentials/fake-role">> => [
                                    Response(Credentials)
                                ]
                            }
                    end,
                M = openai_https_fixture:start(#{
                    plain_http => true, observer => self(), routes => Routes
                }),
                try
                    #{host := _, port := Port} = uri_string:parse(maps:get(url, M)),
                    case Kind of
                        ecs ->
                            true = os:putenv(
                                "AWS_CONTAINER_CREDENTIALS_FULL_URI",
                                binary_to_list(<<(maps:get(url, M))/binary, "credentials">>)
                            ),
                            true = os:putenv(
                                "AWS_CONTAINER_AUTHORIZATION_TOKEN", "fake-container-token"
                            );
                        imds ->
                            true = os:putenv("AWS_EC2_METADATA_DISABLED", "false")
                    end,
                    with_fixture(lists:duplicate(2, step(200)), fun(F) ->
                        P = provider(bedrock, F, #{region => <<"us-east-1">>, api_key => null}),
                        with_client(P, F, #{}, fun(C, Pid) ->
                            _ = sys:replace_state(Pid, fun(S) ->
                                Config = maps:get(config, S),
                                Runtime = maps:get(provider_runtime, Config),
                                Source = maps:get(source, Runtime),
                                S#{
                                    config := Config#{
                                        provider_runtime := Runtime#{
                                            source := Source#{
                                                test_metadata_peer => {{127, 0, 0, 1}, Port}
                                            }
                                        }
                                    }
                                }
                            end),
                            ?assertMatch({ok, #{}}, probe(C)),
                            Count =
                                case Kind of
                                    ecs -> 1;
                                    imds -> 3
                                end,
                            Requests = [observed() || _ <- lists:seq(1, Count)],
                            lists:foreach(
                                fun(R) ->
                                    ?assertNot(
                                        maps:is_key(
                                            <<"x-amz-security-token">>, maps:get(headers, R)
                                        )
                                    ),
                                    ?assertNot(
                                        maps:is_key(<<"openai-organization">>, maps:get(headers, R))
                                    )
                                end,
                                Requests
                            ),
                            case Requests of
                                [R] ->
                                    ?assertEqual(
                                        <<"fake-container-token">>, maps:get(authorization, R)
                                    );
                                [Token, Role, _] ->
                                    ?assertEqual(<<"PUT">>, maps:get(method, Token)),
                                    ?assertEqual(undefined, maps:get(authorization, Token)),
                                    ?assertEqual(
                                        <<"fake-imds-token">>,
                                        maps:get(
                                            <<"x-aws-ec2-metadata-token">>, maps:get(headers, Role)
                                        )
                                    )
                            end,
                            assert_access(observed(), <<"METADATA_FAKE">>),
                            ?assertMatch({ok, #{}}, probe(C)),
                            assert_access(observed(), <<"METADATA_FAKE">>)
                        end)
                    end),
                    ok = openai_https_fixture:assert_complete(M)
                after
                    ok = openai_https_fixture:stop(M)
                end
            end)
        end,
        [ecs, imds]
    ).

native_legacy(_) ->
    native_files(fun(Dir) ->
        Legacy = filename:join(Dir, "legacy"),
        ok = file:write_file(
            Legacy, <<"ignored line\nAWSAccessKeyId=LEGACY_FAKE\nAWSSecretKey=fake-secret\n">>
        ),
        ok = file:write_file(
            filename:join(Dir, "boto"),
            <<"[Credentials]\naws_access_key_id=BOTO_FAKE\naws_secret_access_key=fake-secret\n">>
        ),
        true = os:putenv("AWS_CREDENTIAL_FILE", Legacy),
        with_fixture(lists:duplicate(3, step(200)), fun(F) ->
            P = provider(bedrock, F, #{region => <<"us-east-1">>, api_key => null}),
            with_client(P, F, #{}, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                assert_access(observed(), <<"LEGACY_FAKE">>),
                true = os:unsetenv("AWS_CREDENTIAL_FILE"),
                {ok, D} = openai:copy(C, #{}),
                ?assertMatch({ok, #{}}, probe(D)),
                assert_access(observed(), <<"BOTO_FAKE">>),
                ?assertMatch({ok, #{}}, probe(C)),
                assert_access(observed(), <<"LEGACY_FAKE">>)
            end)
        end)
    end).

native_role(_) ->
    native_files(fun(Dir) ->
        ok = file:write_file(
            filename:join(Dir, "config"),
            <<"[profile target]\nrole_arn=arn:aws:iam::000000000000:role/fake\nsource_profile=base\n",
                "role_session_name=fake-session\nexternal_id=fake-external\nduration_seconds=3600\nregion=us-east-1\n">>
        ),
        File = filename:join(Dir, "credentials"),
        ok = file:write_file(
            File, <<"[base]\naws_access_key_id=BASE_FAKE\naws_secret_access_key=fake-secret\n">>
        ),
        with_sts(Dir, [sts_response(<<"ASSUMED_ONE">>), sts_response(<<"ASSUMED_TWO">>)], 3, fun(F) ->
            P = provider(bedrock, F, #{
                region => <<"us-east-1">>, profile => <<"target">>, api_key => null
            }),
            with_client(P, F, #{}, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                STS1 = observed(),
                assert_access(STS1, <<"BASE_FAKE">>),
                ?assertNot(maps:is_key(<<"x-amz-content-sha256">>, maps:get(headers, STS1))),
                Fields = maps:from_list(uri_string:dissect_query(maps:get(body, STS1))),
                ?assertEqual(<<"AssumeRole">>, maps:get(<<"Action">>, Fields)),
                ?assertEqual(<<"fake-external">>, maps:get(<<"ExternalId">>, Fields)),
                assert_access(observed(), <<"ASSUMED_ONE">>),
                ok = file:write_file(
                    File,
                    <<"[base]\naws_access_key_id=NEW_BASE_FAKE\naws_secret_access_key=fake-secret\n">>
                ),
                {ok, Copy} = openai:copy(C, #{}),
                ?assertMatch({ok, #{}}, probe(Copy)),
                assert_access(observed(), <<"NEW_BASE_FAKE">>),
                assert_access(observed(), <<"ASSUMED_TWO">>),
                ?assertMatch({ok, #{}}, probe(C)),
                assert_access(observed(), <<"ASSUMED_ONE">>)
            end)
        end)
    end).

native_web_identity(_) ->
    native_files(fun(Dir) ->
        Path = filename:join(Dir, "subject"),
        ok = file:write_file(Path, <<"fake-subject\n">>),
        true = os:putenv("AWS_WEB_IDENTITY_TOKEN_FILE", Path),
        true = os:putenv("AWS_ROLE_ARN", "arn:aws:iam::000000000000:role/fake"),
        true = os:putenv("AWS_ROLE_SESSION_NAME", "fake-session"),
        with_sts(Dir, [sts_response(<<"WEB_FAKE">>)], 1, fun(F) ->
            P = provider(bedrock, F, #{region => <<"us-east-1">>, api_key => null}),
            with_client(P, F, #{}, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                STS = observed(),
                ?assertEqual(undefined, maps:get(authorization, STS)),
                Fields = maps:from_list(uri_string:dissect_query(maps:get(body, STS))),
                ?assertEqual(<<"AssumeRoleWithWebIdentity">>, maps:get(<<"Action">>, Fields)),
                ?assertEqual(<<"fake-subject\n">>, maps:get(<<"WebIdentityToken">>, Fields)),
                assert_access(observed(), <<"WEB_FAKE">>)
            end)
        end)
    end).

native_role_cycle(_) ->
    native_files(fun(Dir) ->
        ok = file:write_file(
            filename:join(Dir, "config"),
            <<"[profile a]\nrole_arn=arn:aws:iam::000000000000:role/fake\nsource_profile=b\n",
                "[profile b]\nrole_arn=arn:aws:iam::000000000000:role/fake\nsource_profile=a\n">>
        ),
        with_sts(Dir, [], 0, fun(F) ->
            P = provider(bedrock, F, #{
                region => <<"us-east-1">>, profile => <<"a">>, api_key => null
            }),
            with_client(P, F, #{}, fun(C, _) ->
                ?assertMatch({error, #{kind := credential_provider_failed}}, probe(C)),
                receive
                    {fixture_request, _, _} -> error(cycle_sent_request)
                after 0 -> ok
                end
            end)
        end)
    end).

native_sso(_) ->
    lists:foreach(
        fun(Session) ->
            native_files(fun(Dir) ->
                Start = <<"https://fake.awsapps.invalid/start">>,
                Prefix = <<"[profile sso]\nsso_account_id=000000000000\nsso_role_name=FakeRole\n">>,
                Extra =
                    case Session of
                        true -> <<"sso_session=fake-session\n[sso-session fake-session]\n">>;
                        false -> <<>>
                    end,
                ok = file:write_file(
                    filename:join(Dir, "config"),
                    <<Prefix/binary, Extra/binary, "sso_start_url=", Start/binary,
                        "\nsso_region=us-east-1\n">>
                ),
                Key =
                    case Session of
                        true -> <<"fake-session">>;
                        false -> Start
                    end,
                Filename = binary_to_list(<<
                    (string:lowercase(binary:encode_hex(crypto:hash(sha, Key))))/binary, ".json"
                >>),
                File = filename:join([Dir, ".aws", "sso", "cache", Filename]),
                ok = filelib:ensure_dir(File),
                Delta =
                    case Session of
                        true -> -1;
                        false -> 3600
                    end,
                Expiry = time(erlang:system_time(second) + Delta),
                Token = #{
                    <<"accessToken">> => <<"cached-sso-token">>,
                    <<"expiresAt">> => Expiry,
                    <<"clientId">> => <<"fake-client">>,
                    <<"clientSecret">> => <<"fake-secret">>,
                    <<"refreshToken">> => <<"fake-refresh">>,
                    <<"registrationExpiresAt">> => time(erlang:system_time(second) + 7200)
                },
                ok = file:write_file(File, json:encode(Token)),
                OAuth =
                    case Session of
                        false ->
                            [];
                        true ->
                            [
                                #{
                                    response => #{
                                        status => 200,
                                        headers => #{<<"content-type">> => <<"application/json">>},
                                        body => iolist_to_binary(
                                            json:encode(#{
                                                <<"accessToken">> => <<"refreshed-sso-token">>,
                                                <<"expiresIn">> => 3600,
                                                <<"refreshToken">> => <<"rotated-refresh">>
                                            })
                                        )
                                    }
                                }
                            ]
                    end,
                Role = #{
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"application/json">>},
                        body => iolist_to_binary(
                            json:encode(#{
                                <<"roleCredentials">> => #{
                                    <<"accessKeyId">> => <<"SSO_FAKE">>,
                                    <<"secretAccessKey">> => <<"fake-secret">>,
                                    <<"sessionToken">> => <<"fake-session">>,
                                    <<"expiration">> => erlang:system_time(millisecond) + 3600000
                                }
                            })
                        )
                    }
                },
                F = openai_https_fixture:start(#{
                    observer => self(),
                    routes => #{
                        <<"/token">> => OAuth,
                        <<"/federation/credentials">> => [Role],
                        <<"/v1/probe">> => lists:duplicate(2, step(200))
                    }
                }),
                try
                    CA = filename:join(Dir, "ca.pem"),
                    ok = file:write_file(
                        CA,
                        public_key:pem_encode([
                            {'Certificate', D, not_encrypted}
                         || D <- maps:get(cacerts, F)
                        ])
                    ),
                    true = os:putenv("AWS_CA_BUNDLE", CA),
                    true = os:putenv("AWS_ENDPOINT_URL_SSO", binary_to_list(maps:get(url, F))),
                    true = os:putenv("AWS_ENDPOINT_URL_SSO_OIDC", binary_to_list(maps:get(url, F))),
                    P = provider(bedrock, F, #{
                        region => <<"us-east-1">>, profile => <<"sso">>, api_key => null
                    }),
                    with_client(P, F, #{}, fun(C, Pid) ->
                        _ = sys:replace_state(Pid, fun(S) ->
                            Config = maps:get(config, S),
                            Runtime = maps:get(provider_runtime, Config),
                            Source = maps:get(source, Runtime),
                            S#{
                                config := Config#{
                                    provider_runtime := Runtime#{
                                        source := Source#{test_home => Dir}
                                    }
                                }
                            }
                        end),
                        ?assertMatch({ok, #{}}, probe(C)),
                        case Session of
                            false ->
                                ok;
                            true ->
                                Refresh = observed(),
                                Body = json:decode(maps:get(body, Refresh)),
                                ?assertEqual(<<"refresh_token">>, maps:get(<<"grantType">>, Body)),
                                ?assertEqual(undefined, maps:get(authorization, Refresh))
                        end,
                        Request = observed(),
                        Expected =
                            case Session of
                                true -> <<"refreshed-sso-token">>;
                                false -> <<"cached-sso-token">>
                            end,
                        ?assertEqual(
                            Expected,
                            maps:get(<<"x-amz-sso_bearer_token">>, maps:get(headers, Request))
                        ),
                        assert_access(observed(), <<"SSO_FAKE">>),
                        ?assertMatch({ok, #{}}, probe(C)),
                        assert_access(observed(), <<"SSO_FAKE">>)
                    end),
                    case Session of
                        true ->
                            {ok, UpdatedBytes} = file:read_file(File),
                            ?assertEqual(
                                <<"rotated-refresh">>,
                                maps:get(<<"refreshToken">>, json:decode(UpdatedBytes))
                            ),
                            {ok, Info} = file:read_file_info(File),
                            ?assertEqual(8#600, Info#file_info.mode band 8#777);
                        false ->
                            ok
                    end,
                    {ok, [Filename]} = file:list_dir(filename:dirname(File)),
                    ok = openai_https_fixture:assert_complete(F)
                after
                    ok = openai_https_fixture:stop(F)
                end
            end)
        end,
        [false, true]
    ).

time(Seconds) ->
    unicode:characters_to_binary(
        calendar:system_time_to_rfc3339(Seconds, [{unit, second}, {offset, "Z"}])
    ).

with_sts(Dir, Responses, APIRequests, Fun) ->
    F = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/sts">> => Responses, <<"/v1/probe">> => lists:duplicate(APIRequests, step(200))
        }
    }),
    try
        CA = filename:join(Dir, "sts-ca.pem"),
        ok = file:write_file(
            CA,
            public_key:pem_encode([{'Certificate', D, not_encrypted} || D <- maps:get(cacerts, F)])
        ),
        true = os:putenv("AWS_CA_BUNDLE", CA),
        true = os:putenv(
            "AWS_ENDPOINT_URL_STS", binary_to_list(<<(maps:get(url, F))/binary, "sts">>)
        ),
        _ = Fun(F),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai_https_fixture:stop(F)
    end.

sts_response(Access) ->
    Expiry = unicode:characters_to_binary(
        calendar:system_time_to_rfc3339(
            erlang:system_time(second) + 3600,
            [{unit, second}, {offset, "Z"}]
        )
    ),
    #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"text/xml">>},
            body =>
                <<"<AssumeRoleResponse><AssumeRoleResult><Credentials><AccessKeyId>", Access/binary,
                    "</AccessKeyId><SecretAccessKey>fake-secret</SecretAccessKey><SessionToken>fake-session</SessionToken>",
                    "<Expiration>", Expiry/binary,
                    "</Expiration></Credentials></AssumeRoleResult></AssumeRoleResponse>">>
        }
    }.

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

bearer_retry(_) ->
    lists:foreach(
        fun(Name) ->
            with_fixture([step(500), step(200)], fun(F) ->
                Parent = self(),
                P = provider(Name, F, #{
                    token_provider => fun() ->
                        Parent ! evaluated,
                        <<"fake-provider-token">>
                    end
                }),
                with_client(P, F, #{max_retries => 1}, fun(C, _) ->
                    not_evaluated(),
                    ?assertMatch({ok, #{}}, probe(C)),
                    evaluated(),
                    evaluated(),
                    not_evaluated(),
                    lists:foreach(
                        fun(_) ->
                            ?assert(
                                maps:get(authorization, observed()) =:=
                                    <<"Bearer fake-provider-token">>
                            )
                        end,
                        [1, 2]
                    )
                end)
            end)
        end,
        [vertex, bedrock]
    ).

signing(_) ->
    with_fixture([step(200)], fun(F) ->
        Credentials = #{
            access_key_id => <<"FAKEACCESS">>,
            secret_access_key => <<"fake-secret">>,
            session_token => <<"fake-session">>
        },
        P = provider(bedrock, F, Credentials#{region => <<"us-east-1">>, endpoint => runtime}),
        with_client(P, F, #{}, fun(C, _) ->
            Body = <<"{\"input\":\"fake\"}">>,
            ?assertMatch(
                {ok, #{}},
                openai:post(C, <<"/probe">>, #{
                    response_mode => json,
                    body => Body,
                    query => [{<<"z">>, <<"2">>}, {<<"a">>, <<"1">>}]
                })
            ),
            H = maps:get(headers, observed()),
            Auth = maps:get(<<"authorization">>, H),
            [_, Tail] = binary:split(Auth, <<", SignedHeaders=">>),
            [Names, _] = binary:split(Tail, <<", Signature=">>),
            SignedNames = binary:split(Names, <<";">>, [global]),
            Wire = #{
                url => <<(base(F))/binary, "/probe?z=2&a=1">>,
                method => <<"POST">>,
                target => <<"/v1/probe?z=2&a=1">>,
                body => Body,
                headers => [{K, V} || {K, V} <- maps:to_list(H), lists:member(K, SignedNames)]
            },
            {ok, Expected} = openai_sigv4:sign(Wire, #{
                credentials => Credentials,
                region => <<"us-east-1">>,
                service => <<"bedrock">>,
                timestamp => maps:get(<<"x-amz-date">>, H),
                style => aws
            }),
            ?assert(Auth =:= proplists:get_value(<<"authorization">>, maps:get(headers, Expected)))
        end)
    end).

copies(_) ->
    with_fixture([step(200), step(200), step(200)], fun(F) ->
        P = provider(bedrock, F, #{api_key => <<"original">>}),
        Other = provider(vertex, F, #{
            token_provider => fun() ->
                <<"derived">>
            end
        }),
        with_client(P, F, #{}, fun(C, Pid) ->
            Before = children(),
            {ok, Inherited} = openai:copy(C, #{}),
            {ok, Derived} = openai:with_options(C, #{provider => Other}),
            ?assertEqual(Before, children()),
            lists:foreach(
                fun(Client) ->
                    ?assertMatch({ok, #{}}, probe(Client))
                end,
                [Derived, Inherited, C]
            ),
            Auth = [maps:get(authorization, observed()) || _ <- [1, 2, 3]],
            ?assert(Auth =:= [<<"Bearer derived">>, <<"Bearer original">>, <<"Bearer original">>]),
            M = monitor(process, Pid),
            ok = openai:close(Derived),
            down(Pid, M),
            ?assert(openai:is_closed(C))
        end)
    end).

preflight(_) ->
    with_fixture([], fun(F) ->
        Parent = self(),
        P = provider(vertex, F, #{
            token_provider => fun() ->
                Parent ! evaluated,
                <<"fake">>
            end
        }),
        lists:foreach(
            fun(Extra) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai:new(maps:merge(#{provider => P, trust_env => false}, Extra))
                )
            end,
            [
                #{api_key => <<"account">>},
                #{admin_api_key => <<"admin">>},
                #{base_url => base(F)},
                #{data_residency => <<"global">>}
            ]
        ),
        with_client(P, F, #{}, fun(C, _) ->
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                boundary_ws_call(openai_realtime, connect, [
                    C,
                    #{
                        model => <<"fake-model">>,
                        websocket_connection_options => #{unsupported => true}
                    }
                ])
            ),
            lists:foreach(
                fun(Header) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:get(
                            C,
                            <<"/probe">>,
                            #{response_mode => json, headers => [Header]}
                        )
                    )
                end,
                [
                    {<<"Authorization">>, <<"fake">>},
                    {<<"OpenAI-Project">>, <<"fake">>},
                    {<<"api-key">>, <<"fake">>}
                ]
            ),
            not_evaluated(),
            receive
                {fixture_request, _, _} -> error(unexpected_request)
            after 0 -> ok
            end
        end)
    end).

callback_cleanup(_) ->
    with_fixture([step(200)], fun(F) ->
        Parent = self(),
        P = provider(vertex, F, #{
            token_provider => fun() ->
                Parent ! {provider_worker, self()},
                receive
                    release -> <<"unused">>
                end
            end
        }),
        with_client(P, F, #{}, fun(C, _) ->
            {Caller, CM} = spawn_monitor(fun() ->
                _ = probe(C)
            end),
            Worker =
                receive
                    {provider_worker, W} -> W
                after 2000 -> error(no_provider_worker)
                end,
            WM = monitor(process, Worker),
            exit(Caller, kill),
            down(Caller, CM),
            down(Worker, WM),
            Other = provider(bedrock, F, #{api_key => <<"neighbor">>}),
            {ok, Neighbor} = openai:with_options(C, #{provider => Other}),
            ?assertMatch({ok, #{}}, probe(Neighbor)),
            ?assert(maps:get(authorization, observed()) =:= <<"Bearer neighbor">>)
        end)
    end).

probe(C) ->
    openai:get(C, <<"/probe">>, #{response_mode => json}).

provider(Name, F, Options) ->
    O = Options#{base_url => base(F)},
    {ok, P} =
        case Name of
            vertex -> openai_providers:vertex(O);
            bedrock -> openai_providers:bedrock(O)
        end,
    P.

base(F) ->
    <<(maps:get(url, F))/binary, "v1">>.

with_fixture(Steps, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => #{<<"/v1/probe">> => Steps}}),
    try
        Fun(F),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai_https_fixture:stop(F)
    end.

with_client(P, F, Extra, Fun) ->
    Before = children(),
    {ok, C} = openai:new(
        maps:merge(
            #{
                provider => P,
                webhook_secret => <<>>,
                trust_env => false,
                tls => #{cacerts => maps:get(cacerts, F)},
                max_retries => 0,
                total_timeout_ms => 5000
            },
            Extra
        )
    ),
    [Pid] = children() -- Before,
    M = monitor(process, Pid),
    try
        Fun(C, Pid)
    after
        ok = openai:close(C),
        down(Pid, M)
    end.

step(Status) ->
    #{
        response => #{
            status => Status,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"retry-after-ms">> => <<"1">>
            },
            body => <<"{}">>
        }
    }.

children() ->
    lists:sort([P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)]).

down(Pid, M) ->
    receive
        {'DOWN', M, process, Pid, _} -> ok
    after 3000 -> error(resource_down_timeout)
    end.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 2000 -> error(no_request)
    end.

evaluated() ->
    receive
        evaluated -> ok
    after 2000 -> error(no_callback)
    end.

not_evaluated() ->
    receive
        evaluated -> error(unexpected_callback)
    after 0 -> ok
    end.

%% Intentionally unsupported native WebSocket options must fail before auth/I/O.
boundary_ws_call(Module, Function, Arguments) -> apply(Module, Function, Arguments).
