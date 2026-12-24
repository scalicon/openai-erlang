%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_parsing_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    methods/1,
    collisions/1,
    cache/1,
    errors/1,
    precedence/1,
    selection/1,
    tools/1,
    values/1,
    lifecycle/1,
    captures/1,
    retry/1,
    application_cleanup/1,
    partial/1,
    consumer_exception/1,
    owner_death/1,
    stream_flag/1,
    refusal/1,
    header_modes/1,
    closed_cache/1,
    reentrant/1,
    method_errors/1,
    multiple_calls/1,
    raw_header_limits/1,
    utf8_results/1,
    text_release_race/1,
    limits_validation/1
]).

suite() ->
    [{timetrap, {seconds, 45}}].

all() ->
    [
        methods,
        collisions,
        cache,
        errors,
        precedence,
        selection,
        tools,
        values,
        lifecycle,
        captures,
        retry,
        application_cleanup,
        partial,
        consumer_exception,
        owner_death,
        stream_flag,
        refusal,
        header_modes,
        closed_cache,
        reentrant,
        method_errors,
        multiple_calls,
        raw_header_limits,
        utf8_results,
        text_release_race,
        limits_validation
    ].

init_per_testcase(_, C) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    C.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

limits_validation(_) ->
    Invalid = [
        #{raw_bytes => -1},
        #{decoded_bytes => -1},
        #{line_bytes => -1},
        #{raw_bytes => 0.0},
        #{decoded_bytes => <<"0">>},
        #{line_bytes => false},
        #{decoded_bytes => []},
        #{unknown => 0},
        #{<<"decoded_bytes">> => 0},
        [],
        false,
        0,
        <<"limits">>
    ],
    Variants = [
        {chat, chat, normal},
        {chat, chat, raw},
        {chat, chat, body},
        {chat, chat, header},
        {beta, chat, normal},
        {beta, chat, raw},
        {beta, chat, body},
        {beta, chat, header},
        {responses, responses, normal},
        {responses, responses, raw},
        {responses, responses, header}
    ],
    lists:foreach(
        fun({Resource, Kind, Mode}) ->
            %% An empty scenario rejects any unexpected HTTP; no successful step
            %% can be silently consumed by an invalid request.
            with(Kind, [], fun(C) ->
                Credentials = atomics:new(1, []),
                {ok, Derived} = openai:with_options(C, #{
                    api_key => fun() ->
                        atomics:add(Credentials, 1, 1),
                        <<"fake">>
                    end
                }),
                O =
                    case Mode of
                        normal ->
                            #{};
                        header ->
                            #{extra_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]};
                        _ ->
                            #{response_mode => {Mode, cast(Kind)}}
                    end,
                lists:foreach(
                    fun(Limits) ->
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            call(Resource, Derived, params(Kind), O#{body_limits => Limits})
                        ),
                        ?assertEqual(0, atomics:get(Credentials, 1)),
                        receive
                            {fixture_request, _, _} -> error(http_on_invalid_limits)
                        after 0 -> ok
                        end
                    end,
                    Invalid
                ),
                cleanup_context(C)
            end)
        end,
        Variants
    ).

raw_header_limits(_) ->
    Bytes = iolist_to_binary(json:encode(chat())),
    lists:foreach(
        fun(Coding) ->
            Raw =
                case Coding of
                    identity -> Bytes;
                    gzip -> zlib:gzip(Bytes)
                end,
            Enc = atom_to_binary(Coding),
            #{response := Response} = step(Raw),
            S = #{
                response => Response#{
                    headers := (maps:get(headers, Response))#{<<"content-encoding">> => Enc}
                }
            },
            N = byte_size(Bytes),
            RN = byte_size(Raw),
            Cases = [
                {#{decoded_bytes => 0}, false},
                {#{decoded_bytes => N - 1}, false},
                {#{decoded_bytes => N}, true},
                {#{raw_bytes => 0}, false},
                {#{raw_bytes => RN - 1}, false},
                {#{raw_bytes => RN}, true},
                {#{decoded_bytes => N, raw_bytes => RN}, true},
                {#{decoded_bytes => null, raw_bytes => null}, true},
                {#{decoded_bytes => undefined, raw_bytes => undefined}, true},
                {null, true},
                {undefined, true},
                {#{}, true}
            ],
            lists:foreach(
                fun(Selection) ->
                    lists:foreach(
                        fun({Limits, Pass}) ->
                            with(chat, [S, step(chat())], fun(C) ->
                                put(validations, 0),
                                O =
                                    case Selection of
                                        explicit ->
                                            #{response_mode => {raw, parsed_chat_completion}};
                                        header ->
                                            #{
                                                extra_headers => [
                                                    {<<"X-Stainless-Raw-Response">>, <<"true">>}
                                                ]
                                            }
                                    end,
                                Result = call(chat, C, params(chat), O#{body_limits => Limits}),
                                ?assertEqual(0, count()),
                                case {Pass, Result} of
                                    {false, {error, #{kind := body_too_large}}} ->
                                        ok;
                                    {true, {ok, B}} ->
                                        try
                                            {ok, Bytes} = openai_body:read(B),
                                            {ok, R} = openai_body:parse(B),
                                            assert_result(R),
                                            ?assertEqual(Raw, openai_response:body(R)),
                                            ?assertEqual({ok, R}, openai_body:parse(B)),
                                            ?assertEqual(1, count())
                                        after
                                            ok = openai_body:release(B)
                                        end;
                                    _ ->
                                        error({unexpected_limit_result, Selection, Coding, Limits})
                                end,
                                {ok, Neighbour} = call(chat, C, params(chat), #{}),
                                assert_result(Neighbour),
                                cleanup_context(C)
                            end)
                        end,
                        Cases
                    )
                end,
                [header, explicit]
            )
        end,
        [identity, gzip]
    ).

utf8_results(_) ->
    Bad = [
        <<255>>,
        <<195>>,
        <<226, 130>>,
        <<192, 175>>,
        <<237, 160, 128>>,
        #{<<255>> => true},
        #{<<"nested">> => [#{<<195>> => true}]},
        #{<<"nested">> => [<<"private_callback_data", 255>>]}
    ],
    Good = #{
        <<"ключ"/utf8>> => [
            <<"你好🙂"/utf8>>,
            false,
            0,
            <<>>,
            null,
            json_nan,
            json_positive_infinity,
            json_negative_infinity
        ]
    },
    lists:foreach(
        fun(Mode) ->
            lists:foreach(
                fun(Value) ->
                    Steps =
                        case Mode of
                            normal -> [step(chat()), step(chat())];
                            _ -> [step(chat())]
                        end,
                    with(chat, Steps, fun(C) ->
                        put(validations, 0),
                        put(validator_good, false),
                        F = fun(_) ->
                            put(validations, count() + 1),
                            {ok,
                                case get(validator_good) of
                                    true -> Good;
                                    _ -> Value
                                end}
                        end,
                        P = (params(chat))#{
                            response_format := {typed, (descriptor())#{parse := F}}
                        },
                        O =
                            case Mode of
                                normal -> #{};
                                _ -> #{response_mode => {Mode, parsed_chat_completion}}
                            end,
                        First = call(chat, C, P, O),
                        case {Mode, First} of
                            {normal, {error, E}} ->
                                validator_error(E),
                                ?assertEqual(1, count()),
                                put(validator_good, true),
                                {ok, R} = call(chat, C, P, O),
                                ?assertEqual(2, count()),
                                ?assertMatch(
                                    {ok, #{values := [{_, Good}]}}, openai_response:parsed(R)
                                );
                            {_, {ok, B}} ->
                                try
                                    ?assertEqual(0, count()),
                                    {error, E1} = openai_body:parse(B),
                                    validator_error(E1),
                                    {error, E2} = openai_body:parse(B),
                                    validator_error(E2),
                                    ?assertEqual(2, count()),
                                    put(validator_good, true),
                                    {ok, R} = openai_body:parse(B),
                                    ?assertMatch(
                                        {ok, #{values := [{_, Good}]}}, openai_response:parsed(R)
                                    ),
                                    ?assertEqual({ok, R}, openai_body:parse(B)),
                                    ?assertEqual(3, count()),
                                    ?assertEqual(chat(), json:decode(openai_response:body(R)))
                                after
                                    ok = openai_body:release(B)
                                end
                        end,
                        cleanup_context(C)
                    end)
                end,
                Bad
            )
        end,
        [normal, raw, body]
    ).

validator_error(E) ->
    ?assertMatch(#{kind := validator_failed}, E),
    ?assertEqual([kind, message], lists:sort(maps:keys(E))),
    ?assertEqual(nomatch, binary:match(term_to_binary(E), <<"private_callback_data">>)).

cleanup_context(C) ->
    Resources = parsing_resources(),
    Monitors = [{P, monitor(process, P)} || P <- Resources],
    ok = openai:close(C),
    lists:foreach(
        fun({P, M}) ->
            down(P, M)
        end,
        Monitors
    ),
    ?assertEqual([], parsing_resources()).

parsing_resources() ->
    [
        P
     || P <- processes(),
        lists:member(
            resource_module(P),
            [openai_body, openai_client, openai_http, gun, openai_connection_worker]
        )
    ].

resource_module(P) ->
    case proc_lib:initial_call(P) of
        {M, _, _} -> M;
        _ -> undefined
    end.

text_release_race(_) ->
    with(chat, [step(chat()), step(chat())], fun(C) ->
        Parent = self(),
        {Worker, WM} = spawn_monitor(fun() ->
            {B, P, BM} = opened_body(C, params(chat)),
            try
                Parent ! {text_ready, self(), B, P},
                receive
                    text -> ok
                end,
                Parent ! {text_result, self(), openai_body:text(B)},
                receive
                    finish -> ok
                end,
                down(P, BM)
            after
                ok = openai_body:release(B)
            end
        end),
        receive
            {text_ready, Worker, B, P} ->
                PM = monitor(process, P),
                ok = sys:suspend(P),
                {Releaser, RM} = spawn_monitor(fun() ->
                    receive
                        go -> ok
                    end,
                    Parent ! {released, self(), openai_body:release(B)}
                end),
                try
                    1 = erlang:trace(Worker, true, [send, {tracer, self()}]),
                    Worker ! text,
                    queued_call(Worker, P, read),
                    ?assertEqual([read], queued_actions(P)),
                    1 = erlang:trace(Releaser, true, [send, {tracer, self()}]),
                    Releaser ! go,
                    queued_call(Releaser, P, release),
                    ?assertEqual([read, release], queued_actions(P)),
                    ok = sys:resume(P),
                    receive
                        {text_result, Worker, Result} ->
                            ?assertMatch({error, #{kind := closed}}, Result)
                    after 3000 -> error(no_text_result)
                    end,
                    receive
                        {released, Releaser, Release} -> ?assertEqual(ok, Release)
                    after 3000 -> error(no_release_result)
                    end,
                    down(P, PM),
                    down(Releaser, RM),
                    Worker ! finish,
                    down(Worker, WM),
                    {ok, R} = call(chat, C, params(chat), #{}),
                    assert_result(R),
                    cleanup_context(C)
                after
                    _ =
                        try
                            sys:resume(P)
                        catch
                            exit:{noproc, _} -> ok
                        end,
                    Worker ! finish,
                    Releaser ! go,
                    _ = openai_body:release(B),
                    _ = exit(Worker, shutdown),
                    _ = exit(Releaser, shutdown)
                end
        after 3000 -> error(no_text_body)
        end
    end).

queued_call(Caller, Body, Action) ->
    receive
        {trace, Caller, send, {'$gen_call', _, {body, _, Action}}, Body} -> ok
    after 3000 -> error(no_queued_call)
    end.

queued_actions(P) ->
    {messages, Messages} = process_info(P, messages),
    [A || {'$gen_call', _, {body, _, A}} <- Messages].

schema() ->
    #{
        <<"type">> => <<"object">>,
        <<"properties">> => #{<<"ok">> => #{<<"type">> => <<"boolean">>}},
        <<"required">> => [<<"ok">>],
        <<"additionalProperties">> => false
    }.

descriptor() ->
    #{
        name => <<"flag">>,
        schema => schema(),
        parse => fun(B) ->
            put(validations, count() + 1),
            {ok, json:decode(B)}
        end
    }.

count() ->
    case get(validations) of
        undefined -> 0;
        N -> N
    end.

params(chat) ->
    #{model => <<"fixture">>, messages => [], response_format => {typed, descriptor()}};
params(responses) ->
    #{text_format => descriptor()}.

chat() ->
    #{
        <<"id">> => <<"chat_fixture">>,
        <<"object">> => <<"chat.completion">>,
        <<"created">> => 0,
        <<"model">> => <<"fixture">>,
        <<"choices">> => [
            #{
                <<"index">> => 0,
                <<"finish_reason">> => <<"stop">>,
                <<"message">> => #{
                    <<"role">> => <<"assistant">>, <<"content">> => <<"{\"ok\":true}">>
                }
            }
        ]
    }.

response() ->
    #{
        <<"id">> => <<"resp_fixture">>,
        <<"object">> => <<"response">>,
        <<"status">> => <<"completed">>,
        <<"output">> => [
            #{
                <<"type">> => <<"message">>,
                <<"role">> => <<"assistant">>,
                <<"content">> => [
                    #{
                        <<"type">> => <<"output_text">>,
                        <<"text">> => <<"{\"ok\":true}">>,
                        <<"annotations">> => []
                    }
                ]
            }
        ]
    }.

path(chat) ->
    <<"/v1/chat/completions">>;
path(responses) ->
    <<"/v1/responses">>.

cast(chat) ->
    parsed_chat_completion;
cast(responses) ->
    parsed_responses.

call(chat, C, P, O) ->
    openai_chat_completions:parse(C, P, O);
call(beta, C, P, O) ->
    openai_beta_chat_completions:parse(C, P, O);
call(responses, C, P, O) ->
    openai_responses:parse(C, P, O).

step(B) ->
    step(B, 200).

step(B, S) ->
    #{
        response => #{
            status => S,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_parse">>,
                <<"retry-after-ms">> => <<"1">>
            },
            body =>
                case is_map(B) of
                    true -> iolist_to_binary(json:encode(B));
                    false -> B
                end
        }
    }.

with(Kind, Steps, F) ->
    Fixture = openai_https_fixture:start(#{observer => self(), routes => #{path(Kind) => Steps}}),
    {ok, C} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        trust_env => false,
        max_retries => 0
    }),
    try
        _ = F(C),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(Fixture)
    end.

observed() ->
    receive
        {fixture_request, _, I} -> I
    after 3000 -> error(no_request)
    end.

parse(normal, R) ->
    {ok, R};
parse(_, B) ->
    openai_body:parse(B).

release(normal, _) ->
    ok;
release(_, B) ->
    openai_body:release(B).

assert_result(R) ->
    ?assertMatch(#{status := 200, request_id := <<"req_parse">>}, openai_response:metadata(R)),
    {ok, #{values := Vs}} = openai_response:parsed(R),
    ?assert(
        lists:any(
            fun({_, V}) ->
                V =:= #{<<"ok">> => true}
            end,
            Vs
        )
    ).

methods(_) ->
    lists:foreach(
        fun({Module, Kind, Modes}) ->
            lists:foreach(
                fun(Mode) ->
                    Data =
                        case Kind of
                            chat -> chat();
                            responses -> response()
                        end,
                    with(Kind, [step(Data)], fun(C) ->
                        put(validations, 0),
                        O =
                            case Mode of
                                normal -> #{};
                                _ -> #{response_mode => {Mode, cast(Kind)}}
                            end,
                        {ok, Container} = call(Module, C, params(Kind), O),
                        try
                            ?assertEqual(
                                case Mode of
                                    normal -> 1;
                                    _ -> 0
                                end,
                                count()
                            ),
                            {ok, R} = parse(Mode, Container),
                            assert_result(R),
                            ?assertEqual({ok, R}, parse(Mode, Container)),
                            ?assertEqual(1, count()),
                            case Mode of
                                normal -> ok;
                                _ -> ?assertMatch({ok, _}, openai_body:read(Container))
                            end,
                            I = observed(),
                            ?assertEqual(<<"POST">>, maps:get(method, I)),
                            ?assertEqual(
                                <<"Bearer fake">>,
                                maps:get(<<"authorization">>, maps:get(headers, I))
                            ),
                            ?assertEqual(
                                Kind =:= chat,
                                maps:is_key(<<"x-stainless-helper-method">>, maps:get(headers, I))
                            ),
                            ok = openai:close(C),
                            assert_result(R)
                        after
                            ok = release(Mode, Container)
                        end
                    end)
                end,
                Modes
            )
        end,
        [
            {chat, chat, [normal, raw, body]},
            {beta, chat, [normal, raw, body]},
            {responses, responses, [normal, raw]}
        ]
    ).

collisions(_) ->
    lists:foreach(
        fun(X) ->
            Ch = chat(),
            [Choice] = maps:get(<<"choices">>, Ch),
            M = maps:get(<<"message">>, Choice),
            Data = Ch#{
                <<"output_parsed">> => X,
                <<"choices">> => [Choice#{<<"message">> := M#{<<"parsed">> => X}}]
            },
            with(chat, [step(Data)], fun(C) ->
                {ok, R} = call(chat, C, params(chat), #{}),
                Map = openai_response:to_map(R),
                ?assertEqual(X, maps:get(<<"output_parsed">>, Map)),
                [PC] = maps:get(<<"choices">>, Map),
                ?assertEqual(X, maps:get(<<"parsed">>, maps:get(<<"message">>, PC))),
                assert_result(R),
                ?assertEqual(Data, json:decode(openai_response:body(R))),
                lists:foreach(
                    fun(Mode) ->
                        ?assertEqual(
                            X,
                            maps:get(
                                <<"output_parsed">>, openai_response:to_map(R, #{mode => Mode})
                            )
                        )
                    end,
                    [native, json]
                ),
                ?assertEqual(
                    X, maps:get(<<"output_parsed">>, json:decode(openai_response:to_json(R)))
                )
            end)
        end,
        [false, 0, <<>>, null, [], #{<<"source">> => <<"server">>}]
    ).

cache(_) ->
    with(chat, [step(chat())], fun(C) ->
        put(validations, 0),
        put(reject, true),
        D = (descriptor())#{
            parse := fun(B) ->
                put(validations, count() + 1),
                case get(reject) of
                    true -> {error, private_reason};
                    _ -> {ok, json:decode(B)}
                end
            end
        },
        P = (params(chat))#{response_format := {typed, D}},
        {ok, B} = call(chat, C, P, #{response_mode => {raw, parsed_chat_completion}}),
        try
            ?assertEqual(0, count()),
            ?assertMatch({ok, _}, openai_body:read(B)),
            ?assertMatch({error, #{kind := validator_failed}}, openai_body:parse(B)),
            ?assertMatch({error, #{kind := validator_failed}}, openai_body:parse(B)),
            put(reject, false),
            {ok, R} = openai_body:parse(B),
            ?assertEqual(3, count()),
            ok = openai_body:close(B),
            ok = openai:close(C),
            ?assertEqual({ok, R}, openai_body:parse(B)),
            ?assertEqual(3, count()),
            Meta = openai_body:metadata(B),
            ok = openai_body:release(B),
            ?assertMatch({error, #{kind := closed}}, openai_body:parse(B)),
            assert_result(R),
            ?assertEqual(Meta, openai_response:metadata(R))
        after
            ok = openai_body:release(B)
        end,
        %% A new independent client, not a reused closed handle.
        ok
    end).

errors(_) ->
    lists:foreach(
        fun({_Label, F}) ->
            with(chat, [step(chat()), step(chat())], fun(C) ->
                P = (params(chat))#{response_format := {typed, (descriptor())#{parse := F}}},
                {ok, B} = call(chat, C, P, #{response_mode => {raw, parsed_chat_completion}}),
                try
                    ?assertMatch({error, #{kind := validator_failed}}, openai_body:parse(B)),
                    ?assertMatch({ok, _}, openai_body:content(B))
                after
                    ok = openai_body:release(B)
                end,
                {ok, R} = call(chat, C, params(chat), #{}),
                assert_result(R)
            end)
        end,
        [
            {exception, fun(Bytes) ->
                case Bytes of
                    <<>> -> {error, empty};
                    _ -> error(private_payload)
                end
            end},
            {bad_return, fun(_) ->
                bad
            end},
            {non_json, fun(_) ->
                {ok, self()}
            end}
        ]
    ),
    lists:foreach(
        fun({Data, Status, Expected}) ->
            with(chat, [step(Data, Status)], fun(C) ->
                ?assertMatch({error, #{kind := Expected}}, call(chat, C, params(chat), #{}))
            end)
        end,
        [
            {<<"not JSON">>, 200, invalid_response},
            {#{<<"error">> => #{<<"code">> => [true]}}, 401, authentication_error}
        ]
    ),
    lists:foreach(
        fun({Finish, K}) ->
            Ch = chat(),
            [Choice] = maps:get(<<"choices">>, Ch),
            with(chat, [step(Ch#{<<"choices">> := [Choice#{<<"finish_reason">> := Finish}]})], fun(
                C
            ) ->
                {error, #{kind := K, completion := Completion}} = call(chat, C, params(chat), #{}),
                ?assertMatch(#{status := 200}, openai_response:metadata(Completion)),
                ?assert(is_map(openai_response:to_map(Completion)))
            end)
        end,
        [{<<"length">>, length_finish_reason}, {<<"content_filter">>, content_filter_finish_reason}]
    ).

precedence(_) ->
    with(chat, [step(chat())], fun(C) ->
        P = params(chat),
        Parent = self(),
        {ok, CC} = openai:with_options(C, #{
            api_key => fun() ->
                Parent ! unexpected_credential,
                <<"fake">>
            end
        }),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            call(
                chat,
                CC,
                P,
                #{
                    response_mode => {raw, parsed_chat_completion},
                    extra_headers => [{<<"x-test">>, <<"bad\nheader">>}]
                }
            )
        ),
        receive
            unexpected_credential -> error(callback_on_invalid_headers)
        after 0 -> ok
        end,
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            call(chat, C, P#{<<"model">> => <<"duplicate">>}, #{})
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            call(
                chat,
                C,
                P#{
                    tools => [
                        #{<<"type">> => <<"function">>, <<"function">> => #{<<"strict">> => false}}
                    ]
                },
                #{}
            )
        ),
        {ok, R} = call(chat, C, P, #{
            extra_headers => [
                {<<"x-stainless-helper-method">>, omit}, {<<"X-Extra">>, <<"value">>}
            ],
            extra_query => #{<<"q">> => <<"v">>},
            extra_body => #{<<"model">> => <<"wire-model">>, <<"response_format">> => null}
        }),
        assert_result(R),
        I = observed(),
        H = maps:get(headers, I),
        ?assertNot(maps:is_key(<<"x-stainless-helper-method">>, H)),
        Body = json:decode(maps:get(body, I)),
        ?assertEqual(<<"wire-model">>, maps:get(<<"model">>, Body)),
        ?assertEqual(null, maps:get(<<"response_format">>, Body))
    end).

selection(_) ->
    lists:foreach(
        fun({Phase, Parser, Expected}) ->
            D = response(),
            [M] = maps:get(<<"output">>, D),
            with(
                responses,
                [
                    step(D#{
                        <<"status">> := <<"incomplete">>, <<"output">> := [M#{<<"phase">> => Phase}]
                    })
                ],
                fun(C) ->
                    {ok, R} = call(
                        responses, C, (params(responses))#{output_parser => Parser}, #{}
                    ),
                    ?assertMatch({ok, #{values := [{_, Expected}]}}, openai_response:parsed(R))
                end
            )
        end,
        [
            {null, undefined, #{<<"ok">> => true}},
            {<<"final_answer">>, undefined, #{<<"ok">> => true}},
            {<<"commentary">>, undefined, null},
            {<<"future">>, undefined, null},
            {null, null, null}
        ]
    ),
    with(responses, [step(response())], fun(C) ->
        Reset = #{
            <<"type">> => <<"configuration_update">>,
            <<"text">> => #{<<"format">> => #{<<"type">> => <<"text">>}}
        },
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            call(responses, C, (params(responses))#{text => #{<<"format">> => null}}, #{})
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            call(
                responses,
                C,
                (params(responses))#{
                    input => [Reset],
                    output_parser => fun(B) ->
                        {ok, json:decode(B)}
                    end
                },
                #{}
            )
        ),
        {ok, R} = call(responses, C, params(responses), #{extra_body => #{<<"input">> => [Reset]}}),
        ?assertMatch({ok, #{values := [{_, null}]}}, openai_response:parsed(R))
    end).

tools(_) ->
    T = #{
        <<"type">> => <<"function">>,
        <<"name">> => <<"f">>,
        <<"parameters">> => schema(),
        <<"strict">> => true
    },
    lists:foreach(
        fun(Namespace) ->
            Call = #{
                <<"type">> => <<"function_call">>,
                <<"name">> => <<"f">>,
                <<"namespace">> => Namespace,
                <<"arguments">> => <<"{\"ok\":true}">>,
                <<"parsed_arguments">> => false
            },
            Ts =
                case Namespace of
                    <<"ns">> ->
                        [
                            #{
                                <<"type">> => <<"namespace">>,
                                <<"name">> => <<"ns">>,
                                <<"tools">> => [T]
                            }
                        ];
                    _ ->
                        [T]
                end,
            with(responses, [step((response())#{<<"output">> := [Call]})], fun(C) ->
                {ok, R} = call(responses, C, #{tools => Ts}, #{}),
                V =
                    case Namespace of
                        <<"other">> -> null;
                        _ -> #{<<"ok">> => true}
                    end,
                ?assertMatch({ok, #{values := [{_, V}]}}, openai_response:parsed(R)),
                [Saved] = maps:get(<<"output">>, openai_response:to_map(R)),
                ?assertEqual(false, maps:get(<<"parsed_arguments">>, Saved))
            end),
            Ref = #{<<"type">> => <<"function">>, <<"name">> => <<"f">>},
            Target =
                case Namespace of
                    <<"ns">> -> Ref#{<<"namespace">> => Namespace};
                    _ -> Ref
                end,
            Update = #{<<"type">> => <<"configuration_update">>},
            Clear = Update#{<<"tools">> => #{<<"replace">> => []}},
            Definition = Update#{
                <<"tools">> => #{<<"replace">> => [#{<<"definition">> => hd(Ts)}]}
            },
            {Clean, Extra} = openai_parsing:wire_history(#{input => [Definition]}, #{
                extra_body => #{<<"input">> => [Definition]}
            }),
            ?assertEqual(
                maps:get(input, Clean), maps:get(<<"input">>, maps:get(extra_body, Extra))
            ),
            ?assert(is_binary(iolist_to_binary(json:encode(maps:get(input, Clean))))),
            Add = Update#{<<"tools">> => #{<<"add">> => [#{<<"reference">> => Target}]}},
            lists:foreach(
                fun({History, Expected}) ->
                    with(responses, [step((response())#{<<"output">> := [Call]})], fun(C) ->
                        {ok, Parsed} = call(responses, C, #{tools => Ts, input => History}, #{}),
                        ?assertMatch(
                            {ok, #{values := [{_, Expected}]}}, openai_response:parsed(Parsed)
                        )
                    end)
                end,
                [
                    {[Clear], null},
                    {
                        [Clear, Add],
                        case Namespace of
                            <<"other">> -> null;
                            _ -> #{<<"ok">> => true}
                        end
                    }
                ]
            )
        end,
        [null, <<"f">>, <<"ns">>, <<"other">>]
    ).

values(_) ->
    lists:foreach(
        fun(V) ->
            with(responses, [step(response())], fun(C) ->
                D = (descriptor())#{
                    parse := fun(_) ->
                        {ok, V}
                    end
                },
                {ok, R} = call(responses, C, #{text_format => D}, #{}),
                ?assertMatch({ok, #{values := [{_, V}]}}, openai_response:parsed(R))
            end)
        end,
        [false, 0, 0.0, <<>>, [], #{}, null, #{<<"n">> => 2, <<"s">> => <<"true">>}]
    ).

lifecycle(_) ->
    with(chat, [step(chat()), step(chat())], fun(C) ->
        Owner = self(),
        Closer = spawn(fun() ->
            receive
                {body, B} ->
                    receive
                        validator -> ok
                    end,
                    ok = openai_body:close(B),
                    Owner ! closed
            end
        end),
        F = fun(Bytes) ->
            Closer ! validator,
            receive
                closed -> ok
            end,
            {ok, json:decode(Bytes)}
        end,
        {ok, B} = call(
            chat, C, (params(chat))#{response_format := {typed, (descriptor())#{parse := F}}}, #{
                response_mode => {raw, parsed_chat_completion}
            }
        ),
        try
            Closer ! {body, B},
            ?assertMatch({error, #{kind := closed}}, openai_body:parse(B)),
            {ok, R} = call(chat, C, params(chat), #{}),
            assert_result(R)
        after
            ok = openai_body:release(B)
        end
    end).

captures(Config) ->
    lists:foreach(
        fun({Name, Kind, Tool}) ->
            {ok, Bytes} = file:read_file(
                filename:join(proplists:get_value(data_dir, Config), Name)
            ),
            P =
                case Tool of
                    false ->
                        params(Kind);
                    true ->
                        #{
                            model => <<"fixture">>,
                            messages => [],
                            tools => [
                                case Kind of
                                    chat ->
                                        #{
                                            <<"type">> => <<"function">>,
                                            <<"function">> => #{
                                                <<"name">> => <<"capture_flag">>,
                                                <<"strict">> => true,
                                                <<"parameters">> => schema()
                                            }
                                        };
                                    responses ->
                                        #{
                                            <<"type">> => <<"function">>,
                                            <<"name">> => <<"capture_flag">>,
                                            <<"strict">> => true,
                                            <<"parameters">> => schema()
                                        }
                                end
                            ]
                        }
                end,
            P1 =
                case Kind of
                    responses -> maps:remove(messages, maps:remove(model, P));
                    _ -> P
                end,
            with(Kind, [step(Bytes)], fun(C) ->
                {ok, R} = call(Kind, C, P1, #{}),
                assert_result(R),
                ?assertEqual(Bytes, openai_response:body(R))
            end)
        end,
        [
            {"chat-text.json", chat, false},
            {"chat-tool.json", chat, true},
            {"responses-text.json", responses, false},
            {"responses-tool.json", responses, true}
        ]
    ).

retry(_) ->
    with(chat, [step(#{<<"error">> => #{<<"message">> => <<"retry">>}}, 500), step(chat())], fun(C) ->
        put(validations, 0),
        {ok, R} = call(chat, C, params(chat), #{max_retries => 1}),
        assert_result(R),
        ?assertEqual(1, count())
    end).

application_cleanup(_) ->
    with(chat, [step(chat())], fun(C) ->
        {ok, B} = call(chat, C, params(chat), #{response_mode => {raw, parsed_chat_completion}}),
        ok = application:stop(openai),
        ?assertMatch({error, #{kind := closed}}, openai_body:read(B)),
        ok = openai_body:release(B),
        {ok, _} = application:ensure_all_started(openai)
    end).

partial(_) ->
    with(chat, [step(chat()), step(chat())], fun(C) ->
        {ok, B} = call(chat, C, params(chat), #{response_mode => {body, parsed_chat_completion}}),
        try
            {ok, Reader} = openai_body:iter_bytes(B, #{chunk_size => 1}),
            {ok, _, _} = openai_body:next(Reader),
            ok = openai_body:close(B),
            ?assertMatch({error, #{kind := stream_consumed}}, openai_body:parse(B))
        after
            ok = openai_body:release(B)
        end,
        {ok, R} = call(chat, C, params(chat), #{}),
        assert_result(R)
    end).

%% Observe process creation, without inspecting an opaque Body representation.
opened_body(C, P) ->
    Parent = self(),
    {Tracer, TM} = spawn_monitor(fun Loop() ->
        receive
            {trace, Parent, spawn, Pid, _} ->
                Parent ! {body_spawn, Pid},
                Loop();
            stop ->
                ok;
            _ ->
                Loop()
        end
    end),
    1 = erlang:trace(self(), true, [procs, {tracer, Tracer}]),
    try
        {ok, B} = call(chat, C, P, #{response_mode => {raw, parsed_chat_completion}}),
        receive
            {body_spawn, Pid} -> {B, Pid, monitor(process, Pid)}
        after 3000 -> error(body_owner_not_observed)
        end
    after
        1 = erlang:trace(self(), false, [procs]),
        Tracer ! stop,
        down(Tracer, TM)
    end.

down(P, M) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 3000 -> error(cleanup_unconfirmed)
    end.

consumer_exception(_) ->
    with(chat, [step(chat()), step(chat())], fun(C) ->
        {B, P, M} = opened_body(C, params(chat)),
        try
            openai_body:with(B, fun(X) ->
                case openai_body:content(X) of
                    {ok, <<>>} -> ok;
                    _ -> error(controlled_consumer)
                end
            end)
        of
            _ -> error(expected_exception)
        catch
            error:controlled_consumer -> ok
        end,
        down(P, M),
        ?assertMatch({error, #{kind := closed}}, openai_body:parse(B)),
        {ok, R} = call(chat, C, params(chat), #{}),
        assert_result(R)
    end).

owner_death(_) ->
    with(chat, [step(chat()), step(chat())], fun(C) ->
        Parent = self(),
        {Worker, WM} = spawn_monitor(fun() ->
            {B, P, M} = opened_body(C, params(chat)),
            demonitor(M, [flush]),
            Parent ! {owned, B, P},
            receive
                finish -> ok
            end
        end),
        receive
            {owned, B, P} ->
                M = monitor(process, P),
                Worker ! finish,
                down(Worker, WM),
                down(P, M),
                ?assertMatch({error, #{kind := closed}}, openai_body:read(B))
        after 3000 -> error(owner_not_ready)
        end,
        {ok, R} = call(chat, C, params(chat), #{}),
        assert_result(R)
    end).

stream_flag(_) ->
    with(responses, [step(response()), step(<<"data: [DONE]\n\n">>)], fun(C) ->
        {ok, R} = call(responses, C, (params(responses))#{stream => true}, #{}),
        assert_result(R),
        ?assertEqual(true, maps:get(<<"stream">>, json:decode(maps:get(body, observed())))),
        ?assertMatch(
            {error, #{kind := invalid_response}},
            call(responses, C, (params(responses))#{stream => true}, #{})
        )
    end).

multiple_calls(_) ->
    Tool = fun(Name) ->
        #{
            <<"id">> => Name,
            <<"type">> => <<"function">>,
            <<"function">> => #{
                <<"name">> => Name,
                <<"arguments">> => <<"{\"ok\":true}">>,
                <<"parsed_arguments">> => false
            }
        }
    end,
    Custom = #{
        <<"id">> => <<"custom">>,
        <<"type">> => <<"custom">>,
        <<"custom">> => #{<<"name">> => <<"custom">>, <<"input">> => <<"inert">>}
    },
    Ch = chat(),
    [Choice] = maps:get(<<"choices">>, Ch),
    Msg = maps:get(<<"message">>, Choice),
    First = Choice#{
        <<"message">> := Msg#{
            <<"content">> := null, <<"tool_calls">> => [Tool(<<"a">>), Tool(<<"b">>), Custom]
        }
    },
    Data = Ch#{<<"choices">> := [First, Choice#{<<"index">> := 1}]},
    with(chat, [step(Data)], fun(C) ->
        put(validations, 0),
        D = descriptor(),
        Ts = [
            #{
                <<"type">> => <<"function">>,
                <<"function">> => #{
                    <<"name">> => N, <<"parameters">> => schema(), <<"strict">> => true
                },
                parse => maps:get(parse, D)
            }
         || N <- [<<"a">>, <<"b">>]
        ],
        {ok, R} = call(chat, C, (params(chat))#{tools => Ts}, #{}),
        {ok, #{values := Vs}} = openai_response:parsed(R),
        ?assertEqual(4, length(Vs)),
        ?assertEqual(3, count()),
        [Saved, _] = maps:get(<<"choices">>, openai_response:to_map(R)),
        [A, B, Custom] = maps:get(<<"tool_calls">>, maps:get(<<"message">>, Saved)),
        ?assertEqual(false, maps:get(<<"parsed_arguments">>, maps:get(<<"function">>, A))),
        ?assertEqual(false, maps:get(<<"parsed_arguments">>, maps:get(<<"function">>, B))),
        ?assertEqual(Data, json:decode(openai_response:body(R)))
    end).

closed_cache(_) ->
    with(chat, [step(chat()), step(chat())], fun(C) ->
        put(validations, 0),
        {ok, A} = call(chat, C, params(chat), #{response_mode => {raw, parsed_chat_completion}}),
        try
            {ok, B} = call(chat, C, params(chat), #{response_mode => {body, parsed_chat_completion}}),
            try
                {ok, _} = openai_body:read(B),
                ok = openai_body:close(B),
                ok = openai:close(C),
                ?assertEqual(0, count()),
                {ok, R1} = openai_body:parse(A),
                {ok, R2} = openai_body:parse(B),
                assert_result(R1),
                assert_result(R2),
                ?assertEqual(2, count()),
                ?assertEqual({ok, R1}, openai_body:parse(A)),
                ?assertEqual({ok, R2}, openai_body:parse(B))
            after
                ok = openai_body:release(B)
            end
        after
            ok = openai_body:release(A)
        end
    end).

reentrant(_) ->
    with(chat, [step(chat())], fun(C) ->
        F = fun(Bytes) ->
            ?assertMatch({error, #{kind := concurrent_read}}, openai_body:parse(get(parsing_body))),
            {ok, json:decode(Bytes)}
        end,
        {ok, B} = call(
            chat, C, (params(chat))#{response_format := {typed, (descriptor())#{parse := F}}}, #{
                response_mode => {raw, parsed_chat_completion}
            }
        ),
        try
            put(parsing_body, B),
            {ok, R} = openai_body:parse(B),
            assert_result(R)
        after
            erase(parsing_body),
            ok = openai_body:release(B)
        end
    end).

method_errors(_) ->
    lists:foreach(
        fun({Module, Kind, Modes}) ->
            lists:foreach(
                fun(Mode) ->
                    with(
                        Kind,
                        [step(#{<<"error">> => #{<<"message">> => <<"unauthorized">>}}, 401)],
                        fun(C) ->
                            put(validations, 0),
                            O =
                                case Mode of
                                    normal -> #{};
                                    _ -> #{response_mode => {Mode, cast(Kind)}}
                                end,
                            ?assertMatch(
                                {error, #{
                                    kind := authentication_error, status := 401, raw_body := _
                                }},
                                call(Module, C, params(Kind), O)
                            ),
                            ?assertEqual(0, count())
                        end
                    )
                end,
                Modes
            )
        end,
        [
            {chat, chat, [normal, raw, body]},
            {beta, chat, [normal, raw, body]},
            {responses, responses, [normal, raw]}
        ]
    ).

header_modes(_) ->
    lists:foreach(
        fun({Mode, Header, Expected}) ->
            with(chat, [step(chat())], fun(C) ->
                put(validations, 0),
                O = #{
                    response_mode => Mode,
                    extra_headers => [{<<"X-Stainless-Raw-Response">>, Header}]
                },
                {ok, B} = call(chat, C, params(chat), O),
                try
                    ?assertEqual(0, count()),
                    {ok, R} = openai_body:parse(B),
                    assert_result(R),
                    ?assertEqual({ok, R}, openai_body:parse(B)),
                    ?assertEqual(1, count()),
                    ?assertEqual(
                        Expected,
                        maps:get(<<"x-stainless-raw-response">>, maps:get(headers, observed()))
                    )
                after
                    ok = openai_body:release(B)
                end
            end)
        end,
        [
            {parsed_chat_completion, <<"true">>, <<"true">>},
            {{raw, parsed_chat_completion}, <<"false">>, <<"true">>},
            {{body, parsed_chat_completion}, <<"false">>, <<"stream">>}
        ]
    ).

refusal(_) ->
    Ch = chat(),
    [Choice] = maps:get(<<"choices">>, Ch),
    Msg = maps:get(<<"message">>, Choice),
    with(
        chat,
        [step(Ch#{<<"choices">> := [Choice#{<<"message">> := Msg#{<<"refusal">> => <<"no">>}}]})],
        fun(C) ->
            put(validations, 0),
            {ok, R} = call(chat, C, params(chat), #{}),
            ?assertEqual(0, count()),
            ?assertMatch({ok, #{values := [{_, null}]}}, openai_response:parsed(R))
        end
    ).
