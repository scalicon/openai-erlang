%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_public_client_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    copy_status/1,
    crash_restart/1,
    verbs/1,
    content_type/1,
    buffered_results/1,
    raw_markers/1,
    nullable_headers/1,
    modes/1,
    captures/1,
    validation/1,
    platform_headers/1,
    foreign_metadata/1,
    precedence/1,
    retries/1,
    timeouts/1,
    concurrency/1,
    cleanup/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        copy_status,
        crash_restart,
        verbs,
        content_type,
        buffered_results,
        raw_markers,
        nullable_headers,
        modes,
        captures,
        validation,
        platform_headers,
        foreign_metadata,
        precedence,
        retries,
        timeouts,
        concurrency,
        cleanup
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

copy_status(_) ->
    with_server(#{}, #{}, fun(C, _) ->
        Before = children(),
        {ok, D} = openai:copy(C, #{api_key => <<"fake-copy">>, default_query => #{<<"copy">> => 1}}),
        {ok, E} = openai:with_options(D, #{api_key => undefined}),
        ?assertEqual(Before, children()),
        ?assertEqual(false, openai:is_closed(C)),
        ?assertEqual(false, openai:is_closed(E)),
        {ok, Original} = openai:get(C, <<"/echo">>, opts()),
        {ok, Derived} = openai:get(E, <<"/echo">>, opts()),
        ?assertEqual(<<"Bearer fake-test-key">>, maps:get(<<"authorization">>, Original)),
        ?assertEqual(<<"Bearer fake-copy">>, maps:get(<<"authorization">>, Derived)),
        ?assertEqual(<<>>, maps:get(<<"query">>, Original)),
        ?assertEqual(<<"copy=1">>, maps:get(<<"query">>, Derived)),
        _ = observed(),
        _ = observed(),
        ok = openai:close(D),
        ?assertEqual(true, openai:is_closed(C)),
        ?assertEqual(true, openai:is_closed(E)),
        ok = openai:close(C),
        ?assertMatch({error, #{kind := closed}}, openai:get(C, <<"/echo">>, opts())),
        no_request()
    end).

crash_restart(_) ->
    with_server(#{}, #{}, fun(C, Co) ->
        {ok, D} = openai:copy(C, #{}),
        M = monitor(process, Co),
        exit(Co, kill),
        down(M, Co),
        ?assertEqual(true, openai:is_closed(C)),
        ?assertEqual(true, openai:is_closed(D)),
        ok = application:stop(openai),
        {ok, _} = application:ensure_all_started(openai),
        ?assertEqual(true, openai:is_closed(C)),
        ?assertEqual(true, openai:is_closed(D)),
        {ok, Fresh} = openai:new(#{api_key => <<"fake">>}),
        try
            ?assertEqual(false, openai:is_closed(Fresh))
        after
            ok = openai:close(Fresh)
        end,
        ok = openai:close(C),
        no_request()
    end).

verbs(_) ->
    with_server(#{}, #{}, fun(C, _) ->
        Calls = [
            {get, fun openai:get/3},
            {post, fun openai:post/3},
            {put, fun openai:put/3},
            {patch, fun openai:patch/3},
            {delete, fun openai:delete/3}
        ],
        lists:foreach(
            fun({Method, Call}) ->
                Options = (opts())#{
                    query => [{<<"tag">>, <<"a">>}, {<<"tag">>, <<"b">>}],
                    headers => [{<<"X-Public">>, <<"checked">>}],
                    json => #{<<"hello">> => <<"世界"/utf8>>}
                },
                {ok, Echo} = Call(C, <<"/echo">>, Options),
                Info = observed(),
                ?assertEqual(
                    <<"600">>, maps:get(<<"x-stainless-read-timeout">>, maps:get(headers, Info))
                ),
                ?assertEqual(string:uppercase(atom_to_binary(Method)), maps:get(method, Info)),
                ?assertEqual(<<"/v1/echo">>, maps:get(path, Info)),
                ?assertEqual(<<"tag=a&tag=b">>, maps:get(query, Info)),
                ?assertEqual(<<"checked">>, maps:get(<<"x-public">>, maps:get(headers, Info))),
                case Method of
                    get ->
                        ?assertEqual(<<>>, maps:get(body, Info));
                    _ ->
                        ?assertEqual(
                            #{<<"hello">> => <<"世界"/utf8>>}, json:decode(maps:get(body, Info))
                        )
                end,
                ?assertEqual(maps:get(body, Info), maps:get(<<"body">>, Echo))
            end,
            Calls
        ),
        {ok, Echo} = openai:request(
            C, #{method => post, path => <<"/echo">>, body => <<"raw bytes">>}, opts()
        ),
        ?assertEqual(<<"raw bytes">>, maps:get(<<"body">>, Echo)),
        _ = observed(),
        {ok, Empty} = openai:request(C, #{method => head, path => <<"/echo">>}, #{
            response_mode => binary
        }),
        ?assertEqual(<<>>, openai_response:body(Empty)),
        _ = observed(),
        ?assertMatch({ok, _}, openai:request(C, #{method => options, path => <<"/echo">>}, opts())),
        _ = observed()
    end).

%% Pinned _base_client._build_request: defaults precede custom headers; GET drops bodies.
content_type(_) ->
    with_server(#{}, #{}, fun(C, _) ->
        {ok, Derived} = openai:with_options(C, #{
            default_headers => [{<<"Content-Type">>, <<"client">>}]
        }),
        lists:foreach(
            fun(Method) ->
                lists:foreach(
                    fun({Input, Bytes}) ->
                        lists:foreach(
                            fun({Client, Headers, Type}) ->
                                R = maps:merge(
                                    #{
                                        method => Method, path => <<"/echo">>, headers => Headers
                                    },
                                    Input
                                ),
                                ?assertMatch(
                                    {ok, _},
                                    openai:request(Client, R, #{
                                        response_mode => binary
                                    })
                                ),
                                Info = observed(),
                                ExpectedType =
                                    case Method of
                                        get -> undefined;
                                        _ -> Type
                                    end,
                                ExpectedBody =
                                    case Method of
                                        get -> <<>>;
                                        _ -> Bytes
                                    end,
                                ?assertEqual(ExpectedBody, maps:get(body, Info)),
                                ?assertEqual(
                                    ExpectedType,
                                    maps:get(<<"content-type">>, maps:get(headers, Info), undefined)
                                )
                            end,
                            [
                                {C, [], <<"application/json">>},
                                {Derived, [], <<"client">>},
                                {Derived, [{<<"cOnTeNt-TyPe">>, <<"request">>}], <<"request">>},
                                {Derived, [{<<"content-type">>, omit}], undefined}
                            ]
                        )
                    end,
                    [
                        {#{}, <<>>},
                        {#{json => null}, <<>>},
                        {#{json => #{<<"value">> => true}}, <<"{\"value\":true}">>},
                        {#{body => <<"raw">>}, <<"raw">>}
                    ]
                )
            end,
            [get, post, put, patch, delete, head, options]
        )
    end).

buffered_results(_) ->
    Cases = [
        {<<"/plain">>, <<"text/plain">>, <<"not json">>, responses, <<"not json">>},
        {<<"/json-text">>, <<"text/plain">>, <<"{}">>, json, <<"{}">>},
        {<<"/latin">>, <<"text/plain; charset=iso-8859-1">>, <<233>>, text, <<"é"/utf8>>},
        {<<"/scalar">>, <<"application/json">>, <<"42">>, responses, 42}
    ],
    Routes = maps:from_list([
        {
            <<"/v1", P/binary>>,
            lists:duplicate(2, #{
                response => #{
                    status => 200,
                    headers => #{
                        <<"content-type">> => H, <<"x-request-id">> => <<"fake-buffered">>
                    },
                    body => B
                }
            })
        }
     || {P, H, B, _, _} <- Cases
    ]),
    with_server(#{routes => Routes}, #{}, fun(C, _) ->
        RawValues = lists:map(
            fun({P, _, B, M, Expected}) ->
                ?assertEqual({ok, Expected}, openai:get(C, P, #{response_mode => M})),
                _ = observed(),
                {ok, Raw} = openai:get(C, P, #{response_mode => {raw, M}}),
                _ = observed(),
                ?assertEqual(B, openai_response:body(Raw)),
                ?assertEqual(<<"fake-buffered">>, openai_response:request_id(Raw)),
                ?assertEqual({ok, Expected}, openai_response:parse(Raw)),
                {Raw, Expected}
            end,
            Cases
        ),
        ok = openai:close(C),
        lists:foreach(
            fun({Raw, Expected}) ->
                ?assertEqual({ok, Expected}, openai_response:parse(Raw))
            end,
            RawValues
        )
    end).

raw_markers(_) ->
    {ok, Body} = file:read_file(capture("success.body.json")),
    Parsed = json:decode(Body),
    ResourceSteps = lists:duplicate(4, step(200, <<"{\"output\":[]}">>)),
    %% Keep controlled /models alongside a resource-only route in a separate instance.
    with_server(#{}, #{}, fun(C, _) ->
        lists:foreach(
            fun({Marker, Expected}) ->
                Headers =
                    case Marker of
                        undefined -> [];
                        _ -> [{<<"X-Stainless-Raw-Response">>, Marker}]
                    end,
                Result = openai:get(C, <<"/models">>, #{response_mode => json, headers => Headers}),
                _ = observed(),
                case Expected of
                    parsed ->
                        ?assertEqual({ok, Parsed}, Result);
                    raw ->
                        {ok, R} = Result,
                        ?assertEqual({ok, Parsed}, openai_response:parse(R));
                    unsupported ->
                        ?assertMatch({error, #{kind := unsupported_option}}, Result)
                end
            end,
            [
                {undefined, parsed},
                {<<>>, parsed},
                {<<"true">>, raw},
                {<<"false">>, unsupported},
                {<<"TRUE">>, unsupported},
                {<<"stream">>, unsupported}
            ]
        ),
        {ok, D} = openai:copy(C, #{
            default_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]
        }),
        {ok, Raw} = openai:get(D, <<"/models">>, #{response_mode => json}),
        _ = observed(),
        ?assertEqual({ok, Parsed}, openai_response:parse(Raw)),
        ?assertEqual(
            {ok, Parsed},
            openai:get(D, <<"/models">>, #{
                response_mode => json,
                headers => [{<<"x-stainless-raw-response">>, omit}]
            })
        ),
        _ = observed(),
        {ok, Invalid} = openai:copy(D, #{api_key => <<"fake-invalid-key">>}),
        ?assertMatch(
            {error, #{kind := authentication_error}},
            openai:get(Invalid, <<"/models">>, #{
                response_mode => json, headers => [{<<"x-stainless-raw-response">>, <<"stream">>}]
            })
        ),
        _ = observed()
    end),
    with_server(#{routes => #{<<"/v1/responses">> => ResourceSteps}}, #{}, fun(C, _) ->
        Cases = [
            {[], <<"true">>},
            {[{<<"X-Stainless-Raw-Response">>, omit}], <<"true">>},
            {[{<<"x-stainless-raw-response">>, <<"false">>}], <<"true">>},
            {
                [
                    {<<"X-Stainless-Raw-Response">>, omit},
                    {<<"x-stainless-raw-response">>, <<"false">>}
                ],
                <<"false">>
            }
        ],
        lists:foreach(
            fun({H, Wire}) ->
                Result = openai_responses:create(C, #{input => <<"fake">>}, #{
                    response_mode => {raw, responses}, extra_headers => H
                }),
                Info = observed(),
                ?assertEqual(
                    Wire, maps:get(<<"x-stainless-raw-response">>, maps:get(headers, Info))
                ),
                case Wire of
                    <<"true">> ->
                        {ok, R} = Result,
                        {ok, Value} = openai_response:parse(R),
                        ?assertEqual(#{<<"output">> => []}, openai_response:to_map(Value));
                    _ ->
                        ?assertMatch({error, #{kind := unsupported_option}}, Result)
                end
            end,
            Cases
        )
    end),
    Saved = os:getenv("OPENAI_CUSTOM_HEADERS"),
    try
        true = os:putenv("OPENAI_CUSTOM_HEADERS", "X-Stainless-Raw-Response: true"),
        with_server(#{}, #{}, fun(C, _) ->
            {ok, R} = openai:get(C, <<"/models">>, #{response_mode => json}),
            _ = observed(),
            ?assertEqual({ok, Parsed}, openai_response:parse(R))
        end)
    after
        case Saved of
            false -> true = os:unsetenv("OPENAI_CUSTOM_HEADERS");
            _ -> true = os:putenv("OPENAI_CUSTOM_HEADERS", Saved)
        end
    end.

nullable_headers(_) ->
    with_server(
        #{routes => #{<<"/v1/value">> => lists:duplicate(3, step(200, <<"{}">>))}},
        #{
            default_headers => [{<<"X-Base">>, <<"kept">>}], default_query => #{<<"base">> => 1}
        },
        fun(C, _) ->
            {ok, D} = openai:copy(C, #{
                api_key => null, base_url => null, default_headers => null, default_query => null
            }),
            ?assertMatch(
                {ok, _},
                openai:get(D, <<"/value">>, #{
                    response_mode => json,
                    headers => [
                        {<<"X-Bytes">>, <<233>>}, {<<"X-UTF8">>, <<"é"/utf8>>}
                    ]
                })
            ),
            I = observed(),
            H = maps:get(headers, I),
            ?assertEqual(<<233>>, maps:get(<<"x-bytes">>, H)),
            ?assertEqual(<<"é"/utf8>>, maps:get(<<"x-utf8">>, H)),
            ?assertEqual(<<"kept">>, maps:get(<<"x-base">>, H)),
            ?assertEqual(<<"base=1">>, maps:get(query, I)),
            {ok, E} = openai:copy(D, #{set_default_headers => [], set_default_query => #{}}),
            ?assertMatch({ok, _}, openai:get(E, <<"/value">>, opts())),
            Empty = observed(),
            ?assertNot(maps:is_key(<<"x-base">>, maps:get(headers, Empty))),
            ?assertEqual(<<>>, maps:get(query, Empty)),
            ?assertMatch({ok, _}, openai:get(C, <<"/value">>, opts())),
            ?assertEqual(<<"base=1">>, maps:get(query, observed())),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:get(C, <<"/value">>, #{
                    response_mode => json, headers => [{<<"X-Bad">>, <<"private\rvalue">>}]
                })
            ),
            no_request()
        end
    ).

modes(_) ->
    Sample = #{<<"id">> => <<"resp-local">>, <<"output">> => [], <<"future">> => null},
    Data = iolist_to_binary(json:encode(Sample)),
    Routes = #{
        <<"/v1/value">> => lists:duplicate(6, step(200, Data)),
        <<"/v1/list">> => [step(200, <<"[null,1,\"text\"]">>)],
        <<"/v1/null">> => [step(200, <<"null">>)],
        <<"/v1/text">> => [step(200, <<"text 世界"/utf8>>)],
        <<"/v1/bytes">> => [step(200, <<0, 255, 1>>), step(200, <<255>>)],
        <<"/v1/empty">> => [step(204, <<>>)],
        <<"/v1/bad">> => [step(200, <<"not json">>)]
    },
    with_server(#{routes => Routes}, #{}, fun(C, _) ->
        {ok, R} = openai:get(C, <<"/value">>, #{response_mode => responses}),
        ?assertEqual(Sample, openai_response:to_map(R)),
        ?assertEqual(<<"fake-public-id">>, openai_response:request_id(R)),
        ?assertMatch(#{status := 200, headers := [_ | _]}, openai_response:metadata(R)),
        {ok, Sample} = openai:get(C, <<"/value">>, opts()),
        lists:foreach(
            fun(Mode) ->
                {ok, Raw} = openai:get(C, <<"/value">>, #{response_mode => {raw, Mode}}),
                ?assertEqual(Data, openai_response:body(Raw)),
                {ok, Parsed} = openai_response:parse(Raw),
                case Mode of
                    json -> ?assertEqual(Sample, Parsed);
                    text -> ?assertEqual(Data, Parsed);
                    _ -> ?assertEqual(Data, openai_response:body(Parsed))
                end
            end,
            [responses, json, text, binary]
        ),
        ?assertEqual({ok, [null, 1, <<"text">>]}, openai:get(C, <<"/list">>, opts())),
        ?assertEqual({ok, null}, openai:get(C, <<"/null">>, opts())),
        {ok, Text} = openai:get(C, <<"/text">>, #{response_mode => text}),
        ?assertEqual(<<"text 世界"/utf8>>, Text),
        {ok, Bytes} = openai:get(C, <<"/bytes">>, #{response_mode => binary}),
        ?assertEqual(<<0, 255, 1>>, openai_response:body(Bytes)),
        ?assertEqual({ok, <<16#fffd/utf8>>}, openai:get(C, <<"/bytes">>, #{response_mode => text})),
        {ok, Empty} = openai:delete(C, <<"/empty">>, #{response_mode => binary}),
        ?assertEqual(<<>>, openai_response:body(Empty)),
        ?assertMatch({error, #{kind := invalid_response}}, openai:get(C, <<"/bad">>, opts())),
        ok = openai:close(C),
        ?assertEqual(Sample, openai_response:to_map(R)),
        ?assertEqual(<<"fake-public-id">>, openai_response:request_id(R)),
        ?assertEqual(<<0, 255, 1>>, openai_response:body(Bytes))
    end).

captures(_) ->
    with_server(#{}, #{}, fun(C, _) ->
        {ok, Bytes} = file:read_file(capture("success.body.json")),
        {ok, Raw} = openai:get(C, <<"/models">>, #{response_mode => {raw, json}}),
        ?assertEqual(Bytes, openai_response:body(Raw)),
        ?assertEqual({ok, json:decode(Bytes)}, openai_response:parse(Raw)),
        {ok, Bad} = openai:copy(C, #{api_key => <<"fake-invalid-key">>}),
        {ok, ErrorBytes} = file:read_file(capture("invalid-key.body.json")),
        lists:foreach(
            fun(Mode) ->
                {error, Error} = openai:get(Bad, <<"/models">>, #{response_mode => Mode}),
                ?assertMatch(#{kind := authentication_error, status := 401}, Error),
                ?assertEqual(ErrorBytes, maps:get(raw_body, Error)),
                ?assert(is_binary(maps:get(request_id, Error)))
            end,
            [json, {raw, json}]
        )
    end).

validation(_) ->
    Parent = self(),
    Provider = fun() ->
        Parent ! called_provider,
        <<"fake">>
    end,
    with_server(#{}, #{api_key => Provider}, fun(C, _) ->
        lists:foreach(
            fun(Options) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}}, openai:get(C, <<"/echo">>, Options)
                )
            end,
            [
                #{},
                #{response_mode => stream},
                #{response_mode => {raw, unsupported}},
                #{response_mode => json, cast_to => map},
                #{response_mode => json, stream => true},
                #{response_mode => json, files => []},
                #{response_mode => json, timeout => -1},
                #{response_mode => json, max_retries => true},
                #{response_mode => json, ref => make_ref()}
            ]
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai:post(C, <<"/echo">>, #{
                response_mode => json, json => #{<<"x">> => 1}, body => <<"bad">>
            })
        ),
        receive
            called_provider -> error(callback_on_invalid_request)
        after 0 -> ok
        end,
        no_request()
    end).

platform_headers(_) ->
    Platform = openai:platform_headers(),
    ?assertEqual(6, length(Platform)),
    ?assertEqual(<<"erlang">>, proplists:get_value(<<"X-Stainless-Lang">>, Platform)),
    ?assertEqual(<<"Erlang/OTP">>, proplists:get_value(<<"X-Stainless-Runtime">>, Platform)),
    ?assertEqual(
        list_to_binary(erlang:system_info(otp_release)),
        proplists:get_value(<<"X-Stainless-Runtime-Version">>, Platform)
    ),
    {ok, Version} = application:get_key(openai, vsn),
    ?assertEqual(
        list_to_binary(Version), proplists:get_value(<<"X-Stainless-Package-Version">>, Platform)
    ),
    with_server(
        #{},
        #{
            timeout => 1234,
            default_headers => [
                {<<"x-stainless-lang">>, <<"lower">>},
                {<<"X-Stainless-Lang">>, <<"upper">>},
                {<<"accept">>, <<"lower">>},
                {<<"Accept">>, <<"upper">>},
                {<<"content-type">>, <<"lower">>},
                {<<"Content-Type">>, <<"upper">>}
            ]
        },
        fun(C, _) ->
            ?assertMatch({ok, _}, openai:get(C, <<"/echo">>, opts())),
            H = maps:get(headers, observed()),
            ?assertEqual(<<"lower">>, maps:get(<<"x-stainless-lang">>, H)),
            ?assertEqual(<<"lower">>, maps:get(<<"accept">>, H)),
            ?assertNot(maps:is_key(<<"content-type">>, H)),
            ?assertEqual(<<"false">>, maps:get(<<"x-stainless-async">>, H)),
            ?assertEqual(<<"1.234">>, maps:get(<<"x-stainless-read-timeout">>, H)),
            ?assertEqual(<<"0">>, maps:get(<<"x-stainless-retry-count">>, H)),
            ?assertEqual(
                <<"OpenAI/Erlang ", (list_to_binary(Version))/binary>>,
                maps:get(<<"user-agent">>, H)
            ),
            {ok, D} = openai:copy(C, #{timeout => null, set_default_headers => []}),
            ?assertMatch(
                {ok, _},
                openai:get(D, <<"/echo">>, (opts())#{
                    headers => [
                        {<<"X-Stainless-Lang">>, omit},
                        {<<"X-Stainless-Async">>, <<"custom">>},
                        {<<"x-stainless-retry-count">>, omit}
                    ]
                })
            ),
            DH = maps:get(headers, observed()),
            ?assertNot(maps:is_key(<<"x-stainless-lang">>, DH)),
            ?assertNot(maps:is_key(<<"x-stainless-read-timeout">>, DH)),
            ?assertNot(maps:is_key(<<"x-stainless-retry-count">>, DH)),
            ?assertEqual(<<"custom">>, maps:get(<<"x-stainless-async">>, DH)),
            ?assertMatch(
                {ok, _},
                openai:get(C, <<"/echo">>, (opts())#{
                    timeout => 2500,
                    headers => [{<<"x-stainless-read-timeout">>, <<"custom">>}]
                })
            ),
            ?assertEqual(
                <<"custom">>,
                maps:get(<<"x-stainless-read-timeout">>, maps:get(headers, observed()))
            ),
            Huge = 1 bsl 1100,
            ?assertMatch(
                {ok, _},
                openai:get(C, <<"/echo">>, (opts())#{
                    timeout =>
                        #{connect => 1000, read => Huge, write => 1000, pool => null}
                })
            ),
            HugeHeader = maps:get(<<"x-stainless-read-timeout">>, maps:get(headers, observed())),
            [Whole, _] = binary:split(HugeHeader, <<".">>),
            ?assertEqual(Huge div 1000, binary_to_integer(Whole)),
            ?assertMatch({ok, _}, openai:post(C, <<"/echo">>, (opts())#{json => #{<<"x">> => 1}})),
            PostHeaders = maps:get(headers, observed()),
            ?assertEqual(<<"lower">>, maps:get(<<"content-type">>, PostHeaders))
        end
    ).

precedence(_) ->
    with_server(
        #{},
        #{
            default_headers => [{<<"X-Default">>, <<"base">>}],
            default_query => #{<<"n">> => 1}
        },
        fun(C, _) ->
            {ok, D} = openai:copy(C, #{
                default_headers => [{<<"X-Default">>, <<"copy">>}],
                default_query => #{<<"n">> => 2}
            }),
            {ok, Echo} = openai:get(D, <<"/echo">>, (opts())#{
                headers => [{<<"X-Default">>, <<"request">>}, {<<"Authorization">>, omit}],
                query => [{<<"n">>, 3}, {<<"tag">>, <<"a">>}, {<<"tag">>, <<"b">>}]
            }),
            ?assertEqual(<<"n=3&tag=a&tag=b">>, maps:get(<<"query">>, Echo)),
            ?assertNot(maps:is_key(<<"authorization">>, maps:get(<<"headers">>, Echo))),
            H = maps:get(headers, observed()),
            ?assertEqual(<<"request">>, maps:get(<<"x-default">>, H)),
            ?assertMatch({ok, _}, openai:get(C, <<"/echo">>, opts())),
            Info = observed(),
            ?assertEqual(<<"n=1">>, maps:get(query, Info)),
            ?assertEqual(<<"base">>, maps:get(<<"x-default">>, maps:get(headers, Info)))
        end
    ).

retries(_) ->
    Parent = self(),
    Provider = fun() ->
        Parent ! {provider, self()},
        receive
            {key, K} -> K
        end
    end,
    Error = <<"{\"error\":{\"message\":\"fake failure\",\"code\":\"fake\"}}">>,
    Routes = #{
        <<"/v1/run">> => [step(503, Error), step(200, <<"{\"ok\":true}">>)],
        <<"/v1/exhaust">> => [step(429, Error), step(429, Error)]
    },
    with_server(#{routes => Routes}, #{api_key => Provider, max_retries => 0}, fun(C, _) ->
        H = async(fun() ->
            openai:post(C, <<"/run">>, (opts())#{
                max_retries => 1, json => #{<<"replay">> => true}
            })
        end),
        provider() ! {key, <<"fake-first">>},
        A = observed(),
        provider() ! {key, <<"fake-second">>},
        B = observed(),
        ?assertEqual({ok, #{<<"ok">> => true}}, result(H)),
        ?assertEqual(maps:get(body, A), maps:get(body, B)),
        ?assertEqual(<<"Bearer fake-first">>, maps:get(authorization, A)),
        ?assertEqual(<<"Bearer fake-second">>, maps:get(authorization, B)),
        {ok, D} = openai:copy(C, #{api_key => <<"fake">>}),
        {error, E} = openai:get(D, <<"/exhaust">>, (opts())#{max_retries => 1}),
        ?assertMatch(#{kind := rate_limit, status := 429, raw_body := Error}, E),
        _ = observed(),
        _ = observed(),
        no_request()
    end).

foreign_metadata(_) ->
    Target = openai_https_fixture:start(#{observer => self()}),
    try
        with_server(
            #{},
            #{
                default_headers => [{<<"X-Account">>, <<"fake-account">>}],
                organization => <<"fake-org">>,
                project => <<"fake-project">>
            },
            fun(C, _) ->
                {ok, Config} = openai_client:config(C),
                #{transport := #{tls := TLS}} = Config,
                {ok, D} = openai:copy(C, #{
                    tls => #{
                        cacerts =>
                            proplists:get_value(cacerts, TLS) ++ maps:get(cacerts, Target)
                    }
                }),
                ?assertMatch(
                    {ok, _},
                    openai:get(
                        D,
                        <<(maps:get(url, Target))/binary, "v1/echo">>,
                        (opts())#{headers => [{<<"Authorization">>, omit}]}
                    )
                ),
                Info = observed(),
                H = maps:get(headers, Info),
                ?assertEqual(undefined, maps:get(authorization, Info)),
                ?assertEqual(<<"erlang">>, maps:get(<<"x-stainless-lang">>, H)),
                ?assertEqual(<<"Erlang/OTP">>, maps:get(<<"x-stainless-runtime">>, H)),
                lists:foreach(
                    fun(Name) ->
                        ?assertNot(maps:is_key(Name, H))
                    end,
                    [<<"x-account">>, <<"openai-organization">>, <<"openai-project">>]
                )
            end
        )
    after
        ok = openai_https_fixture:stop(Target)
    end.

timeouts(_) ->
    with_server(#{}, #{timeout => null, max_retries => 0}, fun(C, Co) ->
        ?assertMatch(
            {error, #{kind := timeout, phase := total}},
            openai:get(C, <<"/hold">>, (opts())#{total_timeout_ms => 0})
        ),
        no_request(),
        H = async(fun() ->
            openai:get(C, <<"/hold">>, (opts())#{timeout => 100})
        end),
        _ = observed(),
        Rs = resources(Co),
        ?assertMatch({error, #{kind := timeout, phase := read}}, result(H)),
        downs(Rs),
        ?assertEqual(false, openai:is_closed(C)),
        ?assertMatch({ok, _}, openai:get(C, <<"/echo">>, opts())),
        _ = observed()
    end).

concurrency(_) ->
    with_server(#{}, #{}, fun(C, _) ->
        {ok, D} = openai:copy(C, #{api_key => <<"fake-other">>}),
        First = async(fun() ->
            openai:get(C, <<"/hold">>, #{response_mode => binary})
        end),
        {H1, I1} = observation(),
        Second = async(fun() ->
            openai:get(D, <<"/hold">>, #{response_mode => binary})
        end),
        {H2, I2} = observation(),
        ?assertEqual(<<"Bearer fake-test-key">>, maps:get(authorization, I1)),
        ?assertEqual(<<"Bearer fake-other">>, maps:get(authorization, I2)),
        ?assertNotEqual(maps:get(connection, I1), maps:get(connection, I2)),
        H2 ! release,
        {ok, R2} = result(Second),
        H1 ! release,
        {ok, R1} = result(First),
        ok = openai:close(D),
        ?assertEqual(<<"released">>, openai_response:body(R1)),
        ?assertEqual(<<"released">>, openai_response:body(R2)),
        ?assertEqual(true, openai:is_closed(C))
    end).

cleanup(_) ->
    lists:foreach(
        fun(Action) ->
            with_server(#{}, #{}, fun(C, Co) ->
                H =
                    {Owner, _, _} = async(fun() ->
                        openai:get(C, <<"/hold">>, #{response_mode => binary})
                    end),
                _ = observed(),
                Rs = resources(Co),
                case Action of
                    owner ->
                        exit(Owner, kill),
                        owner_down(H);
                    client ->
                        case openai:close(C) of
                            ok ->
                                ok;
                            {error, #{kind := timeout, close_state := closing}} ->
                                %% Existing finite close guard may race Gun escalation.
                                ?assertEqual(true, openai:is_closed(C))
                        end,
                        ?assertMatch({error, #{kind := closed}}, result(H))
                end,
                downs(Rs),
                case Action of
                    client -> ok = openai:close(C);
                    owner -> ok
                end,
                case Action of
                    owner ->
                        ?assertMatch({ok, _}, openai:get(C, <<"/echo">>, opts())),
                        _ = observed();
                    client ->
                        ?assertEqual(true, openai:is_closed(C))
                end
            end)
        end,
        [owner, client]
    ).

opts() ->
    #{response_mode => json}.

step(Status, Body) ->
    #{
        response => #{
            status => Status,
            body => Body,
            headers => #{
                <<"x-request-id">> => <<"fake-public-id">>,
                <<"retry-after-ms">> => <<"1">>,
                <<"content-type">> => <<"application/json">>
            }
        }
    }.

capture(File) ->
    filename:join([
        filename:dirname(code:which(openai_https_fixture)), "openai_http_SUITE_data", File
    ]).

with_server(Settings, Options, Fun) ->
    F = openai_https_fixture:start(Settings#{observer => self()}),
    Before = children(),
    try
        {ok, C} = openai:new(
            maps:merge(
                #{
                    api_key => <<"fake-test-key">>,
                    trust_env => false,
                    base_url => <<(maps:get(url, F))/binary, "v1">>,
                    tls => #{cacerts => maps:get(cacerts, F)}
                },
                Options
            )
        ),
        [Co] = children() -- Before,
        try
            Fun(C, Co)
        after
            Rs =
                try
                    resources(Co)
                catch
                    exit:{noproc, _} -> []
                end,
            ok = openai:close(C),
            downs(Rs)
        end,
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai_https_fixture:stop(F)
    end.

children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].

async(Fun) ->
    Parent = self(),
    Token = make_ref(),
    {P, M} = spawn_monitor(fun() ->
        Parent ! {Token, self(), Fun()},
        receive
            finish -> ok
        end
    end),
    {P, M, Token}.

result({P, M, Token}) ->
    receive
        {Token, P, R} ->
            ?assertEqual({messages, []}, process_info(P, messages)),
            P ! finish,
            down(M, P),
            R
    after 5000 -> error(no_result)
    end.

owner_down({P, M, _}) ->
    down(M, P).

observation() ->
    receive
        {fixture_request, Handler, Info} -> {Handler, Info}
    after 3000 -> error(no_observation)
    end.

observed() ->
    {_, I} = observation(),
    I.

provider() ->
    receive
        {provider, P} -> P
    after 3000 -> error(no_provider)
    end.

no_request() ->
    receive
        {fixture_request, _, _} -> error(unexpected_request)
    after 0 -> ok
    end.

resources(Co) ->
    #{connections := Entries, requests := Requests} = sys:get_state(Co),
    Ps =
        [P || E <- maps:values(Entries), K <- [worker, gun], P <- [maps:get(K, E)], is_pid(P)] ++
            [P || #{pid := P} <- maps:values(Requests)],
    [{P, monitor(process, P)} || P <- lists:usort(Ps)].

downs(Rs) ->
    lists:foreach(
        fun({P, M}) ->
            down(M, P)
        end,
        Rs
    ).

down(M, P) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 5000 -> error(resource_not_closed)
    end.
