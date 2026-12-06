%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_browser_tools_SUITE).

-moduledoc "Public Browser toolset contracts with synthetic borrowed drivers. All 28 members compare against unchanged pinned sync/async results; no browser, script, device, file transfer or cloud is used.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    members_reference/1,
    selection/1,
    arguments/1,
    read_approval/1,
    state_projection/1,
    report_validation/1,
    file_grants/1,
    cancellation/1,
    lifecycle/1,
    handle_kinds/1,
    cancellation_closes_client/1
]).

all() ->
    [
        members_reference,
        selection,
        arguments,
        read_approval,
        state_projection,
        report_validation,
        file_grants,
        cancellation,
        lifecycle,
        handle_kinds,
        cancellation_closes_client
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "All 28 schemas, actions, output data, diagnostic order and driver invocations match pinned sync and async on identical states/actions; every handle and Client closes.".
members_reference(Config) ->
    Data = reference(Config),
    Cases = maps:get(<<"cases">>, Data),
    ?assertEqual(28, length(Cases)),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    try
        lists:foreach(
            fun(Case) ->
                Tag = make_ref(),
                Driver = driver(Data, Tag),
                {ok, Toolset} = openai_browser_tools:new(Client, definition(Driver)),
                try
                    ?assertEqual(
                        {ok, maps:get(<<"schemas">>, Data)}, openai_browser_tools:tools(Toolset)
                    ),
                    Member = maps:get(<<"member">>, Case),
                    {ok, Output} = openai_browser_tools:execute(
                        Toolset, call(Member, maps:get(<<"arguments">>, Case)), #{
                            on_diagnostic => fun(Event) ->
                                self() ! {Tag, diagnostic, Event}
                            end
                        }
                    ),
                    [Text | Rest] = maps:get(<<"output">>, Output),
                    Normal = Output#{
                        <<"output">> := [
                            Text#{<<"text">> := json:decode(maps:get(<<"text">>, Text))} | Rest
                        ]
                    },
                    ?assertEqual(maps:get(<<"result">>, Case), Normal),
                    Events = events(Tag, []),
                    ?assertEqual(maps:get(<<"driver_calls">>, Case), [
                        Name
                     || {driver, Name} <- Events
                    ]),
                    ?assertEqual(maps:get(<<"diagnostics">>, Case), [
                        diagnostic(Event)
                     || {diagnostic, Event} <- Events
                    ])
                after
                    ?assertEqual({ok, #{status => closed}}, openai_browser_tools:close(Toolset))
                end
            end,
            Cases
        )
    after
        ok = openai:close(Client)
    end.

-doc "Default members exclude the explicit-only ten; explicit/extra selections, missing callbacks and required approvals/policies reject before callbacks; tools does not execute the driver.".
selection(Config) ->
    Data = reference(Config),
    Tag = make_ref(),
    Driver = driver(Data, Tag),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    try
        Base = #{
            driver => Driver,
            confirm => fun(_) ->
                true
            end,
            url_policy => fun(_, _) ->
                true
            end
        },
        {ok, Toolset} = openai_browser_tools:new(Client, Base),
        {ok, Tools} = openai_browser_tools:tools(Toolset),
        ?assertEqual(18, length(Tools)),
        ?assertEqual([], events(Tag, [])),
        ?assertEqual({ok, #{status => closed}}, openai_browser_tools:close(Toolset)),
        Invalid = [
            Base#{members => [<<"click">>, <<"click">>]},
            Base#{members => [<<"unknown">>]},
            Base#{members => [], additional_members => []},
            maps:remove(confirm, Base),
            maps:remove(url_policy, Base),
            Base#{members => [<<"click">>], driver => maps:remove(click, Driver)},
            Base#{confirm_reads => [<<"click">>]},
            Base#{members => [], confirm_reads => [<<"read_page">>]}
        ],
        lists:foreach(
            fun(Definition) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}}, boundary(new, [Client, Definition])
                )
            end,
            Invalid
        ),
        {ok, NullDefaults} = openai_browser_tools:new(Client, Base#{
            members => null, additional_members => null, confirm_reads => null
        }),
        {ok, NullTools} = openai_browser_tools:tools(NullDefaults),
        ?assertEqual(18, length(NullTools)),
        {ok, #{status := closed}} = openai_browser_tools:close(NullDefaults),
        {ok, ReadOnly} = openai_browser_tools:new(Client, Base#{
            members => [<<"list_tabs">>], confirm => null, url_policy => null
        }),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary(execute, [ReadOnly, call(<<"list_tabs">>, #{}), #{unknown => null}])
        ),
        ?assertEqual([], events(Tag, [])),
        ?assertMatch(
            {ok, _},
            openai_browser_tools:execute(ReadOnly, call(<<"list_tabs">>, #{}), #{
                cancelled => null, on_diagnostic => null
            })
        ),
        ?assertEqual([{driver, <<"state">>}, {driver, <<"state">>}], events(Tag, [])),
        {ok, #{status := closed}} = openai_browser_tools:close(ReadOnly),
        {ok, Extra} = openai_browser_tools:new(Client, Base#{
            additional_members => [<<"run_script">>]
        }),
        {ok, ExtraTools} = openai_browser_tools:tools(Extra),
        ?assertEqual(19, length(ExtraTools)),
        ?assertEqual({ok, #{status => closed}}, openai_browser_tools:close(Extra)),
        ?assertEqual([], events(Tag, []))
    after
        ok = openai:close(Client)
    end.

-doc "Every field kind rejects wrong types/extra or missing fields and malformed JSON without executing a driver; exact action bounds, modifiers and coordinate invariants remain enforced.".
arguments(Config) ->
    Data = reference(Config),
    Tag = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    {ok, Toolset} = openai_browser_tools:new(Client, definition(driver(Data, Tag))),
    try
        lists:foreach(
            fun(Case) ->
                Member = maps:get(<<"member">>, Case),
                Args = maps:get(<<"arguments">>, Case),
                Invalid =
                    [Args#{<<"extra">> => 1}] ++ [Args#{Key => #{}} || Key <- maps:keys(Args)] ++
                        [maps:remove(Key, Args) || Key <- maps:keys(Args)],
                lists:foreach(
                    fun(Value) ->
                        {ok, Output} = openai_browser_tools:execute(
                            Toolset, call(Member, Value), #{}
                        ),
                        ?assertEqual(false, maps:get(<<"ok">>, payload(Output))),
                        ?assertEqual([], events(Tag, []))
                    end,
                    Invalid
                )
            end,
            maps:get(<<"cases">>, Data)
        ),
        Bad = (call(<<"click">>, #{}))#{<<"arguments">> := <<"{broken">>},
        ?assertMatch({ok, _}, openai_browser_tools:execute(Toolset, Bad, #{})),
        ?assertEqual(
            error,
            openai_browser_schema:arguments(
                <<"drag_path">>, <<"{\"tab_id\":null,\"path\":[],\"keys\":[]}">>
            )
        ),
        ?assertEqual(
            error,
            openai_browser_schema:arguments(
                <<"zoom">>, <<"{\"tab_id\":null,\"region\":[1,1,0,0]}">>
            )
        ),
        ?assertEqual([], events(Tag, []))
    after
        _ = openai_browser_tools:close(Toolset),
        ok = openai:close(Client)
    end.

-doc "Denied or exceptional confirmed reads return the pinned refusal before state or action callbacks, and cancellation is not converted into a successful refusal.".
read_approval(Config) ->
    Data = reference(Config),
    Tag = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    try
        lists:foreach(
            fun(Confirm) ->
                {ok, Toolset} = openai_browser_tools:new(Client, (definition(driver(Data, Tag)))#{
                    confirm_reads => [<<"read_page">>], confirm => Confirm
                }),
                try
                    {ok, Output} = openai_browser_tools:execute(
                        Toolset,
                        call(<<"read_page">>, #{<<"tab_id">> => null, <<"filter">> => <<"all">>}),
                        #{}
                    ),
                    ?assertEqual(
                        #{<<"ok">> => false, <<"error">> => <<"Browser read was not approved.">>},
                        payload(Output)
                    ),
                    ?assertEqual([], events(Tag, []))
                after
                    _ = openai_browser_tools:close(Toolset)
                end
            end,
            [
                fun(#{phase := before_read, state := null}) ->
                    false
                end,
                fun forbidden_callback/1
            ]
        )
    after
        ok = openai:close(Client)
    end.

-doc "State projection strips URL credentials/path/query and private fields, truncates modern titles on UTF-8 boundaries and validates tab/observation identity, monotonic sequence and overlapping history.".
state_projection(_) ->
    Observation = #{
        <<"version">> => 1,
        <<"sequence">> => 0,
        <<"dropped_changes">> => 0,
        <<"changes">> => [],
        <<"title_truncated">> => false
    },
    Tab = #{
        <<"id">> => <<"tab">>,
        <<"title">> => binary:copy(<<"я"/utf8>>, 600),
        <<"url">> => <<"https://user:fake@example.test/path?token=fake#fragment">>,
        <<"active">> => true,
        <<"private">> => <<"hidden">>
    },
    Projected = openai_browser_values:state(
        #{<<"tabs">> => [Tab], <<"observation">> => Observation}, null
    ),
    [Clean] = maps:get(<<"tabs">>, Projected),
    ?assertEqual(<<"https://example.test">>, maps:get(<<"url">>, Clean)),
    ?assertEqual(1024, byte_size(maps:get(<<"title">>, Clean))),
    ?assertNot(maps:is_key(<<"private">>, Clean)),
    ?assertEqual(true, maps:get(<<"title_truncated">>, maps:get(<<"observation">>, Projected))),
    ?assertThrow(
        browser_invalid_report, openai_browser_values:state(#{<<"tabs">> => [Tab, Tab]}, null)
    ),
    ?assertThrow(
        browser_invalid_report, openai_browser_values:state(#{<<"tabs">> => []}, Observation)
    ),
    Change = #{<<"type">> => <<"navigation">>, <<"sequence">> => 1, <<"tab_id">> => <<"tab">>},
    New = Observation#{<<"sequence">> := 1, <<"changes">> := [Change]},
    _ = openai_browser_values:state(#{<<"tabs">> => [], <<"observation">> => New}, Observation),
    ?assertThrow(
        browser_invalid_report,
        openai_browser_values:state(#{<<"tabs">> => [], <<"observation">> => Observation}, New)
    ).

-doc "Rich reads project only documented fields, distinguish scope refs from control refs, and reject bad image/report/file outcomes without leaking private callback data.".
report_validation(_) ->
    Element = #{
        <<"ref">> => <<"element-a">>,
        <<"role">> => <<"checkbox">>,
        <<"label">> => <<"Accept">>,
        <<"checked">> => true,
        <<"private">> => self()
    },
    Report = #{
        <<"version">> => 1,
        <<"text">> => <<"page">>,
        <<"elements">> => [Element],
        <<"omitted">> => [],
        <<"private">> => self()
    },
    Clean = openai_browser_values:result(<<"read_page">>, Report),
    ?assertNot(maps:is_key(<<"private">>, Clean)),
    [CleanElement] = maps:get(<<"elements">>, Clean),
    ?assertNot(maps:is_key(<<"private">>, CleanElement)),
    ?assertThrow(
        browser_invalid_report,
        openai_browser_values:result(<<"read_page_scoped">>, Report#{
            <<"scopes">> => [#{<<"ref">> => <<"element-a">>, <<"label">> => <<"Scope">>}]
        })
    ),
    ?assertThrow(
        browser_invalid_report, openai_browser_values:result(<<"read_diagnostics">>, Report)
    ),
    ?assertThrow(
        browser_invalid_report,
        openai_browser_values:result(<<"screenshot">>, #{<<"type">> => <<"input_image">>})
    ),
    ?assertThrow(
        browser_invalid_report,
        openai_browser_values:result(<<"upload_file">>, #{
            <<"version">> => 1,
            <<"status">> => <<"completed">>,
            <<"effect">> => <<"none">>,
            <<"cleanup">> => <<"completed">>
        })
    ).

-doc "File calls carry only task-scoped grants, require explicit selection and approval, and preserve completed/refused/unknown/interrupted cleanup semantics without opening a file.".
file_grants(Config) ->
    Data = reference(Config),
    Tag = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    try
        lists:foreach(
            fun({Status, Effect}) ->
                Driver = (driver(Data, Tag))#{
                    upload_file => fun(#{<<"grant_id">> := <<"owned-grant">>}) ->
                        #{
                            <<"version">> => 1,
                            <<"status">> => Status,
                            <<"effect">> => Effect,
                            <<"cleanup">> => <<"pending">>
                        }
                    end
                },
                {ok, Toolset} = openai_browser_tools:new(Client, definition(Driver)),
                try
                    {ok, Output} = openai_browser_tools:execute(
                        Toolset,
                        call(<<"upload_file">>, #{<<"grant_id">> => <<"owned-grant">>}),
                        #{}
                    ),
                    ?assertEqual(Status =:= <<"completed">>, maps:get(<<"ok">>, payload(Output))),
                    ?assertEqual(
                        <<"pending">>,
                        maps:get(<<"cleanup">>, maps:get(<<"result">>, payload(Output)))
                    )
                after
                    _ = openai_browser_tools:close(Toolset),
                    _ = events(Tag, [])
                end
            end,
            [
                {<<"completed">>, <<"completed">>},
                {<<"refused">>, <<"none">>},
                {<<"unknown">>, <<"unknown">>},
                {<<"interrupted">>, <<"none">>},
                {<<"interrupted">>, <<"unknown">>}
            ]
        )
    after
        ok = openai:close(Client)
    end.

-doc "Cancellation before admission and after a synthetic action preserves attempted/unknown IDs and safe state, frees lifecycle admission, and never serializes private exceptions.".
cancellation(Config) ->
    Data = reference(Config),
    Tag = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    Driver = (driver(Data, Tag))#{
        click => fun(_) ->
            put(browser_cancel, true),
            ok
        end
    },
    {ok, Toolset} = openai_browser_tools:new(Client, definition(Driver)),
    Call = call(<<"click">>, #{<<"target">> => <<"ref">>, <<"tab_id">> => null}),
    try
        ?assertMatch(
            {error, #{kind := cancelled, attempted_call_ids := []}},
            openai_browser_tools:execute(Toolset, Call, #{
                cancelled => fun() ->
                    true
                end
            })
        ),
        ?assertEqual([], events(Tag, [])),
        put(browser_cancel, false),
        ?assertMatch(
            {error, #{
                kind := cancelled,
                attempted_call_ids := [<<"call_browser">>],
                unknown_call_ids := [<<"call_browser">>]
            }},
            openai_browser_tools:execute(Toolset, Call, #{
                cancelled => fun() ->
                    get(browser_cancel)
                end
            })
        ),
        ?assertMatch({ok, _}, openai_browser_tools:tools(Toolset)),
        erase(browser_cancel)
    after
        erase(browser_cancel),
        _ = openai_browser_tools:close(Toolset),
        ok = openai:close(Client)
    end.

-doc "A blocked borrowed callback holds busy admission; close drains without cancelling it or closing the driver; repeated close and immutable output remain safe.".
lifecycle(Config) ->
    Data = reference(Config),
    Parent = self(),
    Tag = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    Driver = (driver(Data, Tag))#{
        click => fun(_) ->
            Parent ! {Tag, active, self()},
            receive
                {Tag, continue} -> ok
            end
        end,
        close => fun() ->
            Parent ! borrowed_driver_closed
        end
    },
    {ok, Toolset} = openai_browser_tools:new(Client, definition(Driver)),
    {Worker, Monitor} = spawn_monitor(fun() ->
        Parent !
            {Tag, result,
                openai_browser_tools:execute(
                    Toolset,
                    call(<<"click">>, #{<<"target">> => <<"ref">>, <<"tab_id">> => null}),
                    #{}
                )}
    end),
    try
        receive
            {Tag, active, Worker} -> ok
        after 2000 -> error(no_action)
        end,
        ?assertMatch({error, #{kind := busy}}, openai_browser_tools:tools(Toolset)),
        ?assertEqual({ok, #{status => draining}}, openai_browser_tools:close(Toolset)),
        ?assertMatch({error, #{kind := closed}}, openai_browser_tools:tools(Toolset)),
        Worker ! {Tag, continue},
        receive
            {Tag, result, {ok, Result}} -> ?assertEqual(true, maps:get(<<"ok">>, payload(Result)))
        after 2000 -> error(no_result)
        end,
        receive
            {'DOWN', Monitor, process, Worker, normal} -> ok
        after 2000 -> error(no_cleanup)
        end,
        ?assertEqual({ok, #{status => closed}}, openai_browser_tools:close(Toolset)),
        receive
            borrowed_driver_closed -> error(borrowed_driver_closed)
        after 0 -> ok
        end
    after
        case is_process_alive(Worker) of
            true -> exit(Worker, kill);
            false -> ok
        end,
        demonitor(Monitor, [flush]),
        ok = openai:close(Client)
    end.

-doc "Browser/Computer/Decisions reject every foreign kind before callbacks/admission/close, preserve identical records and monitors, and leave each correct handle usable.".
handle_kinds(Config) ->
    Data = reference(Config),
    Tag = make_ref(),
    {ok, Client} = openai:new(#{
        api_key => fun forbidden_callback/0,
        trust_env => false
    }),
    {ok, Browser} = openai_browser_tools:new(Client, definition(driver(Data, Tag))),
    ComputerDriver = maps:from_list([
        {Name, fun forbidden_callback/1}
     || Name <- [click, double_click, drag, keypress, move, scroll, type, wait]
    ]),
    {ok, Computer} = openai_computer_tools:new(
        Client,
        ComputerDriverDefinition = #{
            driver => ComputerDriver#{
                screenshot => fun forbidden_callback/0
            }
        }
    ),
    ?assert(maps:is_key(driver, ComputerDriverDefinition)),
    {ok, Decisions} = openai_decisions_runner:new(Client, #{
        observe => fun forbidden_callback/0,
        candidates => fun forbidden_callback/1
    }),
    {ok, Coordinator, _, _} = openai_client:http_target(Client),
    Before = maps:get(tool_handles, sys:get_state(Coordinator)),
    Params = #{model => <<"fixture">>, input => <<"fixture">>},
    try
        lists:foreach(
            fun(Foreign) ->
                lists:foreach(
                    fun({Method, Args}) ->
                        ?assertMatch(
                            {error, #{kind := invalid_argument}}, boundary(Method, [Foreign | Args])
                        )
                    end,
                    [{execute, [call(<<"list_tabs">>, #{}), #{}]}, {tools, []}, {close, []}]
                )
            end,
            [Computer, Decisions]
        ),
        lists:foreach(
            fun({Module, Foreign}) ->
                ?assertMatch({error, #{kind := invalid_argument}}, apply(Module, close, [Foreign])),
                ?assertMatch(
                    {error, #{kind := invalid_argument}}, apply(Module, run, [Foreign, Params, #{}])
                ),
                case Module of
                    openai_computer_tools ->
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            apply(Module, execute, [Foreign, #{}, #{}])
                        );
                    _ ->
                        ok
                end
            end,
            [{openai_computer_tools, Browser}, {openai_decisions_runner, Browser}]
        ),
        ?assertEqual(Before, maps:get(tool_handles, sys:get_state(Coordinator))),
        ?assertEqual([], events(Tag, [])),
        ?assertMatch({ok, _}, openai_browser_tools:tools(Browser))
    after
        _ = openai_browser_tools:close(Browser),
        _ = openai_computer_tools:close(Computer),
        _ = openai_decisions_runner:close(Decisions),
        ok = openai:close(Client)
    end.

reference(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "reference.json")
    ),
    json:decode(Bytes).

-doc "Closing Client in cancelled/0 immediately before state/0 prevents the driver callback even when cancelled/0 returns false; no driver event is consumed or executed.".
cancellation_closes_client(Config) ->
    Data = reference(Config),
    Tag = make_ref(),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    {ok, Browser} = openai_browser_tools:new(Client, definition(driver(Data, Tag))),
    put(browser_close_check, 0),
    try
        ?assertMatch(
            {error, #{kind := closed}},
            openai_browser_tools:execute(Browser, call(<<"list_tabs">>, #{}), #{
                cancelled => fun() ->
                    Count = get(browser_close_check),
                    put(browser_close_check, Count + 1),
                    case Count of
                        1 -> ok = openai:close(Client);
                        _ -> ok
                    end,
                    false
                end
            })
        ),
        ?assertEqual(2, get(browser_close_check)),
        ?assertEqual([], events(Tag, []))
    after
        erase(browser_close_check),
        ok = openai:close(Client)
    end.

definition(Driver) ->
    #{
        driver => Driver,
        members => [Name || {Name, _, _, _} <- openai_browser_schema:members()],
        confirm => fun(_) ->
            true
        end,
        url_policy => fun(_, _) ->
            true
        end
    }.

driver(Data, Tag) ->
    Driver = maps:from_list([
        {Atom, fun(_) ->
            self() ! {Tag, driver, Name},
            driver_result(Name, Data)
        end}
     || {Name, Atom, _, _} <- openai_browser_schema:members(), Name =/= <<"list_tabs">>
    ]),
    Driver#{
        state => fun() ->
            self() ! {Tag, driver, <<"state">>},
            maps:get(<<"state">>, Data)
        end
    }.

driver_result(Name, Data) ->
    [Case] = [Row || Row <- maps:get(<<"cases">>, Data), maps:get(<<"member">>, Row) =:= Name],
    Output = maps:get(<<"output">>, maps:get(<<"result">>, Case)),
    case Name of
        <<"screenshot">> -> lists:nth(2, Output);
        <<"zoom">> -> lists:nth(2, Output);
        _ -> maps:get(<<"result">>, maps:get(<<"text">>, hd(Output)), null)
    end.

call(Member, Arguments) ->
    #{
        <<"id">> => <<"item_browser">>,
        <<"call_id">> => <<"call_browser">>,
        <<"type">> => <<"function_call">>,
        <<"status">> => <<"completed">>,
        <<"name">> => <<"browser_", Member/binary>>,
        <<"arguments">> => iolist_to_binary(json:encode(Arguments))
    }.

payload(Output) ->
    [Text | _] = maps:get(<<"output">>, Output),
    json:decode(maps:get(<<"text">>, Text)).

diagnostic(Event) ->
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

events(Tag, Acc) ->
    receive
        {Tag, Kind, Value} -> events(Tag, [{Kind, Value} | Acc])
    after 0 -> lists:reverse(Acc)
    end.

boundary(Method, Args) ->
    apply(openai_browser_tools, Method, Args).

-spec forbidden_callback() -> no_return().
forbidden_callback() ->
    error(private_callback_data).

-spec forbidden_callback(term()) -> no_return().
forbidden_callback(_) ->
    forbidden_callback().
