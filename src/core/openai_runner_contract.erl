%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_runner_contract).

-moduledoc false.

-export([
    registration/3,
    definition/2,
    start/3,
    preflight/2,
    output/1,
    plain/1,
    history/2,
    server_types/0,
    call_id/1,
    fail/2,
    text/1,
    observation/1
]).

-define(MAX_INTEGER, 9007199254740991).

-doc "Validate a named function and its local execution options.".
-spec registration(map(), fun((term()) -> term()), map()) -> {ok, map()} | {error, openai:error()}.
registration(Definition, Execute, Options) when
    is_map(Definition), is_function(Execute, 1), is_map(Options)
->
    try
        need(maps:without([allow_output_override, independent], Options) =:= #{}),
        Override = maps:get(allow_output_override, Options, false),
        Independent = maps:get(independent, Options, false),
        need(is_boolean(Override) andalso is_boolean(Independent)),
        {Tool, Parser} =
            case Definition of
                #{name := _, schema := _, parse := Parse} when is_function(Parse, 1) ->
                    {ok, Wire} = openai_tools:response_function(Definition),
                    {Wire, Parse};
                #{<<"type">> := <<"function">>, <<"name">> := Name, <<"parameters">> := Schema} ->
                    need(nonblank(Name) andalso is_map(Schema) andalso plain(Definition)),
                    {Definition, undefined}
            end,
        {ok, #{
            definition => Tool,
            execute => Execute,
            parse => Parser,
            allow_output_override => Override,
            independent => Independent
        }}
    catch
        throw:runner_invalid_argument -> invalid();
        error:{badmatch, _} -> invalid();
        error:{case_clause, _} -> invalid()
    end;
registration(_, _, _) ->
    invalid().

-doc "Check the runner definition and retain registered tools by name.".
-spec definition(openai:client(), map()) -> {ok, map()} | {error, openai:error()}.
definition(Client, Definition) when is_map(Definition) ->
    try
        need(maps:without([browser, computer, functions, early_execution], Definition) =:= #{}),
        Functions = maps:get(functions, Definition, []),
        need(is_list(Functions)),
        Browser = maps:get(browser, Definition, null),
        Computer = maps:get(computer, Definition, null),
        BrowserTools =
            case Browser of
                null ->
                    [];
                _ ->
                    {ok, Items} = openai_browser_tools:tools(Browser),
                    Items
            end,
        case Computer of
            null -> ok;
            _ -> ok = openai_tool_lifecycle:validate(Computer, computer_tools)
        end,
        lists:foreach(
            fun(Function) ->
                #{
                    definition := Tool,
                    execute := Handler,
                    parse := Parser,
                    allow_output_override := Override,
                    independent := Independent
                } = Function,
                need(
                    map_size(Function) =:= 5 andalso is_function(Handler, 1) andalso
                        (Parser =:= undefined orelse is_function(Parser, 1)) andalso
                        is_boolean(Override) andalso is_boolean(Independent)
                ),
                need(
                    maps:get(<<"type">>, Tool) =:= <<"function">> andalso
                        nonblank(maps:get(<<"name">>, Tool)) andalso plain(Tool)
                )
            end,
            Functions
        ),
        LocalTools = BrowserTools ++ [maps:get(definition, Function) || Function <- Functions],
        Names = [maps:get(<<"name">>, Tool) || Tool <- LocalTools],
        need(unique(Names)),
        Registry = maps:from_list([
            {maps:get(<<"name">>, maps:get(definition, Function)), Function}
         || Function <- Functions
        ]),
        Tools =
            LocalTools ++
                case Computer of
                    null -> [];
                    _ -> [#{<<"type">> => <<"computer">>}]
                end,
        Early = maps:get(early_execution, Definition, null),
        case Early of
            null ->
                ok;
            _ ->
                need(is_map(Early) andalso maps:without([functions, computer], Early) =:= #{}),
                EarlyNames = maps:get(functions, Early, []),
                need(
                    is_list(EarlyNames) andalso unique(EarlyNames) andalso
                        lists:all(
                            fun(Name) ->
                                lists:member(Name, Names)
                            end,
                            EarlyNames
                        )
                ),
                EarlyComputer = maps:get(computer, Early, false),
                need(is_boolean(EarlyComputer) andalso (not EarlyComputer orelse Computer =/= null))
        end,
        {ok, #{
            client => Client,
            browser => Browser,
            computer => Computer,
            functions => Registry,
            tools => Tools,
            browser_names => [maps:get(<<"name">>, Tool) || Tool <- BrowserTools],
            early_execution => Early
        }}
    catch
        throw:runner_invalid_argument -> invalid();
        error:{badmatch, _} -> invalid();
        error:{badkey, _} -> invalid();
        error:{case_clause, _} -> invalid()
    end;
definition(_, _) ->
    invalid().

-doc "Resolve run options, validate history and initialize a turn before network I/O.".
-spec start(map(), map(), map()) -> {ok, map()} | {error, openai:error()}.
start(Params, Options, Definition) when is_map(Params), is_map(Options) ->
    try
        Allowed = [
            max_steps,
            stream,
            eager,
            max_concurrent_calls,
            on_event,
            cancelled,
            approve_safety_checks,
            before_action,
            ledger,
            context_budget,
            on_diagnostic,
            approve_mcp,
            before_early_call,
            request_options
        ],
        need(maps:without(Allowed, Options) =:= #{}),
        Callbacks = [
            {on_event, 1},
            {cancelled, 0},
            {approve_safety_checks, 1},
            {before_action, 1},
            {on_diagnostic, 1},
            {approve_mcp, 1},
            {before_early_call, 1}
        ],
        need(
            lists:all(
                fun({Key, Arity}) ->
                    case maps:get(Key, Options, undefined) of
                        undefined -> true;
                        null -> true;
                        Value -> is_function(Value, Arity)
                    end
                end,
                Callbacks
            )
        ),
        Stream = maps:get(stream, Options, false),
        Eager = maps:get(eager, Options, false),
        need(is_boolean(Stream) andalso is_boolean(Eager) andalso (not Eager orelse Stream)),
        Concurrency = maps:get(max_concurrent_calls, Options, 2),
        need(integer(Concurrency, 1)),
        RequestOptions = maps:get(request_options, Options, #{}),
        need(is_map(RequestOptions)),
        need(not maps:is_key(response_mode, RequestOptions)),
        Extra = maps:get(extra_body, RequestOptions, #{}),
        Owned = [
            stream,
            store,
            background,
            conversation,
            previous_response_id,
            tools,
            input,
            include,
            tool_choice
        ],
        Budget = maps:get(context_budget, Options, null),
        Ledger = maps:get(ledger, Options, null),
        Guarded =
            Owned ++
                case Budget of
                    null -> [];
                    _ -> [truncation, context_management]
                end,
        need(
            Extra =:= null orelse Extra =:= undefined orelse
                (is_map(Extra) andalso
                    not lists:any(
                        fun(Key) ->
                            maps:is_key(Key, Extra) orelse maps:is_key(atom_to_binary(Key), Extra)
                        end,
                        Guarded
                    ))
        ),
        {ok, Prepared} = openai_responses:prepare_body(Params, RequestOptions, responses),
        ok = openai_http:validate_options(
            maps:without([response_mode, security, headers, query, json], Prepared)
        ),
        {ok, _} = openai_request:prepare(#{
            ref => make_ref(),
            method => post,
            path => <<"/responses">>,
            headers => maps:get(headers, Prepared),
            query => maps:get(query, Prepared),
            json => maps:get(json, Prepared)
        }),
        Body = maps:get(json, Prepared),
        need(is_map(Body) andalso plain(Body)),
        need(
            maps:get(<<"stream">>, Body, false) =/= true andalso
                maps:get(<<"background">>, Body, false) =/= true andalso
                maps:get(<<"conversation">>, Body, null) =:= null andalso
                maps:get(<<"previous_response_id">>, Body, null) =:= null
        ),
        RawHistory = maps:get(<<"input">>, Body, []),
        History =
            case RawHistory of
                Text when is_binary(Text) -> [#{<<"role">> => <<"user">>, <<"content">> => Text}];
                List when is_list(List) -> List
            end,
        need(lists:all(fun is_map/1, History)),
        Declared = maps:get(<<"tools">>, Body, []),
        need(is_list(Declared)),
        ComputerDeclarations = [
            Tool
         || #{<<"type">> := Type} = Tool <- Declared,
            lists:member(Type, [<<"computer">>, <<"computer_use_preview">>])
        ],
        need(
            length(ComputerDeclarations) =< 1 andalso
                (ComputerDeclarations =:= [] orelse maps:get(computer, Definition) =/= null)
        ),
        need(
            lists:all(
                fun
                    (#{<<"type">> := Type}) ->
                        lists:member(Type, server_types()) orelse
                            lists:member(Type, [<<"computer">>, <<"computer_use_preview">>]);
                    (_) ->
                        false
                end,
                Declared
            )
        ),
        Tools =
            case ComputerDeclarations of
                [] ->
                    maps:get(tools, Definition);
                _ ->
                    [
                        Tool
                     || Tool <- maps:get(tools, Definition),
                        maps:get(<<"type">>, Tool) =/= <<"computer">>
                    ]
            end ++ Declared,
        _ =
            case Ledger of
                null -> ok;
                _ -> _ = openai_runner_ledger:scrub_tools(Tools)
            end,
        Labels = [
            maps:get(<<"server_label">>, Tool, invalid)
         || #{<<"type">> := <<"mcp">>} = Tool <- Tools
        ],
        need(unique(Labels) andalso lists:all(fun nonblank/1, Labels)),
        need(
            maps:get(<<"store">>, Body, null) =/= false orelse
                not lists:any(
                    fun(Tool) ->
                        maps:get(<<"type">>, Tool) =:= <<"image_generation">>
                    end,
                    Tools
                )
        ),
        validate_choice(maps:get(<<"tool_choice">>, Body, null), Tools),
        Overrides = lists:sort([
            Name
         || {Name, #{allow_output_override := true}} <- maps:to_list(
                maps:get(functions, Definition)
            )
        ]),
        Checkpoint =
            case Ledger of
                null ->
                    null;
                _ ->
                    ledger(Ledger),
                    maps:get(resume_from, Ledger, null)
            end,
        Steps =
            case maps:get(max_steps, Options, null) of
                null when is_map(Checkpoint) -> maps:get(max_steps, Checkpoint);
                null -> 20;
                Number -> Number
            end,
        need(integer(Steps, 1)),
        Template = Body#{
            <<"tools">> => Tools,
            <<"input">> => History,
            <<"include">> => lists:uniq(
                maps:get(<<"include">>, Body, []) ++ [<<"reasoning.encrypted_content">>]
            )
        },
        NativeTemplate = budget_template(Template, Budget),
        State = Definition#{
            params => NativeTemplate,
            options => Options,
            max_steps => Steps,
            stream => Stream,
            eager => Eager,
            concurrency => Concurrency,
            tools => Tools,
            history => History,
            ledger => Ledger,
            context_budget => Budget,
            revision => 0,
            steps => 0,
            attempted => [],
            completed => [],
            responses => [],
            pending => [],
            outputs => [],
            supplied => #{},
            user_text => [],
            arguments => #{},
            argument_items => #{},
            final => false,
            output_override_names => Overrides,
            jobs => [],
            seen => [],
            native_ids => [],
            stream_items => [],
            early_outputs => #{},
            deferred => false,
            used_approvals => [],
            browser_failed => false
        },
        {ok, openai_runner_ledger:restore(Checkpoint, State)}
    catch
        throw:runner_invalid_argument -> invalid();
        error:{badmatch, _} -> invalid();
        error:{badkey, _} -> invalid();
        error:{case_clause, _} -> invalid()
    end;
start(_, _, _) ->
    invalid().

%% Validate the optional ledger configuration.
-spec ledger(#{run_id := binary(), save := fun((map()) -> term()), atom() => term()}) -> ok.
ledger(#{run_id := ID, save := Save} = Ledger) ->
    need(
        nonblank(ID) andalso is_function(Save, 1) andalso
            maps:without([run_id, save, resume_from], Ledger) =:= #{}
    );
ledger(_) ->
    throw(runner_invalid_argument).

%% Prepare the context budget template for a new run.
-spec budget_template(#{binary() => openai_request:json_value()}, null | map()) ->
    #{binary() => openai_request:json_value()}.
budget_template(Template, null) ->
    Template;
budget_template(Template, Budget) when is_map(Budget) ->
    need(
        maps:without([max_input_bytes, max_input_images, keep_recent_screenshots, compact], Budget) =:=
            #{}
    ),
    need(
        integer(maps:get(max_input_bytes, Budget, invalid), 1) andalso
            integer(maps:get(max_input_images, Budget, invalid), 0) andalso
            integer(maps:get(keep_recent_screenshots, Budget, 1), 1)
    ),
    need(not maps:is_key(compact, Budget) orelse is_function(maps:get(compact, Budget), 1)),
    need(
        maps:get(<<"truncation">>, Template, null) =/= <<"auto">> andalso
            maps:get(<<"context_management">>, Template, []) =:= []
    ),
    case maps:get(<<"truncation">>, Template, null) of
        null -> Template#{<<"truncation">> => <<"disabled">>};
        _ -> Template
    end;
budget_template(_, _) ->
    throw(runner_invalid_argument).

%% Reject a tool choice that cannot select a configured tool.
-spec validate_choice(openai_request:json_value(), [map()]) -> ok.
validate_choice(Choice, Tools) ->
    Choices =
        case Choice of
            <<"required">> ->
                Tools;
            #{
                <<"type">> := <<"allowed_tools">>,
                <<"mode">> := <<"required">>,
                <<"tools">> := Selected
            } ->
                Selected;
            #{<<"type">> := Type} when Type =/= <<"allowed_tools">> -> [Choice];
            _ ->
                []
        end,
    need(
        Choices =:= [] orelse
            not lists:all(
                fun(Tool) ->
                    lists:member(
                        maps:get(<<"type">>, Tool),
                        [
                            <<"function">>,
                            <<"computer">>,
                            <<"computer_use">>,
                            <<"computer_use_preview">>
                        ]
                    )
                end,
                Choices
            )
    ).

-type preflight_state() :: #{
    arguments := map(),
    native_ids := [binary()],
    pending := [map()],
    seen := [binary()],
    used_approvals := [binary()],
    atom() => term()
}.

-doc "Check pending calls and tool permissions before any callback runs.".
-spec preflight(map(), preflight_state()) ->
    #{current_output := [map()], final := boolean(), atom() => term()}.
preflight(Response, State) ->
    require(maps:get(<<"status">>, Response, null) =:= <<"completed">>, invalid_response, State),
    Items = maps:get(<<"output">>, Response, invalid),
    require(is_list(Items), invalid_response, State),
    validate_clocks(Items, maps:get(history, State), invalid_response, State),
    {Native, Seen} = history_ids(maps:get(history, State)),
    Initial = State#{
        pending := [], seen := Seen, native_ids := Native, used_approvals := []
    },
    Checked = lists:foldl(fun validate_item/2, Initial, Items),
    Final = maps:get(pending, Checked) =:= [],
    require(not Final orelse lists:any(fun final_item/1, Items), no_final_message, Checked),
    Checked#{final := Final, current_output => Items}.

%% Classify an output item and update the preflight state.
-spec validate_item(map(), preflight_state()) -> preflight_state().
validate_item(Item, State) when is_map(Item) ->
    require(plain(Item), invalid_response, State),
    Kind = maps:get(<<"type">>, Item, invalid),
    ID = maps:get(<<"id">>, Item, null),
    Native = maps:get(native_ids, State),
    require(
        ID =:= null orelse (text(ID) andalso not lists:member(ID, Native)), duplicate_item_id, State
    ),
    Next = State#{
        native_ids :=
            case ID of
                null -> Native;
                _ -> [ID | Native]
            end
    },
    case Kind of
        Timing when Timing =:= <<"current_time_reminder">>; Timing =:= <<"reasoning_deadline">> ->
            Next;
        <<"message">> ->
            require(
                maps:get(<<"status">>, Item, null) =:= <<"completed">> andalso
                    maps:get(<<"role">>, Item, null) =:= <<"assistant">> andalso
                    message_parts(maps:get(<<"content">>, Item, invalid)),
                invalid_response,
                Next
            ),
            Next;
        <<"reasoning">> ->
            require(
                is_list(maps:get(<<"summary">>, Item, invalid)) andalso
                    optional_text(maps:get(<<"encrypted_content">>, Item, null)),
                invalid_response,
                Next
            ),
            Next;
        <<"compaction">> ->
            require(
                text(ID) andalso text(maps:get(<<"encrypted_content">>, Item, invalid)),
                invalid_response,
                Next
            ),
            Next;
        <<"function_call">> ->
            function_call(Item, Next);
        <<"computer_call">> ->
            require(maps:get(computer, Next) =/= null, unregistered_tool, Next),
            require(openai_computer_tools:validate_call(Item) =:= ok, invalid_response, Next),
            require(selected(Item, Next), excluded_tool, Next),
            pending(Item, Next);
        _ ->
            server_item(Item, Next)
    end;
validate_item(_, State) ->
    fail(invalid_response, State).

%% Resolve a function call to its matching registration.
-spec function_call(#{binary() => term()}, preflight_state()) -> preflight_state().
function_call(#{<<"name">> := Name, <<"arguments">> := Bytes} = Item, State) ->
    CallID = call_id(Item),
    require(
        nonblank(CallID) andalso not lists:member(CallID, maps:get(seen, State)),
        duplicate_call_id,
        State
    ),
    Registry = maps:get(functions, State),
    Browser = lists:member(Name, maps:get(browser_names, State)),
    require(Browser orelse maps:is_key(Name, Registry), unregistered_tool, State),
    Namespace = maps:get(<<"namespace">>, Item, null),
    require(Namespace =:= null orelse Namespace =:= Name, invalid_response, State),
    require(selected(Item, State), excluded_tool, State),
    require(
        lists:member(maps:get(<<"status">>, Item, null), [null, <<"completed">>]),
        invalid_response,
        State
    ),
    Args =
        case maps:find(CallID, maps:get(argument_items, State, #{})) of
            {ok, Item} ->
                maps:get(CallID, maps:get(arguments, State));
            {ok, _} ->
                fail(inconsistent_stream, State);
            error ->
                case Browser of
                    true ->
                        <<"browser_", Member/binary>> = Name,
                        case openai_browser_schema:arguments(Member, Bytes) of
                            {ok, Value} -> Value;
                            error -> fail(invalid_arguments, State)
                        end;
                    false ->
                        Definition = maps:get(definition, maps:get(Name, Registry)),
                        Caller = maps:get(<<"caller">>, Item, null),
                        CallerType =
                            case Caller of
                                null ->
                                    <<"direct">>;
                                #{<<"type">> := <<"direct">>} ->
                                    <<"direct">>;
                                #{<<"type">> := <<"program">>, <<"caller_id">> := CallerID} when
                                    is_binary(CallerID)
                                ->
                                    <<"programmatic">>;
                                _ ->
                                    fail(invalid_response, State)
                            end,
                        Allowed = maps:get(<<"allowed_callers">>, Definition, [
                            <<"direct">>, <<"programmatic">>
                        ]),
                        require(
                            is_list(Allowed) andalso lists:member(CallerType, Allowed),
                            excluded_caller,
                            State
                        ),
                        Raw =
                            try
                                json:decode(Bytes)
                            catch
                                error:_ -> fail(invalid_arguments, State)
                            end,
                        require(is_map(Raw) andalso plain(Raw), invalid_arguments, State),
                        case maps:get(parse, maps:get(Name, Registry)) of
                            undefined ->
                                Raw;
                            Parser ->
                                case
                                    try
                                        Parser(Bytes)
                                    catch
                                        _:_ -> error
                                    end
                                of
                                    {ok, Parsed} when is_map(Parsed) ->
                                        require(plain(Parsed), invalid_arguments, State),
                                        Parsed;
                                    _ ->
                                        fail(invalid_arguments, State)
                                end
                        end
                end
        end,
    New = pending(Item, State),
    New#{
        arguments := (maps:get(arguments, New))#{CallID => Args},
        argument_items => (maps:get(argument_items, New, #{}))#{CallID => Item}
    };
function_call(_, State) ->
    fail(invalid_response, State).

%% Record a call that still needs an output.
-spec pending(map(), preflight_state()) -> preflight_state().
pending(Item, State) ->
    ID = call_id(Item),
    Seen = maps:get(seen, State),
    require(nonblank(ID) andalso not lists:member(ID, Seen), duplicate_call_id, State),
    require(maps:get(steps, State) < maps:get(max_steps, State), step_limit, State),
    State#{seen := [ID | Seen], pending := maps:get(pending, State) ++ [Item]}.

%% Validate a server-executed item against the declared tools.
-spec server_item(map(), preflight_state()) -> preflight_state().
server_item(Item, State) ->
    Kind = maps:get(<<"type">>, Item),
    Types = server_item_types(Kind),
    Matching = [
        Tool
     || Tool <- maps:get(tools, State), lists:member(maps:get(<<"type">>, Tool), Types)
    ],
    require(
        Matching =/= [] andalso text(maps:get(<<"id">>, Item, invalid)) andalso
            lists:member(maps:get(<<"status">>, Item, null), [null, <<"completed">>]) andalso
            maps:get(<<"error">>, Item, null) =:= null,
        invalid_server_tool,
        State
    ),
    require(selected(Item, State), excluded_tool, State),
    case Kind of
        <<"clock_call">> ->
            State;
        <<"clock_call_output">> ->
            State;
        <<"mcp_approval_request">> ->
            pending(Item, mcp_item(Item, Matching, State));
        <<"mcp_call">> ->
            mcp_item(Item, Matching, State);
        <<"mcp_list_tools">> ->
            _ = mcp_item(Item, Matching, State),
            Listed = maps:get(<<"tools">>, Item, invalid),
            require(
                is_list(Listed) andalso
                    lists:all(
                        fun(Tool) ->
                            is_map(Tool) andalso text(maps:get(<<"name">>, Tool, invalid)) andalso
                                maps:is_key(<<"input_schema">>, Tool) andalso
                                optional_text(maps:get(<<"description">>, Tool, null))
                        end,
                        Listed
                    ),
                invalid_server_tool,
                State
            ),
            State;
        <<"web_search_call">> ->
            require(
                maps:get(<<"status">>, Item, null) =:= <<"completed">>, invalid_server_tool, State
            ),
            Action = maps:get(<<"action">>, Item, invalid),
            require(web_action(Action), invalid_server_tool, State),
            State;
        <<"file_search_call">> ->
            Queries = maps:get(<<"queries">>, Item, invalid),
            Results = maps:get(<<"results">>, Item, null),
            require(
                maps:get(<<"status">>, Item, null) =:= <<"completed">> andalso text_list(Queries) andalso
                    (Results =:= null orelse
                        (is_list(Results) andalso lists:all(fun file_search_result/1, Results))),
                invalid_server_tool,
                State
            ),
            State;
        <<"code_interpreter_call">> ->
            Container = maps:get(<<"container_id">>, Item, invalid),
            Outputs = maps:get(<<"outputs">>, Item, invalid),
            require(
                maps:get(<<"status">>, Item, null) =:= <<"completed">> andalso text(Container) andalso
                    maps:is_key(<<"code">>, Item) andalso optional_text(maps:get(<<"code">>, Item)) andalso
                    (Outputs =:= null orelse
                        (is_list(Outputs) andalso lists:all(fun code_output/1, Outputs))) andalso
                    lists:any(
                        fun(Tool) ->
                            case maps:get(<<"container">>, Tool, invalid) of
                                Container -> true;
                                #{<<"type">> := <<"auto">>} -> true;
                                _ -> false
                            end
                        end,
                        Matching
                    ),
                invalid_server_tool,
                State
            ),
            State;
        <<"image_generation_call">> ->
            require(
                maps:get(<<"status">>, Item, null) =:= <<"completed">> andalso
                    maps:is_key(<<"result">>, Item) andalso
                    optional_text(maps:get(<<"result">>, Item)) andalso image_fields(Item),
                invalid_server_tool,
                State
            ),
            State
    end.

%% Check a remote tool call against the matching MCP definition.
-spec mcp_item(map(), [map()], preflight_state()) -> preflight_state().
mcp_item(Item, Matching, State) ->
    Label = maps:get(<<"server_label">>, Item, invalid),
    Tools = [Tool || Tool <- Matching, maps:get(<<"server_label">>, Tool, invalid) =:= Label],
    require(nonblank(Label) andalso length(Tools) =:= 1, invalid_mcp, State),
    [Tool] = Tools,
    case maps:get(<<"type">>, Item) of
        <<"mcp_list_tools">> ->
            State;
        Kind ->
            Name = maps:get(<<"name">>, Item, invalid),
            Args = maps:get(<<"arguments">>, Item, invalid),
            require(text(Name) andalso text(Args), invalid_mcp, State),
            Allowed = maps:get(<<"allowed_tools">>, Tool, null),
            Names =
                case Allowed of
                    null -> null;
                    #{<<"tool_names">> := NamesValue} -> NamesValue;
                    Filter when is_map(Filter) -> null;
                    List -> List
                end,
            require(
                Names =:= null orelse (is_list(Names) andalso lists:member(Name, Names)),
                excluded_tool,
                State
            ),
            Policy = mcp_policy(maps:get(<<"require_approval">>, Tool, <<"always">>), Name),
            case Kind of
                <<"mcp_approval_request">> ->
                    require(Policy =/= never, invalid_mcp, State),
                    State;
                <<"mcp_call">> ->
                    Approval = maps:get(<<"approval_request_id">>, Item, null),
                    require(
                        Policy =/= always orelse Approval =/= null, missing_mcp_approval, State
                    ),
                    require(optional_text(maps:get(<<"output">>, Item, null)), invalid_mcp, State),
                    case Approval of
                        null ->
                            State;
                        _ ->
                            History = maps:get(history, State),
                            Requests = [
                                Request
                             || #{<<"type">> := <<"mcp_approval_request">>, <<"id">> := ID} =
                                    Request <- History,
                                ID =:= Approval
                            ],
                            Responses = [
                                Reply
                             || #{
                                    <<"type">> := <<"mcp_approval_response">>,
                                    <<"approval_request_id">> := ID
                                } = Reply <- History,
                                ID =:= Approval
                            ],
                            require(
                                length(Requests) =:= 1 andalso length(Responses) =:= 1,
                                missing_mcp_approval,
                                State
                            ),
                            [Request] = Requests,
                            [Reply] = Responses,
                            require(
                                maps:get(<<"approve">>, Reply, false) =:= true andalso
                                    maps:with(
                                        [<<"server_label">>, <<"name">>, <<"arguments">>], Request
                                    ) =:=
                                        maps:with(
                                            [<<"server_label">>, <<"name">>, <<"arguments">>], Item
                                        ),
                                invalid_mcp,
                                State
                            ),
                            Prior = [
                                Call
                             || #{<<"type">> := <<"mcp_call">>, <<"approval_request_id">> := ID} =
                                    Call <- History,
                                ID =:= Approval
                            ],
                            Used = maps:get(used_approvals, State, []),
                            require(
                                Prior =:= [] andalso not lists:member(Approval, Used),
                                replayed_mcp_approval,
                                State
                            ),
                            State#{used_approvals := [Approval | Used]}
                    end
            end
    end.

%% Apply the configured server and tool selection restrictions.
-spec mcp_policy(openai_request:json_value(), binary()) -> always | never | unknown.
mcp_policy(<<"always">>, _) ->
    always;
mcp_policy(<<"never">>, _) ->
    never;
mcp_policy(null, _) ->
    always;
mcp_policy(Policy, Name) when is_map(Policy) ->
    Matches = [
        Rule
     || Rule <- [<<"always">>, <<"never">>],
        is_map(maps:get(Rule, Policy, null)),
        Filter <- [maps:get(Rule, Policy)],
        not maps:is_key(<<"read_only">>, Filter),
        (not maps:is_key(<<"tool_names">>, Filter) orelse
            (is_list(maps:get(<<"tool_names">>, Filter)) andalso
                lists:member(Name, maps:get(<<"tool_names">>, Filter))))
    ],
    case Matches of
        [<<"always">>] ->
            always;
        [<<"never">>] ->
            never;
        [] when map_size(Policy) =:= 1 ->
            case maps:is_key(<<"always">>, Policy) of
                true -> never;
                false -> always
            end;
        _ ->
            unknown
    end;
mcp_policy(_, _) ->
    unknown.

%% Find the tool definitions applicable to this item.
-spec selected(map(), map()) -> boolean().
selected(Item, State) ->
    Choice = maps:get(<<"tool_choice">>, maps:get(params, State), null),
    case Choice of
        null ->
            true;
        <<"auto">> ->
            true;
        <<"required">> ->
            true;
        #{<<"type">> := <<"allowed_tools">>, <<"tools">> := Choices} when is_list(Choices) ->
            lists:any(
                fun(Selected) ->
                    matches(Item, Selected)
                end,
                Choices
            );
        Selected when is_map(Selected) -> matches(Item, Selected);
        <<"none">> ->
            not lists:member(maps:get(<<"type">>, Item), [
                <<"function_call">>, <<"computer_call">>, <<"mcp_approval_request">>
            ]);
        _ ->
            false
    end.

%% Compare an output item with a tool declaration.
-spec matches(map(), map()) -> boolean().
matches(#{<<"type">> := <<"function_call">>, <<"name">> := Name}, #{
    <<"type">> := <<"function">>, <<"name">> := Name
}) ->
    true;
matches(#{<<"type">> := <<"computer_call">>}, #{<<"type">> := Type}) ->
    lists:member(Type, [<<"computer">>, <<"computer_use">>, <<"computer_use_preview">>]);
matches(
    #{<<"type">> := Kind} = Item, #{<<"type">> := <<"mcp">>, <<"server_label">> := Label} = Choice
) ->
    lists:member(Kind, [<<"mcp_call">>, <<"mcp_approval_request">>, <<"mcp_list_tools">>]) andalso
        maps:get(<<"server_label">>, Item, null) =:= Label andalso
        (not maps:is_key(<<"name">>, Choice) orelse
            maps:get(<<"name">>, Choice) =:= maps:get(<<"name">>, Item, null));
matches(#{<<"type">> := Kind}, #{<<"type">> := Type}) ->
    lists:member(Type, server_item_types(Kind));
matches(_, _) ->
    false.

-doc "Enumerate the supported server-executed tools.".
-spec server_types() -> nonempty_list(<<_:24, _:_*8>>).
server_types() ->
    [
        <<"web_search">>,
        <<"web_search_2025_08_26">>,
        <<"web_search_preview">>,
        <<"web_search_preview_2025_03_11">>,
        <<"file_search">>,
        <<"code_interpreter">>,
        <<"image_generation">>,
        <<"clock">>,
        <<"mcp">>
    ].

%% Map a server tool to its recognized output item kinds.
-spec server_item_types(binary()) -> [binary()].
server_item_types(<<"clock_call">>) ->
    [<<"clock">>];
server_item_types(<<"clock_call_output">>) ->
    [<<"clock">>];
server_item_types(<<"web_search_call">>) ->
    lists:sublist(server_types(), 4);
server_item_types(<<"file_search_call">>) ->
    [<<"file_search">>];
server_item_types(<<"code_interpreter_call">>) ->
    [<<"code_interpreter">>];
server_item_types(<<"image_generation_call">>) ->
    [<<"image_generation">>];
server_item_types(Kind) when
    Kind =:= <<"mcp_call">>; Kind =:= <<"mcp_list_tools">>; Kind =:= <<"mcp_approval_request">>
->
    [<<"mcp">>];
server_item_types(_) ->
    [].

%% Calls may overlap, but every output consumes exactly one preceding call.
-spec validate_clocks([map()], [map()], invalid_response | invalid_history, map()) -> ok.
validate_clocks(Items, Previous, Error, State) ->
    Occupied = maps:from_list([{CallID, used} || #{<<"call_id">> := CallID} <- Previous]),
    Calls = lists:foldl(
        fun
            (#{<<"type">> := Kind} = Item, Acc) when
                Kind =:= <<"clock_call">>; Kind =:= <<"clock_call_output">>
            ->
                ID = maps:get(<<"call_id">>, Item, null),
                require(text(ID), Error, State),
                case Kind of
                    <<"clock_call">> ->
                        require(not maps:is_key(ID, Acc), Error, State),
                        Acc#{ID => pending};
                    _ ->
                        require(
                            maps:get(ID, Acc, missing) =:= pending andalso
                                timestamp(maps:get(<<"output">>, Item, null)),
                            Error,
                            State
                        ),
                        Acc#{ID => complete}
                end;
            (#{<<"type">> := Kind} = Item, Acc) when
                Kind =:= <<"current_time_reminder">>; Kind =:= <<"reasoning_deadline">>
            ->
                require(text(maps:get(<<"id">>, Item, null)), Error, State),
                Valid =
                    case Kind of
                        <<"current_time_reminder">> ->
                            timestamp(maps:get(<<"current_time">>, Item, null));
                        _ ->
                            timestamp(maps:get(<<"deadline">>, Item, null)) andalso
                                lists:member(maps:get(<<"reason">>, Item, null), [
                                    <<"activated">>, <<"turn_start">>, <<"updated">>
                                ])
                    end,
                require(Valid, Error, State),
                Acc;
            (#{<<"call_id">> := ID}, Acc) ->
                require(maps:get(ID, Acc, used) =:= used, Error, State),
                Acc#{ID => used};
            (_, Acc) ->
                Acc
        end,
        Occupied,
        Items
    ),
    require(not lists:member(pending, maps:values(Calls)), Error, State).

%% Validate the supplied timestamp representation.
-spec timestamp(openai_request:json_value() | undefined) -> boolean().
timestamp(Value) when is_binary(Value) ->
    case
        re:run(
            Value,
            <<"^([0-9]{4})-([0-9]{2})-([0-9]{2})[Tt](?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](?:[.][0-9]+)?(?:Z|[+]00:00)\\z">>,
            [{capture, all_but_first, binary}]
        )
    of
        {match, [Year, Month, Day]} ->
            Year =/= <<"0000">> andalso
                calendar:valid_date(
                    binary_to_integer(Year), binary_to_integer(Month), binary_to_integer(Day)
                );
        nomatch ->
            false
    end;
timestamp(_) ->
    false.

-doc "Check prior input items and preserve call order.".
-spec history([map()], map()) -> ok.
history(History, State) ->
    require(
        is_list(History) andalso lists:all(fun is_map/1, History) andalso plain(History),
        invalid_history,
        State
    ),
    {_, _} = history_ids(History),
    validate_clocks(History, [], invalid_history, State),
    Defined = [
        maps:get(<<"id">>, Item)
     || Item <- History,
        is_map(Item),
        is_binary(maps:get(<<"id">>, Item, null)),
        maps:get(<<"type">>, Item, null) =/= <<"item_reference">>,
        (maps:is_key(<<"type">>, Item) orelse maps:is_key(<<"role">>, Item) orelse
            maps:is_key(<<"content">>, Item))
    ],
    require(unique(Defined), invalid_history, State),
    {AllCalls, AllReturned, _} = lists:foldl(
        fun(Item, {Calls, Returned, Prefix}) ->
            require(is_map(Item), invalid_history, State),
            {NewCalls, NewReturned} =
                case maps:get(<<"type">>, Item, <<"message">>) of
                    Kind when
                        Kind =:= <<"function_call">>;
                        Kind =:= <<"computer_call">>;
                        Kind =:= <<"mcp_approval_request">>
                    ->
                        ID = call_id(Item),
                        require(
                            nonblank(ID) andalso not maps:is_key(ID, Calls), invalid_history, State
                        ),
                        case Kind of
                            <<"function_call">> ->
                                Name = maps:get(<<"name">>, Item, invalid),
                                Args = maps:get(<<"arguments">>, Item, invalid),
                                Names = [
                                    maps:get(<<"name">>, Tool)
                                 || #{<<"type">> := <<"function">>} = Tool <- maps:get(tools, State)
                                ],
                                require(
                                    lists:member(Name, Names) andalso text(Args),
                                    invalid_history,
                                    State
                                ),
                                Parsed =
                                    try
                                        json:decode(Args)
                                    catch
                                        error:_ -> fail(invalid_history, State)
                                    end,
                                require(
                                    is_map(Parsed) andalso plain(Parsed), invalid_history, State
                                ),
                                Namespace = maps:get(<<"namespace">>, Item, null),
                                require(
                                    Namespace =:= null orelse Namespace =:= Name,
                                    invalid_history,
                                    State
                                );
                            <<"computer_call">> ->
                                require(
                                    maps:get(computer, State) =/= null andalso
                                        openai_computer_tools:validate_call(Item) =:= ok,
                                    invalid_history,
                                    State
                                );
                            <<"mcp_approval_request">> ->
                                _ = server_item(Item, State#{
                                    history := Prefix,
                                    steps := 0,
                                    max_steps := 9007199254740991,
                                    params := #{},
                                    pending := [],
                                    seen := [],
                                    used_approvals => []
                                }),
                                ok
                        end,
                        require(
                            lists:member(maps:get(<<"status">>, Item, null), [null, <<"completed">>]),
                            invalid_history,
                            State
                        ),
                        {Calls#{ID => Kind}, Returned};
                    Kind when
                        Kind =:= <<"function_call_output">>;
                        Kind =:= <<"computer_call_output">>;
                        Kind =:= <<"mcp_approval_response">>
                    ->
                        ID =
                            case Kind of
                                <<"mcp_approval_response">> ->
                                    maps:get(<<"approval_request_id">>, Item, invalid);
                                _ ->
                                    call_id(Item)
                            end,
                        Expected =
                            case Kind of
                                <<"function_call_output">> -> <<"function_call">>;
                                <<"computer_call_output">> -> <<"computer_call">>;
                                _ -> <<"mcp_approval_request">>
                            end,
                        require(
                            maps:get(ID, Calls, invalid) =:= Expected andalso
                                not lists:member(ID, Returned),
                            invalid_history,
                            State
                        ),
                        case Kind of
                            <<"function_call_output">> ->
                                require(
                                    output(maps:get(<<"output">>, Item, invalid)) =/= error,
                                    invalid_history,
                                    State
                                );
                            <<"computer_call_output">> ->
                                require(computer_output(Item), invalid_history, State);
                            <<"mcp_approval_response">> ->
                                require(
                                    is_boolean(maps:get(<<"approve">>, Item, invalid)),
                                    invalid_history,
                                    State
                                )
                        end,
                        {Calls, [ID | Returned]};
                    <<"item_reference">> ->
                        require(maps:get(ledger, State, null) =:= null, invalid_history, State),
                        {Calls, Returned};
                    <<"message">> ->
                        Role = maps:get(<<"role">>, Item, null),
                        Content = maps:get(<<"content">>, Item, null),
                        Opaque =
                            Role =:= null andalso maps:is_key(<<"id">>, Item) andalso
                                not maps:is_key(<<"content">>, Item),
                        ValidMessage =
                            lists:member(Role, [
                                <<"user">>, <<"assistant">>, <<"system">>, <<"developer">>
                            ]) andalso
                                (text(Content) orelse
                                    (output(Content) =/= error andalso
                                        (Role =:= <<"user">> orelse
                                            not lists:any(
                                                fun
                                                    (#{<<"type">> := <<"input_audio">>}) -> true;
                                                    (_) -> false
                                                end,
                                                Content
                                            ))) orelse
                                    (Role =:= <<"assistant">> andalso message_parts(Content))),
                        require(
                            ValidMessage orelse
                                (Opaque andalso maps:get(ledger, State, null) =:= null),
                            invalid_history,
                            State
                        ),
                        {Calls, Returned};
                    <<"configuration_update">> ->
                        require(not maps:is_key(<<"tools">>, Item), invalid_history, State),
                        {Calls, Returned};
                    Kind ->
                        case server_item_types(Kind) of
                            [] ->
                                require(
                                    lists:member(Kind, [
                                        <<"reasoning">>,
                                        <<"compaction">>,
                                        <<"current_time_reminder">>,
                                        <<"reasoning_deadline">>,
                                        <<"compaction_trigger">>
                                    ]),
                                    invalid_history,
                                    State
                                );
                            _ ->
                                _ = server_item(Item, State#{
                                    history := Prefix, params := #{}, used_approvals => []
                                }),
                                ok
                        end,
                        {Calls, Returned}
                end,
            {NewCalls, NewReturned, Prefix ++ [Item]}
        end,
        {#{}, [], []},
        History
    ),
    require(
        lists:sort(maps:keys(AllCalls)) =:= lists:sort(AllReturned), unresolved_receipts, State
    ),
    ok.

%% Validate a computer call's supplied observation.
-spec computer_output(#{binary() => term()}) -> boolean().
computer_output(Item) ->
    case maps:get(<<"output">>, Item, invalid) of
        #{<<"type">> := <<"computer_screenshot">>} = Image ->
            lists:any(
                fun(Key) ->
                    nonblank(maps:get(Key, Image, null))
                end,
                [<<"image_url">>, <<"file_id">>]
            ) andalso
                lists:all(
                    fun(Key) ->
                        optional_text(maps:get(Key, Image, null))
                    end,
                    [<<"image_url">>, <<"file_id">>]
                );
        _ ->
            false
    end.

%% Collect the identifiers already present in conversation history.
-spec history_ids([map()]) -> {[binary()], [binary()]}.
history_ids(History) ->
    lists:foldl(
        fun(Item, {Native, Seen}) ->
            ID = maps:get(<<"id">>, Item, null),
            Call = maps:get(<<"call_id">>, Item, null),
            Kind = maps:get(<<"type">>, Item, null),
            {
                [Value || Value <- [ID], is_binary(Value)] ++ Native,
                [
                    Value
                 || Value <- [
                        case Kind of
                            <<"mcp_approval_request">> -> ID;
                            _ -> Call
                        end
                    ],
                    is_binary(Value)
                ] ++ Seen
            }
        end,
        {[], []},
        History
    ).

-doc "Extract the identifier used to match a call with its output.".
-spec call_id(map()) -> term().
call_id(#{<<"type">> := <<"mcp_approval_request">>} = Item) ->
    maps:get(<<"id">>, Item, invalid);
call_id(Item) ->
    maps:get(<<"call_id">>, Item, invalid).

-doc "Validate a supplied tool result before appending it to history.".
-spec output(term()) -> {ok, binary() | [map()]} | error.
output(Value) when is_binary(Value) ->
    case text(Value) of
        true -> {ok, Value};
        false -> error
    end;
output(Values) when is_list(Values) ->
    case lists:all(fun output_block/1, Values) of
        true -> {ok, Values};
        false -> error
    end;
output(_) ->
    error.

%% Check the shape of a structured tool output block.
-spec output_block(openai_request:json_value() | undefined) -> boolean().
output_block(#{<<"type">> := <<"input_audio">>} = Part) ->
    maps:keys(Part) --
        [<<"type">>, <<"audio_url">>, <<"file_id">>, <<"format">>, <<"prompt_cache_breakpoint">>] =:=
        [] andalso
        valid_cache(maps:get(<<"prompt_cache_breakpoint">>, Part, null)) andalso
        audio_source(
            maps:find(<<"file_id">>, Part),
            maps:find(<<"audio_url">>, Part),
            maps:get(<<"format">>, Part, absent)
        );
output_block(#{<<"type">> := Kind} = Block) ->
    Allowed =
        case Kind of
            <<"input_text">> ->
                [<<"text">>];
            <<"input_image">> ->
                [<<"file_id">>, <<"image_url">>, <<"detail">>];
            <<"input_file">> ->
                [<<"file_data">>, <<"file_id">>, <<"file_url">>, <<"filename">>, <<"detail">>];
            _ ->
                invalid
        end,
    case Allowed of
        invalid ->
            false;
        _ ->
            maps:without([<<"type">>, <<"prompt_cache_breakpoint">> | Allowed], Block) =:= #{} andalso
                lists:all(
                    fun(Key) ->
                        case maps:find(Key, Block) of
                            error -> true;
                            {ok, Value} -> optional_text(Value)
                        end
                    end,
                    Allowed -- [<<"detail">>]
                ) andalso
                case Kind of
                    <<"input_text">> ->
                        text(maps:get(<<"text">>, Block, invalid));
                    <<"input_image">> ->
                        lists:any(
                            fun(Key) ->
                                nonblank(maps:get(Key, Block, null))
                            end,
                            [<<"image_url">>, <<"file_id">>]
                        ) andalso
                            lists:member(maps:get(<<"detail">>, Block, null), [
                                null, <<"auto">>, <<"low">>, <<"high">>, <<"original">>
                            ]);
                    <<"input_file">> ->
                        lists:any(
                            fun(Key) ->
                                nonblank(maps:get(Key, Block, null))
                            end,
                            [<<"file_data">>, <<"file_id">>, <<"file_url">>]
                        ) andalso
                            lists:member(maps:get(<<"detail">>, Block, <<"auto">>), [
                                <<"auto">>, <<"low">>, <<"high">>
                            ])
                end andalso
                valid_cache(maps:get(<<"prompt_cache_breakpoint">>, Block, null))
    end;
output_block(_) ->
    false.

%% Verify the cache reference before including it in the request.
-spec valid_cache(openai_request:json_value() | undefined) -> boolean().
valid_cache(null) ->
    true;
valid_cache(#{<<"mode">> := <<"explicit">>} = Cache) ->
    maps:keys(Cache) -- [<<"mode">>, <<"ttl">>] =:= [] andalso
        lists:member(maps:get(<<"ttl">>, Cache, <<"30m">>), [<<"30m">>, <<"12h">>]);
valid_cache(_) ->
    false.

%% Check the audio source against the declared input representation.
-spec audio_source(error | {ok, term()}, error | {ok, term()}, term()) -> boolean().
audio_source({ok, ID}, error, Format) ->
    nonblank(ID) andalso audio_format(undefined, Format, undefined);
audio_source(error, {ok, <<"data:", Rest/binary>>}, Format) when
    byte_size(Rest) =< 50 * 1024 * 1024 - 5
->
    case binary:split(Rest, <<";base64,">>) of
        [Mime, Payload] when byte_size(Payload) rem 4 =:= 0, byte_size(Payload) > 0 ->
            Canonical =
                case Mime of
                    <<"audio/wave">> -> <<"audio/wav">>;
                    <<"audio/x-wav">> -> <<"audio/wav">>;
                    <<"audio/mp3">> -> <<"audio/mpeg">>;
                    <<"audio/m4a">> -> <<"audio/mp4">>;
                    <<"audio/x-m4a">> -> <<"audio/mp4">>;
                    _ -> Mime
                end,
            Padding =
                case binary:part(Payload, byte_size(Payload) - 2, 2) of
                    <<"==">> -> 2;
                    <<_, $=>> -> 1;
                    _ -> 0
                end,
            audio_format(Canonical, Format, byte_size(Payload) div 4 * 3 - Padding) andalso
                re:run(Payload, <<"^[A-Za-z0-9+/]+={0,2}\\z">>, [{capture, none}]) =:= match;
        _ ->
            false
    end;
audio_source(_, _, _) ->
    false.

%% Validate format options for the selected audio representation.
-spec audio_format(undefined | binary(), term(), undefined | integer()) -> boolean().
audio_format(undefined, absent, _) ->
    true;
audio_format(Mime, absent, _) ->
    container_format(Mime);
audio_format(Mime, #{<<"type">> := Type}, _) when Mime =/= undefined, Mime =/= Type -> false;
audio_format(_, #{<<"type">> := <<"audio/pcm">>, <<"sample_rate">> := Rate} = Format, Bytes) ->
    map_size(Format) =:= 2 andalso is_integer(Rate) andalso Rate >= 8000 andalso Rate =< 48000 andalso
        (Bytes =:= undefined orelse
            (Bytes rem 2 =:= 0 andalso Bytes * 40 >= Rate andalso Bytes =< Rate * 2400));
audio_format(_, #{<<"type">> := Type} = Format, _) ->
    map_size(Format) =:= 1 andalso container_format(Type);
audio_format(_, _, _) ->
    false.

%% Recognize formats that already carry container metadata.
-spec container_format(openai_request:json_value() | undefined) -> boolean().
container_format(Type) ->
    lists:member(Type, [
        <<"audio/wav">>, <<"audio/mpeg">>, <<"audio/mp4">>, <<"audio/webm">>, <<"audio/ogg">>
    ]).

%% Check the content parts of a prior conversation message.
-spec message_parts(openai_request:json_value() | undefined) -> boolean().
message_parts(Parts) when is_list(Parts) ->
    lists:all(
        fun
            (#{<<"type">> := <<"output_text">>, <<"text">> := Text}) ->
                text(Text);
            (#{<<"type">> := <<"refusal">>, <<"refusal">> := Text}) ->
                text(Text);
            (_) ->
                false
        end,
        Parts
    );
message_parts(_) ->
    false.

%% Verify that the terminal item is suitable for history.
-spec final_item(openai_request:json_value() | undefined) -> boolean().
final_item(#{<<"type">> := <<"message">>} = Item) ->
    maps:get(<<"phase">>, Item, null) =/= <<"commentary">>;
final_item(#{<<"type">> := Kind}) ->
    Kind =/= <<"mcp_approval_request">> andalso server_item_types(Kind) =/= [];
final_item(_) ->
    false.

%% Validate the action recorded by a web search item.
-spec web_action(openai_request:json_value() | undefined) -> boolean().
web_action(#{<<"type">> := <<"search">>} = Action) ->
    optional_text(maps:get(<<"query">>, Action, null)) andalso
        (not maps:is_key(<<"queries">>, Action) orelse text_list(maps:get(<<"queries">>, Action))) andalso
        case maps:get(<<"sources">>, Action, []) of
            List when is_list(List) ->
                lists:all(
                    fun
                        (#{<<"type">> := <<"url">>, <<"url">> := URL}) ->
                            text(URL);
                        (_) ->
                            false
                    end,
                    List
                );
            _ ->
                false
        end;
web_action(#{<<"type">> := <<"open_page">>} = Action) ->
    optional_text(maps:get(<<"url">>, Action, null));
web_action(#{<<"type">> := <<"find_in_page">>, <<"url">> := URL, <<"pattern">> := Pattern}) ->
    text(URL) andalso text(Pattern);
web_action(_) ->
    false.

%% Check a retained file search match.
-spec file_search_result(openai_request:json_value() | undefined) -> boolean().
file_search_result(Value) when is_map(Value) ->
    lists:all(
        fun(Key) ->
            optional_text(maps:get(Key, Value, null))
        end,
        [<<"file_id">>, <<"filename">>, <<"text">>]
    ) andalso
        (not maps:is_key(<<"score">>, Value) orelse is_number(maps:get(<<"score">>, Value))) andalso
        case maps:get(<<"attributes">>, Value, null) of
            null ->
                true;
            Attrs when is_map(Attrs) ->
                lists:all(
                    fun(FieldValue) ->
                        is_number(FieldValue) orelse is_binary(FieldValue) orelse
                            is_boolean(FieldValue)
                    end,
                    maps:values(Attrs)
                );
            _ ->
                false
        end;
file_search_result(_) ->
    false.

%% Validate a code interpreter result block.
-spec code_output(openai_request:json_value() | undefined) -> boolean().
code_output(#{<<"type">> := <<"logs">>, <<"logs">> := Logs}) ->
    text(Logs);
code_output(#{<<"type">> := <<"image">>, <<"url">> := URL}) ->
    text(URL);
code_output(_) ->
    false.

%% Check image fields and their source selection.
-spec image_fields(#{binary() => term()}) -> boolean().
image_fields(Item) ->
    optional_text(maps:get(<<"revised_prompt">>, Item, null)) andalso
        optional_text(maps:get(<<"size">>, Item, null)) andalso
        lists:member(maps:get(<<"action">>, Item, null), [
            null, <<"generate">>, <<"edit">>, <<"auto">>
        ]) andalso
        lists:member(maps:get(<<"background">>, Item, null), [
            null, <<"transparent">>, <<"opaque">>, <<"auto">>
        ]) andalso
        lists:member(maps:get(<<"output_format">>, Item, null), [
            null, <<"png">>, <<"webp">>, <<"jpeg">>, <<"gif">>, <<"svg">>
        ]) andalso
        lists:member(maps:get(<<"quality">>, Item, null), [
            null, <<"low">>, <<"medium">>, <<"high">>, <<"xhigh">>, <<"max">>, <<"auto">>
        ]).

-doc "Require a correctly shaped observation before continuing.".
-spec observation([map()]) -> boolean().
observation(History) ->
    lists:any(
        fun
            (#{<<"role">> := <<"user">>, <<"content">> := Content}) when is_binary(Content) ->
                nonblank(Content);
            (#{<<"role">> := <<"user">>, <<"content">> := Content}) when is_list(Content) ->
                output(Content) =/= error andalso
                    lists:any(
                        fun(Block) ->
                            maps:get(<<"type">>, Block) =/= <<"input_text">> orelse
                                nonblank(maps:get(<<"text">>, Block, <<>>))
                        end,
                        Content
                    );
            (_) ->
                false
        end,
        History
    ).

-doc "Check a plain value for the accepted wire representation.".
-spec plain(term()) -> boolean().
plain(Value) when is_binary(Value) ->
    text(Value);
plain(Value) when is_integer(Value); is_float(Value); is_boolean(Value); Value =:= null ->
    true;
plain(Value) when is_list(Value) ->
    lists:all(fun plain/1, Value);
plain(Value) when is_map(Value) ->
    lists:all(
        fun({Key, Item}) ->
            text(Key) andalso plain(Item)
        end,
        maps:to_list(Value)
    );
plain(_) ->
    false.

-doc "Require well-formed text before encoding.".
-spec text(term()) -> boolean().
text(Value) when is_binary(Value) ->
    is_binary(unicode:characters_to_binary(Value, utf8, utf8));
text(_) ->
    false.

%% Reject empty or whitespace-only input.
-spec nonblank(openai_request:json_value() | undefined) -> boolean().
nonblank(Value) ->
    text(Value) andalso string:trim(Value) =/= <<>>.

%% Permit absent text or a valid text value.
-spec optional_text(openai_request:json_value() | undefined) -> boolean().
optional_text(null) ->
    true;
optional_text(Value) ->
    text(Value).

%% Validate every member of a text collection.
-spec text_list(openai_request:json_value() | undefined) -> boolean().
text_list(Value) ->
    is_list(Value) andalso lists:all(fun text/1, Value).

%% Reject duplicate identifiers before dispatch.
-spec unique([binary()]) -> boolean().
unique(Values) ->
    length(Values) =:= length(lists:usort(Values)).

%% Check the lower bound of an integer option.
-spec integer(openai_request:json_value(), 0 | 1) -> boolean().
integer(Value, Min) ->
    is_integer(Value) andalso Value >= Min andalso Value =< ?MAX_INTEGER.

%% Stop validation when a required condition fails.
-spec need(true) -> ok.
need(true) ->
    ok;
need(false) ->
    throw(runner_invalid_argument).

%% Associate a failed condition with its public diagnostic.
-spec require(boolean(), atom(), map()) -> ok.
require(true, _, _) ->
    ok;
require(false, Kind, State) ->
    fail(Kind, State).

-doc "Raise the selected preflight error without private callback data.".
-spec fail(atom() | {request_failed | tool_failed, openai:error()}, map()) -> no_return().
fail(Kind, State) ->
    throw({runner_error, Kind, State}).

%% Reject malformed runner input before execution.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:272>>}}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid Responses runner arguments">>}}.
