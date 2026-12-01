%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_serialization_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2, modes/1, chat/1, pages/1]).
-export([api_extras/1, api_extras_values/1]).

all() ->
    [modes, chat, pages, api_extras, api_extras_values].

suite() ->
    [{timetrap, {seconds, 30}}].

init_per_testcase(_, C) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    C.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

api_extras(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "extras-reference.json")
    ),
    #{<<"cases">> := Cases} = json:decode(Bytes),
    lists:foreach(
        fun(Case) ->
            Data = maps:get(<<"data">>, Case),
            Mode = binary_to_existing_atom(maps:get(<<"mode">>, Case)),
            {ok, R} = openai_response:construct(Data, Mode),
            assert_api_extras(R, Case),
            lists:foreach(
                fun(Kind) ->
                    {Path, Entity} =
                        case Mode of
                            responses ->
                                {<<"/v1/responses/resp_fixture">>, Data};
                            response_item ->
                                {<<"/v1/responses/resp_fixture/input_items">>, #{
                                    <<"data">> => [Data], <<"has_more">> => false
                                }}
                        end,
                    with(Path, Entity, fun(C) ->
                        CastMode =
                            case Mode of
                                responses -> responses;
                                response_item -> page
                            end,
                        Cast =
                            case Kind of
                                normal -> CastMode;
                                _ -> {Kind, CastMode}
                            end,
                        {ok, Container} =
                            case Mode of
                                responses ->
                                    openai_responses:retrieve(C, <<"resp_fixture">>, #{}, #{
                                        response_mode => Cast
                                    });
                                response_item ->
                                    openai_responses_input_items:list(C, <<"resp_fixture">>, #{}, #{
                                        response_mode => Cast
                                    })
                            end,
                        try
                            Parse =
                                case Kind of
                                    normal ->
                                        fun() ->
                                            {ok, Container}
                                        end;
                                    raw ->
                                        fun() ->
                                            openai_response:parse(Container)
                                        end;
                                    body ->
                                        fun() ->
                                            openai_body:parse(Container)
                                        end
                                end,
                            {ok, Value} = Parse(),
                            ?assertEqual({ok, Value}, Parse()),
                            Meta =
                                case Mode of
                                    responses -> openai_response:metadata(Value);
                                    response_item -> openai_page:metadata(Value)
                                end,
                            ?assertMatch(#{status := 200, request_id := <<"req_native">>}, Meta),
                            Item =
                                case Mode of
                                    responses ->
                                        Value;
                                    response_item ->
                                        [I] = openai_page:items(Value),
                                        I
                                end,
                            assert_api_extras(Item, Case),
                            case Mode of
                                response_item ->
                                    ?assertEqual(
                                        [maps:get(<<"api_expected">>, Case)],
                                        maps:get(<<"data">>, openai_page:to_map(Value))
                                    ),
                                    ?assertEqual(
                                        [maps:get(<<"named">>, maps:get(<<"pinned">>, Case))],
                                        maps:get(
                                            <<"data">>,
                                            openai_page:to_map(Value, #{use_api_names => false})
                                        )
                                    );
                                responses ->
                                    ok
                            end,
                            Original = iolist_to_binary(json:encode(Entity)),
                            case Kind of
                                raw -> ?assertEqual(Original, openai_response:body(Container));
                                body -> ?assertEqual({ok, Original}, openai_body:read(Container));
                                normal -> ok
                            end,
                            Refs = [{P, monitor(process, P)} || P <- extra_resources()],
                            ok = openai:close(C),
                            assert_api_extras(Item, Case),
                            ?assertEqual({ok, Value}, Parse()),
                            case Kind of
                                body -> ok = openai_body:release(Container);
                                _ -> ok
                            end,
                            lists:foreach(
                                fun({P, Ref}) ->
                                    receive
                                        {'DOWN', Ref, process, P, _} -> ok
                                    after 5000 -> error(resource_alive)
                                    end
                                end,
                                Refs
                            )
                        after
                            case Kind of
                                body -> ok = openai_body:release(Container);
                                _ -> ok
                            end
                        end
                    end)
                end,
                [normal, raw, body]
            )
        end,
        Cases
    ).

assert_api_extras(R, Case) ->
    Expected = maps:get(<<"api_expected">>, Case),
    ExpectedJSON = maps:get(<<"api_expected_json">>, Case),
    ?assertEqual(Expected, openai_response:to_map(R)),
    ?assertEqual(Expected, openai_response:to_map(R, #{use_api_names => true})),
    ?assertEqual(ExpectedJSON, json:decode(openai_response:to_json(R, #{use_api_names => true}))),
    %% Named-view loss/collisions are frozen here, not fixed by this change.
    ?assertEqual(
        maps:get(<<"named">>, maps:get(<<"pinned">>, Case)),
        openai_response:to_map(R, #{use_api_names => false})
    ).

api_extras_values(_) ->
    lists:foreach(
        fun(V) ->
            Data = #{
                <<"type">> => <<"function_call">>,
                <<"id">> => <<"fc_fixture">>,
                <<"call_id">> => <<"call_fixture">>,
                <<"name">> => <<"f">>,
                <<"arguments">> => <<"{}">>,
                <<"status">> => <<"future_status">>,
                <<"async_">> => V,
                <<"other">> => #{<<"schema_">> => [false, null, 2]}
            },
            {ok, R} = openai_response:construct(Data, response_item),
            ?assertEqual(Data, openai_response:to_map(R)),
            ?assertEqual(Data, openai_response:to_map(R, #{mode => native})),
            ?assertEqual(Data, openai_response:to_map(R, #{mode => json})),
            ?assertEqual(Data, json:decode(openai_response:to_json(R))),
            ?assertEqual(
                maps:remove(<<"async_">>, Data),
                openai_response:to_map(R, #{use_api_names => false})
            ),
            ?assertEqual(
                V, maps:get(<<"async_">>, openai_response:to_map(R, #{exclude_defaults => true}))
            ),
            ?assertEqual(
                V, maps:get(<<"async_">>, openai_response:to_map(R, #{exclude_unset => false}))
            ),
            Excluded = openai_response:to_map(R, #{exclude_null => true}),
            case V of
                null -> ?assertNot(maps:is_key(<<"async_">>, Excluded));
                _ -> ?assertEqual(V, maps:get(<<"async_">>, Excluded))
            end
        end,
        [false, 0, 0.0, null, [true, null, 2], #{<<"x">> => false}]
    ).

extra_resources() ->
    [
        P
     || P <- processes(),
        lists:member(
            extra_initial(P),
            [
                openai_client,
                openai_http,
                gun,
                openai_connection_worker,
                openai_body,
                openai_body_cursor
            ]
        )
    ].

extra_initial(P) ->
    try proc_lib:initial_call(P) of
        {M, _, _} -> M;
        _ -> undefined
    catch
        _:_ -> undefined
    end.

modes(_) ->
    Cases = [
        {chat_completion, completion()},
        {response_item, #{
            <<"id">> => <<"fc">>,
            <<"type">> => <<"function_call">>,
            <<"call_id">> => <<"call">>,
            <<"name">> => <<"f">>,
            <<"arguments">> => <<"{}">>,
            <<"status">> => <<"future">>,
            <<"async_">> => true,
            <<"extra">> => null
        }}
    ],
    lists:foreach(
        fun({Mode, D}) ->
            {ok, R} = openai_response:construct(D, Mode),
            lists:foreach(
                fun(O) ->
                    ?assertEqual(
                        openai_response:to_map(R, O), openai_response:to_map(R, O#{mode => native})
                    ),
                    ?assertEqual(
                        openai_response:to_map(R, O#{mode => json}),
                        json:decode(openai_response:to_json(R, O))
                    )
                end,
                [
                    #{},
                    #{exclude_unset => false},
                    #{exclude_null => true},
                    #{use_api_names => false},
                    #{exclude_defaults => true}
                ]
            ),
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                openai_response:to_map(R, removed_options())
            ),
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                openai_response:to_json(R, removed_options())
            ),
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                openai_response:to_map(R, retired_null_options())
            ),
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                openai_response:to_json(R, retired_null_options())
            )
        end,
        Cases
    ).

chat(_) ->
    lists:foreach(
        fun(Kind) ->
            with(<<"/v1/chat/completions/chat-fixture">>, completion(), fun(C) ->
                {ok, Container} = openai_chat_completions:retrieve(C, <<"chat-fixture">>, #{
                    response_mode => {Kind, chat_completion}
                }),
                Parse =
                    case Kind of
                        raw ->
                            fun() ->
                                openai_response:parse(Container)
                            end;
                        body ->
                            fun() ->
                                openai_body:parse(Container)
                            end
                    end,
                {ok, R} = Parse(),
                ?assertEqual({ok, R}, Parse()),
                assert_modes(R),
                Meta =
                    case Kind of
                        raw -> openai_response:metadata(Container);
                        body -> openai_body:metadata(Container)
                    end,
                ?assertMatch(#{status := 200, request_id := <<"req_native">>}, Meta),
                case Kind of
                    body -> ok = openai_body:close(Container);
                    _ -> ok
                end,
                ok = openai:close(C),
                assert_modes(R),
                ?assertEqual({ok, R}, Parse()),
                case Kind of
                    body -> ok = openai_body:release(Container);
                    _ -> ok
                end
            end)
        end,
        [raw, body]
    ).

pages(_) ->
    lists:foreach(
        fun(Kind) ->
            with(
                <<"/v1/chat/completions">>,
                #{<<"data">> => [completion()], <<"has_more">> => false},
                fun(C) ->
                    {ok, Container} = openai_chat_completions:list(C, #{limit => 1}, #{
                        response_mode => {Kind, page}
                    }),
                    Parse =
                        case Kind of
                            raw ->
                                fun() ->
                                    openai_response:parse(Container)
                                end;
                            body ->
                                fun() ->
                                    openai_body:parse(Container)
                                end
                        end,
                    {ok, P} = Parse(),
                    ?assertEqual(openai_page:to_map(P), openai_page:to_map(P, #{mode => native})),
                    ?assertEqual(
                        openai_page:to_map(P, #{mode => json}), json:decode(openai_page:to_json(P))
                    ),
                    ?assertMatch(
                        {error, #{kind := unsupported_option}},
                        openai_page:to_map(P, removed_options())
                    ),
                    ?assertMatch(
                        {error, #{kind := unsupported_option}},
                        openai_page:to_json(P, removed_options())
                    ),
                    Excluded = openai_page:to_map(P, #{exclude_null => true}),
                    [Item] = maps:get(<<"data">>, Excluded),
                    ?assertNot(maps:is_key(<<"future_extra">>, Item)),
                    ?assertEqual(
                        Excluded, json:decode(openai_page:to_json(P, #{exclude_null => true}))
                    ),
                    ?assertMatch(
                        {error, #{kind := unsupported_option}},
                        openai_page:to_map(P, retired_null_options())
                    ),
                    ?assertMatch(
                        {error, #{kind := unsupported_option}},
                        openai_page:to_json(P, retired_null_options())
                    ),
                    ok = openai:close(C),
                    ?assertEqual({ok, P}, Parse()),
                    ?assertEqual(Excluded, openai_page:to_map(P, #{exclude_null => true})),
                    case Kind of
                        body -> ok = openai_body:release(Container);
                        _ -> ok
                    end
                end
            )
        end,
        [raw, body]
    ).

assert_modes(R) ->
    ?assertEqual(openai_response:to_map(R), openai_response:to_map(R, #{mode => native})),
    ?assertEqual(
        openai_response:to_map(R, #{mode => json}), json:decode(openai_response:to_json(R))
    ),
    ?assertMatch(
        {error, #{kind := unsupported_option}}, openai_response:to_map(R, removed_options())
    ),
    Excluded = openai_response:to_map(R, #{exclude_null => true}),
    ?assertNot(maps:is_key(<<"future_extra">>, Excluded)),
    [#{<<"message">> := Message}] = maps:get(<<"choices">>, Excluded),
    ?assertNot(maps:is_key(<<"content">>, Message)),
    ?assertEqual(Excluded, json:decode(openai_response:to_json(R, #{exclude_null => true}))),
    ?assertMatch(
        {error, #{kind := unsupported_option}},
        openai_response:to_map(R, retired_null_options())
    ),
    ?assertMatch(
        {error, #{kind := unsupported_option}},
        openai_response:to_json(R, retired_null_options())
    ).

completion() ->
    #{
        <<"id">> => <<"chat-fixture">>,
        <<"object">> => <<"chat.completion">>,
        <<"created">> => 0,
        <<"model">> => <<"fixture">>,
        <<"choices">> => [
            #{
                <<"index">> => 0,
                <<"finish_reason">> => <<"stop">>,
                <<"message">> => #{
                    <<"role">> => <<"assistant">>, <<"content">> => null, <<"extra">> => true
                }
            }
        ],
        <<"future_extra">> => null
    }.

with(Path, Data, Fun) ->
    F = openai_https_fixture:start(#{
        routes => #{
            Path => [
                #{
                    response => #{
                        status => 200,
                        headers => #{
                            <<"content-type">> => <<"application/json">>,
                            <<"x-request-id">> => <<"req_native">>
                        },
                        body => iolist_to_binary(json:encode(Data))
                    }
                }
            ]
        }
    }),
    {ok, C} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        max_retries => 0,
        trust_env => false
    }),
    try
        Fun(C),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

%% Invalid selector comes from external input, outside the valid options type.
removed_options() ->
    maps:from_list([
        {binary_to_atom(K), binary_to_atom(V)}
     || {K, V} <-
            maps:to_list(json:decode(<<"{\"mode\":\"python\"}">>))
    ]).

retired_null_options() ->
    maps:from_list([
        {binary_to_atom(K), V}
     || {K, V} <-
            maps:to_list(json:decode(<<"{\"exclude_none\":true}">>))
    ]).
