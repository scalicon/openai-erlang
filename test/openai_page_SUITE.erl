%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_page_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([
    suite/0,
    all/0,
    init_per_testcase/2,
    end_per_testcase/2,
    reference_pages/1,
    model_graph/1,
    resources/1,
    lazy_lifecycle/1,
    continuation_forms/1,
    raw_marker/1,
    errors/1,
    timeouts_retries/1,
    captures/1,
    auth_lifecycle/1,
    validation/1,
    review_bool/1,
    review_unions/1,
    scalar_unions/1
]).

suite() ->
    [{timetrap, {seconds, 60}}].

all() ->
    [
        reference_pages,
        model_graph,
        resources,
        lazy_lifecycle,
        continuation_forms,
        raw_marker,
        errors,
        timeouts_retries,
        captures,
        auth_lifecycle,
        validation,
        review_bool,
        review_unions,
        scalar_unions
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    {ok, C} = openai:new(#{api_key => <<"fake-page-key">>, trust_env => false, max_retries => 0}),
    [{client, C} | Config].

end_per_testcase(_, Config) ->
    ok = openai:close(proplists:get_value(client, Config)),
    ok = application:stop(openai).

data(Config, Name) ->
    {ok, Bytes} = file:read_file(filename:join(proplists:get_value(data_dir, Config), Name)),
    json:decode(Bytes).

review_bool(Config) ->
    #{<<"pages">> := Cases} = data(Config, "review-reference.json"),
    C = proplists:get_value(client, Config),
    lists:foreach(
        fun(
            #{<<"kind">> := K, <<"data">> := D, <<"has_next">> := Next, <<"expected">> := Expected}
        ) ->
            P = page(C, binary_to_existing_atom(K), chat_completion, D),
            same(openai_page:to_map(P), Expected, {bool, K, D}),
            same(openai_page:has_next_page(P), Next, {bool_next, K, D}),
            same(json:decode(openai_page:to_json(P)), Expected, {bool_json, K, D})
        end,
        Cases
    ),
    Bodies = [
        #{<<"data">> => [#{<<"id">> => <<"a">>}], <<"has_more">> => V}
     || V <- [<<"false">>, 0]
    ],
    with_routes(
        #{
            <<"/v1/chat/completions">> => [step(200, D) || D <- Bodies] ++
                [step(200, body([], false))]
        },
        #{},
        fun(Client) ->
            lists:foreach(
                fun(D) ->
                    {ok, Raw} = openai_chat_completions:list(Client, #{}, #{
                        response_mode => {raw, page}
                    }),
                    _ = observed(),
                    {ok, P} = openai_response:parse(Raw),
                    ?assertEqual(false, maps:get(<<"has_more">>, openai_page:to_map(P))),
                    ?assertEqual(false, openai_page:has_next_page(P)),
                    ?assertEqual(
                        {params, #{<<"after">> => <<"a">>}}, openai_page:next_page_info(P)
                    ),
                    ?assertEqual(
                        {ok, 1},
                        openai_page:fold(
                            P,
                            fun(_, N) ->
                                N + 1
                            end,
                            0
                        )
                    ),
                    ?assertEqual(iolist_to_binary(json:encode(D)), openai_response:body(Raw)),
                    receive
                        {fixture_request, _, _} -> error(unexpected_lazy_request)
                    after 0 -> ok
                    end
                end,
                Bodies
            ),
            {ok, Neighbor} = openai_chat_completions:list(Client, #{}),
            _ = observed(),
            ?assertEqual([], openai_page:items(Neighbor))
        end
    ).

review_unions(Config) ->
    #{<<"models">> := Direct} = data(Config, "review-reference.json"),
    #{<<"models">> := Nested} = data(Config, "review-nested-reference.json"),
    Cases = Direct ++ Nested,
    union_cases(Cases).

scalar_unions(Config) ->
    #{<<"cases">> := Cases} = data(Config, "scalar-union-reference.json"),
    union_cases(Cases).

union_cases(Cases) ->
    lists:foreach(
        fun({N, #{<<"data">> := D, <<"observations">> := Obs}}) ->
            {ok, R} = openai_response:construct(D, response_item),
            review_serialization(R, D, Obs, {pure, N})
        end,
        lists:zip(lists:seq(1, length(Cases)), Cases)
    ),
    with_routes(
        #{
            <<"/v1/responses/resp_review/input_items">> => [
                step(200, #{<<"data">> => [maps:get(<<"data">>, Case)], <<"has_more">> => false})
             || Case <- Cases
            ]
        },
        #{},
        fun(Client) ->
            lists:foreach(
                fun({N, #{<<"data">> := D, <<"observations">> := Obs}}) ->
                    {ok, Raw} = openai_responses_input_items:list(
                        Client, <<"resp_review">>, #{}, #{response_mode => {raw, page}}
                    ),
                    _ = observed(),
                    {ok, P} = openai_response:parse(Raw),
                    ?assertEqual({ok, P}, openai_response:parse(Raw)),
                    [R] = openai_page:items(P),
                    review_serialization(R, D, Obs, {public, N}),
                    lists:foreach(
                        fun(#{<<"options">> := O, <<"expected">> := Expected} = Observation) ->
                            JSONExpected = maps:get(<<"expected_json">>, Observation, Expected),
                            Opts = maps:from_list([
                                {reference_option(K), V}
                             || {K, V} <- maps:to_list(O)
                            ]),
                            APIExpected = openai_extra_expectation:api(D, Expected, Opts),
                            APIJSONExpected = openai_extra_expectation:api(D, JSONExpected, Opts),
                            lists:foreach(
                                fun(Mode) ->
                                    #{<<"data">> := [Item]} = openai_page:to_map(P, Opts#{
                                        mode => Mode
                                    }),
                                    same(
                                        Item,
                                        case Mode of
                                            native -> APIExpected;
                                            json -> APIJSONExpected
                                        end,
                                        {page, N, Mode}
                                    )
                                end,
                                [native, json]
                            ),
                            #{<<"data">> := [JSONItem]} = json:decode(openai_page:to_json(P, Opts)),
                            same(JSONItem, APIJSONExpected, {page, N, to_json})
                        end,
                        Obs
                    ),
                    #{<<"data">> := [Projected]} = openai_page:to_map(P),
                    same(Projected, openai_response:to_map(R), {page_item, N}),
                    Original = #{<<"data">> => [D], <<"has_more">> => false},
                    ?assertEqual(iolist_to_binary(json:encode(Original)), openai_response:body(Raw))
                end,
                lists:zip(lists:seq(1, length(Cases)), Cases)
            )
        end
    ).

review_serialization(R, Data, Obs, Where) ->
    lists:foreach(
        fun(#{<<"options">> := O, <<"expected">> := Expected} = Observation) ->
            JSONExpected = maps:get(<<"expected_json">>, Observation, Expected),
            Opts = maps:from_list([{reference_option(K), V} || {K, V} <- maps:to_list(O)]),
            APIExpected = openai_extra_expectation:api(Data, Expected, Opts),
            APIJSONExpected = openai_extra_expectation:api(Data, JSONExpected, Opts),
            same(openai_response:to_map(R, Opts), APIExpected, {Where, Opts, erlang_api}),
            same(
                openai_response:to_map(R, Opts#{mode => json}), APIJSONExpected, {Where, Opts, json}
            ),
            same(
                json:decode(openai_response:to_json(R, Opts)),
                APIJSONExpected,
                {Where, Opts, to_json}
            )
        end,
        Obs
    ).

page(C, Kind, Item, Data) ->
    {ok, R} = openai_response:from_http(
        #{
            status => 200,
            headers => [
                {<<"content-type">>, <<"application/json">>},
                {<<"x-request-id">>, <<"req_local_page">>}
            ],
            body => iolist_to_binary(json:encode(Data))
        },
        binary
    ),
    {ok, P} = openai_page:from_response(R, #{
        client => C, path => <<"/page">>, options => #{page_kind => Kind, item_mode => Item}
    }),
    P.

reference_pages(Config) ->
    #{<<"vectors">> := Vectors} = data(Config, "page-reference.json"),
    C = proplists:get_value(client, Config),
    lists:foreach(
        fun({N, V}) ->
            Kind = binary_to_existing_atom(maps:get(<<"kind">>, V)),
            P = page(C, Kind, chat_completion, maps:get(<<"data">>, V)),
            ExpectedItems =
                case maps:get(<<"data">>, maps:get(<<"data">>, V), null) of
                    Map when is_map(Map) -> #{<<"ok">> => lists:sort(maps:keys(Map))};
                    _ -> maps:get(<<"items">>, V)
                end,
            check_observation(openai_page:items(P), ExpectedItems, N, items),
            check_observation(
                openai_page:has_next_page(P), maps:get(<<"has_next">>, V), N, has_next
            ),
            Info =
                case openai_page:next_page_info(P) of
                    {params, Q} -> [<<"params">>, Q];
                    X -> X
                end,
            check_observation(Info, maps:get(<<"info">>, V), N, info),
            same(openai_page:to_map(P), maps:get(<<"serialized">>, V), {N, serialized}),
            same(
                openai_page:to_map(P, #{exclude_unset => false}),
                maps:get(<<"all_fields">>, V),
                {N, all_fields}
            )
        end,
        lists:zip(lists:seq(1, length(Vectors)), Vectors)
    ).

check_observation({error, #{kind := invalid_response}}, #{<<"error">> := _}, _, _) ->
    ok;
check_observation(Actual, #{<<"ok">> := Expected}, N, Field) ->
    same(native(Actual), Expected, {N, Field});
check_observation(Actual, Expected, N, Field) ->
    error({reference_observation, N, Field, Actual, Expected}).

native(List) when is_list(List) ->
    [native(V) || V <- List];
native(V) ->
    case openai_response:to_map(V) of
        {error, _} -> V;
        Value -> Value
    end.

same(Actual, Expected, Where) ->
    case Actual =:= Expected of
        true -> ok;
        false -> error({reference_mismatch, Where, difference(Actual, Expected, [])})
    end.

difference(A, B, Path) when is_map(A), is_map(B) ->
    Keys = lists:usort(maps:keys(A) ++ maps:keys(B)),
    [K | _] = [K || K <- Keys, maps:find(K, A) =/= maps:find(K, B)],
    difference(maps:get(K, A, missing), maps:get(K, B, missing), Path ++ [K]);
difference(A, B, Path) when is_list(A), is_list(B), length(A) =:= length(B) ->
    [{I, X, Y} | _] = [
        {I, X, Y}
     || {I, {X, Y}} <- lists:zip(lists:seq(1, length(A)), lists:zip(A, B)), X =/= Y
    ],
    difference(X, Y, Path ++ [I]);
difference(A, B, Path) ->
    {Path, A, B}.

model_graph(Config) ->
    #{<<"cases">> := Cases} = data(Config, "model-reference.json"),
    lists:foreach(
        fun({N, Case}) ->
            Mode = binary_to_existing_atom(maps:get(<<"mode">>, Case)),
            {ok, Value} = openai_response:construct(maps:get(<<"data">>, Case), Mode),
            lists:foreach(
                fun(#{<<"options">> := O, <<"expected">> := Expected}) ->
                    Opts = maps:from_list([
                        {reference_option(K), V}
                     || {K, V} <- maps:to_list(O)
                    ]),
                    APIExpected = openai_extra_expectation:api(
                        maps:get(<<"data">>, Case), Expected, Opts
                    ),
                    same(
                        openai_response:to_map(Value, Opts),
                        APIExpected,
                        {N, python, maps:get(<<"coverage_class">>, Case)}
                    ),
                    same(
                        openai_response:to_map(Value, Opts#{mode => native}),
                        APIExpected,
                        {N, native}
                    ),
                    same(
                        openai_response:to_map(Value, Opts#{mode => json}), APIExpected, {N, json}
                    ),
                    same(
                        json:decode(openai_response:to_json(Value, Opts)), APIExpected, {N, to_json}
                    )
                end,
                maps:get(<<"observations">>, Case)
            )
        end,
        lists:zip(lists:seq(1, length(Cases)), Cases)
    ).

body(IDs, More) ->
    #{
        <<"object">> => <<"list">>,
        <<"data">> => [#{<<"id">> => ID} || ID <- IDs],
        <<"has_more">> => More
    }.

step(Status, Data) ->
    #{
        response => #{
            status => Status,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_local_page">>,
                <<"retry-after-ms">> => <<"1">>
            },
            body => iolist_to_binary(json:encode(Data))
        }
    }.

with_routes(Routes, Options, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    {ok, C} = openai:new(
        maps:merge(
            #{
                api_key => <<"fake-page-key">>,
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
        Fun(C),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 3000 -> error(no_request)
    end.

resources(_) ->
    with_routes(
        #{
            <<"/v1/chat/completions">> => [step(200, body([<<"a">>], false))],
            <<"/v1/chat/completions/a%2Fb%20%25/messages">> => [step(200, body([<<"m">>], false))],
            <<"/v1/responses/r%2Fx/input_items">> => [
                step(200, #{
                    <<"data">> => [
                        #{
                            <<"type">> => <<"message">>,
                            <<"id">> => <<"i">>,
                            <<"role">> => <<"user">>,
                            <<"content">> => []
                        }
                    ],
                    <<"has_more">> => false
                })
            ]
        },
        #{},
        fun(C) ->
            {ok, P} = openai_chat_completions:list(
                C, #{limit => 1, metadata => #{<<"key">> => <<"雪"/utf8>>}}, #{
                    extra_query => [{<<"limit">>, 2}, {<<"tag">>, <<"a">>}, {<<"tag">>, <<"b">>}]
                }
            ),
            I = observed(),
            ?assertEqual(<<"metadata%5Bkey%5D=%E9%9B%AA&limit=2&tag=a&tag=b">>, maps:get(query, I)),
            ?assertEqual(false, openai_page:has_next_page(P)),
            {ok, M} = openai_chat_completions_messages:list(C, <<"a/b %">>, #{order => <<"asc">>}),
            ?assertEqual(
                <<"/v1/chat/completions/a%2Fb%20%25/messages">>, maps:get(path, observed())
            ),
            ?assertEqual(1, length(openai_page:items(M))),
            {ok, R} = openai_responses_input_items:list(C, <<"r/x">>, #{
                include => [<<"a">>, <<"b">>]
            }),
            ?assertEqual(<<"include%5B%5D=a&include%5B%5D=b">>, maps:get(query, observed())),
            [Item] = openai_page:items(R),
            ?assertEqual(<<"user">>, maps:get(<<"role">>, openai_response:to_map(Item)))
        end
    ).

lazy_lifecycle(_) ->
    with_routes(
        #{
            <<"/v1/chat/completions">> => [
                step(200, body([<<"a/+">>], true)), step(200, body([<<"b">>], false))
            ]
        },
        #{default_headers => [{<<"X-Keep">>, <<"yes">>}]},
        fun(C) ->
            {ok, Raw} = openai_chat_completions:list(C, #{limit => 1}, #{
                response_mode => {raw, page},
                extra_query => [{<<"tag">>, <<"x">>}, {<<"tag">>, <<"y">>}]
            }),
            _ = observed(),
            {ok, P} = openai_response:parse(Raw),
            ?assertEqual({ok, P}, openai_response:parse(Raw)),
            {ok, stopped} = openai_page:fold(
                P,
                fun(_, _) ->
                    {halt, stopped}
                end,
                none
            ),
            receive
                {fixture_request, _, _} -> error(prefetched)
            after 0 -> ok
            end,
            {ok, Next} = openai_page:get_next_page(P),
            Info = observed(),
            ?assertEqual(<<"limit=1&tag=x&tag=y&after=a%2F%2B">>, maps:get(query, Info)),
            ?assertEqual(<<"yes">>, maps:get(<<"x-keep">>, maps:get(headers, Info))),
            ?assertNot(maps:is_key(<<"x-stainless-raw-response">>, maps:get(headers, Info))),
            {ok, 2} = openai_page:fold_pages(
                Next,
                fun(_, N) ->
                    N + 1
                end,
                1
            ),
            NoInfo = page(C, cursor, json, body([], false)),
            {error, #{kind := no_next_page}} = openai_page:get_next_page(NoInfo),
            ok = openai:close(C),
            ?assertEqual({ok, P}, openai_response:parse(Raw)),
            ?assertEqual(200, maps:get(status, openai_page:metadata(P))),
            [_] = openai_page:items(P),
            {error, #{kind := closed}} = openai_page:get_next_page(P)
        end
    ).

continuation_forms(Config) ->
    C = proplists:get_value(client, Config),
    #{<<"cases">> := URLCases} = data(Config, "url-reference.json"),
    lists:foreach(
        fun(#{<<"query">> := Query, <<"url">> := URL, <<"expected">> := Expected}) ->
            {ok, #{options := #{query := Actual}}} = openai_page:merge_info(
                #{path => <<"/old">>, options => #{query => Query}}, {url, URL}
            ),
            same(Actual, Expected, url_query_params)
        end,
        URLCases
    ),
    lists:foreach(
        fun({Kind, Field, Key}) ->
            P = page(C, Kind, json, #{
                <<"data">> => [], Field => <<"cursor/+">>, <<"has_more">> => false
            }),
            ?assertEqual(false, openai_page:has_next_page(P)),
            ?assertEqual({params, #{Key => <<"cursor/+">>}}, openai_page:next_page_info(P))
        end,
        [
            {token, <<"next">>, <<"page">>},
            {next_cursor, <<"next">>, <<"after">>},
            {conversation_cursor, <<"last_id">>, <<"after">>}
        ]
    ),
    Context = #{
        client => C,
        path => <<"/old">>,
        options => #{
            page_kind => token,
            item_mode => json,
            json => #{<<"keep">> => 1},
            query => #{<<"keep">> => <<"yes">>, <<"after">> => <<"old">>},
            headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}, {<<"X-Keep">>, <<"yes">>}]
        }
    },
    {ok, New} = openai_page:merge_info(
        Context, {url, <<"https://fixture.invalid/new?after=new&tag=a&tag=b">>}
    ),
    ?assertEqual(
        #{<<"keep">> => <<"yes">>, <<"after">> => <<"new">>, <<"tag">> => <<"a">>},
        maps:get(query, maps:get(options, New))
    ),
    {ok, JSON} = openai_page:merge_info(Context, {json, #{<<"new">> => 2}}),
    ?assertEqual(#{<<"keep">> => 1, <<"new">> => 2}, maps:get(json, maps:get(options, JSON))).

raw_marker(_) ->
    with_routes(
        #{
            <<"/v1/chat/completions">> => [
                step(200, body([<<"a">>], true)), step(200, body([<<"b">>], false))
            ]
        },
        #{default_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]},
        fun(C) ->
            {ok, Raw} = openai_chat_completions:list(C, #{}),
            _ = observed(),
            {ok, P} = openai_response:parse(Raw),
            {ok, NextRaw} = openai_page:get_next_page(P),
            _ = observed(),
            {ok, Next} = openai_response:parse(NextRaw),
            ?assertEqual(false, openai_page:has_next_page(Next))
        end
    ).

errors(_) ->
    with_routes(
        #{
            <<"/v1/chat/completions">> => [
                step(401, #{<<"error">> => #{<<"message">> => <<"fake">>}}),
                step(200, []),
                #{
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"text/plain">>},
                        body => <<"not-json">>
                    }
                },
                #{response => #{status => 200, headers => #{}, body => <<>>}}
            ]
        },
        #{},
        fun(C) ->
            {error, #{kind := authentication_error, raw_body := _}} = openai_chat_completions:list(
                C, #{}
            ),
            _ = observed(),
            {error, #{kind := invalid_response}} = openai_chat_completions:list(C, #{}),
            _ = observed(),
            lists:foreach(
                fun(Bytes) ->
                    {error, #{kind := invalid_response, raw_body := Bytes, status := 200}} =
                        openai_chat_completions:list(C, #{}),
                    _ = observed()
                end,
                [<<"not-json">>, <<>>]
            ),
            {error, #{kind := invalid_argument}} = openai_chat_completions_messages:list(
                C, <<>>, #{}
            ),
            {error, #{kind := invalid_argument}} = openai_responses_input_items:list(C, <<>>, #{}),
            {error, #{kind := invalid_argument}} = openai_chat_completions:list(C, #{}, #{
                extra_headers => [{<<"Bad\nHeader">>, <<"x">>}]
            })
        end
    ).

timeouts_retries(_) ->
    with_routes(
        #{
            <<"/v1/chat/completions">> => [
                step(503, #{}),
                step(200, body([<<"a">>], true)),
                step(503, #{}),
                step(200, body([<<"b">>], false))
            ]
        },
        #{max_retries => 1},
        fun(C) ->
            {ok, P} = openai_chat_completions:list(C, #{}),
            _ = observed(),
            _ = observed(),
            {ok, _} = openai_page:get_next_page(P),
            _ = observed(),
            _ = observed(),
            {error, #{kind := timeout}} = openai_chat_completions:list(C, #{}, #{
                total_timeout_ms => 0
            }),
            receive
                {fixture_request, _, _} -> error(zero_timeout_sent)
            after 0 -> ok
            end
        end
    ).

captures(Config) ->
    #{<<"cases">> := Cases} = data(Config, "capture-reference.json"),
    lists:foreach(
        fun(Case) ->
            Mode = binary_to_existing_atom(maps:get(<<"mode">>, Case)),
            Expected = maps:get(<<"expected">>, Case),
            with_routes(#{<<"/v1/capture">> => [step(200, maps:get(<<"data">>, Case))]}, #{}, fun(
                C
            ) ->
                {ok, Raw} = openai:get_api_list(C, <<"/capture">>, #{
                    page_kind => cursor, item_mode => Mode, response_mode => {raw, page}
                }),
                _ = observed(),
                {ok, P} = openai_response:parse(Raw),
                ?assertEqual({ok, P}, openai_response:parse(Raw)),
                same(openai_page:to_map(P), Expected, capture),
                ?assertEqual(200, maps:get(status, openai_page:metadata(P))),
                ok = openai:close(C),
                same(openai_page:to_map(P), Expected, closed_capture)
            end)
        end,
        Cases
    ).

auth_lifecycle(_) ->
    Parent = self(),
    lists:foreach(
        fun(Mode) ->
            Callback = fun() ->
                Parent ! {credential, self()},
                receive
                    proceed -> <<"fake-page-key">>
                end
            end,
            with_routes(
                #{<<"/v1/chat/completions">> => [step(200, body([<<"a">>], true))]},
                #{api_key => Callback},
                fun(C) ->
                    {Owner, OM} = spawn_monitor(fun() ->
                        Parent ! {first, openai_chat_completions:list(C, #{})},
                        receive
                            {continue, P} -> Parent ! {second, openai_page:get_next_page(P)}
                        end
                    end),
                    W =
                        receive
                            {credential, Pid} -> Pid
                        after 3000 -> error(no_callback)
                        end,
                    W ! proceed,
                    P =
                        receive
                            {first, {ok, Page}} -> Page
                        after 3000 -> error(no_page)
                        end,
                    _ = observed(),
                    Owner ! {continue, P},
                    W2 =
                        receive
                            {credential, Pid2} -> Pid2
                        after 3000 -> error(no_refresh)
                        end,
                    WM = monitor(process, W2),
                    {links, Links} = process_info(W2, links),
                    Monitors = [{L, monitor(process, L)} || L <- Links, is_pid(L)],
                    case Mode of
                        close -> ok = openai:close(C);
                        owner -> exit(Owner, kill);
                        application -> ok = application:stop(openai)
                    end,
                    down(W2, WM),
                    lists:foreach(
                        fun({L, M}) ->
                            down(L, M)
                        end,
                        Monitors
                    ),
                    case Mode of
                        owner ->
                            down(Owner, OM);
                        _ ->
                            receive
                                {second, {error, #{kind := closed}}} -> ok
                            after 3000 -> error(no_closed)
                            end,
                            down(Owner, OM)
                    end,
                    receive
                        {fixture_request, _, _} -> error(second_sent)
                    after 0 -> ok
                    end,
                    [_] = openai_page:items(P),
                    {ok, _} = application:ensure_all_started(openai)
                end
            ),
            with_routes(#{<<"/v1/chat/completions">> => [step(200, body([], false))]}, #{}, fun(
                Neighbor
            ) ->
                {ok, _} = openai_chat_completions:list(Neighbor, #{}),
                _ = observed()
            end)
        end,
        [close, owner, application]
    ).

down(P, M) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 3000 -> error(resource_not_down)
    end.

validation(Config) ->
    C = proplists:get_value(client, Config),
    lists:foreach(
        fun(Opts) ->
            {error, #{kind := _}} = openai:get_api_list(C, <<"/unused">>, Opts)
        end,
        [
            #{},
            #{page_kind => wrong, item_mode => json},
            #{page_kind => single, item_mode => wrong},
            #{page_kind => single, item_mode => json, response_mode => modern}
        ]
    ),
    {error, #{kind := invalid_argument}} = openai_chat_completions:list(C, #{
        limit => 1, <<"limit">> => 2
    }),
    P = page(C, single, json, body([], false)),
    put(page_consumer_failure, true),
    try
        ?assertException(
            error,
            consumer_failure,
            openai_page:fold_pages(
                P,
                fun(_, A) ->
                    case get(page_consumer_failure) of
                        true -> error(consumer_failure);
                        _ -> A
                    end
                end,
                none
            )
        )
    after
        erase(page_consumer_failure)
    end,
    ?assertEqual(false, openai_page:has_next_page(P)).

%% External pinned fixture names stay unchanged; translate only the selector.
reference_option(<<"exclude_none">>) ->
    exclude_null;
reference_option(K) ->
    binary_to_existing_atom(K).
