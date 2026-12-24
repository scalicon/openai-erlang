%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_upload_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    multipart/1,
    sources/1,
    replay/1,
    nonreplay/1,
    redirects/1,
    invalid/1,
    source_failure/1,
    cancellation/1,
    signed/1,
    field_encodings/1,
    content_type_layers/1,
    reset_failure/1,
    unknown_length/1,
    live_capture/1,
    backpressure/1,
    early_upload_reply/1,
    reference_vectors/1,
    read_timeout/1,
    auth_replay/1,
    callback_refresh/1,
    file_ownership/1,
    shutdown/1,
    zero/1,
    forced_multipart/1,
    transport_retry/1
]).

all() ->
    [
        multipart,
        sources,
        replay,
        nonreplay,
        redirects,
        invalid,
        source_failure,
        cancellation,
        signed,
        field_encodings,
        content_type_layers,
        reset_failure,
        unknown_length,
        live_capture,
        backpressure,
        early_upload_reply,
        reference_vectors,
        read_timeout,
        auth_replay,
        callback_refresh,
        file_ownership,
        shutdown,
        zero,
        forced_multipart,
        transport_retry
    ].

suite() ->
    [{timetrap, {seconds, 120}}].

init_per_testcase(_, C) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    C.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

multipart(_) ->
    with([step(200)], fun(C, F) ->
        {ok, #{<<"ok">> := true}} = post(C, #{
            json => #{
                <<"tag">> => [<<"a">>, <<"b">>],
                <<"empty_first">> => [<<>>, <<"later">>],
                <<"none">> => null
            },
            files => [
                {<<"file">>, {<<"smoke.txt">>, <<"raw", 0, 255>>}},
                {<<"file">>, {null, <<"second">>, <<"application/json">>}},
                {<<"file">>, {<<"π.txt"/utf8>>, <<"unicode-name">>}}
            ]
        }),
        B = maps:get(body, observed()),
        ?assertNotEqual(nomatch, binary:match(B, <<"name=\"tag[]\"\r\n\r\na">>)),
        ?assertNotEqual(nomatch, binary:match(B, <<"name=\"tag[]\"\r\n\r\nb">>)),
        ?assertNotEqual(
            nomatch, binary:match(B, <<"filename=\"smoke.txt\"\r\nContent-Type: text/plain">>)
        ),
        ?assertNotEqual(nomatch, binary:match(B, <<"raw", 0, 255>>)),
        ?assertEqual(3, length(binary:matches(B, <<"name=\"file\"">>))),
        ?assertNotEqual(nomatch, binary:match(B, <<"filename=\"π.txt\""/utf8>>)),
        ?assertEqual(1, length(binary:matches(B, <<"name=\"empty_first[]\"">>))),
        ?assertNotEqual(nomatch, binary:match(B, <<"name=\"empty_first[]\"\r\n\r\nlater">>)),
        ?assertEqual(nomatch, binary:match(B, <<"name=\"none\"">>)),
        neighbor(C),
        ok = openai_https_fixture:assert_complete(F)
    end),
    lists:foreach(
        fun(Method) ->
            with([step(200)], fun(C, _) ->
                Fields = #{
                    files => [{<<"file">>, {<<"smoke.txt">>, <<"verb-bytes">>}}]
                },
                Result =
                    case Method of
                        request ->
                            openai:request(C, Fields#{method => post, path => <<"/upload">>}, #{
                                response_mode => json
                            });
                        _ ->
                            apply(openai, Method, [
                                C, <<"/upload">>, Fields#{response_mode => json}
                            ])
                    end,
                ?assertMatch({ok, _}, Result),
                ?assertNotEqual(
                    nomatch, binary:match(maps:get(body, observed()), <<"verb-bytes">>)
                ),
                neighbor(C)
            end)
        end,
        [request, put, patch]
    ).

sources(_) ->
    Path = filename:join(
        "_checkout/tmp", "upload-source-" ++ integer_to_list(erlang:unique_integer([positive]))
    ),
    ok = filelib:ensure_dir(Path),
    ok = file:write_file(Path, <<"SDK multipart smoke\n">>),
    try
        lists:foreach(
            fun(Source) ->
                with([step(500), step(200)], fun(C, _) ->
                    {ok, _} = post(C, #{files => [{<<"file">>, Source}], max_retries => 1}),
                    First = observed(),
                    Second = observed(),
                    ?assertEqual(maps:get(body, First), maps:get(body, Second)),
                    ?assertNotEqual(
                        nomatch,
                        binary:match(maps:get(body, Second), <<"SDK multipart smoke\n">>)
                    ),
                    neighbor(C)
                end)
            end,
            [{path, Path}, {file, Path}, {producer, producer(true, self())}]
        )
    after
        ok = file:delete(Path)
    end.

replay(_) ->
    with([step(500), step(200)], fun(C, F) ->
        {ok, _} = post(C, #{
            files => [{<<"file">>, {producer, producer(true, self())}}], max_retries => 1
        }),
        A = observed(),
        B = observed(),
        ?assertEqual(maps:get(body, A), maps:get(body, B)),
        neighbor(C),
        ok = openai_https_fixture:assert_complete(F)
    end).

nonreplay(_) ->
    with([step(500)], fun(C, F) ->
        ?assertMatch(
            {error, #{status := 500}},
            post(C, #{
                files => [{<<"file">>, {producer, producer(false, self())}}], max_retries => 2
            })
        ),
        _ = observed(),
        neighbor(C),
        ok = openai_https_fixture:assert_complete(F)
    end).

redirects(_) ->
    lists:foreach(
        fun({Code, Reset}) ->
            with(
                [
                    (step(Code))#{
                        response := #{
                            status => Code,
                            headers => #{<<"location">> => <<"/v1/target">>},
                            body => <<>>
                        }
                    }
                ],
                fun(C, _) ->
                    Result = post(C, #{files => [{<<"file">>, {producer, producer(Reset, self())}}]}),
                    _ = observed(),
                    case {Code, Reset} of
                        {307, false} ->
                            ?assertMatch({error, #{kind := body_not_replayable}}, Result);
                        _ ->
                            ?assertMatch({ok, _}, Result),
                            _ = observed()
                    end,
                    neighbor(C)
                end
            )
        end,
        [{307, false}, {307, true}, {303, false}]
    ).

invalid(_) ->
    with([], fun(C, _) ->
        lists:foreach(
            fun(Options) ->
                ?assertMatch({error, #{kind := invalid_argument}}, post(C, Options))
            end,
            [
                #{files => bad},
                #{files => [{<<"f">>, {producer, #{}}}]},
                #{
                    files => [
                        {<<"f">>, {<<"x">>, <<"b">>, <<"text/plain">>, [{<<"x">>, <<"\r\n">>}]}}
                    ]
                },
                #{files => [], body => <<"conflict">>}
            ]
        ),
        neighbor(C)
    end).

source_failure(_) ->
    lists:foreach(
        fun(What) ->
            with([], fun(C, _) ->
                P = producer(true, self()),
                Bad =
                    case What of
                        length ->
                            P#{length => 999};
                        throws ->
                            P#{
                                next := fun(S, _) ->
                                    case S of
                                        0 -> error(private_payload);
                                        _ -> {eof, S}
                                    end
                                end
                            };
                        oversized ->
                            P#{
                                next := fun(S, N) ->
                                    {ok, binary:copy(<<0>>, N + 1), S}
                                end
                            }
                    end,
                Count = atomics:new(1, []),
                {ok, D} = openai:with_options(C, #{
                    api_key => fun() ->
                        atomics:add(Count, 1, 1),
                        <<"fake">>
                    end
                }),
                ?assertMatch(
                    {error, #{kind := upload_source_failed}},
                    post(D, #{body => {producer, Bad}, max_retries => 2})
                ),
                ?assertEqual(1, atomics:get(Count, 1)),
                neighbor(C)
            end)
        end,
        [length, throws, oversized]
    ).

cancellation(_) ->
    with([], fun(C, _) ->
        Parent = self(),
        P = (producer(true, self()))#{
            open := fun() ->
                Parent ! {source_blocked, self()},
                receive
                    continue -> {ok, 0}
                end
            end
        },
        {Owner, M} = spawn_monitor(fun() ->
            Parent ! {source_result, post(C, #{body => {producer, P}, total_timeout_ms => 80})}
        end),
        Worker =
            receive
                {source_blocked, W} -> W
            after 3000 -> error(no_source_worker)
            end,
        WM = monitor(process, Worker),
        receive
            {source_result, {error, #{kind := cleanup_timeout}}} -> ok
        after 6000 -> error(no_result)
        end,
        receive
            {'DOWN', WM, process, Worker, _} -> ok
        after 1000 -> error(worker_alive)
        end,
        receive
            {'DOWN', M, process, Owner, normal} -> ok
        after 1000 -> error(owner_alive)
        end,
        neighbor(C)
    end).

signed(_) ->
    Plan = openai_upload:plan(#{body => <<"bytes">>}),
    Worker = {P, _, Tag} = openai_upload:start(Plan, true),
    receive
        {upload_ready, P, Tag, Ready} ->
            ?assertEqual(crypto:hash(sha256, <<"bytes">>), openai_upload:hash(Ready))
    after 1000 -> error(no_ready)
    end,
    ok = openai_upload:stop(Worker),
    with([step(200)], fun(C, F) ->
        {ok, Provider} = openai_providers:bedrock(#{
            region => <<"us-east-1">>,
            base_url => <<(maps:get(url, F))/binary, "v1">>,
            access_key_id => <<"AKIDEXAMPLE">>,
            secret_access_key => <<"fake-secret">>
        }),
        {ok, D} = openai:with_options(C, #{provider => Provider}),
        {ok, _} = post(D, #{body => {producer, producer(true, self())}}),
        Info = observed(),
        Headers = maps:get(headers, Info),
        ?assertMatch(<<"AWS4-HMAC-SHA256", _/binary>>, maps:get(<<"authorization">>, Headers)),
        ?assertEqual(
            string:lowercase(binary:encode_hex(crypto:hash(sha256, maps:get(body, Info)))),
            maps:get(<<"x-amz-content-sha256">>, Headers)
        ),
        neighbor(C)
    end).

field_encodings(_) ->
    Enc = [
        {<<"offer">>, <<"application/sdp">>, text},
        {<<"settings">>, <<"application/json">>, json}
    ],
    {ok, #{body := <<"v=0">>}} = openai_upload:encode_fields(
        #{<<"offer">> => <<"v=0">>, <<"settings">> => omit}, null, #{
            encodings => Enc, raw_field => <<"offer">>, files => []
        }
    ),
    {ok, #{
        files := [
            {<<"offer">>, {null, <<"v=0">>, <<"application/sdp">>}},
            {<<"settings">>, {null, <<"null">>, <<"application/json">>}}
        ]
    }} =
        openai_upload:encode_fields(#{<<"offer">> => <<"v=0">>}, #{<<"settings">> => null}, #{
            encodings => Enc, raw_field => <<"offer">>, files => []
        }),
    {ok, Params} = openai_upload:encode_fields(
        #{<<"offer">> => <<"v=0">>}, #{<<"settings">> => #{<<"nested">> => [true, null]}}, #{
            encodings => Enc, raw_field => <<"offer">>, files => []
        }
    ),
    with([step(200)], fun(C, _) ->
        {ok, _} = post(C, Params),
        B = maps:get(body, observed()),
        ?assertNotEqual(nomatch, binary:match(B, <<"{\"nested\":[true,null]}">>)),
        neighbor(C)
    end).

content_type_layers(_) ->
    lists:foreach(
        fun(Mode) ->
            with([step(200)], fun(C, _) ->
                {Client, Headers} =
                    case Mode of
                        client ->
                            {ok, D} = openai:with_options(C, #{
                                default_headers =>
                                    [
                                        {<<"Content-Type">>,
                                            <<"multipart/form-data; boundary=from-client">>}
                                    ]
                            }),
                            {D, []};
                        absent ->
                            {C, []};
                        omit ->
                            {C, [{<<"Content-Type">>, omit}]}
                    end,
                {ok, _} = post(Client, #{
                    headers => Headers,
                    json => #{<<"tag">> => <<"field">>},
                    files => [{<<"file">>, <<"bytes">>}]
                }),
                Info = observed(),
                H = maps:get(headers, Info),
                B = maps:get(body, Info),
                case Mode of
                    client ->
                        ?assertEqual(
                            <<"multipart/form-data; boundary=from-client">>,
                            maps:get(<<"content-type">>, H)
                        ),
                        ?assertNotEqual(nomatch, binary:match(B, <<"name=\"tag\"">>));
                    absent ->
                        ?assertEqual(<<"application/json">>, maps:get(<<"content-type">>, H)),
                        ?assertEqual(nomatch, binary:match(B, <<"name=\"tag\"">>));
                    omit ->
                        ?assertMatch(
                            <<"multipart/form-data; boundary=", _/binary>>,
                            maps:get(<<"content-type">>, H)
                        ),
                        ?assertEqual(nomatch, binary:match(B, <<"name=\"tag\"">>))
                end,
                neighbor(C)
            end)
        end,
        [client, absent, omit]
    ).

reset_failure(_) ->
    with([step(500)], fun(C, _) ->
        Parent = self(),
        P = (producer(true, self()))#{
            reset := fun(_) ->
                {error, private_reason, 42}
            end,
            close := fun
                (42) ->
                    Parent ! reset_state_closed,
                    ok;
                (_) ->
                    error(wrong_reset_state)
            end
        },
        ?assertMatch(
            {error, #{status := 500}}, post(C, #{body => {producer, P}, max_retries => 1})
        ),
        _ = observed(),
        receive
            reset_state_closed -> ok
        after 1000 -> error(reset_state_not_preserved)
        end,
        neighbor(C)
    end).

unknown_length(_) ->
    with([step(200)], fun(C, _) ->
        P = maps:remove(length, producer(true, self())),
        {ok, _} = post(C, #{body => {producer, P}, timeout => null, total_timeout_ms => null}),
        Info = observed(),
        ?assertEqual(<<"SDK multipart smoke\n">>, maps:get(body, Info)),
        W =
            {Pid, _, Tag} = openai_upload:start(
                openai_upload:plan(#{body => {producer, P}}), false
            ),
        receive
            {upload_ready, Pid, Tag, Ready} ->
                ?assertEqual(
                    [{<<"transfer-encoding">>, <<"chunked">>}], openai_upload:framing(Ready)
                )
        after 1000 -> error(no_unknown_length_ready)
        end,
        ok = openai_upload:stop(W),
        neighbor(C)
    end).

live_capture(Config) ->
    Data = proplists:get_value(data_dir, Config),
    Read = fun(Name) ->
        {ok, B} = file:read_file(filename:join(Data, Name ++ ".json")),
        B
    end,
    Step = fun(Status, Name) ->
        #{
            response => #{
                status => Status,
                headers => #{
                    <<"content-type">> => <<"application/json">>,
                    <<"x-request-id">> => <<"req_fixture">>
                },
                body => Read(Name)
            }
        }
    end,
    F = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/files">> => [Step(200, "curl-create")],
            <<"/v1/files/file_fixture/content">> => [Step(400, "curl-content-error")],
            <<"/v1/files/file_fixture">> => [Step(200, "curl-delete"), Step(404, "curl-absent")]
        }
    }),
    {ok, C} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        max_retries => 0
    }),
    try
        {ok, Raw} = openai:post(C, <<"/files">>, #{
            response_mode => {raw, json},
            json => #{<<"purpose">> => <<"user_data">>},
            headers => [{<<"Content-Type">>, <<"multipart/form-data">>}],
            files => [
                {<<"file">>, {<<"smoke.txt">>, <<"SDK multipart smoke\n">>, <<"text/plain">>}}
            ]
        }),
        {ok, #{<<"id">> := <<"file_fixture">>, <<"bytes">> := 20} = Value} = openai_response:parse(
            Raw
        ),
        {ok, Value} = openai_response:parse(Raw),
        ?assertMatch(
            #{status := 200, request_id := <<"req_fixture">>}, openai_response:metadata(Raw)
        ),
        {error, E} = openai:get(C, <<"/files/file_fixture/content">>, #{response_mode => binary}),
        ?assertEqual(400, maps:get(status, E)),
        ?assertEqual(Read("curl-content-error"), maps:get(raw_body, E)),
        {ok, #{<<"deleted">> := true}} = openai:delete(C, <<"/files/file_fixture">>, #{
            response_mode => json
        }),
        ?assertMatch(
            {error, #{status := 404}},
            openai:get(C, <<"/files/file_fixture">>, #{response_mode => json})
        ),
        ok = openai_https_fixture:assert_complete(F),
        ok = openai:close(C),
        {ok, Value} = openai_response:parse(Raw)
    after
        _ = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

-doc "A completed 413 takes precedence over a concurrent write to the retired Gun stream.".
early_upload_reply(_) ->
    pressure(direct, raced).

backpressure(_) ->
    lists:foreach(
        fun({Mode, Action}) ->
            pressure(Mode, Action)
        end,
        [
            {direct, drain},
            {connect, drain},
            {direct, finite},
            {connect, finite},
            {direct, owner},
            {connect, owner},
            {direct, cancel},
            {connect, cancel},
            {direct, early}
        ]
    ).

pressure(Mode, Action) ->
    {module, gun} = code:ensure_loaded(gun),
    F = openai_https_fixture:start(),
    {ok, Listen} = ssl:listen(0, [binary, {active, false}, {recbuf, 4096} | maps:get(tls, F)]),
    {ok, {_, Port}} = ssl:sockname(Listen),
    Parent = self(),
    {Receiver, RM} = spawn_monitor(fun() ->
        {ok, T} = ssl:transport_accept(Listen, 5000),
        {ok, S} = ssl:handshake(T, 5000),
        try
            pressure_headers(S, <<>>),
            Parent ! {pressure_headers, self()},
            case Action of
                raced ->
                    receive
                        send_reply -> ok
                    after 5000 -> error(no_reply_signal)
                    end,
                    ok = ssl:send(
                        S, <<"HTTP/1.1 413 Too Large\r\nContent-Length: 5\r\n\r\nearly">>
                    );
                early ->
                    ok = ssl:send(
                        S, <<"HTTP/1.1 413 Too Large\r\nContent-Length: 5\r\n\r\nearly">>
                    );
                _ ->
                    ok
            end,
            receive
                drain -> pressure_read(S, 0, crypto:hash_init(sha256), Parent)
            after 60000 -> error(no_pressure_release)
            end
        after
            ssl:close(S)
        end
    end),
    URL = iolist_to_binary(["https://localhost:", integer_to_binary(Port)]),
    Proxy =
        case Mode of
            direct -> undefined;
            connect -> openai_https_fixture:start(#{proxy => #{target => URL}})
        end,
    Options = #{
        api_key => <<"fake-test-key">>,
        base_url => URL,
        timeout => #{
            connect => 5000,
            read => 5000,
            write =>
                case Action of
                    finite -> 30000;
                    _ -> null
                end,
            pool => null
        },
        total_timeout_ms => null,
        max_retries => 0,
        tls => #{cacerts => maps:get(cacerts, F)}
    },
    Effective =
        case Proxy of
            undefined ->
                Options;
            _ ->
                Options#{
                    proxy => #{
                        url => maps:get(url, Proxy),
                        tls => #{cacerts => maps:get(cacerts, Proxy)}
                    }
                }
        end,
    {ok, C} = openai:new(Effective),
    Count = atomics:new(1, []),
    1 = erlang:trace_pattern(
        {gun, data, 4},
        [{['$1', '$2', '_', '_'], [], [{message, {{pressure_stream, '$1', '$2'}}}]}],
        [local]
    ),
    Source = #{
        open => fun() ->
            {links, [Driver]} = process_info(self(), links),
            Parent ! {pressure_worker, self(), Driver},
            1 = erlang:trace(self(), true, [call, arity, {tracer, Parent}]),
            {ok, 0}
        end,
        next => fun
            (1024, _) ->
                {eof, 1024};
            (1, Max) when Action =:= raced ->
                receive
                    continue_upload -> ok
                after 5000 -> error(no_upload_signal)
                end,
                atomics:add(Count, 1, 1),
                {ok, binary:copy(<<"x">>, Max), 2};
            (N, Max) ->
                atomics:add(Count, 1, 1),
                {ok, binary:copy(<<"x">>, Max), N + 1}
        end,
        close => fun(_) ->
            Parent ! pressure_closed,
            ok
        end,
        length => 67108864
    },
    {Owner, OM} = spawn_monitor(fun() ->
        Parent !
            {pressure_result, self(),
                openai:post(C, <<"/upload">>, #{body => {producer, Source}, response_mode => json})}
    end),
    try
        {Worker, Driver} =
            receive
                {pressure_worker, W, D} -> {W, D}
            after 5000 -> error(no_pressure_worker)
            end,
        WM = monitor(process, Worker),
        DM = monitor(process, Driver),
        receive
            {pressure_headers, Receiver} -> ok
        after 5000 -> error(no_pressure_headers)
        end,
        {Gun, Ref} =
            receive
                {trace, Worker, call, {gun, data, 4}, {pressure_stream, G, R}} -> {G, R}
            after 5000 -> error(no_pressure_send)
            end,
        GM = monitor(process, Gun),
        case Action of
            early ->
                ok;
            raced ->
                true = erlang:suspend_process(Driver),
                try
                    Receiver ! send_reply,
                    wait_pressure_message(
                        Driver, gun_data, erlang:monotonic_time(millisecond) + 5000
                    ),
                    Worker ! continue_upload,
                    wait_pressure_message(
                        Driver, upload_transport_failed, erlang:monotonic_time(millisecond) + 5000
                    )
                after
                    true = erlang:resume_process(Driver)
                end;
            _ ->
                pressure_blocked(Worker, Count)
        end,
        case Action of
            drain ->
                Receiver ! drain,
                receive
                    {pressure_result, Owner, {ok, #{<<"ok">> := true}}} -> ok
                after 30000 -> error(no_pressure_response)
                end,
                receive
                    {pressure_received, Receiver, 67108864, ExpectedHash} ->
                        ExpectedHash = pressure_hash()
                after 1000 -> error(no_pressure_bytes)
                end,
                ok;
            finite ->
                Driver !
                    {http_phase, Gun, Ref, write, start,
                        erlang:monotonic_time(millisecond) - 30001},
                receive
                    {pressure_result, Owner, Result} ->
                        ?assertMatch({error, #{kind := timeout, phase := write}}, Result)
                after 6000 -> error(no_write_timeout)
                end;
            owner ->
                exit(Owner, kill);
            cancel ->
                {ok, Co, _, _} = openai_client:http_target(C),
                [RequestRef] = maps:keys(maps:get(requests, sys:get_state(Co))),
                ok = openai_http:cancel(C, RequestRef),
                receive
                    {pressure_result, Owner, {error, #{kind := cancelled}}} -> ok
                after 1000 -> error(no_cancel_result)
                end;
            A when A =:= early; A =:= raced ->
                receive
                    {pressure_result, Owner, EarlyResult} ->
                        case EarlyResult of
                            {error, #{status := 413, raw_body := <<"early">>}} ->
                                ?assert(atomics:get(Count, 1) < 1024);
                            _ ->
                                error(
                                    {unexpected_early_response,
                                        pressure_result_summary(EarlyResult)}
                                )
                        end;
                    {'DOWN', OM, process, Owner, OwnerReason} ->
                        error({early_owner_down, pressure_exit_summary(OwnerReason)})
                after 6000 ->
                    error(
                        {no_early_response, pressure_diagnostics(C, Owner, Worker, Driver, Count)}
                    )
                end
        end,
        receive
            pressure_closed -> ok
        after 3000 -> error(no_source_close)
        end,
        receive
            {'DOWN', WM, process, Worker, _} -> ok
        after 6000 -> error(pressure_source_alive)
        end,
        receive
            {'DOWN', DM, process, Driver, _} -> ok
        after 6000 -> error(pressure_driver_alive)
        end,
        receive
            {'DOWN', OM, process, Owner, _} -> ok
        after 1000 -> error(pressure_owner_alive)
        end,
        {ok, Neighbor} = openai:with_options(C, #{base_url => maps:get(url, F), proxy => null}),
        {ok, _} = openai:get(Neighbor, <<"/v1/models">>, #{response_mode => json}),
        ok = openai:close(C),
        receive
            {'DOWN', GM, process, Gun, _} -> ok
        after 1000 -> error(pressure_gun_alive)
        end
    after
        _ = erlang:trace_pattern({gun, data, 4}, false, [local]),
        _ = openai:close(C),
        ok = ssl:close(Listen),
        exit(Receiver, kill),
        receive
            {'DOWN', RM, process, Receiver, _} -> ok
        after 1000 -> error(receiver_alive)
        end,
        case Proxy of
            undefined -> ok;
            _ -> openai_https_fixture:stop(Proxy)
        end,
        openai_https_fixture:stop(F)
    end.

wait_pressure_message(Driver, Tag, Until) ->
    {messages, Messages} = process_info(Driver, messages),
    case lists:any(fun(M) -> is_tuple(M) andalso element(1, M) =:= Tag end, Messages) of
        true ->
            ok;
        false ->
            case erlang:monotonic_time(millisecond) < Until of
                true ->
                    erlang:yield(),
                    wait_pressure_message(Driver, Tag, Until);
                false ->
                    error({missing_driver_message, Tag})
            end
    end.

%% Never include message contents, callback state, credentials or upload bytes.
pressure_result_summary({error, Error}) when is_map(Error) ->
    (maps:with([kind, phase, status], Error))#{
        raw_body_bytes => pressure_byte_size(maps:get(raw_body, Error, <<>>))
    };
pressure_result_summary({ok, Value}) ->
    #{result => ok, value_type => pressure_value_type(Value)};
pressure_result_summary(Value) ->
    #{result => unexpected, value_type => pressure_value_type(Value)}.

pressure_byte_size(Value) when is_binary(Value) -> byte_size(Value);
pressure_byte_size(Value) -> pressure_value_type(Value).

pressure_value_type(Value) when is_map(Value) -> map;
pressure_value_type(Value) when is_binary(Value) -> binary;
pressure_value_type(Value) when is_list(Value) -> list;
pressure_value_type(Value) when is_tuple(Value) -> tuple;
pressure_value_type(Value) when is_atom(Value) -> atom;
pressure_value_type(_) -> other.

pressure_exit_summary(Reason) when is_atom(Reason) -> Reason;
pressure_exit_summary(Reason) -> pressure_value_type(Reason).

pressure_diagnostics(Client, Owner, Worker, Driver, Count) ->
    #{
        owner => pressure_process(Owner),
        worker => pressure_process(Worker),
        driver => pressure_process(Driver),
        produced_chunks => atomics:get(Count, 1),
        request => pressure_request_state(Client, Driver)
    }.

pressure_process(Pid) ->
    case process_info(Pid, [status, current_function, message_queue_len, reductions]) of
        undefined -> gone;
        Info -> maps:from_list(Info)
    end.

pressure_request_state(Client, Driver) ->
    try
        {ok, Coordinator, _, _} = openai_client:http_target(Client),
        State = sys:get_state(Coordinator, 250),
        [
            maps:with([down, reported, streaming], Entry)
         || #{pid := Pid} = Entry <- maps:values(maps:get(requests, State)), Pid =:= Driver
        ]
    catch
        _:_ -> unavailable
    end.

pressure_blocked(Worker, Count) ->
    Before = atomics:get(Count, 1),
    receive
        {trace, Worker, call, {gun, data, 4}, _} -> pressure_blocked(Worker, Count)
    after 300 ->
        ?assert(Before > 0 andalso Before < 1024),
        ?assertEqual(Before, atomics:get(Count, 1)),
        {current_stacktrace, Frames} = process_info(Worker, current_stacktrace),
        ?assert(
            lists:any(
                fun({M, F, _, _}) ->
                    M =:= gen andalso F =:= do_call
                end,
                Frames
            )
        )
    end.

pressure_headers(S, B) ->
    case binary:match(B, <<"\r\n\r\n">>) of
        nomatch ->
            {ok, C} = ssl:recv(S, 1, 5000),
            pressure_headers(S, <<B/binary, C/binary>>);
        _ ->
            ok
    end.

pressure_read(S, 67108864, Hash, Parent) ->
    Parent ! {pressure_received, self(), 67108864, crypto:hash_final(Hash)},
    ssl:send(
        S,
        <<"HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 11\r\n\r\n{\"ok\":true}">>
    );
pressure_read(S, N, Hash, Parent) ->
    {ok, B} = ssl:recv(S, 0, 20000),
    pressure_read(S, N + byte_size(B), crypto:hash_update(Hash, B), Parent).

pressure_hash() ->
    crypto:hash_final(
        lists:foldl(
            fun(_, H) ->
                crypto:hash_update(H, binary:copy(<<"x">>, 65536))
            end,
            crypto:hash_init(sha256),
            lists:seq(1, 1024)
        )
    ).

reference_vectors(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "reference.json")
    ),
    Vectors = json:decode(Bytes),
    Dir = filename:join(
        "_checkout/tmp", "upload-vector-" ++ integer_to_list(erlang:unique_integer([positive]))
    ),
    Path = filename:join(Dir, "multipart-probe-input.txt"),
    ok = filelib:ensure_dir(Path),
    Payload = <<"SDK multipart smoke\n">>,
    ok = file:write_file(Path, Payload),
    try
        with([step(200) || _ <- Vectors], fun(C, _) ->
            lists:foreach(
                fun(#{<<"name">> := Name, <<"body_base64">> := Expected}) ->
                    Part =
                        case Name of
                            <<"bytes">> ->
                                Payload;
                            <<"path">> ->
                                {path, Path};
                            <<"file_like">> ->
                                {producer, producer(true, self())};
                            <<"no_filename">> ->
                                {null, Payload};
                            <<"empty_filename">> ->
                                {<<>>, Payload};
                            <<"unknown_extension">> ->
                                {<<"smoke.unknown_extension">>, Payload};
                            <<"mime_override">> ->
                                {<<"smoke.txt">>, Payload, <<"application/x-probe">>};
                            <<"part_header_override">> ->
                                {<<"smoke.txt">>, Payload, <<"text/plain">>, [
                                    {<<"content-type">>, <<"application/x-probe">>}
                                ]};
                            <<"quoted_filename">> ->
                                {<<"a\"b\rc\nd.txt">>, Payload}
                        end,
                    {ok, _} = post(C, #{
                        json => #{<<"tag">> => [<<"a">>, <<"b">>]}, files => [{<<"file">>, Part}]
                    }),
                    ?assertEqual(base64:decode(Expected), maps:get(body, observed()))
                end,
                Vectors
            ),
            neighbor(C)
        end)
    after
        ok = file:delete(Path),
        ok = file:del_dir(Dir)
    end.

read_timeout(_) ->
    F = openai_https_fixture:start(#{observer => self()}),
    {ok, C} = openai:new(#{
        api_key => <<"fake-test-key">>,
        base_url => maps:get(url, F),
        tls => #{cacerts => maps:get(cacerts, F)},
        max_retries => 0,
        total_timeout_ms => null,
        timeout => #{connect => 5000, read => 30000, write => null, pool => null}
    }),
    Parent = self(),
    {module, gun} = code:ensure_loaded(gun),
    1 = erlang:trace_pattern(
        {gun, data, 4},
        [{['$1', '$2', '_', '_'], [], [{message, {{upload_stream, '$1', '$2'}}}]}],
        [local]
    ),
    1 = erlang:trace_pattern(
        {openai_http, phase, 3}, [{[read, '_', '_'], [], [{message, read_phase}]}], [local]
    ),
    Source = (producer(true, self()))#{
        open := fun() ->
            {links, [Driver]} = process_info(self(), links),
            1 = erlang:trace(Driver, true, [call, arity, {tracer, Parent}]),
            1 = erlang:trace(self(), true, [call, arity, {tracer, Parent}]),
            Parent ! {upload_driver, self(), Driver},
            {ok, 0}
        end
    },
    {Owner, OM} = spawn_monitor(fun() ->
        Parent !
            {upload_read_result,
                openai:post(C, <<"/v1/hold">>, #{body => {producer, Source}, response_mode => json})}
    end),
    try
        {Worker, Driver} =
            receive
                {upload_driver, W, D} -> {W, D}
            after 3000 -> error(no_driver)
            end,
        WM = monitor(process, Worker),
        {Gun, Ref} =
            receive
                {trace, Worker, call, {gun, data, 4}, {upload_stream, G, R}} -> {G, R}
            after 3000 -> error(no_upload_chunk)
            end,
        receive
            {fixture_request, _, #{body := <<"SDK multipart smoke\n">>}} -> ok
        after 3000 -> error(no_complete_upload)
        end,
        receive
            {trace, Driver, call, {openai_http, phase, 3}, read_phase} -> ok
        after 3000 -> error(no_post_upload_read_timer)
        end,
        Driver ! {http_phase, Gun, Ref, read, progress, erlang:monotonic_time(millisecond) - 30001},
        receive
            {upload_read_result, Result} ->
                ?assertMatch({error, #{kind := timeout, phase := read}}, Result)
        after 6000 -> error(no_read_timeout)
        end,
        receive
            {'DOWN', WM, process, Worker, normal} -> ok
        after 1000 -> error(worker_alive)
        end,
        receive
            {'DOWN', OM, process, Owner, normal} -> ok
        after 1000 -> error(owner_alive)
        end,
        receive
            source_closed -> ok
        after 1000 -> error(no_file_close)
        end,
        {ok, _} = openai:get(C, <<"/v1/models">>, #{response_mode => json})
    after
        _ = erlang:trace_pattern({gun, data, 4}, false, [local]),
        _ = erlang:trace_pattern({openai_http, phase, 3}, false, [local]),
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

callback_refresh(_) ->
    Count = atomics:new(1, []),
    with([step(500), step(200)], fun(C, _) ->
        {ok, D} = openai:with_options(C, #{
            api_key => fun() ->
                case atomics:add_get(Count, 1, 1) of
                    1 -> <<"first">>;
                    _ -> <<"second">>
                end
            end
        }),
        {ok, _} = post(D, #{
            files => [{<<"file">>, {producer, producer(true, self())}}], max_retries => 1
        }),
        A = observed(),
        B = observed(),
        ?assertEqual(2, atomics:get(Count, 1)),
        ?assertEqual(maps:get(body, A), maps:get(body, B)),
        ?assertEqual(<<"Bearer first">>, maps:get(authorization, A)),
        ?assertEqual(<<"Bearer second">>, maps:get(authorization, B)),
        neighbor(C)
    end).

auth_replay(_) ->
    Name = "OPENAI_API_KEY",
    Previous = os:getenv(Name),
    true = os:unsetenv(Name),
    try
        lists:foreach(fun auth_case/1, [true, false])
    after
        case Previous of
            false -> os:unsetenv(Name);
            _ -> os:putenv(Name, Previous)
        end
    end.

auth_case(Replay) ->
    Token = fun(Value) ->
        #{
            response => #{
                status => 200,
                headers => #{<<"content-type">> => <<"application/json">>},
                body => iolist_to_binary(
                    json:encode(#{<<"access_token">> => Value, <<"expires_in">> => 3600})
                )
            }
        }
    end,
    Steps =
        case Replay of
            true -> [step(401), step(200)];
            false -> [step(401)]
        end,
    F = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/oauth/token">> => [Token(<<"one">>), Token(<<"two">>)],
            <<"/v1/upload">> => Steps,
            <<"/v1/neighbor">> => [step(200)]
        }
    }),
    Count = atomics:new(1, []),
    Identity = #{
        identity_provider_id => <<"idp_fake">>,
        service_account_id => <<"sa_fake">>,
        provider => #{
            token_type => jwt,
            get_token => fun() ->
                atomics:add(Count, 1, 1),
                <<"fake-subject">>
            end
        }
    },
    {ok, Auth} = openai_auth:new(Identity, #{
        token_exchange_url => <<(maps:get(url, F))/binary, "oauth/token">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        trust_env => false
    }),
    {ok, C} = openai:new(#{
        workload_identity => Auth,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        trust_env => false,
        max_retries => 0
    }),
    try
        Result = post(C, #{body => {producer, producer(Replay, self())}}),
        ?assertMatch(#{path := <<"/oauth/token">>}, observed()),
        First = observed(),
        ?assertEqual(<<"Bearer one">>, maps:get(authorization, First)),
        case Replay of
            true ->
                ?assertMatch({ok, _}, Result),
                ?assertMatch(#{path := <<"/oauth/token">>}, observed()),
                Second = observed(),
                ?assertEqual(maps:get(body, First), maps:get(body, Second)),
                ?assertEqual(<<"Bearer two">>, maps:get(authorization, Second));
            false ->
                ?assertMatch({error, #{kind := body_not_replayable}}, Result)
        end,
        {ok, _} = openai:get(C, <<"/neighbor">>, #{response_mode => json}),
        case Replay of
            false -> ?assertMatch(#{path := <<"/oauth/token">>}, observed());
            true -> ok
        end,
        ?assertEqual(<<"Bearer two">>, maps:get(authorization, observed())),
        ?assertEqual(2, atomics:get(Count, 1)),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai:close(C),
        ok = openai_auth:close(Auth),
        ok = openai_https_fixture:stop(F)
    end.

file_ownership(_) ->
    Dir = filename:join(
        "_checkout/tmp", "upload-owned-" ++ integer_to_list(erlang:unique_integer([positive]))
    ),
    Path = filename:join(Dir, "owned.txt"),
    Old = filename:join(Dir, "original.txt"),
    ok = filelib:ensure_dir(Path),
    try
        lists:foreach(
            fun(Tag) ->
                ok = file:write_file(Path, <<"original">>),
                with([step(200)], fun(C, _) ->
                    Parent = self(),
                    Gate = #{
                        open => fun() ->
                            Parent ! {owned_prepared, self()},
                            receive
                                resume -> {ok, 0}
                            end
                        end,
                        next => fun(S, _) ->
                            {eof, S}
                        end,
                        close => fun(_) ->
                            ok
                        end,
                        length => 0
                    },
                    {module, file} = code:ensure_loaded(file),
                    _ = erlang:trace_pattern({file, close, 1}, [{'_', [], [{return_trace}]}], [
                        local
                    ]),
                    {Owner, OM} = spawn_monitor(fun() ->
                        receive
                            go -> ok
                        end,
                        Parent !
                            {owned_result,
                                post(C, #{
                                    files => [
                                        {<<"file">>, {Tag, Path}}, {<<"gate">>, {producer, Gate}}
                                    ]
                                })}
                    end),
                    1 = erlang:trace(Owner, true, [call, arity, set_on_spawn, {tracer, Parent}]),
                    Owner ! go,
                    Worker =
                        receive
                            {owned_prepared, W} -> W
                        after 3000 -> error(no_open_file)
                        end,
                    WM = monitor(process, Worker),
                    try
                        ok = file:rename(Path, Old),
                        ok = file:write_file(Path, <<"replacement">>),
                        Worker ! resume,
                        receive
                            {owned_result, {ok, _}} -> ok
                        after 5000 -> error(no_owned_response)
                        end,
                        Body = maps:get(body, observed()),
                        ?assertNotEqual(nomatch, binary:match(Body, <<"original">>)),
                        ?assertEqual(nomatch, binary:match(Body, <<"replacement">>)),
                        case Tag of
                            file ->
                                receive
                                    {trace, Worker, return_from, {file, close, 1}, ok} -> ok
                                after 1000 -> error(no_explicit_file_close_ack)
                                end;
                            path ->
                                ok
                        end,
                        receive
                            {'DOWN', WM, process, Worker, normal} -> ok
                        after 1000 -> error(owned_worker_alive)
                        end,
                        receive
                            {'DOWN', OM, process, Owner, normal} -> ok
                        after 1000 -> error(owned_owner_alive)
                        end,
                        neighbor(C)
                    after
                        _ = erlang:trace_pattern({file, close, 1}, false, [local]),
                        Worker ! resume
                    end
                end),
                ok = file:delete(Path),
                ok = file:delete(Old)
            end,
            [path, file]
        )
    after
        _ = file:delete(Path),
        _ = file:delete(Old),
        _ = file:del_dir(Dir)
    end.

shutdown(_) ->
    lists:foreach(
        fun(Action) ->
            with([], fun(C, F) ->
                Parent = self(),
                P = (producer(true, self()))#{
                    open := fun() ->
                        {links, [Driver]} = process_info(self(), links),
                        Parent ! {shutdown_worker, self(), Driver},
                        receive
                            continue -> {ok, 0}
                        end
                    end
                },
                {Owner, OM} = spawn_monitor(fun() ->
                    Parent !
                        {shutdown_result,
                            post(C, #{
                                body => {producer, P}, timeout => null, total_timeout_ms => null
                            })}
                end),
                {Worker, Driver} =
                    receive
                        {shutdown_worker, W, D} -> {W, D}
                    after 3000 -> error(no_shutdown_worker)
                    end,
                WM = monitor(process, Worker),
                DM = monitor(process, Driver),
                case Action of
                    client ->
                        _ = openai:close(C),
                        ok;
                    application ->
                        ok = application:stop(openai)
                end,
                receive
                    {'DOWN', WM, process, Worker, _} -> ok
                after 6000 -> error(shutdown_worker_alive)
                end,
                receive
                    {'DOWN', DM, process, Driver, _} -> ok
                after 6000 -> error(shutdown_driver_alive)
                end,
                receive
                    {shutdown_result, {error, #{kind := Kind}}} ->
                        %% These are distinct documented shutdown outcomes, never success.
                        ?assert(lists:member(Kind, [closed, cleanup_timeout]))
                after 1000 -> error(no_safe_shutdown_result)
                end,
                receive
                    {'DOWN', OM, process, Owner, normal} -> ok
                after 1000 -> error(shutdown_owner_alive)
                end,
                true = openai:is_closed(C),
                {ok, _} = application:ensure_all_started(openai),
                {ok, Neighbor} = openai:new(#{
                    api_key => <<"fake">>,
                    base_url => <<(maps:get(url, F))/binary, "v1">>,
                    tls => #{cacerts => maps:get(cacerts, F)}
                }),
                try
                    neighbor(Neighbor)
                after
                    ok = openai:close(Neighbor)
                end
            end)
        end,
        [client, application]
    ).

zero(_) ->
    with([step(200), step(200), step(200)], fun(C, _) ->
        Empty = #{
            open => fun() ->
                {ok, 0}
            end,
            next => fun(S, _) ->
                {eof, S}
            end,
            close => fun(_) ->
                ok
            end,
            length => 0
        },
        {ok, _} = post(C, #{body => {producer, Empty}}),
        ?assertEqual(<<>>, maps:get(body, observed())),
        {ok, _} = post(C, #{files => []}),
        ?assertEqual(<<"--probe-boundary--\r\n">>, maps:get(body, observed())),
        {ok, _} = openai:get(C, <<"/upload">>, #{files => [], response_mode => json}),
        ?assertEqual(<<>>, maps:get(body, observed())),
        ?assertMatch(
            {error, #{kind := timeout, phase := write}},
            post(C, #{
                body => {producer, Empty},
                timeout => #{connect => null, read => null, write => 0, pool => null}
            })
        ),
        Count = atomics:new(1, []),
        Never = Empty#{
            open := fun() ->
                atomics:add(Count, 1, 1),
                {ok, 0}
            end
        },
        ?assertMatch(
            {error, #{kind := timeout, phase := total}},
            post(C, #{body => {producer, Never}, total_timeout_ms => 0})
        ),
        ?assertEqual(0, atomics:get(Count, 1)),
        neighbor(C)
    end).

forced_multipart(_) ->
    with([step(200), step(200), step(200), step(200)], fun(C, _) ->
        Count = atomics:new(1, []),
        SourceCount = atomics:new(1, []),
        {ok, D} = openai:with_options(C, #{
            api_key => fun() ->
                atomics:add(Count, 1, 1),
                <<"fake">>
            end
        }),
        Marker = [{<<"Content-Type">>, <<"multipart/form-data; boundary=probe-boundary">>}],
        {ok, _} = post(D, #{headers => Marker, json => #{<<"a">> => 1}}),
        ?assertNotEqual(
            nomatch, binary:match(maps:get(body, observed()), <<"name=\"a\"\r\n\r\n1">>)
        ),
        {ok, _} = post(D, #{headers => Marker}),
        ?assertEqual(<<"--probe-boundary--\r\n">>, maps:get(body, observed())),
        {ok, _} = post(D, #{headers => [], files => [], json => #{<<"a">> => 1}}),
        ?assertEqual(<<"{\"a\":1}">>, maps:get(body, observed())),
        {ok, _} = post(D, #{
            headers => [{<<"Content-Type">>, <<"multipart/form-data; boundary=\" q\"">>}],
            files => []
        }),
        ?assertEqual(<<"-- q--\r\n">>, maps:get(body, observed())),
        P = (producer(true, self()))#{
            open := fun() ->
                atomics:add(SourceCount, 1, 1),
                {ok, 0}
            end
        },
        lists:foreach(
            fun(Body) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    post(D, #{headers => Marker, body => Body})
                )
            end,
            [<<"ready bytes">>, {producer, P}]
        ),
        ?assertEqual(6, atomics:get(Count, 1)),
        ?assertEqual(0, atomics:get(SourceCount, 1)),
        neighbor(C)
    end).

transport_retry(_) ->
    lists:foreach(
        fun(Replay) ->
            F = openai_https_fixture:start(#{observer => self()}),
            Count = atomics:new(1, []),
            {ok, C} = openai:new(#{
                api_key => fun() ->
                    atomics:add(Count, 1, 1),
                    <<"fake-test-key">>
                end,
                base_url => maps:get(url, F),
                tls => #{cacerts => maps:get(cacerts, F)},
                max_retries => 1
            }),
            try
                ?assertMatch(
                    {error, #{kind := connection_error}},
                    openai:post(
                        C,
                        <<"/v1/disconnect">>,
                        #{body => {producer, producer(Replay, self())}, response_mode => json}
                    )
                ),
                N =
                    case Replay of
                        true -> 2;
                        false -> 1
                    end,
                ?assertEqual(N, atomics:get(Count, 1)),
                Requests = [observed() || _ <- lists:seq(1, N)],
                lists:foreach(
                    fun(R) ->
                        ?assertEqual(<<"SDK multipart smoke\n">>, maps:get(body, R))
                    end,
                    Requests
                ),
                receive
                    source_closed -> ok
                after 1000 -> error(no_transport_source_close)
                end,
                {ok, _} = openai:get(C, <<"/v1/models">>, #{response_mode => json}),
                _ = observed()
            after
                ok = openai:close(C),
                ok = openai_https_fixture:stop(F)
            end
        end,
        [true, false]
    ).

producer(Reset, Observer) ->
    P = #{
        open => fun() ->
            {ok, 0}
        end,
        next => fun
            (0, _) ->
                {ok, <<"SDK multipart smoke\n">>, 1};
            (1, _) ->
                {eof, 1}
        end,
        close => fun(_) ->
            Observer ! source_closed,
            ok
        end,
        length => 20
    },
    case Reset of
        true ->
            P#{
                reset => fun(_) ->
                    {ok, 0}
                end
            };
        false ->
            P
    end.

step(Status) ->
    #{
        response => #{
            status => Status,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"retry-after-ms">> => <<"1">>
            },
            body => <<"{\"ok\":true}">>
        }
    }.

with(Steps, Fun) ->
    Routes = #{<<"/v1/upload">> => Steps, <<"/v1/neighbor">> => [step(200)]},
    FinalRoutes =
        case
            lists:any(
                fun(#{response := #{status := Status}}) ->
                    lists:member(Status, [301, 302, 303, 307, 308])
                end,
                Steps
            )
        of
            true -> Routes#{<<"/v1/target">> => [step(200)]};
            false -> Routes
        end,
    F = openai_https_fixture:start(#{observer => self(), routes => FinalRoutes}),
    {ok, C} = openai:new(#{
        api_key => <<"fake-key">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        max_retries => 0
    }),
    try
        Fun(C, F)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

post(C, Opts) ->
    CT =
        case maps:is_key(files, Opts) of
            true -> <<"multipart/form-data; boundary=probe-boundary">>;
            false -> <<"application/octet-stream">>
        end,
    openai:post(
        C,
        <<"/upload">>,
        maps:merge(
            #{
                response_mode => json,
                headers => [
                    {<<"Content-Type">>, CT}
                ]
            },
            Opts
        )
    ).

neighbor(C) ->
    {ok, _} = openai:get(C, <<"/neighbor">>, #{response_mode => json}),
    ?assertMatch(#{path := <<"/v1/neighbor">>}, observed()),
    ok.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 5000 -> error(no_request)
    end.
