%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_decisions_runner_SUITE).

-moduledoc "Public openai_decisions_runner new/run/close contracts, local callback admission and controlled Decisions HTTP results. No cloud or model inference; callbacks are borrowed test functions and all owned fixtures/Clients are closed.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([diagnostic_traces/1]).
-export([
    decisions_handle_kind/1,
    decisions_lifecycle/1,
    decisions_busy_close/1,
    decisions_http/1,
    decisions_client_close/1,
    decisions_registry_release/1
]).

all() ->
    [
        diagnostic_traces,
        decisions_handle_kind,
        decisions_lifecycle,
        decisions_busy_close,
        decisions_http,
        decisions_client_close,
        decisions_registry_release
    ].

suite() ->
    [{timetrap, {seconds, 60}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "Decisions diagnostics match pinned sync/async all-done verification without HTTP, expose only numeric usage and ignore observer return/exception without changing lifecycle.".
diagnostic_traces(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "diagnostics-reference.json")
    ),
    Reference = json:decode(Bytes),
    Tag = make_ref(),
    {ok, Client} = openai:new(#{
        api_key => fun private_handler_failure/0,
        trust_env => false
    }),
    {ok, Runner} = openai_decisions_runner:new(Client, #{
        observe => fun() ->
            <<"state">>
        end,
        candidates => fun(_) ->
            [#{id => <<"done">>, description => <<"Finished">>, done => true}]
        end,
        verify => fun(_) ->
            true
        end
    }),
    try
        {ok, #{status := verified}} = openai_decisions_runner:run(
            Runner,
            #{model => <<"fixture">>, input => <<"Finish">>},
            #{
                on_diagnostic => fun(Event) ->
                    self() ! {Tag, Event},
                    case maps:get(reason, Event) of
                        completed -> private_handler_failure();
                        _ -> ignored
                    end
                end
            }
        ),
        Events = diagnostic_events(Tag, []),
        ?assertEqual(maps:get(<<"decisions_verified">>, Reference), [
            normalize_diagnostic(Event)
         || Event <- Events
        ]),
        Snapshot = make_ref(),
        openai_tool_diagnostics:emit(
            fun(Event) ->
                self() ! {Snapshot, Event}
            end,
            #{
                api => decisions,
                stage => request,
                reason => completed,
                usage => #{
                    <<"input_tokens">> => 1,
                    <<"output_tokens">> => 2,
                    <<"total_tokens">> => 3,
                    <<"private">> => self()
                },
                private => self()
            },
            erlang:monotonic_time(microsecond)
        ),
        [Safe] = diagnostic_events(Snapshot, []),
        ?assertNot(maps:is_key(private, Safe)),
        ?assertEqual(
            #{input_tokens => 1, output_tokens => 2, total_tokens => 3}, maps:get(usage, Safe)
        )
    after
        _ = openai_decisions_runner:close(Runner),
        ok = openai:close(Client)
    end.

diagnostic_events(Tag, Acc) ->
    receive
        {Tag, Event} -> diagnostic_events(Tag, [Event | Acc])
    after 0 -> lists:reverse(Acc)
    end.

normalize_diagnostic(Event) ->
    maps:from_list([
        {
            atom_to_binary(Key),
            case Value of
                null -> null;
                Atom when is_atom(Atom) -> atom_to_binary(Atom);
                _ -> Value
            end
        }
     || {Key, Value} <- maps:to_list(maps:remove(duration_ms, Event))
    ]).

-doc "Public Decisions runner validates local done/verification/cancellation and immutable results without HTTP; all Client resources are closed.".
decisions_lifecycle(_) ->
    Parent = self(),
    {ok, Client} = openai:new(#{
        api_key => fun() ->
            Parent ! unexpected_credentials,
            <<"fake">>
        end,
        trust_env => false
    }),
    Done = #{id => <<"done">>, description => <<"Finished">>, done => true},
    Definition = #{
        observe => fun() ->
            <<"state">>
        end,
        candidates => fun(_) ->
            [Done]
        end
    },
    Params = #{model => <<"fixture-model">>, input => <<"Complete the task">>},
    try
        {ok, Runner} = openai_decisions_runner:new(Client, Definition),
        ?assertMatch(
            {ok, #{status := unverified, decisions := []}},
            openai_decisions_runner:run(Runner, Params, #{})
        ),
        {ok, Verified} = openai_decisions_runner:new(Client, Definition#{
            verify => fun(_) ->
                true
            end
        }),
        {ok, Result} = openai_decisions_runner:run(Verified, Params, #{}),
        ?assertEqual(verified, maps:get(status, Result)),
        ?assertEqual({ok, #{status => closed}}, openai_decisions_runner:close(Verified)),
        ?assertEqual(verified, maps:get(status, Result)),
        ?assertMatch(
            {error, #{kind := closed}}, openai_decisions_runner:run(Verified, Params, #{})
        ),
        ?assertEqual({ok, #{status => closed}}, openai_decisions_runner:close(Verified)),
        {ok, Refused} = openai_decisions_runner:new(Client, Definition#{
            verify => fun(_) ->
                false
            end
        }),
        ?assertMatch(
            {error, #{code := <<"verification_failed">>, attempted_ids := [], unknown_ids := []}},
            openai_decisions_runner:run(Refused, Params, #{})
        ),
        ?assertMatch(
            {error, #{kind := cancelled}},
            openai_decisions_runner:run(Runner, Params, #{
                cancelled => fun() ->
                    true
                end
            })
        ),
        receive
            unexpected_credentials -> error(unexpected_credentials)
        after 0 -> ok
        end
    after
        ok = openai:close(Client)
    end.

-doc "Busy admission, draining close and owner death reject new runs and release records without interrupting active borrowed callbacks.".
decisions_busy_close(_) ->
    Parent = self(),
    Gate = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    Definition = #{
        observe => fun() ->
            Parent ! {Gate, self()},
            receive
                {Gate, continue} -> <<"state">>
            end
        end,
        candidates => fun(_) ->
            [#{id => <<"done">>, description => <<"Finished">>, done => true}]
        end
    },
    Params = #{model => <<"fixture-model">>, input => <<"Complete">>},
    try
        {ok, Runner} = openai_decisions_runner:new(Client, Definition),
        {Worker, Monitor} = spawn_monitor(fun() ->
            Parent ! {Gate, result, openai_decisions_runner:run(Runner, Params, #{})}
        end),
        receive
            {Gate, Worker} -> ok
        after 2000 -> error(no_callback)
        end,
        ?assertMatch({error, #{kind := busy}}, openai_decisions_runner:run(Runner, Params, #{})),
        ?assertEqual({ok, #{status => draining}}, openai_decisions_runner:close(Runner)),
        ?assertEqual({ok, #{status => draining}}, openai_decisions_runner:close(Runner)),
        Worker ! {Gate, continue},
        receive
            {Gate, result, Result} -> ?assertMatch({ok, #{status := unverified}}, Result)
        after 2000 -> error(no_result)
        end,
        receive
            {'DOWN', Monitor, process, Worker, normal} -> ok
        after 2000 -> error(no_worker_down)
        end,
        ?assertEqual({ok, #{status => closed}}, openai_decisions_runner:close(Runner)),
        ?assertMatch({error, #{kind := closed}}, openai_decisions_runner:run(Runner, Params, #{})),
        {ok, Other} = openai_decisions_runner:new(Client, Definition),
        {Owner, OwnerMonitor} = spawn_monitor(fun() ->
            openai_decisions_runner:run(Other, Params, #{})
        end),
        receive
            {Gate, Owner} -> ok
        after 2000 -> error(no_owner_callback)
        end,
        exit(Owner, kill),
        receive
            {'DOWN', OwnerMonitor, process, Owner, killed} -> ok
        after 2000 -> error(no_owner_down)
        end,
        {ok, Coordinator, _, _} = openai_client:http_target(Client),
        lifecycle_closed(Coordinator, erlang:monotonic_time(millisecond) + 2000),
        ?assertMatch({error, #{kind := closed}}, openai_decisions_runner:run(Other, Params, #{}))
    after
        ok = openai:close(Client)
    end.

-doc "A controlled Decisions endpoint checks action selection, failures, partial IDs and step keys; Client and TLS fixture are always closed.".
decisions_http(_) ->
    lists:foreach(
        fun(Outcome) ->
            Parent = self(),
            Gate = make_ref(),
            Responses =
                case Outcome of
                    complete -> [decision_body(<<"act">>), decision_body(<<"done">>)];
                    _ -> [decision_body(<<"act">>)]
                end,
            Fixture = openai_https_fixture:start(#{
                observer => self(),
                routes => #{
                    <<"/v1/decisions">> => [
                        #{
                            response => #{
                                status => 200,
                                headers => #{
                                    <<"content-type">> => <<"application/json">>,
                                    <<"x-request-id">> => <<"req_decision_runner">>
                                },
                                body => Bytes
                            }
                        }
                     || Bytes <- Responses
                    ]
                }
            }),
            {ok, Client} = decisions_client(Fixture),
            Execute =
                case Outcome of
                    fail ->
                        fun private_handler_failure/0;
                    complete ->
                        fun() ->
                            Parent ! {Gate, executed},
                            ok
                        end;
                    cancel_after_action ->
                        fun() ->
                            put(Gate, cancelled),
                            ok
                        end
                end,
            Definition = #{
                observe => fun() ->
                    <<"state">>
                end,
                candidates => fun(_) ->
                    [
                        #{id => <<"act">>, description => <<"Act once">>, execute => Execute},
                        #{id => <<"done">>, description => <<"Finished">>, done => true}
                    ]
                end,
                verify => fun(_) ->
                    true
                end
            },
            try
                {ok, Runner} = openai_decisions_runner:new(Client, Definition),
                Options0 = #{
                    request_options => #{
                        extra_headers => [{<<"Idempotency-Key">>, <<"initial-key">>}]
                    }
                },
                Options =
                    case Outcome of
                        cancel_after_action ->
                            Options0#{
                                cancelled => fun() ->
                                    get(Gate) =:= cancelled
                                end
                            };
                        _ ->
                            Options0
                    end,
                Result = openai_decisions_runner:run(
                    Runner,
                    #{model => <<"fixture-model">>, input => <<"Complete the task">>},
                    Options
                ),
                case Outcome of
                    complete ->
                        ?assertMatch(
                            {ok, #{
                                status := verified,
                                attempted_candidate_ids := [<<"act">>],
                                completed_candidate_ids := [<<"act">>]
                            }},
                            Result
                        ),
                        {ok, #{decisions := Decisions}} = Result,
                        ?assertEqual(2, length(Decisions)),
                        ?assertEqual(
                            {ok, #{status => closed}}, openai_decisions_runner:close(Runner)
                        ),
                        ?assert(is_map(openai_response:to_map(hd(Decisions)))),
                        receive
                            {Gate, executed} -> ok
                        after 2000 -> error(no_action)
                        end;
                    fail ->
                        ?assertMatch(
                            {error, #{
                                code := <<"callback_failed">>,
                                attempted_ids := [<<"act">>],
                                completed_ids := [],
                                unknown_ids := [<<"act">>],
                                partial_results := [_]
                            }},
                            Result
                        ),
                        ?assertEqual(
                            nomatch,
                            binary:match(term_to_binary(Result), <<"private-handler-state">>)
                        );
                    cancel_after_action ->
                        ?assertMatch(
                            {error, #{
                                kind := cancelled,
                                attempted_ids := [<<"act">>],
                                completed_ids := [<<"act">>],
                                unknown_ids := []
                            }},
                            Result
                        )
                end,
                Requests = [decisions_request() || _ <- Responses],
                [First | Others] = Requests,
                ?assertEqual(
                    <<"initial-key">>, maps:get(<<"idempotency-key">>, maps:get(headers, First))
                ),
                case Others of
                    [] ->
                        ok;
                    [Second] ->
                        ?assertNotEqual(
                            <<"initial-key">>,
                            maps:get(<<"idempotency-key">>, maps:get(headers, Second))
                        )
                end,
                Body = json:decode(maps:get(body, First)),
                ?assertEqual(
                    [
                        #{<<"role">> => <<"user">>, <<"content">> => <<"Complete the task">>},
                        #{<<"role">> => <<"user">>, <<"content">> => <<"state">>}
                    ],
                    maps:get(<<"input">>, Body)
                ),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                erase(Gate),
                ok = openai:close(Client),
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [complete, fail, cancel_after_action]
    ).

-doc "Client close inside observe/candidates/verify/execute prevents the next callback or HTTP step; completed actions and prior Responses remain in the closed result.".
decisions_client_close(_) ->
    lists:foreach(
        fun(Phase) ->
            Parent = self(),
            Tag = make_ref(),
            Routes =
                case Phase of
                    execute ->
                        #{
                            <<"/v1/decisions">> => [
                                #{
                                    response => #{
                                        status => 200,
                                        headers => #{<<"content-type">> => <<"application/json">>},
                                        body => decision_body(<<"act">>)
                                    }
                                }
                            ]
                        };
                    _ ->
                        #{}
                end,
            Fixture = openai_https_fixture:start(#{observer => self(), routes => Routes}),
            {ok, Client} = decisions_client(Fixture),
            Step = fun(Name) ->
                Parent ! {Tag, Name},
                case Name =:= Phase of
                    true -> ok = openai:close(Client);
                    false -> ok
                end
            end,
            Done = #{id => <<"done">>, description => <<"Complete">>, done => true},
            Definition = #{
                observe => fun() ->
                    Step(observe),
                    <<"state">>
                end,
                candidates => fun(_) ->
                    Step(candidates),
                    case Phase of
                        execute ->
                            [
                                Done,
                                #{
                                    id => <<"act">>,
                                    description => <<"Act">>,
                                    execute => fun() ->
                                        Step(execute)
                                    end
                                }
                            ];
                        _ ->
                            [Done]
                    end
                end,
                verify => fun(_) ->
                    Step(verify),
                    true
                end
            },
            try
                {ok, Runner} = openai_decisions_runner:new(Client, Definition),
                {error, Error} = openai_decisions_runner:run(
                    Runner, #{model => <<"fixture-model">>, input => <<"Finish">>}, #{}
                ),
                ?assertEqual(closed, maps:get(kind, Error)),
                Expected =
                    case Phase of
                        observe -> [observe];
                        candidates -> [observe, candidates];
                        execute -> [observe, candidates, execute];
                        verify -> [observe, candidates, observe, verify]
                    end,
                ?assertEqual(Expected, workflow_events(Tag, [])),
                case Phase of
                    execute ->
                        ?assertEqual([<<"act">>], maps:get(completed_ids, Error)),
                        ?assertEqual([], maps:get(unknown_ids, Error)),
                        [Response] = maps:get(partial_results, Error),
                        ?assert(is_map(openai_response:to_map(Response))),
                        _ = decisions_request();
                    _ ->
                        ?assertEqual([], maps:get(partial_results, Error))
                end,
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai:close(Client),
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [observe, candidates, execute, verify]
    ).

-doc "Repeated public new/run/close releases all records and monitors; stale run is closed and repeated close is idempotent without tombstones or HTTP.".
decisions_registry_release(_) ->
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    Definition = #{
        observe => fun() ->
            <<"state">>
        end,
        candidates => fun(_) ->
            [#{id => <<"done">>, description => <<"Complete">>, done => true}]
        end
    },
    Params = #{model => <<"fixture-model">>, input => <<"Finish">>},
    try
        lists:foreach(
            fun(_) ->
                {ok, Runner} = openai_decisions_runner:new(Client, Definition),
                ?assertMatch({ok, _}, openai_decisions_runner:run(Runner, Params, #{})),
                ?assertEqual({ok, #{status => closed}}, openai_decisions_runner:close(Runner)),
                ?assertEqual({ok, #{status => closed}}, openai_decisions_runner:close(Runner)),
                ?assertMatch(
                    {error, #{kind := closed}}, openai_decisions_runner:run(Runner, Params, #{})
                )
            end,
            lists:seq(1, 200)
        ),
        {ok, Coordinator, _, _} = openai_client:http_target(Client),
        #{tool_handles := #{entries := Entries, monitors := Monitors}} = sys:get_state(Coordinator),
        ?assertEqual(0, map_size(Entries)),
        ?assertEqual(0, map_size(Monitors))
    after
        ok = openai:close(Client)
    end.

lifecycle_closed(Coordinator, Deadline) ->
    #{tool_handles := #{entries := Entries, monitors := Monitors}} = sys:get_state(Coordinator),
    case map_size(Entries) =:= 0 andalso map_size(Monitors) =:= 0 of
        true ->
            ok;
        false ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            receive
            after 1 -> lifecycle_closed(Coordinator, Deadline)
            end
    end.

decision_body(Choice) ->
    iolist_to_binary(
        json:encode(#{
            <<"model">> => <<"fixture-model">>,
            <<"answers">> => [
                #{
                    <<"name">> => <<"next_action">>,
                    <<"type">> => <<"choice">>,
                    <<"choice">> => Choice,
                    <<"confidence">> => 1.0,
                    <<"probabilities">> => [#{<<"value">> => Choice, <<"probability">> => 1.0}]
                }
            ],
            <<"usage">> => #{
                <<"input_tokens">> => 1,
                <<"output_tokens">> => 1,
                <<"total_tokens">> => 2,
                <<"input_tokens_details">> => #{
                    <<"cached_tokens">> => 0, <<"cache_write_tokens">> => 0
                },
                <<"output_tokens_details">> => #{<<"reasoning_tokens">> => 0}
            }
        })
    ).

-doc "Foreign opaque handles fail with invalid_argument before callbacks/HTTP or lifecycle mutation, both ready and active; the original handle completes normally and closes with no retained records/monitors.".
decisions_handle_kind(_) ->
    Parent = self(),
    Tag = make_ref(),
    Fixture = openai_https_fixture:start(#{observer => self(), routes => #{}}),
    {ok, Client} = openai:new(#{
        api_key => fun() ->
            Parent ! {Tag, credentials},
            <<"fake">>
        end,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    {ok, Coordinator, _, _} = openai_client:http_target(Client),
    Params = #{model => <<"fixture-model">>, input => <<"Complete the task">>},
    Action = fun(_) ->
        Parent ! {Tag, admitted, self()},
        receive
            {Tag, proceed} -> ok
        end
    end,
    Driver = (maps:from_list([
        {Name, Action}
     || Name <- [click, double_click, drag, keypress, move, scroll, type, wait]
    ]))#{
        screenshot => fun() ->
            #{<<"type">> => <<"computer_screenshot">>, <<"file_id">> => <<"file_fixture">>}
        end
    },
    try
        {ok, Handle} = openai_computer_tools:new(Client, #{driver => Driver}),
        Operations = [
            {openai_decisions_runner, run, [Handle, Params, #{}]},
            {openai_decisions_runner, close, [Handle]}
        ],
        Reject = fun() ->
            Before = maps:get(tool_handles, sys:get_state(Coordinator)),
            lists:foreach(
                fun({Module, Function, Arguments}) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        boundary_call(Module, Function, Arguments)
                    ),
                    ?assertEqual(Before, maps:get(tool_handles, sys:get_state(Coordinator)))
                end,
                Operations
            ),
            ?assertEqual(#{}, maps:get(connections, sys:get_state(Coordinator))),
            receive
                {Tag, _} -> error(unexpected_handle_callback);
                {fixture_request, _, _} -> error(unexpected_handle_http)
            after 0 -> ok
            end
        end,
        Ready = maps:get(tool_handles, sys:get_state(Coordinator)),
        Reject(),
        {Worker, Monitor} = spawn_monitor(fun() ->
            Parent !
                {Tag, result,
                    openai_computer_tools:execute(
                        Handle,
                        #{
                            <<"id">> => <<"item_kind_fixture">>,
                            <<"status">> => <<"completed">>,
                            <<"type">> => <<"computer_call">>,
                            <<"call_id">> => <<"call_kind_fixture">>,
                            <<"actions">> => [#{<<"type">> => <<"wait">>}]
                        },
                        #{}
                    )}
        end),
        try
            receive
                {Tag, admitted, Worker} -> ok
            after 2000 -> error(no_original_handle_admission)
            end,
            ?assertEqual(
                1, map_size(maps:get(monitors, maps:get(tool_handles, sys:get_state(Coordinator))))
            ),
            Reject(),
            Worker ! {Tag, proceed},
            receive
                {Tag, result, Result} ->
                    ?assertMatch({ok, #{<<"call_id">> := <<"call_kind_fixture">>}}, Result)
            after 2000 -> error(no_original_handle_result)
            end,
            receive
                {'DOWN', Monitor, process, Worker, normal} -> ok
            after 2000 -> error(no_original_handle_cleanup)
            end
        after
            case is_process_alive(Worker) of
                true -> exit(Worker, kill);
                false -> ok
            end,
            demonitor(Monitor, [flush])
        end,
        ?assertEqual(Ready, maps:get(tool_handles, sys:get_state(Coordinator))),
        ?assertEqual({ok, #{status => closed}}, openai_computer_tools:close(Handle)),
        ?assertEqual(
            #{entries => #{}, monitors => #{}}, maps:get(tool_handles, sys:get_state(Coordinator))
        ),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        try
            ok = openai:close(Client)
        after
            ok = openai_https_fixture:stop(Fixture)
        end
    end.

%% Deliberately invalid opaque inputs use the same dynamic boundary pattern as
%% Client negative tests. Valid control calls remain statically typed.
boundary_call(Module, Function, Arguments) ->
    apply(Module, Function, Arguments).

decisions_client(Fixture) ->
    openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }).

decisions_request() ->
    receive
        {fixture_request, _, Request} -> Request
    after 2000 -> error(no_decisions_request)
    end.

-spec private_handler_failure() -> no_return().
private_handler_failure() ->
    error(<<"private-handler-state">>).

workflow_events(Tag, Acc) ->
    receive
        {Tag, Event} -> workflow_events(Tag, [Event | Acc])
    after 0 -> lists:reverse(Acc)
    end.
