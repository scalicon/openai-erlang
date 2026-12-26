%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_runner).

-moduledoc "Explicit foreground Responses workflows over registered application callbacks. Handles borrow their toolsets; callbacks own their external effects. Pull cursors belong to the process that starts iteration.".

-export([
    registered_function/3,
    new/2,
    run/3,
    iterate/3,
    next/1,
    supply_outputs/2,
    append_user_text/2,
    cancel/1,
    close_cursor/1,
    close/1
]).
-export([check/1]).

-export_type([runner/0, cursor/0, turn/0, registered_function/0, definition/0, options/0]).

-doc "Client-bound runner that permits one active run at a time.".
-opaque runner() :: openai_tool_lifecycle:handle().
-doc """
Owner-bound Responses iteration. Advance using the returned generation or close the cursor.
""".
-opaque cursor() :: #{
    runner := runner(),
    token := reference(),
    generation := non_neg_integer(),
    owner := pid(),
    done := boolean()
}.
-doc "Response snapshot and pending outputs for a step of a pull iteration.".
-type turn() :: #{
    response := openai_response:response(),
    pending := [map()],
    final := boolean(),
    cursor := cursor(),
    step := pos_integer(),
    tools_executed := boolean(),
    attempted_call_ids := [binary()],
    completed_call_ids := [binary()]
}.
-doc "Function schema and explicit local handler with execution policy.".
-type registered_function() :: #{
    definition := map(),
    execute := fun((map()) -> term()),
    parse := undefined | fun((binary()) -> term()),
    allow_output_override := boolean(),
    independent := boolean()
}.
-doc "Tools and application callbacks available to the runner.".
-type definition() :: #{
    browser => null | openai_browser_tools:toolset(),
    computer => null | openai_computer_tools:toolset(),
    functions => [registered_function()],
    early_execution => null | #{functions => [binary()], computer => boolean()}
}.
-doc "Execution, tool and history controls for one response loop.".
-type options() :: #{
    max_steps => pos_integer() | null,
    stream => boolean(),
    eager => boolean(),
    max_concurrent_calls => pos_integer(),
    on_event => null | fun((map()) -> term()),
    cancelled => null | fun(() -> boolean()),
    approve_safety_checks => null | fun((map()) -> boolean()),
    before_action => null | fun((map()) -> boolean()),
    ledger => map() | null,
    context_budget => map() | null,
    on_diagnostic => null | fun((map()) -> term()),
    approve_mcp => null | fun((map()) -> boolean()),
    before_early_call => null | fun((map()) -> execute | defer),
    request_options => openai_request:resource_options()
}.
-type failure() :: {error, openai:error()}.

-type run_state() :: #{
    client := openai:client(),
    runner := runner(),
    token := reference(),
    options := options(),
    atom() => term()
}.

-doc """
Pair a function definition with its execution callback for explicit runner use. Registration
does not invoke the callback.
""".
-spec registered_function(map(), fun((map()) -> term()), map()) ->
    {ok, registered_function()} | failure().
registered_function(Definition, Execute, Options) ->
    openai_runner_contract:registration(Definition, Execute, Options).

-doc """
Register a client-bound Responses runner with explicit application tools. Close it after use.
""".
-spec new(openai:client(), definition()) -> {ok, runner()} | failure().
new(Client, Definition) ->
    case openai_runner_contract:definition(Client, Definition) of
        {ok, Data} -> openai_tool_lifecycle:new(Client, responses_runner, Data);
        Error -> Error
    end.

-doc """
Reject new work and report draining while an operation is active. The client remains
caller-owned.
""".
-spec close(runner()) -> {ok, #{status := closed | draining}} | failure().
close(Runner) ->
    openai_tool_lifecycle:close(Runner, responses_runner).

-doc """
Reserve the runner and return an owner-bound pull cursor. Advance it with next or release it
with close_cursor.
""".
-spec iterate(runner(), openai_responses:create_params(), options()) -> {ok, cursor()} | failure().
iterate(Runner, Params, Options) ->
    case openai_tool_lifecycle:enter(Runner, responses_runner) of
        {ok, Token, Definition} ->
            try openai_runner_contract:start(Params, Options, Definition) of
                {ok, Initial} ->
                    State = Initial#{runner => Runner, token => Token, definition => Definition},
                    ok = openai_tool_lifecycle:cursor(Runner, Token, State),
                    {ok, #{
                        runner => Runner,
                        token => Token,
                        generation => 0,
                        owner => self(),
                        done => false
                    }};
                Error ->
                    _ = openai_tool_lifecycle:finish(Runner, Token, Definition),
                    Error
            catch
                throw:{runner_error, Kind, Partial} ->
                    _ = openai_tool_lifecycle:finish(Runner, Token, Definition),
                    failure(Kind, Partial)
            end;
        Error ->
            Error
    end.

-doc """
Run the response loop to completion and return the final result or an error with partial
progress.
""".
-spec run(runner(), openai_responses:create_params(), options()) ->
    {ok, openai_response:response()} | failure().
run(Runner, Params, Options) ->
    case iterate(Runner, Params, Options) of
        {ok, Cursor} -> drain(Cursor);
        Error -> Error
    end.

%% Advance successive turns and release the cursor on exit.
-spec drain(cursor()) -> eos | {ok, openai_response:response()} | failure().
drain(Cursor) ->
    case next(Cursor) of
        {ok, #{final := true, response := Response}, _} -> {ok, Response};
        {ok, _, Next} -> drain(Next);
        Error -> Error
    end.

-doc """
Advance the current cursor generation once and use the returned cursor for the next step. A
completed cursor returns eos.
""".
-spec next(cursor()) -> {ok, turn(), cursor()} | eos | failure().
next(#{owner := Owner, done := true}) when Owner =:= self() ->
    eos;
next(
    #{runner := Runner, token := Token, generation := Generation, owner := Owner, done := false} =
        Cursor
) when Owner =:= self() ->
    case openai_tool_lifecycle:cursor_call(Runner, Token, {take, Generation}) of
        {ok, State} ->
            try
                check(State),
                Advanced = advance(State),
                Final = maps:get(final, Advanced),
                Next =
                    case Final of
                        true ->
                            case finish(Advanced) of
                                ok ->
                                    ok;
                                {error, CleanupError} ->
                                    fail({request_failed, CleanupError}, Advanced)
                            end,
                            Cursor#{done := true, generation := Generation + 1};
                        false ->
                            {ok, NewGeneration} = openai_tool_lifecycle:cursor_call(
                                Runner, Token, {store, Generation, Advanced}
                            ),
                            Cursor#{generation := NewGeneration}
                    end,
                Turn = #{
                    response => maps:get(response, Advanced),
                    pending => [
                        Call
                     || Call <- maps:get(pending, Advanced),
                        not maps:is_key(
                            openai_runner_contract:call_id(Call), maps:get(early_outputs, Advanced)
                        )
                    ],
                    final => Final,
                    cursor => Next,
                    step => maps:get(steps, Advanced),
                    tools_executed => maps:get(turn_executed, Advanced, false),
                    attempted_call_ids => maps:get(attempted, Advanced),
                    completed_call_ids => maps:get(completed, Advanced)
                },
                {ok, Turn, Next}
            catch
                throw:{runner_error, Kind, Partial} ->
                    _ = finish(Partial),
                    failure(Kind, Partial)
            end;
        Error ->
            Error
    end;
next(_) ->
    invalid().

-doc "Supply outputs for pending calls before advancing the turn.".
-spec supply_outputs(turn(), [map()]) -> ok | failure().
supply_outputs(#{cursor := Cursor}, Outputs) when is_list(Outputs) ->
    edit(Cursor, fun(State) ->
        Pending = maps:get(pending, State),
        Functions = maps:get(functions, State),
        Allowed = [
            openai_runner_contract:call_id(Call)
         || #{<<"type">> := <<"function_call">>, <<"name">> := Name} = Call <- Pending,
            case maps:find(Name, Functions) of
                {ok, #{allow_output_override := true}} ->
                    not maps:is_key(
                        openai_runner_contract:call_id(Call), maps:get(early_outputs, State)
                    );
                _ ->
                    false
            end
        ],
        Pairs = [
            {maps:get(<<"call_id">>, Output, invalid), Output}
         || Output <- Outputs, is_map(Output)
        ],
        Valid =
            length(Pairs) =:= length(Outputs) andalso
                length(Pairs) =:= length(lists:ukeysort(1, Pairs)) andalso
                lists:all(
                    fun({ID, Output}) ->
                        lists:member(ID, Allowed) andalso
                            maps:without([<<"type">>, <<"call_id">>, <<"output">>], Output) =:= #{} andalso
                            maps:get(<<"type">>, Output, invalid) =:= <<"function_call_output">> andalso
                            openai_runner_contract:output(maps:get(<<"output">>, Output, invalid)) =/=
                                error
                    end,
                    Pairs
                ),
        case Valid of
            true -> {ok, #{supplied => maps:from_list(Pairs)}};
            false -> invalid()
        end
    end);
supply_outputs(_, _) ->
    invalid().

-doc "Append user input to the active turn without sending it yet.".
-spec append_user_text(turn(), binary()) -> ok | failure().
append_user_text(#{cursor := Cursor}, Text) when is_binary(Text) ->
    case openai_runner_contract:text(Text) andalso string:trim(Text) =/= <<>> of
        true ->
            edit(Cursor, fun(State) ->
                {ok, #{
                    user_text => maps:get(user_text, State) ++
                        [#{<<"role">> => <<"user">>, <<"content">> => Text}]
                }}
            end);
        false ->
            invalid()
    end;
append_user_text(_, _) ->
    invalid().

%% Update only the current owner’s cursor generation.
-spec edit(cursor(), fun((run_state()) -> {ok, map()} | failure())) -> ok | failure().
edit(
    #{runner := Runner, token := Token, generation := Generation, owner := Owner, done := false},
    Action
) when Owner =:= self() ->
    case openai_tool_lifecycle:cursor_call(Runner, Token, {peek, Generation}) of
        {ok, State} ->
            case Action(State) of
                {ok, Patch} ->
                    openai_tool_lifecycle:cursor_call(Runner, Token, {edit, Generation, Patch});
                Error ->
                    Error
            end;
        Error ->
            Error
    end;
edit(_, _) ->
    invalid().

-doc "Request cancellation of an active cursor without replaying outstanding calls.".
-spec cancel(cursor()) -> ok | failure().
cancel(#{runner := Runner, token := Token, done := false}) ->
    openai_tool_lifecycle:cursor_call(Runner, Token, cancel);
cancel(#{done := true}) ->
    ok;
cancel(_) ->
    invalid().

-doc "Release the cursor admission and discard unfinished turn state.".
-spec close_cursor(cursor()) -> ok | failure().
close_cursor(#{owner := Owner, done := true}) when Owner =:= self() ->
    ok;
close_cursor(#{
    runner := Runner, token := Token, generation := Generation, owner := Owner, done := false
}) when Owner =:= self() ->
    case openai_tool_lifecycle:cursor_call(Runner, Token, {take, Generation}) of
        {ok, State} -> finish(State);
        Error -> Error
    end;
close_cursor(_) ->
    invalid().

%% Equivalent to `openai_tool_lifecycle:finish(Runner, Token, Definition)`.
-spec finish(run_state()) -> ok | failure().
finish(#{runner := Runner, token := Token, definition := Definition}) ->
    openai_tool_lifecycle:finish(Runner, Token, Definition).

%% Send a parsed Responses request and update the turn only after a compatible result.
-spec advance(run_state()) -> run_state().
advance(State) ->
    Ready0 =
        case maps:get(pending, State) of
            [] -> refresh_approvals(State);
            _ -> complete_calls(State)
        end,
    Ready =
        case maps:get(user_text, Ready0) of
            [] ->
                Ready0;
            Texts ->
                openai_runner_ledger:save(boundary, Ready0#{
                    history := maps:get(history, Ready0) ++ Texts, user_text := []
                })
        end,
    check(Ready),
    case maps:get(steps, Ready) < maps:get(max_steps, Ready) of
        true -> ok;
        false -> fail(step_limit, Ready)
    end,
    Boundary = Ready,
    History = openai_runner_ledger:input(Boundary),
    Request = maps:get(params, Boundary),
    Options = maps:get(request_options, maps:get(options, Boundary), #{}),
    MCP = lists:any(
        fun(Tool) ->
            maps:get(<<"type">>, Tool) =:= <<"mcp">>
        end,
        maps:get(tools, Boundary)
    ),
    NoRetry =
        case maps:get(ledger, Boundary) =/= null orelse MCP of
            true -> Options#{max_retries => 0};
            false -> Options
        end,
    RequestOptions =
        case
            openai_tool_lifecycle:request_options(
                maps:get(client, Boundary), NoRetry, maps:get(steps, Boundary)
            )
        of
            {ok, ResolvedOptions} -> ResolvedOptions;
            {error, OptionsError} -> fail({request_failed, OptionsError}, Boundary)
        end,
    Started = erlang:monotonic_time(microsecond),
    HasServer = lists:any(
        fun(Tool) ->
            lists:member(maps:get(<<"type">>, Tool), openai_runner_contract:server_types())
        end,
        maps:get(tools, Boundary)
    ),
    Attempt = openai_runner_ledger:save(
        case HasServer of
            true -> pending;
            false -> boundary
        end,
        Boundary#{
            steps := maps:get(steps, Boundary) + 1, current_output => [], turn_executed => false
        }
    ),
    check(Attempt),
    StreamMode = maps:get(stream, Attempt),
    RequestParams =
        case StreamMode of
            true -> #{input => History, stream => true};
            false -> #{input => History}
        end,
    Wire =
        case StreamMode of
            true -> Request#{<<"input">> => History, <<"stream">> => true};
            false -> Request#{<<"input">> => History}
        end,
    RequestClient = openai_client:with_retry_check(maps:get(client, Attempt), fun() ->
        cancelled(Attempt)
    end),
    Result = openai_responses:create(
        RequestClient,
        RequestParams,
        openai_request:without_raw_header(RequestOptions#{extra_body => Wire})
    ),
    {Response, WithEarly} =
        case Result of
            {ok, Value} ->
                case maps:get(stream, Attempt) of
                    false ->
                        case openai_response:model(Value) of
                            {ok, ParsedResponse} -> {ParsedResponse, Attempt};
                            {error, _} -> fail(invalid_response, Attempt)
                        end;
                    true ->
                        Accumulator = (openai_responses_stream:new(undefined, []))#{
                            limits := maps:get(stream_limits, RequestOptions, #{})
                        },
                        case openai_stream:state(Value, Accumulator) of
                            ok ->
                                consume(openai_stream:as_responses(Value), Attempt);
                            {error, StreamError} ->
                                _ = openai_stream:close(Value),
                                fail({request_failed, StreamError}, Attempt)
                        end
                end;
            {error, Error} ->
                diagnostic(
                    case maps:get(kind, Error) of
                        cancelled -> cancelled;
                        _ -> api_failed
                    end,
                    request,
                    Attempt,
                    Started
                ),
                fail({request_failed, Error}, Attempt)
        end,
    check(WithEarly),
    Collected = WithEarly#{
        response => Response, responses := maps:get(responses, WithEarly) ++ [Response]
    },
    SerializedResponse =
        case openai_response:to_json(Response) of
            Bytes when is_binary(Bytes) ->
                case json:decode(Bytes) of
                    Parsed when is_map(Parsed) -> Parsed;
                    _ -> fail(invalid_response, Collected)
                end;
            {error, _} ->
                fail(invalid_response, Collected)
        end,
    WireResponse =
        case StreamMode of
            false ->
                SerializedResponse;
            true ->
                SerializedResponse#{
                    <<"output">> := [
                        wire_item(Item)
                     || Item <- maps:get(<<"output">>, SerializedResponse, [])
                    ]
                }
        end,
    Checked = openai_runner_contract:preflight(WireResponse, Collected),
    check(Checked),
    maps:foreach(
        fun(_, #{item := Item}) ->
            case lists:member(Item, maps:get(current_output, Checked)) of
                true -> ok;
                false -> fail(inconsistent_stream, Checked)
            end
        end,
        maps:get(early_outputs, Checked)
    ),
    diagnostic(completed, request, Checked, Started),
    case maps:get(final, Checked) of
        true ->
            openai_runner_ledger:save(final, Checked);
        false ->
            Remaining = [
                Call
             || Call <- maps:get(pending, Checked),
                not maps:is_key(
                    openai_runner_contract:call_id(Call), maps:get(early_outputs, Checked)
                )
            ],
            case Remaining of
                [] -> complete_calls(Checked);
                _ -> openai_runner_ledger:save(pending, Checked)
            end
    end.

%% Process the response using the active stream and output settings.
-spec consume(openai_stream:stream(), run_state()) -> {openai_response:response(), run_state()}.
consume(Stream, State) ->
    try consume_events(Stream, State) of
        {Response, FinalState} ->
            case openai_stream:close(Stream) of
                ok -> {Response, FinalState};
                {error, Error} -> fail({request_failed, Error}, FinalState)
            end
    catch
        throw:{runner_error, Kind, Partial} ->
            _ = openai_stream:close(Stream),
            fail(Kind, Partial)
    end.

%% Consume response events while retaining the last completed snapshot.
-spec consume_events(openai_stream:stream(), run_state()) ->
    {openai_response:response(), run_state()}.
consume_events(Stream, State) ->
    check(State),
    case openai_responses_stream:next(Stream) of
        {ok, Event} ->
            notify(on_event, Event, State),
            consume_events(Stream, early(Event, State));
        eos ->
            case openai_responses_stream:get_final_response(Stream) of
                {ok, Response} -> {Response, State};
                {error, Error} -> fail({request_failed, Error}, State)
            end;
        {error, Error} ->
            fail({request_failed, Error}, State)
    end.

%% Resolve tool outputs already supplied for the current turn.
-spec early(map(), run_state()) -> run_state().
early(
    #{
        <<"type">> := <<"response.output_item.done">>,
        <<"item">> := RawItem,
        <<"output_index">> := Index
    },
    #{eager := true, deferred := false, stream_items := Items} = State
) when Index =:= length(Items) ->
    %% A server tool can introduce an approval dependency. Only explicitly
    %% selected local calls in a server-tool-free run may execute early.
    Item = wire_item(RawItem),
    Early = maps:get(early_execution, State),
    Kind = maps:get(<<"type">>, Item, null),
    Selected =
        case {Kind, Early} of
            {<<"function_call">>, #{functions := Names}} ->
                lists:member(maps:get(<<"name">>, Item, null), Names);
            {<<"computer_call">>, #{computer := true}} ->
                true;
            _ ->
                false
        end,
    Server = lists:any(
        fun(Tool) ->
            lists:member(maps:get(<<"type">>, Tool), openai_runner_contract:server_types())
        end,
        maps:get(tools, State)
    ),
    Next = State#{stream_items := Items ++ [Item]},
    Valid =
        case Selected andalso not Server of
            true ->
                openai_runner_contract:preflight(
                    #{<<"status">> => <<"completed">>, <<"output">> => [Item]}, Next
                );
            false ->
                Next
        end,
    Allowed =
        case Selected andalso not Server of
            false ->
                false;
            true ->
                case callback(before_early_call, Item, execute, Valid) of
                    execute -> true;
                    defer -> false;
                    _ -> fail(invalid_early_decision, Valid)
                end
        end,
    case Allowed of
        false ->
            Valid#{deferred := true};
        true ->
            Done = execute_one(Item, Valid#{current_output => maps:get(stream_items, Next)}),
            ID = openai_runner_contract:call_id(Item),
            Done#{
                pending := [],
                early_outputs := (maps:get(early_outputs, Done))#{
                    ID => #{item => Item, output => lists:last(maps:get(outputs, Done))}
                }
            }
    end;
early(#{<<"type">> := <<"response.output_item.done">>}, #{eager := true} = State) ->
    State#{deferred := true};
early(_, State) ->
    State.

%% These fields are produced locally by the SSE accumulator, not part of a
%% function receipt or the subsequent explicit-history request.
-spec wire_item(map()) -> openai_request:json_value().
wire_item(#{<<"type">> := <<"function_call">>} = Item) ->
    maps:remove(<<"parsed_arguments">>, Item);
wire_item(#{<<"type">> := <<"message">>, <<"content">> := Content} = Item) when is_list(Content) ->
    Item#{
        <<"content">> := [
            case Part of
                #{<<"type">> := <<"output_text">>} -> maps:remove(<<"parsed">>, Part);
                _ -> Part
            end
         || Part <- Content
        ]
    };
wire_item(Item) ->
    Item.

%% Finish pending tool work and append its results to history.
-spec complete_calls(run_state()) -> run_state().
complete_calls(State) ->
    Pending = maps:get(pending, State),
    Resolved = execute_calls(Pending, State#{outputs := []}),
    History =
        maps:get(history, Resolved) ++ maps:get(current_output, Resolved) ++
            maps:get(outputs, Resolved) ++ maps:get(user_text, Resolved),
    openai_runner_ledger:save(boundary, Resolved#{
        history := History,
        pending := [],
        outputs := [],
        supplied := #{},
        user_text := [],
        arguments := #{},
        argument_items => #{},
        current_output => [],
        early_outputs := #{},
        stream_items := [],
        deferred := false,
        browser_failed := false
    }).

%% Dispatch registered tools after preflight and retain execution receipts.
-spec execute_calls([map()], run_state()) -> run_state().
execute_calls([], State) ->
    State;
execute_calls([Call | Rest], State) ->
    case independent(Call, State) of
        false ->
            execute_calls(Rest, execute_one(Call, State));
        true ->
            {Batch, Tail} = batch([Call | Rest], maps:get(concurrency, State), State, []),
            execute_calls(Tail, parallel(Batch, State))
    end.

%% Determine whether these tool calls can run independently.
-spec independent(map(), run_state()) -> boolean().
independent(#{<<"type">> := <<"function_call">>, <<"name">> := Name} = Call, State) ->
    ID = openai_runner_contract:call_id(Call),
    not maps:is_key(ID, maps:get(supplied, State)) andalso
        not maps:is_key(ID, maps:get(early_outputs, State)) andalso
        case maps:find(Name, maps:get(functions, State)) of
            {ok, #{independent := true}} -> true;
            _ -> false
        end;
independent(_, _) ->
    false.

%% Execute a group of independent calls with bounded concurrency.
-spec batch([map()], non_neg_integer(), run_state(), [map()]) -> {[map()], [map()]}.
batch(Rest, 0, _, Acc) ->
    {lists:reverse(Acc), Rest};
batch([Call | Rest] = All, Count, State, Acc) ->
    case independent(Call, State) of
        true -> batch(Rest, Count - 1, State, [Call | Acc]);
        false -> {lists:reverse(Acc), All}
    end;
batch([], _, _, Acc) ->
    {lists:reverse(Acc), []}.

%% Run a registered handler for one validated call.
-spec execute_one(map(), run_state()) -> run_state().
execute_one(Call, State) ->
    check(State),
    ID = openai_runner_contract:call_id(Call),
    case maps:find(ID, maps:get(early_outputs, State)) of
        {ok, #{item := Call, output := Output}} ->
            State#{outputs := maps:get(outputs, State) ++ [Output]};
        {ok, _} ->
            fail(inconsistent_stream, State);
        error ->
            case maps:find(ID, maps:get(supplied, State)) of
                {ok, Output} ->
                    receipt(ID, Output, attempt(ID, State));
                error ->
                    Attempt = attempt(ID, State),
                    Output = invoke_call(Call, Attempt),
                    receipt(ID, Output, Attempt)
            end
    end.

%% Record the call identifier before entering application code.
-spec attempt(binary(), run_state()) -> run_state().
attempt(ID, State) ->
    Pending = State#{attempted := maps:get(attempted, State) ++ [ID]},
    openai_runner_ledger:save(pending, Pending).

%% Record the completed output for recovery and context reduction.
-spec receipt(binary(), map(), run_state()) -> run_state().
receipt(ID, Output, State) ->
    Done = State#{
        completed := maps:get(completed, State) ++ [ID],
        outputs := maps:get(outputs, State) ++ [Output],
        turn_executed => true
    },
    Failed = maps:get(browser_failed, Done, false) orelse browser_failure(ID, Output, Done),
    Saved = openai_runner_ledger:save(pending, Done#{browser_failed => Failed}),
    case Failed andalso maps:get(ledger, Saved) =/= null of
        true -> fail(browser_reconciliation_required, Saved);
        false -> ok
    end,
    check(Saved),
    Saved.

%% Invoke the selected handler with the validated call arguments.
-spec invoke_call(map(), run_state()) -> map().
invoke_call(#{<<"type">> := <<"function_call">>, <<"name">> := Name} = Call, State) ->
    ID = openai_runner_contract:call_id(Call),
    case lists:member(Name, maps:get(browser_names, State)) of
        true ->
            Browser = maps:get(browser, State),
            ToolOptions = tool_options(State, browser),
            Result =
                case maps:get(browser_failed, State, false) of
                    true -> openai_browser_tools:skip(Browser, Call, ToolOptions);
                    false -> openai_browser_tools:execute(Browser, Call, ToolOptions)
                end,
            case Result of
                {ok, Output} -> Output;
                {error, Error} -> fail({tool_failed, Error}, State)
            end;
        false ->
            Started = erlang:monotonic_time(microsecond),
            Handler = maps:get(execute, maps:get(Name, maps:get(functions, State))),
            Value =
                try
                    callback_value(
                        fun() ->
                            Handler(maps:get(ID, maps:get(arguments, State)))
                        end,
                        State
                    )
                catch
                    throw:{runner_error, Reason, Partial} ->
                        action_diagnostic(driver_failed, action, Call, State, Started),
                        fail(Reason, Partial)
                end,
            action_diagnostic(completed, action, Call, State, Started),
            case openai_runner_contract:output(Value) of
                {ok, Output} ->
                    #{
                        <<"type">> => <<"function_call_output">>,
                        <<"call_id">> => ID,
                        <<"output">> => Output
                    };
                error ->
                    action_diagnostic(invalid_output, output, Call, State, Started),
                    fail(invalid_tool_output, State)
            end
    end;
invoke_call(#{<<"type">> := <<"computer_call">>} = Call, State) ->
    case
        openai_computer_tools:execute(
            maps:get(computer, State), Call, tool_options(State, computer)
        )
    of
        {ok, Output} -> Output;
        {error, Error} -> fail({tool_failed, Error}, State)
    end;
invoke_call(#{<<"type">> := <<"mcp_approval_request">>, <<"id">> := ID} = Call, State) ->
    Started = erlang:monotonic_time(microsecond),
    Approved = callback(approve_mcp, Call, missing, State),
    case is_boolean(Approved) of
        true ->
            check(State),
            action_diagnostic(
                case Approved of
                    true -> completed;
                    false -> refused
                end,
                approval,
                Call,
                State,
                Started
            ),
            #{
                <<"type">> => <<"mcp_approval_response">>,
                <<"approval_request_id">> => ID,
                <<"approve">> => Approved
            };
        false when Approved =:= missing -> fail(approval_required, State);
        false ->
            fail(invalid_approval, State)
    end.

%% Build options for a borrowed toolset using the run's cancellation policy.
-spec tool_options(run_state(), browser | computer) -> map().
tool_options(State, browser) ->
    #{
        cancelled => fun() ->
            cancelled(State)
        end,
        on_diagnostic => fun(Event) ->
            notify(on_diagnostic, Event, State)
        end
    };
tool_options(State, computer) ->
    maps:merge(
        tool_options(State, browser),
        maps:filter(
            fun(_, Value) ->
                Value =/= null andalso Value =/= undefined
            end,
            maps:with([approve_safety_checks, before_action], maps:get(options, State))
        )
    ).

%% Collect concurrent handler results in call order.
-spec parallel([map()], run_state()) -> run_state().
parallel(Calls, State) ->
    %% Admission precedes releasing a worker. Every admitted worker is settled
    %% even when a peer fails; no callback is killed or automatically retried.
    Attempted = lists:foldl(
        fun(Call, Acc) ->
            attempt(openai_runner_contract:call_id(Call), Acc)
        end,
        State,
        Calls
    ),
    Parent = self(),
    Jobs = [
        begin
            Ref = make_ref(),
            {Worker, Monitor} = spawn_monitor(fun() ->
                ParentMonitor = monitor(process, Parent),
                receive
                    {Ref, go} ->
                        Result =
                            try
                                {ok, invoke_call(Call, Attempted)}
                            catch
                                throw:{runner_error, Kind, _} -> {error, Kind}
                            end,
                        Parent ! {Ref, self(), Result};
                    {Ref, go_cancelled} ->
                        Parent ! {Ref, self(), {error, cancelled}};
                    {'DOWN', ParentMonitor, process, Parent, _} ->
                        ok
                end
            end),
            _ =
                case
                    openai_tool_lifecycle:attach_worker(
                        maps:get(runner, State), maps:get(token, State), Worker
                    )
                of
                    ok -> Worker ! {Ref, go};
                    _ -> Worker ! {Ref, go_cancelled}
                end,
            {Call, Ref, Worker, Monitor}
        end
     || Call <- Calls
    ],
    {Finished, Error} = lists:foldl(
        fun({Call, Ref, Worker, Monitor}, {Acc, Failure}) ->
            Result =
                receive
                    {Ref, Worker, Reply} ->
                        receive
                            {'DOWN', Monitor, process, Worker, _} -> ok
                        end,
                        Reply;
                    {'DOWN', Monitor, process, Worker, _} ->
                        {error, callback_failed}
                end,
            case Result of
                {ok, Output} ->
                    ID = openai_runner_contract:call_id(Call),
                    {
                        Acc#{
                            completed := maps:get(completed, Acc) ++ [ID],
                            outputs := maps:get(outputs, Acc) ++ [Output]
                        },
                        Failure
                    };
                {error, Kind} ->
                    {Acc,
                        case Failure of
                            null -> Kind;
                            _ -> Failure
                        end}
            end
        end,
        {Attempted, null},
        Jobs
    ),
    Saved = openai_runner_ledger:save(pending, Finished),
    case Error of
        null ->
            check(Saved),
            Saved;
        _ ->
            fail(Error, Saved)
    end.

%% Update pending approval requirements from the latest turn.
-spec refresh_approvals(run_state()) -> run_state().
refresh_approvals(#{steps := 0, history := History} = State) ->
    Approved = maps:from_list([
        {maps:get(<<"approval_request_id">>, Item), Item}
     || #{<<"type">> := <<"mcp_approval_response">>, <<"approve">> := true} = Item <- History
    ]),
    Used = [
        maps:get(<<"approval_request_id">>, Item, null)
     || #{<<"type">> := <<"mcp_call">>} = Item <- History
    ],
    case map_size(Approved) of
        0 -> ok;
        _ -> openai_runner_contract:history(History, State)
    end,
    Updated = lists:foldl(
        fun
            (#{<<"type">> := <<"mcp_approval_request">>, <<"id">> := ID} = Call, Acc) ->
                case maps:is_key(ID, Approved) andalso not lists:member(ID, Used) of
                    true ->
                        Reply = invoke_call(Call, State),
                        Acc#{ID => Reply};
                    false ->
                        Acc
                end;
            (_, Acc) ->
                Acc
        end,
        Approved,
        History
    ),
    State#{
        history := [
            case Item of
                #{<<"type">> := <<"mcp_approval_response">>, <<"approval_request_id">> := ID} ->
                    maps:get(ID, Updated, Item);
                _ ->
                    Item
            end
         || Item <- History
        ]
    };
refresh_approvals(State) ->
    State.

-doc "Check the run's cancellation and lifetime constraints.".
-spec check(#{
    client := openai:client(),
    options := map(),
    runner := runner(),
    token := reference(),
    atom() => term()
}) -> ok.
check(State) ->
    case cancelled(State) of
        true -> fail(cancelled, State);
        false -> ok
    end.

%% Recheck client state after calling the application's cancellation function.
-spec cancelled(run_state()) -> boolean().
cancelled(#{client := Client, runner := Runner, token := Token, options := Options}) ->
    Closed =
        case openai:is_closed(Client) of
            false -> false;
            _ -> true
        end,
    Signal =
        case openai_tool_lifecycle:cursor_call(Runner, Token, check) of
            {ok, false} -> false;
            _ -> true
        end,
    Closed orelse Signal orelse
        case maps:get(cancelled, Options, null) of
            null ->
                false;
            undefined ->
                false;
            Callback ->
                UserSignal =
                    try Callback() of
                        false -> false;
                        _ -> true
                    catch
                        _:_ -> true
                    end,
                UserSignal orelse openai:is_closed(Client) =/= false orelse
                    openai_tool_lifecycle:cursor_call(Runner, Token, check) =/= {ok, false}
        end.

%% Invoke the configured callback with its failure classification.
-spec callback(atom(), term(), term(), run_state()) -> term().
callback(Key, Value, Default, State) ->
    case maps:get(Key, maps:get(options, State), null) of
        null ->
            Default;
        undefined ->
            Default;
        Handler ->
            callback_value(
                fun() ->
                    Handler(Value)
                end,
                State
            )
    end.

%% Validate a callback result before using it in the run.
-spec callback_value(function(), run_state()) -> term().
callback_value(Handler, State) ->
    check(State),
    try
        Handler()
    catch
        _:_ ->
            case cancelled(State) of
                true -> fail(cancelled, State);
                false -> fail(callback_failed, State)
            end
    end.

%% Send a notification without exposing private run state.
-spec notify(atom(), term(), run_state()) -> ok.
notify(Key, Value, State) ->
    case maps:get(Key, maps:get(options, State), null) of
        null ->
            ok;
        undefined ->
            ok;
        Handler ->
            try
                Handler(Value)
            catch
                _:_ -> ok
            end
    end,
    check(State).

%% Emit a diagnostic for a single runner transition.
-spec diagnostic(atom(), atom(), run_state(), integer()) -> ok.
diagnostic(Reason, Stage, State, Started) ->
    Observer = maps:get(on_diagnostic, maps:get(options, State), undefined),
    Usage =
        case {Stage, Reason} of
            {request, completed} ->
                maps:get(<<"usage">>, openai_response:to_map(maps:get(response, State)), null);
            _ ->
                null
        end,
    openai_tool_diagnostics:emit(
        case Observer of
            null -> undefined;
            _ -> Observer
        end,
        #{api => responses, stage => Stage, reason => Reason, usage => Usage},
        Started
    ).

%% Report the outcome of a tool action with its identifiers.
-spec action_diagnostic(atom(), atom(), map(), run_state(), integer()) -> ok.
action_diagnostic(Reason, Stage, Call, State, Started) ->
    Observer = maps:get(on_diagnostic, maps:get(options, State), undefined),
    openai_tool_diagnostics:emit(
        case Observer of
            null -> undefined;
            _ -> Observer
        end,
        #{
            api => responses,
            stage => Stage,
            reason => Reason,
            call_id => openai_runner_contract:call_id(Call),
            member => maps:get(<<"name">>, Call, null)
        },
        Started
    ).

%% Preserve browser progress when a registered browser tool fails.
-spec browser_failure(binary(), map(), run_state()) -> boolean().
browser_failure(ID, #{<<"output">> := [#{<<"text">> := Bytes} | _]}, State) ->
    case
        [
            true
         || #{<<"type">> := <<"function_call">>, <<"name">> := Name} = Call <- maps:get(
                pending, State
            ),
            openai_runner_contract:call_id(Call) =:= ID,
            lists:member(Name, maps:get(browser_names, State))
        ]
    of
        [] -> false;
        _ -> maps:get(<<"ok">>, json:decode(Bytes), false) =/= true
    end;
browser_failure(_, _, _) ->
    false.

%% Equivalent to `openai_runner_contract:fail(Kind, State)`.
-spec fail(atom() | {request_failed | tool_failed, openai:error()}, map()) -> no_return().
fail(Kind, State) ->
    openai_runner_contract:fail(Kind, State).

%% Attach attempted and completed call identifiers and partial results.
-spec failure(atom(), run_state()) -> failure().
failure(Reason, State) ->
    {Kind, Code} =
        case Reason of
            {request_failed, Error} ->
                {maps:get(kind, Error), <<"request_failed">>};
            {tool_failed, Error} ->
                {
                    case maps:get(kind, Error) of
                        cancelled -> cancelled;
                        closed -> closed;
                        _ -> tool_error
                    end,
                    <<"tool_failed">>
                };
            cancelled ->
                {cancelled, <<"cancelled">>};
            closed ->
                {closed, <<"closed">>};
            invalid_response ->
                {invalid_response, <<"invalid_response">>};
            Atom when is_atom(Atom) -> {tool_error, atom_to_binary(Atom)}
        end,
    Attempted = maps:get(attempted, State, []),
    Completed = maps:get(completed, State, []),
    Base =
        case Reason of
            {FailureKind, Original} when
                FailureKind =:= request_failed; FailureKind =:= tool_failed
            ->
                Original#{original_result => {error, Original}};
            _ ->
                #{}
        end,
    {error, Base#{
        kind => Kind,
        code => maps:get(code, Base, Code),
        message => <<"Responses workflow did not complete">>,
        attempted_call_ids => Attempted,
        completed_call_ids => Completed,
        unknown_call_ids => Attempted -- Completed,
        partial_responses => maps:get(responses, State, []),
        returned_outputs => known_outputs(State)
    }}.

%% Collect available results for previously attempted calls.
-spec known_outputs(run_state()) -> [map()].
known_outputs(State) ->
    Completed = maps:get(completed, State, []),
    Values =
        maps:get(history, State, []) ++ maps:get(outputs, State, []) ++
            [maps:get(output, Value) || Value <- maps:values(maps:get(early_outputs, State, #{}))],
    Outputs = maps:from_list([
        {
            case maps:get(<<"type">>, Item) of
                <<"mcp_approval_response">> -> maps:get(<<"approval_request_id">>, Item, invalid);
                _ -> maps:get(<<"call_id">>, Item, invalid)
            end,
            Item
        }
     || Item <- Values,
        lists:member(
            maps:get(<<"type">>, Item, null),
            [<<"function_call_output">>, <<"computer_call_output">>, <<"mcp_approval_response">>]
        )
    ]),
    [maps:get(ID, Outputs) || ID <- Completed, maps:is_key(ID, Outputs)].

%% Reject invalid runner options or cursor operations.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:280>>}}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid Responses workflow argument">>}}.
