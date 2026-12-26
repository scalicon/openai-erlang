%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_ws_accumulator).

-moduledoc "Caller-threaded immutable Responses WebSocket progress. Never reads or closes a socket, executes tools or invents a successful terminal.".

-export([new/0, reset/1, add_event/2, snapshot/1, detailed_snapshot/1, get_final_response/1]).

-export_type([state/0, initial_state/0, accumulated_state/0]).

%% Both variants remain opaque to callers; new/reset return the exact empty
%% variant, while event accumulation may retain it or return progressed state.
-doc "Response accumulation state before or after the first event.".
-type state() :: initial_state() | accumulated_state().

-doc "Empty accumulator before binding to an incoming response.".
-opaque initial_state() :: #{
    '$openai_responses_ws_accumulator' := true,
    stream := null,
    response_id := null,
    terminal := null,
    bound := false,
    output := #{},
    response := null,
    final := null,
    error := null,
    shell_counts := #{}
}.

-doc "Accumulation snapshot after processing response events.".
-opaque accumulated_state() :: #{
    '$openai_responses_ws_accumulator' := true,
    stream := null | binary(),
    response_id := null | binary(),
    terminal := null | binary(),
    bound := boolean(),
    output := map(),
    response := null | map(),
    final := null | openai_response:response(),
    error := null | openai:error(),
    shell_counts := map()
}.

-type item() :: #{id := null | binary(), type := null | binary(), data := map(), atom() => term()}.
-type rich_event() ::
    {part, binary(), atom()}
    | {status, binary(), binary()}
    | {text, binary(), code | command | reasoning | summary, binary(), binary(), none | binary()}.

-doc "Create a pure empty projection; one state per lane/turn, without I/O or limits on caller-owned immutable values.".
-spec new() -> initial_state().
new() ->
    #{
        '$openai_responses_ws_accumulator' => true,
        stream => null,
        response_id => null,
        terminal => null,
        bound => false,
        output => #{},
        response => null,
        final => null,
        error => null,
        shell_counts => #{}
    }.

-doc "Return empty state. Prior snapshots/final responses remain independent immutable values.".
-spec reset(state()) -> initial_state().
reset(#{'$openai_responses_ws_accumulator' := true}) -> new();
reset(_) -> {error, error_value(invalid_argument)}.

-doc "Consume one typed event or binary-key wire map. Error tuples include the resulting state, retaining sticky protocol/invalid-terminal errors; validation never partially mutates an immutable state.".
-spec add_event(state(), map() | openai_response:response()) ->
    {ok, state()} | {error, openai:error(), state()}.
add_event(#{'$openai_responses_ws_accumulator' := true} = State, Event) ->
    case openai_response:protocol_data(Event) of
        {ok, Data} ->
            Kind = maps:get(<<"type">>, Data, null),
            try event(Kind, Data, State) of
                New -> {ok, New}
            catch
                throw:{invalid_ws_event, Error, Sticky} ->
                    Failed =
                        case Sticky of
                            true -> State#{error := Error};
                            _ -> State
                        end,
                    {error, Error, Failed}
            end;
        _ ->
            {error, error_value(invalid_argument), State}
    end;
add_event(_, _) ->
    {error, error_value(invalid_argument), new()}.

-doc "Materialize selected text/tool fields in numeric output/content order. output_text joins the selected text without inventing gaps.".
-spec snapshot(state()) -> map().
snapshot(#{'$openai_responses_ws_accumulator' := true} = State) ->
    Output = [
        #{
            output_index => Index,
            item_id => maps:get(id, Item),
            type => maps:get(type, Item),
            name => maps:get(name, Item),
            call_id => maps:get(call_id, Item),
            arguments => join(maps:get(arguments, Item)),
            input => join(maps:get(input, Item)),
            text => [{Position, join(Parts)} || {Position, Parts} <- sorted(maps:get(text, Item))]
        }
     || {Index, Item} <- sorted(maps:get(output, State))
    ],
    #{
        stream_id => maps:get(stream, State),
        response_id => maps:get(response_id, State),
        terminal_type => maps:get(terminal, State),
        output => Output,
        output_text => iolist_to_binary([Text || #{text := Parts} <- Output, {_, Text} <- Parts])
    };
snapshot(_) ->
    {error, error_value(invalid_argument)}.

-doc "Materialize the full finite rich projection, retaining raw metadata and indexed holes without synthesizing null parts.".
-spec detailed_snapshot(state()) -> map().
detailed_snapshot(#{'$openai_responses_ws_accumulator' := true} = State) ->
    #{
        <<"stream_id">> => maps:get(stream, State),
        <<"response_id">> => maps:get(response_id, State),
        <<"terminal_type">> => maps:get(terminal, State),
        <<"response">> => maps:get(response, State),
        <<"output">> => [
            detailed_item(Index, Item)
         || {Index, Item} <- sorted(maps:get(output, State))
        ]
    };
detailed_snapshot(_) ->
    {error, error_value(invalid_argument)}.

-doc "Return the exact immutable server terminal response, including failed/incomplete and missing/null/empty output; no socket reads.".
-spec get_final_response(state()) -> {ok, openai_response:response()} | {error, openai:error()}.
get_final_response(#{'$openai_responses_ws_accumulator' := true, error := Error}) when
    is_map(Error)
->
    {error, Error};
get_final_response(#{'$openai_responses_ws_accumulator' := true, final := null}) ->
    {error, error_value(response_not_completed)};
get_final_response(#{'$openai_responses_ws_accumulator' := true, final := Response}) ->
    {ok, Response};
get_final_response(_) ->
    {error, error_value(invalid_argument)}.

%% The accumulated map shape also covers the empty state inside this module.
%% Repeating the overlapping opaque union across private calls makes OTP 27
%% Dialyzer repeatedly intersect both variants at each event branch.

%% Apply one event to the bound response without modifying earlier snapshots.
-spec event(term(), map(), accumulated_state()) -> accumulated_state().
event(<<"response.output_text.annotation.added">>, Data, State) ->
    annotation(Data, State);
event(Kind, Data, State) ->
    case known(Kind) of
        false ->
            State;
        true ->
            Stream = maps:get(<<"stream_id">>, Data, null),
            require(Stream =:= null orelse is_binary(Stream)),
            require(not maps:get(bound, State) orelse maps:get(stream, State) =:= Stream),
            require(maps:get(terminal, State) =:= null andalso maps:get(error, State) =:= null),
            case Kind of
                <<"error">> ->
                    throw({invalid_ws_event, (error_value(api_error))#{event => Data}, true});
                _ ->
                    case response_kind(Kind) of
                        true ->
                            response_event(Kind, Data, State);
                        false ->
                            case rich_spec(Kind) of
                                none -> progress(Kind, Data, State);
                                Spec -> rich(Kind, Spec, Data, State)
                            end
                    end
            end
    end.

%% Recognize event names understood by the accumulator.
-spec known(term()) -> boolean().
known(Kind) ->
    response_kind(Kind) orelse rich_spec(Kind) =/= none orelse
        lists:member(Kind, [
            <<"response.output_item.added">>,
            <<"response.output_item.done">>,
            <<"response.content_part.added">>,
            <<"response.content_part.done">>,
            <<"response.output_text.delta">>,
            <<"response.output_text.done">>,
            <<"response.refusal.delta">>,
            <<"response.refusal.done">>,
            <<"response.function_call_arguments.delta">>,
            <<"response.function_call_arguments.done">>,
            <<"response.mcp_call_arguments.delta">>,
            <<"response.mcp_call_arguments.done">>,
            <<"response.custom_tool_call_input.delta">>,
            <<"response.custom_tool_call_input.done">>,
            <<"error">>
        ]).

%% Identify events carrying a response lifecycle transition.
-spec response_kind(term()) -> boolean().
response_kind(Kind) ->
    lists:member(Kind, [
        <<"response.created">>,
        <<"response.queued">>,
        <<"response.in_progress">>,
        <<"response.completed">>,
        <<"response.failed">>,
        <<"response.incomplete">>
    ]).
%% Check whether the event ends the active response.
-spec terminal(binary()) -> boolean().
terminal(Kind) ->
    lists:member(Kind, [<<"response.completed">>, <<"response.failed">>, <<"response.incomplete">>]).

%% Record the response identity, snapshot and terminal outcome.
-spec response_event(binary(), map(), accumulated_state()) -> accumulated_state().
response_event(Kind, Data, State) ->
    Terminal = terminal(Kind),
    try
        Response = maps:get(<<"response">>, Data, null),
        require(is_map(Response)),
        ID = optional_text(Response, <<"id">>),
        case
            maps:get(response_id, State) =:= null orelse ID =:= null orelse
                maps:get(response_id, State) =:= ID
        of
            true -> ok;
            false -> throw({invalid_ws_event, error_value(invalid_response), keep})
        end,
        Output = maps:get(<<"output">>, Response, null),
        require(Output =:= null orelse is_list(Output)),
        Ready =
            case Output of
                null ->
                    State;
                _ ->
                    Items = lists:foldl(
                        fun({Index, Item}, Acc) -> add_item(Index, Item, Acc) end,
                        #{},
                        lists:enumerate(0, Output)
                    ),
                    index_shells(State#{output := Items, shell_counts := #{}})
            end,
        Bound = bind(Data, Ready#{
            response := maps:remove(<<"output">>, Response),
            response_id :=
                case ID of
                    null -> maps:get(response_id, State);
                    <<>> -> maps:get(response_id, State);
                    _ -> ID
                end
        }),
        case Terminal of
            false ->
                Bound;
            true ->
                {ok, Final} = openai_response:from_stream(
                    Response,
                    #{status => undefined, headers => [], request_id => undefined}
                ),
                Bound#{final := Final, terminal := Kind}
        end
    catch
        throw:{invalid_ws_event, Error, keep} -> throw({invalid_ws_event, Error, false});
        throw:{invalid_ws_event, Error, _} -> throw({invalid_ws_event, Error, Terminal})
    end.

%% Merge an incremental event into its output item.
-spec progress(binary(), map(), accumulated_state()) -> accumulated_state().
progress(Kind, Data, State) ->
    Index = index(Data, <<"output_index">>),
    case lists:member(Kind, [<<"response.output_item.added">>, <<"response.output_item.done">>]) of
        true ->
            Items = add_item(Index, maps:get(<<"item">>, Data, null), maps:get(output, State)),
            index_shells(bind(Data, State#{output := Items}));
        false ->
            progress_fields(Kind, Data, Index, State)
    end.

%% Resolve item and part positions before applying a delta.
-spec progress_fields(binary(), map(), non_neg_integer(), accumulated_state()) ->
    accumulated_state().
progress_fields(Kind, Data, Index, State) ->
    Value =
        case Kind of
            <<"response.output_text.done">> ->
                text(Data, <<"text">>);
            <<"response.refusal.done">> ->
                text(Data, <<"refusal">>);
            <<"response.function_call_arguments.done">> ->
                text(Data, <<"arguments">>);
            <<"response.mcp_call_arguments.done">> ->
                text(Data, <<"arguments">>);
            <<"response.custom_tool_call_input.done">> ->
                text(Data, <<"input">>);
            <<"response.content_part.", _/binary>> ->
                Part = maps:get(<<"part">>, Data, null),
                case text(Part, <<"type">>) of
                    <<"output_text">> -> text(Part, <<"text">>);
                    _ -> <<>>
                end;
            _ ->
                text(Data, <<"delta">>)
        end,
    IsContent = content_kind(Kind),
    Position =
        case IsContent of
            true -> index(Data, <<"content_index">>);
            false -> 0
        end,
    ID = text(Data, <<"item_id">>),
    Items = maps:get(output, State),
    Previous = maps:get(Index, Items, empty_item(ID)),
    Refusal = lists:member(Kind, [<<"response.refusal.delta">>, <<"response.refusal.done">>]),
    Part0 = maps:get(Position, maps:get(content, Previous), #{}),
    Seed =
        case
            Refusal andalso (maps:get(id, Previous) =:= null orelse maps:get(id, Previous) =:= ID)
        of
            true ->
                case maps:find(<<"type">>, Part0) of
                    {ok, Type} when Type =/= <<"refusal">> -> ignored;
                    _ ->
                        case
                            Kind =:= <<"response.refusal.delta">> andalso
                                not maps:is_key(Position, maps:get(refusals, Previous)) andalso
                                maps:is_key(<<"refusal">>, Part0)
                        of
                            true -> text(Part0, <<"refusal">>);
                            false -> <<>>
                        end
                end;
            false ->
                <<>>
        end,
    case Seed =:= ignored orelse retired(Previous, ID) orelse family_mismatch(Previous, ID, Kind) of
        true ->
            case Seed of
                ignored -> State;
                _ -> bind(Data, State)
            end;
        false ->
            Item =
                case maps:get(id, Previous) of
                    Old when is_binary(Old), Old =/= <<>>, ID =/= <<>>, Old =/= ID ->
                        (empty_item(ID))#{retired := (maps:get(retired, Previous))#{Old => true}};
                    _ ->
                        Previous#{
                            id :=
                                case ID of
                                    <<>> -> maps:get(id, Previous);
                                    _ -> ID
                                end
                        }
                end,
            New = change(Kind, Data, Position, Value, Seed, Item),
            index_shells(bind(Data, State#{output := Items#{Index => New}}))
    end.

%% Recognize events that address an output content part.
-spec content_kind(binary()) -> boolean().
content_kind(Kind) ->
    lists:member(Kind, [
        <<"response.content_part.added">>,
        <<"response.content_part.done">>,
        <<"response.output_text.delta">>,
        <<"response.output_text.done">>,
        <<"response.refusal.delta">>,
        <<"response.refusal.done">>
    ]).

%% Detect a delta incompatible with the current item's family.
-spec family_mismatch(item(), binary(), binary()) -> boolean().
family_mismatch(#{type := Type, data := Raw, id := ID}, Incoming, Kind) when
    (Type =:= <<"function_call">> orelse Type =:= <<"custom_tool_call">>),
    not is_map_key(<<"id">>, Raw)
->
    Allowed =
        case Type of
            <<"function_call">> ->
                [
                    <<"response.function_call_arguments.delta">>,
                    <<"response.function_call_arguments.done">>
                ];
            _ ->
                [
                    <<"response.custom_tool_call_input.delta">>,
                    <<"response.custom_tool_call_input.done">>
                ]
        end,
    not lists:member(Kind, Allowed) orelse
        (ID =/= null andalso ID =/= <<>> andalso ID =/= Incoming);
family_mismatch(_, _, _) ->
    false.

%% Apply a delta or a completed value to the selected item.
-spec change(binary(), map(), non_neg_integer(), binary(), term(), item()) -> item().
change(<<"response.output_text.", Operation/binary>>, Data, Position, Value, _, Item) ->
    Texts = update_parts(maps:get(text, Item), Position, Value, Operation, <<>>),
    Content = maps:get(content, Item),
    Part = maps:get(Position, Content, #{}),
    Probability = maps:with([<<"logprobs">>], Data),
    NewPart =
        case
            {Operation, maps:get(<<"logprobs">>, Part, null),
                maps:get(<<"logprobs">>, Probability, null)}
        of
            {<<"delta">>, Old, Incoming} when is_list(Old), is_list(Incoming) ->
                Part#{<<"logprobs">> => Old ++ Incoming};
            _ ->
                maps:merge(Part, Probability)
        end,
    Item#{text := Texts, content := Content#{Position => NewPart}};
change(<<"response.refusal.", Operation/binary>>, _, Position, Value, Seed, Item) ->
    Item#{refusals := update_parts(maps:get(refusals, Item), Position, Value, Operation, Seed)};
change(<<"response.content_part.", _/binary>>, Data, Position, Value, _, Item) ->
    Part = maps:get(<<"part">>, Data),
    Content = maps:get(content, Item),
    Text = maps:get(text, Item),
    NewText =
        case maps:get(<<"type">>, Part) of
            <<"output_text">> -> Text#{Position => [Value]};
            _ -> maps:remove(Position, Text)
        end,
    Item#{
        content := Content#{Position => Part},
        text := NewText,
        refusals := maps:remove(Position, maps:get(refusals, Item)),
        annotations := maps:remove(Position, maps:get(annotations, Item)),
        rich := maps:remove({reasoning, Position}, maps:get(rich, Item))
    };
change(<<"response.custom_tool_call_input.", Operation/binary>>, _, _, Value, _, Item) ->
    Item#{input := fragments(maps:get(input, Item), Value, Operation)};
change(Kind, _, _, Value, _, Item) ->
    Operation = lists:last(binary:split(Kind, <<".">>, [global])),
    Item#{arguments := fragments(maps:get(arguments, Item), Value, Operation)}.

%% Replace a completed part or extend its pending fragments.
-spec update_parts(
    #{non_neg_integer() => [binary()]}, non_neg_integer(), binary(), binary(), binary()
) -> #{non_neg_integer() => [binary()]}.
update_parts(Parts, Position, Value, Operation, Seed) ->
    Parts#{Position => fragments(maps:get(Position, Parts, [Seed]), Value, Operation)}.
%% Collect successive fragments while respecting authoritative done values.
-spec fragments([binary()], binary(), binary()) -> [binary()].
fragments(_, Value, <<"done">>) -> [Value];
fragments(Old, Value, <<"delta">>) -> Old ++ [Value].

%% Initialize an output slot before detailed item data arrives.
-spec empty_item(null | binary()) ->
    #{
        annotations := #{},
        arguments := [],
        call_id := null,
        content := #{},
        data := #{},
        id := null | binary(),
        input := [],
        name := null,
        refusals := #{},
        retired := #{},
        rich := #{},
        shell := #{},
        text := #{},
        type := null
    }.
empty_item(ID) ->
    #{
        id => ID,
        type => null,
        name => null,
        call_id => null,
        retired => #{},
        arguments => [],
        input => [],
        text => #{},
        refusals => #{},
        data => #{},
        content => #{},
        annotations => #{},
        rich => #{},
        shell => #{}
    }.

%% Merge an output item at its index and check its identity.
-spec add_item(non_neg_integer(), null | map(), #{non_neg_integer() => item()}) ->
    #{non_neg_integer() => item()}.
add_item(_, null, Items) ->
    Items;
add_item(Index, Raw, Items) ->
    require(is_map(Raw)),
    ID = optional_text(Raw, <<"id">>),
    Type = text(Raw, <<"type">>),
    Previous = maps:get(Index, Items, empty_item(null)),
    case ID =/= null andalso ID =/= <<>> andalso retired(Previous, ID) of
        true ->
            Items;
        false ->
            Retired =
                case {maps:get(id, Previous), ID} of
                    {Old, New} when
                        is_binary(Old), Old =/= <<>>, is_binary(New), New =/= <<>>, Old =/= New
                    ->
                        (maps:get(retired, Previous))#{Old => true};
                    _ ->
                        maps:get(retired, Previous)
                end,
            Base = (empty_item(ID))#{
                type := Type,
                name := optional_text(Raw, <<"name">>),
                call_id := optional_text(Raw, <<"call_id">>),
                retired := Retired,
                data := Raw
            },
            Item = seed_item(Type, Raw, Base),
            Items#{Index => Item}
    end.

%% Populate accumulation fields from an existing item snapshot.
-spec seed_item(binary(), map(), #{
    annotations := #{},
    arguments := [],
    call_id := null | binary(),
    content := #{},
    data := map(),
    id := null | binary(),
    input := [],
    name := null | binary(),
    refusals := #{},
    retired := map(),
    rich := #{},
    shell := #{},
    text := #{},
    type := binary()
}) ->
    #{
        annotations := #{},
        arguments := [binary()],
        call_id := null | binary(),
        content := map(),
        data := map(),
        id := null | binary(),
        input := [binary()],
        name := null | binary(),
        refusals := #{},
        retired := map(),
        rich := #{},
        shell := #{},
        text := map(),
        type := binary()
    }.
seed_item(<<"message">>, Raw, Item) ->
    case maps:get(<<"content">>, Raw, null) of
        null ->
            Item;
        Parts when is_list(Parts) ->
            {Content, Text} = lists:foldl(
                fun({Index, Part}, {Contents, Texts}) ->
                    case Part of
                        null ->
                            {Contents, Texts};
                        _ ->
                            require(is_map(Part)),
                            Type = text(Part, <<"type">>),
                            NewText =
                                case {Type, optional_text(Part, <<"text">>)} of
                                    {<<"output_text">>, Value} when is_binary(Value) ->
                                        Texts#{Index => [Value]};
                                    _ ->
                                        Texts
                                end,
                            {Contents#{Index => Part}, NewText}
                    end
                end,
                {#{}, #{}},
                lists:enumerate(0, Parts)
            ),
            Item#{data := Raw#{<<"content">> => []}, content := Content, text := Text};
        _ ->
            invalid()
    end;
seed_item(Type, Raw, Item) when
    Type =:= <<"function_call">>; Type =:= <<"mcp_call">>; Type =:= <<"mcp_approval_request">>
->
    Item#{arguments := seed(optional_text(Raw, <<"arguments">>))};
seed_item(<<"custom_tool_call">>, Raw, Item) ->
    Item#{input := seed(optional_text(Raw, <<"input">>))};
seed_item(<<"reasoning">>, Raw, Item) ->
    case maps:get(<<"content">>, Raw, null) of
        Parts when is_list(Parts) ->
            Item#{
                content := maps:from_list([
                    {Index, Part}
                 || {Index, Part} <- lists:enumerate(0, Parts), is_map(Part)
                ])
            };
        _ ->
            Item
    end;
seed_item(_, _, Item) ->
    Item.

%% Attach an annotation to the indexed content part.
-spec annotation(map(), accumulated_state()) -> accumulated_state().
annotation(
    Data,
    #{bound := Bound, terminal := Terminal, error := Error, stream := Stream, output := Items} =
        State
) ->
    Index = maps:get(<<"output_index">>, Data, null),
    Position = maps:get(<<"content_index">>, Data, null),
    Annotation = maps:get(<<"annotation_index">>, Data, null),
    Valid =
        Bound andalso Terminal =:= null andalso Error =:= null andalso
            Stream =:= maps:get(<<"stream_id">>, Data, null) andalso
            lists:all(fun valid_index/1, [Index, Position, Annotation]),
    case {Valid, maps:find(Index, Items), maps:find(<<"annotation">>, Data)} of
        {true, {ok, #{id := ID, annotations := All} = Item}, {ok, Value}} ->
            case ID =:= maps:get(<<"item_id">>, Data, null) of
                true ->
                    Part = maps:get(Position, All, #{}),
                    State#{
                        output := Items#{
                            Index => Item#{
                                annotations := All#{Position => Part#{Annotation => Value}}
                            }
                        }
                    };
                false ->
                    State
            end;
        _ ->
            State
    end.

%% Select the target and value field for a structured event.
-spec rich_spec(term()) ->
    none
    | {part, <<_:64, _:_*8>>, command_add | shell_delta | shell_done | summary_add | summary_done}
    | {status, binary(), binary()}
    | {text, <<_:64, _:_*8>>, code | command | reasoning | summary, <<_:32, _:_*8>>,
        <<_:32, _:_*8>>, none | <<_:104>>}.
rich_spec(<<"response.reasoning_summary_text.", Operation/binary>>) when
    Operation =:= <<"delta">>; Operation =:= <<"done">>
->
    {text, <<"reasoning">>, summary, Operation, value_key(Operation, <<"text">>),
        <<"summary_index">>};
rich_spec(<<"response.reasoning_text.", Operation/binary>>) when
    Operation =:= <<"delta">>; Operation =:= <<"done">>
->
    {text, <<"reasoning">>, reasoning, Operation, value_key(Operation, <<"text">>),
        <<"content_index">>};
rich_spec(<<"response.code_interpreter_call_code.", Operation/binary>>) when
    Operation =:= <<"delta">>; Operation =:= <<"done">>
->
    {text, <<"code_interpreter_call">>, code, Operation, value_key(Operation, <<"code">>), none};
rich_spec(<<"response.shell_call_command.", Operation/binary>>) when
    Operation =:= <<"delta">>; Operation =:= <<"done">>
->
    {text, <<"shell_call">>, command, Operation, value_key(Operation, <<"command">>),
        <<"command_index">>};
rich_spec(<<"response.reasoning_summary_part.added">>) ->
    {part, <<"reasoning">>, summary_add};
rich_spec(<<"response.reasoning_summary_part.done">>) ->
    {part, <<"reasoning">>, summary_done};
rich_spec(<<"response.shell_call_command.added">>) ->
    {part, <<"shell_call">>, command_add};
rich_spec(<<"response.shell_call_output_content.delta">>) ->
    {part, <<"shell_call_output">>, shell_delta};
rich_spec(<<"response.shell_call_output_content.done">>) ->
    {part, <<"shell_call_output">>, shell_done};
rich_spec(Kind) when is_binary(Kind) ->
    case binary:split(Kind, <<".">>, [global]) of
        [<<"response">>, Type, Status] ->
            Allowed =
                case Type of
                    <<"code_interpreter_call">> ->
                        [<<"in_progress">>, <<"interpreting">>, <<"completed">>];
                    <<"file_search_call">> ->
                        [<<"in_progress">>, <<"searching">>, <<"completed">>];
                    <<"web_search_call">> ->
                        [<<"in_progress">>, <<"searching">>, <<"completed">>];
                    <<"image_generation_call">> ->
                        [<<"in_progress">>, <<"generating">>, <<"completed">>];
                    <<"mcp_call">> ->
                        [<<"in_progress">>, <<"completed">>, <<"failed">>];
                    _ ->
                        []
                end,
            case lists:member(Status, Allowed) of
                true -> {status, Type, Status};
                false -> none
            end;
        _ ->
            none
    end;
rich_spec(_) ->
    none.

%% Resolve the event key carrying the delta or completed value.
-spec value_key(<<_:32, _:_*8>>, <<_:32, _:_*24>>) -> <<_:32, _:_*8>>.
value_key(<<"delta">>, _) -> <<"delta">>;
value_key(<<"done">>, Key) -> Key.

%% Apply structured progress to the referenced output slot.
-spec rich(binary(), rich_event(), map(), accumulated_state()) -> accumulated_state().
rich(Kind, Spec, Data, #{output := Items} = State) ->
    Index = index(Data, <<"output_index">>),
    ID =
        case Kind of
            <<"response.shell_call_command.", _/binary>> -> null;
            _ -> text(Data, <<"item_id">>)
        end,
    Expected = element(2, Spec),
    case maps:find(Index, Items) of
        {ok, #{type := Expected, id := ItemID} = Item} when ID =:= null; ID =:= ItemID ->
            New = rich_item(Spec, Data, Item, State),
            index_shells(State#{output := Items#{Index => New}});
        _ ->
            State
    end.

%% Update an item or one of its nested parts from the event.
-spec rich_item(rich_event(), map(), item(), accumulated_state()) -> item().
rich_item({status, _, Status}, _, #{data := Raw} = Item, _) ->
    Item#{data := Raw#{<<"status">> => Status}};
rich_item({text, _, Field, Operation, Key, IndexKey}, Data, #{rich := Rich} = Item, _) ->
    Position =
        case IndexKey of
            none -> 0;
            _ -> index(Data, IndexKey)
        end,
    Value = text(Data, Key),
    Seed0 =
        case Field of
            reasoning ->
                Part = maps:get(Position, maps:get(content, Item), #{}),
                require(maps:get(<<"type">>, Part, null) =:= <<"reasoning_text">>),
                maps:get(<<"text">>, Part, null);
            _ ->
                rich_value(maps:get(data, Item), Field, Position)
        end,
    Seed =
        case {Field, Seed0} of
            {code, null} -> <<>>;
            _ -> Seed0
        end,
    Parts =
        case Operation of
            <<"done">> ->
                [Value];
            <<"delta">> ->
                require(is_binary(Seed)),
                maps:get({Field, Position}, Rich, [Seed]) ++ [Value]
        end,
    Item#{rich := Rich#{{Field, Position} => Parts}};
rich_item({part, _, Mode}, Data, #{data := Raw, rich := Rich} = Item, State) when
    Mode =:= summary_add; Mode =:= summary_done
->
    Position = index(Data, <<"summary_index">>),
    Parts = array(maps:get(<<"summary">>, Raw, null)),
    Part = maps:get(<<"part">>, Data, null),
    require(text(Part, <<"type">>) =:= <<"summary_text">>),
    _ = text(Part, <<"text">>),
    New = replace(Parts, Position, Part, Mode =:= summary_add),
    _ = State,
    Item#{data := Raw#{<<"summary">> => New}, rich := maps:remove({summary, Position}, Rich)};
rich_item({part, _, command_add}, Data, #{data := Raw, rich := Rich} = Item, _) ->
    Position = index(Data, <<"command_index">>),
    Action = maps:get(<<"action">>, Raw, null),
    require(is_map(Action)),
    Commands = array(maps:get(<<"commands">>, Action, null)),
    Command = text(Data, <<"command">>),
    Item#{
        data := Raw#{
            <<"action">> => Action#{<<"commands">> => replace(Commands, Position, Command, true)}
        },
        rich := maps:remove({command, Position}, Rich)
    };
rich_item({part, _, Mode}, Data, #{shell := Shell, rich := Rich, call_id := CallID} = Item, #{
    shell_counts := Counts
}) ->
    Position = index(Data, <<"command_index">>),
    case maps:find(CallID, Counts) of
        {ok, Bound} -> require(Position < Bound);
        error -> ok
    end,
    case Mode of
        shell_done ->
            Parts = array(maps:get(<<"output">>, Data, null)),
            lists:foreach(
                fun(Part) ->
                    _ = text(Part, <<"stdout">>),
                    _ = text(Part, <<"stderr">>)
                end,
                Parts
            ),
            Item#{
                shell := Shell#{Position => #{<<"output">> => Parts}},
                rich := maps:without([{stdout, Position}, {stderr, Position}], Rich)
            };
        shell_delta ->
            Delta = maps:get(<<"delta">>, Data, #{}),
            Part = maps:get(Position, Shell, #{}),
            New = lists:foldl(
                fun({Field, Key}, Acc) ->
                    case maps:get(Key, Delta, null) of
                        null ->
                            Acc;
                        _ ->
                            Value = text(Delta, Key),
                            Seed =
                                case maps:is_key(Key, Part) of
                                    true -> text(Part, Key);
                                    false -> <<>>
                                end,
                            Acc#{
                                {Field, Position} => maps:get({Field, Position}, Acc, [Seed]) ++
                                    [Value]
                            }
                    end
                end,
                Rich,
                [{stdout, <<"stdout">>}, {stderr, <<"stderr">>}]
            ),
            Item#{shell := Shell#{Position => Part}, rich := New}
    end.

%% Extract the event value appropriate to the selected field.
-spec rich_value(map(), atom(), term()) -> binary().
rich_value(Raw, code, _) ->
    maps:get(<<"code">>, Raw, null);
rich_value(Raw, summary, Position) ->
    Parts = array(maps:get(<<"summary">>, Raw, null)),
    Part = at(Parts, Position),
    require(is_map(Part)),
    maps:get(<<"text">>, Part, null);
rich_value(Raw, command, Position) ->
    Action = maps:get(<<"action">>, Raw, null),
    require(is_map(Action)),
    at(array(maps:get(<<"commands">>, Action, null)), Position).

%% Store the accumulated value under the model's wire key.
-spec set_rich(map(), code | command | summary, non_neg_integer() | none, binary()) -> map().
set_rich(Raw, code, _, Value) ->
    Raw#{<<"code">> => Value};
set_rich(Raw, summary, Position, Value) ->
    Parts = maps:get(<<"summary">>, Raw),
    Part = at(Parts, Position),
    Raw#{<<"summary">> => replace(Parts, Position, Part#{<<"text">> => Value}, false)};
set_rich(Raw, command, Position, Value) ->
    Action = maps:get(<<"action">>, Raw),
    Commands = maps:get(<<"commands">>, Action),
    Raw#{<<"action">> => Action#{<<"commands">> => replace(Commands, Position, Value, false)}}.

%% Read a list-valued field using an empty list for absent data.
-spec array(maybe_improper_list()) -> maybe_improper_list().
array(Value) when is_list(Value) -> Value;
array(_) -> invalid().
%% Get an indexed part while checking its position.
-spec at(nonempty_list(Value), non_neg_integer()) -> Value.
at(Values, Position) ->
    require(Position < length(Values)),
    lists:nth(Position + 1, Values).
%% Replace an indexed value and extend the list only when allowed.
-spec replace([Value], non_neg_integer(), Value, boolean()) -> nonempty_list(Value).
replace(Values, Position, Value, Append) ->
    require(Position < length(Values) orelse (Append andalso Position =:= length(Values))),
    {Before, Rest} = lists:split(Position, Values),
    Before ++
        [
            Value
            | case Rest of
                [] -> [];
                [_ | Tail] -> Tail
            end
        ].

%% Index the response's existing item shells before merging progress.
-spec index_shells(accumulated_state()) -> accumulated_state().
index_shells(#{output := Items} = State) ->
    Counts = lists:foldl(
        fun({_Index, Item}, Acc) ->
            case Item of
                #{
                    type := <<"shell_call">>,
                    call_id := CallID,
                    data := #{<<"action">> := #{<<"commands">> := Commands}}
                } when
                    is_binary(CallID), is_list(Commands)
                ->
                    Acc#{CallID => length(Commands)};
                _ ->
                    Acc
            end
        end,
        #{},
        sorted(Items)
    ),
    State#{shell_counts := Counts}.

%% Combine the original output item with accumulated fields.
-spec detailed_item(non_neg_integer(), item()) -> map().
detailed_item(
    Index,
    #{
        data := Raw,
        rich := Rich,
        text := Text,
        refusals := Refusals,
        content := Content,
        annotations := Annotations,
        shell := Shell,
        type := Type
    } = Item
) ->
    Enriched = lists:foldl(
        fun({{Field, Position}, Parts}, Acc) ->
            case lists:member(Field, [summary, code, command]) of
                true -> set_rich(Acc, Field, Position, join(Parts));
                false -> Acc
            end
        end,
        Raw,
        sorted(Rich)
    ),
    WithID =
        case
            map_size(Raw) =:= 0 andalso is_binary(maps:get(id, Item)) andalso
                maps:get(id, Item) =/= <<>>
        of
            true -> Enriched#{<<"id">> => maps:get(id, Item)};
            false -> Enriched
        end,
    WithArgs =
        case maps:get(arguments, Item) of
            [] -> WithID;
            Parts1 -> WithID#{<<"arguments">> => join(Parts1)}
        end,
    Data =
        case maps:get(input, Item) of
            [] -> WithArgs;
            Parts2 -> WithArgs#{<<"input">> => join(Parts2)}
        end,
    Positions = lists:usort(
        maps:keys(Content) ++ maps:keys(Text) ++ maps:keys(Refusals) ++ maps:keys(Annotations)
    ),
    PartPairs = [{Position, detailed_part(Position, Item)} || Position <- Positions],
    Rows = [
        #{<<"content_index">> => Position, <<"part">> => Part}
     || {Position, Part} <- PartPairs
    ],
    Projected =
        case Type of
            <<"reasoning">> ->
                project_parts(
                    Data,
                    <<"content">>,
                    [
                        {Position, raw_reasoning_part(Position, Content, Text, Refusals, Rich)}
                     || {Position, _} <- PartPairs
                    ]
                );
            _ ->
                Data
        end,
    Base = #{<<"output_index">> => Index, <<"item">> => Projected},
    WithContent =
        case Type of
            <<"message">> ->
                case maps:is_key(<<"content">>, Projected) orelse Rows =/= [] of
                    false ->
                        Base;
                    true ->
                        Original = maps:get(<<"content">>, Projected, null),
                        Base#{
                            <<"item">> := maps:remove(<<"content">>, Projected),
                            <<"content">> =>
                                case Rows =/= [] orelse is_list(Original) of
                                    true -> Rows;
                                    false -> null
                                end
                        }
                end;
            _ ->
                Base#{<<"content">> => Rows}
        end,
    case Type of
        <<"shell_call_output">> ->
            WithContent#{
                <<"shell_output">> =>
                    [
                        #{
                            <<"command_index">> => Position,
                            <<"data">> => shell_part(Position, Part, Rich)
                        }
                     || {Position, Part} <- sorted(Shell)
                    ]
            };
        _ ->
            WithContent
    end.

%% Recover the underlying reasoning part for the requested position.
-spec raw_reasoning_part(non_neg_integer(), map(), map(), map(), map()) -> map().
raw_reasoning_part(Position, Content, Text, Refusals, Rich) ->
    Part0 = maps:get(Position, Content, #{}),
    Part1 =
        case maps:find(Position, Text) of
            {ok, Parts1} -> Part0#{<<"text">> => join(Parts1)};
            error -> Part0
        end,
    Part2 =
        case maps:find(Position, Refusals) of
            {ok, Parts2} -> Part1#{<<"refusal">> => join(Parts2)};
            error -> Part1
        end,
    case maps:find({reasoning, Position}, Rich) of
        {ok, Parts3} -> Part2#{<<"text">> => join(Parts3)};
        error -> Part2
    end.

%% Project a part with its text and annotations.
-spec detailed_part(non_neg_integer(), item()) -> map().
detailed_part(Position, #{
    content := Content, text := Text, refusals := Refusals, rich := Rich, annotations := Annotations
}) ->
    Part = raw_reasoning_part(Position, Content, Text, Refusals, Rich),
    case {maps:get(<<"annotations">>, Part, null), maps:find(Position, Annotations)} of
        {Original, Extra} when is_list(Original); element(1, Extra) =:= ok ->
            Base =
                case Original of
                    Values when is_list(Values) -> maps:from_list(lists:enumerate(0, Values));
                    _ -> #{}
                end,
            New = maps:merge(Base, maps:get(Position, Annotations, #{})),
            Part#{
                <<"annotations">> => [
                    #{<<"annotation_index">> => Index, <<"annotation">> => Value}
                 || {Index, Value} <- sorted(New)
                ]
            };
        _ ->
            Part
    end.

%% Resolve an existing part or the shell needed for a new one.
-spec shell_part(non_neg_integer(), map(), map()) -> map().
shell_part(Position, Part, Rich) ->
    lists:foldl(
        fun({Field, Key}, Acc) ->
            case maps:find({Field, Position}, Rich) of
                {ok, Parts} -> Acc#{Key => join(Parts)};
                error -> Acc
            end
        end,
        Part,
        [{stdout, <<"stdout">>}, {stderr, <<"stderr">>}]
    ).

%% Render ordered indexed parts into the selected output field.
-spec project_parts(#{binary() => term()}, binary(), [{non_neg_integer(), map()}]) -> map().
project_parts(Data, Key, Parts) ->
    Original =
        case maps:get(Key, Data, null) of
            Values when is_list(Values) -> Values;
            _ -> []
        end,
    Projected = lists:foldl(
        fun({Position, Part}, Acc) ->
            case Position =< length(Acc) of
                true -> replace(Acc, Position, Part, true);
                false -> Acc
            end
        end,
        Original,
        Parts
    ),
    case Projected of
        [] -> Data;
        _ -> Data#{Key => Projected}
    end.

%% Bind the accumulator to the response and stream identifiers.
-spec bind(map(), accumulated_state()) -> accumulated_state().
bind(Data, State) -> State#{bound := true, stream := maps:get(<<"stream_id">>, Data, null)}.
%% Detect a response that has already left the active stream.
-spec retired(item(), null | binary()) -> boolean().
retired(Item, ID) -> maps:is_key(ID, maps:get(retired, Item)).
%% Initialize indexed state from an existing response snapshot.
-spec seed(null | binary()) -> [binary()].
seed(null) -> [];
seed(Value) -> [Value].
%% Order indexed entries by their numeric position.
-spec sorted(#{non_neg_integer() => Value}) -> [{non_neg_integer(), Value}].
sorted(Map) -> lists:sort(maps:to_list(Map)).
%% Join retained fragments into one binary.
-spec join(binary() | [binary()]) -> binary().
join(Fragments) -> iolist_to_binary(Fragments).
%% Require a binary event field.
-spec text(map(), binary()) -> binary().
text(Map, Key) when is_map(Map) ->
    Value = maps:get(Key, Map, null),
    require(is_binary(Value)),
    Value;
text(_, _) ->
    invalid().
%% Read optional event text while preserving absence.
-spec optional_text(#{binary() => term()}, binary()) -> null | binary().
optional_text(Map, Key) ->
    case maps:get(Key, Map, null) of
        null -> null;
        _ -> text(Map, Key)
    end.
%% Read the requested event index and validate its range.
-spec index(map(), binary()) -> non_neg_integer().
index(Data, Key) ->
    Value = maps:get(Key, Data, null),
    require(valid_index(Value)),
    Value.
%% Accept only supported nonnegative positions.
-spec valid_index(integer()) -> boolean().
valid_index(Value) -> is_integer(Value) andalso Value >= 0.
%% Reject inconsistent event data before updating state.
-spec require(true) -> ok.
require(true) -> ok;
require(false) -> invalid().
%% Signal an invalid event to the accumulator boundary.
-spec invalid() -> no_return().
invalid() -> throw({invalid_ws_event, error_value(invalid_response), false}).
%% Build a public error without returning the original frame.
-spec error_value(api_error | invalid_argument | invalid_response | response_not_completed) ->
    #{
        kind := api_error | invalid_argument | invalid_response | response_not_completed,
        message := <<_:312>>
    }.
error_value(Kind) -> #{kind => Kind, message => <<"Responses WebSocket accumulation failed">>}.
