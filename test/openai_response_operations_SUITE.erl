%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_response_operations_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    cancel_path/1,
    cancel_outcomes/1,
    compact_parameters/1,
    count_parameters/1,
    precedence/1,
    invalid/1,
    model_presence/1,
    opaque_unions/1,
    raw_values/1,
    errors/1,
    captured_values/1,
    retry_timeout/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        cancel_path,
        cancel_outcomes,
        compact_parameters,
        count_parameters,
        precedence,
        invalid,
        model_presence,
        opaque_unions,
        raw_values,
        errors,
        captured_values,
        retry_timeout
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

cancel_path(_) ->
    ID = <<"a/b %雪?#"/utf8>>,
    {ok, Segment} = openai_request:escape_path_segment(ID),
    Path = <<"/v1/responses/", Segment/binary, "/cancel">>,
    with_routes(#{Path => [step(200, response(<<"cancelled">>))]}, #{}, fun(C) ->
        {ok, R} = openai_responses:cancel(C, ID),
        I = observed(),
        ?assertEqual(<<"POST">>, maps:get(method, I)),
        ?assertEqual(Path, maps:get(path, I)),
        ?assertEqual(<<>>, maps:get(body, I)),
        ?assertEqual(<<"Bearer fake-test-key">>, maps:get(authorization, I)),
        ?assertEqual(<<"application/json">>, maps:get(<<"content-type">>, maps:get(headers, I))),
        ?assertEqual(<<"cancelled">>, maps:get(<<"status">>, openai_response:to_map(R)))
    end).

cancel_outcomes(_) ->
    States = [<<"queued">>, <<"in_progress">>, <<"cancelled">>, <<"completed">>],
    Steps = [step(200, response(S)) || S <- States] ++ [step(200, response(<<"cancelled">>))],
    with_routes(#{<<"/v1/responses/id/cancel">> => Steps}, #{}, fun(C) ->
        lists:foreach(
            fun(S) ->
                {ok, R} = openai_responses:cancel(C, <<"id">>, #{
                    extra_body => #{<<"reason">> => null}
                }),
                ?assertEqual(#{<<"reason">> => null}, sent_body()),
                ?assertEqual(S, maps:get(<<"status">>, openai_response:to_map(R)))
            end,
            States
        ),
        {ok, Raw} = openai_responses:cancel(C, <<"id">>, #{response_mode => {raw, responses}}),
        _ = observed(),
        {ok, P} = openai_response:parse(Raw),
        ?assertEqual(<<"cancelled">>, maps:get(<<"status">>, openai_response:to_map(P)))
    end).

compact_parameters(_) ->
    Params = #{
        model => null,
        image => #{<<"context_compression">> => <<"auto">>},
        input => [#{<<"role">> => <<"user">>, <<"content">> => <<"Hi 雪"/utf8>>}],
        instructions => null,
        previous_response_id => null,
        prompt_cache_key => <<"key">>,
        prompt_cache_options => #{<<"mode">> => <<"explicit">>, <<"ttl">> => <<"30m">>},
        prompt_cache_retention => <<"in_memory">>,
        service_tier => <<"default">>
    },
    with_routes(
        #{<<"/v1/responses/compact">> => [step(200, compact()), step(200, compact())]},
        #{},
        fun(C) ->
            {ok, R} = openai_responses:compact(C, Params),
            ?assertEqual(
                maps:from_list([{atom_to_binary(K), V} || {K, V} <- maps:to_list(Params)]),
                sent_body()
            ),
            ?assertMatch({error, #{kind := invalid_argument}}, openai_response:output_text(R)),
            {ok, _} = openai_responses:compact(C, #{
                model => <<"m">>,
                instructions => omit,
                input => undefined,
                image => #{<<"context_compression">> => omit}
            }),
            ?assertEqual(#{<<"model">> => <<"m">>, <<"image">> => #{}}, sent_body())
        end
    ).

count_parameters(_) ->
    Params = #{
        conversation => <<"conversation">>,
        input => <<"Hi 雪"/utf8>>,
        instructions => null,
        model => null,
        parallel_tool_calls => false,
        personality => <<"custom">>,
        previous_response_id => null,
        reasoning => #{<<"effort">> => <<"none">>},
        text => #{<<"format">> => #{<<"type">> => <<"text">>}},
        tool_choice => <<"none">>,
        tools => [],
        truncation => <<"disabled">>
    },
    with_routes(
        #{<<"/v1/responses/input_tokens">> => [step(200, count()), step(200, count())]},
        #{},
        fun(C) ->
            {ok, R} = openai_responses_input_tokens:count(C, Params),
            ?assertEqual(
                maps:from_list([{atom_to_binary(K), V} || {K, V} <- maps:to_list(Params)]),
                sent_body()
            ),
            ?assertEqual(json:decode(count()), openai_response:to_map(R)),
            ?assertMatch({error, #{kind := invalid_argument}}, openai_response:output_text(R)),
            {ok, _} = openai_responses_input_tokens:count(C, #{}),
            ?assertEqual(#{}, sent_body())
        end
    ).

precedence(_) ->
    Routes = #{
        <<"/v1/responses/compact">> => [step(200, compact())],
        <<"/v1/responses/input_tokens">> => [step(200, count())]
    },
    with_routes(
        Routes,
        #{
            default_query => #{<<"q">> => <<"client">>, <<"keep">> => 1},
            default_headers => [{<<"X-Choice">>, <<"client">>}]
        },
        fun(C) ->
            O = #{
                extra_body => #{
                    <<"model">> => null,
                    <<"instructions">> => omit,
                    <<"custom">> => #{<<"null">> => null}
                },
                extra_query => [{<<"q">>, <<"a">>}, {<<"q">>, <<"b">>}],
                extra_headers => [{<<"x-choice">>, <<"request">>}]
            },
            {ok, _} = openai_responses:compact(
                C, #{model => <<"named">>, instructions => <<"named">>}, O
            ),
            I = observed(),
            ?assertEqual(
                #{<<"model">> => null, <<"custom">> => #{<<"null">> => null}},
                json:decode(maps:get(body, I))
            ),
            ?assertEqual(<<"keep=1&q=a&q=b">>, maps:get(query, I)),
            ?assertEqual(<<"request">>, maps:get(<<"x-choice">>, maps:get(headers, I))),
            {ok, _} = openai_responses_input_tokens:count(
                C,
                #{input => <<"named">>},
                #{
                    extra_body => #{<<"input">> => null, <<"nested">> => [null]},
                    extra_query => #{<<"q">> => null}
                }
            ),
            J = observed(),
            ?assertEqual(
                #{<<"input">> => null, <<"nested">> => [null]}, json:decode(maps:get(body, J))
            ),
            ?assertEqual(<<"keep=1">>, maps:get(query, J))
        end
    ).

invalid(_) ->
    Parent = self(),
    Provider = fun() ->
        Parent ! called_provider,
        <<"fake">>
    end,
    %% Decode external shapes to exercise public error boundaries without opaque/type bypasses.
    Bad = json:decode(<<"{\"params\":[],\"model\":42,\"option\":\"bad\",\"mode\":\"responses\"}">>),
    with_routes(#{}, #{api_key => Provider}, fun(C) ->
        Calls = [
            fun() ->
                openai_responses:compact(C, external(maps:get(<<"params">>, Bad)))
            end,
            fun() ->
                openai_responses:compact(C, external(json:decode(<<"{}">>)))
            end,
            fun() ->
                openai_responses:compact(C, #{model => maps:get(<<"model">>, Bad)})
            end,
            fun() ->
                openai_responses:cancel(C, <<>>)
            end,
            fun() ->
                openai_responses:cancel(C, <<"..">>)
            end,
            fun() ->
                openai_responses_input_tokens:count(
                    C,
                    #{},
                    external(json:decode(<<"{\"response_mode\":\"responses\"}">>))
                )
            end,
            fun() ->
                openai_responses_input_tokens:count(
                    C,
                    maps:put(<<"model">>, <<"conflict">>, external(json:decode(<<"{}">>)))
                )
            end,
            fun() ->
                openai_responses_input_tokens:count(
                    C,
                    #{model => <<"m">>},
                    #{extra_body => #{<<"unknown">> => omit, <<"array">> => [omit]}}
                )
            end
        ],
        lists:foreach(
            fun(Call) ->
                ?assertMatch({error, #{kind := _}}, Call())
            end,
            Calls
        ),
        receive
            called_provider -> error(unexpected_provider)
        after 0 -> ok
        end,
        receive
            {fixture_request, _, _} -> error(unexpected_request)
        after 0 -> ok
        end
    end).

model_presence(_) ->
    with_routes(
        #{
            <<"/v1/responses/compact">> => [step(200, compact())],
            <<"/v1/responses/input_tokens">> => [step(200, count())]
        },
        #{},
        fun(C) ->
            {ok, R} = openai_responses:compact(C, #{model => null}),
            _ = observed(),
            D = openai_response:to_map(R),
            ?assertNot(maps:is_key(<<"image">>, D)),
            Defaults = openai_response:to_map(R, #{exclude_unset => false}),
            ?assertEqual(null, maps:get(<<"image">>, Defaults)),
            [Item] = maps:get(<<"output">>, Defaults),
            ?assertEqual(null, maps:get(<<"created_by">>, Item)),
            ?assertEqual(
                Defaults, json:decode(openai_response:to_json(R, #{exclude_unset => false}))
            ),
            Excluded = openai_response:to_map(R, #{exclude_unset => false, exclude_null => true}),
            ?assertNot(maps:is_key(<<"image">>, Excluded)),
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                openai_response:to_map(R, external(json:decode(<<"{\"unknown\":true}">>)))
            ),
            {ok, N} = openai_responses_input_tokens:count(C, #{}),
            _ = observed(),
            ?assertEqual(
                json:decode(count()), openai_response:to_map(N, #{exclude_unset => false})
            ),
            ?assertEqual(json:decode(count()), json:decode(openai_response:to_json(N))),
            ?assertNot(maps:is_key(<<"request_id">>, openai_response:to_map(N)))
        end
    ).

opaque_unions(Config) ->
    D = (json:decode(compact()))#{
        <<"extra">> => null,
        <<"output">> => [#{<<"role">> => <<"user">>, <<"content">> => <<"retained">>}]
    },
    with_routes(#{<<"/v1/responses/compact">> => [step(200, json:encode(D))]}, #{}, fun(C) ->
        {ok, R} = openai_responses:compact(C, #{model => <<"m">>}),
        _ = observed(),
        ?assertEqual(D, openai_response:to_map(R)),
        {ok, ExpectedBytes} = file:read_file(
            filename:join(proplists:get_value(data_dir, Config), "opaque-defaults.pinned.json")
        ),
        ?assertEqual(
            json:decode(ExpectedBytes), openai_response:to_map(R, #{exclude_unset => false})
        )
    end).

raw_values(_) ->
    with_routes(
        #{
            <<"/v1/responses/compact">> => [step(200, compact())],
            <<"/v1/responses/input_tokens">> => [step(200, count())]
        },
        #{},
        fun(C) ->
            {ok, A} = openai_responses:compact(C, #{model => <<"m">>}, #{
                response_mode => {raw, compaction}
            }),
            _ = observed(),
            {ok, B} = openai_responses_input_tokens:count(C, #{}, #{
                response_mode => {raw, input_token_count}
            }),
            _ = observed(),
            ok = openai:close(C),
            lists:foreach(
                fun({Raw, Bytes}) ->
                    ?assertEqual(Bytes, openai_response:body(Raw)),
                    ?assertEqual(<<"local-operation-id">>, openai_response:request_id(Raw)),
                    ?assertMatch(#{status := 200}, openai_response:metadata(Raw)),
                    {ok, P} = openai_response:parse(Raw),
                    ?assertEqual({ok, P}, openai_response:parse(Raw)),
                    ?assertEqual(json:decode(Bytes), openai_response:to_map(P)),
                    ?assertMatch(
                        {error, #{kind := invalid_argument}}, openai_response:output_text(P)
                    )
                end,
                [{A, compact()}, {B, count()}]
            )
        end
    ).

errors(_) ->
    Err = <<"{\"error\":{\"message\":\"safe fixture\",\"type\":\"invalid_request_error\"}}">>,
    with_routes(
        #{
            <<"/v1/responses/id/cancel">> => [step(400, Err)],
            <<"/v1/responses/compact">> => [step(401, Err), step(200, <<>>)],
            <<"/v1/responses/input_tokens">> => [step(500, Err), step(200, <<"not JSON">>)]
        },
        #{},
        fun(C) ->
            ?assertMatch(
                {error, #{kind := bad_request, raw_body := Err}},
                openai_responses:cancel(C, <<"id">>, #{response_mode => {raw, responses}})
            ),
            _ = observed(),
            ?assertMatch(
                {error, #{kind := authentication_error}},
                openai_responses:compact(C, #{model => <<"m">>})
            ),
            _ = observed(),
            ?assertMatch(
                {error, #{kind := invalid_response}},
                openai_responses:compact(C, #{model => <<"m">>})
            ),
            _ = observed(),
            ?assertMatch(
                {error, #{kind := internal_server_error}},
                openai_responses_input_tokens:count(C, #{})
            ),
            _ = observed(),
            {ok, R} = openai_responses_input_tokens:count(C, #{}, #{
                response_mode => {raw, input_token_count}
            }),
            _ = observed(),
            ?assertEqual(<<"not JSON">>, openai_response:body(R)),
            ?assertMatch({error, #{kind := invalid_response}}, openai_response:parse(R))
        end
    ).

captured_values(Config) ->
    Dir = proplists:get_value(data_dir, Config),
    {ok, A} = file:read_file(filename:join(Dir, "compact.body.json")),
    {ok, B} = file:read_file(filename:join(Dir, "count.body.json")),
    {ok, Cancel} = file:read_file(filename:join(Dir, "cancel.body.json")),
    with_routes(
        #{
            <<"/v1/responses/compact">> => [step(200, A)],
            <<"/v1/responses/input_tokens">> => [step(200, B)],
            <<"/v1/responses/resp_fixture/cancel">> => [step(200, Cancel)]
        },
        #{},
        fun(C) ->
            {ok, X} = openai_responses:compact(C, #{model => <<"gpt-6-luna">>}, #{
                response_mode => {raw, compaction}
            }),
            _ = observed(),
            {ok, Y} = openai_responses_input_tokens:count(C, #{}, #{
                response_mode => {raw, input_token_count}
            }),
            _ = observed(),
            {ok, Z} = openai_responses:cancel(C, <<"resp_fixture">>, #{
                response_mode => {raw, responses}
            }),
            _ = observed(),
            {ok, Cancelled} = openai_response:parse(Z),
            ?assertEqual(
                <<"cancelled">>, maps:get(<<"status">>, openai_response:to_map(Cancelled))
            ),
            lists:foreach(
                fun({Raw, Bytes, Name}) ->
                    ?assertEqual(Bytes, openai_response:body(Raw)),
                    {ok, P} = openai_response:parse(Raw),
                    {ok, ExpectedBytes} = file:read_file(
                        filename:join(Dir, Name ++ ".model.pinned.json")
                    ),
                    ?assertEqual(json:decode(ExpectedBytes), openai_response:to_map(P))
                end,
                [{X, A, "compact"}, {Y, B, "count"}, {Z, Cancel, "cancel"}]
            )
        end
    ).

retry_timeout(_) ->
    with_routes(
        #{
            <<"/v1/responses/compact">> => [step(500, <<"retry">>), step(200, compact())],
            <<"/v1/responses/input_tokens">> => [step(200, count())]
        },
        #{},
        fun(C) ->
            {ok, _} = openai_responses:compact(C, #{model => <<"m">>}, #{max_retries => 1}),
            A = observed(),
            B = observed(),
            ?assertEqual(maps:get(body, A), maps:get(body, B)),
            ?assertMatch(
                {error, #{kind := timeout}},
                openai_responses_input_tokens:count(C, #{}, #{total_timeout_ms => 0})
            ),
            {ok, _} = openai_responses_input_tokens:count(C, #{}),
            _ = observed()
        end
    ).

%% Fixed test-input vocabulary, never atoms derived from arbitrary external text.
external(Value) when is_map(Value) ->
    Names = #{<<"model">> => model, <<"response_mode">> => response_mode, <<"unknown">> => unknown},
    Modes = #{<<"responses">> => responses, <<"input_token_count">> => input_token_count},
    maps:from_list([{maps:get(K, Names), maps:get(V, Modes, V)} || {K, V} <- maps:to_list(Value)]);
external(Value) ->
    Value.

compact() ->
    <<"{\"id\":\"cmp_test\",\"created_at\":0,\"object\":\"response.compaction\",",
        "\"output\":[{\"id\":\"cmp_item\",\"type\":\"compaction\",\"encrypted_content\":\"opaque\"}],",
        "\"usage\":{\"input_tokens\":1,\"output_tokens\":1,\"total_tokens\":2,",
        "\"input_tokens_details\":{\"cached_tokens\":0,\"cache_write_tokens\":0},",
        "\"output_tokens_details\":{\"reasoning_tokens\":0}}}">>.

count() ->
    <<"{\"object\":\"response.input_tokens\",\"input_tokens\":5}">>.

response(Status) ->
    iolist_to_binary(
        json:encode(#{
            <<"id">> => <<"resp_test">>,
            <<"object">> => <<"response">>,
            <<"output">> => [],
            <<"status">> => Status
        })
    ).

step(Status, Body) ->
    #{
        response => #{
            status => Status,
            body => iolist_to_binary(Body),
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"local-operation-id">>,
                <<"retry-after-ms">> => <<"1">>
            }
        }
    }.

observed() ->
    receive
        {fixture_request, _, I} -> I
    after 3000 -> error(no_request)
    end.

sent_body() ->
    json:decode(maps:get(body, observed())).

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
