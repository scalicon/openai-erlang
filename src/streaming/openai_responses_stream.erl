%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_stream).

-moduledoc "Responses event accumulation and high-level pull helpers. Validators execute in the consumer, never the transport loop.".

-export([
    open/3,
    next/1,
    until_done/1,
    get_final_response/1,
    close/1,
    new/2,
    handle_event/2,
    accumulate_event/2
]).

-export_type([text_format/0, state/0]).

-doc "Output schema and parser for structured text in a Responses stream.".
-type text_format() :: #{
    name := binary(),
    schema := map(),
    parse := fun((binary()) -> {ok, openai_request:json_value()} | {error, term()})
}.
-doc "Response identity, ordered items and current event snapshot.".
-type state() :: #{
    kind := responses,
    snapshot := map() | undefined,
    outputs := map(),
    order := [non_neg_integer()],
    completed := map(),
    positions := map(),
    final := map() | undefined,
    api_data => map(),
    format := text_format() | undefined,
    tools := [map()],
    starting_after := integer() | null,
    limits := openai_sse:limits(),
    sse_event => binary() | undefined
}.

-doc "Open an event stream with the requested output format and tool parsers.".
-spec open(openai:client(), map(), map()) -> {ok, openai_stream:stream()} | {error, openai:error()}.
open(Client, Params, Options) when is_map(Params), is_map(Options) ->
    try
        case maps:get(response_mode, Options, responses) of
            responses -> ok;
            _ -> throw(unsupported_option)
        end,
        Format = maps:get(text_format, Params, undefined),
        validate_format(Format),
        Text = maps:get(text, Params, #{}),
        true = Format =:= undefined orelse not maps:is_key(<<"format">>, Text),
        Tools = maps:get(tools, Params, []),
        Extra =
            case maps:get(extra_body, Options, undefined) of
                Body when is_map(Body) -> Body;
                _ -> #{}
            end,
        Input = maps:get(<<"input">>, Extra, maps:get(input, Params, undefined)),
        ActiveTools = openai_parsing:effective_tools(Input, Extra, Tools),
        CleanTools = [wire_tool(T) || T <- Tools],
        Wire = maps:without([text_format, response_id, starting_after], Params),
        Wire1 =
            case maps:is_key(tools, Wire) of
                true -> Wire#{tools => CleanTools};
                false -> Wire
            end,
        Wire2 =
            case Format of
                undefined ->
                    Wire1;
                #{name := Name, schema := Schema} ->
                    Wire1#{
                        text => Text#{
                            <<"format">> => #{
                                <<"type">> => <<"json_schema">>,
                                <<"name">> => Name,
                                <<"schema">> => Schema,
                                <<"strict">> => true
                            }
                        }
                    }
            end,
        Cursor = maps:get(starting_after, Params, null),
        true = Cursor =:= null orelse is_integer(Cursor),
        Options1 = Options#{response_mode => responses},
        Result =
            case maps:find(response_id, Params) of
                error ->
                    true = maps:is_key(input, Params) andalso maps:is_key(model, Params),
                    true = Cursor =:= null,
                    {Payload, RequestOptions} = openai_parsing:wire_history(Wire2, Options1),
                    openai_responses:create(Client, Payload#{stream => true}, RequestOptions);
                {ok, ID} ->
                    true =
                        maps:without(
                            [
                                response_id,
                                starting_after,
                                text_format,
                                tools,
                                include,
                                include_obfuscation
                            ],
                            Params
                        ) =:= #{},
                    openai_responses:retrieve(
                        Client,
                        ID,
                        (maps:with([include, include_obfuscation], Params))#{stream => true},
                        Options1
                    )
            end,
        case Result of
            {ok, Stream} ->
                Limits =
                    case maps:get(stream_limits, Options, undefined) of
                        undefined -> #{};
                        L -> L
                    end,
                Parser =
                    case openai_parsing:last_format(Input) of
                        undefined ->
                            Format;
                        Replacement ->
                            case maps:get(<<"format">>, maps:get(text, Wire2, #{}), undefined) of
                                Replacement -> Format;
                                _ -> undefined
                            end
                    end,
                State = (new(Parser, ActiveTools))#{
                    starting_after := Cursor, limits := Limits
                },
                case openai_stream:state(Stream, State) of
                    ok ->
                        {ok, openai_stream:as_responses(Stream)};
                    Error ->
                        _ = close_opened(Stream),
                        Error
                end;
            Error ->
                Error
        end
    catch
        throw:unsupported_option -> failure(unsupported_option);
        _:_ -> failure(invalid_argument)
    end;
open(_, _, _) ->
    failure(invalid_argument).

%% Close an already acquired stream after setup failure.
-spec close_opened(openai_stream:stream()) -> ok | {error, openai:error()}.
close_opened(Value) ->
    case openai_response:close_stream_cursor(Value) of
        {error, #{kind := invalid_argument}} -> openai_stream:close(Value);
        Result -> Result
    end.

%% Reject unsupported format descriptors before sending a request.
-spec validate_format(text_format() | undefined) -> ok.
validate_format(undefined) ->
    ok;
validate_format(#{name := N, schema := S, parse := F} = Format) when
    is_binary(N), is_map(S), is_function(F, 1), map_size(Format) =:= 3
->
    ok;
validate_format(_) ->
    error(invalid_argument).

-doc "Drain the shared cursor, without replay or another request.".
-spec until_done(openai_stream:stream()) -> ok | {error, openai:error()}.
until_done(Stream) ->
    case openai_stream:next(Stream) of
        {ok, _} -> until_done(Stream);
        eos -> ok;
        Error -> Error
    end.

-doc "Drain and return a completed immutable Response. failed/incomplete/EOF do not fabricate completion.".
-spec get_final_response(openai_stream:stream()) ->
    {ok, openai_response:response()} | {error, openai:error()}.
get_final_response(Stream) ->
    case until_done(Stream) of
        ok ->
            case openai_stream:state(Stream) of
                {ok, #{final := Final} = State} when is_map(Final) ->
                    case openai_stream:metadata(Stream) of
                        #{status := _} = Meta ->
                            openai_response:from_stream(
                                Final, Meta, maps:get(api_data, State, Final)
                            );
                        Error ->
                            Error
                    end;
                {ok, _} ->
                    failure(response_not_completed);
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

-doc "Equivalent to `openai_stream:close(Stream)`.".
-spec close(openai_stream:stream()) -> ok | {error, openai:error()}.
close(Stream) ->
    openai_stream:close(Stream).

%% Initialize response tracking and retention limits.
-doc false.
-spec new(text_format() | undefined, [map()]) -> state().
new(Format, Tools) ->
    #{
        kind => responses,
        snapshot => undefined,
        outputs => #{},
        order => [],
        completed => #{},
        positions => #{},
        final => undefined,
        format => Format,
        tools => Tools,
        starting_after => null,
        limits => #{}
    }.

%% Pull and process events until a deliverable event or terminal result is available.
-doc false.
-spec next(openai_stream:stream()) -> openai_stream:result().
next(Stream) ->
    case openai_stream:raw_next(Stream) of
        {ok, Event} ->
            case openai_stream:state(Stream) of
                {ok, State} -> process_event(Stream, Event, State);
                Error -> processing_failed(Stream, Error)
            end;
        Other ->
            Other
    end.

%% Store the updated snapshot and select events after the requested sequence.
-spec process_event(openai_stream:stream(), map(), state()) -> openai_stream:result().
process_event(Stream, Event, State) ->
    case handle_event(Event, State) of
        {ok, Events, New} ->
            case openai_stream:state(Stream, New) of
                ok ->
                    case
                        [
                            E
                         || E <- Events,
                            maps:get(starting_after, New) =:= null orelse
                                maps:get(<<"sequence_number">>, E) > maps:get(starting_after, New)
                        ]
                    of
                        [Out] -> {ok, Out};
                        [] -> next(Stream)
                    end;
                Error ->
                    processing_failed(Stream, Error)
            end;
        Error ->
            processing_failed(Stream, Error)
    end.

%% Release stream resources when event processing fails.
-spec processing_failed(openai_stream:stream(), {error, openai:error()}) -> {error, openai:error()}.
processing_failed(Stream, Error) ->
    case openai_stream:fail(Stream, Error) of
        {error, #{kind := cleanup_timeout}} = Cleanup -> Cleanup;
        _ -> Error
    end.

%% Validate and apply an event to the current response snapshot.
-doc false.
-spec handle_event(map(), state()) -> {ok, [map()], state()} | {error, openai:error()}.
handle_event(#{<<"type">> := <<"keepalive">>, <<"sequence_number">> := N} = Event, State) when
    map_size(Event) =:= 2, is_integer(N), N >= 0
->
    case maps:get(sse_event, State, undefined) of
        undefined -> {ok, [], State};
        <<"keepalive">> -> {ok, [], State};
        _ -> handle_response_event(Event, State)
    end;
handle_event(Event, State) ->
    handle_response_event(Event, State).

%% Dispatch a recognized response event to its accumulator.
-spec handle_response_event(map(), state()) -> {ok, [map()], state()} | {error, openai:error()}.
handle_response_event(Event, State) ->
    try
        New = accumulate_event(Event, State),
        Out = enrich(Event, New),
        validate_sequence(Out, maps:get(starting_after, New)),
        check_retained(New),
        {ok,
            case Out of
                skip -> [];
                _ -> [Out]
            end, New}
    catch
        throw:validator_failed -> failure(validator_failed);
        throw:stream_limit_exceeded -> failure(stream_limit_exceeded);
        _:_ -> failure(invalid_response)
    end.

%% Check the event sequence against the configured starting position.
-spec validate_sequence(skip | map(), null | integer()) -> ok.
validate_sequence(skip, _) ->
    ok;
validate_sequence(_, null) ->
    ok;
validate_sequence(Event, _) ->
    true = is_integer(maps:get(<<"sequence_number">>, Event)),
    ok.

%% Enforce the retained snapshot budget.
-spec check_retained(state()) -> ok.
check_retained(#{limits := Limits} = State) ->
    case maps:get(snapshot_bytes, Limits, null) of
        null ->
            ok;
        Max ->
            lists:foreach(
                fun
                    (undefined) ->
                        ok;
                    (Value) ->
                        case iolist_size(json:encode(Value)) =< Max of
                            true -> ok;
                            false -> throw(stream_limit_exceeded)
                        end
                end,
                [
                    maps:get(snapshot, State),
                    maps:get(final, State),
                    maps:get(api_data, State, undefined),
                    sorted(maps:get(completed, State))
                ]
            )
    end.

%% Update the current response from an incoming delta.
-doc false.
-spec accumulate_event(map(), state()) -> state().
accumulate_event(
    #{<<"type">> := <<"response.created">>, <<"response">> := R}, #{snapshot := undefined} = State
) ->
    Output = list(maps:get(<<"output">>, R, null)),
    State#{
        snapshot := R#{<<"output">> => Output},
        outputs := maps:from_list(lists:zip(lists:seq(0, length(Output) - 1), Output)),
        order := lists:seq(0, length(Output) - 1)
    };
accumulate_event(_, #{snapshot := undefined}) ->
    error(invalid_response);
accumulate_event(#{<<"type">> := Type} = E, State) ->
    case Type of
        <<"response.created">> ->
            lifecycle(E, State);
        <<"response.queued">> ->
            lifecycle(E, State);
        <<"response.in_progress">> ->
            lifecycle(E, State);
        <<"response.failed">> ->
            lifecycle(E, State);
        <<"response.incomplete">> ->
            lifecycle(E, State);
        <<"response.output_item.added">> ->
            case maps:get(<<"item">>, E, null) of
                null ->
                    State;
                Item ->
                    Index = maps:get(<<"output_index">>, E),
                    Outputs = maps:get(outputs, State),
                    false = maps:is_key(Index, Outputs),
                    snapshot(State#{
                        outputs := Outputs#{Index => Item},
                        order := maps:get(order, State) ++ [Index]
                    })
            end;
        <<"response.content_part.added">> ->
            update(E, State, fun(Item) ->
                Item#{
                    <<"content">> => list(maps:get(<<"content">>, Item, null)) ++
                        [maps:get(<<"part">>, E)]
                }
            end);
        <<"response.output_text.delta">> ->
            update(E, State, fun(Item) ->
                I = maps:get(<<"content_index">>, E),
                Content = maps:get(<<"content">>, Item),
                C = lists:nth(I + 1, Content),
                <<"output_text">> = maps:get(<<"type">>, C),
                Old = maps:get(<<"text">>, C),
                D = maps:get(<<"delta">>, E),
                Item#{
                    <<"content">> => replace(I, C#{<<"text">> => <<Old/binary, D/binary>>}, Content)
                }
            end);
        <<"response.function_call_arguments.delta">> ->
            update(E, State, fun(Item) ->
                <<"function_call">> = maps:get(<<"type">>, Item),
                Old = maps:get(<<"arguments">>, Item),
                D = maps:get(<<"delta">>, E),
                Item#{<<"arguments">> => <<Old/binary, D/binary>>}
            end);
        <<"response.output_item.done">> ->
            I = maps:get(<<"output_index">>, E),
            Item = maps:get(<<"item">>, E),
            Outputs = maps:get(outputs, State),
            case maps:find(I, Outputs) of
                {ok, Added} -> compatible(Added, Item);
                error -> ok
            end,
            Identity = identity(Item),
            Positions = maps:get(positions, State),
            true = not maps:is_key(Identity, Positions) orelse maps:get(Identity, Positions) =:= I,
            Completed = maps:get(completed, State),
            Positions1 =
                case maps:find(I, Completed) of
                    {ok, Prev} -> maps:remove(identity(Prev), Positions);
                    error -> Positions
                end,
            State#{completed := Completed#{I => Item}, positions := Positions1#{Identity => I}};
        <<"response.completed">> ->
            complete(E, State);
        _ ->
            State
    end.

%% Process a response lifecycle transition.
-spec lifecycle(map(), state()) -> state().
lifecycle(#{<<"response">> := R}, State) ->
    same_response(R, State),
    Replacements = list(maps:get(<<"output">>, R, null)),
    Identities = [identity(I) || I <- Replacements],
    true = length(Identities) =:= length(lists:usort(Identities)),
    Done = lists:foldl(
        fun(Item, Acc) ->
            case maps:find(identity(Item), maps:get(positions, State)) of
                error ->
                    Acc;
                {ok, Pos} ->
                    compatible(maps:get(Pos, Acc), Item),
                    Acc#{Pos := Item}
            end
        end,
        maps:get(completed, State),
        Replacements
    ),
    State#{completed := Done}.

%% Store the completed response and parsed output.
-spec complete(map(), state()) -> state().
complete(#{<<"response">> := R}, State) ->
    same_response(R, State),
    Final = list(maps:get(<<"output">>, R, null)),
    ByID = maps:from_list([{identity(I), I} || I <- Final]),
    Done = maps:get(completed, State),
    maps:foreach(
        fun(_, I) ->
            case maps:find(identity(I), ByID) of
                {ok, X} -> compatible(I, X);
                error -> ok
            end
        end,
        Done
    ),
    maps:foreach(
        fun(Pos, I) ->
            case maps:is_key(Pos, Done) of
                true -> ok;
                false -> compatible(I, maps:get(identity(I), ByID))
            end
        end,
        maps:get(outputs, State)
    ),
    Output =
        case maps:get(<<"output">>, R, null) of
            null -> sorted(Done);
            _ -> Final
        end,
    Parsed = [parse_item(I, State) || I <- Output],
    State#{final := R#{<<"output">> => Parsed}, api_data => R#{<<"output">> => Output}}.

%% Parse a completed output item with its registered handler.
-spec parse_item(map(), state()) -> map().
parse_item(#{<<"type">> := <<"message">>} = Item, State) ->
    Phase = maps:get(<<"phase">>, Item, null),
    Item#{
        <<"content">> => [
            case C of
                #{<<"type">> := <<"output_text">>, <<"text">> := T} ->
                    C#{<<"parsed">> => parse_text(T, Phase, maps:get(format, State))};
                _ ->
                    C
            end
         || C <- list(maps:get(<<"content">>, Item, null))
        ]
    };
parse_item(#{<<"type">> := <<"function_call">>} = Item, State) ->
    Name = maps:get(<<"name">>, Item),
    NS = maps:get(<<"namespace">>, Item, null),
    Matches = matching_tools(Name, NS, maps:get(tools, State)),
    Parsed =
        case Matches of
            [Tool | _] ->
                case maps:get(parse, Tool, undefined) of
                    undefined ->
                        case maps:get(<<"strict">>, Tool, false) of
                            true -> json:decode(maps:get(<<"arguments">>, Item));
                            _ -> null
                        end;
                    F ->
                        validate(F, maps:get(<<"arguments">>, Item))
                end;
            _ ->
                null
        end,
    Item#{<<"parsed_arguments">> => Parsed};
parse_item(Item, _) ->
    Item.

%% Remove application callbacks from a tool declaration.
-spec wire_tool(#{term() => term()}) -> map().
wire_tool(#{<<"type">> := <<"namespace">>, <<"tools">> := Tools} = T) ->
    (maps:remove(parse, T))#{<<"tools">> := [wire_tool(X) || X <- Tools]};
wire_tool(T) ->
    maps:remove(parse, T).

%% Find registered tools matching the output item.
-spec matching_tools(binary(), null | binary(), [map()]) -> [map()].
matching_tools(Name, Namespace, Tools) ->
    Nested = [
        maps:get(<<"tools">>, T)
     || T <- Tools,
        maps:get(<<"type">>, T, undefined) =:= <<"namespace">>,
        maps:get(<<"name">>, T, undefined) =:= Namespace
    ],
    Candidates =
        case Nested of
            [Children | _] -> Children;
            [] when Namespace =:= null; Namespace =:= Name -> Tools;
            [] -> []
        end,
    [
        T
     || T <- Candidates,
        maps:get(<<"type">>, T, undefined) =:= <<"function">>,
        maps:get(<<"name">>, T, undefined) =:= Name
    ].

%% Decode structured text and apply the configured parser.
-spec parse_text(binary(), null | binary(), text_format() | undefined) ->
    openai_partial_json:value().
parse_text(Text, Phase, Format) when Phase =:= null; Phase =:= <<"final_answer">> ->
    case Format of
        undefined -> null;
        #{parse := F} -> validate(F, Text)
    end;
parse_text(_, _, _) ->
    null.

%% Validate the parser's result before attaching it to an event.
-spec validate(fun((binary()) -> term()), binary()) -> openai_partial_json:value().
validate(Fun, Text) ->
    try Fun(Text) of
        {ok, Value} ->
            _ = json:encode(Value),
            Value;
        _ ->
            throw(validator_failed)
    catch
        _:_ -> throw(validator_failed)
    end.

%% Attach the accumulated data needed to interpret a delta.
-spec enrich(map(), state()) -> skip | map().
enrich(#{<<"type">> := <<"response.output_item.added">>} = E, _) when
    not is_map_key(<<"item">>, E)
->
    skip;
enrich(#{<<"type">> := <<"response.output_item.added">>, <<"item">> := null}, _) ->
    skip;
enrich(
    #{
        <<"type">> := <<"response.output_text.delta">>,
        <<"output_index">> := I,
        <<"content_index">> := C
    } = E,
    State
) ->
    Item = maps:get(I, maps:get(outputs, State)),
    Part = lists:nth(C + 1, maps:get(<<"content">>, Item)),
    (maps:with(
        [
            <<"type">>,
            <<"sequence_number">>,
            <<"content_index">>,
            <<"delta">>,
            <<"item_id">>,
            <<"output_index">>
        ],
        E
    ))#{
        <<"snapshot">> => maps:get(<<"text">>, Part),
        <<"logprobs">> => maps:get(<<"logprobs">>, E, null)
    };
enrich(
    #{<<"type">> := <<"response.output_text.done">>, <<"output_index">> := I, <<"text">> := T} = E,
    State
) ->
    Item = maps:get(I, maps:get(outputs, State)),
    (maps:with(
        [
            <<"type">>,
            <<"sequence_number">>,
            <<"content_index">>,
            <<"item_id">>,
            <<"output_index">>,
            <<"text">>
        ],
        E
    ))#{
        <<"logprobs">> => maps:get(<<"logprobs">>, E, null),
        <<"parsed">> => parse_text(T, maps:get(<<"phase">>, Item, null), maps:get(format, State))
    };
enrich(
    #{<<"type">> := <<"response.function_call_arguments.delta">>, <<"output_index">> := I} = E,
    State
) ->
    (maps:with(
        [<<"type">>, <<"sequence_number">>, <<"delta">>, <<"item_id">>, <<"output_index">>], E
    ))#{
        <<"snapshot">> => maps:get(<<"arguments">>, maps:get(I, maps:get(outputs, State)))
    };
enrich(#{<<"type">> := <<"response.completed">>} = E, State) ->
    (maps:with([<<"type">>, <<"sequence_number">>], E))#{<<"response">> => maps:get(final, State)};
enrich(#{<<"type">> := Type, <<"response">> := R} = E, State) when
    Type =:= <<"response.created">>;
    Type =:= <<"response.queued">>;
    Type =:= <<"response.in_progress">>;
    Type =:= <<"response.failed">>;
    Type =:= <<"response.incomplete">>
->
    case maps:get(<<"output">>, R, null) of
        null ->
            Output =
                case Type of
                    <<"response.failed">> ->
                        sorted(maps:merge(maps:get(outputs, State), maps:get(completed, State)));
                    <<"response.incomplete">> ->
                        sorted(maps:merge(maps:get(outputs, State), maps:get(completed, State)));
                    _ ->
                        []
                end,
            E#{<<"response">> := R#{<<"output">> => Output}};
        _ ->
            E
    end;
enrich(E, _) ->
    E.

%% Reject an event belonging to another response.
-spec same_response(map(), state()) -> true.
same_response(R, #{snapshot := S}) ->
    true = maps:get(<<"id">>, R, null) =:= maps:get(<<"id">>, S, null).

%% Extract the identifiers used to match an output event.
-spec identity(#{binary() => term()}) -> {term(), term(), term()}.
identity(I) ->
    T = maps:get(<<"type">>, I),
    {T,
        case
            lists:member(T, [
                <<"function_call">>,
                <<"custom_tool_call">>,
                <<"shell_call">>,
                <<"shell_call_output">>
            ])
        of
            true -> undefined;
            false -> maps:get(<<"id">>, I, null)
        end,
        maps:get(<<"call_id">>, I, null)}.

%% Check the item identity before merging updates.
-spec compatible(#{binary() => term()}, #{binary() => term()}) -> ok.
compatible(A, B) ->
    true = identity(A) =:= identity(B),
    true =
        maps:get(<<"id">>, A, null) =:= maps:get(<<"id">>, B, null) orelse
            (maps:get(<<"id">>, A, null) =:= null andalso
                lists:member(maps:get(<<"type">>, A), [<<"function_call">>, <<"custom_tool_call">>])),
    ok.

%% Rebuild output order in the response snapshot.
-spec snapshot(state()) -> state().
snapshot(#{snapshot := S, outputs := Outputs} = State) ->
    State#{snapshot := S#{<<"output">> => [maps:get(I, Outputs) || I <- maps:get(order, State)]}}.

%% Update the selected output item with the supplied transformation.
-spec update(map(), state(), fun((map()) -> map())) -> state().
update(E, State, Fun) ->
    I = maps:get(<<"output_index">>, E),
    Outputs = maps:get(outputs, State),
    snapshot(State#{outputs := Outputs#{I := Fun(maps:get(I, Outputs))}}).

%% Replace an existing indexed element while preserving order.
-spec replace(non_neg_integer(), map(), [map()]) -> [map()].
replace(I, V, L) ->
    lists:sublist(L, I) ++ [V | lists:nthtail(I + 1, L)].

%% Return retained entries in index order.
-spec sorted(#{non_neg_integer() => Value}) -> [Value].
sorted(Map) ->
    [V || {_, V} <- lists:sort(maps:to_list(Map))].

%% Normalize an optional list field for accumulation.
-spec list(null | maybe_improper_list()) -> maybe_improper_list().
list(null) ->
    [];
list(L) when is_list(L) ->
    L.

%% Return a stream processing error without including event contents.
-spec failure(
    invalid_argument
    | invalid_response
    | response_not_completed
    | stream_limit_exceeded
    | unsupported_option
    | validator_failed
) ->
    {error, #{
        kind :=
            invalid_argument
            | invalid_response
            | response_not_completed
            | stream_limit_exceeded
            | unsupported_option
            | validator_failed,
        message := <<_:272>>
    }}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Responses stream processing failed">>}}.
