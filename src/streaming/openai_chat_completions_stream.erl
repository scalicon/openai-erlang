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
                V when V =:= undefined; V =:= omit -> [];
                V -> V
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
                _ -> Wire1#{tools => [wire_tool(T) || T <- Tools]}
            end,
        case
            openai_chat_completions:create(Client, Wire#{stream => true}, Options#{
                response_mode => chat_completion
            })
        of
            {ok, Stream} ->
                S = State#{limits := maps:get(stream_limits, Options, #{})},
                case openai_stream:state(Stream, S) of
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
wire_tool(#{parse := F, <<"type">> := <<"function">>, <<"function">> := Fun} = T) when
    is_function(F, 1)
->
    true = not maps:is_key(<<"parse">>, T),
    true = maps:get(<<"strict">>, Fun, false) =:= true,
    maps:remove(parse, T);
wire_tool(T) when is_map(T) ->
    true = not maps:is_key(parse, T),
    T;
wire_tool(_) ->
    error(invalid_argument).

-doc "Create immutable Chat accumulation state; does not open HTTP or call a validator.".
-spec new(response_format(), [map()]) -> {ok, state()} | {error, openai:error()}.
new(Format, Tools) ->
    safe(fun() ->
        case Format of
            undefined ->
                ok;
            M when is_map(M) -> ok;
            {typed, #{name := N, schema := S, parse := F} = D} when
                is_binary(N), is_map(S), is_function(F, 1), map_size(D) =:= 3
            ->
                ok;
            _ ->
                error(invalid_argument)
        end,
        true = is_list(Tools),
        _ = [wire_tool(T) || T <- Tools],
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
        {ok, #{kind := chat, pending := [Intent | Rest]} = S} ->
            case
                safe(fun() ->
                    {ok, render(Intent, S)}
                end)
            of
                {ok, Event} ->
                    case openai_stream:state(Stream, S#{pending := Rest}) of
                        ok -> {ok, Event};
                        Error -> fail(Stream, Error)
                    end;
                Error ->
                    fail(Stream, Error)
            end;
        {ok, #{kind := chat} = S} ->
            read_chunk(Stream, S);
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
                {ok, S} ->
                    case openai_stream:state(Stream, S) of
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
        {ok, S} -> current_completion_snapshot(S);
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
        {ok, New, [render(I, New#{chunk := Chunk}) || I <- Plan]}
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
            I = maps:get(<<"index">>, Choice),
            true = is_integer(I) andalso I >= 0,
            C =
                case I < length(Choices) of
                    true ->
                        Previous = lists:nth(I + 1, Choices),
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
            C1 =
                case maps:get(<<"finish_reason">>, Choice, null) of
                    null ->
                        C;
                    Reason ->
                        WithFinish = C#{<<"finish_reason">> => Reason},
                        finish_error(Reason, parseable(State), Snap#{
                            <<"choices">> := replace_or_append(Choices, I, WithFinish)
                        }),
                        WithFinish
                end,
            M = partial_message(maps:get(<<"message">>, C1), maps:get(<<"delta">>, Choice), State),
            C2 = C1#{<<"message">> := M},
            C3 =
                case maps:get(<<"logprobs">>, Choice, null) of
                    null ->
                        C2;
                    L ->
                        C2#{<<"logprobs">> => merge_logprobs(maps:get(<<"logprobs">>, C2, null), L)}
                end,
            replace_or_append(Choices, I, C3)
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
                V -> New#{<<"moderation">> => V}
            end
    }.

%% Update the partially parsed message for one choice.
-spec partial_message(map(), map(), state()) -> map().
partial_message(Message, Delta, State) ->
    Content = maps:get(<<"content">>, Message, null),
    M =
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
            M;
        Deltas ->
            Calls = lists:foldl(
                fun(ToolDelta, Acc) ->
                    Index = maps:get(<<"index">>, ToolDelta),
                    Tool = lists:nth(Index + 1, Acc),
                    replace_or_append(Acc, Index, partial_tool(Tool, State))
                end,
                empty(maps:get(<<"tool_calls">>, M, null)),
                Deltas
            ),
            M#{<<"tool_calls">> := Calls}
    end.

%% Apply the message delta while preserving previous fields.
-spec message_delta(#{binary() => term()}, map()) -> map().
message_delta(Previous, Delta) ->
    Defaults = maps:from_list([
        {K, null}
     || K <- [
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
                        case T of
                            #{<<"type">> := <<"function">>, <<"function">> := F} ->
                                T#{<<"function">> := maps:remove(<<"parsed_arguments">>, F)};
                            _ ->
                                T
                        end
                     || T <- Calls
                    ]
                }
        end,
    New = delta(Base, Delta),
    After = lists:foldl(
        fun({Index, T}, Calls) ->
            case T of
                #{<<"type">> := <<"function">>, <<"function">> := F} ->
                    NewT = lists:nth(Index + 1, Calls),
                    NewF = maps:get(<<"function">>, NewT),
                    replace_or_append(Calls, Index, NewT#{
                        <<"function">> :=
                            NewF#{
                                <<"parsed_arguments">> => maps:get(<<"parsed_arguments">>, F, null)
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
partial_tool(#{<<"type">> := <<"function">>, <<"function">> := F} = T, State) ->
    Tool = find_tool(maps:get(<<"name">>, F, undefined), State),
    Args = maps:get(<<"arguments">>, F, <<>>),
    case
        Tool =/= undefined andalso
            truthy(maps:get(<<"strict">>, maps:get(<<"function">>, Tool), false)) andalso
            truthy(Args)
    of
        true -> T#{<<"function">> := F#{<<"parsed_arguments">> => parsed(Args, partial)}};
        false -> T
    end;
partial_tool(T, _) ->
    T.

%% Decode partial or final JSON according to the current phase.
-spec parsed(binary(), final | partial) -> openai_partial_json:value().
parsed(Bytes, Mode) ->
    Result =
        case Mode of
            partial -> openai_partial_json:decode_prefix(Bytes);
            final -> openai_partial_json:decode(Bytes)
        end,
    case Result of
        {ok, V} -> V;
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
        fun(K, A) ->
            case maps:get(K, Delta, null) of
                L when is_list(L), L =/= [] ->
                    A#{
                        K =>
                            case maps:get(K, A, null) of
                                null -> L;
                                Old -> Old ++ L
                            end
                    };
                _ ->
                    A
            end
        end,
        Acc,
        [<<"content">>, <<"refusal">>]
    ).

%% Build the ordered event plan for one choice.
-spec build_choice(map(), {[atom() | tuple()], state()}) -> {[atom() | tuple()], state()}.
build_choice(ChunkChoice, {Plan, State}) ->
    I = maps:get(<<"index">>, ChunkChoice),
    Choice = choice(State, I),
    M = maps:get(<<"message">>, Choice),
    D = maps:get(<<"delta">>, ChunkChoice),
    P1 =
        Plan ++ optional_delta(#{event_kind => content_delta, field => <<"content">>}, D, M, I) ++
            optional_delta(#{event_kind => refusal_delta, field => <<"refusal">>}, D, M, I),
    P2 =
        P1 ++
            [
                {arguments_delta, I, maps:get(<<"index">>, T),
                    maps:get(
                        <<"parsed_arguments">>,
                        maps:get(<<"function">>, tool(State, I, maps:get(<<"index">>, T))),
                        null
                    ),
                    maps:get(<<"arguments">>, maps:get(<<"function">>, T), <<>>)}
             || T <- empty(maps:get(<<"tool_calls">>, D, null)),
                maps:get(<<"type">>, tool(State, I, maps:get(<<"index">>, T))) =:= <<"function">>
            ],
    L = maps:get(<<"logprobs">>, ChunkChoice, null),
    P3 =
        P2 ++
            case L of
                null ->
                    [];
                _ ->
                    [
                        {logprobs_delta, I, K, maps:get(K, L)}
                     || K <- [<<"content">>, <<"refusal">>], truthy(maps:get(K, L, null))
                    ]
            end,
    {P4, S1} =
        case truthy(maps:get(<<"finish_reason">>, Choice, null)) of
            true ->
                {P, S} = content_done(I, State),
                {TP, TS} = tool_done(I, maps:get(current, flags(State, I), undefined), S),
                {P3 ++ P ++ TP, TS};
            false ->
                {P3, State}
        end,
    lists:foldl(
        fun(T, {P, S}) ->
            Index = maps:get(<<"index">>, T),
            Current = maps:get(current, flags(S, I), undefined),
            {Added, S2} =
                case Current =/= Index of
                    true ->
                        {CP, CS} = content_done(I, S),
                        {ToolPlan, ToolState} = tool_done(I, Current, CS),
                        {CP ++ ToolPlan, ToolState};
                    false ->
                        {[], S}
                end,
            {P ++ Added, put_flags(S2, I, (flags(S2, I))#{current => Index})}
        end,
        {P4, S1},
        empty(maps:get(<<"tool_calls">>, D, null))
    ).

%% Emit a delta event only when the corresponding field is present.
-spec optional_delta(delta_projection(), map(), map(), non_neg_integer()) -> [tuple()].
optional_delta(#{event_kind := Type, field := Key}, D, M, I) ->
    case maps:get(Key, D, null) =/= null andalso maps:get(Key, M, null) =/= null of
        true -> [{Type, I, maps:get(Key, D), maps:get(<<"parsed">>, M, null)}];
        false -> []
    end.

%% Finish content once for the selected choice.
-spec content_done(non_neg_integer(), state()) -> {[tuple()], state()}.
content_done(I, State) ->
    lists:foldl(
        fun({Flag, Key}, {Plan, S}) ->
            M = maps:get(<<"message">>, choice(S, I)),
            LP = maps:get(<<"logprobs">>, choice(S, I), null),
            Value =
                case Flag of
                    content -> maps:get(Key, M, null);
                    refusal -> maps:get(Key, M, null);
                    _ when is_map(LP) -> maps:get(Key, LP, null);
                    _ -> null
                end,
            Enabled =
                case Flag of
                    content -> truthy(Value);
                    _ -> Value =/= null
                end,
            case Enabled andalso not maps:get(Flag, flags(S, I), false) of
                true ->
                    New =
                        case Flag of
                            content -> put_message(S, I, M#{<<"parsed">> => parse_content(M, S)});
                            _ -> S
                        end,
                    {[{done, I, Flag} | Plan], put_flags(New, I, (flags(New, I))#{Flag => true})};
                false ->
                    {Plan, S}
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
tool_done(I, Index, State) ->
    Done = maps:get(tools, flags(State, I), []),
    case lists:member(Index, Done) of
        true ->
            {[], State};
        false ->
            S = put_flags(State, I, (flags(State, I))#{tools => [Index | Done]}),
            case tool(S, I, Index) of
                #{<<"type">> := <<"function">>, <<"function">> := F} = T ->
                    NewF = F#{<<"parsed_arguments">> => parse_tool(F, S)},
                    {
                        [{arguments_done, I, Index}],
                        put_tool(S, I, Index, T#{<<"function">> := NewF})
                    };
                _ ->
                    {[], S}
            end
    end.

%% Read completion flags for the requested choice.
-spec flags(state(), non_neg_integer()) -> map().
flags(State, I) ->
    maps:get(I, maps:get(choices, State), #{}).

%% Store per-choice completion flags for later chunks.
-spec put_flags(state(), non_neg_integer(), map()) -> state().
put_flags(State, I, Flags) ->
    State#{choices := (maps:get(choices, State))#{I => Flags}}.

%% Select the accumulated choice by index.
-spec choice(state(), non_neg_integer()) -> map().
choice(#{snapshot := #{<<"choices">> := Choices}}, I) ->
    true = is_integer(I) andalso I >= 0,
    lists:nth(I + 1, Choices).

%% Select a tool call within an accumulated choice.
-spec tool(state(), non_neg_integer(), non_neg_integer()) -> map().
tool(State, I, Index) ->
    true = is_integer(Index) andalso Index >= 0,
    lists:nth(Index + 1, maps:get(<<"tool_calls">>, maps:get(<<"message">>, choice(State, I)))).

%% Replace a choice's message in the snapshot.
-spec put_message(state(), non_neg_integer(), map()) -> state().
put_message(#{snapshot := Snap} = State, I, M) ->
    State#{
        snapshot := Snap#{
            <<"choices">> := replace_or_append(
                maps:get(<<"choices">>, Snap),
                I,
                (choice(State, I))#{<<"message">> := M}
            )
        }
    }.

%% Replace one tool call in a choice's message.
-spec put_tool(state(), non_neg_integer(), non_neg_integer(), map()) -> state().
put_tool(State, I, Index, T) ->
    M = maps:get(<<"message">>, choice(State, I)),
    put_message(State, I, M#{
        <<"tool_calls">> := replace_or_append(maps:get(<<"tool_calls">>, M), Index, T)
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
render({content_delta, I, D, Parsed}, State) ->
    #{
        <<"type">> => <<"content.delta">>,
        <<"delta">> => D,
        <<"snapshot">> => maps:get(<<"content">>, maps:get(<<"message">>, choice(State, I))),
        <<"parsed">> => Parsed
    };
render({refusal_delta, I, D, _}, State) ->
    #{
        <<"type">> => <<"refusal.delta">>,
        <<"delta">> => D,
        <<"snapshot">> => maps:get(<<"refusal">>, maps:get(<<"message">>, choice(State, I)))
    };
render({arguments_delta, I, Index, Parsed, Delta}, State) ->
    F = maps:get(<<"function">>, tool(State, I, Index)),
    #{
        <<"type">> => <<"tool_calls.function.arguments.delta">>,
        <<"index">> => Index,
        <<"name">> => maps:get(<<"name">>, F),
        <<"arguments">> => maps:get(<<"arguments">>, F),
        <<"parsed_arguments">> => Parsed,
        <<"arguments_delta">> => Delta
    };
render({arguments_done, I, Index}, State) ->
    F = maps:get(<<"function">>, tool(State, I, Index)),
    #{
        <<"type">> => <<"tool_calls.function.arguments.done">>,
        <<"index">> => Index,
        <<"name">> => maps:get(<<"name">>, F),
        <<"arguments">> => maps:get(<<"arguments">>, F),
        <<"parsed_arguments">> => maps:get(<<"parsed_arguments">>, F, null)
    };
render({logprobs_delta, I, Key, V}, State) ->
    #{
        <<"type">> => <<"logprobs.", Key/binary, ".delta">>,
        Key => V,
        <<"snapshot">> => maps:get(Key, maps:get(<<"logprobs">>, choice(State, I)))
    };
render({done, I, content}, State) ->
    M = maps:get(<<"message">>, choice(State, I)),
    #{
        <<"type">> => <<"content.done">>,
        <<"content">> => maps:get(<<"content">>, M),
        <<"parsed">> => maps:get(<<"parsed">>, M, null)
    };
render({done, I, refusal}, State) ->
    #{
        <<"type">> => <<"refusal.done">>,
        <<"refusal">> => maps:get(<<"refusal">>, maps:get(<<"message">>, choice(State, I)))
    };
render({done, I, Flag}, State) ->
    Key =
        case Flag of
            logprobs_content -> <<"content">>;
            logprobs_refusal -> <<"refusal">>
        end,
    #{
        <<"type">> => <<"logprobs.", Key/binary, ".done">>,
        Key => maps:get(Key, maps:get(<<"logprobs">>, choice(State, I)))
    }.

%% Project the accumulated chat result after all chunks have arrived.
-spec final(state()) -> map().
final(#{snapshot := undefined}) ->
    throw(invalid_response);
final(#{snapshot := Snap} = State) ->
    Snap#{
        <<"choices">> := [
            begin
                finish_error(maps:get(<<"finish_reason">>, C, null), true, Snap),
                M = maps:get(<<"message">>, C),
                Tools = [
                    case maps:get(<<"type">>, T) of
                        <<"function">> ->
                            T#{
                                <<"function">> := (maps:get(<<"function">>, T))#{
                                    <<"parsed_arguments">> => parse_tool(
                                        maps:get(<<"function">>, T), State
                                    )
                                }
                            };
                        _ ->
                            T
                    end
                 || T <- empty(maps:get(<<"tool_calls">>, M, null)),
                    maps:get(<<"type">>, T) =/= <<"custom">>
                ],
                C#{
                    <<"message">> := M#{
                        <<"parsed">> => parse_content(M, State),
                        <<"tool_calls">> =>
                            case Tools of
                                [] -> null;
                                V -> V
                            end
                    }
                }
            end
         || C <- maps:get(<<"choices">>, Snap)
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
parse_content(M, #{format := {typed, #{parse := F}}}) ->
    Content = maps:get(<<"content">>, M, null),
    case truthy(Content) andalso not truthy(maps:get(<<"refusal">>, M, null)) of
        true -> validate(F, Content);
        false -> null
    end;
parse_content(_, _) ->
    null.

%% Parse completed arguments using the registered function.
-spec parse_tool(map(), state()) -> openai_partial_json:value().
parse_tool(F, State) ->
    case find_tool(maps:get(<<"name">>, F), State) of
        undefined ->
            null;
        #{parse := Parser} ->
            validate(Parser, maps:get(<<"arguments">>, F));
        #{<<"function">> := Definition} ->
            case truthy(maps:get(<<"strict">>, Definition, false)) of
                true -> parsed(maps:get(<<"arguments">>, F), final);
                false -> null
            end
    end.

%% Invoke the application parser and check its return value.
-spec validate(fun((binary()) -> term()), binary()) -> openai_partial_json:value().
validate(F, Bytes) ->
    try F(Bytes) of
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
            T
         || T <- maps:get(tools, State),
            maps:get(<<"type">>, T, undefined) =:= <<"function">>,
            maps:get(<<"name">>, maps:get(<<"function">>, T, #{}), undefined) =:= Name
        ]
    of
        [T | _] -> T;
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
            fun(T) ->
                maps:get(<<"type">>, T, undefined) =:= <<"function">> andalso
                    truthy(maps:get(<<"strict">>, maps:get(<<"function">>, T, #{}), false))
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
json_value(V) when is_binary(V) ->
    unicode:characters_to_binary(V, utf8, utf8) =:= V;
json_value(V) when is_map(V) ->
    lists:all(
        fun({K, X}) ->
            is_binary(K) andalso json_value(K) andalso json_value(X)
        end,
        maps:to_list(V)
    );
json_value(V) when is_list(V) ->
    lists:all(fun json_value/1, V);
json_value(V) when is_number(V); V =:= null; V =:= true; V =:= false ->
    true;
json_value(_) ->
    false.

%% Interpret an optional tool or format flag.
-spec truthy(openai_partial_json:value()) -> boolean().
truthy(V) when V =:= null; V =:= false; V =:= undefined; V =:= omit; V == 0; V =:= <<>>; V =:= [] ->
    false;
truthy(V) when is_map(V), map_size(V) =:= 0 ->
    false;
truthy(_) ->
    true.

%% Merge an object delta with its existing fields.
-spec delta(map(), map()) -> map().
delta(Acc, Delta) when is_map(Acc), is_map(Delta) ->
    maps:fold(
        fun(K, V, A) ->
            case maps:get(K, A, null) of
                null -> A#{K => initial_delta(V)};
                _ when K =:= <<"index">>; K =:= <<"type">> -> A#{K => V};
                Old -> A#{K => delta_value(Old, V)}
            end
        end,
        Acc,
        Delta
    ).

%% Choose the initial accumulator for a delta value.
-spec initial_delta(openai_partial_json:value()) -> openai_partial_json:value().
initial_delta(V) when is_list(V) ->
    case
        lists:any(
            fun(X) ->
                is_map(X) andalso maps:is_key(<<"index">>, X)
            end,
            V
        )
    of
        true -> delta_value([], V);
        false -> V
    end;
initial_delta(V) ->
    V.

%% Combine a nested delta with its previous value.
-spec delta_value(openai_partial_json:value(), openai_partial_json:value()) ->
    openai_partial_json:value().
delta_value(A, B) when is_binary(A), is_binary(B) ->
    <<A/binary, B/binary>>;
delta_value(A, B) when is_number(A), is_number(B) ->
    A + B;
delta_value(A, B) when is_map(A), is_map(B) ->
    delta(A, B);
delta_value(A, B) when is_list(A), is_list(B) ->
    Indexed = lists:any(
        fun(X) ->
            is_map(X) andalso maps:is_key(<<"index">>, X)
        end,
        B
    ),
    case
        lists:all(
            fun(X) ->
                is_binary(X) orelse is_number(X)
            end,
            A
        ) andalso (A =/= [] orelse not Indexed)
    of
        true ->
            A ++ B;
        false ->
            lists:foldl(
                fun(Entry, List) ->
                    I = maps:get(<<"index">>, Entry),
                    true = is_integer(I) andalso I >= 0,
                    Value =
                        case I < length(List) of
                            true -> delta(lists:nth(I + 1, List), Entry);
                            false -> Entry
                        end,
                    replace_or_append(List, I, Value)
                end,
                A,
                B
            )
    end;
delta_value(A, _) ->
    A.

%% Enforce the configured retained chat snapshot budget.
-spec check_snapshot(state()) -> ok.
check_snapshot(#{snapshot := Snap, limits := Limits}) ->
    case maps:get(snapshot_bytes, Limits, null) of
        null ->
            ok;
        N ->
            {ok, Value} = openai_response:construct(Snap, parsed_chat_completion),
            Encoded = openai_response:to_json(Value, #{indent => compact}),
            case is_binary(Encoded) andalso byte_size(Encoded) =< N of
                true -> ok;
                false -> throw(stream_limit_exceeded)
            end
    end.

%% Translate a parsing failure to a safe stream error.
-spec safe(fun(() -> Value)) -> Value | {error, openai:error()} when
    Value :: {ok, map()} | {ok, state(), [map()]} | {error, openai:error()}.
safe(F) ->
    try
        F()
    catch
        throw:{Kind, Snap} when
            Kind =:= length_finish_reason; Kind =:= content_filter_finish_reason
        ->
            {error, E} = failure(Kind),
            case openai_response:construct(Snap, parsed_chat_completion) of
                {ok, Completion} -> {error, E#{completion => Completion}};
                _ -> {error, E}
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
