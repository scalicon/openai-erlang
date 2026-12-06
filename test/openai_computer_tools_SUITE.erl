%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_computer_tools_SUITE).

-moduledoc "Public openai_computer_tools new/execute/run/close contracts, explicit safety approvals and controlled Responses HTTP results. Only borrowed synthetic callbacks are used: no cloud, browser, native computer backend or device is opened.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([diagnostic_traces/1, diagnostic_cancellation/1]).
-export([
    computer_handle_kind/1,
    computer_callbacks/1,
    computer_safety_errors/1,
    computer_run/1,
    computer_selector_approval/1,
    computer_client_close/1,
    computer_close_run/1
]).

all() ->
    [
        diagnostic_traces,
        diagnostic_cancellation,
        computer_handle_kind,
        computer_callbacks,
        computer_safety_errors,
        computer_run,
        computer_selector_approval,
        computer_client_close,
        computer_close_run
    ].

suite() ->
    [{timetrap, {seconds, 60}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "Computer approval/action/screenshot diagnostics match pinned sync/async traces, including refusal and content-free detached snapshots; observer exceptions do not change execution or cleanup.".
diagnostic_traces(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "diagnostics-reference.json")
    ),
    Reference = json:decode(Bytes),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    try
        lists:foreach(
            fun(Approved) ->
                Tag = make_ref(),
                Driver = computer_driver(fun(_, _) ->
                    ok
                end),
                {ok, Toolset} = openai_computer_tools:new(Client, #{driver => Driver}),
                try
                    Result = openai_computer_tools:execute(
                        Toolset,
                        computer_call([
                            #{
                                <<"type">> => <<"click">>,
                                <<"x">> => 1,
                                <<"y">> => 2,
                                <<"button">> => <<"left">>
                            },
                            #{<<"type">> => <<"wait">>}
                        ]),
                        #{
                            before_action => fun(_) ->
                                Approved
                            end,
                            on_diagnostic => fun(Event) ->
                                self() ! {Tag, Event},
                                ignored
                            end
                        }
                    ),
                    Key =
                        case Approved of
                            true ->
                                ?assertMatch({ok, _}, Result),
                                <<"computer_approved">>;
                            false ->
                                ?assertMatch({error, _}, Result),
                                <<"computer_refused">>
                        end,
                    ?assertEqual(maps:get(Key, Reference), [
                        normalize_diagnostic(Event)
                     || Event <- workflow_events(Tag, [])
                    ])
                after
                    _ = openai_computer_tools:close(Toolset)
                end
            end,
            [true, false]
        )
    after
        ok = openai:close(Client)
    end.

-doc "A synthetic action that requests cancellation and throws emits the pinned cancelled diagnostic, retains unknown effects and never captures a screenshot or exposes its exception data.".
diagnostic_cancellation(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "diagnostics-cancel-reference.json")
    ),
    Reference = json:decode(Bytes),
    Tag = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    Driver = computer_driver(fun(_, Action) ->
        case maps:get(<<"type">>, Action) of
            <<"click">> ->
                put(Tag, true),
                private_driver_failure(Action);
            _ ->
                ok
        end
    end),
    {ok, Toolset} = openai_computer_tools:new(Client, #{driver => Driver}),
    try
        ?assertMatch(
            {error, #{kind := cancelled, unknown_ids := [<<"call_computer">>]}},
            openai_computer_tools:execute(
                Toolset,
                computer_call([
                    #{
                        <<"type">> => <<"click">>,
                        <<"x">> => 1,
                        <<"y">> => 2,
                        <<"button">> => <<"left">>
                    }
                ]),
                #{
                    cancelled => fun() ->
                        get(Tag) =:= true
                    end,
                    on_diagnostic => fun(Event) ->
                        self() ! {Tag, Event}
                    end
                }
            )
        ),
        ?assertEqual(
            maps:get(<<"computer_cancelled">>, Reference),
            [normalize_diagnostic(Event) || Event <- workflow_events(Tag, [])]
        )
    after
        erase(Tag),
        _ = openai_computer_tools:close(Toolset),
        ok = openai:close(Client)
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

-doc "All registered computer callbacks execute only after explicit approval; final screenshot and borrowed-driver ownership are checked and the Client is closed.".
computer_callbacks(_) ->
    Parent = self(),
    Gate = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    Driver = computer_driver(fun(Member, _Action) ->
        Parent ! {Gate, Member},
        ok
    end),
    try
        {ok, Toolset} = openai_computer_tools:new(Client, #{driver => Driver}),
        Actions = [
            #{<<"type">> => <<"click">>, <<"x">> => 1, <<"y">> => 2, <<"button">> => <<"left">>},
            #{<<"type">> => <<"double_click">>, <<"x">> => 1, <<"y">> => 2},
            #{<<"type">> => <<"drag">>, <<"path">> => [#{<<"x">> => 1, <<"y">> => 2}]},
            #{<<"type">> => <<"keypress">>, <<"keys">> => [<<"ENTER">>]},
            #{<<"type">> => <<"move">>, <<"x">> => 2, <<"y">> => 3},
            #{
                <<"type">> => <<"scroll">>,
                <<"x">> => 2,
                <<"y">> => 3,
                <<"scroll_x">> => 0,
                <<"scroll_y">> => 5
            },
            #{<<"type">> => <<"type">>, <<"text">> => <<"Привіт">>},
            #{<<"type">> => <<"wait">>}
        ],
        Call = computer_call(Actions),
        {ok, Output} = openai_computer_tools:execute(Toolset, Call, #{
            before_action => fun(Action) ->
                Parent ! {Gate, approval, maps:get(<<"type">>, Action)},
                true
            end
        }),
        ?assertEqual(<<"computer_call_output">>, maps:get(<<"type">>, Output)),
        ?assertEqual(
            #{<<"type">> => <<"computer_screenshot">>, <<"file_id">> => <<"file_fixture">>},
            maps:get(<<"output">>, Output)
        ),
        ?assertEqual(
            [click, double_click, drag, keypress, move, scroll, type, wait, screenshot],
            [
                receive
                    {Gate, Member} -> Member
                after 2000 -> error(no_computer_callback)
                end
             || _ <- lists:seq(1, 9)
            ]
        ),
        ?assertEqual(
            [maps:get(<<"type">>, Action) || Action <- Actions] ++ [<<"screenshot">>],
            [
                receive
                    {Gate, approval, Type} -> Type
                after 2000 -> error(no_computer_approval)
                end
             || _ <- lists:seq(1, 9)
            ]
        ),
        ?assertEqual({ok, #{status => closed}}, openai_computer_tools:close(Toolset)),
        ?assertMatch({error, #{kind := closed}}, openai_computer_tools:execute(Toolset, Call, #{})),
        receive
            borrowed_driver_closed -> error(driver_was_closed)
        after 0 -> ok
        end
    after
        ok = openai:close(Client)
    end.

-doc "Safety refusals and malformed calls never execute driver actions; callback errors retain safe partial IDs and local cleanup.".
computer_safety_errors(_) ->
    Parent = self(),
    Gate = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    Driver = computer_driver(fun(Member, _) ->
        Parent ! {Gate, Member},
        ok
    end),
    Call = (computer_call([#{<<"type">> => <<"wait">>}]))#{
        <<"pending_safety_checks">> => [
            #{<<"id">> => <<"check_fixture">>, <<"code">> => null, <<"message">> => null}
        ]
    },
    try
        {ok, Toolset} = openai_computer_tools:new(Client, #{driver => Driver}),
        ?assertMatch(
            {error, #{code := <<"approval_required">>, attempted_ids := []}},
            openai_computer_tools:execute(Toolset, Call, #{})
        ),
        ?assertMatch(
            {error, #{code := <<"approval_refused">>, attempted_ids := []}},
            openai_computer_tools:execute(Toolset, Call, #{
                approve_safety_checks => fun(_) ->
                    1
                end
            })
        ),
        ?assertMatch(
            {error, #{code := <<"invalid_call">>, attempted_ids := []}},
            openai_computer_tools:execute(
                Toolset,
                Call#{
                    <<"actions">> := [#{<<"type">> => <<"click">>, <<"x">> => 1, <<"y">> => false}]
                },
                #{}
            )
        ),
        receive
            {Gate, _} -> error(unapproved_callback)
        after 0 -> ok
        end,
        {ok, Output} = openai_computer_tools:execute(Toolset, Call, #{
            approve_safety_checks => fun(_) ->
                true
            end
        }),
        ?assertEqual(
            [#{<<"id">> => <<"check_fixture">>, <<"code">> => null, <<"message">> => null}],
            maps:get(<<"acknowledged_safety_checks">>, Output)
        ),
        {ok, Broken} = openai_computer_tools:new(Client, #{
            driver => Driver#{
                wait := fun private_driver_failure/1
            }
        }),
        {error, Error} = openai_computer_tools:execute(
            Broken, computer_call([#{<<"type">> => <<"wait">>}]), #{}
        ),
        ?assertEqual([<<"call_computer">>], maps:get(unknown_ids, Error)),
        ?assertEqual(nomatch, binary:match(term_to_binary(Error), <<"private-driver-state">>))
    after
        ok = openai:close(Client)
    end.

-doc "The foreground public Responses loop returns an immutable final Response, preserves history and closes its owned Client/fixture.".
computer_run(_) ->
    Parent = self(),
    Gate = make_ref(),
    Call = computer_call([#{<<"type">> => <<"wait">>}]),
    Message = #{
        <<"id">> => <<"msg_final">>,
        <<"type">> => <<"message">>,
        <<"status">> => <<"completed">>,
        <<"role">> => <<"assistant">>,
        <<"content">> => [
            #{<<"type">> => <<"output_text">>, <<"text">> => <<"done">>, <<"annotations">> => []}
        ]
    },
    Bodies = [
        computer_response(<<"resp_first">>, [Call]), computer_response(<<"resp_final">>, [Message])
    ],
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/v1/responses">> => [
                #{
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"application/json">>},
                        body => Body
                    }
                }
             || Body <- Bodies
            ]
        }
    }),
    {ok, Client} = computer_client(Fixture),
    try
        {ok, Toolset} = openai_computer_tools:new(Client, #{
            driver => computer_driver(fun(Member, _) ->
                Parent ! {Gate, Member},
                ok
            end)
        }),
        {ok, Response} = openai_computer_tools:run(
            Toolset,
            #{
                model => <<"fixture-model">>,
                input => <<"Complete">>,
                store => false,
                tool_choice => <<"required">>
            },
            #{max_steps => 2}
        ),
        ?assertEqual(<<"done">>, openai_response:output_text(Response)),
        First = json:decode(maps:get(body, computer_request())),
        Second = json:decode(maps:get(body, computer_request())),
        ?assertEqual([<<"reasoning.encrypted_content">>], maps:get(<<"include">>, First)),
        ?assertEqual(false, maps:get(<<"stream">>, First)),
        ?assertEqual(<<"auto">>, maps:get(<<"tool_choice">>, Second)),
        ?assertEqual(3, length(maps:get(<<"input">>, Second))),
        ?assertEqual([wait, screenshot], [
            receive
                {Gate, Member} -> Member
            after 2000 -> error(no_run_callback)
            end
         || _ <- lists:seq(1, 2)
        ]),
        ?assertEqual({ok, #{status => closed}}, openai_computer_tools:close(Toolset)),
        ?assertEqual(<<"done">>, openai_response:output_text(Response)),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "Direct and Response-selected calls deliver identical safety approval input; refusal performs no borrowed-driver action.".
computer_selector_approval(_) ->
    Parent = self(),
    Tag = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    Call = (computer_call([#{<<"type">> => <<"wait">>}]))#{
        <<"pending_safety_checks">> => [#{<<"id">> => <<"check_fixture">>}]
    },
    {ok, Response} = openai_response:construct(
        #{
            <<"id">> => <<"resp_approval">>,
            <<"object">> => <<"response">>,
            <<"status">> => <<"completed">>,
            <<"output">> => [Call]
        },
        responses
    ),
    Driver = computer_driver(fun(Member, _) ->
        Parent ! {Tag, {driver, Member}},
        ok
    end),
    try
        {ok, Toolset} = openai_computer_tools:new(Client, #{driver => Driver}),
        lists:foreach(
            fun(Allowed) ->
                Options = #{
                    approve_safety_checks => fun(Selected) ->
                        Parent ! {Tag, {approval, Selected}},
                        Allowed
                    end
                },
                Inputs = [Call, #{response => Response, call_id => <<"call_computer">>}],
                lists:foreach(
                    fun(Input) ->
                        Result = openai_computer_tools:execute(Toolset, Input, Options),
                        case Allowed of
                            true ->
                                ?assertMatch({ok, _}, Result);
                            false ->
                                ?assertMatch({error, #{code := <<"approval_refused">>}}, Result)
                        end
                    end,
                    Inputs
                ),
                Events = workflow_events(Tag, []),
                ?assertEqual([Call, Call], [Selected || {approval, Selected} <- Events]),
                Expected =
                    case Allowed of
                        true -> [wait, screenshot, wait, screenshot];
                        false -> []
                    end,
                ?assertEqual(Expected, [Member || {driver, Member} <- Events])
            end,
            [true, false]
        ),
        {ok, #{status := closed}} = openai_computer_tools:close(Toolset)
    after
        ok = openai:close(Client)
    end.

-doc "Client close in approvals/actions/screenshot gates subsequent callbacks; partial IDs distinguish an unfinished call from a completed screenshot, and borrowed close is never invoked.".
computer_client_close(_) ->
    lists:foreach(
        fun(Phase) ->
            Parent = self(),
            Tag = make_ref(),
            {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
            Driver0 = computer_driver(fun(Member, _) ->
                Parent ! {Tag, Member},
                case
                    Phase =:= action andalso Member =:= wait orelse
                        Phase =:= screenshot andalso Member =:= screenshot
                of
                    true -> ok = openai:close(Client);
                    false -> ok
                end
            end),
            Driver = Driver0#{
                close => fun() ->
                    Parent ! {Tag, borrowed_close}
                end
            },
            Call = (computer_call([#{<<"type">> => <<"wait">>}, #{<<"type">> => <<"wait">>}]))#{
                <<"pending_safety_checks">> => [#{<<"id">> => <<"check_fixture">>}]
            },
            Approve = fun(_) ->
                case Phase of
                    approval -> ok = openai:close(Client);
                    _ -> ok
                end,
                true
            end,
            Before = fun(_) ->
                case Phase of
                    before_action -> ok = openai:close(Client);
                    _ -> ok
                end,
                true
            end,
            try
                {ok, Toolset} = openai_computer_tools:new(Client, #{driver => Driver}),
                {error, Error} = openai_computer_tools:execute(
                    Toolset,
                    Call,
                    #{approve_safety_checks => Approve, before_action => Before}
                ),
                ?assertEqual(closed, maps:get(kind, Error)),
                Events = workflow_events(Tag, []),
                case Phase of
                    action ->
                        ?assertEqual([wait], Events),
                        ?assertEqual([<<"call_computer">>], maps:get(unknown_ids, Error));
                    screenshot ->
                        ?assertEqual([wait, wait, screenshot], Events),
                        ?assertEqual([<<"call_computer">>], maps:get(completed_ids, Error)),
                        ?assertEqual([], maps:get(unknown_ids, Error));
                    _ ->
                        ?assertEqual([], Events),
                        ?assertEqual([], maps:get(attempted_ids, Error))
                end
            after
                ok = openai:close(Client)
            end
        end,
        [approval, before_action, action, screenshot]
    ).

-doc "Closing Client from a driver callback retains the received Response and attempted call ID, prevents screenshot and the next HTTP turn, and confirms local cleanup.".
computer_close_run(_) ->
    Tag = make_ref(),
    Parent = self(),
    Call = computer_call([#{<<"type">> => <<"wait">>}]),
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/v1/responses">> => [
                #{
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"application/json">>},
                        body => computer_response(<<"resp_closed_client">>, [Call])
                    }
                }
            ]
        }
    }),
    {ok, Client} = computer_client(Fixture),
    Driver = computer_driver(fun(Member, _) ->
        Parent ! {Tag, Member},
        ok = openai:close(Client)
    end),
    try
        {ok, Toolset} = openai_computer_tools:new(Client, #{driver => Driver}),
        {error, #{
            kind := closed, partial_results := [Response], unknown_ids := [<<"call_computer">>]
        }} =
            openai_computer_tools:run(
                Toolset,
                #{model => <<"fixture-model">>, input => <<"One action">>, store => false},
                #{}
            ),
        ?assertEqual([wait], workflow_events(Tag, [])),
        ?assertEqual(
            <<"resp_closed_client">>, maps:get(<<"id">>, openai_response:to_map(Response))
        ),
        _ = computer_request(),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

computer_client(Fixture) ->
    openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }).

computer_request() ->
    receive
        {fixture_request, _, Request} -> Request
    after 2000 -> error(no_computer_request)
    end.

-spec private_driver_failure(map()) -> no_return().
private_driver_failure(_) ->
    error(<<"private-driver-state">>).

-doc "Foreign opaque handles fail with invalid_argument before callbacks/HTTP or lifecycle mutation, both ready and active; the original handle completes normally and closes with no retained records/monitors.".
computer_handle_kind(_) ->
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
    Definition = #{
        observe => fun() ->
            Parent ! {Tag, admitted, self()},
            receive
                {Tag, proceed} -> <<"state">>
            end
        end,
        candidates => fun(_) ->
            [#{id => <<"done">>, description => <<"Finished">>, done => true}]
        end
    },
    try
        {ok, Handle} = openai_decisions_runner:new(Client, Definition),
        Operations = [
            {openai_computer_tools, execute, [
                Handle, computer_call([#{<<"type">> => <<"wait">>}]), #{}
            ]},
            {openai_computer_tools, run, [Handle, Params, #{}]},
            {openai_computer_tools, close, [Handle]}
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
            Parent ! {Tag, result, openai_decisions_runner:run(Handle, Params, #{})}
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
                    ?assertMatch({ok, #{status := unverified, decisions := []}}, Result)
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
        ?assertEqual({ok, #{status => closed}}, openai_decisions_runner:close(Handle)),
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

-spec computer_driver(fun((atom(), map()) -> term())) -> openai_computer_tools:driver().
computer_driver(Record) ->
    maps:merge(
        maps:from_list([
            {Member, fun(Action) ->
                Record(Member, Action)
            end}
         || Member <- [click, double_click, drag, keypress, move, scroll, type, wait]
        ]),
        #{
            screenshot => fun() ->
                Record(screenshot, #{}),
                #{<<"type">> => <<"computer_screenshot">>, <<"file_id">> => <<"file_fixture">>}
            end,
            close => fun() ->
                self() ! borrowed_driver_closed
            end
        }
    ).

computer_call(Actions) ->
    #{
        <<"id">> => <<"item_computer">>,
        <<"call_id">> => <<"call_computer">>,
        <<"type">> => <<"computer_call">>,
        <<"status">> => <<"completed">>,
        <<"actions">> => Actions
    }.

computer_response(ID, Output) ->
    iolist_to_binary(
        json:encode(#{
            <<"id">> => ID,
            <<"object">> => <<"response">>,
            <<"status">> => <<"completed">>,
            <<"output">> => Output
        })
    ).

workflow_events(Tag, Acc) ->
    receive
        {Tag, Event} -> workflow_events(Tag, [Event | Acc])
    after 0 -> lists:reverse(Acc)
    end.
