%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_body_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([
    all/0,
    suite/0,
    init_per_testcase/2,
    end_per_testcase/2,
    cache/1,
    iteration/1,
    resources/1,
    sse/1,
    limits/1,
    lifecycle/1,
    codecs/1,
    large_errors/1,
    controlled_close/1,
    split_sse/1,
    interruption/1,
    files/1,
    method_errors/1,
    incremental_text/1,
    header_markers/1,
    timeouts/1,
    retry/1,
    captures/1,
    cached_sse/1,
    limit_boundaries/1,
    callback_exception/1,
    compressed_sse_close/1,
    release_cursor_race/1,
    encoding_edges/1,
    cached_errors/1,
    redirect_retry_precedence/1,
    reader_generations/1,
    short_text_chunks/1,
    non_json_fallback/1,
    cursor_truthiness/1
]).

suite() ->
    [{timetrap, {seconds, 45}}].

all() ->
    [
        cache,
        iteration,
        resources,
        sse,
        limits,
        lifecycle,
        codecs,
        large_errors,
        controlled_close,
        split_sse,
        interruption,
        files,
        method_errors,
        incremental_text,
        header_markers,
        timeouts,
        retry,
        captures,
        cached_sse,
        limit_boundaries,
        callback_exception,
        compressed_sse_close,
        release_cursor_race,
        encoding_edges,
        cached_errors,
        redirect_retry_precedence,
        reader_generations,
        short_text_chunks,
        non_json_fallback,
        cursor_truthiness
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

step(Bytes) ->
    #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_body">>
            },
            body => Bytes
        }
    }.

with_routes(Routes, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    {ok, C} = openai:new(#{
        api_key => <<"fake-body">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        trust_env => false,
        max_retries => 0
    }),
    try
        Fun(C),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

body_get(C) ->
    openai:get(C, <<"/body">>, #{response_mode => {body, json}, security => #{bearer_auth => true}}).

cache(_) ->
    Bytes = <<"{\"ok\":true}">>,
    with_routes(#{<<"/v1/body">> => [step(Bytes)]}, fun(C) ->
        {ok, B} = body_get(C),
        ?assertEqual(
            {error, #{kind => response_not_read, message => <<"HTTP body operation failed">>}},
            openai_body:content(B)
        ),
        ?assertEqual({ok, Bytes}, openai_body:read(B)),
        ?assertEqual({ok, #{<<"ok">> => true}}, openai_body:parse(B)),
        ok = openai_body:close(B),
        ok = openai:close(C),
        ?assertEqual({ok, Bytes}, openai_body:read(B)),
        ?assertEqual({ok, Bytes}, openai_body:text(B)),
        ?assertEqual({ok, #{<<"ok">> => true}}, openai_body:json(B)),
        {ok, R} = openai_body:iter_bytes(B, #{chunk_size => 2}),
        ?assertEqual(Bytes, collect(R)),
        ok = openai_body:release(B),
        ?assertMatch({error, #{kind := closed}}, openai_body:read(B))
    end).

collect(R) ->
    case openai_body:next(R) of
        {ok, X, N} -> <<X/binary, (collect(N))/binary>>;
        eos -> <<>>
    end.

iteration(_) ->
    lists:foreach(
        fun(Kind) ->
            with_routes(#{<<"/v1/body">> => [step(<<"one\r\ntwo\n", 16#96ea/utf8>>)]}, fun(C) ->
                {ok, B} = body_get(C),
                {ok, R} =
                    case Kind of
                        bytes -> openai_body:iter_bytes(B, #{chunk_size => 1});
                        text -> openai_body:iter_text(B, #{chunk_size => 1});
                        lines -> openai_body:iter_lines(B)
                    end,
                {ok, _, R1} = openai_body:next(R),
                ?assertMatch({error, #{kind := stream_consumed}}, openai_body:read(B)),
                _ = collect(R1),
                ok = openai_body:release(B)
            end)
        end,
        [bytes, text, lines]
    ).

resources(_) ->
    Chat =
        <<"{\"id\":\"c\",\"object\":\"chat.completion\",\"choices\":[],\"created\":0,\"model\":\"x\"}">>,
    Response = <<"{\"id\":\"r\",\"object\":\"response\",\"output\":[]}">>,
    Page = <<"{\"data\":[],\"has_more\":false}">>,
    with_routes(
        #{
            <<"/v1/chat/completions">> => [step(Chat), step(Page)],
            <<"/v1/chat/completions/c">> => [
                step(Chat),
                step(Chat),
                step(<<"{\"id\":\"c\",\"object\":\"chat.completion.deleted\",\"deleted\":true}">>)
            ],
            <<"/v1/chat/completions/c/messages">> => [step(Page)],
            <<"/v1/responses">> => [step(Response)],
            <<"/v1/responses/r">> => [step(Response), step(<<"not json">>)],
            <<"/v1/responses/r/cancel">> => [step(Response)],
            <<"/v1/responses/compact">> => [
                step(<<"{\"id\":\"x\",\"object\":\"response.compaction\",\"output\":[]}">>)
            ],
            <<"/v1/responses/r/input_items">> => [step(Page)],
            <<"/v1/responses/input_tokens">> => [
                step(<<"{\"object\":\"response.input_tokens\",\"input_tokens\":3}">>)
            ]
        },
        fun(C) ->
            Calls = resource_calls(C),
            lists:foreach(
                fun(Fun) ->
                    {ok, B} = Fun(),
                    receive
                        {fixture_request, _, Info} ->
                            ?assertEqual(<<"limit=1">>, maps:get(query, Info)),
                            ?assertEqual(
                                <<"stream">>,
                                maps:get(<<"x-stainless-raw-response">>, maps:get(headers, Info))
                            ),
                            ?assertEqual(
                                <<"override">>, maps:get(<<"x-body">>, maps:get(headers, Info))
                            ),
                            case maps:get(method, Info) of
                                <<"GET">> ->
                                    %% Actual pinned transport drops GET bodies.
                                    ?assertEqual(<<>>, maps:get(body, Info)),
                                    ?assertEqual(
                                        false,
                                        maps:is_key(<<"content-type">>, maps:get(headers, Info))
                                    );
                                _ ->
                                    ?assertEqual(
                                        true,
                                        maps:get(<<"trace">>, json:decode(maps:get(body, Info)))
                                    )
                            end
                    after 3000 -> error(no_outbound)
                    end,
                    {ok, V} = openai_body:parse(B),
                    ?assertEqual({ok, V}, openai_body:parse(B)),
                    ok = openai_body:release(B)
                end,
                Calls
            )
        end
    ).

resource_calls(C) ->
    O = fun(M) ->
        #{
            response_mode => {body, M},
            extra_headers => [{<<"x-body">>, <<"override">>}],
            extra_query => #{<<"limit">> => 1},
            extra_body => #{<<"trace">> => true}
        }
    end,
    Calls = [
        fun() ->
            openai_chat_completions:create(
                C, #{model => <<"x">>, messages => []}, O(chat_completion)
            )
        end,
        fun() ->
            openai_chat_completions:list(C, #{}, O(page))
        end,
        fun() ->
            openai_chat_completions:retrieve(C, <<"c">>, O(chat_completion))
        end,
        fun() ->
            openai_chat_completions:update(
                C, <<"c">>, #{metadata => #{}}, O(chat_completion)
            )
        end,
        fun() ->
            openai_chat_completions:delete(C, <<"c">>, O(chat_completion_deleted))
        end,
        fun() ->
            openai_chat_completions_messages:list(C, <<"c">>, #{}, O(page))
        end,
        fun() ->
            openai_responses:create(C, #{}, O(responses))
        end,
        fun() ->
            openai_responses:retrieve(C, <<"r">>, #{}, O(responses))
        end,
        fun() ->
            openai_responses:delete(C, <<"r">>, O(none))
        end,
        fun() ->
            openai_responses:cancel(C, <<"r">>, O(responses))
        end,
        fun() ->
            openai_responses:compact(C, #{model => <<"x">>}, O(compaction))
        end,
        fun() ->
            openai_responses_input_items:list(C, <<"r">>, #{}, O(page))
        end,
        fun() ->
            openai_responses_input_tokens:count(C, #{}, O(input_token_count))
        end
    ],
    Calls.

sse(_) ->
    Bytes = <<"data: {\"type\":\"one\"}\n\ndata: {\"type\":\"two\"}\n\ndata: [DONE]\n\n">>,
    with_routes(#{<<"/v1/responses">> => [step(Bytes)]}, fun(C) ->
        {ok, B} = openai_responses:create(C, #{stream => true}, #{
            response_mode => {body, responses}
        }),
        {ok, S} = openai_body:parse(B),
        ?assertEqual({ok, S}, openai_body:parse(B)),
        ?assertEqual({ok, #{<<"type">> => <<"one">>}}, openai_stream:next(S)),
        ok = openai_body:close(B),
        ?assertEqual({ok, #{<<"type">> => <<"two">>}}, openai_stream:next(S)),
        ok = openai_stream:close(S),
        ?assertMatch({error, #{kind := closed}}, openai_stream:next(S)),
        ?assertEqual({ok, S}, openai_body:parse(B)),
        ok = openai_body:release(B)
    end).

limits(_) ->
    with_routes(#{<<"/v1/body">> => [step(<<"123">>), step(<<"{}">>)]}, fun(C) ->
        {ok, B} = openai:get(C, <<"/body">>, #{
            response_mode => {body, json}, body_limits => #{decoded_bytes => 0}
        }),
        ?assertMatch({error, #{kind := body_too_large}}, openai_body:read(B)),
        ok = openai_body:release(B),
        {ok, Neighbor} = body_get(C),
        ?assertEqual({ok, #{}}, openai_body:parse(Neighbor)),
        ok = openai_body:release(Neighbor)
    end).

lifecycle(_) ->
    Invalid = binary_to_term(
        term_to_binary(#{'$openai_body' => true, pid => invalid, ref => make_ref()}), [safe]
    ),
    ?assertMatch({error, #{kind := invalid_argument}}, openai_body:release(Invalid)),
    with_routes(#{<<"/v1/body">> => [step(<<"{}">>)]}, fun(C) ->
        {ok, B} = body_get(C),
        P = maps:get(pid, inspect_body(B)),
        M = monitor(process, P),
        ?assertException(
            error,
            consumer,
            openai_body:with(B, fun(Value) ->
                case openai_body:is_closed(Value) of
                    false -> error(consumer);
                    _ -> ok
                end
            end)
        ),
        receive
            {'DOWN', M, process, P, normal} -> ok
        after 3000 -> error(cache_owner_alive)
        end
    end).

codecs(_) ->
    Plain = <<"{\"text\":\"", 16#96ea/utf8, "\"}">>,
    lists:foreach(
        fun({Encoding, Pack}) ->
            Packed = Pack(Plain),
            Step = #{
                response => #{
                    status => 200,
                    body => Packed,
                    headers => #{
                        <<"content-type">> => <<"application/json">>,
                        <<"content-encoding">> => Encoding
                    }
                }
            },
            with_routes(#{<<"/v1/body">> => [Step, Step]}, fun(C) ->
                {ok, B} = body_get(C),
                ?assertEqual({ok, Plain}, openai_body:read(B)),
                ?assertEqual({ok, #{<<"text">> => <<16#96ea/utf8>>}}, openai_body:parse(B)),
                ?assertEqual(
                    Encoding,
                    proplists:get_value(
                        <<"content-encoding">>, maps:get(headers, openai_body:metadata(B))
                    )
                ),
                {ok, Raw} = openai_body:iter_raw(B),
                ?assertMatch({error, #{kind := stream_consumed}}, openai_body:next(Raw)),
                {ok, Binary} = openai_body:parse(B, binary),
                ?assertEqual(Packed, openai_response:body(Binary)),
                ok = openai_body:release(B),
                {ok, B2} = body_get(C),
                {ok, R2} = openai_body:iter_bytes(B2, #{chunk_size => 1}),
                ?assertEqual(Plain, collect(R2)),
                ok = openai_body:release(B2)
            end)
        end,
        [
            {<<"gzip">>, fun zlib:gzip/1},
            {<<"deflate">>, fun zlib:compress/1},
            {<<"unknown">>, fun(X) ->
                X
            end}
        ]
    ),
    Encoded =
        <<255, 254,
            (unicode:characters_to_binary(<<"{\"ok\":true}">>, utf8, {utf16, little}))/binary>>,
    with_routes(#{<<"/v1/body">> => [step(Encoded)]}, fun(C) ->
        {ok, B} = body_get(C),
        ?assertEqual({ok, #{<<"ok">> => true}}, openai_body:json(B)),
        ?assertEqual({ok, #{<<"ok">> => true}}, openai_body:parse(B)),
        ok = openai_body:release(B)
    end).

large_errors(_) ->
    Large = binary:copy(<<"x">>, 2097153),
    Body = iolist_to_binary(json:encode(#{<<"error">> => #{<<"message">> => Large}})),
    Error = #{
        response => #{
            status => 400,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"content-encoding">> => <<"gzip">>
            },
            body => zlib:gzip(Body)
        }
    },
    with_routes(
        #{
            <<"/v1/body">> => [
                step(iolist_to_binary(json:encode(#{<<"large">> => Large}))), Error, Error
            ]
        },
        fun(C) ->
            {ok, B} = body_get(C),
            ?assertMatch({ok, _}, openai_body:parse(B)),
            ok = openai_body:release(B),
            {error, E} = body_get(C),
            ?assertEqual(bad_request, maps:get(kind, E)),
            ?assertEqual(Large, maps:get(<<"message">>, maps:get(body, E))),
            ?assertEqual(zlib:gzip(Body), maps:get(raw_body, E)),
            ?assertNotEqual(Large, maps:get(message, E)),
            ?assertMatch(
                {error, #{kind := body_too_large}},
                openai:get(C, <<"/body">>, #{
                    response_mode => {body, json},
                    body_limits => #{decoded_bytes => 1},
                    max_retries => 2
                })
            )
        end
    ).

controlled(Fun) ->
    F = openai_https_fixture:start(#{observer => self()}),
    {ok, C} = openai:new(#{
        api_key => <<"fake-body">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        trust_env => false,
        max_retries => 0
    }),
    try
        Fun(C)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

stream_handler() ->
    receive
        {fixture_stream, Pid} -> Pid
    after 3000 -> error(no_fixture_stream)
    end.

%% Internal monitoring only: never expose handle layout in examples/API.
-spec inspect_body(openai_body:body()) -> map().
inspect_body(B) ->
    binary_to_term(term_to_binary(B), [safe]).

-spec body_monitors(openai_body:body()) -> {pid(), reference()}.
body_monitors(B) ->
    S = sys:get_state(maps:get(pid, inspect_body(B))),
    Driver = maps:get(driver, S),
    {Driver, monitor(process, Driver)}.

down({Pid, M}) ->
    receive
        {'DOWN', M, process, Pid, normal} -> ok
    after 3000 -> error(resource_not_down)
    end.

reader_generations(_) ->
    controlled(fun(C) ->
        {ok, B} = openai:get(C, <<"/chunks">>, #{response_mode => {body, binary}}),
        try
            Handler = stream_handler(),
            Handler ! {chunk, <<"abcdef">>},
            {ok, R0} = openai_body:iter_bytes(B, #{chunk_size => 2}),
            {ok, <<"ab">>, R1} = openai_body:next(R0),
            Driver = body_monitors(B),
            ok = openai_body:close(B),
            down(Driver),
            {ok, <<"cd">>, R2} = openai_body:next(R1),
            ?assertMatch({error, #{kind := stream_consumed}}, openai_body:next(R1)),
            {ok, <<"ef">>, R3} = openai_body:next(R2),
            ?assertMatch({error, #{kind := closed}}, openai_body:next(R3)),
            ?assertMatch({error, #{kind := stream_consumed}}, openai_body:read(B))
        after
            ok = openai_body:release(B)
        end,
        ?assertMatch({ok, _}, openai:get(C, <<"/ok">>, #{response_mode => text}))
    end).

controlled_close(_) ->
    controlled(fun(C) ->
        Parent = self(),
        {Owner, OM} = spawn_monitor(fun() ->
            {ok, B} = openai:get(C, <<"/chunks">>, #{response_mode => {body, binary}}),
            Parent ! {body_ready, B},
            Parent ! {read_result, openai_body:read(B)},
            receive
                finish -> ok
            end
        end),
        B =
            receive
                {body_ready, Value} -> Value
            after 3000 -> error(no_body)
            end,
        _ = stream_handler(),
        await_read(B, erlang:monotonic_time(millisecond) + 1000),
        Driver = body_monitors(B),
        ok = openai_body:close(B),
        down(Driver),
        receive
            {read_result, Result} -> ?assertMatch({error, #{kind := closed}}, Result)
        after 3000 -> error(read_stuck)
        end,
        ok = openai_body:release(B),
        Owner ! finish,
        receive
            {'DOWN', OM, process, Owner, normal} -> ok
        after 3000 -> error(owner_stuck)
        end,
        ?assertMatch({ok, _}, openai:get(C, <<"/ok">>, #{response_mode => text}))
    end).

split_sse(_) ->
    controlled(fun(C) ->
        {ok, B} = openai:get(C, <<"/sse">>, #{stream => true, response_mode => {body, responses}}),
        Handler = stream_handler(),
        Handler ! {chunk, <<"data: {\"type\":\"one\"}\n\n">>},
        {ok, S} = openai_body:parse(B),
        ?assertMatch({ok, _}, openai_stream:next(S)),
        Driver = body_monitors(B),
        ok = openai_body:close(B),
        down(Driver),
        ?assertMatch({error, _}, openai_stream:next(S)),
        ?assertEqual({ok, S}, openai_body:parse(B)),
        ok = openai_stream:close(S),
        ?assertMatch({error, #{kind := closed}}, openai_stream:next(S)),
        ok = openai_body:release(B)
    end).

interruption(_) ->
    lists:foreach(
        fun(How) ->
            controlled(fun(C) ->
                Parent = self(),
                {Owner, OM} = spawn_monitor(fun() ->
                    {ok, B} = openai:get(C, <<"/chunks">>, #{
                        response_mode => {body, binary},
                        timeout => null,
                        total_timeout_ms => null
                    }),
                    Parent ! {body_ready, B},
                    receive
                        stop -> ok
                    end
                end),
                B =
                    receive
                        {body_ready, Value} -> Value
                    after 3000 -> error(no_body)
                    end,
                _ = stream_handler(),
                Driver = body_monitors(B),
                BP = maps:get(pid, inspect_body(B)),
                BM = monitor(process, BP),
                case How of
                    owner ->
                        Owner ! stop;
                    client ->
                        {ok, CP, _, _} = openai_client:http_target(C),
                        CM = monitor(process, CP),
                        case openai:close(C) of
                            ok ->
                                ok;
                            {error, #{
                                kind := timeout, phase := termination, close_state := closing
                            }} ->
                                ok
                        end,
                        receive
                            {'DOWN', CM, process, CP, _} -> ok
                        after 3000 -> error(client_cleanup_unconfirmed)
                        end,
                        ?assertMatch({error, _}, openai_body:read(B)),
                        ok = openai_body:release(B),
                        Owner ! stop;
                    application ->
                        ok = application:stop(openai),
                        Owner ! stop
                end,
                down(Driver),
                receive
                    {'DOWN', BM, process, BP, normal} -> ok
                after 3000 -> error(cache_alive)
                end,
                receive
                    {'DOWN', OM, process, Owner, normal} -> ok
                after 3000 -> error(owner_alive)
                end
            end),
            {ok, _} = application:ensure_all_started(openai)
        end,
        [owner, client, application]
    ).

method_errors(_) ->
    Error = #{
        response => #{
            status => 400,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => <<"{\"error\":{\"message\":\"controlled\"}}">>
        }
    },
    Routes = maps:from_list([
        {Path, lists:duplicate(Count, Error)}
     || {Path, Count} <- [
            {<<"/v1/chat/completions">>, 2},
            {<<"/v1/chat/completions/c">>, 3},
            {<<"/v1/chat/completions/c/messages">>, 1},
            {<<"/v1/responses">>, 1},
            {<<"/v1/responses/r">>, 2},
            {<<"/v1/responses/r/cancel">>, 1},
            {<<"/v1/responses/compact">>, 1},
            {<<"/v1/responses/r/input_items">>, 1},
            {<<"/v1/responses/input_tokens">>, 1}
        ]
    ]),
    with_routes(Routes, fun(C) ->
        lists:foreach(
            fun(Call) ->
                ?assertMatch({error, #{kind := bad_request, raw_body := _}}, Call())
            end,
            resource_calls(C)
        )
    end).

short_text_chunks(_) ->
    lists:foreach(
        fun(Kind) ->
            controlled(fun(C) ->
                {ok, B} = openai:get(C, <<"/chunks">>, #{
                    response_mode => {body, text},
                    timeout => #{connect => 5000, read => 1000, write => null, pool => null}
                }),
                Driver = body_monitors(B),
                Owner = maps:get(pid, inspect_body(B)),
                Monitor = monitor(process, Owner),
                try
                    Handler = stream_handler(),
                    Handler !
                        {chunk,
                            case Kind of
                                text -> <<"a">>;
                                lines -> <<"a\n">>
                            end},
                    {ok, Reader} =
                        case Kind of
                            text -> openai_body:iter_text(B);
                            lines -> openai_body:iter_lines(B)
                        end,
                    ?assertMatch({ok, <<"a">>, _}, openai_body:next(Reader)),
                    %% No EOF or subsequent chunk: the handler is still awaiting input.
                    Barrier = make_ref(),
                    Handler ! {barrier, Barrier, self()},
                    receive
                        {fixture_waiting, Handler, Barrier} -> ok
                    after 1000 -> error(fixture_not_open)
                    end,
                    ok = openai_body:close(B),
                    down(Driver)
                after
                    ok = openai_body:release(B)
                end,
                down({Owner, Monitor}),
                ?assertMatch({ok, _}, openai:get(C, <<"/ok">>, #{response_mode => text}))
            end)
        end,
        [text, lines]
    ).

non_json_fallback(_) ->
    Bytes = <<255, 254, "h", 0, "e", 0, "l", 0, "l", 0, "o", 0>>,
    Fallback = #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"text/plain;charset=utf-16">>},
            body => Bytes
        }
    },
    with_routes(
        #{
            <<"/v1/body">> => [Fallback],
            <<"/v1/responses/r">> => [Fallback],
            <<"/v1/chat/completions/c">> => [Fallback],
            <<"/v1/neighbor">> => [step(<<"{}">>)]
        },
        fun(C) ->
            lists:foreach(
                fun(Mode) ->
                    {ok, B} =
                        case Mode of
                            json ->
                                body_get(C);
                            responses ->
                                openai_responses:retrieve(C, <<"r">>, #{}, #{
                                    response_mode => {body, responses}
                                });
                            chat_completion ->
                                openai_chat_completions:retrieve(C, <<"c">>, #{
                                    response_mode => {body, chat_completion}
                                })
                        end,
                    Driver = body_monitors(B),
                    Owner = maps:get(pid, inspect_body(B)),
                    Monitor = monitor(process, Owner),
                    try
                        ?assertEqual({ok, <<"hello">>}, openai_body:text(B)),
                        ?assertEqual({ok, <<"hello">>}, openai_body:parse(B)),
                        ?assertEqual({ok, <<"hello">>}, openai_body:parse(B)),
                        ok = openai_body:close(B),
                        down(Driver),
                        ?assertEqual({ok, <<"hello">>}, openai_body:parse(B)),
                        ?assertEqual({ok, Bytes}, openai_body:read(B))
                    after
                        ok = openai_body:release(B)
                    end,
                    down({Owner, Monitor})
                end,
                [json, responses, chat_completion]
            ),
            ?assertEqual({ok, #{}}, openai:get(C, <<"/neighbor">>, #{response_mode => json}))
        end
    ).

incremental_text(_) ->
    Cases = [
        {<<"utf-8">>, <<"a", 16#96ea/utf8, 255, "z">>},
        {<<"ascii">>, <<"a", 255, "z">>},
        {<<"latin-1">>, <<"a", 255, "z">>},
        {<<"utf-8-sig">>, <<239, 187, 191, "a", 16#96ea/utf8>>},
        {<<"utf-16">>, <<255, 254, 65, 0, 0, 216, 0, 220>>},
        {<<"utf-32">>, <<255, 254, 0, 0, 65, 0, 0, 0>>}
    ],
    lists:foreach(
        fun({Name, Bytes}) ->
            H = [{<<"content-type">>, <<"text/plain;charset=", Name/binary>>}],
            {ok, Expected} = openai_text:decode(Bytes, H),
            {Parts, State} = lists:mapfoldl(
                fun(Byte, Acc) ->
                    {ok, Chunk, New} = openai_text:feed(<<Byte>>, false, Acc),
                    {Chunk, New}
                end,
                openai_text:incremental(H),
                binary_to_list(Bytes)
            ),
            {ok, Last, _} = openai_text:feed(<<>>, true, State),
            ?assertEqual(Expected, iolist_to_binary([Parts, Last]))
        end,
        Cases
    ).

header_markers(_) ->
    lists:foreach(
        fun(Marker) ->
            with_routes(#{<<"/v1/body">> => [step(<<"{}">>)]}, fun(C) ->
                {ok, Value} = openai:get(C, <<"/body">>, #{
                    response_mode => {body, json},
                    headers => [
                        {<<"X-Stainless-Raw-Response">>, <<"old">>},
                        {<<"x-stainless-raw-response">>, Marker}
                    ]
                }),
                case Marker of
                    <<"true">> ->
                        ?assertEqual({ok, #{}}, openai_response:parse(Value));
                    <<>> ->
                        ?assertEqual(#{}, Value);
                    _ ->
                        ?assertEqual({ok, <<"{}">>}, openai_body:content(Value)),
                        ok = openai_body:release(Value)
                end
            end)
        end,
        [<<"true">>, <<"false">>, <<"lazy">>, <<>>]
    ).

timeouts(_) ->
    controlled(fun(C) ->
        Budget = 60000,
        {ok, B} = openai:get(C, <<"/chunks">>, #{
            response_mode => {body, binary},
            timeout => #{connect => null, read => Budget, write => null, pool => null}
        }),
        ?assertMatch(#{status := 200}, openai_body:metadata(B)),
        Handler = stream_handler(),
        Barrier = make_ref(),
        Handler ! {barrier, Barrier, self()},
        receive
            {fixture_waiting, Handler, Barrier} -> ok
        after 2000 -> error(no_header_barrier)
        end,
        {Driver, _} = DriverMonitor = body_monitors(B),
        Owner = maps:get(pid, inspect_body(B)),
        OwnerMonitor = monitor(process, Owner),
        Parent = self(),
        Pattern = {openai_http, phase, 3},
        {match_spec, Previous} = erlang:trace_info(Pattern, match_spec),
        %% Trace only arity and the routing identifiers, never request/auth state.
        1 = erlang:trace_pattern(
            Pattern,
            [
                {[read, '_', '$1'], [], [
                    {message,
                        {{
                            {map_get, connection, {map_get, lease, '$1'}},
                            {map_get, worker, {map_get, lease, '$1'}},
                            {map_get, stream, '$1'}
                        }}}
                ]}
            ],
            [local]
        ),
        {Controller, ControllerMonitor} = spawn_monitor(fun() ->
            expire_body_read(Parent, Driver, Budget)
        end),
        try
            1 = erlang:trace(Driver, true, [call, arity, {tracer, Controller}]),
            ?assertMatch({error, #{kind := timeout, phase := read}}, openai_body:read(B)),
            receive
                {body_read_expired, Controller} -> ok
            after 3000 -> error(no_controlled_read_timeout)
            end,
            down(DriverMonitor),
            down({Controller, ControllerMonitor})
        after
            _ =
                try
                    erlang:trace(Driver, false, [call])
                catch
                    error:badarg -> ok
                end,
            1 = erlang:trace_pattern(Pattern, Previous, [local]),
            _ = exit(Controller, kill),
            ok = openai_body:release(B)
        end,
        down({Owner, OwnerMonitor}),
        ?assertMatch({ok, _}, openai:get(C, <<"/ok">>, #{response_mode => text}))
    end).

expire_body_read(Parent, Driver, Budget) ->
    receive
        {trace, Driver, call, {openai_http, phase, 3}, {Gun, Worker, Stream}} ->
            Monitors = [{P, monitor(process, P)} || P <- [Gun, Worker]],
            %% Existing progress events carry their timestamp. Expire only the
            %% read phase entered after header delivery, without a wall-clock race.
            Driver !
                {http_phase, Gun, Stream, read, progress,
                    erlang:monotonic_time(millisecond) - Budget},
            lists:foreach(
                fun({Pid, Monitor}) ->
                    receive
                        {'DOWN', Monitor, process, Pid, _} -> ok
                    after 3000 -> error(body_transport_not_down)
                    end
                end,
                Monitors
            ),
            Parent ! {body_read_expired, self()}
    after 3000 -> error(no_body_read_phase)
    end.

cursor_truthiness(_) ->
    lists:foreach(
        fun(Value) ->
            Event = #{<<"error">> => Value},
            Bytes =
                <<"data: ", (iolist_to_binary(json:encode(Event)))/binary, "\n\ndata: [DONE]\n\n">>,
            with_routes(#{<<"/v1/responses">> => [step(Bytes)]}, fun(C) ->
                {ok, B} = openai_responses:create(C, #{stream => true}, #{
                    response_mode => {body, responses}
                }),
                try
                    {ok, S} = openai_body:parse(B),
                    if
                        Value == 0 ->
                            ?assertEqual({ok, Event}, openai_stream:next(S));
                        true ->
                            ?assertMatch(
                                {error, #{kind := api_error, body := Value}}, openai_stream:next(S)
                            )
                    end,
                    ?assertEqual(eos, openai_stream:next(S)),
                    ok = openai_stream:close(S)
                after
                    ok = openai_body:release(B)
                end
            end)
        end,
        [0, +0.0, -0.0, 0.5]
    ).

retry(_) ->
    controlled(fun(C) ->
        Parent = self(),
        {ok, Derived} = openai:with_options(C, #{
            api_key => fun() ->
                Parent ! body_callback,
                <<"fake-body">>
            end
        }),
        {ok, B} = openai:get(Derived, <<"/body-retry">>, #{
            response_mode => {body, json},
            security => #{bearer_auth => true},
            max_retries => 1
        }),
        _ = stream_handler(),
        receive
            body_callback -> ok
        after 1000 -> error(no_callback)
        end,
        receive
            body_callback -> ok
        after 1000 -> error(no_refresh)
        end,
        ?assertEqual({ok, #{}}, openai_body:parse(B)),
        ok = openai_body:release(B)
    end).

captures(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "capture-reference.json")
    ),
    #{<<"cases">> := Cases} = json:decode(Bytes),
    lists:foreach(
        fun(#{<<"kind">> := Kind, <<"bytes">> := Encoded, <<"expected">> := Expected}) ->
            Raw = base64:decode(Encoded),
            Path =
                case Kind of
                    <<"chat_list">> -> <<"/v1/chat/completions">>;
                    <<"chat_retrieve">> -> <<"/v1/chat/completions/c">>;
                    <<"messages">> -> <<"/v1/chat/completions/c/messages">>;
                    <<"response_retrieve">> -> <<"/v1/responses/r">>;
                    <<"input_items">> -> <<"/v1/responses/r/input_items">>
                end,
            with_routes(#{Path => [step(Raw)]}, fun(C) ->
                O = fun(M) ->
                    #{response_mode => {body, M}}
                end,
                {ok, B} =
                    case Kind of
                        <<"chat_list">> ->
                            openai_chat_completions:list(C, #{limit => 1}, O(page));
                        <<"chat_retrieve">> ->
                            openai_chat_completions:retrieve(C, <<"c">>, O(chat_completion));
                        <<"messages">> ->
                            openai_chat_completions_messages:list(
                                C, <<"c">>, #{limit => 1}, O(page)
                            );
                        <<"response_retrieve">> ->
                            openai_responses:retrieve(C, <<"r">>, #{}, O(responses));
                        <<"input_items">> ->
                            openai_responses_input_items:list(C, <<"r">>, #{limit => 1}, O(page))
                    end,
                ?assertEqual({ok, Raw}, openai_body:read(B)),
                {ok, Value} = openai_body:parse(B),
                ?assertEqual({ok, Value}, openai_body:parse(B)),
                Data =
                    case Kind of
                        <<"chat_retrieve">> -> openai_response:to_map(Value);
                        <<"response_retrieve">> -> openai_response:to_map(Value);
                        _ -> openai_page:to_map(Value)
                    end,
                %% Existing finite Response descriptors preserve integer timestamps;
                %% pinned float timestamps are numerically equal. SCH-0107 owns
                %% broader scalar projection, not this body transport integration.
                ?assert(Expected == Data),
                ok = openai_body:release(B)
            end)
        end,
        Cases
    ).

cached_sse(_) ->
    Bytes = <<"data: {\"type\":\"one\"}\n\ndata: [DONE]\n\n">>,
    with_routes(#{<<"/v1/responses">> => [step(Bytes)]}, fun(C) ->
        {ok, B} = openai_responses:create(C, #{stream => true}, #{
            response_mode => {body, responses}
        }),
        ?assertEqual({ok, Bytes}, openai_body:read(B)),
        ok = openai:close(C),
        {ok, S} = openai_body:parse(B),
        ?assertMatch({ok, _}, openai_stream:next(S)),
        ?assertEqual(eos, openai_stream:next(S)),
        ?assertEqual({ok, S}, openai_body:parse(B)),
        ok = openai_stream:close(S),
        ?assertEqual({ok, S}, openai_body:parse(B)),
        ?assertMatch({error, #{kind := closed}}, openai_stream:next(S)),
        ?assertEqual({ok, Bytes}, openai_body:read(B)),
        ok = openai_body:release(B)
    end).

limit_boundaries(_) ->
    lists:foreach(
        fun({Limits, Expected}) ->
            with_routes(#{<<"/v1/body">> => [step(<<"123">>)]}, fun(C) ->
                {ok, B} = openai:get(C, <<"/body">>, #{
                    response_mode => {body, json}, body_limits => Limits
                }),
                case Expected of
                    ok ->
                        ?assertEqual({ok, <<"123">>}, openai_body:read(B));
                    overflow ->
                        ?assertMatch({error, #{kind := body_too_large}}, openai_body:read(B))
                end,
                ok = openai_body:release(B)
            end)
        end,
        [
            {#{raw_bytes => 3}, ok},
            {#{raw_bytes => 2}, overflow},
            {#{decoded_bytes => 3}, ok},
            {#{decoded_bytes => 2}, overflow},
            {#{raw_bytes => null}, ok}
        ]
    ),
    with_routes(#{<<"/v1/body">> => [step(<<"abc\n">>)]}, fun(C) ->
        {ok, B} = openai:get(C, <<"/body">>, #{
            response_mode => {body, text}, body_limits => #{line_bytes => 2}
        }),
        {ok, R} = openai_body:iter_lines(B),
        ?assertMatch({error, #{kind := body_too_large}}, openai_body:next(R)),
        ok = openai_body:release(B)
    end).

callback_exception(_) ->
    controlled(fun(C) ->
        {ok, B} = openai:get(C, <<"/chunks">>, #{response_mode => {body, binary}}),
        H = stream_handler(),
        H ! {chunk, <<"one">>},
        Driver = body_monitors(B),
        Pid = maps:get(pid, inspect_body(B)),
        M = monitor(process, Pid),
        {ok, R} = openai_body:iter_bytes(B),
        ?assertException(
            error,
            consumer,
            openai_body:fold(
                R,
                fun(_, Acc) ->
                    case Acc of
                        0 -> error(consumer);
                        _ -> Acc
                    end
                end,
                0
            )
        ),
        down(Driver),
        down({Pid, M})
    end).

compressed_sse_close(_) ->
    Large = binary:copy(<<"x">>, 40000),
    Bytes =
        <<"data: {\"type\":\"one\"}\n\ndata: {\"type\":\"two\",\"text\":\"", Large/binary,
            "\"}\n\ndata: [DONE]\n\n">>,
    Step = #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"text/event-stream">>,
                <<"content-encoding">> => <<"gzip">>
            },
            body => zlib:gzip(Bytes)
        }
    },
    with_routes(#{<<"/v1/responses">> => [Step]}, fun(C) ->
        {ok, B} = openai_responses:create(C, #{stream => true}, #{
            response_mode => {body, responses}
        }),
        {ok, S} = openai_body:parse(B),
        ?assertMatch({ok, _}, openai_stream:next(S)),
        ok = openai_body:close(B),
        ?assertEqual({ok, #{<<"type">> => <<"two">>, <<"text">> => Large}}, openai_stream:next(S)),
        ?assertEqual(eos, openai_stream:next(S)),
        ok = openai_stream:close(S),
        ok = openai_body:release(B)
    end).

release_cursor_race(_) ->
    Bytes = <<"data: {\"type\":\"one\"}\n\ndata: [DONE]\n\n">>,
    with_routes(#{<<"/v1/responses">> => [step(Bytes)]}, fun(C) ->
        Parent = self(),
        {Owner, OM} = spawn_monitor(fun() ->
            {ok, B} = openai_responses:create(C, #{stream => true}, #{
                response_mode => {body, responses}
            }),
            try
                {ok, Bytes} = openai_body:read(B),
                {ok, S} = openai_body:parse(B),
                {ok, _} = openai_stream:next(S),
                Parent ! {race_ready, B, S},
                receive
                    next -> Parent ! {race_next, openai_stream:next(S)}
                end,
                receive
                    done -> ok
                end
            after
                _ = openai_body:release(B)
            end
        end),
        {B, S} =
            receive
                {race_ready, Body, Stream} -> {Body, Stream}
            after 3000 -> error(no_cursor)
            end,
        Cursor = maps:get(pid, binary_to_term(term_to_binary(S), [safe])),
        BodyPid = maps:get(pid, inspect_body(B)),
        CM = monitor(process, Cursor),
        BM = monitor(process, BodyPid),
        ok = sys:suspend(Cursor),
        try
            Owner ! next,
            await_messages(Cursor, 1, erlang:monotonic_time(millisecond) + 1000),
            {Releaser, RM} = spawn_monitor(fun() ->
                Parent ! {race_release, openai_body:release(B)}
            end),
            %% The cache owner is waiting for cursor release; [DONE] is queued
            %% first. A synchronous cursor -> cache close would now deadlock.
            await_messages(Cursor, 2, erlang:monotonic_time(millisecond) + 1000),
            ok = sys:resume(Cursor),
            receive
                {race_release, Reply} -> ?assertEqual(ok, Reply)
            after 3000 -> error(release_stuck)
            end,
            receive
                {race_next, Next} -> ?assertMatch({error, #{kind := closed}}, Next)
            after 3000 -> error(reader_stuck)
            end,
            down({Cursor, CM}),
            down({BodyPid, BM}),
            down({Releaser, RM}),
            Owner ! done,
            down({Owner, OM})
        after
            _ =
                try
                    sys:resume(Cursor)
                catch
                    _:_ -> ok
                end,
            Owner ! next,
            Owner ! done,
            _ = openai_body:release(B)
        end
    end).

await_messages(Pid, Count, Deadline) ->
    case process_info(Pid, message_queue_len) of
        {message_queue_len, N} when N >= Count -> ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            _ = erlang:yield(),
            await_messages(Pid, Count, Deadline)
    end.

encoding_edges(_) ->
    Page =
        <<255, 254,
            (unicode:characters_to_binary(
                <<"{\"data\":[],\"has_more\":false}">>, utf8, {utf16, little}
            ))/binary>>,
    Error =
        <<255, 254,
            (unicode:characters_to_binary(
                <<"{\"error\":{\"message\":\"", 16#e9/utf8, "\"}}">>, utf8, {utf16, little}
            ))/binary>>,
    with_routes(
        #{
            <<"/v1/chat/completions">> => [step(Page)],
            <<"/v1/body">> => [
                #{
                    response => #{
                        status => 400,
                        headers => #{<<"content-type">> => <<"application/json;charset=utf-16">>},
                        body => Error
                    }
                }
            ]
        },
        fun(C) ->
            {ok, B} = openai_chat_completions:list(C, #{}, #{response_mode => {body, page}}),
            ?assertMatch({error, #{kind := unsupported_option}}, openai_body:parse(B, binary)),
            ?assertMatch({error, #{kind := unsupported_option}}, openai_body:parse(B, json)),
            {ok, P} = openai_body:parse(B),
            ?assertEqual([], openai_page:items(P)),
            ok = openai_body:release(B),
            {error, E} = body_get(C),
            ?assertEqual(bad_request, maps:get(kind, E)),
            ?assertEqual(#{<<"message">> => <<16#e9/utf8>>}, maps:get(body, E)),
            ?assertEqual(Error, maps:get(raw_body, E))
        end
    ).

cached_errors(_) ->
    Unsupported = #{
        response => #{
            status => 200,
            body => <<"abc">>,
            headers => #{<<"content-type">> => <<"text/plain;charset=unsupported">>}
        }
    },
    with_routes(#{<<"/v1/body">> => [step(<<"abc\n">>), Unsupported, step(<<"{}">>)]}, fun(C) ->
        {ok, B} = openai:get(C, <<"/body">>, #{
            response_mode => {body, text}, body_limits => #{line_bytes => 2}
        }),
        {ok, _} = openai_body:read(B),
        {ok, Lines} = openai_body:iter_lines(B),
        ?assertMatch({error, #{kind := body_too_large}}, openai_body:next(Lines)),
        ok = openai_body:release(B),
        {ok, B2} = body_get(C),
        {ok, _} = openai_body:read(B2),
        {ok, Text} = openai_body:iter_text(B2),
        ?assertMatch({error, #{kind := unsupported_option}}, openai_body:next(Text)),
        ok = openai_body:release(B2),
        {ok, Neighbor} = body_get(C),
        ?assertEqual({ok, #{}}, openai_body:parse(Neighbor)),
        ok = openai_body:release(Neighbor)
    end).

redirect_retry_precedence(_) ->
    Redirect = #{
        response => #{
            status => 302,
            body => <<"redirect">>,
            headers => #{
                <<"location">> => <<"/v1/final">>,
                <<"x-should-retry">> => <<"true">>,
                <<"retry-after-ms">> => <<"1">>
            }
        }
    },
    with_routes(#{<<"/v1/body">> => [Redirect], <<"/v1/final">> => [step(<<"{}">>)]}, fun(C) ->
        Parent = self(),
        {ok, D} = openai:with_options(C, #{
            api_key => fun() ->
                Parent ! redirect_credential,
                <<"fake-body">>
            end
        }),
        {ok, B} = openai:get(D, <<"/body">>, #{
            response_mode => {body, json},
            max_retries => 1,
            security => #{bearer_auth => true}
        }),
        ?assertEqual({ok, #{}}, openai_body:parse(B)),
        ok = openai_body:release(B),
        receive
            redirect_credential -> ok
        after 1000 -> error(no_credential)
        end,
        receive
            redirect_credential -> error(unexpected_retry)
        after 0 -> ok
        end
    end).

await_read(B, Deadline) ->
    State = sys:get_state(maps:get(pid, inspect_body(B))),
    case maps:get(operation, State) of
        {complete, _, read, _, _} ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            _ = erlang:yield(),
            await_read(B, Deadline)
    end.

files(Config) ->
    Path = filename:join(proplists:get_value(priv_dir, Config), "body.txt"),
    ok = file:write_file(Path, <<"old trailing contents must disappear">>),
    with_routes(#{<<"/v1/body">> => [step(<<"one\ntwo\n">>), step(<<"{}">>), step(<<"{}">>)]}, fun(
        C
    ) ->
        {ok, B} = body_get(C),
        ok = openai_body:stream_to_file(B, Path, #{chunk_size => 2}),
        ?assertEqual({ok, <<"one\ntwo\n">>}, file:read_file(Path)),
        ?assertMatch({error, #{kind := closed}}, openai_body:read(B)),
        {ok, B2} = body_get(C),
        {ok, Reader} = openai_body:iter_bytes(B2),
        ?assertEqual(
            {ok, early},
            openai_body:fold(
                Reader,
                fun(_, _) ->
                    {halt, early}
                end,
                start
            )
        ),
        ?assertMatch({error, #{kind := closed}}, openai_body:read(B2)),
        {ok, B3} = body_get(C),
        ?assertMatch(
            {error, #{kind := file_error}},
            openai_body:write_to_file(B3, proplists:get_value(priv_dir, Config))
        ),
        ?assertMatch({error, #{kind := closed}}, openai_body:read(B3))
    end).
