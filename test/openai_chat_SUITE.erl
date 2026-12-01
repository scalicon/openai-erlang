%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_chat_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, init_per_testcase/2, end_per_testcase/2]).

-export([
    all/0,
    partial_reference/1,
    state_reference/1,
    model_reference/1,
    nonfinite/1,
    buffered_wire/1,
    controlled_stored/1,
    errors_and_invalid/1,
    raw_stream/1,
    high_stream/1,
    timeout_retry/1,
    validator_cleanup/1,
    limits_and_neighbor/1,
    eof_and_finish/1,
    consumer_cleanup/1,
    raw_header_cleanup/1,
    snapshot_boundary/1,
    request_reference/1,
    capture_reference/1,
    nonfinite_prefix_review/1,
    tool_validator_review/1
]).

suite() ->
    [{timetrap, {seconds, 40}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

all() ->
    [
        partial_reference,
        state_reference,
        model_reference,
        nonfinite,
        buffered_wire,
        controlled_stored,
        errors_and_invalid,
        raw_stream,
        high_stream,
        timeout_retry,
        validator_cleanup,
        limits_and_neighbor,
        eof_and_finish,
        consumer_cleanup,
        raw_header_cleanup,
        snapshot_boundary,
        request_reference,
        capture_reference,
        nonfinite_prefix_review,
        tool_validator_review
    ].

request_reference(Config) ->
    #{<<"vectors">> := Vectors} = json:decode(data(Config, "request-reference.json")),
    lists:foreach(
        fun({N, V}) ->
            Params = sentinels(maps:get(<<"params">>, V)),
            {ok, Prepared} = openai_chat_completions:prepare(Params, #{}, create),
            Expected = maps:get(<<"wire">>, V),
            Actual = maps:get(json, Prepared),
            case Actual =:= Expected of
                true -> ok;
                false -> error({request_reference, N, Actual, Expected})
            end
        end,
        lists:zip(lists:seq(1, length(Vectors)), Vectors)
    ).

sentinels(#{<<"$sentinel">> := <<"omit">>}) ->
    omit;
sentinels(M) when is_map(M) ->
    maps:map(
        fun(_, V) ->
            sentinels(V)
        end,
        M
    );
sentinels(L) when is_list(L) ->
    [sentinels(V) || V <- L];
sentinels(V) ->
    V.

buffered_wire(Config) ->
    Body = data(Config, "buffered.json"),
    with_routes(
        #{<<"/v1/chat/completions">> => [step(200, Body), step(200, Body)]},
        #{
            default_query => #{<<"keep">> => <<"client">>},
            default_headers => [{<<"X-Test">>, <<"client">>}]
        },
        fun(C) ->
            Params = (params())#{
                store => true,
                response_format => #{<<"type">> => <<"json_object">>},
                messages => [
                    #{<<"role">> => <<"user">>, <<"content">> => <<"雪"/utf8>>, <<"name">> => omit}
                ],
                tools => [
                    #{
                        <<"type">> => <<"function">>,
                        <<"function">> => #{
                            <<"name">> => <<"flag">>,
                            <<"description">> => undefined,
                            <<"parameters">> => #{<<"type">> => <<"object">>}
                        }
                    }
                ]
            },
            {ok, Value} = openai_chat_completions:create(C, Params, #{
                extra_headers => [{<<"x-test">>, <<"request">>}],
                extra_query => [{<<"tag">>, <<"a">>}, {<<"tag">>, <<"b">>}],
                extra_body => #{<<"model">> => <<"override">>, <<"extra">> => null}
            }),
            Info = observed(),
            ?assertEqual(<<"POST">>, maps:get(method, Info)),
            Wire = json:decode(maps:get(body, Info)),
            ?assertEqual(<<"override">>, maps:get(<<"model">>, Wire)),
            ?assertEqual(<<"request">>, maps:get(<<"x-test">>, maps:get(headers, Info))),
            ?assertEqual(<<"keep=client&tag=a&tag=b">>, maps:get(query, Info)),
            [M] = maps:get(<<"messages">>, Wire),
            ?assertNot(maps:is_key(<<"name">>, M)),
            ?assertEqual(<<"雪"/utf8>>, maps:get(<<"content">>, M)),
            ?assertEqual(<<"chatcmpl_fixture">>, maps:get(<<"id">>, openai_response:to_map(Value))),
            {ok, Raw} = openai_chat_completions:create(C, params(), #{
                response_mode => {raw, chat_completion}
            }),
            ?assertEqual(Body, openai_response:body(Raw)),
            ?assertEqual(<<"req_chat_fixture">>, openai_response:request_id(Raw)),
            {ok, Parsed} = openai_response:parse(Raw),
            ?assertEqual({ok, Parsed}, openai_response:parse(Raw)),
            _ = observed(),
            ok = openai:close(C),
            ?assertEqual({ok, Parsed}, openai_response:parse(Raw)),
            ?assertEqual(json:decode(Body), openai_response:to_map(Parsed))
        end
    ).

controlled_stored(Config) ->
    %% Positive route responses are controlled source-contract CT, NOT live storage evidence.
    %% TODO API-0280/API-0282/API-0277: live storage awaits OpenAI Support
    %% investigation; this local test does not confirm stored lifecycle on OpenAI.
    Body = data(Config, "buffered.json"),
    Updated = json:encode((json:decode(Body))#{<<"metadata">> => #{<<"probe">> => <<"ct">>}}),
    Deleted =
        <<"{\"id\":\"chatcmpl_fixture\",\"object\":\"chat.completion.deleted\",\"deleted\":true}">>,
    Path = <<"/v1/chat/completions/a%2Fb%20%25%E9%9B%AA%3F%23">>,
    with_routes(
        #{
            Path => [
                step(200, Body),
                step(200, Body),
                step(200, Updated),
                step(200, Updated),
                step(200, Deleted),
                step(200, Deleted)
            ]
        },
        #{},
        fun(C) ->
            ID = <<"a/b %雪?#"/utf8>>,
            {ok, Raw} = openai_chat_completions:retrieve(C, ID, #{
                response_mode => {raw, chat_completion}
            }),
            I = observed(),
            ?assertEqual(Path, maps:get(path, I)),
            ?assertEqual(<<"GET">>, maps:get(method, I)),
            {ok, _} = openai_response:parse(Raw),
            {ok, Retrieved} = openai_chat_completions:retrieve(C, ID, #{
                extra_query => [{<<"tag">>, <<"a">>}, {<<"tag">>, <<"b">>}]
            }),
            ?assertEqual(<<"tag=a&tag=b">>, maps:get(query, observed())),
            ?assertEqual(json:decode(Body), openai_response:to_map(Retrieved)),
            {ok, U} = openai_chat_completions:update(C, ID, #{metadata => null}),
            ?assertEqual(#{<<"metadata">> => null}, json:decode(maps:get(body, observed()))),
            ?assertEqual(
                #{<<"probe">> => <<"ct">>}, maps:get(<<"metadata">>, openai_response:to_map(U))
            ),
            {ok, URaw} = openai_chat_completions:update(C, ID, #{metadata => null}, #{
                response_mode => {raw, chat_completion},
                extra_body => #{<<"metadata">> => #{<<"probe">> => <<"ct">>}},
                extra_headers => [{<<"X-Update">>, <<"yes">>}]
            }),
            UI = observed(),
            ?assertEqual(<<"yes">>, maps:get(<<"x-update">>, maps:get(headers, UI))),
            ?assertEqual(
                #{<<"metadata">> => #{<<"probe">> => <<"ct">>}}, json:decode(maps:get(body, UI))
            ),
            {ok, UP} = openai_response:parse(URaw),
            ?assertEqual({ok, UP}, openai_response:parse(URaw)),
            {ok, D} = openai_chat_completions:delete(C, ID, #{
                response_mode => {raw, chat_completion_deleted}
            }),
            ?assertEqual(<<"DELETE">>, maps:get(method, observed())),
            ?assertEqual(Deleted, openai_response:body(D)),
            {ok, DV} = openai_response:parse(D),
            ?assertEqual(true, maps:get(<<"deleted">>, openai_response:to_map(DV))),
            ?assertEqual({ok, DV}, openai_response:parse(D)),
            {ok, DP} = openai_chat_completions:delete(C, ID),
            _ = observed(),
            ?assertEqual(json:decode(Deleted), openai_response:to_map(DP)),
            ok = openai:close(C),
            ?assertEqual({ok, UP}, openai_response:parse(URaw)),
            ?assertEqual(Body, openai_response:body(Raw)),
            ?assertEqual({ok, DV}, openai_response:parse(D))
        end
    ).

errors_and_invalid(Config) ->
    ErrorBody = data(Config, "stored-404.json"),
    with_routes(
        #{
            <<"/v1/chat/completions/missing">> => [step(404, ErrorBody), step(404, ErrorBody)],
            <<"/v1/chat/completions">> => [step(200, <<"plain">>), step(200, <<>>)]
        },
        #{},
        fun(C) ->
            lists:foreach(
                fun(O) ->
                    {error, E} = openai_chat_completions:retrieve(C, <<"missing">>, O),
                    ?assertEqual(not_found, maps:get(kind, E)),
                    ?assertEqual(ErrorBody, maps:get(raw_body, E)),
                    ?assertEqual(<<"not_found">>, maps:get(<<"code">>, maps:get(body, E))),
                    _ = observed()
                end,
                [#{}, #{response_mode => {raw, chat_completion}}]
            ),
            {error, #{kind := invalid_argument}} = openai_chat_completions:create(C, #{
                model => <<"m">>
            }),
            {error, #{kind := invalid_argument}} = openai_chat_completions:create(C, (params())#{
                <<"model">> => <<"duplicate">>
            }),
            {error, #{kind := invalid_argument}} = openai_chat_completions:retrieve(C, <<>>),
            {error, #{kind := invalid_argument}} = openai_chat_completions:prepare(
                #{}, #{}, update
            ),
            {error, #{kind := unsupported_option}} = openai_chat_completions:create(C, params(), #{
                response_mode => chat_completion_deleted
            }),
            {error, #{kind := unsupported_option}} = openai_chat_completions:prepare(
                (params())#{response_format => {typed, format()}}, #{}, create
            ),
            receive
                {fixture_request, _, _} -> error(invalid_was_sent)
            after 0 -> ok
            end,
            %% Non-strict model fallback is content-type dependent, including empty body.
            {error, #{kind := invalid_response}} = openai_chat_completions:create(C, params()),
            _ = observed(),
            {error, #{kind := invalid_response}} = openai_chat_completions:create(C, params()),
            _ = observed()
        end
    ).

raw_stream(Config) ->
    SSE = data(Config, "text.sse"),
    with_routes(#{<<"/v1/chat/completions">> => [sse_step(SSE)]}, #{}, fun(C) ->
        {ok, Raw} = openai_chat_completions:create(C, (params())#{stream => true}, #{
            response_mode => {raw, chat_completion}
        }),
        {ok, S} = openai_response:parse(Raw),
        {ok, First} = openai_stream:next(S),
        ?assertEqual(<<"chat.completion.chunk">>, maps:get(<<"object">>, First)),
        ?assertEqual({ok, S}, openai_response:parse(Raw)),
        Tail = drain(S, []),
        ?assertEqual(3, length(Tail)),
        _ = observed(),
        ok = openai_stream:close(S),
        ?assertEqual({ok, S}, openai_response:parse(Raw))
    end).

high_stream(Config) ->
    with_routes(
        #{
            <<"/v1/chat/completions">> => [
                sse_step(data(Config, "structured.sse")), sse_step(data(Config, "function.sse"))
            ]
        },
        #{},
        fun(C) ->
            {ok, S} = openai_chat_completions:stream(C, (params())#{
                response_format => {typed, format()}
            }),
            try
                {ok, Final} = openai_chat_completions_stream:get_final_completion(S),
                [Choice] = maps:get(<<"choices">>, openai_response:to_map(Final)),
                ?assertEqual(
                    #{<<"ok">> => true}, maps:get(<<"parsed">>, maps:get(<<"message">>, Choice))
                ),
                ?assertEqual(<<"req_chat_fixture">>, openai_response:request_id(Final)),
                _ = observed()
            after
                ok = openai_stream:close(S)
            end,
            Tool = #{
                <<"type">> => <<"function">>,
                <<"function">> => #{<<"name">> => <<"flag">>, <<"strict">> => true}
            },
            {ok, TS} = openai_chat_completions:stream(C, (params())#{tools => [Tool]}),
            try
                Events = drain(TS, []),
                ?assert(
                    lists:any(
                        fun(E) ->
                            maps:get(<<"type">>, E) =:= <<"tool_calls.function.arguments.done">>
                        end,
                        Events
                    )
                ),
                {ok, TF} = openai_chat_completions_stream:get_final_completion(TS),
                [TC] = maps:get(<<"choices">>, openai_response:to_map(TF)),
                [Call] = maps:get(<<"tool_calls">>, maps:get(<<"message">>, TC)),
                ?assertEqual(
                    #{<<"ok">> => true},
                    maps:get(<<"parsed_arguments">>, maps:get(<<"function">>, Call))
                ),
                _ = observed()
            after
                ok = openai_stream:close(TS)
            end
        end
    ).

timeout_retry(Config) ->
    with_routes(
        #{<<"/v1/chat/completions">> => [step(503, <<"{}">>), sse_step(data(Config, "text.sse"))]},
        #{max_retries => 1},
        fun(C) ->
            {ok, S} = openai_chat_completions:stream(C, params()),
            try
                {ok, _} = openai_chat_completions_stream:get_final_completion(S),
                _ = observed(),
                _ = observed()
            after
                ok = openai_stream:close(S)
            end,
            {error, #{kind := timeout}} = openai_chat_completions:create(C, params(), #{
                total_timeout_ms => 0
            }),
            receive
                {fixture_request, _, _} -> error(zero_total_sent)
            after 0 -> ok
            end
        end
    ).

validator_cleanup(Config) ->
    with_routes(
        #{
            <<"/v1/chat/completions">> => [
                sse_step(data(Config, "structured.sse")), step(200, data(Config, "buffered.json"))
            ]
        },
        #{},
        fun(C) ->
            Bad = (format())#{
                parse := fun(Bytes) ->
                    case Bytes of
                        <<>> -> {error, invalid};
                        _ -> error(credential_like_private_reason)
                    end
                end
            },
            {ok, S} = openai_chat_completions:stream(C, (params())#{response_format => {typed, Bad}}),
            Resources = monitor_requests(),
            {error, E} = openai_chat_completions_stream:get_final_completion(S),
            ?assertEqual(validator_failed, maps:get(kind, E)),
            ?assertEqual(
                nomatch, binary:match(term_to_binary(E), <<"credential_like_private_reason">>)
            ),
            ok = openai_stream:close(S),
            down_resources(Resources),
            _ = observed(),
            ok = openai_stream:close(S),
            {ok, _} = openai_chat_completions:create(C, params()),
            _ = observed()
        end
    ).

eof_and_finish(Config) ->
    Body = data(Config, "text.sse"),
    [First | _] = [
        V
     || <<"data: ", V/binary>> <- binary:split(Body, <<"\n">>, [global]), V =/= <<"[DONE]">>
    ],
    Chunk = json:decode(First),
    [Choice] = maps:get(<<"choices">>, Chunk),
    lists:foreach(
        fun(Reason) ->
            Broken = Chunk#{<<"choices">> := [Choice#{<<"finish_reason">> := Reason}]},
            with_routes(
                #{
                    <<"/v1/chat/completions">> => [
                        sse_step([<<"data: ">>, json:encode(Broken), <<"\n\ndata: [DONE]\n\n">>]),
                        step(200, data(Config, "buffered.json"))
                    ]
                },
                #{},
                fun(C) ->
                    {ok, S} = openai_chat_completions:stream(C, params()),
                    Resources = monitor_requests(),
                    Kind =
                        case Reason of
                            <<"length">> -> length_finish_reason;
                            _ -> content_filter_finish_reason
                        end,
                    {error, #{kind := Kind, completion := Completion}} = openai_chat_completions_stream:get_final_completion(
                        S
                    ),
                    ?assert(is_map(openai_response:to_map(Completion))),
                    ok = openai_stream:close(S),
                    down_resources(Resources),
                    _ = observed(),
                    {ok, _} = openai_chat_completions:create(C, params()),
                    _ = observed(),
                    ok = openai_stream:close(S)
                end
            )
        end,
        [<<"length">>, <<"content_filter">>]
    ),
    %% A valid chunk followed by EOF is not a Responses completed-only contract.
    with_routes(
        #{
            <<"/v1/chat/completions">> => [
                sse_step([<<"data: ">>, First, <<"\n\n">>]),
                sse_step(<<"data: \xff">>),
                sse_step(<<"data: {\n\n">>)
            ]
        },
        #{},
        fun(C) ->
            {ok, S} = openai_chat_completions:stream(C, params()),
            {ok, _} = openai_chat_completions_stream:get_final_completion(S),
            ok = openai_stream:close(S),
            _ = observed(),
            lists:foreach(
                fun(_) ->
                    {ok, Bad} = openai_chat_completions:stream(C, params()),
                    {error, _} = openai_stream:next(Bad),
                    ok = openai_stream:close(Bad),
                    _ = observed()
                end,
                [utf8, json]
            )
        end
    ).

consumer_cleanup(Config) ->
    F = openai_https_fixture:start(#{observer => self(), controlled_chat => true}),
    {ok, C} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        trust_env => false,
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        {ok, S} = openai_chat_completions:stream(C, params()),
        H =
            receive
                {fixture_stream, Handler} -> Handler
            after 2000 -> error(no_handler)
            end,
        Resources = monitor_resources(),
        [Line | _] = binary:split(data(Config, "text.sse"), <<"\n\n">>, [global]),
        H ! {chunk, <<Line/binary, "\n\n">>},
        receive
            {fixture_chunk, H} -> ok
        after 2000 -> error(no_chunk)
        end,
        ?assertException(
            error,
            consumer_failed,
            openai_stream:consume(S, fun(Event) ->
                case maps:is_key(<<"test_return">>, Event) of
                    true -> ok;
                    false -> error(consumer_failed)
                end
            end)
        ),
        down_resources(Resources),
        ok = openai_stream:close(S)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

raw_header_cleanup(Config) ->
    with_routes(
        #{
            <<"/v1/chat/completions">> => [
                sse_step(data(Config, "text.sse")), step(200, data(Config, "buffered.json"))
            ]
        },
        #{},
        fun(C) ->
            {error, #{kind := unsupported_option}} = openai_chat_completions:stream(C, params(), #{
                extra_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]
            }),
            _ = observed(),
            {ok, _} = openai_chat_completions:create(C, params()),
            _ = observed()
        end
    ).

snapshot_boundary(Config) ->
    Body = data(Config, "structured.sse"),
    Chunks = [
        json:decode(V)
     || <<"data: ", V/binary>> <- binary:split(Body, <<"\n">>, [global]), V =/= <<"[DONE]">>
    ],
    {ok, Initial} = openai_chat_completions_stream:new(undefined, []),
    {_, Sizes} = lists:foldl(
        fun(Chunk, {State, Sums}) ->
            {ok, New, _} = openai_chat_completions_stream:handle_chunk(State, Chunk),
            {ok, Snap} = openai_chat_completions_stream:current_completion_snapshot(New),
            Size = iolist_size(json:encode(openai_response:to_map(Snap))),
            {New, [Size | Sums]}
        end,
        {Initial, []},
        Chunks
    ),
    Boundary = lists:max(Sizes),
    lists:foreach(
        fun(Limit) ->
            with_routes(
                #{
                    <<"/v1/chat/completions">> => [
                        sse_step(Body), step(200, data(Config, "buffered.json"))
                    ]
                },
                #{},
                fun(C) ->
                    {ok, S} = openai_chat_completions:stream(C, params(), #{
                        stream_limits => #{snapshot_bytes => Limit}
                    }),
                    _ =
                        case Limit of
                            Boundary ->
                                {ok, _} = openai_chat_completions_stream:get_final_completion(S);
                            _ ->
                                {error, #{kind := stream_limit_exceeded}} = openai_chat_completions_stream:get_final_completion(
                                    S
                                )
                        end,
                    _ = observed(),
                    ok = openai_stream:close(S),
                    {ok, _} = openai_chat_completions:create(C, params()),
                    _ = observed()
                end
            )
        end,
        [Boundary, Boundary - 1]
    ).

monitor_resources() ->
    Pids = lists:flatmap(
        fun({_, P, _, _}) ->
            State = sys:get_state(P),
            [maps:get(pid, R) || R <- maps:values(maps:get(requests, State))] ++
                lists:flatmap(
                    fun(E) ->
                        [maps:get(worker, E), maps:get(gun, E)]
                    end,
                    maps:values(maps:get(connections, State))
                )
        end,
        supervisor:which_children(openai_sup)
    ),
    [{P, monitor(process, P)} || P <- lists:usort(Pids)].

monitor_requests() ->
    %% After HTTP EOF, idle reusable connections are context-owned; the retained
    %% immutable cursor's driver terminates on explicit close.
    [
        {maps:get(pid, R), monitor(process, maps:get(pid, R))}
     || {_, P, _, _} <- supervisor:which_children(openai_sup),
        R <- maps:values(maps:get(requests, sys:get_state(P)))
    ].

down_resources(Resources) ->
    lists:foreach(
        fun({P, M}) ->
            receive
                {'DOWN', M, process, P, _} -> ok
            after 4000 -> error(cleanup_unconfirmed)
            end
        end,
        Resources
    ).

limits_and_neighbor(Config) ->
    with_routes(
        #{
            <<"/v1/chat/completions">> => [
                sse_step(data(Config, "structured.sse")), step(200, data(Config, "buffered.json"))
            ]
        },
        #{},
        fun(C) ->
            {ok, S} = openai_chat_completions:stream(C, params(), #{
                stream_limits => #{snapshot_bytes => 1}
            }),
            {error, #{kind := stream_limit_exceeded}} = openai_stream:next(S),
            _ = observed(),
            ok = openai_stream:close(S),
            {ok, _} = openai_chat_completions:create(C, params()),
            _ = observed()
        end
    ).

format() ->
    #{
        name => <<"Flag">>,
        schema => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{<<"ok">> => #{<<"type">> => <<"boolean">>}},
            <<"required">> => [<<"ok">>],
            <<"additionalProperties">> => false
        },
        parse => fun(Bytes) ->
            case json:decode(Bytes) of
                #{<<"ok">> := V} when is_boolean(V) -> {ok, #{<<"ok">> => V}};
                _ -> {error, invalid}
            end
        end
    }.

params() ->
    #{
        model => <<"gpt-6-luna">>,
        messages => [#{<<"role">> => <<"user">>, <<"content">> => <<"Reply OK.">>}]
    }.

data(Config, Name) ->
    {ok, B} = file:read_file(filename:join(proplists:get_value(data_dir, Config), Name)),
    B.

drain(S, Acc) ->
    case openai_stream:next(S) of
        {ok, E} -> drain(S, [E | Acc]);
        eos -> lists:reverse(Acc);
        Error -> error({stream_failed, Error})
    end.

step(Status, Body) ->
    #{
        response => #{
            status => Status,
            body => iolist_to_binary(Body),
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_chat_fixture">>,
                <<"retry-after-ms">> => <<"1">>
            }
        }
    }.

sse_step(Body) ->
    S = step(200, Body),
    R = maps:get(response, S),
    S#{
        response := R#{
            headers := (maps:get(headers, R))#{<<"content-type">> => <<"text/event-stream">>}
        }
    }.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 3000 -> error(no_request)
    end.

with_routes(Routes, Options, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    try
        {ok, C} = openai:new(
            maps:merge(
                #{
                    api_key => <<"fake-chat-key">>,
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

model_reference(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "model-reference.json")
    ),
    #{<<"vectors">> := Vectors} = json:decode(Bytes),
    lists:foreach(
        fun({N, V}) ->
            Mode = binary_to_existing_atom(maps:get(<<"mode">>, V)),
            {ok, Model} = openai_response:construct(maps:get(<<"data">>, V), Mode),
            Options = maps:from_list([
                {reference_option(K), X}
             || {K, X} <- maps:to_list(maps:get(<<"options">>, V))
            ]),
            Actual = openai_response:to_map(Model, Options),
            ?assertEqual(Actual, openai_response:to_map(Model, Options#{mode => native})),
            Expected = maps:get(<<"python">>, V),
            case Actual =:= Expected of
                true -> ok;
                false -> error({model_python, N, Actual, Expected})
            end,
            JSON = openai_response:to_map(Model, Options#{mode => json}),
            ExpectedJSON = maps:get(<<"json">>, V),
            case JSON =:= ExpectedJSON of
                true -> ok;
                false -> error({model_json, N, JSON, ExpectedJSON})
            end,
            Encoded = openai_response:to_json(Model, Options),
            case is_binary(Encoded) andalso json:decode(Encoded) =:= maps:get(<<"to_json">>, V) of
                true -> ok;
                false -> error({model_to_json, N, Encoded})
            end
        end,
        lists:zip(lists:seq(1, length(Vectors)), Vectors)
    ).

nonfinite(_) ->
    lists:foreach(
        fun(Marker) ->
            Data = #{
                <<"type">> => <<"content.delta">>,
                <<"delta">> => <<"NaN">>,
                <<"snapshot">> => <<"NaN">>,
                <<"parsed">> => #{<<"n">> => [Marker]}
            },
            {ok, Value} = openai_response:construct(Data, chat_event),
            Data = openai_response:to_map(Value),
            Expected = Data#{<<"parsed">> := #{<<"n">> => [null]}},
            Expected = openai_response:to_map(Value, #{mode => json}),
            Expected = json:decode(openai_response:to_json(Value)),
            {error, #{kind := invalid_argument}} = openai_request:prepare(#{
                ref => make_ref(),
                method => post,
                path => <<"/chat/completions">>,
                json => #{<<"n">> => Marker}
            })
        end,
        [json_nan, json_positive_infinity, json_negative_infinity]
    ).

capture_reference(Config) ->
    #{<<"cases">> := Cases} = json:decode(data(Config, "capture-reference.json")),
    lists:foreach(fun replay_state/1, lists:zip(lists:seq(1, length(Cases)), Cases)).

state_reference(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "state-reference.json")
    ),
    #{<<"cases">> := Cases} = json:decode(Bytes),
    lists:foreach(fun replay_state/1, lists:zip(lists:seq(1, length(Cases)), Cases)).

replay_state({N, C}) ->
    Format =
        case maps:get(<<"format">>, C) of
            <<"typed">> ->
                {typed, #{
                    name => <<"Reference">>,
                    schema => #{},
                    parse => validator(maps:get(<<"content_validator">>, C))
                }};
            _ ->
                case maps:get(<<"format_wire">>, C) of
                    null -> undefined;
                    WireFormat -> WireFormat
                end
        end,
    Tools = [
        case
            lists:member(
                maps:get(<<"name">>, maps:get(<<"function">>, T, #{}), null),
                maps:get(<<"typed_tools">>, C)
            )
        of
            true ->
                T#{
                    parse => validator(
                        maps:get(
                            maps:get(<<"name">>, maps:get(<<"function">>, T)),
                            maps:get(<<"tool_validators">>, C)
                        )
                    )
                };
            false ->
                T
        end
     || T <- maps:get(<<"tools">>, C)
    ],
    {ok, Initial} = openai_chat_completions_stream:new(Format, Tools),
    {Last, Failed} = lists:foldl(
        fun(Step, {State, _}) ->
            Result = openai_chat_completions_stream:handle_chunk(
                State, maps:get(<<"chunk">>, Step)
            ),
            case maps:find(<<"error">>, Step) of
                {ok, Class} ->
                    ExpectedKind = error_kind(Class),
                    case Result of
                        {error, #{kind := ExpectedKind}} -> {State, true};
                        _ -> error({state_error_mismatch, N, Class, Result})
                    end;
                error ->
                    case Result of
                        {ok, New, Events} ->
                            ExpectedEvents = maps:get(<<"events">>, Step),
                            case Events =:= ExpectedEvents of
                                true ->
                                    ok;
                                false ->
                                    error(
                                        {state_events, N, maps:get(<<"chunk">>, Step), Events,
                                            ExpectedEvents}
                                    )
                            end,
                            {ok, Snapshot} = openai_chat_completions_stream:current_completion_snapshot(
                                New
                            ),
                            Expected = maps:get(<<"snapshot">>, Step),
                            case openai_response:to_map(Snapshot) =:= Expected of
                                true ->
                                    {New, false};
                                false ->
                                    error(
                                        {state_snapshot, N, openai_response:to_map(Snapshot),
                                            Expected}
                                    )
                            end;
                        _ ->
                            error({state_transition, N, Result})
                    end
            end
        end,
        {Initial, false},
        maps:get(<<"steps">>, C)
    ),
    case Failed of
        true ->
            ok;
        false ->
            lists:foreach(
                fun(Expected) ->
                    Actual = openai_chat_completions_stream:get_final_completion(Last),
                    case Expected of
                        #{<<"ok">> := Map} ->
                            case Actual of
                                {ok, V} ->
                                    case openai_response:to_map(V) =:= Map of
                                        true ->
                                            ok;
                                        false ->
                                            error(
                                                {final_value, N, openai_response:to_map(V), Map}
                                            )
                                    end;
                                _ ->
                                    error({final_outcome, N, Actual})
                            end;
                        #{<<"error">> := Class} ->
                            Kind = error_kind(Class),
                            case Actual of
                                {error, #{kind := Kind}} -> ok;
                                _ -> error({final_error, N, Actual, Kind})
                            end
                    end
                end,
                maps:get(<<"finals">>, C)
            )
    end.

validator(Values) ->
    fun(Bytes) ->
        case maps:get(Bytes, Values, undefined) of
            #{<<"ok">> := V} -> {ok, V};
            #{<<"error">> := _} -> {error, reference_validation};
            undefined -> error(unobserved_validator_input)
        end
    end.

error_kind(<<"LengthFinishReasonError">>) ->
    length_finish_reason;
error_kind(<<"ContentFilterFinishReasonError">>) ->
    content_filter_finish_reason;
error_kind(<<"ValidationError">>) ->
    validator_failed;
error_kind(_) ->
    invalid_response.

nonfinite_prefix_review(Config) ->
    #{<<"vectors">> := Vectors} = json:decode(data(Config, "review-prefix-reference.json")),
    lists:foreach(
        fun(#{<<"bytes_hex">> := Hex, <<"partial_mode">> := Partial, <<"expected">> := Expected}) ->
            Bytes = binary:decode_hex(string:uppercase(Hex)),
            Actual =
                case Partial of
                    true -> openai_partial_json:decode_prefix(Bytes);
                    false -> openai_partial_json:decode(Bytes)
                end,
            compare(Actual, Expected, Hex, Partial)
        end,
        Vectors
    ),
    lists:foreach(
        fun(Token) ->
            Chunks =
                [review_chunk(#{<<"role">> => <<"assistant">>})] ++
                    [
                        review_chunk(#{<<"content">> => B})
                     || B <- [<<"{\"n\":">>] ++ [<<C>> || <<C>> <= Token] ++ [<<"}">>]
                    ],
            Format =
                {typed, #{
                    name => <<"Number">>,
                    schema => #{},
                    parse => fun(_) ->
                        {ok, #{}}
                    end
                }},
            review_public(Config, Chunks, #{response_format => Format}, fun(S) ->
                Events = drain(S, []),
                Parsed = [P || #{<<"type">> := <<"content.delta">>, <<"parsed">> := P} <- Events],
                Marker =
                    case Token of
                        <<"NaN">> -> json_nan;
                        <<"Infinity">> -> json_positive_infinity;
                        _ -> json_negative_infinity
                    end,
                ?assert(lists:member(#{}, Parsed)),
                ?assert(lists:member(#{<<"n">> => Marker}, Parsed)),
                {ok, _} = openai_chat_completions_stream:get_final_completion(S)
            end)
        end,
        [<<"NaN">>, <<"Infinity">>, <<"-Infinity">>]
    ).

tool_validator_review(Config) ->
    #{<<"cases">> := [Case]} = json:decode(data(Config, "review-tools-reference.json")),
    replay_state({1, Case}),
    Steps = maps:get(<<"steps">>, Case),
    Tools = [
        T#{
            parse => validator(
                maps:get(
                    maps:get(<<"name">>, maps:get(<<"function">>, T)),
                    maps:get(<<"tool_validators">>, Case)
                )
            )
        }
     || T <- maps:get(<<"tools">>, Case)
    ],
    Chunks = [maps:get(<<"chunk">>, Step) || Step <- Steps],
    review_public(Config, Chunks, #{tools => Tools}, fun(S) ->
        review_snapshots(S, Steps),
        {ok, Final} = openai_chat_completions_stream:get_final_completion(S),
        [Choice] = maps:get(<<"choices">>, openai_response:to_map(Final)),
        Calls = maps:get(<<"tool_calls">>, maps:get(<<"message">>, Choice)),
        ?assertEqual(2, length(Calls)),
        lists:foreach(
            fun(Tool) ->
                ?assertEqual(
                    <<"validated">>,
                    maps:get(
                        <<"source">>,
                        maps:get(<<"parsed_arguments">>, maps:get(<<"function">>, Tool))
                    )
                )
            end,
            Calls
        )
    end).

review_snapshots(S, Steps) ->
    case openai_stream:next(S) of
        {ok, #{<<"type">> := <<"chunk">>}} ->
            [Step | Rest] = Steps,
            {ok, Snapshot} = openai_chat_completions_stream:current_completion_snapshot(S),
            ?assertEqual(maps:get(<<"snapshot">>, Step), openai_response:to_map(Snapshot)),
            review_snapshots(S, Rest);
        {ok, _} ->
            review_snapshots(S, Steps);
        eos ->
            ?assertEqual([], Steps);
        Error ->
            error({unexpected_review_error, Error})
    end.

review_public(Config, Chunks, Extra, Fun) ->
    Body = iolist_to_binary(
        [[<<"data: ">>, json:encode(Chunk), <<"\n\n">>] || Chunk <- Chunks] ++
            [<<"data: [DONE]\n\n">>]
    ),
    with_routes(
        #{<<"/v1/chat/completions">> => [sse_step(Body), step(200, data(Config, "buffered.json"))]},
        #{},
        fun(C) ->
            {ok, S} = openai_chat_completions:stream(C, maps:merge(params(), Extra)),
            Resources = monitor_resources(),
            _ =
                try
                    Fun(S)
                after
                    ok = openai_stream:close(S)
                end,
            _ = observed(),
            {ok, _} = openai_chat_completions:create(C, params()),
            _ = observed(),
            ok = openai:close(C),
            down_resources(Resources)
        end
    ).

review_chunk(Delta) ->
    #{
        <<"id">> => <<"chatcmpl-review">>,
        <<"object">> => <<"chat.completion.chunk">>,
        <<"created">> => 1,
        <<"model">> => <<"test">>,
        <<"choices">> => [
            #{
                <<"index">> => 0,
                <<"delta">> => Delta,
                <<"finish_reason">> => null
            }
        ]
    }.

partial_reference(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "partial-reference.json")
    ),
    #{<<"cases">> := Cases} = json:decode(Bytes),
    lists:foreach(fun compare_prefix/1, Cases).

compare_prefix(#{<<"bytes_hex">> := Hex, <<"partial">> := Partial, <<"complete">> := Complete}) ->
    Bytes = binary:decode_hex(string:uppercase(Hex)),
    compare(openai_partial_json:decode_prefix(Bytes), Partial, Hex, partial),
    compare(openai_partial_json:decode(Bytes), Complete, Hex, complete).

compare({ok, Actual}, #{<<"result">> := <<"ok">>, <<"value">> := Expected}, Hex, Mode) ->
    case normalize(Actual) =:= Expected of
        true -> ok;
        false -> error({partial_json_value, Mode, Hex, normalize(Actual), Expected})
    end;
compare({error, #{kind := invalid_response}}, #{<<"result">> := <<"error">>}, _, _) ->
    ok;
compare(Actual, Expected, Hex, Mode) ->
    error({partial_json_outcome, Mode, Hex, Actual, Expected}).

normalize(json_nan) ->
    #{<<"$reference_nonfinite_float">> => <<"nan">>};
normalize(json_positive_infinity) ->
    #{<<"$reference_nonfinite_float">> => <<"inf">>};
normalize(json_negative_infinity) ->
    #{<<"$reference_nonfinite_float">> => <<"-inf">>};
normalize(V) when is_map(V) ->
    maps:map(
        fun(_, X) ->
            normalize(X)
        end,
        V
    );
normalize(V) when is_list(V) ->
    [normalize(X) || X <- V];
normalize(V) ->
    V.

%% External pinned fixture names stay unchanged; translate only the selector.
reference_option(<<"exclude_none">>) ->
    exclude_null;
reference_option(K) ->
    binary_to_existing_atom(K).
