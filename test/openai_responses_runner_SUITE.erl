%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_runner_SUITE).

-moduledoc "Foreground Responses runner, owner-bound pull edits and explicit callback effects over local HTTPS fixtures. No cloud, browser, shell, device or native backend is used.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    run_callbacks/1,
    pull_edits/1,
    validation/1,
    ledger/1,
    cancellation/1,
    independent_calls/1,
    stream/1,
    ownership/1,
    reference/1,
    eager_execution/1,
    worker_draining/1,
    mcp_approval/1,
    invalid_ledger_inputs/1,
    api_failures/1,
    partial_outputs/1,
    cancellation_isolation/1,
    retry_cancellation/1,
    parsed_contract/1,
    native_fallback/1,
    cancellation_closes_client/1
]).

all() ->
    [
        reference,
        run_callbacks,
        pull_edits,
        validation,
        ledger,
        cancellation,
        independent_calls,
        stream,
        ownership,
        eager_execution,
        worker_draining,
        mcp_approval,
        invalid_ledger_inputs,
        api_failures,
        partial_outputs,
        cancellation_isolation,
        retry_cancellation,
        parsed_contract,
        native_fallback,
        cancellation_closes_client
    ].

suite() ->
    [{timetrap, {seconds, 60}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "Actual public Erlang requests match unmodified pinned sync/async ordinary and SSE runners on the same states, callback arguments and final text; transport uses only fake-key loopback HTTPS.".
reference(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "reference.json")
    ),
    lists:foreach(
        fun(Row) ->
            Streaming = maps:get(<<"mode">>, Row) =:= <<"stream">>,
            Responses = [response([call(<<"a">>, <<"echo">>)]), response([message()])],
            Steps = [
                case Streaming of
                    false -> json_step(Response);
                    true -> sse_step(Response)
                end
             || Response <- Responses
            ],
            with_steps(Steps, fun(Client, Fixture) ->
                Tag = make_ref(),
                {ok, Function} = registration(
                    fun(Arguments) ->
                        self() ! {Tag, Arguments},
                        <<"done">>
                    end,
                    #{}
                ),
                {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Function]}),
                {ok, Result} = openai_responses_runner:run(
                    Runner, #{model => <<"fixture">>, input => <<"hello">>}, #{stream => Streaming}
                ),
                Requests = [
                    receive
                        {fixture_request, _, Info} -> json:decode(maps:get(body, Info))
                    end
                 || _ <- Steps
                ],
                ?assertEqual(maps:get(<<"requests">>, Row), Requests),
                ?assertEqual(maps:get(<<"actions">>, Row), checkpoints(Tag, [])),
                ?assertEqual(maps:get(<<"output_text">>, Row), openai_response:output_text(Result)),
                {ok, #{status := closed}} = openai_responses_runner:close(Runner),
                ok = openai_https_fixture:assert_complete(Fixture)
            end)
        end,
        maps:get(<<"rows">>, json:decode(Bytes))
    ).

-doc "Registered callbacks are invoked once, outputs preserve call IDs and request history, idempotency rotates only between model requests, and final buffered Responses survive close.".
run_callbacks(_) ->
    with([response([call(<<"a">>, <<"echo">>)]), response([message()])], fun(Client, Fixture) ->
        Tag = make_ref(),
        {ok, Function} = registration(
            fun(Arguments) ->
                self() ! {Tag, Arguments},
                <<"done">>
            end,
            #{}
        ),
        {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Function]}),
        {ok, Response} = openai_responses_runner:run(
            Runner, #{model => <<"fixture">>, input => <<"hello">>}, #{
                request_options => #{extra_headers => [{<<"Idempotency-Key">>, <<"first">>}]}
            }
        ),
        ?assertEqual(<<"finished">>, openai_response:output_text(Response)),
        receive
            {Tag, #{<<"value">> := 1}} -> ok
        after 0 -> error(missing_callback)
        end,
        {ok, #{status := closed}} = openai_responses_runner:close(Runner),
        ?assertEqual(<<"finished">>, openai_response:output_text(Response)),
        ok = openai_https_fixture:assert_complete(Fixture)
    end).

-doc "Pull iteration delays effects until next, replaces explicit overrides, rejects stale edits and appends fresh user input at the following boundary.".
pull_edits(_) ->
    with([response([call(<<"a">>, <<"echo">>)]), response([message()])], fun(Client, Fixture) ->
        {ok, Function} = registration(
            fun forbidden_callback/1,
            #{allow_output_override => true}
        ),
        {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Function]}),
        {ok, Cursor} = openai_responses_runner:iterate(Runner, #{input => <<"hello">>}, #{}),
        {ok, Turn, Next} = openai_responses_runner:next(Cursor),
        ?assertMatch({error, _}, openai_responses_runner:next(Cursor)),
        Audio = #{
            <<"type">> => <<"input_audio">>,
            <<"format">> => #{<<"type">> => <<"audio/pcm">>, <<"sample_rate">> => 8000}
        },
        Clip = fun(N) ->
            Audio#{
                <<"audio_url">> =>
                    <<"data:audio/pcm;base64,", (base64:encode(binary:copy(<<0>>, N)))/binary>>
            }
        end,
        lists:foreach(
            fun(Part) ->
                ?assertMatch(
                    {error, _},
                    openai_responses_runner:supply_outputs(Turn, [output(<<"a">>, [Part])])
                )
            end,
            [Clip(198), Clip(201), (Clip(200))#{<<"file_id">> => <<"duplicate">>}]
        ),
        ok = openai_responses_runner:supply_outputs(Turn, [output(<<"a">>, [Clip(200)])]),
        ok = openai_responses_runner:supply_outputs(Turn, [output(<<"a">>, <<"first">>)]),
        ok = openai_responses_runner:supply_outputs(Turn, [output(<<"a">>, <<"override">>)]),
        ok = openai_responses_runner:append_user_text(Turn, <<"fresh observation">>),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_responses_runner:append_user_text(Turn, <<" ">>)
        ),
        ?assertMatch({error, _}, openai_responses_runner:run(Runner, #{}, #{})),
        {ok, #{final := true}, End} = openai_responses_runner:next(Next),
        ?assertEqual(eos, openai_responses_runner:next(End)),
        ?assertMatch({error, _}, openai_responses_runner:append_user_text(Turn, <<"stale">>)),
        {ok, #{status := closed}} = openai_responses_runner:close(Runner),
        ok = openai_https_fixture:assert_complete(Fixture)
    end).

-doc "All output items are validated before any non-eager local callback; duplicate calls, unregistered names and malformed arguments retain safe partial responses without private handler data.".
validation(_) ->
    lists:foreach(
        fun(Items) ->
            with([response(Items)], fun(Client, Fixture) ->
                {ok, Function} = registration(
                    fun forbidden_callback/1,
                    #{}
                ),
                {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Function]}),
                ?assertMatch(
                    {error, #{attempted_call_ids := [], partial_responses := [_]}},
                    openai_responses_runner:run(Runner, #{input => <<"hello">>}, #{})
                ),
                {ok, #{status := closed}} = openai_responses_runner:close(Runner),
                ok = openai_https_fixture:assert_complete(Fixture)
            end)
        end,
        [
            [call(<<"a">>, <<"echo">>), call(<<"a">>, <<"echo">>)],
            [call(<<"a">>, <<"echo">>), call(<<"b">>, <<"unknown">>)],
            [(call(<<"a">>, <<"echo">>))#{<<"arguments">> := <<"not JSON">>}],
            [
                #{
                    <<"type">> => <<"current_time_reminder">>,
                    <<"id">> => <<"time">>,
                    <<"current_time">> => <<"2026-02-29T12:00:00Z">>
                },
                message()
            ],
            [
                #{
                    <<"type">> => <<"reasoning_deadline">>,
                    <<"id">> => <<"deadline">>,
                    <<"reason">> => <<"updated">>,
                    <<"deadline">> => <<"2026-02-28T24:00:00Z">>
                },
                message()
            ]
        ]
    ).

-doc "Ledger callbacks acknowledge immutable checkpoints before/after effects; pending and final snapshots cannot silently resume, save failure prevents effects, and context limits fail before HTTP.".
ledger(Config) ->
    {ok, ReferenceBytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "ledger-reference.json")
    ),
    Reference = json:decode(ReferenceBytes),
    with([response([call(<<"a">>, <<"echo">>)]), response([message()])], fun(Client, Fixture) ->
        Tag = make_ref(),
        {ok, Function} = registration(
            fun(_) ->
                <<"done">>
            end,
            #{}
        ),
        {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Function]}),
        Save = fun(Checkpoint) ->
            self() ! {Tag, Checkpoint},
            ok
        end,
        {ok, _} = openai_responses_runner:run(
            Runner, #{model => <<"fixture">>, input => <<"hello">>}, #{
                ledger => #{run_id => <<"local">>, save => Save}
            }
        ),
        Checkpoints = checkpoints(Tag, []),
        NormalizedCheckpoints = [
            maps:from_list([
                {
                    atom_to_binary(Key),
                    case Key of
                        phase -> atom_to_binary(Value);
                        _ -> Value
                    end
                }
             || {Key, Value} <- maps:to_list(Checkpoint)
            ])
         || Checkpoint <- Checkpoints
        ],
        ?assertEqual(maps:get(<<"checkpoints">>, Reference), NormalizedCheckpoints),
        Requests = [
            receive
                {fixture_request, _, Info} -> json:decode(maps:get(body, Info))
            end
         || _ <- lists:seq(1, 2)
        ],
        ?assertEqual(maps:get(<<"requests">>, Reference), Requests),
        lists:foreach(
            fun(Checkpoint) ->
                case maps:get(phase, Checkpoint) of
                    boundary ->
                        ok;
                    _ ->
                        ?assertMatch(
                            {error, _},
                            openai_responses_runner:iterate(
                                Runner,
                                #{input => <<"fresh">>},
                                #{
                                    ledger => #{
                                        run_id => <<"local">>,
                                        save => Save,
                                        resume_from => Checkpoint
                                    }
                                }
                            )
                        )
                end
            end,
            Checkpoints
        ),
        [Boundary | _] = Checkpoints,
        lists:foreach(
            fun(BadCheckpoint) ->
                ?assertMatch(
                    {error, #{
                        attempted_call_ids := [], completed_call_ids := [], returned_outputs := []
                    }},
                    openai_responses_runner:iterate(
                        Runner,
                        #{input => <<"fresh">>},
                        #{
                            ledger => #{
                                run_id => <<"local">>, save => Save, resume_from => BadCheckpoint
                            }
                        }
                    )
                )
            end,
            [
                Boundary#{attempted_call_ids => invalid, returned_call_ids => invalid},
                Boundary#{
                    history => [
                        #{
                            <<"type">> => <<"function_call_output">>,
                            <<"call_id">> => <<"fake">>,
                            <<"output">> => fun forbidden_callback/1
                        }
                    ]
                },
                Boundary#{
                    history => [
                        #{
                            <<"type">> => <<"function_call_output">>,
                            <<"output">> => <<"missing id">>
                        }
                    ]
                }
            ]
        ),
        ?assertMatch(
            {error, #{code := <<"context_budget_exceeded">>}},
            openai_responses_runner:run(
                Runner,
                #{input => <<"too large">>},
                #{context_budget => #{max_input_bytes => 1, max_input_images => 0}}
            )
        ),
        ?assertMatch(
            {error, #{code := <<"ledger_failed">>}},
            openai_responses_runner:run(
                Runner,
                #{input => <<"hello">>},
                #{
                    ledger => #{
                        run_id => <<"local">>,
                        save => fun forbidden_callback/1
                    }
                }
            )
        ),
        {ok, #{status := closed}} = openai_responses_runner:close(Runner),
        ok = openai_https_fixture:assert_complete(Fixture)
    end).

-doc "Cancelling an idle cursor causes no new HTTP or callback; the admitted run is released on advancement and an independent neighboring request remains usable.".
cancellation(_) ->
    with([response([message()])], fun(Client, Fixture) ->
        {ok, Runner} = openai_responses_runner:new(Client, #{}),
        {ok, Cursor} = openai_responses_runner:iterate(Runner, #{input => <<"hello">>}, #{}),
        ok = openai_responses_runner:cancel(Cursor),
        ?assertMatch({error, #{kind := cancelled}}, openai_responses_runner:next(Cursor)),
        ?assertMatch({ok, _}, openai_responses_runner:run(Runner, #{input => <<"neighbor">>}, #{})),
        {ok, #{status := closed}} = openai_responses_runner:close(Runner),
        ok = openai_https_fixture:assert_complete(Fixture)
    end).

-doc "Independent registered functions run concurrently within the configured bound; all workers settle, wire output ordering follows calls, and no lifecycle monitors survive final completion.".
independent_calls(_) ->
    with(
        [response([call(<<"a">>, <<"echo">>), call(<<"b">>, <<"echo">>)]), response([message()])],
        fun(Client, Fixture) ->
            Parent = self(),
            Tag = make_ref(),
            Controller = spawn(fun() ->
                receive
                    {Tag, First} ->
                        receive
                            {Tag, Second} ->
                                First ! {Tag, go},
                                Second ! {Tag, go}
                        end
                end
            end),
            {ok, Function} = registration(
                fun(_) ->
                    Controller ! {Tag, self()},
                    receive
                        {Tag, go} -> ok
                    end,
                    Parent ! {Tag, done},
                    <<"done">>
                end,
                #{independent => true}
            ),
            {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Function]}),
            ?assertMatch(
                {ok, _},
                openai_responses_runner:run(Runner, #{input => <<"hello">>}, #{
                    max_concurrent_calls => 2
                })
            ),
            receive
                {Tag, done} -> ok
            end,
            receive
                {Tag, done} -> ok
            end,
            {ok, #{status := closed}} = openai_responses_runner:close(Runner),
            ok = openai_https_fixture:assert_complete(Fixture)
        end
    ).

-doc "SSE accumulation yields immutable final Responses with observed events and confirmed Stream release; no WebSocket or extra model request is introduced.".
stream(_) ->
    Data = response([message()]),
    Events = [
        #{
            <<"type">> => <<"response.created">>,
            <<"sequence_number">> => 0,
            <<"response">> => Data#{<<"status">> := <<"in_progress">>, <<"output">> := []}
        },
        #{
            <<"type">> => <<"response.completed">>,
            <<"sequence_number">> => 1,
            <<"response">> => Data
        }
    ],
    Wire = iolist_to_binary([
        [<<"event: ">>, maps:get(<<"type">>, Event), <<"\ndata: ">>, json:encode(Event), <<"\n\n">>]
     || Event <- Events
    ]),
    with_steps(
        [
            #{
                response => #{
                    status => 200,
                    headers => #{<<"content-type">> => <<"text/event-stream">>},
                    body => Wire
                }
            }
        ],
        fun(Client, Fixture) ->
            Tag = make_ref(),
            {ok, Runner} = openai_responses_runner:new(Client, #{}),
            {ok, Response} = openai_responses_runner:run(
                Runner,
                #{model => <<"fixture">>, input => <<"hello">>},
                #{
                    stream => true,
                    on_event => fun(Event) ->
                        self() ! {Tag, Event}
                    end
                }
            ),
            ?assertEqual(<<"finished">>, openai_response:output_text(Response)),
            ?assert(length(checkpoints(Tag, [])) >= 2),
            {ok, #{status := closed}} = openai_responses_runner:close(Runner),
            ok = openai_https_fixture:assert_complete(Fixture)
        end
    ).

-doc "Cursor operations are owner-bound, Runner close drains admitted work, foreign toolset kinds are refused before effects, and borrowed handles remain usable.".
ownership(_) ->
    with([response([message()])], fun(Client, Fixture) ->
        {ok, Runner} = openai_responses_runner:new(Client, #{}),
        {ok, Cursor} = openai_responses_runner:iterate(Runner, #{input => <<"hello">>}, #{}),
        Parent = self(),
        Tag = make_ref(),
        spawn(fun() ->
            Parent ! {Tag, openai_responses_runner:next(Cursor)}
        end),
        receive
            {Tag, Result} -> ?assertMatch({error, _}, Result)
        end,
        lists:foreach(
            fun(Module) ->
                ?assertMatch({error, #{kind := invalid_argument}}, foreign_close(Module, Runner))
            end,
            [openai_browser_tools, openai_computer_tools, openai_decisions_runner]
        ),
        {ok, #{status := draining}} = openai_responses_runner:close(Runner),
        {ok, #{final := true}, _} = openai_responses_runner:next(Cursor),
        {ok, #{status := closed}} = openai_responses_runner:close(Runner),
        ok = openai_https_fixture:assert_complete(Fixture)
    end).

-doc "Explicit eager selection executes only a complete SSE call before yield, reconciles the final item, and reuses its receipt without a second callback when advanced.".
eager_execution(_) ->
    First = response([call(<<"a">>, <<"echo">>)]),
    Created = #{
        <<"type">> => <<"response.created">>,
        <<"sequence_number">> => 0,
        <<"response">> => First#{<<"output">> := [], <<"status">> := <<"in_progress">>}
    },
    Done = #{
        <<"type">> => <<"response.output_item.done">>,
        <<"sequence_number">> => 1,
        <<"output_index">> => 0,
        <<"item">> => call(<<"a">>, <<"echo">>)
    },
    Complete = #{
        <<"type">> => <<"response.completed">>, <<"sequence_number">> => 2, <<"response">> => First
    },
    Wire = iolist_to_binary([
        [<<"event: ">>, maps:get(<<"type">>, Event), <<"\ndata: ">>, json:encode(Event), <<"\n\n">>]
     || Event <- [Created, Done, Complete]
    ]),
    Step = #{
        response => #{
            status => 200, headers => #{<<"content-type">> => <<"text/event-stream">>}, body => Wire
        }
    },
    with_steps([Step, sse_step(response([message()]))], fun(Client, Fixture) ->
        Tag = make_ref(),
        {ok, Function} = openai_responses_runner:registered_function(
            #{
                name => <<"echo">>,
                schema => #{<<"type">> => <<"object">>},
                parse => fun(Bytes) ->
                    self() ! {Tag, parsed},
                    {ok, json:decode(Bytes)}
                end
            },
            fun(_) ->
                self() ! {Tag, called},
                <<"done">>
            end,
            #{}
        ),
        {ok, Runner} = openai_responses_runner:new(Client, #{
            functions => [Function], early_execution => #{functions => [<<"echo">>]}
        }),
        {ok, Cursor} = openai_responses_runner:iterate(
            Runner, #{model => <<"fixture">>, input => <<"hello">>}, #{
                stream => true, eager => true
            }
        ),
        {ok, #{tools_executed := true}, Next} = openai_responses_runner:next(Cursor),
        receive
            {Tag, called} -> ok
        after 0 -> error(missing_early_effect)
        end,
        {ok, #{final := true}, _} = openai_responses_runner:next(Next),
        receive
            {Tag, parsed} -> ok
        after 0 -> error(missing_parse)
        end,
        receive
            {Tag, parsed} -> error(duplicate_parse)
        after 0 -> ok
        end,
        receive
            {Tag, called} -> error(duplicate_effect)
        after 0 -> ok
        end,
        {ok, #{status := closed}} = openai_responses_runner:close(Runner),
        ok = openai_https_fixture:assert_complete(Fixture)
    end).

-doc "Cancel and owner death retain admitted independent workers until they settle. Close drains, no new model request occurs, and records are released only after worker termination.".
worker_draining(_) ->
    lists:foreach(
        fun(Action) ->
            with([response([call(<<"a">>, <<"echo">>), call(<<"b">>, <<"echo">>)])], fun(
                Client, Fixture
            ) ->
                Parent = self(),
                Tag = make_ref(),
                {ok, Function} = registration(
                    fun(_) ->
                        Parent ! {Tag, worker, self()},
                        receive
                            {Tag, continue} -> <<"done">>
                        after 2000 -> error(test_worker_not_released)
                        end
                    end,
                    #{independent => true}
                ),
                {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Function]}),
                {Owner, OwnerMonitor} = spawn_monitor(fun() ->
                    {ok, Cursor} = openai_responses_runner:iterate(
                        Runner, #{input => <<"hello">>}, #{}
                    ),
                    {ok, _, Next} = openai_responses_runner:next(Cursor),
                    Parent ! {Tag, cursor, Next},
                    receive
                        {Tag, advance} -> Parent ! {Tag, result, openai_responses_runner:next(Next)}
                    end
                end),
                try
                    Cursor =
                        receive
                            {Tag, cursor, Value} -> Value
                        end,
                    Owner ! {Tag, advance},
                    Workers = [
                        receive
                            {Tag, worker, Worker} -> Worker
                        end
                     || _ <- [1, 2]
                    ],
                    case Action of
                        cancel ->
                            ok = openai_responses_runner:cancel(Cursor);
                        owner_death ->
                            exit(Owner, kill),
                            receive
                                {'DOWN', OwnerMonitor, process, Owner, _} -> ok
                            end
                    end,
                    {ok, #{status := draining}} = openai_responses_runner:close(Runner),
                    lists:foreach(
                        fun(Worker) ->
                            Worker ! {Tag, continue}
                        end,
                        Workers
                    ),
                    case Action of
                        cancel ->
                            receive
                                {Tag, result, Result} ->
                                    ?assertMatch({error, #{kind := cancelled}}, Result)
                            end,
                            receive
                                {'DOWN', OwnerMonitor, process, Owner, normal} -> ok
                            end;
                        owner_death ->
                            ok
                    end,
                    wait_closed(Runner, 100),
                    ?assert(
                        lists:all(
                            fun(Worker) ->
                                not is_process_alive(Worker)
                            end,
                            Workers
                        )
                    ),
                    ok = openai_https_fixture:assert_complete(Fixture)
                after
                    exit(Owner, kill),
                    demonitor(OwnerMonitor, [flush])
                end
            end)
        end,
        [cancel, owner_death]
    ).

wait_closed(Runner, Remaining) ->
    case openai_responses_runner:close(Runner) of
        {ok, #{status := closed}} -> ok;
        {ok, #{status := draining}} when Remaining > 0 -> receive
            after 10 -> wait_closed(Runner, Remaining - 1)
            end;
        Other -> error({cleanup_not_confirmed, Other})
    end.

-doc "MCP approvals require a real application callback, retain the native request ID, and send explicit approve/refuse outputs only after validation; no MCP server is contacted by the SDK.".
mcp_approval(_) ->
    Approval = #{
        <<"type">> => <<"mcp_approval_request">>,
        <<"id">> => <<"approval_local">>,
        <<"name">> => <<"echo">>,
        <<"server_label">> => <<"local">>,
        <<"arguments">> => <<"{}">>
    },
    Tool = #{
        <<"type">> => <<"mcp">>,
        <<"server_label">> => <<"local">>,
        <<"server_url">> => <<"https://mcp.invalid">>,
        <<"require_approval">> => <<"always">>
    },
    lists:foreach(
        fun(Decision) ->
            Responses =
                case Decision of
                    missing -> [response([Approval])];
                    _ -> [response([Approval]), response([message()])]
                end,
            with(Responses, fun(Client, Fixture) ->
                {ok, Runner} = openai_responses_runner:new(Client, #{}),
                Options =
                    case Decision of
                        missing ->
                            #{};
                        _ ->
                            #{
                                approve_mcp => fun(Call) ->
                                    ?assertEqual(Approval, Call),
                                    Decision
                                end
                            }
                    end,
                Result = openai_responses_runner:run(
                    Runner, #{input => <<"hello">>, tools => [Tool]}, Options
                ),
                Requests = [
                    receive
                        {fixture_request, _, Info} -> Info
                    end
                 || _ <- Responses
                ],
                case Decision of
                    missing ->
                        ?assertMatch(
                            {error, #{
                                code := <<"approval_required">>,
                                unknown_call_ids := [<<"approval_local">>]
                            }},
                            Result
                        );
                    _ ->
                        ?assertMatch({ok, _}, Result),
                        Second = json:decode(maps:get(body, lists:nth(2, Requests))),
                        [Output] = [
                            Item
                         || #{<<"type">> := <<"mcp_approval_response">>} = Item <- maps:get(
                                <<"input">>, Second
                            )
                        ],
                        ?assertEqual(Decision, maps:get(<<"approve">>, Output)),
                        ?assertEqual(
                            <<"approval_local">>, maps:get(<<"approval_request_id">>, Output)
                        )
                end,
                {ok, #{status := closed}} = openai_responses_runner:close(Runner),
                ok = openai_https_fixture:assert_complete(Fixture)
            end)
        end,
        [missing, true, false]
    ).

-doc "Malformed ledger URL/query and secret descriptors fail safely before credentials, checkpoint callbacks or HTTP, and the same Runner remains reusable after invalid input.".
invalid_ledger_inputs(_) ->
    with_steps([], fun(Client, Fixture) ->
        Parent = self(),
        Tag = make_ref(),
        {ok, DerivedClient} = openai:copy(Client, #{
            api_key => fun() ->
                Parent ! {Tag, credentials},
                <<"fake">>
            end
        }),
        {ok, Runner} = openai_responses_runner:new(DerivedClient, #{}),
        Ledger = #{
            run_id => <<"local">>,
            save => fun(_) ->
                Parent ! {Tag, checkpoint},
                ok
            end
        },
        MCP = #{<<"type">> => <<"mcp">>, <<"server_label">> => <<"local">>},
        BadTools = [
            MCP#{<<"server_url">> => <<"https://[bad">>},
            MCP#{<<"server_url">> => <<"https://mcp.invalid?token=%zz">>},
            #{
                <<"type">> => <<"code_interpreter">>,
                <<"container">> => #{
                    <<"type">> => <<"auto">>,
                    <<"network_policy">> => #{
                        <<"type">> => <<"allowlist">>, <<"domain_secrets">> => [<<"invalid">>]
                    }
                }
            }
        ],
        lists:foreach(
            fun(Tool) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai_responses_runner:iterate(
                        Runner,
                        #{input => <<"hello">>, tools => [Tool]},
                        #{ledger => Ledger}
                    )
                )
            end,
            BadTools
        ),
        receive
            {Tag, _} -> error(unexpected_input_effect)
        after 0 -> ok
        end,
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            invalid_options_boundary(Runner, #{
                ledger => Ledger, request_options => #{max_retries => null}
            })
        ),
        {ok, #{status := closed}} = openai_responses_runner:close(Runner),
        ok = openai:close(DerivedClient),
        ok = openai_https_fixture:assert_complete(Fixture)
    end).

-doc "Original safe API errors, status, request ID, code and bytes survive workflow failure without a hidden HTTP retry or fabricated final Response.".
api_failures(_) ->
    Body =
        <<"{\"error\":{\"message\":\"Synthetic upstream failure\",\"code\":\"fixture_error\"}}">>,
    lists:foreach(
        fun(Status) ->
            Step = #{
                response => #{
                    status => Status,
                    headers => #{
                        <<"content-type">> => <<"application/json">>,
                        <<"x-request-id">> => <<"req_failure">>
                    },
                    body => Body
                }
            },
            with_steps([Step], fun(Client, Fixture) ->
                {ok, Runner} = openai_responses_runner:new(Client, #{}),
                {error, Error} = openai_responses_runner:run(Runner, #{input => <<"hello">>}, #{}),
                ?assertMatch(
                    #{
                        code := <<"fixture_error">>,
                        request_id := <<"req_failure">>,
                        original_result := {error, _},
                        returned_outputs := []
                    },
                    Error
                ),
                ?assertEqual(Status, maps:get(status, Error)),
                {error, Original} = maps:get(original_result, Error),
                ?assertEqual(Status, maps:get(status, Original)),
                ?assertEqual(<<"fixture_error">>, maps:get(code, Original)),
                ?assertEqual(Body, maps:get(raw_body, Original)),
                {ok, #{status := closed}} = openai_responses_runner:close(Runner),
                ok = openai_https_fixture:assert_complete(Fixture)
            end)
        end,
        [401, 500]
    ).

-doc "A failed independent peer does not discard already validated outputs: all admitted workers settle, ordered known receipts survive, and the failed effect remains unknown without callback exception data.".
partial_outputs(_) ->
    Second = (call(<<"b">>, <<"echo">>))#{<<"arguments">> := <<"{\"value\":2}">>},
    with([response([call(<<"a">>, <<"echo">>), Second])], fun(Client, Fixture) ->
        {ok, Function} = registration(
            fun(Arguments) ->
                case maps:get(<<"value">>, Arguments) of
                    1 -> <<"done">>;
                    _ -> forbidden_callback(Arguments)
                end
            end,
            #{independent => true}
        ),
        {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Function]}),
        {error, Error} = openai_responses_runner:run(Runner, #{input => <<"hello">>}, #{}),
        ?assertMatch(
            #{
                code := <<"callback_failed">>,
                attempted_call_ids := [<<"a">>, <<"b">>],
                completed_call_ids := [<<"a">>],
                unknown_call_ids := [<<"b">>]
            },
            Error
        ),
        ?assertEqual([output(<<"a">>, <<"done">>)], maps:get(returned_outputs, Error)),
        {ok, #{status := closed}} = openai_responses_runner:close(Runner),
        ok = openai_https_fixture:assert_complete(Fixture)
    end).

-doc "Cancelling a Runner's held SSE request must leave pre-existing Body and Stream requests on the same Client usable, including an unrelated Stream owned by the same caller process.".
cancellation_isolation(_) ->
    lists:foreach(
        fun(Mode) ->
            Parent = self(),
            Tag = make_ref(),
            {Controller, Monitor} = spawn_monitor(fun() ->
                isolation_controller(Parent, Tag, #{requests => 0, cancelled => false})
            end),
            Fixture = openai_https_fixture:start(#{
                observer => Controller, controlled_responses => true
            }),
            {ok, Client} = openai:new(#{
                api_key => <<"fake">>,
                trust_env => false,
                max_retries => 0,
                base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                tls => #{cacerts => maps:get(cacerts, Fixture)}
            }),
            try
                {ok, External} =
                    case Mode of
                        body ->
                            openai:get(Client, <<"/chunks">>, #{response_mode => {body, binary}});
                        stream ->
                            openai:get(Client, <<"/sse">>, #{
                                response_mode => responses, stream => true
                            })
                    end,
                try
                    receive
                        {Tag, external_ready} -> ok
                    end,
                    {ok, Runner} = openai_responses_runner:new(Client, #{}),
                    {ok, Cursor} = openai_responses_runner:iterate(
                        Runner, #{model => <<"fixture">>, input => <<"hello">>}, #{stream => true}
                    ),
                    Controller ! {Tag, cursor, Cursor},
                    Result = openai_responses_runner:next(Cursor),
                    ?assertMatch({error, #{kind := cancelled}}, Result),
                    receive
                        {Tag, cancel_ack, ok} -> ok
                    end,
                    Bytes =
                        case Mode of
                            body -> <<"external">>;
                            stream -> <<"data: {\"external\":true}\n\n">>
                        end,
                    Controller ! {Tag, finish_external, Bytes},
                    case Mode of
                        body ->
                            ?assertEqual({ok, <<"external">>}, openai_body:read(External));
                        stream ->
                            ?assertEqual(
                                {ok, #{<<"external">> => true}}, openai_stream:next(External)
                            ),
                            ?assertEqual(eos, openai_stream:next(External))
                    end,
                    {ok, #{status := closed}} = openai_responses_runner:close(Runner),
                    ?assertMatch(
                        {ok, _}, openai:get(Client, <<"/echo">>, #{response_mode => json})
                    ),
                    Controller ! {Tag, stop},
                    receive
                        {Tag, requests, 3} -> ok
                    end,
                    receive
                        {'DOWN', Monitor, process, Controller, normal} -> ok
                    end
                after
                    case Mode of
                        body -> ok = openai_body:release(External);
                        stream -> ok = openai_stream:close(External)
                    end
                end
            after
                ok = openai:close(Client),
                ok = openai_https_fixture:stop(Fixture),
                exit(Controller, kill),
                demonitor(Monitor, [flush])
            end
        end,
        [body, stream]
    ).

isolation_controller(Parent, Tag, State) ->
    Next =
        receive
            {fixture_request, _, _} ->
                State#{requests := maps:get(requests, State) + 1};
            {fixture_stream, Handler} ->
                case maps:is_key(external, State) of
                    false ->
                        Parent ! {Tag, external_ready},
                        State#{external => Handler};
                    true ->
                        State#{runner_handler => Handler}
                end;
            {Tag, cursor, Cursor} ->
                State#{cursor => Cursor};
            {Tag, finish_external, Bytes} ->
                maps:get(external, State) ! {finish, Bytes},
                State;
            {Tag, stop} ->
                State#{stop => true}
        after 5000 -> error(isolation_controller_timeout)
        end,
    Checked =
        case
            {
                maps:get(cancelled, Next),
                maps:is_key(cursor, Next),
                maps:is_key(runner_handler, Next)
            }
        of
            {false, true, true} ->
                Reply = openai_responses_runner:cancel(maps:get(cursor, Next)),
                Parent ! {Tag, cancel_ack, Reply},
                Next#{cancelled := true};
            _ ->
                Next
        end,
    case maps:get(stop, Checked, false) andalso maps:get(requests, Checked) =:= 3 of
        true ->
            Parent ! {Tag, requests, 3},
            ok;
        false ->
            isolation_controller(Parent, Tag, Checked)
    end.

-doc "Runner forces its internal parsed contract over Client and per-request raw markers, in both buffered and SSE modes; the effective request omits the marker and the Runner remains reusable.".
parsed_contract(_) ->
    lists:foreach(
        fun({Source, Streaming}) ->
            Step =
                case Streaming of
                    false -> json_step(response([message()]));
                    true -> sse_step(response([message()]))
                end,
            with_steps([Step, Step], fun(Client, Fixture) ->
                Header = [{<<"X-Stainless-Raw-Response">>, <<"true">>}],
                {ok, DerivedClient} = openai:copy(
                    Client,
                    case Source of
                        client -> #{default_headers => Header};
                        request -> #{}
                    end
                ),
                {ok, Runner} = openai_responses_runner:new(DerivedClient, #{}),
                Options = #{
                    stream => Streaming,
                    request_options =>
                        case Source of
                            client -> #{};
                            request -> #{extra_headers => Header}
                        end
                },
                try
                    lists:foreach(
                        fun(_) ->
                            {ok, Response} = openai_responses_runner:run(
                                Runner, #{input => <<"hello">>}, Options
                            ),
                            ?assertEqual(<<"finished">>, openai_response:output_text(Response)),
                            receive
                                {fixture_request, _, Info} ->
                                    ?assertEqual(
                                        false,
                                        maps:is_key(
                                            <<"x-stainless-raw-response">>, maps:get(headers, Info)
                                        )
                                    )
                            end
                        end,
                        [1, 2]
                    ),
                    {ok, #{status := closed}} = openai_responses_runner:close(Runner),
                    ok = openai_https_fixture:assert_complete(Fixture)
                after
                    ok = openai:close(DerivedClient)
                end
            end)
        end,
        [{client, false}, {request, false}, {client, true}, {request, true}]
    ).

-doc "Successful scalar, null and list JSON fallbacks return structured invalid_response and release cursor admission; the same Runner then completes a normal request and closes.".
native_fallback(_) ->
    lists:foreach(
        fun(Value) ->
            with([Value, response([message()])], fun(Client, Fixture) ->
                {ok, Runner} = openai_responses_runner:new(Client, #{}),
                ?assertMatch(
                    {error, #{kind := invalid_response}},
                    openai_responses_runner:run(Runner, #{input => <<"hello">>}, #{})
                ),
                {ok, Response} = openai_responses_runner:run(
                    Runner, #{input => <<"neighbor">>}, #{}
                ),
                ?assertEqual(<<"finished">>, openai_response:output_text(Response)),
                {ok, #{status := closed}} = openai_responses_runner:close(Runner),
                ok = openai_https_fixture:assert_complete(Fixture)
            end)
        end,
        [42, <<"scalar">>, false, null, [], [#{<<"value">> => 1}]]
    ).

-doc "A retry observer signals the owner predicate. Cancellation or a failing predicate prevents any second send.".
retry_cancellation(_) ->
    Step = #{
        response => #{
            status => 500,
            headers => #{<<"retry-after-ms">> => <<"1">>},
            body => <<"{}">>
        }
    },
    lists:foreach(
        fun(Stop) ->
            with_steps([Step], fun(Client, Fixture) ->
                Owner = self(),
                Ref = make_ref(),
                {ok, Copy} = openai:copy(Client, #{
                    max_retries => 1,
                    on_retry => fun(_) -> Owner ! {retry, Ref} end
                }),
                {ok, Runner} = openai_responses_runner:new(Copy, #{}),
                Predicate = fun() ->
                    receive
                        {retry, Ref} ->
                            Owner ! {checked, Ref, self()},
                            Stop()
                    after 0 -> false
                    end
                end,
                ?assertMatch(
                    {error, #{kind := cancelled, returned_outputs := []}},
                    openai_responses_runner:run(Runner, #{input => <<"hello">>}, #{
                        cancelled => Predicate
                    })
                ),
                receive
                    {checked, Ref, Owner} -> ok
                after 0 -> error(missing_retry_check)
                end,
                ok = openai_https_fixture:assert_complete(Fixture),
                {ok, #{status := closed}} = openai_responses_runner:close(Runner)
            end)
        end,
        [fun() -> true end, fun failing_predicate/0]
    ).

-spec failing_predicate() -> no_return().
failing_predicate() ->
    error(private_predicate_failure).

-doc "Closing Client from cancelled/0 immediately before the tool callback prevents that callback, even when cancelled/0 returns false; no second HTTP call is made.".
cancellation_closes_client(_) ->
    with([response([call(<<"a">>, <<"echo">>)])], fun(Client, Fixture) ->
        Tag = make_ref(),
        {ok, Function} = registration(
            fun(_) ->
                self() ! {Tag, forbidden_tool},
                <<"done">>
            end,
            #{}
        ),
        {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Function]}),
        put(runner_close_check, inactive),
        Cancelled = fun() ->
            case get(runner_close_check) of
                inactive ->
                    ok;
                Count ->
                    put(runner_close_check, Count + 1),
                    case Count of
                        2 -> ok = openai:close(Client);
                        _ -> ok
                    end
            end,
            false
        end,
        try
            {ok, Cursor} = openai_responses_runner:iterate(Runner, #{input => <<"hello">>}, #{
                cancelled => Cancelled
            }),
            {ok, _, Next} = openai_responses_runner:next(Cursor),
            put(runner_close_check, 0),
            ?assertMatch({error, #{kind := cancelled}}, openai_responses_runner:next(Next)),
            ?assertEqual(3, get(runner_close_check)),
            receive
                {Tag, forbidden_tool} -> error(tool_executed_after_close)
            after 0 -> ok
            end,
            ok = openai_https_fixture:assert_complete(Fixture)
        after
            erase(runner_close_check)
        end
    end).

registration(Handler, Options) ->
    openai_responses_runner:registered_function(
        #{
            <<"type">> => <<"function">>,
            <<"name">> => <<"echo">>,
            <<"parameters">> => #{<<"type">> => <<"object">>}
        },
        Handler,
        Options
    ).

call(ID, Name) ->
    #{
        <<"type">> => <<"function_call">>,
        <<"id">> => <<"item_", ID/binary>>,
        <<"call_id">> => ID,
        <<"name">> => Name,
        <<"arguments">> => <<"{\"value\":1}">>,
        <<"status">> => <<"completed">>
    }.

output(ID, Value) ->
    #{<<"type">> => <<"function_call_output">>, <<"call_id">> => ID, <<"output">> => Value}.

message() ->
    #{
        <<"type">> => <<"message">>,
        <<"id">> => <<"message_fixture">>,
        <<"role">> => <<"assistant">>,
        <<"status">> => <<"completed">>,
        <<"content">> => [
            #{
                <<"type">> => <<"output_text">>,
                <<"text">> => <<"finished">>,
                <<"annotations">> => []
            }
        ]
    }.

response(Items) ->
    #{
        <<"id">> => <<"resp_fixture">>,
        <<"object">> => <<"response">>,
        <<"status">> => <<"completed">>,
        <<"output">> => Items
    }.

with(Responses, Action) ->
    with_steps(
        [
            #{
                response => #{
                    status => 200,
                    headers => #{
                        <<"content-type">> => <<"application/json">>,
                        <<"x-request-id">> => <<"req_runner">>
                    },
                    body => iolist_to_binary(json:encode(Response))
                }
            }
         || Response <- Responses
        ],
        Action
    ).

with_steps(Steps, Action) ->
    Fixture = openai_https_fixture:start(#{
        observer => self(), routes => #{<<"/v1/responses">> => Steps}
    }),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    try
        Action(Client, Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

checkpoints(Tag, Acc) ->
    receive
        {Tag, Item} -> checkpoints(Tag, Acc ++ [Item])
    after 0 -> Acc
    end.

foreign_close(Module, Handle) ->
    apply(Module, close, [Handle]).

%% Negative boundary inputs deliberately lie outside the public options type.
invalid_options_boundary(Runner, Options) ->
    erlang:apply(openai_responses_runner, iterate, [Runner, #{input => <<"hello">>}, Options]).

-spec forbidden_callback(map()) -> no_return().
forbidden_callback(_) ->
    error(private_callback_failure).

json_step(Response) ->
    #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => iolist_to_binary(json:encode(Response))
        }
    }.

sse_step(Response) ->
    Events = [
        #{
            <<"type">> => <<"response.created">>,
            <<"sequence_number">> => 0,
            <<"response">> => Response#{<<"status">> := <<"in_progress">>, <<"output">> := []}
        },
        #{
            <<"type">> => <<"response.completed">>,
            <<"sequence_number">> => 1,
            <<"response">> => Response
        }
    ],
    Wire = iolist_to_binary([
        [<<"event: ">>, maps:get(<<"type">>, Event), <<"\ndata: ">>, json:encode(Event), <<"\n\n">>]
     || Event <- Events
    ]),
    #{
        response => #{
            status => 200, headers => #{<<"content-type">> => <<"text/event-stream">>}, body => Wire
        }
    }.
