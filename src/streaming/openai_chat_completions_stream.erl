%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_chat_completions_stream).

-moduledoc "Chat chunk accumulation and pull helpers. Application validators run in the consumer, not the HTTP driver.".

-export([
    open/3,
    next/1,
    until_done/1,
    get_final_completion/1,
    close/1,
    new/2,
    handle_chunk/2,
    current_completion_snapshot/1
]).

-export_type([response_format/0, state/0]).

%% Identifies one optional field projection in the pure accumulator. Neither
%% delta/message JSON nor a validator result is copied/reparsed by grouping it.
-type delta_projection() :: #{event_kind := content_delta | refusal_delta, field := binary()}.

-doc "Optional parser and output schema used while accumulating chat chunks.".
-type response_format() ::
    undefined
    | map()
    | {typed, #{
        name := binary(),
        schema := map(),
        parse := fun((binary()) -> {ok, openai_request:json_value()} | {error, term()})
    }}.
-doc "Current chat snapshot, completion flags and pending derived events.".
-opaque state() :: #{
    kind := chat,
    snapshot := map() | undefined,
    format := response_format(),
    tools := [map()],
    choices := map(),
    pending := [tuple() | atom()],
    chunk := map(),
    limits := openai_sse:limits()
}.

%% Open a chat stream with local parsers separated from the wire request.
-doc false.
-spec open(openai:client(), map(), map()) -> {ok, openai_stream:stream()} | {error, openai:error()}.
open(Client, Params, Options) when is_map(Params), is_map(Options) ->
    try
        true = not maps:is_key(stream, Params) andalso not maps:is_key(<<"stream">>, Params),
        true = maps:get(response_mode, Options, chat_completion) =:= chat_completion,
        Format =
            case param(Params, response_format, undefined) of
                omit -> undefined;
                Fmt -> Fmt
            end,
        ToolOption = param(Params, tools, undefined),
        Tools =
            case ToolOption of
                Value when Value =:= undefined; Value =:= omit -> [];
                Value -> Value
            end,
        {ok, State} = new(Format, Tools),
        Wire0 = maps:without([response_format, <<"response_format">>, tools, <<"tools">>], Params),
        Wire1 =
            case Format of
                undefined ->
                    Wire0;
                {typed, #{name := Name, schema := Schema}} ->
                    Wire0#{
                        response_format => #{
                            <<"type">> => <<"json_schema">>,
                            <<"json_schema">> => #{
                                <<"name">> => Name, <<"schema">> => Schema, <<"strict">> => true
                            }
                        }
                    };
                _ ->
                    Wire0#{response_format => Format}
            end,
        Wire =
            case ToolOption of
                Absent when Absent =:= undefined; Absent =:= omit -> Wire1;
                _ -> Wire1#{tools => [wire_tool(Tool) || Tool <- Tools]}
            end,
        case
            openai_chat_completions:create(Client, Wire#{stream => true}, Options#{
                response_mode => chat_completion
            })
        of
            {ok, Stream} ->
                StreamState = State#{limits := maps:get(stream_limits, Options, #{})},
                case openai_stream:state(Stream, StreamState) of
                    ok ->
                        {ok, openai_stream:as_chat(Stream)};
                    Error ->
                        case openai_response:close_stream_cursor(Stream) of
                            ok -> failure(unsupported_option);
                            {error, #{kind := invalid_argument}} -> fail(Stream, Error);
                            Cleanup -> Cleanup
                        end
                end;
            Error ->
                Error
        end
    catch
        _:_ -> failure(invalid_argument)
    end;
open(_, _, _) ->
    failure(invalid_argument).

%% Read an optional stream parameter with its fallback.
-spec param(map(), response_format | tools, undefined) -> term().
param(Params, Key, Default) ->
    Bin = atom_to_binary(Key),
    true = not (maps:is_key(Key, Params) andalso maps:is_key(Bin, Params)),
    maps:get(Key, Params, maps:get(Bin, Params, Default)).

%% Remove local callbacks from a tool definition before encoding.
-spec wire_tool(#{term() => term()}) -> map().
wire_tool(#{parse := Function, <<"type">> := <<"function">>, <<"function">> := Fun} = Tool) when
    is_function(Function, 1)
->
    true = not maps:is_key(<<"parse">>, Tool),
    true = maps:get(<<"strict">>, Fun, false) =:= true,
    maps:remove(parse, Tool);
wire_tool(Tool) when is_map(Tool) ->
    true = not maps:is_key(parse, Tool),
    Tool;
wire_tool(_) ->
    error(invalid_argument).

-doc "Create immutable Chat accumulation state; does not open HTTP or call a validator.".
-spec new(response_format(), [map()]) -> {ok, state()} | {error, openai:error()}.
new(Format, Tools) ->
    safe(fun() ->
        case Format of
            undefined ->
                ok;
            FormatMap when is_map(FormatMap) -> ok;
            {typed, #{name := Name, schema := Schema, parse := Parser} = Descriptor} when
                is_binary(Name), is_map(Schema), is_function(Parser, 1), map_size(Descriptor) =:= 3
            ->
                ok;
            _ ->
                error(invalid_argument)
        end,
        true = is_list(Tools),
        _ = [wire_tool(Tool) || Tool <- Tools],
        {ok, #{
            kind => chat,
            snapshot => undefined,
            format => Format,
            tools => Tools,
            choices => #{},
            pending => [],
            chunk => #{},
            limits => #{}
        }}
    end).

-doc "Read the next derived event using the existing owner-only cursor.".
-spec next(openai_stream:stream()) -> openai_stream:result().
next(Stream) ->
    case openai_stream:state(Stream) of
        {ok, #{kind := chat, pending := [Intent | Rest]} = StreamState} ->
            case
                safe(fun() ->
                    {ok, render(Intent, StreamState)}
                end)
            of
                {ok, Event} ->
                    case openai_stream:state(Stream, StreamState#{pending := Rest}) of
                        ok -> {ok, Event};
                        Error -> fail(Stream, Error)
                    end;
                Error ->
                    fail(Stream, Error)
            end;
        {ok, #{kind := chat} = StreamState} ->
            read_chunk(Stream, StreamState);
        {ok, _} ->
            failure(invalid_argument);
        Error ->
            Error
    end.

%% Pull a chat chunk when pending derived events have been consumed.
-spec read_chunk(openai_stream:stream(), state()) -> openai_stream:result().
read_chunk(Stream, State) ->
    case openai_stream:raw_next(Stream) of
        {ok, #{<<"object">> := <<"chat.completion.chunk">>} = Chunk} ->
            case
                safe(fun() ->
                    {Plan, New} = transition(Chunk, State),
                    check_snapshot(New),
                    {ok, New#{pending := Plan, chunk := Chunk}}
                end)
            of
                {ok, StreamState} ->
                    case openai_stream:state(Stream, StreamState) of
                        ok -> next(Stream);
                        Error -> fail(Stream, Error)
                    end;
                Error ->
                    fail(Stream, Error)
            end;
        {ok, #{<<"object">> := _}} ->
            next(Stream);
        {ok, _} ->
            fail(Stream, failure(invalid_response));
        Other ->
            Other
    end.

%% Release the stream after an unrecoverable processing error.
-spec fail(openai_stream:stream(), {error, openai:error()}) -> {error, openai:error()}.
fail(Stream, Error) ->
    case openai_stream:fail(Stream, Error) of
        {error, #{kind := cleanup_timeout}} = Cleanup -> Cleanup;
        _ -> Error
    end.

-doc "Drain the current cursor without issuing another HTTP request.".
-spec until_done(openai_stream:stream()) -> {ok, openai_stream:stream()} | {error, openai:error()}.
until_done(Stream) ->
    case next(Stream) of
        {ok, _} -> until_done(Stream);
        eos -> {ok, Stream};
        Error -> Error
    end.

-doc "Current immutable completion snapshot; does not drain or validate final content.".
-spec current_completion_snapshot(state() | openai_stream:stream()) ->
    {ok, openai_response:response()} | {error, openai:error()}.
current_completion_snapshot(#{kind := chat, snapshot := Snap}) when is_map(Snap) ->
    openai_response:construct(Snap, parsed_chat_completion);
current_completion_snapshot(#{kind := chat, snapshot := undefined}) ->
    failure(invalid_response);
current_completion_snapshot(Stream) ->
    case openai_stream:state(Stream) of
        {ok, StreamState} -> current_completion_snapshot(StreamState);
        Error -> Error
    end.

-doc "Drain a cursor, then parse its snapshot. Pure state input is parsed immediately without claiming transport completion.".
-spec get_final_completion(state() | openai_stream:stream()) ->
    {ok, openai_response:response()} | {error, openai:error()}.
get_final_completion(#{kind := chat, snapshot := _} = State) ->
    safe(fun() ->
        Final = final(State),
        check_snapshot(State#{snapshot := Final}),
        openai_response:construct(Final, parsed_chat_completion)
    end);
get_final_completion(Stream) ->
    case until_done(Stream) of
        {ok, _} ->
            case openai_stream:state(Stream) of
                {ok, State} ->
                    case
                        safe(fun() ->
                            Final = final(State),
                            check_snapshot(State#{snapshot := Final}),
                            {ok, Final}
                        end)
                    of
                        {ok, Snap} ->
                            case openai_stream:metadata(Stream) of
                                #{status := _} = Meta ->
                                    openai_response:from_chat_stream(Snap, Meta);
                                Error ->
                                    fail(Stream, Error)
                            end;
                        Error ->
                            fail(Stream, Error)
                    end;
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

-doc "Close and confirm bounded cleanup through the shared Stream lifecycle.".
-spec close(openai_stream:stream()) -> ok | {error, openai:error()}.
close(Stream) ->
    openai_stream:close(Stream).

-doc "Pure chunk transition: immutable new state and ordered derived event maps.".
-spec handle_chunk(state(), map()) -> {ok, state(), [map()]} | {error, openai:error()}.
handle_chunk(#{kind := chat} = State, Chunk) when is_map(Chunk) ->
    safe(fun() ->
        {Plan, New} = transition(Chunk, State),
        check_snapshot(New),
        {ok, New, [render(EventPlan, New#{chunk := Chunk}) || EventPlan <- Plan]}
    end);
handle_chunk(_, _) ->
    failure(invalid_argument).

%% Produce ordered derived events and the next chat snapshot.
-spec transition(map(), state()) -> {[atom() | tuple()], state()}.
transition(Chunk, State) ->
    New = accumulate(Chunk, State),
    lists:foldl(fun build_choice/2, {[chunk], New}, maps:get(<<"choices">>, Chunk)).

%% Merge the chunk into the current choice snapshots.
-spec accumulate(map(), state()) -> state().
accumulate(Chunk, #{snapshot := undefined} = State) ->
    Choices = maps:get(<<"choices">>, Chunk),
    true = is_list(Choices),
    Converted = [
        begin
            Index = maps:get(<<"index">>, Choice),
            true = is_integer(Index) andalso Index >= 0 andalso Index < length(Choices),
            (maps:remove(<<"delta">>, Choice))#{
                <<"message">> => delta(#{}, maps:get(<<"delta">>, Choice))
            }
        end
     || Choice <- Choices
    ],
    Snap = (maps:remove(<<"obfuscation">>, Chunk))#{
        <<"choices">> := Converted,
        <<"object">> := <<"chat.completion">>,
        <<"system_fingerprint">> => maps:get(<<"system_fingerprint">>, Chunk, null)
    },
    State#{snapshot := Snap};
accumulate(Chunk, #{snapshot := Snap} = State) ->
    NewChoices = lists:foldl(
        fun(Choice, Choices) ->
            ChoiceIndex = maps:get(<<"index">>, Choice),
            true = is_integer(ChoiceIndex) andalso ChoiceIndex >= 0,
            PreviousChoice =
                case ChoiceIndex < length(Choices) of
                    true ->
                        Previous = lists:nth(ChoiceIndex + 1, Choices),
                        Previous#{
                            <<"message">> := message_delta(
                                maps:get(<<"message">>, Previous), maps:get(<<"delta">>, Choice)
                            )
                        };
                    false ->
                        (maps:remove(<<"delta">>, Choice))#{
                            <<"message">> => delta(#{}, maps:get(<<"delta">>, Choice))
                        }
                end,
            MergedChoice =
                case maps:get(<<"finish_reason">>, Choice, null) of
                    null ->
                        PreviousChoice;
                    Reason ->
                        WithFinish = PreviousChoice#{<<"finish_reason">> => Reason},
                        finish_error(Reason, parseable(State), Snap#{
                            <<"choices">> := replace_or_append(Choices, ChoiceIndex, WithFinish)
                        }),
                        WithFinish
                end,
            Message = partial_message(
                maps:get(<<"message">>, MergedChoice), maps:get(<<"delta">>, Choice), State
            ),
            WithMessage = MergedChoice#{<<"message">> := Message},
            UpdatedChoice =
                case maps:get(<<"logprobs">>, Choice, null) of
                    null ->
                        WithMessage;
                    Logprobs ->
                        WithMessage#{
                            <<"logprobs">> => merge_logprobs(
                                maps:get(<<"logprobs">>, WithMessage, null), Logprobs
                            )
                        }
                end,
            replace_or_append(Choices, ChoiceIndex, UpdatedChoice)
        end,
        maps:get(<<"choices">>, Snap),
        maps:get(<<"choices">>, Chunk)
    ),
    New = Snap#{
        <<"choices">> := NewChoices,
        <<"usage">> => maps:get(<<"usage">>, Chunk, null),
        <<"system_fingerprint">> => maps:get(<<"system_fingerprint">>, Chunk, null)
    },
    State#{
        snapshot :=
            case maps:get(<<"moderation">>, Chunk, null) of
                null -> New;
                Value -> New#{<<"moderation">> => Value}
            end
    }.

%% Update the partially parsed message for one choice.
-spec partial_message(map(), map(), state()) -> map().
partial_message(Message, Delta, State) ->
    Content = maps:get(<<"content">>, Message, null),
    SnapshotMessage =
        case
            rich(State) andalso truthy(Content) andalso
                not truthy(maps:get(<<"refusal">>, Message, null))
        of
            true ->
                case string:trim(Content) of
                    <<>> -> Message;
                    _ -> Message#{<<"parsed">> => parsed(Content, partial)}
                end;
            false ->
                Message
        end,
    case maps:get(<<"tool_calls">>, Delta, null) of
        null ->
            SnapshotMessage;
        Deltas ->
            Calls = lists:foldl(
                fun(ToolDelta, Acc) ->
                    Index = maps:get(<<"index">>, ToolDelta),
                    Tool = lists:nth(Index + 1, Acc),
                    replace_or_append(Acc, Index, partial_tool(Tool, State))
                end,
                empty(maps:get(<<"tool_calls">>, SnapshotMessage, null)),
                Deltas
            ),
            SnapshotMessage#{<<"tool_calls">> := Calls}
    end.

%% Apply the message delta while preserving previous fields.
-spec message_delta(#{binary() => term()}, map()) -> map().
message_delta(Previous, Delta) ->
    Defaults = maps:from_list([
        {Key, null}
     || Key <- [
            <<"content">>,
            <<"refusal">>,
            <<"annotations">>,
            <<"audio">>,
            <<"function_call">>,
            <<"tool_calls">>
        ]
    ]),
    Base0 = maps:merge(Defaults, maps:remove(<<"parsed">>, Previous)),
    Before = empty(maps:get(<<"tool_calls">>, Previous, null)),
    Base =
        case maps:get(<<"tool_calls">>, Base0) of
            null ->
                Base0;
            Calls ->
                Base0#{
                    <<"tool_calls">> := [
                        case Tool of
                            #{<<"type">> := <<"function">>, <<"function">> := Function} ->
                                Tool#{
                                    <<"function">> := maps:remove(<<"parsed_arguments">>, Function)
                                };
                            _ ->
                                Tool
                        end
                     || Tool <- Calls
                    ]
                }
        end,
    New = delta(Base, Delta),
    After = lists:foldl(
        fun({Index, Tool}, Calls) ->
            case Tool of
                #{<<"type">> := <<"function">>, <<"function">> := Function} ->
                    NewT = lists:nth(Index + 1, Calls),
                    NewF = maps:get(<<"function">>, NewT),
                    replace_or_append(Calls, Index, NewT#{
                        <<"function">> :=
                            NewF#{
                                <<"parsed_arguments">> => maps:get(
                                    <<"parsed_arguments">>, Function, null
                                )
                            }
                    });
                _ ->
                    Calls
            end
        end,
        empty(maps:get(<<"tool_calls">>, New, null)),
        lists:zip(lists:seq(0, length(Before) - 1), Before)
    ),
    case maps:get(<<"tool_calls">>, New, null) of
        null -> New;
        _ -> New#{<<"tool_calls">> := After}
    end.

%% Parse incomplete tool arguments when the tool supports it.
-spec partial_tool(map(), state()) -> map().
partial_tool(#{<<"type">> := <<"function">>, <<"function">> := Function} = ToolCall, State) ->
    Tool = find_tool(maps:get(<<"name">>, Function, undefined), State),
    Args = maps:get(<<"arguments">>, Function, <<>>),
    case
        Tool =/= undefined andalso
            truthy(maps:get(<<"strict">>, maps:get(<<"function">>, Tool), false)) andalso
            truthy(Args)
    of
        true ->
            ToolCall#{<<"function">> := Function#{<<"parsed_arguments">> => parsed(Args, partial)}};
        false ->
            ToolCall
    end;
partial_tool(Tool, _) ->
    Tool.

%% Decode partial or final JSON according to the current phase.
-spec parsed(binary(), final | partial) -> openai_partial_json:value().
parsed(Bytes, Mode) ->
    Result =
        case Mode of
            partial -> openai_partial_json:decode_prefix(Bytes);
            final -> openai_partial_json:decode(Bytes)
        end,
    case Result of
        {ok, Value} -> Value;
        _ -> throw(invalid_response)
    end.

%% Append token probabilities without discarding earlier chunks.
-spec merge_logprobs(null | map(), null | map()) -> null | map().
merge_logprobs(null, Delta) ->
    #{
        <<"content">> => maps:get(<<"content">>, Delta, null),
        <<"refusal">> => maps:get(<<"refusal">>, Delta, null)
    };
merge_logprobs(Acc, Delta) ->
    lists:foldl(
        fun(Key, Merged) ->
            case maps:get(Key, Delta, null) of
                Logprobs when is_list(Logprobs), Logprobs =/= [] ->
                    Merged#{
                        Key =>
                            case maps:get(Key, Merged, null) of
                                null -> Logprobs;
                                Old -> Old ++ Logprobs
                            end
                    };
                _ ->
                    Merged
            end
        end,
        Acc,
        [<<"content">>, <<"refusal">>]
    ).

%% Build the ordered event plan for one choice.
-spec build_choice(map(), {[atom() | tuple()], state()}) -> {[atom() | tuple()], state()}.
build_choice(ChunkChoice, {Plan, State}) ->
    ChoiceIndex = maps:get(<<"index">>, ChunkChoice),
    Choice = choice(State, ChoiceIndex),
    Message = maps:get(<<"message">>, Choice),
    Delta = maps:get(<<"delta">>, ChunkChoice),
    ContentPlan =
        Plan ++
            optional_delta(
                #{event_kind => content_delta, field => <<"content">>}, Delta, Message, ChoiceIndex
            ) ++
            optional_delta(
                #{event_kind => refusal_delta, field => <<"refusal">>}, Delta, Message, ChoiceIndex
            ),
    ArgumentsPlan =
        ContentPlan ++
            [
                {arguments_delta, ChoiceIndex, maps:get(<<"index">>, Tool),
                    maps:get(
                        <<"parsed_arguments">>,
                        maps:get(
                            <<"function">>, tool(State, ChoiceIndex, maps:get(<<"index">>, Tool))
                        ),
                        null
                    ),
                    maps:get(<<"arguments">>, maps:get(<<"function">>, Tool), <<>>)}
             || Tool <- empty(maps:get(<<"tool_calls">>, Delta, null)),
                maps:get(<<"type">>, tool(State, ChoiceIndex, maps:get(<<"index">>, Tool))) =:=
                    <<"function">>
            ],
    Logprobs = maps:get(<<"logprobs">>, ChunkChoice, null),
    DeltaPlan =
        ArgumentsPlan ++
            case Logprobs of
                null ->
                    [];
                _ ->
                    [
                        {logprobs_delta, ChoiceIndex, Key, maps:get(Key, Logprobs)}
                     || Key <- [<<"content">>, <<"refusal">>], truthy(maps:get(Key, Logprobs, null))
                    ]
            end,
    {NextPlan, NextState} =
        case truthy(maps:get(<<"finish_reason">>, Choice, null)) of
            true ->
                {ContentDonePlan, PlanState} = content_done(ChoiceIndex, State),
                {TP, TS} = tool_done(
                    ChoiceIndex, maps:get(current, flags(State, ChoiceIndex), undefined), PlanState
                ),
                {DeltaPlan ++ ContentDonePlan ++ TP, TS};
            false ->
                {DeltaPlan, State}
        end,
    lists:foldl(
        fun(Tool, {ContentDonePlan, PlanState}) ->
            Index = maps:get(<<"index">>, Tool),
            Current = maps:get(current, flags(PlanState, ChoiceIndex), undefined),
            {Added, UpdatedState} =
                case Current =/= Index of
                    true ->
                        {CP, CS} = content_done(ChoiceIndex, PlanState),
                        {ToolPlan, ToolState} = tool_done(ChoiceIndex, Current, CS),
                        {CP ++ ToolPlan, ToolState};
                    false ->
                        {[], PlanState}
                end,
            {
                ContentDonePlan ++ Added,
                put_flags(UpdatedState, ChoiceIndex, (flags(UpdatedState, ChoiceIndex))#{
                    current => Index
                })
            }
        end,
        {NextPlan, NextState},
        empty(maps:get(<<"tool_calls">>, Delta, null))
    ).

%% Emit a delta event only when the corresponding field is present.
-spec optional_delta(delta_projection(), map(), map(), non_neg_integer()) -> [tuple()].
optional_delta(#{event_kind := Type, field := Key}, Delta, Message, ChoiceIndex) ->
    case maps:get(Key, Delta, null) =/= null andalso maps:get(Key, Message, null) =/= null of
        true -> [{Type, ChoiceIndex, maps:get(Key, Delta), maps:get(<<"parsed">>, Message, null)}];
        false -> []
    end.

%% Finish content once for the selected choice.
-spec content_done(non_neg_integer(), state()) -> {[tuple()], state()}.
content_done(ChoiceIndex, State) ->
    lists:foldl(
        fun({Flag, Key}, {Plan, StreamState}) ->
            Message = maps:get(<<"message">>, choice(StreamState, ChoiceIndex)),
            LP = maps:get(<<"logprobs">>, choice(StreamState, ChoiceIndex), null),
            Value =
                case Flag of
                    content -> maps:get(Key, Message, null);
                    refusal -> maps:get(Key, Message, null);
                    _ when is_map(LP) -> maps:get(Key, LP, null);
                    _ -> null
                end,
            Enabled =
                case Flag of
                    content -> truthy(Value);
                    _ -> Value =/= null
                end,
            case Enabled andalso not maps:get(Flag, flags(StreamState, ChoiceIndex), false) of
                true ->
                    New =
                        case Flag of
                            content ->
                                put_message(StreamState, ChoiceIndex, Message#{
                                    <<"parsed">> => parse_content(Message, StreamState)
                                });
                            _ ->
                                StreamState
                        end,
                    {
                        [{done, ChoiceIndex, Flag} | Plan],
                        put_flags(New, ChoiceIndex, (flags(New, ChoiceIndex))#{Flag => true})
                    };
                false ->
                    {Plan, StreamState}
            end
        end,
        {[], State},
        lists:reverse([
            {content, <<"content">>},
            {refusal, <<"refusal">>},
            {logprobs_content, <<"content">>},
            {logprobs_refusal, <<"refusal">>}
        ])
    ).

%% Finish arguments for a tool call and update completion flags.
-spec tool_done(non_neg_integer(), non_neg_integer() | undefined, state()) -> {[tuple()], state()}.
tool_done(_, undefined, State) ->
    {[], State};
tool_done(ChoiceIndex, Index, State) ->
    Done = maps:get(tools, flags(State, ChoiceIndex), []),
    case lists:member(Index, Done) of
        true ->
            {[], State};
        false ->
            StreamState = put_flags(State, ChoiceIndex, (flags(State, ChoiceIndex))#{
                tools => [Index | Done]
            }),
            case tool(StreamState, ChoiceIndex, Index) of
                #{<<"type">> := <<"function">>, <<"function">> := Function} = Tool ->
                    NewF = Function#{<<"parsed_arguments">> => parse_tool(Function, StreamState)},
                    {
                        [{arguments_done, ChoiceIndex, Index}],
                        put_tool(StreamState, ChoiceIndex, Index, Tool#{<<"function">> := NewF})
                    };
                _ ->
                    {[], StreamState}
            end
    end.

%% Read completion flags for the requested choice.
-spec flags(state(), non_neg_integer()) -> map().
flags(State, ChoiceIndex) ->
    maps:get(ChoiceIndex, maps:get(choices, State), #{}).

%% Store per-choice completion flags for later chunks.
-spec put_flags(state(), non_neg_integer(), map()) -> state().
put_flags(State, ChoiceIndex, Flags) ->
    State#{choices := (maps:get(choices, State))#{ChoiceIndex => Flags}}.

%% Select the accumulated choice by index.
-spec choice(state(), non_neg_integer()) -> map().
choice(#{snapshot := #{<<"choices">> := Choices}}, ChoiceIndex) ->
    true = is_integer(ChoiceIndex) andalso ChoiceIndex >= 0,
    lists:nth(ChoiceIndex + 1, Choices).

%% Select a tool call within an accumulated choice.
-spec tool(state(), non_neg_integer(), non_neg_integer()) -> map().
tool(State, ChoiceIndex, Index) ->
    true = is_integer(Index) andalso Index >= 0,
    lists:nth(
        Index + 1, maps:get(<<"tool_calls">>, maps:get(<<"message">>, choice(State, ChoiceIndex)))
    ).

%% Replace a choice's message in the snapshot.
-spec put_message(state(), non_neg_integer(), map()) -> state().
put_message(#{snapshot := Snap} = State, ChoiceIndex, Message) ->
    State#{
        snapshot := Snap#{
            <<"choices">> := replace_or_append(
                maps:get(<<"choices">>, Snap),
                ChoiceIndex,
                (choice(State, ChoiceIndex))#{<<"message">> := Message}
            )
        }
    }.

%% Replace one tool call in a choice's message.
-spec put_tool(state(), non_neg_integer(), non_neg_integer(), map()) -> state().
put_tool(State, ChoiceIndex, Index, Tool) ->
    Message = maps:get(<<"message">>, choice(State, ChoiceIndex)),
    put_message(State, ChoiceIndex, Message#{
        <<"tool_calls">> := replace_or_append(maps:get(<<"tool_calls">>, Message), Index, Tool)
    }).

%% Append at the next index or replace an existing element.
-spec replace_or_append([Value], non_neg_integer(), Value) -> [Value].
replace_or_append(List, Index, Value) ->
    {Before, After} = lists:split(erlang:min(Index, length(List)), List),
    Before ++ [Value] ++
        case After of
            [] -> [];
            [_ | Rest] -> Rest
        end.

%% Materialize a planned event against the current snapshot.
-spec render(atom() | tuple(), state()) -> map().
render(chunk, State) ->
    #{
        <<"type">> => <<"chunk">>,
        <<"chunk">> => maps:get(chunk, State),
        <<"snapshot">> => maps:get(snapshot, State)
    };
render({content_delta, ChoiceIndex, Delta, Parsed}, State) ->
    #{
        <<"type">> => <<"content.delta">>,
        <<"delta">> => Delta,
        <<"snapshot">> => maps:get(
            <<"content">>, maps:get(<<"message">>, choice(State, ChoiceIndex))
        ),
        <<"parsed">> => Parsed
    };
render({refusal_delta, ChoiceIndex, Delta, _}, State) ->
    #{
        <<"type">> => <<"refusal.delta">>,
        <<"delta">> => Delta,
        <<"snapshot">> => maps:get(
            <<"refusal">>, maps:get(<<"message">>, choice(State, ChoiceIndex))
        )
    };
render({arguments_delta, ChoiceIndex, Index, Parsed, Delta}, State) ->
    Function = maps:get(<<"function">>, tool(State, ChoiceIndex, Index)),
    #{
        <<"type">> => <<"tool_calls.function.arguments.delta">>,
        <<"index">> => Index,
        <<"name">> => maps:get(<<"name">>, Function),
        <<"arguments">> => maps:get(<<"arguments">>, Function),
        <<"parsed_arguments">> => Parsed,
        <<"arguments_delta">> => Delta
    };
render({arguments_done, ChoiceIndex, Index}, State) ->
    Function = maps:get(<<"function">>, tool(State, ChoiceIndex, Index)),
    #{
        <<"type">> => <<"tool_calls.function.arguments.done">>,
        <<"index">> => Index,
        <<"name">> => maps:get(<<"name">>, Function),
        <<"arguments">> => maps:get(<<"arguments">>, Function),
        <<"parsed_arguments">> => maps:get(<<"parsed_arguments">>, Function, null)
    };
render({logprobs_delta, ChoiceIndex, Key, Value}, State) ->
    #{
        <<"type">> => <<"logprobs.", Key/binary, ".delta">>,
        Key => Value,
        <<"snapshot">> => maps:get(Key, maps:get(<<"logprobs">>, choice(State, ChoiceIndex)))
    };
render({done, ChoiceIndex, content}, State) ->
    Message = maps:get(<<"message">>, choice(State, ChoiceIndex)),
    #{
        <<"type">> => <<"content.done">>,
        <<"content">> => maps:get(<<"content">>, Message),
        <<"parsed">> => maps:get(<<"parsed">>, Message, null)
    };
render({done, ChoiceIndex, refusal}, State) ->
    #{
        <<"type">> => <<"refusal.done">>,
        <<"refusal">> => maps:get(
            <<"refusal">>, maps:get(<<"message">>, choice(State, ChoiceIndex))
        )
    };
render({done, ChoiceIndex, Flag}, State) ->
    Key =
        case Flag of
            logprobs_content -> <<"content">>;
            logprobs_refusal -> <<"refusal">>
        end,
    #{
        <<"type">> => <<"logprobs.", Key/binary, ".done">>,
        Key => maps:get(Key, maps:get(<<"logprobs">>, choice(State, ChoiceIndex)))
    }.

%% Project the accumulated chat result after all chunks have arrived.
-spec final(state()) -> map().
final(#{snapshot := undefined}) ->
    throw(invalid_response);
final(#{snapshot := Snap} = State) ->
    Snap#{
        <<"choices">> := [
            begin
                finish_error(maps:get(<<"finish_reason">>, Choice, null), true, Snap),
                Message = maps:get(<<"message">>, Choice),
                Tools = [
                    case maps:get(<<"type">>, Tool) of
                        <<"function">> ->
                            Tool#{
                                <<"function">> := (maps:get(<<"function">>, Tool))#{
                                    <<"parsed_arguments">> => parse_tool(
                                        maps:get(<<"function">>, Tool), State
                                    )
                                }
                            };
                        _ ->
                            Tool
                    end
                 || Tool <- empty(maps:get(<<"tool_calls">>, Message, null)),
                    maps:get(<<"type">>, Tool) =/= <<"custom">>
                ],
                Choice#{
                    <<"message">> := Message#{
                        <<"parsed">> => parse_content(Message, State),
                        <<"tool_calls">> =>
                            case Tools of
                                [] -> null;
                                Value -> Value
                            end
                    }
                }
            end
         || Choice <- maps:get(<<"choices">>, Snap)
        ]
    }.

%% Select the empty representation for an absent field.
-spec empty(openai_partial_json:value()) -> openai_partial_json:value().
empty(null) ->
    [];
empty(List) ->
    List.

%% Parse final message content with the selected format.
-spec parse_content(map(), state()) -> openai_partial_json:value().
parse_content(Message, #{format := {typed, #{parse := Parser}}}) ->
    Content = maps:get(<<"content">>, Message, null),
    case truthy(Content) andalso not truthy(maps:get(<<"refusal">>, Message, null)) of
        true -> validate(Parser, Content);
        false -> null
    end;
parse_content(_, _) ->
    null.

%% Parse completed arguments using the registered function.
-spec parse_tool(map(), state()) -> openai_partial_json:value().
parse_tool(Function, State) ->
    case find_tool(maps:get(<<"name">>, Function), State) of
        undefined ->
            null;
        #{parse := Parser} ->
            validate(Parser, maps:get(<<"arguments">>, Function));
        #{<<"function">> := Definition} ->
            case truthy(maps:get(<<"strict">>, Definition, false)) of
                true -> parsed(maps:get(<<"arguments">>, Function), final);
                false -> null
            end
    end.

%% Invoke the application parser and check its return value.
-spec validate(fun((binary()) -> term()), binary()) -> openai_partial_json:value().
validate(Parser, Bytes) ->
    try Parser(Bytes) of
        {ok, Value} ->
            true = json_value(Value),
            Value;
        _ ->
            throw(validator_failed)
    catch
        _:_ -> throw(validator_failed)
    end.

%% Find a tool declaration by function name.
-spec find_tool(binary(), state()) -> undefined | map().
find_tool(Name, State) ->
    case
        [
            Tool
         || Tool <- maps:get(tools, State),
            maps:get(<<"type">>, Tool, undefined) =:= <<"function">>,
            maps:get(<<"name">>, maps:get(<<"function">>, Tool, #{}), undefined) =:= Name
        ]
    of
        [Tool | _] -> Tool;
        [] -> undefined
    end.

%% Determine whether the stream produces enriched chat events.
-spec rich(state()) -> boolean().
rich(#{format := {typed, _}}) ->
    true;
rich(_) ->
    false.

%% Check whether the stream configuration enables structured parsing.
-spec parseable(state()) -> boolean().
parseable(State) ->
    rich(State) orelse
        lists:any(
            fun(Tool) ->
                maps:get(<<"type">>, Tool, undefined) =:= <<"function">> andalso
                    truthy(maps:get(<<"strict">>, maps:get(<<"function">>, Tool, #{}), false))
            end,
            maps:get(tools, State)
        ).

%% Reject terminal reasons incompatible with the selected parser.
-spec finish_error(binary() | null, boolean(), map()) -> ok.
finish_error(<<"length">>, true, Snap) ->
    throw({length_finish_reason, Snap});
finish_error(<<"content_filter">>, true, Snap) ->
    throw({content_filter_finish_reason, Snap});
finish_error(_, _, _) ->
    ok.

%% Check the supported JSON representations of parsed values.
-spec json_value(openai_partial_json:value()) -> boolean().
json_value(Value) when is_binary(Value) ->
    unicode:characters_to_binary(Value, utf8, utf8) =:= Value;
json_value(Value) when is_map(Value) ->
    lists:all(
        fun({Key, Element}) ->
            is_binary(Key) andalso json_value(Key) andalso json_value(Element)
        end,
        maps:to_list(Value)
    );
json_value(Value) when is_list(Value) ->
    lists:all(fun json_value/1, Value);
json_value(Value) when is_number(Value); Value =:= null; Value =:= true; Value =:= false ->
    true;
json_value(_) ->
    false.

%% Interpret an optional tool or format flag.
-spec truthy(openai_partial_json:value()) -> boolean().
truthy(Value) when
    Value =:= null;
    Value =:= false;
    Value =:= undefined;
    Value =:= omit;
    Value == 0;
    Value =:= <<>>;
    Value =:= []
->
    false;
truthy(Value) when is_map(Value), map_size(Value) =:= 0 ->
    false;
truthy(_) ->
    true.

%% Merge an object delta with its existing fields.
-spec delta(map(), map()) -> map().
delta(Acc, Delta) when is_map(Acc), is_map(Delta) ->
    maps:fold(
        fun(Key, Value, Merged) ->
            case maps:get(Key, Merged, null) of
                null -> Merged#{Key => initial_delta(Value)};
                _ when Key =:= <<"index">>; Key =:= <<"type">> -> Merged#{Key => Value};
                Old -> Merged#{Key => delta_value(Old, Value)}
            end
        end,
        Acc,
        Delta
    ).

%% Choose the initial accumulator for a delta value.
-spec initial_delta(openai_partial_json:value()) -> openai_partial_json:value().
initial_delta(Value) when is_list(Value) ->
    case
        lists:any(
            fun(Element) ->
                is_map(Element) andalso maps:is_key(<<"index">>, Element)
            end,
            Value
        )
    of
        true -> delta_value([], Value);
        false -> Value
    end;
initial_delta(Value) ->
    Value.

%% Combine a nested delta with its previous value.
-spec delta_value(openai_partial_json:value(), openai_partial_json:value()) ->
    openai_partial_json:value().
delta_value(Previous, Incoming) when is_binary(Previous), is_binary(Incoming) ->
    <<Previous/binary, Incoming/binary>>;
delta_value(Previous, Incoming) when is_number(Previous), is_number(Incoming) ->
    Previous + Incoming;
delta_value(Previous, Incoming) when is_map(Previous), is_map(Incoming) ->
    delta(Previous, Incoming);
delta_value(Previous, Incoming) when is_list(Previous), is_list(Incoming) ->
    Indexed = lists:any(
        fun(Element) ->
            is_map(Element) andalso maps:is_key(<<"index">>, Element)
        end,
        Incoming
    ),
    case
        lists:all(
            fun(Element) ->
                is_binary(Element) orelse is_number(Element)
            end,
            Previous
        ) andalso (Previous =/= [] orelse not Indexed)
    of
        true ->
            Previous ++ Incoming;
        false ->
            lists:foldl(
                fun(Entry, List) ->
                    Index = maps:get(<<"index">>, Entry),
                    true = is_integer(Index) andalso Index >= 0,
                    Value =
                        case Index < length(List) of
                            true -> delta(lists:nth(Index + 1, List), Entry);
                            false -> Entry
                        end,
                    replace_or_append(List, Index, Value)
                end,
                Previous,
                Incoming
            )
    end;
delta_value(Previous, _) ->
    Previous.

%% Enforce the configured retained chat snapshot budget.
-spec check_snapshot(state()) -> ok.
check_snapshot(#{snapshot := Snap, limits := Limits}) ->
    case maps:get(snapshot_bytes, Limits, null) of
        null ->
            ok;
        Limit ->
            {ok, Value} = openai_response:construct(Snap, parsed_chat_completion),
            Encoded = openai_response:to_json(Value, #{indent => compact}),
            case is_binary(Encoded) andalso byte_size(Encoded) =< Limit of
                true -> ok;
                false -> throw(stream_limit_exceeded)
            end
    end.

%% Translate a parsing failure to a safe stream error.
-spec safe(fun(() -> Value)) -> Value | {error, openai:error()} when
    Value :: {ok, map()} | {ok, state(), [map()]} | {error, openai:error()}.
safe(Callback) ->
    try
        Callback()
    catch
        throw:{Kind, Snap} when
            Kind =:= length_finish_reason; Kind =:= content_filter_finish_reason
        ->
            {error, Error} = failure(Kind),
            case openai_response:construct(Snap, parsed_chat_completion) of
                {ok, Completion} -> {error, Error#{completion => Completion}};
                _ -> {error, Error}
            end;
        throw:Kind when
            Kind =:= validator_failed;
            Kind =:= length_finish_reason;
            Kind =:= content_filter_finish_reason;
            Kind =:= stream_limit_exceeded
        ->
            failure(Kind);
        _:_ ->
            failure(invalid_response)
    end.

%% Construct a chat failure without exposing payload data.
-spec failure(
    content_filter_finish_reason
    | invalid_argument
    | invalid_response
    | length_finish_reason
    | stream_limit_exceeded
    | unsupported_option
    | validator_failed
) ->
    {error, #{
        kind :=
            content_filter_finish_reason
            | invalid_argument
            | invalid_response
            | length_finish_reason
            | stream_limit_exceeded
            | unsupported_option
            | validator_failed,
        message := <<_:224>>
    }}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Chat stream operation failed">>}}.
