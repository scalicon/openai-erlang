%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_x509_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    routing/1,
    validation/1,
    exchange_replay/1,
    protected_headers/1,
    override_omission/1,
    token_validation/1,
    exchange_retries/1,
    transient_refresh/1,
    cancel_backoff/1,
    ambient_headers/1,
    client_cert_exchange/1,
    retry_hints/1,
    empty_key_copy/1,
    exhausted_401/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        routing,
        validation,
        exchange_replay,
        protected_headers,
        override_omission,
        token_validation,
        exchange_retries,
        transient_refresh,
        cancel_backoff,
        ambient_headers,
        client_cert_exchange,
        retry_hints,
        empty_key_copy,
        exhausted_401
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Names = ["OPENAI_BASE_URL", "OPENAI_CUSTOM_HEADERS", "OPENAI_API_KEY", "OPENAI_ADMIN_KEY"],
    Saved = [{N, os:getenv(N)} || N <- Names],
    lists:foreach(
        fun(N) ->
            true = os:unsetenv(N)
        end,
        Names
    ),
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

empty_key_copy(_) ->
    with_fixture([], [step(200, <<"{}">>)], fun(C, _, _) ->
        {ok, Copy} = openai:copy(C, #{api_key => <<>>}),
        ?assertMatch({ok, #{}}, probe(Copy, #{})),
        ?assertEqual(<<"Bearer workload-identity-auth">>, maps:get(authorization, observed()))
    end).

exhausted_401(_) ->
    with_fixture(
        [token(<<"one">>), token(<<"two">>), token(<<"three">>)],
        [step(401, <<"{}">>), step(401, <<"{}">>), step(200, <<"{}">>)],
        fun(C, _, _) ->
            ?assertMatch({error, #{kind := authentication_error}}, probe(C, #{})),
            exchange(observed()),
            ?assertEqual(<<"Bearer one">>, maps:get(authorization, observed())),
            exchange(observed()),
            ?assertEqual(<<"Bearer two">>, maps:get(authorization, observed())),
            receive
                {fixture_request, _, _} -> error(unexpected_third_send)
            after 0 -> ok
            end,
            ?assertMatch({ok, #{}}, probe(C, #{})),
            exchange(observed()),
            ?assertEqual(<<"Bearer three">>, maps:get(authorization, observed()))
        end
    ).

routing(_) ->
    {ok, C} = openai:new(#{api_key => <<"fake">>}),
    try
        {ok, X} = openai:copy(C, #{workload_identity => identity()}),
        url(X, <<"https://mtls.api.openai.com/v1">>),
        {ok, Empty} = openai:copy(C, #{base_url => <<>>}),
        {ok, EmptyX} = openai:copy(Empty, #{workload_identity => identity()}),
        url(EmptyX, <<"https://api.openai.com/v1">>),
        {ok, DirectEmptyX} = openai:copy(C, #{workload_identity => identity(), base_url => <<>>}),
        url(DirectEmptyX, <<"https://mtls.api.openai.com/v1">>),
        {ok, E} = openai:copy(X, #{data_residency => <<"eu">>}),
        url(E, <<"https://mtls-eu.api.openai.com/v1">>),
        {ok, Ordinary} = openai:copy(E, #{api_key => <<"fake">>}),
        url(Ordinary, <<"https://eu.api.openai.com/v1">>),
        {ok, Again} = openai:copy(Ordinary, #{workload_identity => identity()}),
        url(Again, <<"https://mtls-eu.api.openai.com/v1">>),
        {ok, Explicit} = openai:copy(Again, #{base_url => <<"https://example.invalid/v1">>}),
        {ok, Same} = openai:copy(Explicit, #{api_key => <<"fake">>}),
        url(Same, <<"https://example.invalid/v1">>),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai:copy(X, #{data_residency => <<"jp">>})
        ),
        url(C, <<"https://api.openai.com/v1">>)
    after
        ok = openai:close(C)
    end,
    lists:foreach(
        fun({Region, Expected}) ->
            {ok, R} = openai:new(#{workload_identity => identity(), data_residency => Region}),
            try
                url(R, Expected)
            after
                ok = openai:close(R)
            end
        end,
        [
            {<<"global">>, <<"https://mtls.api.openai.com/v1">>},
            {<<"us">>, <<"https://mtls-us.api.openai.com/v1">>},
            {<<"eu">>, <<"https://mtls-eu.api.openai.com/v1">>}
        ]
    ),
    true = os:putenv("OPENAI_BASE_URL", "https://env.invalid/v1"),
    {ok, Env} = openai:new(#{workload_identity => identity(), base_url => null}),
    try
        url(Env, <<"https://env.invalid/v1">>)
    after
        ok = openai:close(Env)
    end.

validation(_) ->
    lists:foreach(
        fun(Bad) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:new(#{workload_identity => Bad})
            )
        end,
        [
            (identity())#{provider => #{}},
            (identity())#{service_account_id := <<>>},
            (identity())#{refresh_buffer_seconds => -1},
            (identity())#{refresh_buffer_seconds => true},
            (identity())#{client_id => <<"fake">>}
        ]
    ),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        openai_auth:new(
            identity(),
            #{token_exchange_url => <<"https://local.invalid/oauth/token">>}
        )
    ).

exchange_replay(_) ->
    with_fixture(
        [token(<<"first">>), token(<<"second">>)],
        [step(401, <<"{}">>), step(200, <<"{}">>)],
        fun(C, _, _) ->
            ?assertMatch({ok, #{}}, probe(C, #{})),
            Exchange1 = observed(),
            API1 = observed(),
            Exchange2 = observed(),
            API2 = observed(),
            exchange(Exchange1),
            exchange(Exchange2),
            ?assertEqual(<<"Bearer first">>, maps:get(authorization, API1)),
            ?assertEqual(<<"Bearer second">>, maps:get(authorization, API2))
        end
    ).

protected_headers(_) ->
    with_fixture([], [], fun(C, _, _) ->
        lists:foreach(
            fun(Options) ->
                ?assertMatch({error, #{kind := invalid_argument}}, probe(C, Options))
            end,
            [
                #{headers => [{<<"Host">>, <<"foreign.invalid">>}]},
                #{headers => [{<<"X_API_KEY">>, <<"fake">>}]},
                #{headers => [{<<"Proxy-Authorization">>, <<"fake">>}]}
            ]
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai:get(
                C,
                <<"https://foreign.invalid/models">>,
                #{response_mode => json, headers => [{<<"Authorization">>, omit}]}
            )
        ),
        receive
            {fixture_request, _, _} -> error(unexpected_network)
        after 0 -> ok
        end
    end).

override_omission(_) ->
    with_fixture([], [step(200, <<"{}">>), step(302, <<"{}">>)], fun(C, _, _) ->
        ?assertMatch(
            {ok, #{}}, probe(C, #{headers => [{<<"Authorization">>, <<"Bearer explicit">>}]})
        ),
        ?assertEqual(<<"Bearer explicit">>, maps:get(authorization, observed())),
        ?assertMatch(
            {error, #{status := 302}}, probe(C, #{headers => [{<<"Authorization">>, omit}]})
        ),
        ?assertEqual(undefined, maps:get(authorization, observed()))
    end).

token_validation(_) ->
    lists:foreach(
        fun(Data) ->
            with_fixture([step(200, json:encode(Data))], [], fun(C, _, _) ->
                ?assertMatch({error, #{kind := credential_provider_failed}}, probe(C, #{})),
                exchange(observed())
            end)
        end,
        [
            #{<<"access_token">> => <<"bad token">>, <<"expires_in">> => 3600},
            #{<<"access_token">> => <<"valid">>, <<"expires_in">> => true},
            #{<<"access_token">> => <<"valid">>, <<"expires_in">> => 0},
            #{
                <<"access_token">> => <<"valid">>,
                <<"expires_in">> => 3600,
                <<"token_type">> => <<"other">>
            }
        ]
    ).

exchange_retries(_) ->
    with_fixture([step(429, <<"{}">>)], [], fun(C, _, _) ->
        {ok, RetryClient} = openai:copy(C, #{max_retries => 2}),
        {ok, Limited} = openai:rate_limit_retry_budget(RetryClient, 0, #{}),
        ?assertMatch(
            {error, #{kind := credential_provider_failed, status := 429}}, probe(Limited, #{})
        ),
        exchange(observed())
    end),
    Retry = #{
        response => #{
            status => 503, headers => #{<<"retry-after-ms">> => <<"0">>}, body => <<"{}">>
        }
    },
    with_fixture([Retry, Retry, token(<<"after-retry">>)], [step(200, <<"{}">>)], fun(C, _, _) ->
        {ok, Retries} = openai:copy(C, #{max_retries => 2}),
        ?assertMatch({ok, #{}}, probe(Retries, #{max_retries => 0})),
        lists:foreach(
            fun(_) ->
                exchange(observed())
            end,
            [1, 2, 3]
        ),
        ?assertEqual(<<"Bearer after-retry">>, maps:get(authorization, observed()))
    end).

transient_refresh(_) ->
    with_fixture(
        [token(<<"retained">>), step(503, <<"{}">>)],
        lists:duplicate(2, step(200, <<"{}">>)),
        fun(C, Pid, _) ->
            ?assertMatch({ok, #{}}, probe(C, #{max_retries => 0})),
            exchange(observed()),
            _ = observed(),
            _ = sys:replace_state(Pid, fun(S) ->
                Cache = maps:get(auth, S),
                Views = maps:map(
                    fun(_, E) ->
                        E#{refresh := erlang:monotonic_time(millisecond) - 1}
                    end,
                    maps:get(views, Cache)
                ),
                S#{auth := Cache#{views := Views}}
            end),
            ?assertMatch({ok, #{}}, probe(C, #{max_retries => 0})),
            exchange(observed()),
            ?assertEqual(<<"Bearer retained">>, maps:get(authorization, observed()))
        end
    ).

cancel_backoff(_) ->
    Retry = #{
        response => #{status => 503, headers => #{<<"retry-after">> => <<"60">>}, body => <<"{}">>}
    },
    with_fixture([Retry], [], fun(C, Pid, _) ->
        Parent = self(),
        Ref = make_ref(),
        {Caller, M} = spawn_monitor(fun() ->
            Parent !
                {done, self(),
                    openai_http:request(
                        C,
                        #{ref => Ref, method => get, path => <<"/models">>},
                        #{max_retries => 2}
                    )}
        end),
        exchange(observed()),
        ok = openai_http:cancel(C, Ref),
        receive
            {done, Caller, Result} -> ?assertMatch({error, #{kind := cancelled}}, Result)
        after 3000 -> error(cancel_timeout)
        end,
        down(Caller, M),
        {ok, Config} = openai_client:config(C),
        ?assertEqual(null, maps:get(total_timeout_ms, Config, null)),
        ?assertEqual(#{}, maps:get(requests, sys:get_state(Pid)))
    end).

ambient_headers(_) ->
    true = os:putenv("OPENAI_CUSTOM_HEADERS", "Authorization: Bearer ambient\nX-Custom: fake"),
    {ok, C} = openai:new(#{api_key => <<"fake">>}),
    try
        {ok, X} = openai:copy(C, #{workload_identity => identity()}),
        {ok, Config} = openai_client:config(X),
        ?assertEqual(
            false,
            lists:any(
                fun({K, _}) ->
                    string:lowercase(K) =:= <<"authorization">>
                end,
                maps:get(default_headers, Config)
            )
        ),
        {ok, Explicit} = openai:copy(C, #{
            workload_identity => identity(),
            default_headers => [{<<"Authorization">>, <<"Bearer caller">>}]
        }),
        {ok, E} = openai_client:config(Explicit),
        ?assertEqual(
            <<"Bearer caller">>,
            proplists:get_value(<<"Authorization">>, maps:get(default_headers, E))
        )
    after
        ok = openai:close(C)
    end.

identity() ->
    #{type => x509, identity_provider_id => <<"idp_fake">>, service_account_id => <<"sa_fake">>}.

retry_hints(_) ->
    Response = fun(Status, Headers) ->
        {ok, #{
            status => Status,
            headers => Headers,
            body => <<>>,
            trailers => []
        }}
    end,
    lists:foreach(
        fun({Headers, Expected}) ->
            ?assertEqual(Expected, openai_x509:retry_delay(Response(503, Headers), 0, 0))
        end,
        [
            {[], {retry, 500}},
            {[{<<"retry-after-ms">>, <<"0">>}], {retry, 0}},
            {[{<<"retry-after-ms">>, <<"0.1">>}], {retry, 1}},
            {[{<<"retry-after-ms">>, <<"120000">>}], {retry, 120000}},
            {[{<<"retry-after-ms">>, <<"120001">>}], stop},
            {[{<<"retry-after-ms">>, <<"inf">>}, {<<"retry-after">>, <<"0">>}], stop},
            {[{<<"retry-after-ms">>, <<"-1">>}, {<<"retry-after">>, <<"1">>}], {retry, 1000}},
            {[{<<"retry-after-ms">>, <<"nan">>}, {<<"retry-after">>, <<"2">>}], {retry, 2000}},
            {[{<<"retry-after">>, <<"Thu, 01 Jan 1970 00:00:01 GMT">>}], {retry, 1000}}
        ]
    ),
    lists:foreach(
        fun(Status) ->
            ?assertEqual(
                stop,
                openai_x509:retry_delay(
                    Response(Status, [{<<"x-should-retry">>, <<"true">>}]), 0, 0
                )
            )
        end,
        [400, 401, 403]
    ),
    ?assertEqual(
        stop, openai_x509:retry_delay(Response(503, [{<<"x-should-retry">>, <<"false">>}]), 0, 0)
    ),
    ?assertEqual({retry, 8000}, openai_x509:retry_delay(Response(503, []), 5, 0)).

client_cert_exchange(_) ->
    with_fixture([token(<<"cert-token">>)], [step(200, <<"{}">>)], true, fun(C, _, _) ->
        ?assertMatch({ok, #{}}, probe(C, #{})),
        exchange(observed()),
        ?assertEqual(<<"Bearer cert-token">>, maps:get(authorization, observed()))
    end).

probe(C, Options) ->
    openai:get(C, <<"/models">>, Options#{response_mode => json}).

url(C, Expected) ->
    {ok, Config} = openai_client:config(C),
    ?assertEqual(Expected, maps:get(base_url, Config)).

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

exchange(Info) ->
    ?assertEqual(<<"/oauth/token">>, maps:get(path, Info)),
    ?assertEqual(undefined, maps:get(authorization, Info)),
    ?assert(
        lists:member(
            maps:get(<<"host">>, maps:get(headers, Info)),
            [<<"mtls.auth.openai.com">>, <<"mtls.auth.openai.com:443">>]
        )
    ),
    ?assertEqual(
        #{
            <<"grant_type">> => <<"urn:ietf:params:oauth:grant-type:token-exchange">>,
            <<"subject_token_type">> => <<"urn:openai:params:oauth:token-type:x509">>,
            <<"identity_provider_id">> => <<"idp_fake">>,
            <<"service_account_id">> => <<"sa_fake">>
        },
        json:decode(maps:get(body, Info))
    ).

observed() ->
    receive
        {fixture_request, _, Info} ->
            Info;
        {fixture_connect, _, true} ->
            observed();
        {fixture_connect, _, false} ->
            error(proxy_authority_or_credentials);
        {done, _, {error, Fault}} ->
            error({premature_request_failure, maps:with([kind, message, phase], Fault)})
    after 4000 -> error(missing_request)
    end.

with_fixture(Tokens, API, Fun) ->
    with_fixture(Tokens, API, false, Fun).

with_fixture(Tokens, API, ClientCert, Fun) ->
    F = openai_https_fixture:start(#{
        observer => self(),
        client_auth => ClientCert,
        dns_names => ["localhost", "mtls.auth.openai.com"],
        routes => #{<<"/oauth/token">> => Tokens, <<"/v1/models">> => API}
    }),
    Proxy = openai_https_fixture:start(#{
        observer => self(),
        proxy => #{
            target => maps:get(url, F),
            authorities => [<<"mtls.auth.openai.com:443">>, authority(maps:get(url, F))]
        }
    }),
    {TLS, TLSDir} = client_tls(F, ClientCert),
    try
        Before = children(),
        {ok, C} = openai:new(#{
            workload_identity => identity(),
            base_url => <<(maps:get(url, F))/binary, "v1">>,
            tls => TLS,
            trust_env => false,
            proxy => #{url => maps:get(url, Proxy), tls => #{cacerts => maps:get(cacerts, Proxy)}},
            max_retries => 0
        }),
        [Pid] = children() -- Before,
        M = monitor(process, Pid),
        try
            _ = Fun(C, Pid, F),
            ok = openai_https_fixture:assert_complete(F)
        after
            ok = openai:close(C),
            down(Pid, M)
        end
    after
        ok = openai_https_fixture:stop(Proxy),
        ok = openai_https_fixture:stop(F),
        case TLSDir of
            undefined -> ok;
            _ -> ok = file:del_dir_r(TLSDir)
        end
    end.

client_tls(F, false) ->
    {#{cacerts => maps:get(cacerts, F)}, undefined};
client_tls(F, true) ->
    Dir = filename:join(
        "_checkout/tmp", "x509-cert-" ++ integer_to_list(erlang:unique_integer([positive]))
    ),
    Cert = filename:join(Dir, "cert.pem"),
    Key = filename:join(Dir, "key.pem"),
    ok = filelib:ensure_dir(Cert),
    TLS = maps:get(tls, F),
    {Type, DER} = proplists:get_value(key, TLS),
    ok = file:write_file(
        Cert,
        public_key:pem_encode([
            {'Certificate', proplists:get_value(cert, TLS), not_encrypted}
        ])
    ),
    ok = file:write_file(Key, public_key:pem_encode([{Type, DER, not_encrypted}])),
    {
        #{
            cacerts => maps:get(cacerts, F),
            certfile => list_to_binary(Cert),
            keyfile => list_to_binary(Key)
        },
        Dir
    }.

authority(URL) ->
    #{host := Host, port := Port} = uri_string:parse(URL),
    <<Host/binary, ":", (integer_to_binary(Port))/binary>>.

children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].

down(Pid, M) ->
    receive
        {'DOWN', M, process, Pid, _} -> ok
    after 3000 -> error(cleanup_unconfirmed)
    end.
