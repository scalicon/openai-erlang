%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_stream_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([
    all/0,
    suite/0,
    init_per_suite/1,
    end_per_suite/1,
    raw_cursor/1,
    high_level/1,
    failed/1,
    lifecycle/1,
    decoding/1,
    state_captures/1
]).
-export([flow_control/1, interruption/1, validation/1, model_helpers/1, phase_parsing/1]).
-export([opening_retry/1, terminal_matrix/1, decoder_boundaries/1]).
-export([paused_timers/1]).
-export([event_roots/1]).
-export([flag_precedence/1, retrieve_keepalive/1]).
-export([reference_states/1, consume_cleanup/1]).
-export([validator_close/1]).
-export([legacy_error/1]).
-export([admission_cleanup/1]).
-export([heartbeat/1, heartbeat_interrupt/1, reader_guards/1, positive_limits/1]).
-export([done_no_replay/1, consumer_exception/1, review_vectors/1]).
-export([eof_tail/1, retained_limits/1, cursor_protocol/1]).
-export([close_pending/1]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        raw_cursor,
        high_level,
        failed,
        lifecycle,
        decoding,
        state_captures,
        flow_control,
        interruption,
        validation,
        model_helpers,
        phase_parsing,
        opening_retry,
        terminal_matrix,
        decoder_boundaries,
        paused_timers,
        event_roots,
        flag_precedence,
        retrieve_keepalive,
        reference_states,
        consume_cleanup,
        validator_close,
        legacy_error,
        admission_cleanup,
        heartbeat,
        heartbeat_interrupt,
        reader_guards,
        positive_limits,
        done_no_replay,
        consumer_exception,
        review_vectors,
        eof_tail,
        retained_limits,
        cursor_protocol,
        close_pending
    ].

init_per_suite(Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_suite(_) ->
    ok = application:stop(openai),
    ok.

raw_cursor(Config) ->
    with_capture("text", Config, fun(C) ->
        {ok, Raw} = openai_responses:create(C, #{stream => true}, #{
            response_mode => {raw, responses}
        }),
        ?assertEqual(200, maps:get(status, openai_response:metadata(Raw))),
        {ok, S} = openai_response:parse(Raw),
        ?assertEqual({ok, S}, openai_response:parse(Raw)),
        {ok, First} = openai_stream:next(S),
        ?assertEqual(<<"response.created">>, maps:get(<<"type">>, First)),
        ?assertEqual({ok, S}, openai_response:parse(Raw)),
        {ok, Second} = openai_stream:next(S),
        ?assertNotEqual(First, Second),
        ok = drain(S),
        ?assertEqual(eos, openai_stream:next(S)),
        ok = openai_stream:close(S)
    end).

high_level(Config) ->
    with_capture("structured", Config, fun(C) ->
        Format = #{
            name => <<"Answer">>,
            schema => #{<<"type">> => <<"object">>},
            parse => fun(B) ->
                {ok, json:decode(B)}
            end
        },
        {ok, S} = openai_responses:stream(C, #{
            model => <<"fake">>, input => <<"fake">>, text_format => Format
        }),
        {ok, R} = openai_responses_stream:get_final_response(S),
        ?assertEqual(<<"{\"value\":\"OK\"}">>, openai_response:output_text(R)),
        ?assertEqual({ok, R}, openai_responses_stream:get_final_response(S)),
        ok = openai:close(C),
        ?assertEqual(<<"{\"value\":\"OK\"}">>, openai_response:output_text(R))
    end).

failed(_) ->
    R = #{<<"id">> => <<"fake">>, <<"output">> => []},
    B = iolist_to_binary([
        event(#{<<"type">> => <<"response.created">>, <<"response">> => R}),
        event(#{
            <<"type">> => <<"response.failed">>, <<"response">> => R#{<<"status">> => <<"failed">>}
        })
    ]),
    with_body(B, [], fun(C) ->
        {ok, S} = openai_responses:stream(C, #{model => <<"fake">>, input => <<"fake">>}),
        ?assertMatch({ok, _}, openai_stream:next(S)),
        ?assertMatch({ok, #{<<"type">> := <<"response.failed">>}}, openai_stream:next(S)),
        ?assertEqual(eos, openai_stream:next(S)),
        ?assertMatch(
            {error, #{kind := response_not_completed}},
            openai_responses_stream:get_final_response(S)
        ),
        ok = openai_stream:close(S)
    end).

lifecycle(Config) ->
    with_capture("text", Config, fun(C) ->
        {ok, S} = openai_responses:create(C, #{stream => true}),
        {ok, _} = openai_stream:next(S),
        ok = openai:close(C),
        ?assertMatch({error, #{kind := closed}}, openai_stream:next(S)),
        ok = openai_stream:close(S)
    end).

decoding(_) ->
    B = <<"data: {\"type\":\"example\"}\n\n">>,
    lists:foreach(
        fun(Encoding) ->
            Compressed =
                case Encoding of
                    <<"gzip">> -> zlib:gzip(B);
                    <<"deflate">> -> zlib:compress(B);
                    _ -> B
                end,
            with_body(Compressed, [{<<"content-encoding">>, Encoding}], fun(C) ->
                {ok, S} = openai_responses:create(C, #{stream => true}),
                ?assertEqual({ok, #{<<"type">> => <<"example">>}}, openai_stream:next(S)),
                ?assertEqual(eos, openai_stream:next(S)),
                ok = openai_stream:close(S)
            end)
        end,
        [<<"gzip">>, <<"deflate">>, <<"unknown">>]
    ).

state_captures(Config) ->
    lists:foreach(
        fun(Name) ->
            {ok, B} = file:read_file(capture_path(Config, Name, ".json")),
            E = json:decode(B),
            S = lists:foldl(
                fun(Event, State) ->
                    {ok, _, New} = openai_responses_stream:handle_event(Event, State),
                    New
                end,
                openai_responses_stream:new(undefined, []),
                E
            ),
            ?assertMatch(#{final := #{<<"status">> := <<"completed">>}}, S)
        end,
        ["text", "function", "structured", "background"]
    ).

flow_control(_) ->
    controlled(fun(C, Coordinator) ->
        {ok, S} = openai:get(C, <<"/sse">>, #{
            response_mode => responses, stream => true, timeout => null
        }),
        H = handler(),
        barrier(H),
        H ! {chunk, <<"data: {\"n\":1}\n\n">>},
        chunk_sent(H),
        ?assertEqual({ok, #{<<"n">> => 1}}, openai_stream:next(S)),
        [Entry] = maps:values(maps:get(connections, sys:get_state(Coordinator))),
        Gun = maps:get(gun, Entry),
        #{socket := Socket} = gun:info(Gun),
        ?assertEqual({ok, [{active, false}]}, ssl:getopts(Socket, [active])),
        H ! {chunk, <<"data: {\"n\":2}\n\n">>},
        chunk_sent(H),
        barrier(H),
        ?assertEqual({ok, [{active, false}]}, ssl:getopts(Socket, [active])),
        ?assertEqual({ok, #{<<"n">> => 2}}, openai_stream:next(S)),
        H ! {finish, <<"data: {\"n\":3}\n\n">>},
        ?assertEqual({ok, #{<<"n">> => 3}}, openai_stream:next(S)),
        ?assertEqual(eos, openai_stream:next(S)),
        Resources = monitored(Coordinator),
        ok = openai:close(C),
        downs(Resources),
        ?assertMatch({error, #{kind := closed}}, openai_stream:metadata(S))
    end).

interruption(_) ->
    lists:foreach(
        fun(Action) ->
            controlled(fun(C, Coordinator) ->
                Parent = self(),
                {Owner, M} = spawn_monitor(fun() ->
                    {ok, S} = openai:get(C, <<"/sse">>, #{
                        response_mode => responses,
                        stream => true,
                        timeout =>
                            case Action of
                                timeout ->
                                    #{connect => 5000, read => 100, write => 5000, pool => null};
                                _ ->
                                    null
                            end
                    }),
                    Parent ! {opened, self(), S},
                    Parent ! {outcome, self(), openai_stream:next(S)}
                end),
                S =
                    receive
                        {opened, Owner, Cursor} -> Cursor
                    after 2000 -> error(no_stream)
                    end,
                H = handler(),
                barrier(H),
                Resources = monitored(Coordinator),
                case Action of
                    close ->
                        ok = openai_stream:close(S);
                    client ->
                        case openai:close(C) of
                            ok ->
                                ok;
                            {error, #{
                                kind := timeout, phase := termination, close_state := closing
                            }} ->
                                %% Existing one-second Client guard may race Gun escalation.
                                %% This is not success: the resource DOWN assertions below
                                %% and a subsequent close must still confirm cleanup.
                                ok
                        end;
                    owner ->
                        exit(Owner, kill);
                    application ->
                        ok = application:stop(openai);
                    abort ->
                        H ! abort;
                    timeout ->
                        ok
                end,
                case Action of
                    owner ->
                        ok;
                    _ ->
                        receive
                            {outcome, Owner, {error, #{kind := _}}} -> ok
                        after 4000 -> error(no_safe_result)
                        end
                end,
                down(M, Owner),
                downs(Resources),
                ok = openai:close(C),
                case Action of
                    application ->
                        {ok, _} = application:ensure_all_started(openai),
                        ok;
                    _ ->
                        ok
                end
            end)
        end,
        [close, client, owner, application, abort, timeout]
    ).

validation(_) ->
    InvalidLimit = json:decode(<<"-1">>),
    with_body(<<"data: {}\n\n">>, [], fun(C) ->
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_responses:create(C, #{stream => true}, #{
                stream_limits => #{event_bytes => InvalidLimit}
            })
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_responses:stream(C, #{
                model => <<"fake">>, input => <<"fake">>, text_format => null
            })
        ),
        {ok, S} = openai_responses:create(C, #{stream => true}, #{
            stream_limits => #{line_bytes => 0}
        }),
        ?assertMatch({error, #{kind := stream_limit_exceeded}}, openai_stream:next(S)),
        ?assertEqual(eos, openai_stream:next(S)),
        ok = openai_stream:close(S)
    end).

model_helpers(_) ->
    lists:foreach(
        fun(Type) ->
            D = #{<<"type">> => Type, <<"future">> => null, <<"snapshot">> => <<"東京"/utf8>>},
            {ok, E} = openai_response:construct(D, stream_event),
            ?assertEqual(D, openai_response:to_map(E)),
            ?assertEqual(D, json:decode(openai_response:to_json(E))),
            ?assertNot(
                maps:is_key(<<"future">>, openai_response:to_map(E, #{exclude_null => true}))
            )
        end,
        [
            <<"response.completed">>,
            <<"response.output_text.delta">>,
            <<"response.output_text.done">>,
            <<"response.function_call_arguments.delta">>
        ]
    ).

phase_parsing(Config) ->
    {ok, B} = file:read_file(capture_path(Config, "structured", ".json")),
    Events = json:decode(B),
    Parent = self(),
    Format = #{
        name => <<"Answer">>,
        schema => #{},
        parse => fun(Text) ->
            Parent ! parsed,
            {ok, json:decode(Text)}
        end
    },
    State = lists:foldl(
        fun(E, Acc) ->
            {ok, _, New} = openai_responses_stream:handle_event(E, Acc),
            New
        end,
        openai_responses_stream:new(Format, []),
        Events
    ),
    ?assert(is_map(maps:get(final, State))),
    receive
        parsed -> ok
    after 0 -> error(no_parse)
    end,
    receive
        parsed -> ok
    after 0 -> error(no_final_parse)
    end,
    Commentary = [commentary(E) || E <- Events],
    _ = lists:foldl(
        fun(E, Acc) ->
            {ok, _, New} = openai_responses_stream:handle_event(E, Acc),
            New
        end,
        openai_responses_stream:new(Format, []),
        Commentary
    ),
    receive
        parsed -> error(commentary_parsed)
    after 0 -> ok
    end,
    Bad = Format#{
        parse := fun(Bytes) ->
            case json:decode(Bytes) of
                #{<<"value">> := <<"OK">>} -> error(private_validator_reason);
                _ -> {ok, null}
            end
        end
    },
    ?assertMatch(
        {error, #{kind := validator_failed}},
        lists:foldl(
            fun
                (_, {error, _} = Error) ->
                    Error;
                (E, Acc) ->
                    case openai_responses_stream:handle_event(E, Acc) of
                        {ok, _, New} -> New;
                        Error -> Error
                    end
            end,
            openai_responses_stream:new(Bad, []),
            Events
        )
    ).

commentary(#{<<"type">> := <<"message">>} = M) ->
    M#{<<"phase">> => <<"commentary">>};
commentary(M) when is_map(M) ->
    maps:map(
        fun(_, V) ->
            commentary(V)
        end,
        M
    );
commentary(L) when is_list(L) ->
    [commentary(V) || V <- L];
commentary(V) ->
    V.

controlled(Fun) ->
    F = openai_https_fixture:start(#{observer => self()}),
    Before = [P || {_, P, _, _} <- supervisor:which_children(openai_sup)],
    {ok, C} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        max_retries => 0
    }),
    [Coordinator] = [
        P
     || {_, P, _, _} <- supervisor:which_children(openai_sup), not lists:member(P, Before)
    ],
    try
        Fun(C, Coordinator)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

handler() ->
    receive
        {fixture_stream, H} -> H
    after 2000 -> error(no_handler)
    end.

barrier(H) ->
    Ref = make_ref(),
    H ! {barrier, Ref, self()},
    receive
        {fixture_waiting, H, Ref} -> ok
    after 2000 -> error(no_barrier)
    end.

chunk_sent(H) ->
    receive
        {fixture_chunk, H} -> ok
    after 2000 -> error(chunk_not_sent)
    end.

monitored(Coordinator) ->
    S = sys:get_state(Coordinator),
    Pids =
        [maps:get(pid, R) || R <- maps:values(maps:get(requests, S))] ++
            lists:flatmap(
                fun(E) ->
                    [maps:get(worker, E), maps:get(gun, E)]
                end,
                maps:values(maps:get(connections, S))
            ),
    [{P, monitor(process, P)} || P <- lists:usort(Pids), is_pid(P)].

downs(Ps) ->
    lists:foreach(
        fun({P, M}) ->
            down(M, P)
        end,
        Ps
    ).

down(M, P) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 4000 -> error(cleanup_unconfirmed)
    end.

admission_cleanup(_) ->
    Parent = self(),
    F = openai_https_fixture:start(#{observer => self()}),
    Before = [P || {_, P, _, _} <- supervisor:which_children(openai_sup)],
    {ok, C} = openai:new(#{
        api_key => fun() ->
            Parent ! credential_evaluated,
            <<"fake">>
        end,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        max_retries => 0
    }),
    [Coordinator] = [
        P
     || {_, P, _, _} <- supervisor:which_children(openai_sup), not lists:member(P, Before)
    ],
    Streams = [
        begin
            {ok, S} = openai:get(C, <<"/sse">>, #{response_mode => responses, stream => true}),
            receive
                credential_evaluated -> ok
            after 2000 -> error(no_credential_evaluation)
            end,
            S
        end
     || _ <- lists:seq(1, 8)
    ],
    Handlers = [handler() || _ <- Streams],
    Resources = monitored(Coordinator),
    try
        Requests = maps:get(requests, sys:get_state(Coordinator)),
        %% Controlled notification is NOT proof of resource release. All eight
        %% connections are still held; admission must reject before credentials.
        maps:foreach(
            fun(Ref, R) ->
                Coordinator ! {http_result_sent, Ref, maps:get(pid, R)}
            end,
            Requests
        ),
        _ = sys:get_state(Coordinator),
        ?assertMatch(
            {error, #{kind := capacity_exceeded}},
            openai:get(C, <<"/sse">>, #{response_mode => responses, stream => true})
        ),
        receive
            credential_evaluated -> error(admitted_before_cleanup)
        after 0 -> ok
        end,
        %% Natural fin releases admission even while the cursor is retained.
        hd(Handlers) ! {finish, <<"data: {}\n\n">>},
        ok = drain(hd(Streams)),
        {ok, Replacement} = openai:get(C, <<"/sse">>, #{response_mode => responses, stream => true}),
        _ = handler(),
        receive
            credential_evaluated -> ok
        after 2000 -> error(no_replacement)
        end,
        ok = openai_stream:close(Replacement),
        %% Cleanup of an interrupted stream must not break its held neighbor.
        lists:nth(2, Handlers) ! {chunk, <<"data: {\"neighbor\":true}\n\n">>},
        chunk_sent(lists:nth(2, Handlers)),
        ?assertEqual({ok, #{<<"neighbor">> => true}}, openai_stream:next(lists:nth(2, Streams)))
    after
        Closers = [
            spawn_monitor(fun() ->
                Parent ! {closed, self(), openai_stream:close(S)}
            end)
         || S <- Streams
        ],
        lists:foreach(
            fun({P, M}) ->
                receive
                    {closed, P, ok} -> ok
                after 4000 -> error(close_unconfirmed)
                end,
                down(M, P)
            end,
            Closers
        ),
        ok = openai:close(C),
        downs(Resources),
        ok = openai_https_fixture:stop(F)
    end.

legacy_error(_) ->
    Body = <<"data: {\"error\":{\"message\":\"fake-private-error\",\"code\":\"fixture\"}}\n\n">>,
    with_body(Body, [], fun(C) ->
        {ok, S} = openai_responses:create(C, #{stream => true}),
        {error, E} = openai_stream:next(S),
        ?assertEqual(api_error, maps:get(kind, E)),
        ?assertEqual(<<"fixture">>, maps:get(<<"code">>, maps:get(body, E))),
        ?assertEqual(nomatch, binary:match(maps:get(message, E), <<"fake-private-error">>)),
        ?assertEqual(eos, openai_stream:next(S)),
        ok = openai_stream:close(S)
    end).

validator_close(Config) ->
    Before = [P || {_, P, _, _} <- supervisor:which_children(openai_sup)],
    with_capture("structured", Config, fun(C) ->
        [Coordinator] = [
            P
         || {_, P, _, _} <- supervisor:which_children(openai_sup), not lists:member(P, Before)
        ],
        Parent = self(),
        {Owner, M} = spawn_monitor(fun() ->
            F = #{
                name => <<"Answer">>,
                schema => #{},
                parse => fun(B) ->
                    Parent ! {validator_waiting, self()},
                    receive
                        continue -> {ok, json:decode(B)}
                    end
                end
            },
            {ok, S} = openai_responses:stream(C, #{
                model => <<"fake">>, input => <<"fake">>, text_format => F
            }),
            Parent ! {high_open, self(), S},
            Parent ! {high_result, self(), openai_responses_stream:get_final_response(S)}
        end),
        S =
            receive
                {high_open, Owner, Cursor} -> Cursor
            after 2000 -> error(no_high_stream)
            end,
        receive
            {validator_waiting, Owner} -> ok
        after 2000 -> error(no_validator)
        end,
        Resources = monitored(Coordinator),
        ok = openai_stream:close(S),
        Owner ! continue,
        receive
            {high_result, Owner, {error, #{kind := closed}}} -> ok
        after 4000 -> error(unsafe_close_result)
        end,
        down(M, Owner),
        ok = openai:close(C),
        downs(Resources)
    end).

reference_states(Config) ->
    A = #{<<"type">> => <<"message">>, <<"id">> => <<"a">>, <<"content">> => []},
    BItem = A#{<<"id">> := <<"b">>},
    S0 = openai_responses_stream:accumulate_event(
        #{
            <<"type">> => <<"response.created">>,
            <<"response">> => #{<<"id">> => <<"fixture">>, <<"output">> => []}
        },
        openai_responses_stream:new(undefined, [])
    ),
    S1 = openai_responses_stream:accumulate_event(
        #{
            <<"type">> => <<"response.output_item.added">>,
            <<"output_index">> => 7,
            <<"item">> => BItem
        },
        S0
    ),
    S2 = openai_responses_stream:accumulate_event(
        #{
            <<"type">> => <<"response.output_item.added">>,
            <<"output_index">> => 3,
            <<"item">> => A
        },
        S1
    ),
    ?assertEqual([BItem, A], maps:get(<<"output">>, maps:get(snapshot, S2))),
    {ok, B} = file:read_file(capture_path(Config, "state-cases", ".json")),
    #{<<"cases">> := Cases} = json:decode(B),
    lists:foreach(
        fun(#{<<"events">> := Events, <<"outcomes">> := Expected, <<"tools">> := Tools}) ->
            {Actual, _} = lists:foldl(
                fun(E, {Acc, S}) ->
                    case openai_responses_stream:handle_event(E, S) of
                        {ok, Out, New} ->
                            Final =
                                case maps:get(final, New) of
                                    undefined -> null;
                                    F -> F
                                end,
                            {Acc ++ [#{<<"events">> => Out, <<"final">> => Final}], New};
                        {error, _} ->
                            {Acc ++ [#{<<"error">> => true}], S}
                    end
                end,
                {[], openai_responses_stream:new(undefined, Tools)},
                Events
            ),
            ?assertEqual(Expected, Actual)
        end,
        Cases
    ).

consume_cleanup(Config) ->
    with_capture("text", Config, fun(C) ->
        {ok, S} = openai_responses:create(C, #{stream => true}),
        ?assertEqual(
            {ok, 1},
            openai_stream:fold(
                S,
                fun(_, N) ->
                    {halt, N + 1}
                end,
                0
            )
        ),
        ?assertMatch({error, #{kind := closed}}, openai_stream:next(S))
    end),
    with_capture("text", Config, fun(C) ->
        {ok, S} = openai_responses:create(C, #{stream => true}),
        ?assertEqual(
            ok,
            openai_stream:consume(S, fun(_) ->
                stop
            end)
        ),
        ?assertMatch({error, #{kind := closed}}, openai_stream:next(S))
    end).

flag_precedence(_) ->
    lists:foreach(
        fun({Named, Extra}) ->
            with_body(<<"data: {\"n\":1}\n\n">>, [], fun(C) ->
                Result = openai_responses:create(C, #{stream => Named}, #{
                    extra_body => #{<<"stream">> => Extra}
                }),
                case Named of
                    true ->
                        {ok, S} = Result,
                        ?assertEqual({ok, #{<<"n">> => 1}}, openai_stream:next(S)),
                        ?assertEqual(eos, openai_stream:next(S)),
                        ok = openai_stream:close(S);
                    _ ->
                        ?assertMatch({ok, B} when is_binary(B), Result)
                end
            end)
        end,
        [{true, false}, {false, true}, {null, true}, {true, true}]
    ).

retrieve_keepalive(Config) ->
    {ok, Bytes} = file:read_file(capture_path(Config, "text", ".sse")),
    {ok, Keepalive} = file:read_file(capture_path(Config, "keepalive", ".sse")),
    Headers = #{<<"content-type">> => <<"text/event-stream">>},
    F = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/responses/fixture">> => [
                #{
                    expect => #{query => <<"stream=false">>},
                    response => #{status => 200, headers => Headers, body => Bytes}
                },
                #{
                    expect => #{query => <<"stream=true">>},
                    response => #{
                        status => 200,
                        headers => Headers,
                        body => Keepalive
                    }
                },
                #{
                    expect => #{query => <<"stream=true">>},
                    response => #{
                        status => 200,
                        headers => Headers,
                        body => <<Keepalive/binary, Bytes/binary>>
                    }
                }
            ]
        }
    }),
    {ok, C} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        max_retries => 0
    }),
    try
        {ok, Raw} = openai_responses:retrieve(
            C,
            <<"fixture">>,
            #{stream => true},
            #{extra_query => #{<<"stream">> => false}, response_mode => {raw, responses}}
        ),
        {ok, S} = openai_response:parse(Raw),
        ok = drain(S),
        ok = openai_stream:close(S),
        {ok, High} = openai_responses:stream(C, #{response_id => <<"fixture">>, starting_after => 0}),
        ?assertMatch(
            {error, #{kind := response_not_completed}},
            openai_responses_stream:get_final_response(High)
        ),
        ?assertEqual(eos, openai_stream:next(High)),
        ok = openai_stream:close(High),
        {ok, Filtered} = openai_responses:stream(C, #{
            response_id => <<"fixture">>, starting_after => 5
        }),
        Out = collect(Filtered, []),
        {ok, Source} = file:read_file(capture_path(Config, "text", ".json")),
        ExpectedNumbers = [
            maps:get(<<"sequence_number">>, E)
         || E <- json:decode(Source),
            maps:get(<<"sequence_number">>, E) > 5
        ],
        ?assertEqual(ExpectedNumbers, [maps:get(<<"sequence_number">>, E) || E <- Out]),
        ?assertMatch({ok, _}, openai_responses_stream:get_final_response(Filtered)),
        ok = openai_stream:close(Filtered),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

event_roots(Config) ->
    {ok, B} = file:read_file(capture_path(Config, "event-roots", ".json")),
    Events = json:decode(B),
    ?assertEqual(59, length(Events)),
    with_body(iolist_to_binary([event(E) || E <- Events]), [], fun(C) ->
        {ok, S} = openai_responses:create(C, #{stream => true}),
        lists:foreach(
            fun(E) ->
                ?assertEqual({ok, E}, openai_stream:next(S))
            end,
            Events
        ),
        ?assertEqual(eos, openai_stream:next(S)),
        ok = openai_stream:close(S)
    end),
    lists:foreach(
        fun(E) ->
            {ok, Value} = openai_response:construct(E, stream_event),
            ?assertEqual(E, openai_response:to_map(Value)),
            ?assertEqual(E, json:decode(openai_response:to_json(Value)))
        end,
        Events
    ).

paused_timers(_) ->
    lists:foreach(
        fun(Mode) ->
            controlled(fun(C, Coordinator) ->
                Total =
                    case Mode of
                        read -> null;
                        total -> 500
                    end,
                Read =
                    case Mode of
                        read -> 100;
                        total -> null
                    end,
                {ok, S} = openai:get(C, <<"/sse">>, #{
                    response_mode => responses,
                    stream => true,
                    timeout => #{connect => 5000, read => Read, write => 5000, pool => null},
                    total_timeout_ms => Total
                }),
                H = handler(),
                H ! {chunk, <<"data: {\"n\":1}\n\n">>},
                chunk_sent(H),
                {ok, _} = openai_stream:next(S),
                Resources = monitored(Coordinator),
                H ! {chunk, <<"data: {\"n\":2}\n\n">>},
                chunk_sent(H),
                barrier(H),
                %% A real timer tests the timeout contract, not a scheduling sleep.
                Wait =
                    case Mode of
                        read -> 250;
                        total -> 800
                    end,
                Timer = erlang:start_timer(Wait, self(), consumer_idle),
                receive
                    {timeout, Timer, consumer_idle} -> ok
                after 2000 -> error(no_idle_timer)
                end,
                case Mode of
                    read ->
                        ?assertEqual({ok, #{<<"n">> => 2}}, openai_stream:next(S));
                    total ->
                        ?assertMatch(
                            {error, #{kind := timeout, phase := total}}, openai_stream:next(S)
                        )
                end,
                ok = openai_stream:close(S),
                downs(Resources)
            end)
        end,
        [read, total]
    ).

opening_retry(Config) ->
    {ok, Body} = file:read_file(capture_path(Config, "text", ".sse")),
    Parent = self(),
    F = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/responses">> => [
                #{
                    expect => #{headers => #{<<"authorization">> => <<"Bearer first">>}},
                    response => #{
                        status => 503,
                        headers => #{<<"retry-after-ms">> => <<"1">>},
                        body => <<"{}">>
                    }
                },
                #{
                    expect => #{headers => #{<<"authorization">> => <<"Bearer fresh">>}},
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"text/event-stream">>},
                        body => Body
                    }
                }
            ]
        }
    }),
    {Counter, M} = spawn_monitor(fun() ->
        counter(Parent, 0)
    end),
    {ok, C} = openai:new(#{
        api_key => fun() ->
            Counter ! {key, self()},
            receive
                {key, V} -> V
            end
        end,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        max_retries => 1
    }),
    try
        {ok, S} = openai_responses:create(C, #{stream => true}),
        ok = drain(S),
        ok = openai_stream:close(S),
        ok = openai_https_fixture:assert_complete(F),
        Counter ! stop,
        receive
            {evaluations, Counter, 2} -> ok
        after 2000 -> error(wrong_callback_count)
        end,
        down(M, Counter)
    after
        ok = openai:close(C),
        exit(Counter, kill),
        ok = openai_https_fixture:stop(F)
    end.

counter(Parent, N) ->
    receive
        {key, Caller} ->
            Caller !
                {key,
                    case N of
                        0 -> <<"first">>;
                        _ -> <<"fresh">>
                    end},
            counter(Parent, N + 1);
        stop ->
            Parent ! {evaluations, self(), N}
    end.

terminal_matrix(_) ->
    lists:foreach(
        fun(Terminal) ->
            R = #{<<"id">> => <<"fake">>, <<"output">> => []},
            Initial = event(#{<<"type">> => <<"response.created">>, <<"response">> => R}),
            Tail =
                case Terminal of
                    incomplete ->
                        event(#{<<"type">> => <<"response.incomplete">>, <<"response">> => R});
                    eof ->
                        <<"data: unfinished">>;
                    invalid ->
                        <<"data: invalid\n\n">>
                end,
            with_body(iolist_to_binary([Initial, Tail]), [], fun(C) ->
                {ok, S} = openai_responses:stream(C, #{model => <<"fake">>, input => <<"fake">>}),
                case Terminal of
                    invalid ->
                        ?assertMatch(
                            {error, #{kind := invalid_response}},
                            openai_responses_stream:get_final_response(S)
                        );
                    _ ->
                        ?assertMatch(
                            {error, #{kind := response_not_completed}},
                            openai_responses_stream:get_final_response(S)
                        )
                end,
                ?assertEqual(eos, openai_stream:next(S)),
                ok = openai_stream:close(S)
            end)
        end,
        [incomplete, eof, invalid]
    ).

decoder_boundaries(_) ->
    B = binary:copy(<<"x">>, 1048577),
    Frame = iolist_to_binary([<<"data: ">>, json:encode(#{<<"value">> => B}), <<"\n\n">>]),
    with_body(Frame, [], fun(C) ->
        {ok, S} = openai_responses:create(C, #{stream => true}),
        ?assertEqual({ok, #{<<"value">> => B}}, openai_stream:next(S)),
        ?assertEqual(eos, openai_stream:next(S)),
        ok = openai_stream:close(S)
    end),
    {ok, D0} = openai_content:new([{<<"content-encoding">>, <<"gzip">>}]),
    try
        D = openai_content:push(zlib:gzip(B), D0),
        ?assertEqual(B, decode_content(D, []))
    after
        ok = openai_content:close(D0)
    end,
    ?assertMatch(
        {error, #{kind := body_too_large}},
        openai_content:decode(zlib:gzip(B), [{<<"content-encoding">>, <<"gzip">>}])
    ),
    Chain = zlib:compress(zlib:gzip(<<"value">>)),
    ?assertEqual(
        {ok, <<"value">>},
        openai_content:decode(Chain, [{<<"content-encoding">>, <<"gzip, unknown, deflate">>}])
    ),
    Z = zlib:open(),
    ok = zlib:deflateInit(Z, default, deflated, -15, 8, default),
    Raw = iolist_to_binary(zlib:deflate(Z, <<"raw">>, finish)),
    ok = zlib:close(Z),
    ?assertEqual(
        {ok, <<"raw">>}, openai_content:decode(Raw, [{<<"content-encoding">>, <<"deflate">>}])
    ).

decode_content(D, Acc) ->
    case openai_content:next(D) of
        {data, B, New} ->
            ?assert(byte_size(B) =< 1048576),
            decode_content(New, [B | Acc]);
        {more, _} ->
            iolist_to_binary(lists:reverse(Acc))
    end.

with_capture(Name, Config, Fun) ->
    {ok, Body} = file:read_file(capture_path(Config, Name, ".sse")),
    with_body(Body, [], Fun).

capture_path(Config, Name, Ext) ->
    filename:join([
        filename:dirname(string:trim(proplists:get_value(data_dir, Config), trailing, "/")),
        "openai_sse_SUITE_data",
        Name ++ Ext
    ]).

with_body(Body, ExtraHeaders, Fun) ->
    F = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/responses">> => [
                #{
                    response => #{
                        status => 200,
                        headers => maps:from_list([
                            {<<"content-type">>, <<"text/event-stream">>} | ExtraHeaders
                        ]),
                        body => Body
                    }
                }
            ]
        }
    }),
    {ok, C} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        max_retries => 0
    }),
    try
        Fun(C),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

heartbeat(Config) ->
    {ok, H} = file:read_file(capture_path(Config, "keepalive", ".sse")),
    {ok, B} = file:read_file(capture_path(Config, "text", ".json")),
    [Created | Rest] = Events = json:decode(B),
    K = #{<<"type">> => <<"keepalive">>, <<"sequence_number">> => 0},
    Body = iolist_to_binary([H, event(Created), H, [event(E) || E <- Rest], H]),
    with_body(Body, [], fun(C) ->
        {ok, Raw} = openai_responses:create(C, #{stream => true}, #{
            response_mode => {raw, responses}
        }),
        {ok, S} = openai_response:parse(Raw),
        ?assertEqual([K, Created, K] ++ Rest ++ [K], collect(S, [])),
        ?assertEqual({ok, S}, openai_response:parse(Raw)),
        ok = openai_stream:close(S)
    end),
    Baseline = lists:foldl(
        fun(E, S) ->
            {ok, _, New} = openai_responses_stream:handle_event(E, S),
            New
        end,
        openai_responses_stream:new(undefined, []),
        Events
    ),
    with_body(Body, [], fun(C) ->
        {ok, S} = openai_responses:stream(C, #{model => <<"fake">>, input => <<"fake">>}),
        Out = collect(S, []),
        ?assertEqual(
            [maps:get(<<"sequence_number">>, E) || E <- Events],
            [maps:get(<<"sequence_number">>, E) || E <- Out]
        ),
        {ok, R} = openai_responses_stream:get_final_response(S),
        {ok, ExpectedFinal} = file:read_file(
            capture_path(Config, "text.final.parsed.pinned", ".json")
        ),
        ?assertEqual(json:decode(ExpectedFinal), openai_response:to_map(R)),
        ?assertEqual(
            maps:get(<<"id">>, maps:get(final, Baseline)),
            maps:get(<<"id">>, openai_response:to_map(R))
        ),
        ok = openai_stream:close(S)
    end),
    S0 = openai_responses_stream:new(undefined, []),
    ?assertEqual({ok, [], S0}, openai_responses_stream:handle_event(K, S0)),
    {ok, _, S1} = openai_responses_stream:handle_event(Created, S0),
    lists:foreach(
        fun(E) ->
            ?assertMatch(
                {error, #{kind := invalid_response}}, openai_responses_stream:handle_event(E, S0)
            ),
            ?assertEqual({ok, [E], S1}, openai_responses_stream:handle_event(E, S1))
        end,
        [
            K#{<<"response">> => #{}},
            K#{<<"type">> := <<"future.unknown">>},
            K#{<<"sequence_number">> := null}
        ]
    ),
    with_body(iolist_to_binary([<<"event: future.unknown\n">>, event(K)]), [], fun(C) ->
        {ok, S} = openai_responses:stream(C, #{model => <<"fake">>, input => <<"fake">>}),
        ?assertMatch({error, #{kind := invalid_response}}, openai_stream:next(S)),
        ok = openai_stream:close(S)
    end),
    with_body(<<"event: keepalive\ndata: invalid\n\n">>, [], fun(C) ->
        {ok, S} = openai_responses:stream(C, #{model => <<"fake">>, input => <<"fake">>}),
        ?assertMatch({error, #{kind := invalid_response}}, openai_stream:next(S)),
        ok = openai_stream:close(S)
    end),
    with_body(iolist_to_binary([event(Created), event(K#{<<"response">> => #{}})]), [], fun(C) ->
        {ok, S} = openai_responses:stream(C, #{model => <<"fake">>, input => <<"fake">>}),
        {ok, _} = openai_stream:next(S),
        ?assertEqual({ok, K#{<<"response">> => #{}}}, openai_stream:next(S)),
        ok = openai_stream:close(S)
    end).

heartbeat_interrupt(_) ->
    lists:foreach(
        fun(Action) ->
            controlled(fun(C, Coordinator) ->
                Parent = self(),
                {Owner, M} = spawn_monitor(fun() ->
                    {ok, Raw} = openai:get(C, <<"/sse">>, #{
                        response_mode => responses,
                        stream => true,
                        timeout => null,
                        total_timeout_ms =>
                            case Action of
                                total -> 500;
                                close -> null
                            end
                    }),
                    ok = openai_stream:state(Raw, openai_responses_stream:new(undefined, [])),
                    S = openai_stream:as_responses(Raw),
                    Parent ! {heartbeat_open, self(), S},
                    Parent !
                        {heartbeat_result, self(), openai_responses_stream:get_final_response(S)},
                    receive
                        owner_release -> ok
                    after 4000 -> error(owner_not_released)
                    end
                end),
                S =
                    receive
                        {heartbeat_open, Owner, V} -> V
                    after 2000 -> error(no_stream)
                    end,
                H = handler(),
                H !
                    {chunk,
                        <<"event: keepalive\ndata: {\"type\":\"keepalive\",\"sequence_number\":0}\n\n">>},
                chunk_sent(H),
                Resources = monitored(Coordinator),
                case Action of
                    close -> ok = openai_stream:close(S);
                    total -> ok
                end,
                Result =
                    receive
                        {heartbeat_result, Owner, Reply} -> Reply
                    after 3000 -> error(heartbeat_interruption_failed)
                    end,
                %% The 500ms operation timer is followed by the separate bounded
                %% transport cleanup; the receive covers both, not just expiry.
                ExpectedKind =
                    case Action of
                        total -> timeout;
                        close -> closed
                    end,
                {error, Error} = Result,
                ?assertEqual(ExpectedKind, maps:get(kind, Error)),
                case Action of
                    total -> ?assertEqual(total, maps:get(phase, Error));
                    close -> ok
                end,
                ok = openai_stream:close(S),
                Owner ! owner_release,
                down(M, Owner),
                ok = openai:close(C),
                downs(Resources)
            end)
        end,
        [total, close]
    ).

reader_guards(_) ->
    controlled(fun(C, Coordinator) ->
        {ok, S} = openai:get(C, <<"/sse">>, #{response_mode => responses, stream => true}),
        H = handler(),
        Parent = self(),
        {Other, M} = spawn_monitor(fun() ->
            Parent ! {foreign, openai_stream:next(S)}
        end),
        receive
            {foreign, {error, #{kind := not_owner}}} -> ok
        after 2000 -> error(no_guard)
        end,
        down(M, Other),
        [{Ref, Request}] = maps:to_list(maps:get(requests, sys:get_state(Coordinator))),
        Driver = maps:get(pid, Request),
        %% Same owner, asynchronous first call: same-sender FIFO orders both calls.
        Pending = gen_server:send_request(Driver, {sse, Ref, next}),
        ?assertMatch({error, #{kind := concurrent_read}}, openai_stream:next(S)),
        H ! {chunk, <<"data: {\"first\":true}\n\n">>},
        ?assertEqual(
            {reply, {ok, #{<<"first">> => true}}}, gen_server:receive_response(Pending, 2000)
        ),
        Waiting = gen_server:send_request(Driver, {sse, Ref, next}),
        Resources = monitored(Coordinator),
        ok = openai_stream:close(S),
        ?assertMatch(
            {reply, {error, #{kind := closed}}}, gen_server:receive_response(Waiting, 2000)
        ),
        ok = openai:close(C),
        downs(Resources)
    end).

positive_limits(_) ->
    Data = <<"{\"value\":\"OK\"}">>,
    Frame = <<"data: ", Data/binary, "\n\n">>,
    lists:foreach(
        fun(Delta) ->
            with_body(<<Frame/binary, Frame/binary>>, [], fun(C) ->
                {ok, S} = openai_responses:create(C, #{stream => true}, #{
                    stream_limits => #{event_bytes => byte_size(Data) + Delta}
                }),
                case Delta of
                    0 ->
                        ?assertEqual(
                            [#{<<"value">> => <<"OK">>}, #{<<"value">> => <<"OK">>}], collect(S, [])
                        );
                    -1 ->
                        ?assertMatch(
                            {error, #{kind := stream_limit_exceeded}}, openai_stream:next(S)
                        )
                end,
                Resources = stream_resources(),
                ok = openai_stream:close(S),
                ok = openai:close(C),
                downs(Resources)
            end)
        end,
        [0, -1]
    ),
    R = #{<<"id">> => <<"fixture">>, <<"output">> => []},
    Body = iolist_to_binary([
        event(#{<<"type">> => <<"response.created">>, <<"response">> => R}),
        event(#{<<"type">> => <<"response.completed">>, <<"response">> => R})
    ]),
    lists:foreach(
        fun(Delta) ->
            with_body(Body, [], fun(C) ->
                {ok, S} = openai_responses:stream(
                    C, #{model => <<"fake">>, input => <<"fake">>}, #{
                        stream_limits => #{snapshot_bytes => iolist_size(json:encode(R)) + Delta}
                    }
                ),
                Resources = stream_resources(),
                case Delta of
                    0 ->
                        ?assertMatch({ok, _}, openai_responses_stream:get_final_response(S));
                    -1 ->
                        ?assertMatch(
                            {error, #{kind := stream_limit_exceeded}}, openai_stream:next(S)
                        )
                end,
                ok = openai_stream:close(S),
                ok = openai:close(C),
                downs(Resources)
            end)
        end,
        [0, -1]
    ).

done_no_replay(_) ->
    controlled(fun(C, Coordinator) ->
        {ok, S} = openai:get(C, <<"/sse">>, #{response_mode => responses, stream => true}),
        H = handler(),
        H ! {chunk, <<"data: {\"first\":true}\n\ndata: [DONE]suffix\n\ndata: invalid\n\n">>},
        ?assertEqual({ok, #{<<"first">> => true}}, openai_stream:next(S)),
        ?assertEqual(eos, openai_stream:next(S)),
        Resources = monitored(Coordinator),
        ok = openai_stream:close(S),
        ok = openai:close(C),
        downs(Resources)
    end),
    lists:foreach(
        fun(Action) ->
            controlled(fun(C, Coordinator) ->
                Parent = self(),
                {ok, D} = openai:with_options(C, #{
                    max_retries => 2,
                    api_key => fun() ->
                        Parent ! evaluated,
                        <<"fake">>
                    end
                }),
                {ok, S} = openai:get(D, <<"/sse">>, #{response_mode => responses, stream => true}),
                H = handler(),
                receive
                    evaluated -> ok
                after 2000 -> error(no_key)
                end,
                Expected =
                    case Action of
                        decode ->
                            H ! {chunk, <<"data: invalid\n\n">>},
                            invalid_response;
                        transport ->
                            H ! abort,
                            connection_error
                    end,
                {error, StreamError} = openai_stream:next(S),
                ?assertEqual(Expected, maps:get(kind, StreamError)),
                ?assertEqual(eos, openai_stream:next(S)),
                receive
                    evaluated -> error(replayed)
                after 0 -> ok
                end,
                receive
                    {fixture_stream, _} -> error(second_request)
                after 0 -> ok
                end,
                Resources = monitored(Coordinator),
                ok = openai_stream:close(S),
                ok = openai:close(C),
                downs(Resources),
                receive
                    evaluated -> error(late_replay)
                after 0 -> ok
                end,
                receive
                    {fixture_stream, _} -> error(late_request)
                after 0 -> ok
                end
            end)
        end,
        [decode, transport]
    ).

consumer_exception(Config) ->
    {ok, Bytes} = file:read_file(capture_path(Config, "text", ".json")),
    [Created | _] = json:decode(Bytes),
    lists:foreach(
        fun(Mode) ->
            controlled(fun(C, Coordinator) ->
                {ok, S} = openai:get(C, <<"/sse">>, #{response_mode => responses, stream => true}),
                H = handler(),
                Resources = monitored(Coordinator),
                [Request] = maps:values(maps:get(requests, sys:get_state(Coordinator))),
                Driver = maps:get(pid, Request),
                DriverMonitor = monitor(process, Driver),
                %% Keep HTTP active: no fin and no server-side abort. The
                %% consumer exception must clean driver/worker/Gun itself.
                H ! {chunk, iolist_to_binary(event(Created))},
                chunk_sent(H),
                case Mode of
                    fold ->
                        ?assertException(
                            error,
                            consumer_failed,
                            openai_stream:fold(
                                S,
                                fun(E, Acc) ->
                                    case maps:get(<<"type">>, E) of
                                        <<"response.created">> -> error(consumer_failed);
                                        _ -> Acc
                                    end
                                end,
                                ok
                            )
                        );
                    consume ->
                        ?assertException(
                            error,
                            consumer_failed,
                            openai_stream:consume(
                                S,
                                fun(E) ->
                                    case maps:get(<<"type">>, E) of
                                        <<"response.created">> -> error(consumer_failed);
                                        _ -> ok
                                    end
                                end
                            )
                        )
                end,
                ?assertMatch({error, #{kind := closed}}, openai_stream:next(S)),
                down(DriverMonitor, Driver),
                downs(Resources),
                ok = openai:close(C)
            end)
        end,
        [fold, consume]
    ).

review_vectors(Config) ->
    {ok, Bytes} = file:read_file(capture_path(Config, "review-vectors", ".json")),
    #{<<"tools">> := Tools, <<"models">> := Models} = json:decode(Bytes),
    lists:foreach(
        fun(#{<<"events">> := Events, <<"tools">> := Descriptors, <<"expected">> := Expected}) ->
            Actual = lists:foldl(
                fun
                    (_, {error, _} = Error) ->
                        Error;
                    (E, S) ->
                        case openai_responses_stream:handle_event(E, S) of
                            {ok, _, New} -> New;
                            Error -> Error
                        end
                end,
                openai_responses_stream:new(undefined, [tool_validator(T) || T <- Descriptors]),
                Events
            ),
            case Expected of
                #{<<"error">> := Kind} ->
                    {error, Error} = Actual,
                    ?assertEqual(Kind, atom_to_binary(maps:get(kind, Error))),
                    ?assertNot(maps:is_key(reason, Error)),
                    ?assertNot(maps:is_key(stack, Error));
                #{<<"parsed">> := Parsed} ->
                    [Item] = maps:get(<<"output">>, maps:get(final, Actual)),
                    ?assertEqual(Parsed, maps:get(<<"parsed_arguments">>, Item))
            end
        end,
        Tools
    ),
    lists:foreach(
        fun(
            #{
                <<"data">> := Data,
                <<"options">> := Opts,
                <<"map">> := Map,
                <<"json">> := JSON
            }
        ) ->
            {ok, E} = openai_response:construct(Data, stream_event),
            Options = maps:from_list([
                {reference_option(K), V}
             || {K, V} <- maps:to_list(Opts)
            ]),
            ?assertEqual(Map, openai_response:to_map(E, Options)),
            ?assertEqual(JSON, json:decode(openai_response:to_json(E, Options))),
            ?assertEqual(undefined, maps:get(status, openai_response:metadata(E)))
        end,
        Models
    ).

tool_validator(#{<<"type">> := <<"namespace">>, <<"tools">> := Tools} = T) ->
    T#{<<"tools">> := [tool_validator(X) || X <- Tools]};
tool_validator(#{<<"validator">> := <<"args">>} = T) ->
    (maps:remove(<<"validator">>, T))#{
        parse => fun(B) ->
            case json:decode(B) of
                #{<<"value">> := <<"OK">>} = V ->
                    {ok, maps:merge(#{<<"count">> => 7, <<"schema">> => null}, V)};
                _ ->
                    {error, invalid}
            end
        end
    };
tool_validator(T) ->
    T.

eof_tail(_) ->
    Cases = [
        {[<<"data: unfinished">>], eos},
        {[<<"data: {}\n">>], eos},
        {[<<"data: ", 255>>], invalid_response},
        {[<<"data: ", 16#E2>>, <<16#82, 16#AC>>], eos},
        {[<<"data: ", 16#E2>>, <<$(>>], invalid_response},
        {[<<"data: ", 16#E2>>, <<16#82>>], invalid_response}
    ],
    lists:foreach(
        fun({Chunks, Expected}) ->
            controlled(fun(C, Coordinator) ->
                Parent = self(),
                {Owner, OM} = spawn_monitor(fun() ->
                    {ok, S} = openai:get(C, <<"/sse">>, #{
                        response_mode => responses,
                        stream => true,
                        timeout => null
                    }),
                    Parent ! {tail_open, self(), S},
                    First = openai_stream:next(S),
                    Parent ! {tail_result, self(), First, openai_stream:next(S)},
                    receive
                        tail_release -> ok
                    after 5000 -> error(owner_not_released)
                    end
                end),
                S =
                    receive
                        {tail_open, Owner, V} -> V
                    after 2000 -> error(no_stream)
                    end,
                H = handler(),
                [Request] = maps:values(maps:get(requests, sys:get_state(Coordinator))),
                Driver = maps:get(pid, Request),
                DM = monitor(process, Driver),
                {ok, Neighbor} = openai:get(C, <<"/sse">>, #{
                    response_mode => responses, stream => true
                }),
                NH = handler(),
                Resources = monitored(Coordinator),
                try
                    _ =
                        case Chunks of
                            [Only] ->
                                H ! {finish, Only};
                            [A, B] ->
                                %% First bytes must reach Gun/driver before the server
                                %% submits the rest: not merely two coalescible writes.
                                1 = erlang:trace(Driver, true, ['receive']),
                                H ! {chunk, A},
                                chunk_sent(H),
                                receive
                                    {trace, Driver, 'receive', {gun_data, _, _, nofin, A}} -> ok
                                after 2000 -> error(first_fragment_not_received)
                                end,
                                1 = erlang:trace(Driver, false, ['receive']),
                                H ! {finish, B}
                        end,
                    Result =
                        receive
                            {tail_result, Owner, R, eos} -> R
                        after 4000 -> error(no_tail_result)
                        end,
                    case Expected of
                        eos ->
                            ?assertEqual(eos, Result);
                        invalid_response ->
                            ?assertMatch({error, #{kind := invalid_response}}, Result)
                    end,
                    ok = openai_stream:close(S),
                    down(DM, Driver),
                    NH ! {finish, <<"data: {\"neighbor\":true}\n\n">>},
                    ?assertEqual({ok, #{<<"neighbor">> => true}}, openai_stream:next(Neighbor)),
                    ?assertEqual(eos, openai_stream:next(Neighbor)),
                    ok = openai_stream:close(Neighbor),
                    Owner ! tail_release,
                    down(OM, Owner),
                    ok = openai:close(C),
                    downs(Resources)
                after
                    _ =
                        try
                            erlang:trace(Driver, false, ['receive'])
                        catch
                            error:badarg -> ok
                        end,
                    Owner ! tail_release,
                    _ = openai_stream:close(S),
                    _ = openai_stream:close(Neighbor)
                end
            end)
        end,
        Cases
    ).

retained_limits(_) ->
    Part = #{
        <<"type">> => <<"output_text">>,
        <<"text">> => binary:copy(<<"x">>, 3000),
        <<"annotations">> => []
    },
    Item = #{
        <<"id">> => <<"item-a">>,
        <<"type">> => <<"message">>,
        <<"role">> => <<"assistant">>,
        <<"status">> => <<"completed">>,
        <<"content">> => [Part]
    },
    R = #{<<"id">> => <<"fixture">>, <<"output">> => []},
    Created = #{
        <<"type">> => <<"response.created">>, <<"sequence_number">> => 0, <<"response">> => R
    },
    Final = R#{<<"output">> := [Item]},
    Parsed = R#{<<"output">> := [Item#{<<"content">> := [Part#{<<"parsed">> => null}]}]},
    Complete = #{
        <<"type">> => <<"response.completed">>, <<"sequence_number">> => 1, <<"response">> => Final
    },
    Done = #{
        <<"type">> => <<"response.output_item.done">>,
        <<"sequence_number">> => 1,
        <<"output_index">> => 0,
        <<"item">> => Item
    },
    Other = Item#{<<"id">> := <<"item-b">>},
    Done2 = Done#{<<"sequence_number">> := 2, <<"output_index">> := 1, <<"item">> := Other},
    Cases = [
        {[Created, Complete], iolist_size(json:encode(Parsed)), completed},
        {[Created, Done], iolist_size(json:encode([Item])), unfinished},
        {[Created, Done, Done2], iolist_size(json:encode([Item, Other])), unfinished}
    ],
    lists:foreach(
        fun({Events, Boundary, Outcome}) ->
            lists:foreach(
                fun(Delta) ->
                    Body = iolist_to_binary([event(E) || E <- Events]),
                    with_regression_stream(
                        Body,
                        #{model => <<"fake">>, input => <<"fake">>},
                        #{stream_limits => #{snapshot_bytes => Boundary + Delta}},
                        fun(S) ->
                            Result = openai_responses_stream:get_final_response(S),
                            case {Delta, Outcome} of
                                {0, completed} ->
                                    ?assertMatch({ok, _}, Result);
                                {0, unfinished} ->
                                    ?assertMatch(
                                        {error, #{kind := response_not_completed}}, Result
                                    );
                                {-1, _} ->
                                    ?assertMatch({error, #{kind := stream_limit_exceeded}}, Result)
                            end
                        end
                    )
                end,
                [0, -1]
            )
        end,
        Cases
    ),
    with_regression_stream(
        iolist_to_binary([event(Created), event(Complete)]),
        #{model => <<"fake">>, input => <<"fake">>},
        #{stream_limits => #{snapshot_bytes => 100}},
        fun(S) ->
            ?assertMatch(
                {error, #{kind := stream_limit_exceeded}},
                openai_responses_stream:get_final_response(S)
            )
        end
    ).

cursor_protocol(_) ->
    R = #{<<"id">> => <<"fixture">>, <<"output">> => []},
    Created = #{
        <<"type">> => <<"response.created">>, <<"sequence_number">> => 0, <<"response">> => R
    },
    lists:foreach(
        fun(Value) ->
            E =
                case Value of
                    missing -> #{<<"type">> => <<"future.unknown">>};
                    _ -> #{<<"type">> => <<"future.unknown">>, <<"sequence_number">> => Value}
                end,
            Body = iolist_to_binary([event(Created), event(E)]),
            with_regression_stream(
                Body, #{response_id => <<"fixture">>, starting_after => 0}, #{}, fun(S) ->
                    ?assertMatch({error, #{kind := invalid_response}}, openai_stream:next(S)),
                    ?assertEqual(eos, openai_stream:next(S)),
                    ?assertMatch(
                        {error, #{kind := response_not_completed}},
                        openai_responses_stream:get_final_response(S)
                    )
                end
            )
        end,
        [missing, null, <<"1">>, 1.5, true, [], #{}]
    ),
    with_regression_stream(
        iolist_to_binary([
            event(Created),
            event(#{
                <<"type">> => <<"future.unknown">>,
                <<"sequence_number">> => 1
            })
        ]),
        #{response_id => <<"fixture">>, starting_after => 0},
        #{},
        fun(S) ->
            ?assertMatch({ok, #{<<"sequence_number">> := 1}}, openai_stream:next(S))
        end
    ).

with_regression_stream(Body, Params, Options, Fun) ->
    Reply = #{
        response => #{
            status => 200, headers => #{<<"content-type">> => <<"text/event-stream">>}, body => Body
        }
    },
    Path =
        case maps:is_key(response_id, Params) of
            true -> <<"/v1/responses/fixture">>;
            false -> <<"/v1/responses">>
        end,
    F = openai_https_fixture:start(#{
        routes => #{
            Path => [Reply],
            <<"/v1/neighbor">> => [
                #{
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"text/event-stream">>},
                        body => <<"data: {\"neighbor\":true}\n\n">>
                    }
                }
            ],
            <<"/v1/health">> => [
                #{
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"application/json">>},
                        body => <<"{\"ok\":true}">>
                    }
                }
            ]
        }
    }),
    {ok, C} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        max_retries => 0
    }),
    try
        {ok, Neighbor} = openai:get(C, <<"/neighbor">>, #{
            response_mode => responses, stream => true
        }),
        [Coordinator] = [P || {_, P, _, _} <- supervisor:which_children(openai_sup)],
        Before = maps:keys(maps:get(requests, sys:get_state(Coordinator))),
        {ok, S} = openai_responses:stream(C, Params, Options),
        [Request] = [
            V
         || {Ref, V} <- maps:to_list(maps:get(requests, sys:get_state(Coordinator))),
            not lists:member(Ref, Before)
        ],
        Driver = maps:get(pid, Request),
        DM = monitor(process, Driver),
        Resources = monitored(Coordinator),
        try
            Fun(S),
            ok = openai_stream:close(S),
            down(DM, Driver),
            ?assertEqual({ok, #{<<"neighbor">> => true}}, openai_stream:next(Neighbor)),
            ?assertEqual(eos, openai_stream:next(Neighbor)),
            ok = openai_stream:close(Neighbor),
            ?assertEqual(
                {ok, #{<<"ok">> => true}}, openai:get(C, <<"/health">>, #{response_mode => json})
            ),
            AllResources = Resources ++ monitored(Coordinator),
            ok = openai:close(C),
            downs(AllResources),
            ok = openai_https_fixture:assert_complete(F)
        after
            _ = openai_stream:close(S),
            _ = openai_stream:close(Neighbor)
        end
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

close_pending(Config) ->
    {ok, Heartbeat} = file:read_file(capture_path(Config, "keepalive", ".sse")),
    {ok, Structured} = file:read_file(capture_path(Config, "structured", ".sse")),
    lists:foreach(
        fun(Mode) ->
            controlled(fun(C, Coordinator) ->
                Parent = self(),
                {Owner, OM} = spawn_monitor(fun() ->
                    Format =
                        case Mode of
                            validator ->
                                #{
                                    name => <<"Answer">>,
                                    schema => #{},
                                    parse => fun(B) ->
                                        Parent ! {race_paused, self()},
                                        receive
                                            race_continue -> {ok, json:decode(B)}
                                        end
                                    end
                                };
                            _ ->
                                undefined
                        end,
                    {ok, Raw} = openai:get(C, <<"/sse">>, #{
                        response_mode => responses,
                        stream => true,
                        timeout => null,
                        total_timeout_ms => null
                    }),
                    Initial = openai_responses_stream:new(Format, []),
                    ok = openai_stream:state(Raw, Initial),
                    S = openai_stream:as_responses(Raw),
                    Parent ! {race_open, self(), S},
                    Result =
                        case Mode of
                            validator ->
                                openai_responses_stream:get_final_response(S);
                            _ ->
                                %% Deterministic checkpoint between processing the real
                                %% heartbeat and the helper's next pull. No SDK hook.
                                {ok, K} = openai_stream:raw_next(S),
                                {ok, Before} = openai_stream:state(S),
                                {ok, [], After} = openai_responses_stream:handle_event(K, Before),
                                ok = openai_stream:state(S, After),
                                Parent ! {race_paused, self()},
                                receive
                                    race_continue -> openai_stream:next(S)
                                end
                        end,
                    Kinds = [
                        race_kind(Result),
                        race_kind(openai_stream:state(S)),
                        race_kind(openai_stream:state(S, Initial)),
                        race_kind(openai_stream:metadata(S)),
                        race_kind(
                            openai_stream:fail(
                                S,
                                {error, #{
                                    kind => closed,
                                    message => <<"Stream closed">>
                                }}
                            )
                        )
                    ],
                    Parent ! {race_result, self(), Kinds},
                    receive
                        race_release -> ok
                    after 4000 -> error(owner_not_released)
                    end
                end),
                S =
                    receive
                        {race_open, Owner, Cursor} -> Cursor
                    after 2000 -> error(no_stream)
                    end,
                H = handler(),
                H !
                    {chunk,
                        case Mode of
                            validator -> Structured;
                            _ -> Heartbeat
                        end},
                chunk_sent(H),
                receive
                    {race_paused, Owner} -> ok
                after 2000 -> error(no_checkpoint)
                end,
                [Request] = maps:values(maps:get(requests, sys:get_state(Coordinator))),
                Driver = maps:get(pid, Request),
                Resources = monitored(Coordinator),
                1 = erlang:trace(Driver, true, [send, 'receive']),
                ok = sys:suspend(Coordinator),
                try
                    %% Withhold the real correlated cleanup acknowledgement. For
                    %% natural_end, close also overtakes a pending fin/checkin.
                    case Mode of
                        natural_end ->
                            %% Resume a real pull so Gun grants credit and observes
                            %% fin; otherwise flow control correctly leaves it unread.
                            Owner ! race_continue,
                            H ! {finish, <<>>},
                            receive
                                {trace, Driver, send, {'$gen_call', _, {checkin, _, _, _}},
                                    Coordinator} ->
                                    ok
                            after 2000 -> error(no_fin_checkin)
                            end;
                        _ ->
                            ok
                    end,
                    {Closer, CM} = spawn_monitor(fun() ->
                        Parent ! {race_close, self(), openai_stream:close(S)}
                    end),
                    receive
                        {trace, Driver, send, {'$gen_call', _, {cancel, _, _}}, Coordinator} -> ok
                    after 2000 -> error(close_not_accepted)
                    end,
                    {Other, XM} = spawn_monitor(fun() ->
                        Parent ! {race_close, self(), openai_stream:close(S)}
                    end),
                    receive
                        {trace, Driver, 'receive', {'$gen_call', {Other, _}, {sse, _, close}}} -> ok
                    after 2000 -> error(second_close_not_accepted)
                    end,
                    case Mode of
                        natural_end -> ok;
                        _ -> Owner ! race_continue
                    end,
                    receive
                        {race_result, Owner, Kinds} ->
                            ?assertEqual([closed, closed, closed, closed, closed], Kinds)
                    after 2000 -> error(no_closed_result)
                    end,
                    ?assert(is_process_alive(Driver)),
                    receive
                        {race_close, _, _} -> error(close_replied_before_cleanup)
                    after 0 -> ok
                    end,
                    ok = sys:resume(Coordinator),
                    receive
                        {race_close, Closer, R1} -> ?assertEqual(ok, R1)
                    after 3000 -> error(no_first_close_result)
                    end,
                    receive
                        {race_close, Other, R2} -> ?assertEqual(ok, R2)
                    after 3000 -> error(no_second_close_result)
                    end,
                    down(CM, Closer),
                    down(XM, Other),
                    downs(Resources),
                    Owner ! race_release,
                    down(OM, Owner),
                    ok = openai:close(C)
                after
                    _ =
                        try
                            sys:resume(Coordinator)
                        catch
                            exit:_ -> ok
                        end,
                    _ =
                        try
                            erlang:trace(Driver, false, [send, 'receive'])
                        catch
                            error:badarg -> ok
                        end,
                    Owner ! race_continue,
                    Owner ! race_release,
                    _ = openai_stream:close(S)
                end
            end)
        end,
        [heartbeat, natural_end, validator]
    ).

race_kind({error, #{kind := Kind}}) ->
    Kind;
race_kind(_) ->
    unexpected_success.

stream_resources() ->
    [Coordinator] = [P || {_, P, _, _} <- supervisor:which_children(openai_sup)],
    monitored(Coordinator).

collect(S, Acc) ->
    case openai_stream:next(S) of
        {ok, E} -> collect(S, [E | Acc]);
        eos -> lists:reverse(Acc)
    end.

event(E) ->
    [<<"data: ">>, json:encode(E), <<"\n\n">>].

drain(S) ->
    case openai_stream:next(S) of
        {ok, _} -> drain(S);
        eos -> ok
    end.

%% External pinned fixture names stay unchanged; translate only the selector.
reference_option(<<"exclude_none">>) ->
    exclude_null;
reference_option(K) ->
    binary_to_existing_atom(K).
