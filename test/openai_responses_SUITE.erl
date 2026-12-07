%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    capture/1,
    parameters/1,
    presence/1,
    precedence/1,
    invalid/1,
    outcomes/1,
    errors/1,
    descriptors/1,
    retry_timeout/1,
    raw_boundaries/1,
    retrieve_paths/1,
    retrieve_query/1,
    delete_cast/1,
    delete_headers/1,
    stored_errors/1,
    stored_values/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        capture,
        parameters,
        presence,
        precedence,
        invalid,
        outcomes,
        errors,
        descriptors,
        retry_timeout,
        raw_boundaries,
        retrieve_paths,
        retrieve_query,
        delete_cast,
        delete_headers,
        stored_errors,
        stored_values
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

capture(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "create.body.json")
    ),
    ?assertEqual(2235, byte_size(Bytes)),
    ?assertEqual(
        <<"4C71E853712D9DF89C91C346CD4D1F9CEC2D8828B1B6BBB66F3B34DE11EBED29">>,
        binary:encode_hex(crypto:hash(sha256, Bytes))
    ),
    ?assertNotEqual(10, binary:last(Bytes)),
    with_server([step(200, Bytes), step(200, Bytes)], #{}, fun(C) ->
        Params = #{
            model => <<"gpt-6-luna">>,
            input => <<"Reply with exactly OK.">>,
            max_output_tokens => 32,
            reasoning => #{<<"effort">> => <<"none">>},
            stream => false,
            background => false,
            store => false
        },
        {ok, Response} = openai_responses:create(C, Params),
        I = observed(),
        ?assertEqual(<<"POST">>, maps:get(method, I)),
        ?assertEqual(<<"/v1/responses">>, maps:get(path, I)),
        ?assertEqual(<<"Bearer fake-test-key">>, maps:get(authorization, I)),
        ?assertEqual(<<"application/json">>, maps:get(<<"content-type">>, maps:get(headers, I))),
        ?assertEqual(<<"OK">>, openai_response:output_text(Response)),
        ?assertEqual(pinned_capture(Config, "create"), openai_response:to_map(Response)),
        ?assertEqual(<<"local-create-id">>, openai_response:request_id(Response)),
        {ok, Raw} = openai_responses:create(C, Params, #{response_mode => {raw, responses}}),
        _ = observed(),
        ?assertEqual(Bytes, openai_response:body(Raw)),
        ?assertMatch(
            #{status := 200, request_id := <<"local-create-id">>},
            openai_response:metadata(Raw)
        ),
        {ok, Parsed} = openai_response:parse(Raw),
        ?assertEqual({ok, Parsed}, openai_response:parse(Raw)),
        ?assertEqual(pinned_capture(Config, "create"), openai_response:to_map(Parsed)),
        ok = openai:close(C),
        ?assertEqual(Bytes, openai_response:body(Raw)),
        ?assertEqual({ok, Parsed}, openai_response:parse(Raw)),
        ?assertEqual(<<"OK">>, openai_response:output_text(Response))
    end).

parameters(_) ->
    Params = #{
        access_programs => #{<<"cyber">> => <<"standard">>},
        background => true,
        context_management => [#{<<"type">> => <<"compaction">>, <<"compact_threshold">> => 1000}],
        conversation => <<"conversation">>,
        image => #{<<"context_compression">> => <<"auto">>},
        include => [<<"file_search_call.results">>],
        input => <<"Hi 世界 🙂"/utf8>>,
        instructions => <<"instructions">>,
        max_output_tokens => 16,
        max_tool_calls => 0,
        metadata => #{<<"foo">> => <<"value">>},
        model => <<"future-model">>,
        moderation => #{
            <<"model">> => <<"model">>,
            <<"policy">> => #{<<"input">> => #{<<"mode">> => <<"score">>}}
        },
        parallel_tool_calls => true,
        previous_response_id => <<"response-id">>,
        prompt => #{<<"id">> => <<"prompt-id">>, <<"variables">> => #{<<"foo">> => null}},
        prompt_cache_key => <<"cache">>,
        prompt_cache_options => #{<<"mode">> => <<"implicit">>},
        prompt_cache_retention => <<"in_memory">>,
        reasoning => #{<<"effort">> => <<"none">>},
        safety_identifier => <<"safe">>,
        service_tier => <<"auto">>,
        store => false,
        stream => false,
        stream_options => #{<<"include_obfuscation">> => true},
        temperature => 1,
        text => #{
            <<"format">> => #{
                <<"type">> => <<"json_schema">>,
                <<"name">> => <<"test">>,
                <<"schema">> => #{<<"type">> => <<"object">>, <<"future">> => null}
            }
        },
        tool_choice => <<"none">>,
        tools => [#{<<"type">> => <<"future_tool">>, <<"future">> => [null]}],
        top_logprobs => 0,
        top_p => 1,
        truncation => <<"auto">>,
        user => <<"fake-user">>
    },
    Expected = maps:from_list([{atom_to_binary(K), V} || {K, V} <- maps:to_list(Params)]),
    with_server([step(200, response())], #{}, fun(C) ->
        {ok, _} = openai_responses:create(C, Params),
        ?assertEqual(Expected, sent_body()),
        ?assertEqual(33, map_size(Expected))
    end).

presence(_) ->
    Cases = [
        {#{}, #{}},
        {#{model => undefined, input => omit, stream => null, store => null}, #{
            <<"stream">> => null, <<"store">> => null
        }},
        {
            #{
                input => [
                    #{
                        <<"role">> => <<"user">>,
                        <<"content">> =>
                            [
                                #{
                                    <<"type">> => <<"input_text">>,
                                    <<"text">> => <<"Unicode 世界"/utf8>>,
                                    <<"future">> => omit
                                }
                            ],
                        <<"phase">> => undefined
                    }
                ],
                reasoning => #{<<"effort">> => undefined, <<"summary">> => null},
                metadata => #{<<"keep">> => null},
                tools => []
            },
            #{
                <<"input">> => [
                    #{
                        <<"role">> => <<"user">>,
                        <<"content">> =>
                            [#{<<"type">> => <<"input_text">>, <<"text">> => <<"Unicode 世界"/utf8>>}]
                    }
                ],
                <<"reasoning">> => #{<<"summary">> => null},
                <<"metadata">> => #{<<"keep">> => null},
                <<"tools">> => []
            }
        }
    ],
    with_server([step(200, response()) || _ <- Cases], #{}, fun(C) ->
        lists:foreach(
            fun({P, E}) ->
                {ok, _} = openai_responses:create(C, P),
                ?assertEqual(E, sent_body())
            end,
            Cases
        )
    end).

precedence(_) ->
    Defaults = #{
        default_headers => [{<<"X-Layer">>, <<"client">>}],
        default_query => #{<<"tag">> => [<<"client">>], <<"keep">> => <<"yes">>}
    },
    with_server([step(200, response()), step(200, response())], Defaults, fun(C) ->
        {ok, _} = openai_responses:create(
            C,
            #{
                model => <<"named">>,
                input => <<"remove">>,
                text => #{<<"format">> => #{<<"type">> => <<"text">>}}
            },
            #{
                extra_headers => [{<<"x-layer">>, <<"request">>}, {<<"Authorization">>, omit}],
                extra_query => [{<<"tag">>, <<"a">>}, {<<"tag">>, <<"b">>}],
                extra_body => #{
                    <<"model">> => <<"extra">>,
                    <<"input">> => omit,
                    <<"future">> => #{<<"null">> => null},
                    <<"text">> => #{<<"verbosity">> => <<"low">>}
                }
            }
        ),
        I = observed(),
        ?assertEqual(undefined, maps:get(authorization, I)),
        ?assertEqual(<<"request">>, maps:get(<<"x-layer">>, maps:get(headers, I))),
        ?assertEqual(<<"keep=yes&tag=a&tag=b">>, maps:get(query, I)),
        ?assertEqual(
            #{
                <<"model">> => <<"extra">>,
                <<"future">> => #{<<"null">> => null},
                <<"text">> => #{<<"verbosity">> => <<"low">>}
            },
            json:decode(maps:get(body, I))
        ),
        {ok, _} = openai_responses:create(
            C,
            #{model => <<"keep">>},
            #{extra_headers => null, extra_query => null, extra_body => #{<<"model">> => undefined}}
        ),
        J = observed(),
        ?assertEqual(#{<<"model">> => <<"keep">>}, json:decode(maps:get(body, J))),
        ?assertEqual(<<"Bearer fake-test-key">>, maps:get(authorization, J)),
        ?assertEqual(<<"client">>, maps:get(<<"x-layer">>, maps:get(headers, J)))
    end).

invalid(_) ->
    Parent = self(),
    Options = #{
        api_key => fun() ->
            Parent ! provider_called,
            <<"fake">>
        end
    },
    Cases = [
        {#{model => <<"a">>, <<"model">> => <<"b">>}, #{}, invalid_argument},
        {#{<<"model">> => <<"binary-only">>}, #{}, invalid_argument},
        {#{future => 1}, #{}, unsupported_option},
        {#{}, #{extra_body => #{model => <<"a">>, <<"model">> => <<"b">>}}, invalid_argument},
        {#{stream => <<"invalid">>}, #{}, invalid_argument},
        {#{}, #{extra_body => #{<<"stream">> => <<"invalid">>}}, invalid_argument},
        {#{}, #{response_mode => json}, unsupported_option},
        {#{}, #{<<"timeout">> => 1, timeout => 2}, unsupported_option},
        {#{metadata => #{<<"bad">> => omit}}, #{}, invalid_argument},
        {
            #{input => [#{<<"type">> => <<"future">>, <<"value">> => undefined}]},
            #{},
            invalid_argument
        },
        {
            #{text => #{<<"format">> => #{<<"schema">> => #{<<"bad">> => omit}}}},
            #{},
            invalid_argument
        }
    ],
    with_server([], Options, fun(C) ->
        lists:foreach(
            fun({P, O, K}) ->
                ?assertMatch({error, #{kind := K}}, openai_responses:create(C, P, O))
            end,
            Cases
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_responses:create(C, json:decode(<<"[]">>), #{})
        ),
        receive
            provider_called -> error(provider_called_on_invalid)
        after 0 -> ok
        end,
        receive
            {fixture_request, _, _} -> error(unexpected_request)
        after 0 -> ok
        end
    end).

outcomes(_) ->
    Base = json:decode(response()),
    Values = [
        Base#{
            <<"status">> => <<"failed">>,
            <<"error">> => #{<<"code">> => <<"server_error">>, <<"message">> => <<"model failed">>}
        },
        Base#{
            <<"status">> => <<"incomplete">>,
            <<"incomplete_details">> => #{<<"reason">> => <<"max_output_tokens">>}
        },
        Base#{
            <<"output">> => [
                #{
                    <<"type">> => <<"message">>,
                    <<"content">> =>
                        [#{<<"type">> => <<"refusal">>, <<"refusal">> => <<"no">>}]
                }
            ]
        },
        #{
            <<"output">> => [
                #{
                    <<"type">> => <<"message">>,
                    <<"content">> =>
                        [
                            #{<<"type">> => <<"output_text">>, <<"text">> => <<"a">>},
                            #{<<"type">> => <<"output_text">>, <<"text">> => null},
                            #{<<"type">> => <<"output_text">>},
                            #{<<"type">> => <<"output_text">>, <<"text">> => <<"b">>}
                        ]
                }
            ],
            <<"future">> => #{<<"null">> => null}
        }
    ],
    with_server([step(200, json:encode(V)) || V <- Values], #{}, fun(C) ->
        lists:foreach(
            fun(V) ->
                {ok, R} = openai_responses:create(C, #{}),
                _ = observed(),
                ?assertEqual(V, openai_response:to_map(R))
            end,
            Values
        )
    end).

errors(_) ->
    Statuses = [400, 401, 403, 404, 409, 422, 429, 500],
    Body =
        <<"{\"error\":{\"message\":\"synthetic\",\"type\":\"invalid_request_error\",\"code\":\"test\",\"param\":null}}">>,
    Steps =
        [step(S, Body) || S <- Statuses] ++ [step(200, <<"not-json">>), step(503, <<"not-json">>)],
    with_server(Steps, #{}, fun(C) ->
        lists:foreach(
            fun(S) ->
                {error, E} = openai_responses:create(C, #{}, #{response_mode => {raw, responses}}),
                _ = observed(),
                ?assertEqual(S, maps:get(status, E)),
                ?assertEqual(Body, maps:get(raw_body, E)),
                ?assertEqual(maps:get(<<"error">>, json:decode(Body)), maps:get(body, E)),
                ?assertEqual(<<"local-create-id">>, maps:get(request_id, E))
            end,
            Statuses
        ),
        ?assertMatch({error, #{kind := invalid_response}}, openai_responses:create(C, #{})),
        _ = observed(),
        ?assertMatch(
            {error, #{kind := internal_server_error, raw_body := <<"not-json">>}},
            openai_responses:create(C, #{})
        ),
        _ = observed()
    end).

descriptors(_) ->
    Data = #{
        <<"usage">> => #{
            <<"input_tokens">> => 1,
            <<"output_tokens">> => 2,
            <<"total_tokens">> => 3,
            <<"input_tokens_details">> => #{
                <<"cached_tokens">> => 0, <<"cache_write_tokens">> => 0
            },
            <<"output_tokens_details">> => #{<<"reasoning_tokens">> => 0}
        },
        <<"reasoning">> => #{<<"effort">> => <<"none">>},
        <<"incomplete_details">> => #{},
        <<"error">> => #{
            <<"code">> => <<"server_error">>,
            <<"message">> => <<"failed">>
        },
        <<"future">> => #{<<"null">> => null}
    },
    with_server([step(200, json:encode(Data))], #{}, fun(C) ->
        {ok, R} = openai_responses:create(C, #{}),
        _ = observed(),
        ?assertEqual(Data, openai_response:to_map(R)),
        D = openai_response:to_map(R, #{exclude_unset => false}),
        ?assertEqual(
            null,
            maps:get(
                <<"cache_write_tokens_details">>,
                maps:get(<<"input_tokens_details">>, maps:get(<<"usage">>, D))
            )
        ),
        ?assertEqual(null, maps:get(<<"summary">>, maps:get(<<"reasoning">>, D))),
        ?assertEqual(null, maps:get(<<"reason">>, maps:get(<<"incomplete_details">>, D))),
        ?assertEqual(null, maps:get(<<"param">>, maps:get(<<"error">>, D))),
        ?assertEqual(#{<<"null">> => null}, maps:get(<<"future">>, D)),
        ?assertEqual(Data, json:decode(openai_response:to_json(R))),
        ?assertNot(maps:is_key(<<"request_id">>, openai_response:to_map(R)))
    end).

retry_timeout(_) ->
    Parent = self(),
    Options = #{
        api_key => fun() ->
            Parent ! callback,
            <<"fake">>
        end
    },
    with_server([step(500, response()), step(200, response())], Options, fun(C) ->
        P = #{input => <<"replay"/utf8>>},
        {ok, _} = openai_responses:create(C, P, #{
            max_retries => 1, timeout => 5000, total_timeout_ms => 5000
        }),
        A = observed(),
        B = observed(),
        ?assertEqual(maps:get(body, A), maps:get(body, B)),
        receive
            callback -> ok
        after 1000 -> error(no_callback)
        end,
        receive
            callback -> ok
        after 1000 -> error(no_refresh)
        end,
        ?assertMatch(
            {error, #{kind := timeout}},
            openai_responses:create(C, #{}, #{total_timeout_ms => 0})
        ),
        receive
            {fixture_request, _, _} -> error(unexpected_request)
        after 0 -> ok
        end
    end).

raw_boundaries(_) ->
    Steps = [
        #{
            response => #{
                status => 200,
                body => response(),
                headers => #{<<"content-type">> => <<"application/json">>}
            }
        },
        step(200, <<"not-json">>)
    ],
    with_server(Steps, #{}, fun(C) ->
        {ok, Raw} = openai_responses:create(C, #{}, #{response_mode => {raw, responses}}),
        _ = observed(),
        ?assertEqual(undefined, openai_response:request_id(Raw)),
        ?assertMatch(#{request_id := undefined}, openai_response:metadata(Raw)),
        {ok, Parsed} = openai_response:parse(Raw),
        ?assertEqual(undefined, openai_response:request_id(Parsed)),
        {ok, Bad} = openai_responses:create(C, #{}, #{response_mode => {raw, responses}}),
        _ = observed(),
        ?assertEqual(<<"not-json">>, openai_response:body(Bad)),
        ?assertMatch(
            {error, #{kind := invalid_response, raw_body := <<"not-json">>}},
            openai_response:parse(Bad)
        ),
        ok = openai:close(C),
        ?assertEqual({ok, Parsed}, openai_response:parse(Raw))
    end).

retrieve_paths(_) ->
    IDs = [
        {<<"simple">>, <<"simple">>},
        {<<"a/b %雪?#"/utf8>>, <<"a%2Fb%20%25%E9%9B%AA%3F%23">>},
        {<<"%2e">>, <<"%252e">>}
    ],
    Routes = maps:from_list([
        {<<"/v1/responses/", Path/binary>>, [step(200, response())]}
     || {_, Path} <- IDs
    ]),
    with_routes(Routes, #{}, fun(C) ->
        lists:foreach(
            fun({ID, Path}) ->
                {ok, _} = openai_responses:retrieve(C, ID),
                I = observed(),
                ?assertEqual(<<"/v1/responses/", Path/binary>>, maps:get(path, I)),
                ?assertEqual(<<"GET">>, maps:get(method, I)),
                ?assertEqual(<<>>, maps:get(body, I)),
                ?assertNot(maps:is_key(<<"content-type">>, maps:get(headers, I)))
            end,
            IDs
        )
    end).

retrieve_query(_) ->
    Routes = #{<<"/v1/responses/fake">> => [step(200, response()) || _ <- [1, 2, 3]]},
    Options = #{default_query => #{<<"include">> => [<<"client">>], <<"keep">> => <<"yes">>}},
    with_routes(Routes, Options, fun(C) ->
        {ok, _} = openai_responses:retrieve(
            C,
            <<"fake">>,
            #{
                include => [<<"reasoning.encrypted_content">>],
                include_obfuscation => false,
                starting_after => 0,
                stream => false
            },
            #{
                extra_query => [{<<"tag">>, <<"a">>}, {<<"tag">>, <<"b">>}],
                extra_headers => [
                    {<<"X-Layer">>, <<"request">>}, {<<"Content-Type">>, <<"ignored">>}
                ],
                extra_body => #{<<"stream">> => true, <<"ignored">> => null}
            }
        ),
        A = observed(),
        ?assertEqual(
            <<"keep=yes&include%5B%5D=reasoning.encrypted_content&include_obfuscation=false&starting_after=0&stream=false&tag=a&tag=b">>,
            maps:get(query, A)
        ),
        ?assertEqual(<<>>, maps:get(body, A)),
        ?assertNot(maps:is_key(<<"content-type">>, maps:get(headers, A))),
        ?assertEqual(<<"request">>, maps:get(<<"x-layer">>, maps:get(headers, A))),
        {ok, _} = openai_responses:retrieve(
            C,
            <<"fake">>,
            #{include => [<<"named">>]},
            #{extra_query => #{<<"include">> => omit}}
        ),
        ?assertEqual(<<"keep=yes">>, maps:get(query, observed())),
        {ok, _} = openai_responses:retrieve(
            C,
            <<"fake">>,
            #{include => [<<"named">>], stream => null},
            #{extra_query => #{<<"include">> => undefined}}
        ),
        ?assertEqual(<<"include%5B%5D=named&keep=yes">>, maps:get(query, observed()))
    end).

delete_cast(_) ->
    Bodies = [
        {200, <<"{\"deleted\":true}">>}, {204, <<>>}, {200, <<"not JSON">>}, {200, <<255, 0>>}
    ],
    Routes = #{
        <<"/v1/responses/fake">> => lists:append([[step(S, B), step(S, B)] || {S, B} <- Bodies])
    },
    with_routes(Routes, #{}, fun(C) ->
        Values = lists:map(
            fun({S, B}) ->
                ?assertEqual({ok, null}, openai_responses:delete(C, <<"fake">>)),
                I = observed(),
                ?assertEqual(<<"DELETE">>, maps:get(method, I)),
                ?assertEqual(<<>>, maps:get(body, I)),
                ?assertEqual(<<"*/*">>, maps:get(<<"accept">>, maps:get(headers, I))),
                ?assertEqual(
                    <<"application/json">>, maps:get(<<"content-type">>, maps:get(headers, I))
                ),
                {ok, Raw} = openai_responses:delete(C, <<"fake">>, #{response_mode => {raw, none}}),
                _ = observed(),
                ?assertEqual(B, openai_response:body(Raw)),
                ?assertMatch(
                    #{status := S, request_id := <<"local-create-id">>},
                    openai_response:metadata(Raw)
                ),
                ?assertEqual({ok, null}, openai_response:parse(Raw)),
                ?assertEqual({ok, null}, openai_response:parse(Raw)),
                Raw
            end,
            Bodies
        ),
        ok = openai:close(C),
        lists:foreach(
            fun(Raw) ->
                ?assertEqual({ok, null}, openai_response:parse(Raw))
            end,
            Values
        )
    end).

delete_headers(_) ->
    Routes = #{<<"/v1/responses/fake">> => [step(200, <<>>) || _ <- [1, 2, 3]]},
    with_routes(
        Routes,
        #{
            default_headers => [
                {<<"Content-Type">>, <<"client/type">>},
                {<<"Accept">>, <<"client/accept">>}
            ]
        },
        fun(C) ->
            ?assertEqual(
                {ok, null},
                openai_responses:delete(
                    C,
                    <<"fake">>,
                    #{extra_headers => [{<<"accept">>, <<"lower">>}, {<<"Accept">>, <<"upper">>}]}
                )
            ),
            A = observed(),
            ?assertEqual(<<"lower">>, maps:get(<<"accept">>, maps:get(headers, A))),
            ?assertEqual(<<"client/type">>, maps:get(<<"content-type">>, maps:get(headers, A))),
            ?assertEqual(
                {ok, null},
                openai_responses:delete(
                    C,
                    <<"fake">>,
                    #{extra_headers => [{<<"Accept">>, omit}, {<<"Content-Type">>, omit}]}
                )
            ),
            B = observed(),
            ?assertEqual(<<"*/*">>, maps:get(<<"accept">>, maps:get(headers, B))),
            ?assertNot(maps:is_key(<<"content-type">>, maps:get(headers, B))),
            ?assertEqual(
                {ok, null},
                openai_responses:delete(
                    C,
                    <<"fake">>,
                    #{
                        extra_headers => [{<<"Accept">>, undefined}],
                        extra_body => #{<<"reason">> => null}
                    }
                )
            ),
            D = observed(),
            ?assertEqual(<<"*/*">>, maps:get(<<"accept">>, maps:get(headers, D))),
            ?assertEqual(#{<<"reason">> => null}, json:decode(maps:get(body, D)))
        end
    ).

stored_errors(_) ->
    Parent = self(),
    External = json:decode(
        <<"{\"stream\":\"invalid\",\"retrieve\":\"none\",\"delete\":\"responses\"}">>
    ),
    Modes = #{<<"none">> => none, <<"responses">> => responses},
    with_routes(
        #{},
        #{
            api_key => fun() ->
                Parent ! provider_called,
                <<"fake">>
            end
        },
        fun(C) ->
            lists:foreach(
                fun(ID) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}}, openai_responses:retrieve(C, ID)
                    ),
                    ?assertMatch(
                        {error, #{kind := invalid_argument}}, openai_responses:delete(C, ID)
                    )
                end,
                [<<>>, <<".">>, <<"..">>, <<255>>]
            ),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_responses:retrieve(
                    C,
                    <<"fake">>,
                    maps:put(include, [], json:decode(<<"{\"include\":[]}">>))
                )
            ),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_responses:retrieve(C, <<"fake">>, #{
                    stream => maps:get(<<"stream">>, External)
                })
            ),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_responses:retrieve(
                    C,
                    <<"fake">>,
                    #{},
                    #{extra_query => [{<<"stream">>, false}, {<<"stream">>, <<"invalid">>}]}
                )
            ),
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                openai_responses:delete(C, <<"fake">>, #{
                    response_mode => maps:get(maps:get(<<"delete">>, External), Modes)
                })
            ),
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                openai_responses:retrieve(C, <<"fake">>, #{}, #{
                    response_mode => maps:get(maps:get(<<"retrieve">>, External), Modes)
                })
            ),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_responses:delete(
                    C,
                    <<"fake">>,
                    #{extra_body => #{<<"not-pruned">> => omit}}
                )
            ),
            receive
                provider_called -> error(unexpected_provider)
            after 0 -> ok
            end
        end
    ),
    Body = <<"{\"error\":{\"message\":\"fake missing\",\"type\":\"invalid_request_error\"}}">>,
    Routes = #{<<"/v1/responses/fake">> => [step(404, Body), step(500, <<"not JSON">>)]},
    with_routes(Routes, #{}, fun(C) ->
        ?assertMatch(
            {error, #{kind := not_found, raw_body := Body}},
            openai_responses:retrieve(C, <<"fake">>)
        ),
        _ = observed(),
        ?assertMatch(
            {error, #{kind := internal_server_error, raw_body := <<"not JSON">>}},
            openai_responses:delete(C, <<"fake">>, #{response_mode => {raw, none}})
        ),
        _ = observed()
    end).

stored_values(Config) ->
    {ok, Body} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "retrieve.body.json")
    ),
    {ok, Ack} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "delete.body.json")
    ),
    with_routes(
        #{<<"/v1/responses/fake">> => [step(200, Body), step(200, Body), step(200, Ack)]}, #{}, fun(
            C
        ) ->
            {ok, R} = openai_responses:retrieve(C, <<"fake">>, #{}),
            _ = observed(),
            {ok, Raw} = openai_responses:retrieve(C, <<"fake">>, #{}, #{
                response_mode => {raw, responses}
            }),
            _ = observed(),
            {ok, P} = openai_response:parse(Raw),
            ?assertEqual(Body, openai_response:body(Raw)),
            ?assertEqual(pinned_capture(Config, "retrieve"), openai_response:to_map(P)),
            {ok, Deleted} = openai_responses:delete(C, <<"fake">>, #{response_mode => {raw, none}}),
            _ = observed(),
            ?assertEqual(Ack, openai_response:body(Deleted)),
            ?assertEqual({ok, null}, openai_response:parse(Deleted)),
            ok = openai:close(C),
            ?assertEqual(Ack, openai_response:body(Deleted)),
            ?assertEqual({ok, null}, openai_response:parse(Deleted)),
            ?assertEqual({ok, P}, openai_response:parse(Raw)),
            ?assertEqual(pinned_capture(Config, "retrieve"), openai_response:to_map(R))
        end
    ).

step(Status, Body) ->
    #{
        response => #{
            status => Status,
            body => iolist_to_binary(Body),
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"local-create-id">>,
                <<"retry-after-ms">> => <<"1">>
            }
        }
    }.

response() ->
    <<"{\"id\":\"resp_test\",\"object\":\"response\",\"output\":[],\"status\":\"completed\"}">>.

sent_body() ->
    json:decode(maps:get(body, observed())).

observed() ->
    receive
        {fixture_request, _, I} -> I
    after 3000 -> error(no_request)
    end.

with_server(Steps, Options, Fun) ->
    with_routes(#{<<"/v1/responses">> => Steps}, Options, Fun).

with_routes(Routes, Options, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    try
        {ok, C} = openai:new(
            maps:merge(
                #{
                    api_key => <<"fake-test-key">>,
                    base_url => <<(maps:get(url, F))/binary, "v1">>,
                    tls => #{cacerts => maps:get(cacerts, F)},
                    trust_env => false,
                    max_retries => 0,
                    total_timeout_ms => 5000
                },
                Options
            )
        ),
        try
            Fun(C)
        after
            ok = openai:close(C)
        end,
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai_https_fixture:stop(F)
    end.

pinned_capture(Config, Name) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), Name ++ ".model.pinned.json")
    ),
    json:decode(Bytes).
