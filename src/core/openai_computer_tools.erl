%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_computer_tools).

-moduledoc "Explicit application computer callbacks and foreground Responses loop; no native backend or device discovery.".

-export([new/2, execute/3, run/3, close/1]).
-export([validate_call/1]).

-export_type([toolset/0, driver/0, definition/0, options/0, output/0]).

-doc """
Client-bound registration for a borrowed application driver. Close it when no further calls are
needed.
""".
-opaque toolset() :: openai_tool_lifecycle:handle().
-doc "Application functions that perform computer actions and supply screenshots.".
-type driver() :: #{
    click := fun((map()) -> term()),
    double_click := fun((map()) -> term()),
    drag := fun((map()) -> term()),
    keypress := fun((map()) -> term()),
    move := fun((map()) -> term()),
    scroll := fun((map()) -> term()),
    type := fun((map()) -> term()),
    wait := fun((map()) -> term()),
    screenshot := fun(() -> map()),
    close => fun(() -> term())
}.
-doc "Borrowed driver used for explicit computer tool execution.".
-type definition() :: #{driver := driver()}.
-doc "Approval, cancellation and progress callbacks for computer actions.".
-type options() :: #{
    max_steps => pos_integer(),
    approve_safety_checks => fun((map()) -> boolean()),
    before_action => fun((map()) -> boolean()),
    cancelled => fun(() -> boolean()),
    on_diagnostic => fun((map()) -> term()),
    request_options => openai_responses:create_options()
}.
-doc "Computer call result suitable for submission as the next observation.".
-type output() :: #{binary() => openai_request:json_value()}.
-type state() :: #{
    client := openai:client(),
    driver := driver(),
    options := options(),
    attempted := [binary()],
    completed := [binary()],
    responses := [openai_response:response()],
    diagnostic_identity => #{call_id := binary(), member => binary()}
}.
-type failure() :: {error, openai:error()}.
-type prepared_request() :: #{
    input := [openai_request:named_value()],
    tools := [map()],
    include := [binary()],
    stream := false,
    atom() | binary() => openai_request:named_value()
}.

-doc """
Bind a borrowed computer driver to a client. Closing the toolset leaves driver ownership with
the caller.
""".
-spec new(openai:client(), definition()) -> {ok, toolset()} | failure().
new(Client, #{driver := Driver} = Definition) when is_map(Driver), map_size(Definition) =:= 1 ->
    Names = [click, double_click, drag, keypress, move, scroll, type, wait],
    case
        lists:all(
            fun(Name) ->
                is_function(maps:get(Name, Driver, undefined), 1)
            end,
            Names
        ) andalso
            is_function(maps:get(screenshot, Driver, undefined), 0)
    of
        true ->
            openai_tool_lifecycle:new(Client, computer_tools, #{client => Client, driver => Driver});
        false ->
            invalid()
    end;
new(_, _) ->
    invalid().

-doc """
Reject new work and report draining while an operation is active. The client remains
caller-owned.
""".
-spec close(toolset()) -> {ok, #{status := closed | draining}} | failure().
close(Toolset) ->
    openai_tool_lifecycle:close(Toolset, computer_tools).

-doc """
Execute the supplied computer call in order, checking approval and cancellation before driver
actions.
""".
-spec execute(toolset(), map(), options()) -> {ok, output()} | failure().
execute(Toolset, Call, Options) ->
    with(Toolset, Options, fun(State) ->
        dispatch(Call, State)
    end).

-doc """
Drive Responses requests and computer actions until a final response or the step limit.
Preserve progress on failure.
""".
-spec run(toolset(), openai_responses:create_params(), options()) ->
    {ok, openai_response:response()} | failure().
run(Toolset, Params, Options) ->
    with(Toolset, Options, fun(State) ->
        case prepare(Params, Options) of
            {ok, Request} -> loop(Request, 0, initial_seen(Request), State);
            Error -> Error
        end
    end).

%% Reserve the toolset for one operation and release admission on exit.
-spec with(toolset(), options(), fun((state()) -> Result)) -> Result | failure().
with(Toolset, Options, Action) when is_map(Options) ->
    case valid_options(Options) of
        false ->
            invalid();
        true ->
            case openai_tool_lifecycle:enter(Toolset, computer_tools) of
                {ok, Token, Data} ->
                    try
                        Action(Data#{
                            options => Options, attempted => [], completed => [], responses => []
                        })
                    after
                        _ = openai_tool_lifecycle:finish(Toolset, Token, Data)
                    end;
                Error ->
                    Error
            end
    end;
with(_, _, _) ->
    invalid().

%% Check allowed execution settings and callback arities.
-spec valid_options(map()) -> boolean().
valid_options(Options) ->
    Steps = maps:get(max_steps, Options, 20),
    lists:all(
        fun(Key) ->
            lists:member(Key, [
                max_steps,
                approve_safety_checks,
                before_action,
                cancelled,
                on_diagnostic,
                request_options
            ])
        end,
        maps:keys(Options)
    ) andalso
        is_integer(Steps) andalso Steps > 0 andalso
        lists:all(
            fun({Key, Arity}) ->
                not maps:is_key(Key, Options) orelse is_function(maps:get(Key, Options), Arity)
            end,
            [{approve_safety_checks, 1}, {before_action, 1}, {cancelled, 0}, {on_diagnostic, 1}]
        ) andalso
        is_map(maps:get(request_options, Options, #{})) andalso
        not maps:is_key(response_mode, maps:get(request_options, Options, #{})).

%% Prepare the initial Responses request before starting the loop.
-spec prepare(term(), options()) -> {ok, prepared_request()} | failure().
prepare(Params, Options) when is_map(Params) ->
    try
        true = lists:member(maps:get(stream, Params, false), [false, null, omit, undefined]),
        true = lists:member(maps:get(background, Params, false), [false, null, omit, undefined]),
        true = lists:all(
            fun(Key) ->
                lists:member(maps:get(Key, Params, null), [null, omit, undefined])
            end,
            [previous_response_id, conversation]
        ),
        Tools = maps:get(tools, Params, [#{<<"type">> => <<"computer">>}]),
        [#{<<"type">> := Type}] = Tools,
        true = lists:member(Type, [<<"computer">>, <<"computer_use_preview">>]),
        Input =
            case maps:get(input, Params, []) of
                Text when is_binary(Text) -> [#{<<"role">> => <<"user">>, <<"content">> => Text}];
                Values when is_list(Values) -> Values
            end,
        false = lists:any(
            fun
                (#{<<"type">> := <<"additional_tools">>}) -> true;
                (#{<<"type">> := <<"configuration_update">>, <<"tools">> := _}) -> true;
                (_) -> false
            end,
            Input
        ),
        Include = maps:get(include, Params, []),
        true = is_list(Include),
        Request = Params#{
            tools => Tools,
            stream => false,
            input => Input,
            include => lists:uniq(Include ++ [<<"reasoning.encrypted_content">>])
        },
        Extra = maps:get(extra_body, maps:get(request_options, Options, #{}), #{}),
        true =
            not is_map(Extra) orelse
                not lists:any(
                    fun(Key) ->
                        maps:is_key(Key, Extra) orelse maps:is_key(atom_to_binary(Key), Extra)
                    end,
                    [
                        stream,
                        background,
                        conversation,
                        previous_response_id,
                        tools,
                        input,
                        include,
                        tool_choice
                    ]
                ),
        {ok, _} = openai_responses:prepare_body(
            Request, maps:get(request_options, Options, #{}), responses
        ),
        {ok, Request}
    catch
        _:_ -> invalid()
    end;
prepare(_, _) ->
    invalid().

%% Submit the next response request within the remaining step budget.
-spec loop(prepared_request(), non_neg_integer(), map(), state()) ->
    {ok, openai_response:response()} | failure().
loop(Request, Step, Seen, #{client := Client, options := Options} = State) ->
    case checked(State) of
        ok ->
            case
                openai_tool_lifecycle:request_options(
                    Client, maps:get(request_options, Options, #{}), Step
                )
            of
                {ok, RequestOptions} ->
                    case openai_responses:create(Client, Request, RequestOptions) of
                        {ok, Value} ->
                            case openai_response:model(Value) of
                                {ok, Response} ->
                                    Next = State#{
                                        responses := maps:get(responses, State) ++ [Response]
                                    },
                                    response(
                                        Response, Request, #{step => Step, seen => Seen}, Next
                                    );
                                {error, _} ->
                                    failure(invalid_response, State)
                            end;
                        {error, Error} ->
                            failure({request_failed, Error}, State)
                    end;
                {error, Error} ->
                    failure({request_failed, Error}, State)
            end;
        Error ->
            Error
    end.

%% Inspect a received response for pending computer calls.
-spec response(openai_response:response(), prepared_request(), map(), state()) ->
    {ok, openai_response:response()} | failure().
response(Response, Request, #{step := Step, seen := Seen}, State) ->
    case openai_response:to_map(Response) of
        #{<<"status">> := <<"completed">>, <<"output">> := Output} when is_list(Output) ->
            Raw = maps:get(<<"output">>, openai_response:source_data(Response)),
            case calls(Raw, Seen) of
                {ok, [], _} ->
                    case
                        lists:any(
                            fun(Item) ->
                                maps:get(<<"type">>, Item) =:= <<"message">> andalso
                                    maps:get(<<"status">>, Item, null) =:= <<"completed">> andalso
                                    maps:get(<<"phase">>, Item, null) =/= <<"commentary">>
                            end,
                            Output
                        )
                    of
                        true ->
                            case checked(State) of
                                ok -> {ok, Response};
                                Error -> Error
                            end;
                        false ->
                            failure(no_final_message, State)
                    end;
                {ok, Calls, NewSeen} ->
                    case Step + 1 < maps:get(max_steps, maps:get(options, State), 20) of
                        false ->
                            failure(step_limit, State);
                        true ->
                            case dispatch_calls(Calls, State, []) of
                                {ok, Outputs, NewState} ->
                                    RawOutput = maps:get(
                                        <<"output">>, openai_response:source_data(Response)
                                    ),
                                    History =
                                        maps:get(input, Request) ++
                                            [replay(Item) || Item <- RawOutput] ++ Outputs,
                                    loop(
                                        continue(Request#{input := History}),
                                        Step + 1,
                                        NewSeen,
                                        NewState
                                    );
                                Error ->
                                    Error
                            end
                    end;
                {error, Reason} ->
                    failure(Reason, State)
            end;
        _ ->
            failure(response_not_completed, State)
    end.

%% Collect pending calls and reject previously observed identifiers.
-spec calls([map()], map()) -> {ok, [map()], map()} | {error, atom()}.
calls(Output, Seen) ->
    try
        {Selected, Updated} = lists:foldl(
            fun(Item, {Acc, Current}) ->
                ID = maps:get(<<"id">>, Item),
                true = is_binary(ID),
                true = not lists:member(ID, maps:get(items, Current)),
                New = Current#{items := [ID | maps:get(items, Current)]},
                case maps:get(<<"type">>, Item) of
                    <<"computer_call">> ->
                        {ok, _, _, CallID} = validated_call(Item),
                        true = not lists:member(CallID, maps:get(calls, Current)),
                        {Acc ++ [Item], New#{calls := [CallID | maps:get(calls, Current)]}};
                    Type when
                        Type =:= <<"message">>; Type =:= <<"reasoning">>; Type =:= <<"compaction">>
                    ->
                        {Acc, New}
                end
            end,
            {[], Seen},
            Output
        ),
        {ok, Selected, Updated#{items := [ID || ID <- maps:get(items, Updated), ID =/= <<>>]}}
    catch
        _:_ -> {error, invalid_response}
    end.

%% Execute pending calls in order and accumulate their outputs.
-spec dispatch_calls([map()], state(), [output()]) -> {ok, [output()], state()} | failure().
dispatch_calls([], State, Outputs) ->
    {ok, Outputs, State};
dispatch_calls([Call | Rest], State, Outputs) ->
    case dispatch_state(Call, State) of
        {ok, Output, New} -> dispatch_calls(Rest, New, Outputs ++ [Output]);
        Error -> Error
    end.

%% Collect call identifiers already present in input history.
-spec initial_seen(prepared_request()) -> map().
initial_seen(#{input := Input}) ->
    #{
        items => [ID || #{<<"id">> := ID} <- Input, is_binary(ID), ID =/= <<>>],
        calls => [ID || #{<<"call_id">> := ID} <- Input, is_binary(ID)]
    }.

%% Run a validated call under the current cancellation and approval policy.
-spec dispatch(map(), state()) -> {ok, output()} | failure().
dispatch(Call, State) ->
    case dispatch_state(Call, State) of
        {ok, Output, _} -> {ok, Output};
        Error -> Error
    end.

%% Record the active call before invoking its driver actions.
-spec dispatch_state(map(), state()) -> {ok, output(), state()} | failure().
dispatch_state(Call, State) ->
    Resolved = resolve_call(Call),
    case validated_call(Resolved) of
        {ok, Actions, Checks, ID} ->
            Identified = State#{diagnostic_identity => #{call_id => ID}},
            case approve(approve_safety_checks, Resolved, Checks =/= [], Identified) of
                ok -> actions(Actions, #{call_id => ID, checks => Checks}, Identified);
                Error -> Error
            end;
        {error, Reason} ->
            failure(Reason, State)
    end.

%% Resolve a call envelope to its action representation.
-spec resolve_call(map()) -> map().
resolve_call(#{response := Response, call_id := ID}) ->
    try
        Value = openai_response:to_map(Response),
        true = is_map(Value),
        #{<<"output">> := Output} = openai_response:source_data(Response),
        [Call] = [
            Item
         || #{<<"type">> := <<"computer_call">>, <<"call_id">> := CallID} = Item <- Output,
            CallID =:= ID
        ],
        Call
    catch
        _:_ -> #{}
    end;
resolve_call(Call) ->
    Call.

%% Validate the complete call before the first driver effect.
-doc false.
-spec validate_call(term()) -> ok | {error, invalid_call}.
validate_call(Call) ->
    case validated_call(Call) of
        {ok, _, _, _} -> ok;
        Error -> Error
    end.

%% Return the normalized call after checking its identifier and actions.
-spec validated_call(term()) -> {ok, nonempty_list(map()), [map()], binary()} | {error, atom()}.
validated_call(
    #{
        <<"id">> := ID,
        <<"type">> := <<"computer_call">>,
        <<"status">> := <<"completed">>,
        <<"call_id">> := CallID
    } = Call
) when
    is_binary(ID), is_binary(CallID)
->
    try
        Actions0 =
            case {maps:find(<<"action">>, Call), maps:find(<<"actions">>, Call)} of
                {{ok, Action}, error} when is_map(Action) -> [Action];
                {error, {ok, Values}} when is_list(Values), Values =/= [] -> Values;
                {{ok, null}, {ok, Values}} when is_list(Values), Values =/= [] ->
                    error(invalid_actions);
                _ ->
                    error(invalid_actions)
            end,
        Checks = maps:get(<<"pending_safety_checks">>, Call, []),
        true = is_list(Checks),
        true =
            not maps:is_key(<<"action">>, Call) orelse
                maps:is_key(<<"pending_safety_checks">>, Call),
        true = lists:all(fun valid_check/1, Checks),
        true = lists:all(fun valid_action/1, Actions0),
        Actions =
            case lists:last(Actions0) of
                #{<<"type">> := <<"screenshot">>} -> Actions0;
                _ -> Actions0 ++ [#{<<"type">> => <<"screenshot">>}]
            end,
        {ok, Actions, Checks, CallID}
    catch
        _:_ -> {error, invalid_call}
    end;
validated_call(_) ->
    {error, invalid_call}.

%% Execute the selected actions and collect the resulting observation.
-spec actions(nonempty_list(map()), map(), state()) -> {ok, output(), state()} | failure().
actions(Actions, Identity, State) ->
    case action_list(Actions, Identity, State) of
        {ok, New} -> screenshot(Identity, New);
        Error -> Error
    end.

%% Process actions sequentially and track partial completion.
-spec action_list([map()], map(), state()) -> {ok, state()} | failure().
action_list([], _, State) ->
    {ok, State};
action_list([#{<<"type">> := Type} = Action | Rest], #{call_id := ID} = Identity, State) ->
    case
        approve(before_action, Action, false, State#{
            diagnostic_identity => #{call_id => ID, member => Type}
        })
    of
        ok when Type =:= <<"screenshot">> -> action_list(Rest, Identity, State);
        ok ->
            Member = member(Type),
            Driver = maps:get(driver, State),
            Started = erlang:monotonic_time(microsecond),
            Next = State#{attempted := lists:uniq(maps:get(attempted, State) ++ [ID])},
            case
                invoke(
                    fun() ->
                        (maps:get(Member, Driver))(Action)
                    end,
                    Next
                )
            of
                {ok, _} ->
                    case checked(Next) of
                        ok ->
                            diagnostic(
                                #{member => Member, reason => completed, call_id => ID},
                                Started,
                                State
                            ),
                            action_list(Rest, Identity, Next);
                        Error ->
                            diagnostic(
                                #{
                                    member => Member,
                                    reason => diagnostic_failure(Error),
                                    call_id => ID
                                },
                                Started,
                                State
                            ),
                            Error
                    end;
                Error ->
                    diagnostic(
                        #{member => Member, reason => diagnostic_failure(Error), call_id => ID},
                        Started,
                        State
                    ),
                    Error
            end;
        Error ->
            Error
    end.

%% Request a screenshot from the registered driver.
-spec screenshot(map(), state()) -> {ok, output(), state()} | failure().
screenshot(#{call_id := ID, checks := Checks}, #{driver := #{screenshot := Screenshot}} = State) ->
    Started = erlang:monotonic_time(microsecond),
    Next = State#{attempted := lists:uniq(maps:get(attempted, State) ++ [ID])},
    case invoke(Screenshot, Next) of
        {ok, Image} ->
            case screenshot_output(Image) of
                {ok, Owned} ->
                    Completed = Next#{completed := lists:uniq(maps:get(completed, Next) ++ [ID])},
                    case checked(Completed) of
                        ok ->
                            diagnostic(
                                #{member => screenshot, reason => completed, call_id => ID},
                                Started,
                                State
                            ),
                            {ok,
                                #{
                                    <<"type">> => <<"computer_call_output">>,
                                    <<"call_id">> => ID,
                                    <<"output">> => Owned,
                                    <<"acknowledged_safety_checks">> => [
                                        #{
                                            <<"id">> => maps:get(<<"id">>, Check),
                                            <<"code">> => maps:get(<<"code">>, Check, null),
                                            <<"message">> => maps:get(<<"message">>, Check, null)
                                        }
                                     || Check <- Checks
                                    ]
                                },
                                Completed};
                        Error ->
                            diagnostic(
                                #{member => screenshot, reason => cancelled, call_id => ID},
                                Started,
                                State
                            ),
                            Error
                    end;
                error ->
                    diagnostic(
                        #{member => screenshot, reason => driver_failed, call_id => ID},
                        Started,
                        State
                    ),
                    failure(invalid_screenshot, Next)
            end;
        Error ->
            diagnostic(
                #{member => screenshot, reason => diagnostic_failure(Error), call_id => ID},
                Started,
                State
            ),
            Error
    end.

%% Validate and encode the screenshot as a computer observation.
-spec screenshot_output(term()) -> {ok, map()} | error.
screenshot_output(#{<<"type">> := <<"computer_screenshot">>} = Image) ->
    URL = maps:get(<<"image_url">>, Image, null),
    File = maps:get(<<"file_id">>, Image, null),
    case
        (URL =/= null orelse File =/= null) andalso optional_text(URL) andalso optional_text(File)
    of
        true ->
            {ok,
                maps:filter(
                    fun(_, Value) ->
                        Value =/= null
                    end,
                    maps:with([<<"type">>, <<"image_url">>, <<"file_id">>], Image)
                )};
        false ->
            error
    end;
screenshot_output(_) ->
    error.

%% Obtain application approval for the pending safety checks.
-spec approve(atom(), map(), boolean(), state()) -> ok | failure().
approve(Key, Value, Required, #{options := Options} = State) ->
    Started = erlang:monotonic_time(microsecond),
    case maps:find(Key, Options) of
        error when Required ->
            approval_diagnostic(refused, Started, State),
            failure(approval_required, State);
        error ->
            checked(State);
        {ok, Callback} ->
            case
                invoke(
                    fun() ->
                        Callback(Value)
                    end,
                    State
                )
            of
                {ok, Approved} ->
                    case checked(State) of
                        ok when Approved =:= true ->
                            approval_diagnostic(completed, Started, State),
                            ok;
                        ok ->
                            approval_diagnostic(refused, Started, State),
                            failure(approval_refused, State);
                        Error ->
                            approval_cancel_diagnostic(Error, Started, State),
                            Error
                    end;
                Error ->
                    approval_cancel_diagnostic(Error, Started, State),
                    Error
            end
    end.

%% Report the application decision without disclosing callback data.
-spec approval_diagnostic(cancelled | completed | refused, integer(), state()) -> ok.
approval_diagnostic(Reason, Started, #{options := Options} = State) ->
    Identity = maps:get(diagnostic_identity, State, #{}),
    openai_tool_diagnostics:emit(
        maps:get(on_diagnostic, Options, undefined),
        Identity#{api => computer, stage => approval, reason => Reason},
        Started
    ).

%% Emit a diagnostic when cancellation interrupts approval.
-spec approval_cancel_diagnostic(failure(), integer(), state()) -> ok.
approval_cancel_diagnostic({error, #{kind := cancelled}}, Started, State) ->
    approval_diagnostic(cancelled, Started, State);
approval_cancel_diagnostic(_, _, _) ->
    ok.

%% Classify the failure for a diagnostic event.
-spec diagnostic_failure(failure()) -> cancelled | driver_failed.
diagnostic_failure({error, #{kind := cancelled}}) ->
    cancelled;
diagnostic_failure(_) ->
    driver_failed.

%% Check tool lifecycle before invoking the next callback.
-spec checked(state()) -> ok | failure().
checked(#{client := Client} = State) ->
    case openai:is_closed(Client) of
        false -> checked_cancel(State);
        _ -> failure(closed, State)
    end.

%% Stop dispatch when the application requests cancellation.
-spec checked_cancel(state()) -> ok | failure().
checked_cancel(#{options := Options} = State) ->
    case maps:find(cancelled, Options) of
        error ->
            ok;
        {ok, Cancelled} ->
            try Cancelled() of
                true ->
                    failure(cancelled, State);
                false ->
                    case openai:is_closed(maps:get(client, State)) of
                        false -> ok;
                        _ -> failure(closed, State)
                    end;
                _ ->
                    failure(invalid_callback, State)
            catch
                _:_ -> failure(callback_failed, State)
            end
    end.

%% Invoke a driver callback and translate failures at the application boundary.
-spec invoke(fun(() -> term()), state()) -> {ok, term()} | failure().
invoke(Callback, State) ->
    case checked(State) of
        ok ->
            try
                {ok, Callback()}
            catch
                _:_ ->
                    case checked(State) of
                        ok -> failure(callback_failed, State);
                        Stopped -> Stopped
                    end
            end;
        Error ->
            Error
    end.

%% Validate one safety check before requesting approval.
-spec valid_check(term()) -> boolean().
valid_check(#{<<"id">> := ID} = Check) ->
    is_binary(ID) andalso
        lists:all(
            fun(Key) ->
                case maps:get(Key, Check, null) of
                    null -> true;
                    Value -> is_binary(Value)
                end
            end,
            [<<"code">>, <<"message">>]
        );
valid_check(_) ->
    false.

%% Check the parameters required by the selected computer action.
-spec valid_action(term()) -> boolean().
valid_action(#{<<"type">> := Type} = Action) ->
    Keys = maps:get(<<"keys">>, Action, null),
    case Keys =:= null orelse (is_list(Keys) andalso lists:all(fun is_binary/1, Keys)) of
        false ->
            false;
        true ->
            case Type of
                <<"click">> ->
                    point(Action) andalso
                        lists:member(maps:get(<<"button">>, Action, null), [
                            <<"left">>, <<"right">>, <<"wheel">>, <<"back">>, <<"forward">>
                        ]);
                Value when Value =:= <<"double_click">>; Value =:= <<"move">> -> point(Action);
                <<"scroll">> ->
                    point(Action) andalso is_integer(maps:get(<<"scroll_x">>, Action, null)) andalso
                        is_integer(maps:get(<<"scroll_y">>, Action, null));
                <<"drag">> ->
                    case maps:get(<<"path">>, Action, null) of
                        Path when is_list(Path) -> lists:all(fun point/1, Path);
                        _ -> false
                    end;
                <<"keypress">> ->
                    case maps:get(<<"keys">>, Action, null) of
                        Values when is_list(Values) -> lists:all(fun is_binary/1, Values);
                        _ -> false
                    end;
                <<"type">> ->
                    is_binary(maps:get(<<"text">>, Action, null));
                Value ->
                    lists:member(Value, [<<"wait">>, <<"screenshot">>])
            end
    end;
valid_action(_) ->
    false.

%% Require a valid coordinate pair.
-spec point(term()) -> boolean().
point(#{<<"x">> := X, <<"y">> := Y}) ->
    is_integer(X) andalso is_integer(Y);
point(_) ->
    false.

%% Recognize a supported driver operation.
-spec member(<<_:32, _:_*8>>) ->
    click | double_click | drag | keypress | move | scroll | type | wait.
member(<<"click">>) ->
    click;
member(<<"double_click">>) ->
    double_click;
member(<<"drag">>) ->
    drag;
member(<<"keypress">>) ->
    keypress;
member(<<"move">>) ->
    move;
member(<<"scroll">>) ->
    scroll;
member(<<"type">>) ->
    type;
member(<<"wait">>) ->
    wait.

%% Allow absent text while checking supplied text values.
-spec optional_text(term()) -> boolean().
optional_text(null) ->
    true;
optional_text(Value) when is_binary(Value) ->
    unicode:characters_to_binary(Value) =:= Value andalso byte_size(string:trim(Value)) > 0;
optional_text(_) ->
    false.

%% Reject repeated calls before replaying a driver action.
-spec replay(map()) -> map().
replay(Item) ->
    maps:without([<<"created_by">>, <<"parsed_arguments">>], Item).

%% Check whether the current response requires another turn.
-spec continue(prepared_request()) -> prepared_request().
continue(#{tool_choice := Choice} = Request) when Choice =:= <<"required">> ->
    Request#{tool_choice := <<"auto">>};
continue(#{tool_choice := #{<<"type">> := Type}} = Request) when
    Type =:= <<"computer">>; Type =:= <<"computer_use_preview">>; Type =:= <<"computer_use">>
->
    Request#{tool_choice := <<"auto">>};
continue(
    #{tool_choice := #{<<"type">> := <<"allowed_tools">>, <<"mode">> := <<"required">>} = Choice} =
        Request
) ->
    Request#{tool_choice := Choice#{<<"mode">> := <<"auto">>}};
continue(Request) ->
    Request.

%% Report the computer action outcome and elapsed time to the diagnostic callback.
-spec diagnostic(map(), integer(), state()) -> ok.
diagnostic(Event, Started, #{options := Options}) ->
    openai_tool_diagnostics:emit(
        maps:get(on_diagnostic, Options, undefined),
        Event#{api => computer, stage => action},
        Started
    ).

%% Attach completed actions and partial outputs to a safe error.
-spec failure(atom() | {request_failed, openai:error()}, state()) -> failure().
failure(Reason, State) ->
    Base =
        case Reason of
            {request_failed, Error} ->
                Error;
            _ ->
                #{
                    kind =>
                        case Reason of
                            cancelled -> cancelled;
                            closed -> closed;
                            _ -> tool_error
                        end,
                    code => atom_to_binary(Reason)
                }
        end,
    {error, Base#{
        message => <<"Computer helper did not complete">>,
        attempted_ids => maps:get(attempted, State),
        completed_ids => maps:get(completed, State),
        unknown_ids => maps:get(attempted, State) -- maps:get(completed, State),
        partial_results => maps:get(responses, State)
    }}.

%% Reject invalid computer tool configuration or input.
-spec invalid() -> failure().
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid computer helper parameters">>}}.
