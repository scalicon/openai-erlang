%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_browser_tools).

-moduledoc "Explicit browser action protocols over borrowed application callbacks. No browser, script, network or file-transfer backend is started by this module. Page content is untrusted; the driver owns DOM reference freshness and network isolation.".

-export([new/2, tools/1, execute/3, close/1]).
-export([skip/3]).

-export_type([toolset/0, driver/0, definition/0, options/0, output/0, confirm_context/0]).

-doc """
Client-bound registration for a borrowed application driver. Close it when no further calls are
needed.
""".
-opaque toolset() :: openai_tool_lifecycle:handle().
-doc "Application callbacks for browser observations and authorized actions.".
-type driver() :: #{state := fun(() -> map()), atom() => fun()}.
-doc "Browser operation and arguments presented for approval before dispatch.".
-type confirm_context() :: #{
    member := binary(),
    arguments := map(),
    state := map() | null,
    call_id := binary(),
    phase => before_read
}.
-doc "Browser member selection, policy callbacks and borrowed driver.".
-type definition() :: #{
    driver := driver(),
    members => [binary()] | null,
    additional_members => [binary()] | null,
    confirm_reads => [binary()] | null,
    confirm => null | fun((confirm_context()) -> boolean()),
    url_policy => null | fun((confirm_context(), binary()) -> boolean())
}.
-doc "Per-call cancellation and diagnostics for browser tools.".
-type options() :: #{
    cancelled => null | fun(() -> boolean()), on_diagnostic => null | fun((map()) -> term())
}.
-doc "Browser tool result associated with the originating call.".
-type output() :: #{binary() => openai_request:json_value()}.
-type failure() :: {error, openai:error()}.

-type action_state() :: #{
    client := openai:client(),
    member := null | binary(),
    attempted := boolean(),
    completed := boolean(),
    atom() => term()
}.

-doc """
Bind selected browser tools to a client and a borrowed driver. Close the handle when finished.
""".
-spec new(openai:client(), definition()) -> {ok, toolset()} | failure().
new(Client, #{driver := Driver} = Definition) when is_map(Driver) ->
    case definition(Definition) of
        {ok, Names, Reads} ->
            openai_tool_lifecycle:new(Client, browser_tools, #{
                client => Client, definition => Definition, names => Names, confirm_reads => Reads
            });
        error ->
            invalid()
    end;
new(_, _) ->
    invalid().

%% Resolve member selection and check required driver callbacks.
-spec definition(definition()) -> error | {ok, [binary()], term()}.
definition(#{driver := Driver} = Definition) ->
    Members = openai_browser_schema:members(),
    All = [Name || {Name, _, _, _} <- Members],
    Selected = optional(maps:get(members, Definition, undefined), undefined),
    Additional = optional(maps:get(additional_members, Definition, undefined), undefined),
    Reads = optional(maps:get(confirm_reads, Definition, []), []),
    ValidNames = fun(Names) ->
        is_list(Names) andalso length(Names) =:= length(lists:usort(Names)) andalso
            lists:all(
                fun(Name) ->
                    lists:member(Name, All)
                end,
                Names
            )
    end,
    Valid =
        (maps:without(
            [driver, members, additional_members, confirm_reads, confirm, url_policy], Definition
        ) =:= #{}) andalso
            is_function(maps:get(state, Driver, undefined), 0) andalso
            not (Selected =/= undefined andalso Additional =/= undefined) andalso
            (Selected =:= undefined orelse ValidNames(Selected)) andalso
            (Additional =:= undefined orelse ValidNames(Additional)) andalso ValidNames(Reads) andalso
            lists:all(
                fun({Key, Arity}) ->
                    optional(maps:get(Key, Definition, undefined), undefined) =:= undefined orelse
                        is_function(maps:get(Key, Definition), Arity)
                end,
                [{confirm, 1}, {url_policy, 2}]
            ),
    case Valid of
        false ->
            error;
        true ->
            Required =
                case Selected of
                    undefined ->
                        case Additional of
                            undefined -> [];
                            _ -> Additional
                        end;
                    _ ->
                        Selected
                end,
            Available = fun(Name, Atom) ->
                Name =:= <<"list_tabs">> orelse is_function(maps:get(Atom, Driver, undefined), 1)
            end,
            Names = [
                Name
             || {Name, Atom, _, _} <- Members,
                (Selected =:= undefined orelse lists:member(Name, Selected)),
                (Selected =/= undefined orelse
                    not lists:member(Name, openai_browser_schema:explicit()) orelse
                    lists:member(Name, Required)),
                Available(Name, Atom)
            ],
            NeedsConfirm =
                Reads =/= [] orelse
                    lists:any(
                        fun(Name) ->
                            not lists:member(Name, openai_browser_schema:read_only())
                        end,
                        Names
                    ),
            NeedsURL = lists:any(
                fun(Name) ->
                    lists:member(Name, [<<"navigate">>, <<"new_tab">>])
                end,
                Names
            ),
            case
                lists:all(
                    fun(Name) ->
                        lists:member(Name, Names)
                    end,
                    Required
                ) andalso
                    lists:all(
                        fun(Name) ->
                            lists:member(Name, Names) andalso
                                lists:member(Name, openai_browser_schema:read_only())
                        end,
                        Reads
                    ) andalso
                    (not NeedsConfirm orelse
                        is_function(maps:get(confirm, Definition, undefined), 1)) andalso
                    (not NeedsURL orelse
                        is_function(maps:get(url_policy, Definition, undefined), 2))
            of
                true -> {ok, Names, Reads};
                false -> error
            end
    end.

-doc "Return the selected tool declarations without invoking the browser driver.".
-spec tools(toolset()) -> {ok, [map()]} | failure().
tools(Toolset) ->
    with(Toolset, fun(#{names := Names}) ->
        {ok, openai_browser_schema:tools(Names)}
    end).

-doc """
Reject new work and report draining while an operation is active. The client remains
caller-owned.
""".
-spec close(toolset()) -> {ok, #{status := closed | draining}} | failure().
close(Toolset) ->
    openai_tool_lifecycle:close(Toolset, browser_tools).

-doc """
Execute one validated browser call under the approval and URL policies. A failure can include
partial progress.
""".
-spec execute(toolset(), map(), options()) -> {ok, output()} | failure().
execute(Toolset, Call, Options) when is_map(Call), is_map(Options) ->
    Valid =
        maps:without([cancelled, on_diagnostic], Options) =:= #{} andalso
            lists:all(
                fun({Key, Arity}) ->
                    optional(maps:get(Key, Options, undefined), undefined) =:= undefined orelse
                        is_function(maps:get(Key, Options), Arity)
                end,
                [{cancelled, 0}, {on_diagnostic, 1}]
            ),
    case Valid andalso envelope(Call) of
        false ->
            invalid();
        true ->
            with(Toolset, fun(Data) ->
                dispatch(
                    Call,
                    maps:filter(
                        fun(_, Value) ->
                            Value =/= null andalso Value =/= undefined
                        end,
                        Options
                    ),
                    Data
                )
            end)
    end;
execute(_, _, _) ->
    invalid().

%% Check the arity of an optional application callback.
-spec optional(Value | null | undefined, undefined | []) -> Value | undefined | [].
optional(null, Default) ->
    Default;
optional(undefined, Default) ->
    Default;
optional(Value, _) ->
    Value.

%% Acquire exclusive use of the toolset and release it after the call.
-spec with(toolset(), fun((map()) -> {ok, [map()] | output()} | failure())) ->
    {ok, [map()] | output()} | failure().
with(Toolset, Action) ->
    case openai_tool_lifecycle:enter(Toolset, browser_tools) of
        {ok, Token, Data} ->
            try
                Action(Data)
            after
                _ = openai_tool_lifecycle:finish(Toolset, Token, Data)
            end;
        Error ->
            Error
    end.

%% Return a skipped operation without invoking the driver.
-doc false.
-spec skip(toolset(), map(), options()) -> {ok, output()} | failure().
skip(Toolset, #{<<"name">> := <<"browser_", Member/binary>>, <<"call_id">> := ID}, Options) ->
    with(Toolset, fun(#{definition := Definition, confirm_reads := Reads, client := Client}) ->
        Context = #{
            options => Options,
            client => Client,
            call_id => ID,
            member => Member,
            attempted => false,
            completed => false,
            partial => null
        },
        try
            check(Context),
            case lists:member(Member, Reads) of
                true ->
                    {ok, #{
                        <<"type">> => <<"function_call_output">>,
                        <<"call_id">> => ID,
                        <<"output">> => [
                            #{
                                <<"type">> => <<"input_text">>,
                                <<"text">> =>
                                    <<"{\"ok\":false,\"error\":\"Browser read was not approved.\"}">>
                            }
                        ]
                    }};
                false ->
                    State = current_state(maps:get(driver, Definition), null, Context),
                    {ok,
                        output(
                            ID,
                            Member,
                            State,
                            null,
                            <<"Not executed: an earlier browser action in this turn failed.">>
                        )}
            end
        catch
            throw:{browser_stop, Kind, Partial} -> failure(Kind, Partial)
        end
    end).

%% Validate the call envelope before resolving a member.
-spec envelope(#{binary() => term()}) -> boolean().
envelope(#{
    <<"type">> := <<"function_call">>,
    <<"name">> := Name,
    <<"call_id">> := ID,
    <<"arguments">> := Args
}) ->
    is_binary(Name) andalso is_binary(ID) andalso is_binary(Args);
envelope(_) ->
    false.

%% Resolve the selected operation and validate its arguments.
-spec dispatch(map(), options(), map()) -> {ok, output()} | failure().
dispatch(Call, Options, #{
    names := Names, definition := Definition, confirm_reads := Reads, client := Client
}) ->
    #{<<"name">> := Name, <<"call_id">> := ID, <<"arguments">> := Bytes} = Call,
    Started = erlang:monotonic_time(microsecond),
    Context = #{
        options => Options,
        client => Client,
        call_id => ID,
        member => null,
        attempted => false,
        completed => false,
        partial => null
    },
    try
        check(Context),
        Member =
            case Name of
                <<"browser_", Suffix/binary>> -> Suffix;
                _ -> <<>>
            end,
        Current = Context#{member := Member},
        Status = maps:get(<<"status">>, Call, null),
        case
            lists:member(Member, Names) andalso (Status =:= null orelse Status =:= <<"completed">>)
        of
            false ->
                emit(Current, arguments, invalid_input, Started),
                {ok,
                    output(
                        ID, Member, null, null, <<"Browser tool is unavailable or incomplete.">>
                    )};
            true ->
                execute_member(Member, Bytes, Definition, Reads, Current)
        end
    catch
        throw:{browser_stop, Kind, Snapshot} -> failure(Kind, Snapshot);
        throw:browser_invalid_report -> failure(invalid_response, Context)
    end.

%% Check current tab and reference freshness before dispatch.
-spec execute_member(binary(), binary(), term(), term(), action_state()) -> {ok, output()}.
execute_member(Member, Bytes, Definition, Reads, Context) ->
    Started = erlang:monotonic_time(microsecond),
    case openai_browser_schema:arguments(Member, Bytes) of
        error ->
            emit(Context, arguments, invalid_input, Started),
            {ok,
                output(
                    maps:get(call_id, Context),
                    Member,
                    null,
                    null,
                    <<"Browser arguments do not match the requested tool.">>
                )};
        {ok, Arguments} ->
            ReadApproval =
                case lists:member(Member, Reads) of
                    false -> true;
                    true -> approve_read(Arguments, Definition, Context)
                end,
            case ReadApproval of
                false ->
                    {ok, #{
                        <<"type">> => <<"function_call_output">>,
                        <<"call_id">> => maps:get(call_id, Context),
                        <<"output">> => [
                            #{
                                <<"type">> => <<"input_text">>,
                                <<"text">> =>
                                    <<"{\"ok\":false,\"error\":\"Browser read was not approved.\"}">>
                            }
                        ]
                    }};
                true ->
                    Driver = maps:get(driver, Definition),
                    Before = current_state(Driver, null, Context),
                    Prepared = Context#{partial := Before},
                    Confirm = #{
                        member => Member,
                        arguments => Arguments,
                        state => Before,
                        call_id => maps:get(call_id, Context)
                    },
                    case approval(Confirm, Definition, Prepared) of
                        {error, Reason} ->
                            After = current_state(
                                Driver, maps:get(<<"observation">>, Before, null), Prepared
                            ),
                            {ok, output(maps:get(call_id, Context), Member, After, null, Reason)};
                        ok ->
                            perform(Arguments, Driver, Prepared)
                    end
            end
    end.

%% Apply the configured approval policy for observation reads.
-spec approve_read(map(), map(), action_state()) -> boolean().
approve_read(Arguments, Definition, Context) ->
    Started = erlang:monotonic_time(microsecond),
    Confirm = #{
        member => maps:get(member, Context),
        arguments => Arguments,
        state => null,
        call_id => maps:get(call_id, Context),
        phase => before_read
    },
    Result = callback(maps:get(confirm, Definition), [Confirm], Context),
    {Approved, Reason} =
        case Result of
            {ok, true} -> {true, completed};
            {ok, _} -> {false, refused};
            {error, _} -> {false, policy_failed}
        end,
    emit(Context, approval, Reason, Started),
    Approved.

%% Request approval before performing a protected action.
-spec approval(confirm_context(), definition(), action_state()) -> ok | {error, binary()}.
approval(Confirm, Definition, Context) ->
    Started = erlang:monotonic_time(microsecond),
    Member = maps:get(member, Context),
    Arguments = maps:get(arguments, Confirm),
    URL = maps:get(<<"url">>, Arguments, null),
    URLResult =
        case lists:member(Member, [<<"navigate">>, <<"new_tab">>]) andalso is_binary(URL) of
            false -> {ok, true};
            true -> callback(maps:get(url_policy, Definition), [Confirm, URL], Context)
        end,
    case URLResult of
        {ok, true} ->
            case lists:member(Member, openai_browser_schema:read_only()) of
                true ->
                    ok;
                false ->
                    case callback(maps:get(confirm, Definition), [Confirm], Context) of
                        {ok, true} ->
                            emit(Context, approval, completed, Started),
                            ok;
                        {ok, _} ->
                            emit(Context, approval, refused, Started),
                            {error,
                                <<"Browser action was not approved. Do not retry it unless the user asks.">>};
                        {error, _} ->
                            emit(Context, approval, policy_failed, Started),
                            {error, <<"Browser action failed.">>}
                    end
            end;
        {ok, _} ->
            emit(Context, approval, refused, Started),
            {error, <<"Browser navigation was not approved.">>};
        {error, _} ->
            emit(Context, approval, policy_failed, Started),
            {error, <<"Browser action failed.">>}
    end.

%% Invoke the member on the borrowed driver and validate its result.
-spec perform(map(), map(), action_state()) -> {ok, output()}.
perform(Arguments, Driver, Context) ->
    Member = maps:get(member, Context),
    Started = erlang:monotonic_time(microsecond),
    Before = maps:get(partial, Context),
    Attempt = Context#{attempted := Member =/= <<"list_tabs">>},
    Raw =
        case Member of
            <<"list_tabs">> ->
                {ok, null};
            _ ->
                {_, Atom, _, _} = lists:keyfind(Member, 1, openai_browser_schema:members()),
                callback(maps:get(Atom, Driver), [Arguments], Attempt)
        end,
    {Value, Error, Completed} =
        case Raw of
            {ok, Result} ->
                Projected =
                    try
                        openai_browser_values:result(Member, Result)
                    catch
                        throw:browser_invalid_report ->
                            check(Attempt),
                            throw({browser_stop, invalid_response, Attempt})
                    end,
                check(Attempt),
                emit(Attempt, action, completed, Started),
                {Projected, null, true};
            {error, _} ->
                emit(Attempt, action, driver_failed, Started),
                {null, <<"Browser action failed.">>, false}
        end,
    Final = Attempt#{completed := Completed, result => Value},
    After = current_state(Driver, maps:get(<<"observation">>, Before, null), Final),
    {ok, output(maps:get(call_id, Context), Member, After, Value, Error)}.

%% Obtain and validate a fresh browser snapshot for the action.
-spec current_state(map(), null | map(), action_state()) -> map().
current_state(Driver, Previous, Context) ->
    case callback(maps:get(state, Driver), [], Context) of
        {ok, Value} ->
            try
                openai_browser_values:state(Value, Previous)
            catch
                throw:browser_invalid_report -> throw({browser_stop, invalid_response, Context})
            end;
        {error, _} ->
            throw({browser_stop, driver_failed, Context})
    end.

%% Check cancellation around an application callback.
-spec callback(function(), [term()], action_state()) -> {error, callback_failed} | {ok, term()}.
callback(Function, Arguments, Context) ->
    check(Context),
    Result =
        try
            {ok, erlang:apply(Function, Arguments)}
        catch
            _:_ -> {error, callback_failed}
        end,
    check(Context),
    Result.

%% Check both client lifetime and cancellation before the next effect.
-spec check(action_state()) -> ok.
check(#{client := Client, options := Options} = Context) ->
    case openai:is_closed(Client) of
        false -> ok;
        _ -> throw({browser_stop, closed, Context})
    end,
    case maps:get(cancelled, Options, undefined) of
        undefined ->
            ok;
        Cancelled ->
            case
                try
                    Cancelled()
                catch
                    _:_ -> failed
                end
            of
                false -> ok;
                true -> throw({browser_stop, cancelled, Context});
                _ -> throw({browser_stop, callback_failed, Context})
            end
    end,
    case openai:is_closed(Client) of
        false -> ok;
        _ -> throw({browser_stop, closed, Context})
    end.

%% Build the tool output with its call identity and observation data.
-spec output(binary(), binary(), null | map(), term(), term()) -> output().
output(ID, Member, State, Result, Error) ->
    File = lists:member(Member, [<<"upload_file">>, <<"download_file">>]),
    Success =
        Error =:= null andalso (not File orelse maps:get(<<"status">>, Result) =:= <<"completed">>),
    Base = #{<<"ok">> => Success},
    WithState =
        case State of
            null -> Base;
            _ -> Base#{<<"state">> => State}
        end,
    Image = lists:member(Member, [<<"screenshot">>, <<"zoom">>]) andalso Error =:= null,
    Payload =
        case {Error, Image} of
            {null, true} -> WithState;
            {null, false} -> WithState#{<<"result">> => Result};
            _ -> WithState#{<<"error">> => Error}
        end,
    Text = #{<<"type">> => <<"input_text">>, <<"text">> => iolist_to_binary(json:encode(Payload))},
    #{
        <<"type">> => <<"function_call_output">>,
        <<"call_id">> => ID,
        <<"output">> =>
            case Image of
                true -> [Text, Result];
                false -> [Text]
            end
    }.

%% Report browser diagnostics with the call ID, member and execution stage.
-spec emit(action_state(), atom(), atom(), integer()) -> ok.
emit(#{options := Options, call_id := ID, member := Member}, Stage, Reason, Started) ->
    openai_tool_diagnostics:emit(
        maps:get(on_diagnostic, Options, undefined),
        #{api => browser, stage => Stage, reason => Reason, call_id => ID, member => Member},
        Started
    ).

%% Report failure with the available progress and safe diagnostics.
-spec failure(atom(), map()) -> failure().
failure(Kind, Context) ->
    ID = maps:get(call_id, Context),
    Attempted =
        case maps:get(attempted, Context) of
            true -> [ID];
            false -> []
        end,
    Completed =
        case maps:get(completed, Context) of
            true -> [ID];
            false -> []
        end,
    ErrorKind =
        case Kind of
            driver_failed -> tool_error;
            callback_failed -> tool_error;
            _ -> Kind
        end,
    {error, #{
        kind => ErrorKind,
        code => atom_to_binary(Kind),
        message => <<"Browser helper could not complete the operation">>,
        attempted_call_ids => Attempted,
        completed_call_ids => Completed,
        unknown_call_ids => Attempted -- Completed,
        partial_browser_state => maps:get(partial, Context),
        partial_browser_result => maps:get(result, Context, null)
    }}.

%% Reject malformed browser configuration or call arguments.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:256>>}}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid browser helper arguments">>}}.
