%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_http_SUITE).

-moduledoc "Buffered HTTP transport tests against the shared Cowboy HTTPS fixture.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    client_query/1,
    client_query_presence/1,
    client_query_invalid/1,
    client_headers/1,
    organization/1,
    project/1,
    data_residency/1,
    authorization_layers/1,
    no_redirect_following/1,
    absolute_urls/1,
    absolute_origin_rejection/1,
    client_headers_environment/1,
    client_headers_invalid/1,
    binary_credentials/1,
    credential_provider/1,
    credential_failures/1,
    credential_timeout/1,
    credential_cancel/1,
    credential_close/1,
    credential_driver_crash/1,
    credential_owner_death/1,
    captures_and_credentials/1,
    target_and_body/1,
    serialization_wire/1,
    get_content_type/1,
    escaped_path_wire/1,
    base_url_paths/1,
    serialization_rejection/1,
    empty_and_trailers/1,
    validation/1,
    actual_body_limit/1,
    request_capacity/1,
    request_cleanup_capacity/1,
    overall_deadline/1,
    duplicate_reference/1,
    cancellation/1,
    cancel_before_ready/1,
    deadline_before_ready/1,
    owner_death/1,
    driver_death/1,
    client_close/1,
    coordinator_crash/1,
    application_shutdown/1,
    root_failure/1,
    concurrent_isolation/1,
    late_stream_messages/1,
    cleanup_budget/1,
    disconnected_and_close/1,
    raw_status_bodies/1
]).

%% Expected account identity headers; undefined means absent on the wire.
-type account_headers() :: #{organization := binary() | undefined, project := binary() | undefined}.

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        client_query,
        client_query_presence,
        client_query_invalid,
        client_headers,
        organization,
        project,
        data_residency,
        authorization_layers,
        no_redirect_following,
        absolute_urls,
        absolute_origin_rejection,
        client_headers_environment,
        client_headers_invalid,
        binary_credentials,
        credential_provider,
        credential_failures,
        credential_timeout,
        credential_cancel,
        credential_close,
        credential_driver_crash,
        credential_owner_death,
        captures_and_credentials,
        target_and_body,
        serialization_wire,
        get_content_type,
        escaped_path_wire,
        base_url_paths,
        serialization_rejection,
        empty_and_trailers,
        validation,
        actual_body_limit,
        request_capacity,
        request_cleanup_capacity,
        overall_deadline,
        duplicate_reference,
        cancellation,
        cancel_before_ready,
        deadline_before_ready,
        owner_death,
        driver_death,
        client_close,
        coordinator_crash,
        application_shutdown,
        root_failure,
        concurrent_isolation,
        late_stream_messages,
        cleanup_budget,
        disconnected_and_close,
        raw_status_bodies
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        data_dir => proplists:get_value(data_dir, Config)
    }),
    Before = children(),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-test-key">>,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>
    }),
    [Coordinator] = children() -- Before,
    [{client, Client}, {coordinator, Coordinator}, {fixture, Fixture} | Config].

end_per_testcase(_, Config) ->
    _ = openai:close(client(Config)),
    ok = openai_https_fixture:stop(proplists:get_value(fixture, Config)),
    _ = application:stop(openai),
    ok.

client_query(Config) ->
    {ok, C} = query_client(
        #{
            <<"filter">> => #{<<"old">> => <<"gone">>, <<"keep">> => <<"also-gone">>},
            <<"tag">> => [<<"default1">>, <<"default2">>],
            <<"base">> => <<"keep">>
        },
        Config
    ),
    try
        ?assertEqual(
            <<"base=keep&filter%5Bkeep%5D=also-gone&filter%5Bold%5D=gone&tag%5B%5D=default1&tag%5B%5D=default2">>,
            query_request(C, #{}, Config)
        ),
        {ok, Merged} = openai:with_options(C, #{
            default_query => #{
                <<"filter">> => #{<<"new">> => <<"only">>}
            }
        }),
        ?assertEqual(
            <<"base=keep&filter%5Bnew%5D=only&tag%5B%5D=default1&tag%5B%5D=default2">>,
            query_request(Merged, #{}, Config)
        ),
        ?assertEqual(
            <<"base=keep&filter%5Brequest%5D=only&tag%5B%5D=r1&tag%5B%5D=r2">>,
            query_request(
                C,
                #{
                    <<"filter">> => #{<<"request">> => <<"only">>},
                    <<"tag">> => [<<"r1">>, <<"r2">>]
                },
                Config
            )
        ),
        ?assertEqual(
            <<"base=keep&filter%5Brequest%5D=only&tag=r1&middle=x&tag=r2">>,
            query_request(
                C,
                [
                    {<<"filter">>, #{<<"request">> => <<"only">>}},
                    {<<"tag">>, <<"r1">>},
                    {<<"middle">>, <<"x">>},
                    {<<"tag">>, <<"r2">>}
                ],
                Config
            )
        ),
        {ok, Reset} = openai:with_options(C, #{set_default_query => #{}}),
        ?assertEqual(<<>>, query_request(Reset, #{}, Config)),
        {ok, Replaced} = openai:with_options(C, #{set_default_query => #{<<"new">> => <<"only">>}}),
        ?assertEqual(<<"new=only">>, query_request(Replaced, #{}, Config)),
        ?assertNotEqual(
            nomatch, binary:match(query_request(C, #{}, Config), <<"filter%5Bold%5D=gone">>)
        ),
        ?assertEqual(<<>>, query_request(client(Config), #{}, Config))
    after
        ok = openai:close(C)
    end.

client_query_presence(Config) ->
    {ok, C} = query_client(#{<<"x">> => <<"inherited">>, <<"keep">> => true}, Config),
    try
        lists:foreach(
            fun(V) ->
                ?assertEqual(<<"keep=true">>, query_request(C, #{<<"x">> => V}, Config)),
                ?assertEqual(<<"keep=true">>, query_request(C, [{<<"x">>, V}], Config)),
                {ok, D} = openai:with_options(C, #{default_query => #{<<"x">> => V}}),
                ?assertEqual(<<"keep=true">>, query_request(D, #{}, Config))
            end,
            [null, omit, [], #{}]
        ),
        ?assertEqual(
            <<"keep=true&x=inherited">>, query_request(C, #{<<"x">> => undefined}, Config)
        ),
        ?assertEqual(<<"keep=true&x=inherited">>, query_request(C, [{<<"x">>, undefined}], Config)),
        {ok, Inherited} = openai:with_options(C, #{default_query => #{<<"x">> => undefined}}),
        ?assertEqual(<<"keep=true&x=inherited">>, query_request(Inherited, #{}, Config)),
        ?assertEqual(
            <<"keep=true&x%5B%5D=one">>,
            query_request(
                C,
                #{<<"x">> => [null, <<"one">>, null], <<"nested">> => #{<<"null">> => null}},
                Config
            )
        )
    after
        ok = openai:close(C)
    end.

client_query_invalid(Config) ->
    lists:foreach(
        fun(Value) ->
            ?assertMatch({error, #{kind := invalid_argument}}, query_client(Value, Config)),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:with_options(client(Config), #{default_query => Value})
            ),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:with_options(client(Config), #{set_default_query => Value})
            )
        end,
        [
            [],
            #{invalid => <<"key">>},
            #{<<"x">> => [omit]},
            #{<<"x">> => #{<<"nested">> => undefined}}
        ]
    ),
    lists:foreach(
        fun({A, B}) ->
            R = (request(get, <<"/echo">>))#{query => [{<<"x">>, A}, {<<"x">>, B}]},
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_http:request(client(Config), R, options(Config))
            )
        end,
        [
            {omit, <<"value">>},
            {<<"value">>, omit},
            {undefined, <<"value">>},
            {<<"value">>, undefined},
            {omit, undefined},
            {omit, omit},
            {undefined, undefined}
        ]
    ),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        openai:with_options(client(Config), #{
            default_query => #{}, set_default_query => #{}
        })
    ),
    ?assertMatch(
        {error, #{kind := unsupported_option}},
        openai:new(#{api_key => <<"fake-key">>, set_default_query => #{}})
    ),
    no_credential_request().

query_client(Query, Config) ->
    F = proplists:get_value(fixture, Config),
    openai:new(#{
        api_key => <<"fake-test-key">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        default_query => Query
    }).

query_request(C, Query, Config) ->
    {ok, _} = openai_http:request(C, (request(get, <<"/echo">>))#{query => Query}, options(Config)),
    maps:get(query, observed()).

client_headers(Config) ->
    {ok, C} = headers_client(
        [
            {<<"X-Foo">>, <<"first">>},
            {<<"x-foo">>, <<"last">>},
            {<<"Accept">>, omit},
            {<<"X-Remove">>, <<"base">>}
        ],
        Config
    ),
    try
        Original = header_request(C, [], Config),
        ?assertEqual(<<"last">>, maps:get(<<"x-foo">>, Original)),
        ?assertEqual(<<"*/*">>, maps:get(<<"accept">>, Original)),
        {ok, Typed} = openai:with_options(C, #{
            default_headers => [
                {<<"Content-Type">>, <<"custom">>}
            ]
        }),
        {ok, _} = call(Typed, get, <<"/echo">>, Config),
        ?assertNot(maps:is_key(<<"content-type">>, maps:get(headers, observed()))),
        {ok, _} = openai_http:request(
            Typed,
            (request(post, <<"/echo">>))#{json => #{}, headers => [{<<"CONTENT-TYPE">>, omit}]},
            options(Config)
        ),
        ?assertNot(maps:is_key(<<"content-type">>, maps:get(headers, observed()))),
        {ok, Merged} = openai:with_options(C, #{
            default_headers => [
                {<<"X-Foo">>, <<"changed">>}, {<<"X-Bar">>, <<"added">>}
            ]
        }),
        MH = header_request(Merged, [], Config),
        ?assertEqual(<<"last">>, maps:get(<<"x-foo">>, MH)),
        ?assertEqual(<<"added">>, maps:get(<<"x-bar">>, MH)),
        RH = header_request(
            Merged,
            [
                {<<"X-FOO">>, <<"request">>}, {<<"X-BAR">>, omit}, {<<"Accept">>, undefined}
            ],
            Config
        ),
        ?assertEqual(<<"request">>, maps:get(<<"x-foo">>, RH)),
        ?assertNot(maps:is_key(<<"x-bar">>, RH)),
        ?assertEqual(<<"*/*">>, maps:get(<<"accept">>, RH)),
        {ok, Removed} = openai:with_options(C, #{
            default_headers => [
                {<<"X-FOO">>, omit}, {<<"X-REMOVE">>, omit}
            ]
        }),
        RemovedH = header_request(Removed, [], Config),
        ?assertNot(maps:is_key(<<"x-foo">>, RemovedH)),
        ?assertNot(maps:is_key(<<"x-remove">>, RemovedH)),
        {ok, Empty} = openai:with_options(C, #{set_default_headers => []}),
        EH = header_request(Empty, [], Config),
        ?assertNot(maps:is_key(<<"x-foo">>, EH)),
        ?assertEqual(<<"application/json">>, maps:get(<<"accept">>, EH)),
        {ok, Replaced} = openai:with_options(C, #{
            set_default_headers => [{<<"X-Foo">>, <<"replacement">>}]
        }),
        ?assertEqual(
            <<"replacement">>, maps:get(<<"x-foo">>, header_request(Replaced, [], Config))
        ),
        ?assertEqual(<<"last">>, maps:get(<<"x-foo">>, header_request(C, [], Config))),
        ?assertNot(maps:is_key(<<"x-bar">>, header_request(C, [], Config))),
        ?assertNot(maps:is_key(<<"x-foo">>, header_request(client(Config), [], Config)))
    after
        ok = openai:close(C)
    end.

client_headers_environment(Config) ->
    Saved = os:getenv("OPENAI_CUSTOM_HEADERS"),
    try
        true = os:putenv(
            "OPENAI_CUSTOM_HEADERS",
            "ignored\n X-Env : initial \nX-Colon: a:b\nX-Repeat: first\nX-Repeat: last"
        ),
        {ok, C} = headers_client([], Config),
        try
            H = header_request(C, [], Config),
            ?assertEqual(<<"initial">>, maps:get(<<"x-env">>, H)),
            ?assertEqual(<<"a:b">>, maps:get(<<"x-colon">>, H)),
            ?assertEqual(<<"last">>, maps:get(<<"x-repeat">>, H)),
            true = os:putenv("OPENAI_CUSTOM_HEADERS", "X-Env: changed\nX-New: added"),
            ?assertNot(maps:is_key(<<"x-new">>, header_request(C, [], Config))),
            {ok, Copy} = openai:with_options(C, #{}),
            CH = header_request(Copy, [], Config),
            ?assertEqual(<<"initial">>, maps:get(<<"x-env">>, CH)),
            ?assertEqual(<<"added">>, maps:get(<<"x-new">>, CH)),
            {ok, Reset} = openai:with_options(C, #{set_default_headers => []}),
            ?assertEqual(<<"changed">>, maps:get(<<"x-env">>, header_request(Reset, [], Config))),
            {ok, Explicit} = headers_client([{<<"X-Env">>, <<"explicit">>}], Config),
            try
                ?assertEqual(
                    <<"explicit">>, maps:get(<<"x-env">>, header_request(Explicit, [], Config))
                )
            after
                ok = openai:close(Explicit)
            end,
            true = os:putenv("OPENAI_CUSTOM_HEADERS", "Host: forbidden"),
            ?assertMatch({error, #{kind := invalid_argument}}, headers_client([], Config)),
            ?assertMatch({error, #{kind := invalid_argument}}, openai:with_options(C, #{})),
            true = os:unsetenv("OPENAI_CUSTOM_HEADERS"),
            {ok, ClearedEnv} = openai:with_options(C, #{set_default_headers => []}),
            ?assertNot(maps:is_key(<<"x-env">>, header_request(ClearedEnv, [], Config)))
        after
            ok = openai:close(C)
        end
    after
        case Saved of
            false -> true = os:unsetenv("OPENAI_CUSTOM_HEADERS");
            Value -> true = os:putenv("OPENAI_CUSTOM_HEADERS", Value)
        end
    end.

client_headers_invalid(Config) ->
    lists:foreach(
        fun(Value) ->
            ?assertMatch({error, #{kind := invalid_argument}}, headers_client(Value, Config)),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:with_options(client(Config), #{default_headers => Value})
            ),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:with_options(client(Config), #{set_default_headers => Value})
            )
        end,
        [
            #{},
            [{<<"bad name">>, <<"v">>}],
            [{<<"x-test">>, <<"bad\r\nvalue">>}],
            [{<<"Host">>, omit}],
            [{<<"X">>, null}],
            [malformed]
        ]
    ),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        openai:with_options(client(Config), #{
            default_headers => [], set_default_headers => []
        })
    ),
    ?assertMatch(
        {error, #{kind := unsupported_option}},
        openai:new(#{
            api_key => <<"fake-key">>, set_default_headers => []
        })
    ),
    no_credential_request().

absolute_urls(Config) ->
    F = proplists:get_value(fixture, Config),
    URL = maps:get(url, F),
    {ok, C} = openai:with_options(client(Config), #{
        base_url => <<URL/binary, "nested/base">>,
        default_query => #{<<"default">> => <<"yes">>}
    }),
    lists:foreach(
        fun({Path, Expected}) ->
            Absolute = <<URL/binary, Path/binary>>,
            {ok, _} = openai_http:request(
                C,
                (request(get, Absolute))#{
                    query => [{<<"tag">>, [<<"a">>, <<"b">>]}]
                },
                options(Config)
            ),
            Info = observed(),
            ?assertEqual(Expected, maps:get(path, Info)),
            ?assertEqual(<<"default=yes&tag%5B%5D=a&tag%5B%5D=b">>, maps:get(query, Info)),
            ?assert(maps:get(authorization, Info) =:= <<"Bearer fake-test-key">>)
        end,
        [
            {<<"v1/echo">>, <<"/v1/echo">>},
            {<<"echo/a%2Fb/%20">>, <<"/echo/a%2Fb/%20">>},
            {<<"/double//">>, <<"//double//">>},
            {<<"東京"/utf8>>, <<"/%E6%9D%B1%E4%BA%AC">>}
        ]
    ),
    Parent = self(),
    Ref = make_ref(),
    {ok, Callback} = openai:with_options(C, #{
        api_key => fun() ->
            Parent ! {url_key, Ref, self()},
            <<"fake-url-key">>
        end
    }),
    Upper = binary:replace(<<URL/binary, "v1/echo">>, <<"localhost">>, <<"LOCALHOST">>),
    {ok, _} = openai_http:request(Callback, request(get, Upper), options(Config)),
    Info = observed(),
    ?assertEqual(<<"/v1/echo">>, maps:get(path, Info)),
    ?assert(maps:get(authorization, Info) =:= <<"Bearer fake-url-key">>),
    receive
        {url_key, Ref, Worker} ->
            M = monitor(process, Worker),
            down(M, Worker)
    after 1000 -> error(url_provider_not_called)
    end,
    receive
        {url_key, Ref, _} -> error(extra_url_provider_call)
    after 0 -> ok
    end,
    {ok, _} = openai_http:request(C, request(get, <<"/relative">>), options(Config)),
    ?assertEqual(<<"/nested/base/relative">>, maps:get(path, observed())),
    Other = openai_https_fixture:start(#{observer => self()}),
    try
        OtherURL = maps:get(url, Other),
        {ok, OtherClient} = openai:with_options(C, #{base_url => <<OtherURL/binary, "base">>}),
        {ok, #{status := 200}} = openai_http:request(
            OtherClient,
            request(get, <<OtherURL/binary, "v1/echo">>),
            #{timeout_ms => 3000, cacerts => maps:get(cacerts, Other)}
        ),
        ?assertEqual(<<"/v1/echo">>, maps:get(path, observed()))
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(Other)
    end.

absolute_origin_rejection(Config) ->
    F = proplists:get_value(fixture, Config),
    URL = maps:get(url, F),
    Target = openai_https_fixture:start(#{routes => #{}, observer => self()}),
    Parent = self(),
    Ref = make_ref(),
    %% If rejection regresses, this provider blocks before any possible checkout.
    %% In particular the residency test must never connect to production.
    Provider = fun() ->
        Parent ! {forbidden_url_provider, Ref},
        receive
            return_key -> <<"fake-key">>
        end
    end,
    try
        {ok, C} = openai:with_options(client(Config), #{api_key => Provider}),
        Other = maps:get(url, Target),
        Bad = [
            <<Other/binary, "leaked">>,
            binary:replace(<<URL/binary, "v1/echo">>, <<"localhost">>, <<"127.0.0.1">>),
            binary:replace(<<URL/binary, "v1/echo">>, <<"https://">>, <<"http://">>),
            binary:replace(<<URL/binary, "v1/echo">>, <<"https://">>, <<"wss://">>),
            <<URL/binary, "v1/echo#part">>,
            <<URL/binary, "%2e%2e/echo">>
        ],
        {ok, Derived} = openai:with_options(C, #{base_url => <<Other/binary, "base">>}),
        {ok, Regional} = openai:with_options(C, #{data_residency => <<"eu">>}),
        lists:foreach(
            fun({Client, Paths}) ->
                lists:foreach(
                    fun(Path) ->
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            openai_http:request(
                                Client,
                                request(get, Path),
                                (options(Config))#{timeout_ms => 200}
                            )
                        ),
                        receive
                            {forbidden_url_provider, Ref} ->
                                error(url_provider_called_before_rejection)
                        after 0 -> ok
                        end
                    end,
                    Paths
                )
            end,
            [
                {C, Bad},
                {Derived, [<<URL/binary, "v1/echo">>]},
                {Regional, [<<URL/binary, "v1/echo">>]}
            ]
        ),
        {ok, RegionalConfig} = openai_client:config(Regional),
        {ok, RegionalRequest} = openai_request:prepare(
            request(get, <<"https://EU.api.openai.com:443/models">>)
        ),
        ?assertEqual(
            ok, openai_request:validate_origin(maps:get(base_url, RegionalConfig), RegionalRequest)
        ),
        settled(coordinator(Config)),
        ?assertEqual(#{}, maps:get(connections, state(coordinator(Config)))),
        lists:foreach(
            fun(Fixture) ->
                Metrics = maps:get(metrics, ranch:info(maps:get(listener, Fixture))),
                Accepted = [N || {{conns_sup, _, accept}, N} <- maps:to_list(Metrics)],
                ?assert(Accepted =/= []),
                ?assertEqual(0, lists:sum(Accepted))
            end,
            [F, Target]
        ),
        ok = openai_https_fixture:assert_complete(Target),
        no_credential_request()
    after
        ok = openai_https_fixture:stop(Target)
    end.

authorization_layers(Config) ->
    Saved = os:getenv("OPENAI_CUSTOM_HEADERS"),
    try
        lists:foreach(
            fun(Mode) ->
                lists:foreach(
                    fun(Row) ->
                        authorization_case(Mode, Row, Config)
                    end,
                    authorization_vectors()
                )
            end,
            [binary, callback, callback_error]
        )
    after
        restore_environment("OPENAI_CUSTOM_HEADERS", Saved)
    end.

authorization_vectors() ->
    [
        {[], [], "", automatic},
        {[{<<"Authorization">>, <<"Bearer client">>}], [], "", <<"Bearer client">>},
        {[{<<"authorization">>, <<"Bearer client">>}], [], "", <<"Bearer client">>},
        {[{<<"Authorization">>, omit}], [], "", missing_credentials},
        {[], [{<<"aUtHoRiZaTiOn">>, <<"Bearer request">>}], "", <<"Bearer request">>},
        {[], [{<<"AUTHORIZATION">>, omit}], "", undefined},
        {
            [{<<"authorization">>, <<"Bearer client">>}],
            [{<<"Authorization">>, omit}],
            "",
            undefined
        },
        {
            [{<<"Authorization">>, omit}],
            [{<<"authorization">>, <<"Bearer request">>}],
            "",
            <<"Bearer request">>
        },
        {
            [{<<"Authorization">>, <<"Bearer first">>}, {<<"authorization">>, <<"Bearer last">>}],
            [],
            "",
            <<"Bearer last">>
        },
        {
            [{<<"authorization">>, <<"Bearer first">>}, {<<"Authorization">>, <<"Bearer last">>}],
            [],
            "",
            <<"Bearer last">>
        },
        {
            [],
            [{<<"Authorization">>, <<"Bearer first">>}, {<<"authorization">>, <<"Bearer last">>}],
            "",
            <<"Bearer last">>
        },
        {
            [],
            [{<<"Authorization">>, <<"Bearer first">>}, {<<"authorization">>, omit}],
            "",
            undefined
        },
        {
            [],
            [{<<"Authorization">>, omit}, {<<"authorization">>, <<"Bearer last">>}],
            "",
            <<"Bearer last">>
        },
        {[], [], "Authorization: Bearer env", <<"Bearer env">>},
        {
            [{<<"Authorization">>, <<"Bearer client">>}],
            [],
            "authorization: Bearer env",
            <<"Bearer client">>
        },
        {
            [],
            [{<<"Authorization">>, <<"Bearer request">>}],
            "Authorization: Bearer env",
            <<"Bearer request">>
        },
        {
            [{<<"Authorization">>, <<"Bearer client">>}],
            [{<<"AUTHORIZATION">>, undefined}],
            "",
            <<"Bearer client">>
        },
        {
            [{<<"Authorization">>, undefined}],
            [{<<"authorization">>, undefined}],
            "Authorization: Bearer env",
            <<"Bearer env">>
        }
    ].

authorization_case(Mode, {Defaults, Extra, Environment, Expected0}, Config) ->
    true = os:putenv("OPENAI_CUSTOM_HEADERS", Environment),
    {ok, C} = headers_client(Defaults, Config),
    Ref = make_ref(),
    Parent = self(),
    Provider = fun() ->
        Parent ! {auth_provider, Ref, self()},
        case Mode of
            callback_error -> error(<<"private-auth-callback">>);
            _ -> <<"fake-resolved">>
        end
    end,
    try
        Key =
            case Mode of
                binary -> <<"fake-test-key">>;
                _ -> Provider
            end,
        {ok, Client} = openai:with_options(C, #{api_key => Key}),
        receive
            {auth_provider, Ref, _} -> error(eager_auth_provider)
        after 0 -> ok
        end,
        Result = openai_http:request(
            Client,
            (request(get, <<"/echo">>))#{headers => Extra},
            options(Config)
        ),
        case Mode of
            binary ->
                ok;
            _ ->
                receive
                    {auth_provider, Ref, Worker} ->
                        M = monitor(process, Worker),
                        down(M, Worker)
                after 1000 -> error(auth_provider_not_called)
                end
        end,
        receive
            {auth_provider, Ref, _} -> error(extra_auth_provider_call)
        after 0 -> ok
        end,
        case {Mode, Expected0} of
            {callback_error, _} ->
                ?assertEqual(
                    {error, #{
                        kind => credential_provider_failed,
                        message => <<"Credential provider failed">>
                    }},
                    Result
                ),
                no_credential_request();
            {_, missing_credentials} ->
                ?assertMatch({error, #{kind := missing_credentials}}, Result),
                no_credential_request();
            _ ->
                ?assertMatch({ok, #{status := 200}}, Result),
                Expected =
                    case {Mode, Expected0} of
                        {binary, automatic} -> <<"Bearer fake-test-key">>;
                        {callback, automatic} -> <<"Bearer fake-resolved">>;
                        _ -> Expected0
                    end,
                Info = observed(),
                %% Never print Authorization values on an assertion failure.
                ?assert(maps:get(authorization, Info) =:= Expected)
        end
    after
        ok = openai:close(C)
    end.

no_redirect_following(_) ->
    Target = openai_https_fixture:start(#{routes => #{}, observer => self()}),
    try
        Location = <<(maps:get(url, Target))/binary, "leaked">>,
        Steps = [
            #{
                response => #{
                    status => Status,
                    headers => #{<<"location">> => Location},
                    body => <<"not followed">>
                }
            }
         || Status <- [302, 307]
        ],
        Source = openai_https_fixture:start(#{
            routes => #{<<"/v1/redirect">> => Steps}, observer => self()
        }),
        try
            {ok, C} = openai:new(#{
                api_key => <<"fake-redirect-key">>,
                follow_redirects => false,
                base_url => <<(maps:get(url, Source))/binary, "v1">>
            }),
            try
                lists:foreach(
                    fun(Status) ->
                        {ok, R} = openai_http:request(
                            C,
                            request(get, <<"/redirect">>),
                            #{timeout_ms => 3000, cacerts => maps:get(cacerts, Source)}
                        ),
                        ?assertEqual(Status, maps:get(status, R)),
                        ?assertEqual(<<"not followed">>, maps:get(body, R)),
                        ?assertEqual(
                            Location, proplists:get_value(<<"location">>, maps:get(headers, R))
                        ),
                        Info = observed(),
                        ?assertEqual(<<"/v1/redirect">>, maps:get(path, Info)),
                        ?assert(maps:get(authorization, Info) =:= <<"Bearer fake-redirect-key">>)
                    end,
                    [302, 307]
                )
            after
                ok = openai:close(C)
            end,
            %% Driver/connection cleanup has completed; no background replay remains.
            ok = openai_https_fixture:assert_complete(Source),
            ok = openai_https_fixture:assert_complete(Target),
            Metrics = maps:get(metrics, ranch:info(maps:get(listener, Target))),
            Accepted = [N || {{conns_sup, _, accept}, N} <- maps:to_list(Metrics)],
            ?assert(Accepted =/= []),
            ?assertEqual(0, lists:sum(Accepted)),
            no_credential_request()
        after
            ok = openai_https_fixture:stop(Source)
        end
    after
        ok = openai_https_fixture:stop(Target)
    end.

data_residency(Config) ->
    C = client(Config),
    {ok, Regional} = openai:with_options(C, #{data_residency => <<"eu">>}),
    ?assertMatch(
        {ok, #{base_url := <<"https://eu.api.openai.com/v1">>}},
        openai_client:config(Regional)
    ),
    {ok, #{base_url := OriginalURL}} = openai_client:config(C),
    %% Use an explicit subsequent override for the real local outbound assertion.
    %% This does not test DNS/TLS routing to a regional production endpoint.
    {ok, Local} = openai:with_options(Regional, #{base_url => OriginalURL}),
    Payload = #{<<"message">> => <<"hello">>},
    {ok, _} = openai_http:request(
        Local,
        (request(post, <<"/echo">>))#{json => Payload},
        options(Config)
    ),
    Observed = observed(),
    ?assertEqual(<<"/v1/echo">>, maps:get(path, Observed)),
    ?assertEqual(Payload, json:decode(maps:get(body, Observed))),
    ?assertEqual(<<"Bearer fake-test-key">>, maps:get(authorization, Observed)),
    ?assertNot(
        lists:any(
            fun(Name) ->
                binary:match(Name, <<"residency">>) =/= nomatch
            end,
            maps:keys(maps:get(headers, Observed))
        )
    ),
    ?assertMatch(
        {ok, #{base_url := <<"https://eu.api.openai.com/v1">>}},
        openai_client:config(Regional)
    ).

project(Config) ->
    Names = ["OPENAI_ORG_ID", "OPENAI_PROJECT_ID", "OPENAI_CUSTOM_HEADERS"],
    Saved = [{Name, os:getenv(Name)} || Name <- Names],
    try
        lists:foreach(
            fun(Name) ->
                true = os:unsetenv(Name)
            end,
            Names
        ),
        project_environment(Config),
        true = os:putenv("OPENAI_ORG_ID", "org-env"),
        true = os:putenv("OPENAI_PROJECT_ID", "proj-env"),
        project_values(Config),
        project_headers(Config),
        project_invalid(Config)
    after
        lists:foreach(
            fun({Name, Value}) ->
                restore_environment(Name, Value)
            end,
            Saved
        )
    end.

project_environment(Config) ->
    {ok, C} = organization_client(#{}, Config),
    try
        assert_identities(C, [], #{organization => undefined, project => undefined}, Config),
        lists:foreach(
            fun(Value) ->
                {ok, Copy} = openai:with_options(C, #{project => Value}),
                assert_identities(
                    Copy, [], #{organization => undefined, project => undefined}, Config
                )
            end,
            [null, undefined, omit, <<>>]
        ),
        true = os:putenv("OPENAI_PROJECT_ID", "proj-first"),
        {ok, ProjectOnly} = openai:with_options(C, #{}),
        assert_identities(
            ProjectOnly, [], #{organization => undefined, project => <<"proj-first">>}, Config
        ),
        true = os:putenv("OPENAI_ORG_ID", "org-second"),
        true = os:putenv("OPENAI_PROJECT_ID", "proj-second"),
        {ok, Copy} = openai:with_options(ProjectOnly, #{}),
        assert_identities(
            Copy, [], #{organization => <<"org-second">>, project => <<"proj-first">>}, Config
        ),
        assert_identities(C, [], #{organization => undefined, project => undefined}, Config),
        true = os:unsetenv("OPENAI_PROJECT_ID"),
        {ok, OrgOnly} = openai:with_options(C, #{}),
        true = os:putenv("OPENAI_ORG_ID", "org-third"),
        true = os:putenv("OPENAI_PROJECT_ID", "proj-third"),
        {ok, Both} = openai:with_options(OrgOnly, #{}),
        assert_identities(
            Both, [], #{organization => <<"org-second">>, project => <<"proj-third">>}, Config
        ),
        true = os:putenv("OPENAI_PROJECT_ID", ""),
        {ok, EmptyProject} = openai:with_options(OrgOnly, #{}),
        assert_identities(
            EmptyProject, [], #{organization => <<"org-second">>, project => <<>>}, Config
        )
    after
        ok = openai:close(C)
    end.

project_values(Config) ->
    lists:foreach(
        fun({Value, Expected}) ->
            {ok, C} = organization_client(
                #{organization => <<"org-fixed">>, project => Value}, Config
            ),
            try
                assert_identities(
                    C, [], #{organization => <<"org-fixed">>, project => Expected}, Config
                ),
                {ok, LowerProject} = openai:with_options(C, #{
                    default_headers => [{<<"openai-project">>, <<"custom">>}]
                }),
                assert_identities(
                    LowerProject,
                    [],
                    #{organization => <<"org-fixed">>, project => Expected},
                    Config
                ),
                lists:foreach(
                    fun(Inherit) ->
                        {ok, Copy} = openai:with_options(C, #{project => Inherit}),
                        assert_identities(
                            Copy,
                            [],
                            #{organization => <<"org-fixed">>, project => Expected},
                            Config
                        )
                    end,
                    [null, undefined, omit, <<>>]
                ),
                {ok, ChangedProject} = openai:with_options(C, #{project => <<"proj-new">>}),
                {ok, ChangedOrg} = openai:with_options(C, #{organization => <<"org-new">>}),
                assert_identities(
                    ChangedProject,
                    [],
                    #{organization => <<"org-fixed">>, project => <<"proj-new">>},
                    Config
                ),
                assert_identities(
                    ChangedOrg, [], #{organization => <<"org-new">>, project => Expected}, Config
                ),
                assert_identities(
                    C, [], #{organization => <<"org-fixed">>, project => Expected}, Config
                )
            after
                ok = openai:close(C)
            end
        end,
        [
            {<<"proj-explicit">>, <<"proj-explicit">>},
            {<<>>, <<>>},
            {omit, undefined},
            {null, <<"proj-env">>},
            {undefined, <<"proj-env">>}
        ]
    ).

project_headers(Config) ->
    {ok, C} = organization_client(
        #{organization => <<"org-base">>, project => <<"proj-base">>}, Config
    ),
    try
        lists:foreach(
            fun({Headers, Org, Project}) ->
                {ok, Copy} = openai:with_options(C, #{default_headers => Headers}),
                assert_identities(Copy, [], #{organization => Org, project => Project}, Config),
                assert_identities(
                    Copy,
                    [
                        {<<"OPENAI-PROJECT">>, <<"proj-request">>},
                        {<<"openai-organization">>, omit}
                    ],
                    #{organization => undefined, project => <<"proj-request">>},
                    Config
                ),
                assert_identities(
                    Copy,
                    [
                        {<<"OpenAI-Project">>, omit},
                        {<<"OPENAI-ORGANIZATION">>, <<"org-request">>}
                    ],
                    #{organization => <<"org-request">>, project => undefined},
                    Config
                ),
                assert_identities(
                    Copy,
                    [{<<"OpenAI-Project">>, undefined}],
                    #{organization => Org, project => Project},
                    Config
                )
            end,
            [
                {
                    [
                        {<<"OpenAI-Organization">>, <<"org-custom">>},
                        {<<"OpenAI-Project">>, <<"proj-custom">>}
                    ],
                    <<"org-custom">>,
                    <<"proj-custom">>
                },
                {
                    [
                        {<<"openai-organization">>, <<"org-custom">>},
                        {<<"openai-project">>, <<"proj-custom">>}
                    ],
                    <<"org-base">>,
                    <<"proj-base">>
                },
                {
                    [
                        {<<"OpenAI-Project">>, <<"proj-first">>},
                        {<<"openai-project">>, <<"proj-last">>}
                    ],
                    <<"org-base">>,
                    <<"proj-last">>
                },
                {
                    [
                        {<<"openai-project">>, <<"proj-first">>},
                        {<<"OpenAI-Project">>, <<"proj-last">>}
                    ],
                    <<"org-base">>,
                    <<"proj-last">>
                },
                {[{<<"OpenAI-Project">>, omit}], <<"org-base">>, undefined}
            ]
        ),
        true = os:putenv(
            "OPENAI_CUSTOM_HEADERS", "OpenAI-Project: proj-env-custom\nopenai-organization: ignored"
        ),
        {ok, Env} = openai:with_options(C, #{}),
        assert_identities(
            Env, [], #{organization => <<"org-base">>, project => <<"proj-env-custom">>}, Config
        )
    after
        ok = openai:close(C),
        true = os:unsetenv("OPENAI_CUSTOM_HEADERS")
    end.

project_invalid(Config) ->
    lists:foreach(
        fun(Value) ->
            ?assertEqual(
                {error, #{kind => invalid_argument, message => <<"Invalid Client option value">>}},
                organization_client(#{project => Value}, Config)
            ),
            ?assertEqual(
                {error, #{kind => invalid_argument, message => <<"Invalid Client option value">>}},
                openai:with_options(client(Config), #{project => Value})
            )
        end,
        [42, false, [], #{}, <<0>>, <<"private\r\nproject">>, <<255>>]
    ),
    true = os:putenv("OPENAI_PROJECT_ID", "invalid\nproject"),
    ?assertEqual(
        {error, #{kind => invalid_argument, message => <<"Invalid organization or project value">>}},
        organization_client(#{}, Config)
    ),
    {ok, C} = organization_client(#{project => <<"proj-explicit">>}, Config),
    try
        {ok, Copy} = openai:with_options(C, #{}),
        assert_identities(
            Copy, [], #{organization => <<"org-env">>, project => <<"proj-explicit">>}, Config
        )
    after
        ok = openai:close(C)
    end,
    no_credential_request().

-spec assert_identities(openai:client(), openai_request:headers(), account_headers(), list()) -> ok.
assert_identities(C, Extra, #{organization := Org, project := Project}, Config) ->
    Headers = header_request(C, Extra, Config),
    ?assertEqual({Org, Project}, {
        maps:get(<<"openai-organization">>, Headers, undefined),
        maps:get(<<"openai-project">>, Headers, undefined)
    }).

organization(Config) ->
    Saved = os:getenv("OPENAI_ORG_ID"),
    SavedHeaders = os:getenv("OPENAI_CUSTOM_HEADERS"),
    try
        true = os:unsetenv("OPENAI_ORG_ID"),
        true = os:unsetenv("OPENAI_CUSTOM_HEADERS"),
        organization_cases(Config)
    after
        restore_environment("OPENAI_ORG_ID", Saved),
        restore_environment("OPENAI_CUSTOM_HEADERS", SavedHeaders)
    end.

organization_cases(Config) ->
    {ok, Empty} = organization_client(#{}, Config),
    try
        ?assertEqual(undefined, organization_header(Empty, [], Config)),
        ?assertEqual(
            <<"request">>,
            organization_header(
                Empty,
                [{<<"OpenAI-Organization">>, <<"request">>}],
                Config
            )
        ),
        lists:foreach(
            fun(Value) ->
                {ok, Inherited} = openai:with_options(Empty, #{organization => Value}),
                ?assertEqual(undefined, organization_header(Inherited, [], Config))
            end,
            [null, undefined, omit, <<>>]
        ),
        true = os:putenv("OPENAI_ORG_ID", "org-env"),
        {ok, Copy} = openai:with_options(Empty, #{}),
        ?assertEqual(<<"org-env">>, organization_header(Copy, [], Config)),
        ?assertEqual(undefined, organization_header(Empty, [], Config)),
        lists:foreach(
            fun(Value) ->
                {ok, C} = organization_client(#{organization => Value}, Config),
                try
                    ?assertEqual(<<"org-env">>, organization_header(C, [], Config))
                after
                    ok = openai:close(C)
                end
            end,
            [null, undefined]
        ),
        organization_values(Config),
        true = os:putenv("OPENAI_ORG_ID", "org-env"),
        true = os:putenv("OPENAI_CUSTOM_HEADERS", "OpenAI-Organization: env-custom"),
        {ok, Canonical} = openai:with_options(Copy, #{}),
        ?assertEqual(<<"env-custom">>, organization_header(Canonical, [], Config)),
        true = os:putenv("OPENAI_CUSTOM_HEADERS", "openai-organization: env-custom"),
        {ok, Lower} = openai:with_options(Copy, #{}),
        ?assertEqual(<<"org-env">>, organization_header(Lower, [], Config))
    after
        ok = openai:close(Empty)
    end.

organization_values(Config) ->
    lists:foreach(
        fun({Value, Expected}) ->
            {ok, C} = organization_client(#{organization => Value}, Config),
            try
                ?assertEqual(Expected, organization_header(C, [], Config)),
                lists:foreach(
                    fun(Inherit) ->
                        {ok, Copy} = openai:with_options(C, #{organization => Inherit}),
                        ?assertEqual(Expected, organization_header(Copy, [], Config))
                    end,
                    [null, undefined, omit, <<>>]
                ),
                {ok, Replaced} = openai:with_options(C, #{organization => <<"org-new">>}),
                ?assertEqual(<<"org-new">>, organization_header(Replaced, [], Config)),
                ?assertEqual(Expected, organization_header(C, [], Config)),
                ?assertEqual(
                    <<"request">>,
                    organization_header(
                        C,
                        [{<<"OPENAI-ORGANIZATION">>, <<"request">>}],
                        Config
                    )
                ),
                ?assertEqual(
                    undefined,
                    organization_header(
                        C,
                        [{<<"openai-organization">>, omit}],
                        Config
                    )
                ),
                organization_casing(C, Expected, Config)
            after
                ok = openai:close(C)
            end
        end,
        [{<<"org-explicit">>, <<"org-explicit">>}, {<<>>, <<>>}, {omit, undefined}]
    ),
    lists:foreach(
        fun(Value) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                organization_client(#{organization => Value}, Config)
            ),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:with_options(client(Config), #{organization => Value})
            )
        end,
        [42, false, [], #{}, <<"private\r\nvalue">>, <<255>>]
    ),
    true = os:putenv("OPENAI_ORG_ID", "invalid\norganization"),
    ?assertMatch({error, #{kind := invalid_argument}}, organization_client(#{}, Config)).

organization_casing(C, Expected, Config) ->
    {ok, Canonical} = openai:with_options(C, #{
        default_headers => [{<<"OpenAI-Organization">>, <<"custom">>}]
    }),
    ?assertEqual(<<"custom">>, organization_header(Canonical, [], Config)),
    {ok, Lower} = openai:with_options(C, #{
        default_headers => [{<<"openai-organization">>, <<"custom">>}]
    }),
    ?assertEqual(Expected, organization_header(Lower, [], Config)),
    {ok, Both} = openai:with_options(Canonical, #{
        default_headers => [{<<"openai-organization">>, <<"later">>}]
    }),
    ?assertEqual(<<"later">>, organization_header(Both, [], Config)),
    {ok, Reversed} = openai:with_options(Lower, #{
        default_headers => [{<<"OpenAI-Organization">>, <<"later">>}]
    }),
    ?assertEqual(<<"later">>, organization_header(Reversed, [], Config)),
    ?assertEqual(
        Expected,
        organization_header(
            C,
            [{<<"OPENAI-ORGANIZATION">>, undefined}],
            Config
        )
    ),
    {ok, Removed} = openai:with_options(C, #{
        default_headers => [{<<"OpenAI-Organization">>, omit}]
    }),
    ?assertEqual(undefined, organization_header(Removed, [], Config)).

organization_client(Options, Config) ->
    F = proplists:get_value(fixture, Config),
    openai:new(Options#{
        api_key => <<"fake-test-key">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>
    }).

organization_header(C, Headers, Config) ->
    maps:get(<<"openai-organization">>, header_request(C, Headers, Config), undefined).

restore_environment(Name, false) ->
    true = os:unsetenv(Name);
restore_environment(Name, Value) ->
    true = os:putenv(Name, Value).

headers_client(Headers, Config) ->
    F = proplists:get_value(fixture, Config),
    openai:new(#{
        api_key => <<"fake-test-key">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        default_headers => Headers
    }).

header_request(C, Extra, Config) ->
    {ok, _} = openai_http:request(
        C, (request(post, <<"/echo">>))#{headers => Extra}, options(Config)
    ),
    maps:get(headers, observed()).

binary_credentials(Config) ->
    R = request(get, <<"/hold">>),
    H = asynchronous(client(Config), R, options(Config)),
    _ = observed(),
    C = coordinator(Config),
    #{pid := Driver} = maps:get(maps:get(ref, R), maps:get(requests, state(C))),
    %% Credential workers are linked to their driver; binary keys need none.
    ?assertEqual({links, [C]}, process_info(Driver, links)),
    ?assertEqual(ok, openai_http:cancel(client(Config), maps:get(ref, R))),
    ?assertMatch({error, #{kind := cancelled}}, result(H)),
    ?assertEqual([], mailbox(H)),
    finish(H).

credential_provider(Config) ->
    Parent = self(),
    Provider = fun() ->
        Parent ! {credential_started, self()},
        receive
            {key, Key} -> Key
        end
    end,
    {ok, Base} = openai:new(#{api_key => Provider}),
    ok = openai:close(Base),
    {ok, Initial} = openai:with_options(client(Config), #{api_key => Provider}),
    {ok, Derived} = openai:with_options(Initial, #{api_key => undefined}),
    receive
        {credential_started, _} -> error(eager_provider)
    after 0 -> ok
    end,
    lists:foreach(
        fun(Key) ->
            H = asynchronous(Derived, request(get, <<"/echo">>), options(Config)),
            Worker = credential_started(),
            M = monitor(process, Worker),
            Worker ! {key, Key},
            ?assertMatch({ok, #{status := 200}}, result(H)),
            down(M, Worker),
            Info = observed(),
            %% Compare without including credential values in assertion diagnostics.
            ?assert(maps:get(authorization, Info) =:= <<"Bearer ", Key/binary>>),
            ?assertEqual([], mailbox(H)),
            finish(H)
        end,
        [<<"first-fake-key">>, <<"second-fake-key">>]
    ).

credential_failures(Config) ->
    Parent = self(),
    lists:foreach(
        fun(Failure) ->
            Provider = fun() ->
                Parent ! {credential_started, self()},
                receive
                    {fail, error} -> error(<<"secret-exception">>);
                    {fail, exit} -> exit(<<"secret-exit">>);
                    {fail, kill} -> exit(self(), kill);
                    {value, Value} -> Value
                end
            end,
            {ok, C} = openai:with_options(client(Config), #{api_key => Provider}),
            H = asynchronous(C, request(get, <<"/echo">>), options(Config)),
            Worker = credential_started(),
            WorkerM = monitor(process, Worker),
            Worker ! Failure,
            ?assertEqual(
                {error, #{
                    kind => credential_provider_failed, message => <<"Credential provider failed">>
                }},
                result(H)
            ),
            down(WorkerM, Worker),
            ?assertEqual([], mailbox(H)),
            finish(H),
            ?assertEqual(#{}, maps:get(connections, state(coordinator(Config)))),
            no_credential_request()
        end,
        [
            {fail, error},
            {fail, exit},
            {fail, kill},
            {value, <<"invalid\nsecret">>},
            {value, undefined}
        ]
    ),
    ?assertMatch({ok, _}, call(client(Config), get, <<"/echo">>, Config)),
    _ = observed().

credential_timeout(Config) ->
    credential_interruption(timeout, Config).

credential_cancel(Config) ->
    credential_interruption(cancel, Config).

credential_close(Config) ->
    credential_interruption(close, Config).

credential_driver_crash(Config) ->
    credential_interruption(driver_crash, Config).

credential_owner_death(Config) ->
    credential_interruption(owner_death, Config).

credential_interruption(Mode, Config) ->
    Parent = self(),
    {ok, C} = openai:with_options(client(Config), #{
        api_key => fun() ->
            Parent ! {credential_started, self()},
            receive
                never -> <<"unused-fake-key">>
            end
        end
    }),
    R = request(get, <<"/echo">>),
    Timeout =
        case Mode of
            timeout -> 300;
            _ -> 3000
        end,
    H = {Owner, OwnerM, _} = asynchronous(C, R, (options(Config))#{timeout_ms := Timeout}),
    Worker = credential_started(),
    WorkerM = monitor(process, Worker),
    S = state(coordinator(Config)),
    ?assertEqual(#{}, maps:get(connections, S)),
    #{pid := Driver} = maps:get(maps:get(ref, R), maps:get(requests, S)),
    DriverM = monitor(process, Driver),
    case Mode of
        cancel ->
            Driver ! {credential_result, Worker, make_ref(), <<"stale-fake-key">>},
            Driver ! {'DOWN', make_ref(), process, Worker, normal},
            Driver ! {'EXIT', Worker, normal},
            ?assertMatch({ok, _}, call(client(Config), get, <<"/echo">>, Config)),
            _ = observed();
        _ ->
            ok
    end,
    case Mode of
        timeout -> ok;
        cancel -> ?assertEqual(ok, openai_http:cancel(C, maps:get(ref, R)));
        close -> ?assertEqual(ok, openai:close(C));
        driver_crash -> exit(Driver, kill);
        owner_death -> exit(Owner, kill)
    end,
    down(WorkerM, Worker),
    down(DriverM, Driver),
    case Mode of
        owner_death ->
            down(OwnerM, Owner);
        _ ->
            Kind =
                case Mode of
                    timeout -> timeout;
                    cancel -> cancelled;
                    close -> closed;
                    driver_crash -> connection_error
                end,
            ?assertMatch({error, #{kind := Kind}}, result(H)),
            ?assertEqual([], mailbox(H)),
            finish(H)
    end,
    no_credential_request(),
    case Mode of
        close ->
            ok;
        _ ->
            settled(coordinator(Config)),
            ?assertMatch({ok, _}, call(client(Config), get, <<"/echo">>, Config)),
            _ = observed()
    end.

credential_started() ->
    receive
        {credential_started, Pid} -> Pid
    after 5000 -> error(no_credential_worker)
    end.

no_credential_request() ->
    receive
        {fixture_request, _, _} -> error(credential_request_sent)
    after 0 -> ok
    end.

captures_and_credentials(Config) ->
    C = client(Config),
    {ok, Success} = call(C, get, <<"/models">>, Config),
    First = observed(),
    ?assertEqual(<<"Bearer fake-test-key">>, maps:get(authorization, First)),
    ?assertEqual(<<"/v1/models">>, maps:get(path, First)),
    ?assertEqual(<<>>, maps:get(body, First)),
    ?assertEqual(expected("success.body.json", Config), maps:get(body, Success)),
    ?assertEqual(15677, byte_size(maps:get(body, Success))),
    ?assertEqual(
        <<"7542748b1ddb1001a4e6f80f3958b966a774ffaae3d6392933b2a4b55874c88f">>,
        binary:encode_hex(crypto:hash(sha256, maps:get(body, Success)), lowercase)
    ),
    ?assertEqual(200, maps:get(status, Success)),
    ?assertEqual(98, length(maps:get(<<"data">>, json:decode(maps:get(body, Success))))),
    {ok, Derived} = openai:with_options(C, #{api_key => <<"fake-invalid-key">>}),
    {ok, Invalid} = call(Derived, get, <<"models">>, Config),
    Second = observed(),
    ?assertEqual(maps:get(connection, First), maps:get(connection, Second)),
    ?assertEqual(<<"Bearer fake-invalid-key">>, maps:get(authorization, Second)),
    ?assertEqual(401, maps:get(status, Invalid)),
    ?assertEqual(expected("invalid-key.body.json", Config), maps:get(body, Invalid)),
    ?assertEqual(245, byte_size(maps:get(body, Invalid))),
    ?assertEqual(
        <<"63aeecb648d392be60194c039ae8bce5fb031f4111a4174335463cc87f6cf2f2">>,
        binary:encode_hex(crypto:hash(sha256, maps:get(body, Invalid)), lowercase)
    ),
    ?assertEqual(
        <<"invalid_request_error">>,
        maps:get(
            <<"type">>,
            maps:get(<<"error">>, json:decode(maps:get(body, Invalid)))
        )
    ),
    {ok, Meta} = file:read_file(
        filename:join(
            proplists:get_value(data_dir, Config),
            "fixture-headers.json"
        )
    ),
    maps:foreach(
        fun(Key, Response) ->
            Headers = maps:get(Key, json:decode(Meta)),
            maps:foreach(
                fun(Name, Value) ->
                    ?assertEqual(Value, proplists:get_value(Name, maps:get(headers, Response)))
                end,
                Headers
            ),
            ?assertEqual(maps:get(<<"x-request-id">>, Headers), maps:get(request_id, Response))
        end,
        #{<<"success">> => Success, <<"invalid-key">> => Invalid}
    ),
    settled(coordinator(Config)).

target_and_body(Config) ->
    Coordinator = coordinator(Config),
    1 = erlang:trace(Coordinator, true, ['receive', {tracer, self()}]),
    Payload = <<"private-request-payload-not-for-the-control-plane">>,
    Request = (request(post, <<"/echo">>))#{
        query =>
            [{<<"tag">>, <<"a b">>}, {<<"tag">>, <<"+&/">>}, {<<"utf8">>, <<208, 182>>}],
        body => Payload,
        headers => [{<<"content-type">>, <<"application/json">>}]
    },
    {ok, Response} =
        try
            Result = openai_http:request(client(Config), Request, options(Config)),
            Barrier = erlang:trace_delivered(Coordinator),
            receive
                {trace_delivered, Coordinator, Barrier} -> ok
            after 1000 -> error(no_control_trace_barrier)
            end,
            no_payload_in_control_plane(Coordinator, Payload),
            Result
        after
            1 = erlang:trace(Coordinator, false, ['receive'])
        end,
    Info = observed(),
    ?assertEqual(<<"POST">>, maps:get(method, Info)),
    ?assertEqual(<<"/v1/echo">>, maps:get(path, Info)),
    ?assertEqual(maps:get(query, Request), uri_string:dissect_query(maps:get(query, Info))),
    ?assertEqual(maps:get(body, Request), maps:get(body, Info)),
    ?assertEqual(200, maps:get(status, Response)).

serialization_wire(Config) ->
    C = client(Config),
    Data = #{<<"text">> => <<"東京🙂"/utf8>>, <<"nullable">> => null, <<"number">> => 1.0e16},
    R = (request(post, <<"/echo">>))#{
        query => [
            {<<"tag">>, [<<"first">>, <<"a b+">>]},
            {<<"filter">>, #{<<"empty">> => <<>>, <<"none">> => null}}
        ],
        headers => [{<<"X-Mode">>, <<"first">>}, {<<"x-mode">>, <<"last">>}, {<<"Accept">>, omit}],
        json => Data
    },
    {ok, _} = openai_http:request(C, R, options(Config)),
    Info = observed(),
    ?assertEqual(<<"tag%5B%5D=first&tag%5B%5D=a+b%2B&filter%5Bempty%5D=">>, maps:get(query, Info)),
    ?assertEqual(Data, json:decode(maps:get(body, Info))),
    ?assertNotEqual(nomatch, binary:match(maps:get(body, Info), <<"東京🙂"/utf8>>)),
    ?assertNotEqual(nomatch, binary:match(maps:get(body, Info), <<"1e+16">>)),
    Headers = maps:get(headers, Info),
    ?assertEqual(<<"last">>, maps:get(<<"x-mode">>, Headers)),
    ?assertEqual(<<"*/*">>, maps:get(<<"accept">>, Headers)),
    ?assertEqual(<<"application/json">>, maps:get(<<"content-type">>, Headers)),
    ?assertEqual(<<"Bearer fake-test-key">>, maps:get(authorization, Info)),
    {ok, _} = openai_http:request(
        C,
        (request(post, <<"/echo">>))#{
            json => false, headers => [{<<"CONTENT-TYPE">>, omit}]
        },
        options(Config)
    ),
    Removed = observed(),
    ?assertEqual(<<"false">>, maps:get(body, Removed)),
    ?assertEqual(false, maps:is_key(<<"content-type">>, maps:get(headers, Removed))),
    {ok, _} = openai_http:request(
        C,
        (request(get, <<"/echo">>))#{
            json => Data, headers => [{<<"Content-Type">>, <<"custom">>}]
        },
        options(Config)
    ),
    Get = observed(),
    ?assertEqual(<<>>, maps:get(body, Get)),
    ?assertEqual(false, maps:is_key(<<"content-type">>, maps:get(headers, Get))),
    {ok, _} = openai_http:request(C, (request(post, <<"/echo">>))#{json => null}, options(Config)),
    ?assertEqual(<<>>, maps:get(body, observed())).

get_content_type(Config) ->
    lists:foreach(
        fun(Json) ->
            R = maps:merge(
                (request(get, <<"/echo">>))#{
                    headers => [{<<"Content-Type">>, <<"custom">>}]
                },
                Json
            ),
            {ok, _} = openai_http:request(client(Config), R, options(Config)),
            Info = observed(),
            ?assertEqual(<<>>, maps:get(body, Info)),
            ?assertEqual(false, maps:is_key(<<"content-type">>, maps:get(headers, Info)))
        end,
        [
            #{},
            #{json => undefined},
            #{json => null},
            #{json => #{<<"value">> => true}},
            #{body => <<"raw">>},
            #{body => <<"raw">>, json => #{<<"value">> => true}}
        ]
    ).

base_url_paths(Config) ->
    Paths = [
        <<"/custom/path/echo">>, <<"/custom/path///echo">>, <<"/a%2Fb/%20///echo">>, <<"/echo">>
    ],
    Step = #{response => #{status => 200, headers => #{}, body => <<"ok">>}},
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        routes => maps:from_list([{Path, [Step]} || Path <- Paths])
    }),
    try
        Origin = string:trim(maps:get(url, Fixture), trailing, "/"),
        lists:foreach(
            fun({Base, Expected}) ->
                {ok, C} = openai:with_options(client(Config), #{
                    base_url => <<Origin/binary, Base/binary>>
                }),
                {ok, #{status := 200}} = openai_http:request(
                    C,
                    request(get, <<"/echo">>),
                    (options(Config))#{cacerts := maps:get(cacerts, Fixture)}
                ),
                ?assertEqual(Expected, maps:get(path, observed()))
            end,
            lists:zip([<<"/custom/path">>, <<"/custom/path///">>, <<"/a%2Fb/%20///">>, <<>>], Paths)
        )
    after
        ok = openai_https_fixture:stop(Fixture)
    end.

escaped_path_wire(Config) ->
    {ok, Segment} = openai_request:escape_path_segment(<<"a/b%20 東京"/utf8>>),
    {ok, _} = openai_http:request(
        client(Config),
        request(get, <<"/echo/", Segment/binary>>),
        options(Config)
    ),
    ?assertEqual(<<"/v1/echo/a%2Fb%2520%20%E6%9D%B1%E4%BA%AC">>, maps:get(path, observed())).

serialization_rejection(Config) ->
    lists:foreach(
        fun(Overrides) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_http:request(
                    client(Config),
                    maps:merge(request(post, <<"/echo">>), Overrides),
                    options(Config)
                )
            )
        end,
        [
            #{path => <<"/%2e%2E/echo">>},
            #{query => [{<<"x">>, [omit]}]},
            #{headers => [{<<"AUTHORIZATION">>, <<"private\r\ninjected">>}]},
            #{json => #{<<"nested">> => [undefined]}},
            #{body => <<>>, json => #{}},
            #{json => #{<<"text">> => <<255>>}}
        ]
    ),
    settled(coordinator(Config)),
    ?assertEqual(#{}, maps:get(connections, state(coordinator(Config)))),
    receive
        {fixture_request, _, _} -> error(invalid_request_sent)
    after 0 -> ok
    end.

empty_and_trailers(Config) ->
    {ok, Empty} = call(client(Config), head, <<"/echo">>, Config),
    _ = observed(),
    ?assertEqual(<<>>, maps:get(body, Empty)),
    {ok, NoContent} = call(client(Config), get, <<"/empty">>, Config),
    _ = observed(),
    ?assertEqual(204, maps:get(status, NoContent)),
    ?assertEqual(<<>>, maps:get(body, NoContent)),
    Request = (request(get, <<"/trailers">>))#{headers => [{<<"te">>, <<"trailers">>}]},
    {ok, Response} = openai_http:request(client(Config), Request, options(Config)),
    _ = observed(),
    ?assertEqual(<<"abc">>, maps:get(body, Response)),
    ?assertEqual([{<<"x-check">>, <<"done">>}], maps:get(trailers, Response)).

validation(Config) ->
    C = client(Config),
    O = options(Config),
    lists:foreach(
        fun(Header) ->
            R = (request(get, <<"/models">>))#{headers => [{Header, <<"replacement">>}]},
            ?assertMatch({error, #{kind := invalid_argument}}, openai_http:request(C, R, O))
        end,
        [<<"HOST">>, <<"x-bad\rname">>]
    ),
    lists:foreach(
        fun(Path) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_http:request(C, request(get, Path), O)
            )
        end,
        [<<"https://elsewhere.test/models">>, <<"//elsewhere.test/models">>]
    ),
    ?assertMatch({error, #{kind := unknown_request}}, openai_http:cancel(C, make_ref())),
    ?assertEqual(#{}, maps:get(requests, state(coordinator(Config)))),
    ?assertEqual(#{}, maps:get(connections, state(coordinator(Config)))).

actual_body_limit(Config) ->
    {ok, _} = call(client(Config), get, <<"/models">>, Config),
    Before = observed(),
    {ok, AtLimit} = call(client(Config), get, <<"/at-limit">>, Config),
    _ = observed(),
    ?assertEqual(1048576, byte_size(maps:get(body, AtLimit))),
    ?assertMatch(
        {error, #{kind := body_too_large}},
        call(client(Config), get, <<"/oversize">>, Config)
    ),
    Oversize = observed(),
    ?assertEqual(maps:get(connection, Before), maps:get(connection, Oversize)),
    {ok, _} = call(client(Config), get, <<"/models">>, Config),
    After = observed(),
    ?assertNotEqual(maps:get(connection, Oversize), maps:get(connection, After)).

request_capacity(Config) ->
    Coordinator = coordinator(Config),
    H = asynchronous(client(Config), request(get, <<"/hold">>), options(Config)),
    {Handler, _} = observed_with_pid(),
    with_parked_requests(Config, 7, fun(Parked, Gate) ->
        %% Eight registered drivers, but only ONE connection. A rejection here
        %% cannot be caused by the independent eight-connection capacity limit.
        ?assertEqual(1, map_size(maps:get(connections, state(Coordinator)))),
        reject_request(Config),
        Handler ! release,
        ?assertMatch({ok, #{body := <<"released">>}}, result(H)),
        ?assertEqual([], mailbox(H)),
        finish(H),
        complete_parked(Parked, Coordinator, Gate),
        settled(Coordinator),
        no_rejected_request(),
        {ok, _} = call(client(Config), get, <<"/models">>, Config),
        _ = observed()
    end).

request_cleanup_capacity(Config) ->
    C = client(Config),
    Coordinator = coordinator(Config),
    R = request(get, <<"/hold">>),
    H = asynchronous(C, R, options(Config)),
    _ = observed(),
    Neighbor = asynchronous(C, request(get, <<"/hold">>), options(Config)),
    {NeighborHandler, _} = observed_with_pid(),
    #{connections := Entries, requests := Requests} = state(Coordinator),
    #{pid := Driver} = maps:get(maps:get(ref, R), Requests),
    [#{worker := Worker, gun := Gun}] = [
        E
     || E = #{holder := P} <- maps:values(Entries), P =:= Driver
    ],
    Resources = monitors([Driver, Worker, Gun]),
    with_parked_requests(Config, 6, fun(Parked, Gate) ->
        true = erlang:suspend_process(Worker),
        1 = erlang:trace(Coordinator, true, [send, {tracer, self()}]),
        Canceller = asynchronous_fun(fun() ->
            openai_http:cancel(C, maps:get(ref, R))
        end),
        try
            receive
                {trace, Coordinator, send, stop, Worker} -> ok
            after 2000 -> error(no_cleanup_started)
            end,
            1 = erlang:trace(Coordinator, false, [send]),
            %% The state RPC is a barrier after the cleanup transition.
            ?assertEqual(2, map_size(maps:get(connections, state(Coordinator)))),
            reject_request(Config)
        after
            _ = erlang:trace(Coordinator, false, [send]),
            true = erlang:resume_process(Worker)
        end,
        ?assertEqual(ok, result(Canceller)),
        ?assertMatch({error, #{kind := cancelled}}, result(H)),
        await_down(Resources),
        ?assertEqual(7, map_size(maps:get(requests, state(Coordinator)))),
        %% Admission recovers only after confirmed cleanup; the neighbor lives.
        {ok, _} = call(C, get, <<"/models">>, Config),
        _ = observed(),
        NeighborHandler ! release,
        ?assertMatch({ok, #{body := <<"released">>}}, result(Neighbor)),
        ?assertEqual([], mailbox(H)),
        ?assertEqual([], mailbox(Neighbor)),
        ?assertEqual([], mailbox(Canceller)),
        finish(H),
        finish(Neighbor),
        finish(Canceller),
        complete_parked(Parked, Coordinator, Gate),
        settled(Coordinator),
        no_rejected_request()
    end).

overall_deadline(Config) ->
    H = asynchronous(
        client(Config),
        request(get, <<"/chunks">>),
        (options(Config))#{timeout_ms => 150}
    ),
    {Handler, _} = observed_with_pid(),
    receive
        {fixture_stream, Handler} -> ok
    after 1000 -> error(no_stream)
    end,
    %% Continued progress must not reset the operation's deadline.
    lists:foreach(
        fun(T) ->
            erlang:send_after(T, Handler, {chunk, <<"x">>})
        end,
        [60, 120, 180]
    ),
    _ = erlang:send_after(260, Handler, {finish, <<"done">>}),
    ?assertMatch({error, #{kind := timeout}}, result(H)),
    ?assertEqual([], mailbox(H)),
    finish(H),
    settled(coordinator(Config)).

duplicate_reference(Config) ->
    R = request(get, <<"/hold">>),
    C = client(Config),
    O = options(Config),
    H = asynchronous(C, R, O),
    {Handler, _} = observed_with_pid(),
    ?assertMatch({error, #{kind := duplicate_request_ref}}, openai_http:request(C, R, O)),
    Handler ! release,
    ?assertMatch({ok, #{body := <<"released">>}}, result(H)),
    ?assertEqual([], mailbox(H)),
    finish(H),
    settled(coordinator(Config)).

cancellation(Config) ->
    C = client(Config),
    R = request(get, <<"/hold">>),
    H = asynchronous(C, R, options(Config)),
    _ = observed(),
    ok = openai_http:cancel(C, maps:get(ref, R)),
    ?assertMatch({error, #{kind := cancelled}}, result(H)),
    ?assertEqual([], mailbox(H)),
    finish(H),
    ?assertMatch({error, #{kind := unknown_request}}, openai_http:cancel(C, maps:get(ref, R))).

cancel_before_ready(Config) ->
    C = client(Config),
    Coordinator = coordinator(Config),
    Gate = opening_gate(Coordinator),
    R = request(get, <<"/models">>),
    H = asynchronous(C, R, options(Config)),
    wait_gate(Gate),
    Parent = self(),
    Ref = make_ref(),
    {Canceller, CM} = spawn_monitor(fun() ->
        receive
            go -> Parent ! {Ref, openai_http:cancel(C, maps:get(ref, R))}
        end
    end),
    1 = erlang:trace(Canceller, true, [send, {tracer, self()}]),
    Canceller ! go,
    receive
        {trace, Canceller, send, {'$gen_call', _, _}, Coordinator} -> ok
    after 1000 -> error(no_cancel_call)
    end,
    1 = erlang:trace(Canceller, false, [send]),
    Coordinator ! {release_gate, Gate},
    ?assertEqual(ok, receive_result(Ref)),
    down(CM, Canceller),
    ?assertMatch({error, #{kind := cancelled}}, result(H)),
    ?assertEqual([], mailbox(H)),
    finish(H),
    settled(Coordinator),
    receive
        {fixture_request, _, _} -> error(request_sent_after_cancel)
    after 0 -> ok
    end.

deadline_before_ready(Config) ->
    C = client(Config),
    Coordinator = coordinator(Config),
    Gate = opening_gate(Coordinator),
    H = asynchronous(C, request(get, <<"/models">>), (options(Config))#{timeout_ms => 100}),
    wait_gate(Gate),
    %% The driver must issue cleanup while connection init is still blocked.
    %% Its timeout is driven by the actual deadline, not a scheduling sleep.
    Driver = find_driver_from_links(Coordinator),
    1 = erlang:trace(Driver, true, [send, {tracer, self()}]),
    receive
        {trace, Driver, send, {'$gen_call', _, {cancel, _, _}}, Coordinator} -> ok
    after 1000 -> error(deadline_did_not_include_connect)
    end,
    1 = erlang:trace(Driver, false, [send]),
    Coordinator ! {release_gate, Gate},
    ?assertMatch({error, #{kind := timeout}}, result(H)),
    ?assertEqual([], mailbox(H)),
    finish(H),
    settled(Coordinator).

owner_death(Config) ->
    C = client(Config),
    H = asynchronous(C, request(get, <<"/hold">>), options(Config)),
    _ = observed(),
    Resources = monitors(resource_pids(coordinator(Config))),
    exit(element(1, H), kill),
    await_down(Resources),
    settled(coordinator(Config)),
    {ok, _} = call(C, get, <<"/models">>, Config),
    _ = observed().

driver_death(Config) ->
    C = client(Config),
    R = request(get, <<"/hold">>),
    H = asynchronous(C, R, options(Config)),
    _ = observed(),
    Resources = monitors(resource_pids(coordinator(Config))),
    #{pid := Driver} = maps:get(maps:get(ref, R), maps:get(requests, state(coordinator(Config)))),
    exit(Driver, kill),
    ?assertMatch({error, #{kind := connection_error}}, result(H)),
    await_down(Resources),
    ?assertEqual([], mailbox(H)),
    finish(H),
    settled(coordinator(Config)).

client_close(Config) ->
    C = client(Config),
    H = asynchronous(C, request(get, <<"/hold">>), options(Config)),
    _ = observed(),
    Resources = monitors(resource_pids(coordinator(Config))),
    case openai:close(C) of
        ok ->
            lists:foreach(
                fun({_, P}) ->
                    ?assertEqual(false, is_process_alive(P))
                end,
                Resources
            );
        {error, #{kind := timeout, phase := termination, close_state := closing}} ->
            %% The one-second close guard can race the existing Gun escalation.
            %% Timeout is not success: prove eventual cleanup below, then retry.
            ok
    end,
    await_down(Resources),
    ok = openai:close(C),
    ?assertMatch({error, #{kind := closed}}, result(H)),
    ?assertEqual([], mailbox(H)),
    finish(H).

coordinator_crash(Config) ->
    C = client(Config),
    H = asynchronous(C, request(get, <<"/hold">>), options(Config)),
    _ = observed(),
    Resources = monitors(resource_pids(coordinator(Config))),
    exit(coordinator(Config), kill),
    ?assertMatch({error, _}, result(H)),
    await_down(Resources),
    ?assertEqual([], mailbox(H)),
    finish(H).

application_shutdown(Config) ->
    C = client(Config),
    H = asynchronous(C, request(get, <<"/hold">>), options(Config)),
    _ = observed(),
    Resources = monitors(resource_pids(coordinator(Config))),
    try
        ok = application:stop(openai),
        await_down(Resources)
    after
        {ok, _} = application:ensure_all_started(openai)
    end,
    ?assertMatch({error, _}, result(H)),
    ?assertEqual([], mailbox(H)),
    finish(H).

root_failure(Config) ->
    C = client(Config),
    H = asynchronous(C, request(get, <<"/hold">>), options(Config)),
    _ = observed(),
    Resources = monitors(resource_pids(coordinator(Config))),
    try
        Root = whereis(openai_sup),
        M = monitor(process, Root),
        exit(Root, kill),
        down(M, Root),
        await_down(Resources)
    after
        _ = application:stop(openai),
        {ok, _} = application:ensure_all_started(openai)
    end,
    ?assertMatch({error, _}, result(H)),
    ?assertEqual([], mailbox(H)),
    finish(H).

concurrent_isolation(Config) ->
    C = client(Config),
    R1 = request(get, <<"/hold">>),
    R2 = request(get, <<"/hold">>),
    H1 = asynchronous(C, R1, options(Config)),
    First = observed(),
    H2 = asynchronous(C, R2, options(Config)),
    {Handler2, Second} = observed_with_pid(),
    ?assertNotEqual(maps:get(connection, First), maps:get(connection, Second)),
    #{pid := Driver1} = maps:get(maps:get(ref, R1), maps:get(requests, state(coordinator(Config)))),
    exit(Driver1, kill),
    ?assertMatch({error, #{kind := connection_error}}, result(H1)),
    Handler2 ! release,
    ?assertMatch({ok, #{body := <<"released">>}}, result(H2)),
    ?assertEqual([], mailbox(H1)),
    ?assertEqual([], mailbox(H2)),
    finish(H1),
    finish(H2),
    settled(coordinator(Config)),
    {ok, _} = call(C, get, <<"/models">>, Config),
    After = observed(),
    ?assertEqual(maps:get(connection, Second), maps:get(connection, After)).

late_stream_messages(Config) ->
    C = client(Config),
    R = request(get, <<"/hold">>),
    H = asynchronous(C, R, options(Config)),
    {Handler, _} = observed_with_pid(),
    S = state(coordinator(Config)),
    #{pid := Driver} = maps:get(maps:get(ref, R), maps:get(requests, S)),
    [#{gun := Gun}] = maps:values(maps:get(connections, S)),
    OldStream = make_ref(),
    Driver ! {gun_response, Gun, OldStream, fin, 599, []},
    Driver ! {gun_data, Gun, OldStream, fin, <<"wrong-response">>},
    Driver ! {gun_error, Gun, OldStream, stale_stream},
    Handler ! release,
    ?assertMatch({ok, #{status := 200, body := <<"released">>}}, result(H)),
    ?assertEqual([], mailbox(H)),
    finish(H),
    settled(coordinator(Config)).

disconnected_and_close(Config) ->
    C = client(Config),
    ?assertMatch(
        {error, #{kind := connection_error, cause := #{tag := _}}},
        call(C, get, <<"/disconnect">>, Config)
    ),
    First = observed(),
    {ok, #{body := <<"closed">>}} = call(C, get, <<"/close">>, Config),
    Second = observed(),
    {ok, _} = call(C, get, <<"/models">>, Config),
    Third = observed(),
    ?assertNotEqual(maps:get(connection, First), maps:get(connection, Second)),
    ?assertNotEqual(maps:get(connection, Second), maps:get(connection, Third)),
    settled(coordinator(Config)).

raw_status_bodies(Config) ->
    lists:foreach(
        fun(Path) ->
            {ok, #{status := 500, body := Body}} = call(client(Config), get, Path, Config),
            _ = observed(),
            ?assertNotEqual(nomatch, binary:match(Body, <<"extra-response-data">>))
        end,
        [<<"/error-json">>, <<"/error-html">>]
    ).

cleanup_budget(Config) ->
    C = client(Config),
    R = request(get, <<"/hold">>),
    H = asynchronous(C, R, options(Config)),
    _ = observed(),
    [#{worker := Worker}] = maps:values(maps:get(connections, state(coordinator(Config)))),
    Resources = monitors(resource_pids(coordinator(Config))),
    true = erlang:suspend_process(Worker),
    Canceller = asynchronous_fun(fun() ->
        openai_http:cancel(C, maps:get(ref, R))
    end),
    try
        ?assertMatch({error, #{kind := cleanup_timeout}}, result(H)),
        ?assertMatch({error, #{kind := timeout}}, result(Canceller))
    after
        true = erlang:resume_process(Worker)
    end,
    await_down(Resources),
    settled(coordinator(Config)),
    ?assertEqual([], mailbox(H)),
    ?assertEqual([], mailbox(Canceller)),
    finish(H),
    finish(Canceller).

%% Suspend real drivers before their registration reply, leaving connection
%% capacity available. The coordinator continues processing admission normally.
with_parked_requests(Config, Count, Fun) ->
    Coordinator = coordinator(Config),
    Parent = self(),
    Gate = make_ref(),
    Requests = [request(get, <<"/models">>) || _ <- lists:seq(1, Count)],
    Refs = [maps:get(ref, R) || R <- Requests],
    Debug = fun(Suspended, Event, _) ->
        case Event of
            {in, {'$gen_call', {Driver, _}, {http_register, _, _, Ref, _}}} ->
                case lists:member(Ref, Refs) of
                    true ->
                        true = erlang:suspend_process(Driver),
                        Parent ! {Gate, Ref, Driver},
                        [Driver | Suspended];
                    false ->
                        Suspended
                end;
            {in, {resume_parked, Gate}} ->
                %% ERTS requires the suspending process to perform the resume.
                lists:foreach(
                    fun(P) ->
                        true = erlang:resume_process(P)
                    end,
                    Suspended
                ),
                Parent ! {Gate, resumed},
                [];
            _ ->
                Suspended
        end
    end,
    ok = sys:install(Coordinator, {Debug, []}),
    %% Parked requests need to remain live during the cleanup assertions; their
    %% operation deadline is not what this capacity test is exercising.
    Handles = [
        asynchronous(client(Config), R, (options(Config))#{timeout_ms => 10000})
     || R <- Requests
    ],
    try
        Drivers = [
            receive
                {Gate, Ref, Driver} -> Driver
            after 2000 -> error(no_parked_driver)
            end
         || Ref <- Refs
        ],
        Registered = maps:get(requests, state(Coordinator)),
        lists:foreach(
            fun(Ref) ->
                ?assert(maps:is_key(Ref, Registered))
            end,
            Refs
        ),
        ?assertEqual(Count, length(Drivers)),
        _ = Fun(Handles, Gate),
        ok
    after
        resume_parked(Coordinator, Gate),
        ok = sys:remove(Coordinator, Debug),
        lists:foreach(
            fun({P, _, _}) ->
                exit(P, kill)
            end,
            Handles
        )
    end.

resume_parked(Coordinator, Gate) ->
    Coordinator ! {resume_parked, Gate},
    receive
        {Gate, resumed} -> ok
    after 2000 -> error(no_resume_ack)
    end.

complete_parked(Parked, Coordinator, Gate) ->
    resume_parked(Coordinator, Gate),
    lists:foreach(
        fun(H) ->
            ?assertMatch({ok, #{status := 200}}, result(H)),
            ?assertEqual([], mailbox(H)),
            finish(H),
            ?assertEqual(<<"/v1/models">>, maps:get(path, observed()))
        end,
        Parked
    ).

reject_request(Config) ->
    S = state(coordinator(Config)),
    ?assertEqual(8, map_size(maps:get(requests, S))),
    ?assert(map_size(maps:get(connections, S)) < 8),
    ?assertMatch(
        {error, #{kind := capacity_exceeded}}, call(client(Config), get, <<"/echo">>, Config)
    ),
    ?assertEqual(8, map_size(maps:get(requests, state(coordinator(Config))))),
    no_rejected_request().

no_rejected_request() ->
    receive
        {fixture_request, _, #{path := <<"/v1/echo">>}} -> error(rejected_request_sent)
    after 0 -> ok
    end.

client(Config) ->
    proplists:get_value(client, Config).

options(Config) ->
    #{
        max_retries => 0,
        timeout_ms => 3000,
        cacerts => maps:get(cacerts, proplists:get_value(fixture, Config))
    }.

request(Method, Path) ->
    #{ref => make_ref(), method => Method, path => Path}.

call(C, Method, Path, Config) ->
    openai_http:request(C, request(Method, Path), options(Config)).

expected(Name, Config) ->
    {ok, Body} = file:read_file(filename:join(proplists:get_value(data_dir, Config), Name)),
    Body.

observed() ->
    {_, Info} = observed_with_pid(),
    Info.

observed_with_pid() ->
    receive
        {fixture_request, Handler, Info} -> {Handler, Info}
    after 5000 -> error(no_fixture_request)
    end.

asynchronous(C, R, O) ->
    asynchronous_fun(fun() ->
        openai_http:request(C, R, O)
    end).

asynchronous_fun(Fun) ->
    Parent = self(),
    Ref = make_ref(),
    {Pid, M} = spawn_monitor(fun() ->
        Parent ! {Ref, Fun()},
        receive
            inspect -> Parent ! {Ref, element(2, process_info(self(), messages))}
        end,
        receive
            finish -> ok
        end
    end),
    {Pid, M, Ref}.

result({_, _, Ref}) ->
    receive_result(Ref).

receive_result(Ref) ->
    receive
        {Ref, Result} -> Result
    after 5000 -> error(no_result)
    end.

mailbox({Pid, _, Ref}) ->
    Pid ! inspect,
    receive_result(Ref).

finish({Pid, M, _}) ->
    Pid ! finish,
    down(M, Pid).

monitors(Pids) ->
    [{monitor(process, P), P} || P <- Pids].

await_down(Resources) ->
    lists:foreach(
        fun({M, P}) ->
            down(M, P)
        end,
        Resources
    ).

down(M, P) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 5000 -> error({alive, P})
    end.

children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].

coordinator(Config) ->
    proplists:get_value(coordinator, Config).

state(Coordinator) ->
    sys:get_state(Coordinator).

resource_pids(Coordinator) ->
    S = state(Coordinator),
    [maps:get(pid, D) || D <- maps:values(maps:get(requests, S))] ++
        lists:append([
            [maps:get(worker, E), maps:get(gun, E)]
         || E <- maps:values(maps:get(connections, S))
        ]).

settled(Coordinator) ->
    settled(Coordinator, erlang:monotonic_time(millisecond) + 2000).

settled(Coordinator, Deadline) ->
    case maps:size(maps:get(requests, state(Coordinator))) of
        0 ->
            ok;
        _ ->
            ?assert(erlang:monotonic_time(millisecond) < Deadline),
            erlang:yield(),
            settled(Coordinator, Deadline)
    end.

opening_gate(Coordinator) ->
    Parent = self(),
    Gate = make_ref(),
    Fun = fun(DebugState, Event, _) ->
        case Event of
            {in, {'$gen_call', _, {connection_started, _, _, _, _}}} when DebugState =:= waiting ->
                Parent ! {Gate, ready},
                receive
                    {release_gate, Gate} -> done
                after 2000 -> exit(gate_timeout)
                end;
            _ ->
                DebugState
        end
    end,
    ok = sys:install(Coordinator, {Fun, waiting}),
    Gate.

wait_gate(Gate) ->
    ?assertEqual(ready, receive_result(Gate)).

find_driver_from_links(Coordinator) ->
    {links, Links} = process_info(Coordinator, links),
    Drivers = [
        P
     || P <- Links,
        is_pid(P),
        case proc_lib:initial_call(P) of
            {openai_http, init, _} -> true;
            _ -> false
        end
    ],
    [Driver] = Drivers,
    Driver.

no_payload_in_control_plane(Coordinator, Payload) ->
    receive
        {trace, Coordinator, 'receive', Message} ->
            ?assertEqual(nomatch, binary:match(term_to_binary(Message), Payload)),
            no_payload_in_control_plane(Coordinator, Payload)
    after 0 -> ok
    end.
