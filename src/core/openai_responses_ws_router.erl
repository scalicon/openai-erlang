%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_ws_router).

-moduledoc false.

-export([
    new/2,
    register/2,
    detach/3,
    dispatch/4,
    pop/2,
    final/2,
    prepare/3,
    reconnected/2,
    finish/2,
    lane_token/2,
    valid_stream/1
]).

-export_type([limits/0, state/0]).

-doc "Per-session and per-lane bounds on buffered response events.".
-type limits() :: #{
    max_lanes := pos_integer(),
    max_events_per_lane := pos_integer(),
    max_events := pos_integer(),
    max_bytes_per_lane := pos_integer(),
    max_bytes := pos_integer(),
    max_response_bytes => pos_integer() | null
}.

-doc "Registered lanes and pending delivery state of one session.".
-opaque state() :: #{
    limits := limits(),
    isolate := boolean(),
    lanes := map(),
    default => map(),
    order := [null | binary()],
    events := non_neg_integer(),
    bytes := non_neg_integer(),
    ended := boolean(),
    error := null | openai:error(),
    epoch := term()
}.

-type lane() :: #{token := reference(), atom() => term()}.
-type route_result() :: {ok, state()} | {error, openai:error(), state()}.

-doc "Initialize the lane routing and deferred event budgets.".
-spec new(map(), term()) -> {ok, state()} | {error, openai:error()}.
new(Options, Epoch) when is_map(Options) ->
    Limits = maps:get(limits, Options, #{}),
    Isolate = maps:get(isolate_lane_overflow, Options, false),
    Required = [max_lanes, max_events_per_lane, max_events, max_bytes_per_lane, max_bytes],
    Valid =
        is_map(Limits) andalso maps:keys(Limits) -- [max_response_bytes | Required] =:= [] andalso
            lists:all(
                fun(Key) ->
                    Value = maps:get(Key, Limits, null),
                    is_integer(Value) andalso Value > 0
                end,
                Required
            ),
    Response =
        case is_map(Limits) of
            true -> maps:get(max_response_bytes, Limits, null);
            false -> invalid
        end,
    case
        Valid andalso is_boolean(Isolate) andalso
            maps:keys(Options) -- [limits, isolate_lane_overflow] =:= [] andalso
            (Response =:= null orelse (is_integer(Response) andalso Response > 0))
    of
        true ->
            {ok, _, State} = ?MODULE:register(null, #{
                limits => Limits#{max_response_bytes => Response},
                isolate => Isolate,
                lanes => #{},
                order => [],
                events => 0,
                bytes => 0,
                ended => false,
                error => null,
                epoch => Epoch
            }),
            {ok, State};
        false ->
            failure(invalid_argument)
    end;
new(_, _) ->
    failure(invalid_argument).

-doc "Check the requested stream identifier before registration.".
-spec valid_stream(term()) -> boolean().
valid_stream(null) ->
    true;
valid_stream(Stream) when is_binary(Stream), byte_size(Stream) >= 1, byte_size(Stream) =< 256 ->
    re:run(Stream, <<"^[A-Za-z0-9_.-]+$">>, [{capture, none}]) =:= match;
valid_stream(_) ->
    false.

-doc "Allocate a lane token and initialize its response accumulator.".
-spec register(term(), state()) -> {ok, reference(), state()} | {error, openai:error()}.
register(Stream, #{lanes := Lanes, limits := Limits, ended := Ended} = State) ->
    case
        {
            valid_stream(Stream),
            Ended,
            maps:is_key(Stream, Lanes),
            map_size(Lanes) >= maps:get(max_lanes, Limits)
        }
    of
        {false, _, _, _} ->
            failure(invalid_argument);
        {_, true, _, _} ->
            failure(closed);
        {_, _, true, _} ->
            failure(invalid_argument);
        {_, _, _, true} ->
            failure(capacity_exceeded);
        _ ->
            Token = make_ref(),
            Lane = #{
                token => Token,
                queue => [],
                bytes => 0,
                closed => false,
                error => null,
                closed_epoch => null,
                in_flight => false,
                buffers => 0,
                steers => 0,
                ambiguous => 0,
                pending_ids => undefined,
                preceding => 0,
                received => 0,
                consumed => 0,
                accumulator => accumulator()
            },
            New = State#{
                lanes := Lanes#{Stream => Lane}, order := maps:get(order, State) ++ [Stream]
            },
            {ok, Token,
                case Stream of
                    null -> New#{default => Lane};
                    _ -> New
                end}
    end.

-doc "Find the current token for a registered stream.".
-spec lane_token(state(), null | binary()) -> reference().
lane_token(#{lanes := Lanes}, Stream) -> maps:get(token, maps:get(Stream, Lanes)).

-doc "Remove a registration and release its buffered events.".
-spec detach(state(), reference(), null | openai:error()) ->
    {ok, state()}.
detach(State, Token, Error) ->
    case find(Token, State) of
        error ->
            {ok, State};
        {Stream, #{closed := true}} ->
            _ = Stream,
            {ok, State};
        {Stream, Lane} ->
            New = Lane#{
                closed := true,
                error := Error,
                closed_epoch := maps:get(epoch, State),
                queue := [],
                bytes := 0
            },
            {ok,
                put(Stream, New, State#{
                    events := maps:get(events, State) - length(maps:get(queue, Lane)),
                    bytes := maps:get(bytes, State) - maps:get(bytes, Lane)
                })}
    end.

-doc "Route a received event to its stream or to session control.".
-spec dispatch(state(), term(), binary(), non_neg_integer()) ->
    {ok, state()} | {error, openai:error(), state()}.
dispatch(#{ended := true} = State, _, _, _) ->
    {ok, State};
dispatch(State, Event, Bytes, Size) ->
    Data =
        case openai_response:protocol_data(Event) of
            {ok, Map} -> Map;
            _ -> #{}
        end,
    Updated =
        case Data of
            #{<<"type">> := <<"response.steer.accepted">>} ->
                steer_reply(State);
            #{<<"type">> := <<"response.steer.failed">>} ->
                case maps:get(<<"steer">>, Data, null) of
                    #{<<"id">> := ID} when ID =/= null -> State;
                    _ -> steer_reply(State)
                end;
            _ ->
                State
        end,
    dispatch_data(Updated, Event, Data, Bytes, Size).

%% Recognize a reply to a steering request.
-spec steer_reply(state()) -> state().
steer_reply(#{default := #{steers := Count} = Default} = State) when Count > 0 ->
    put(null, reconcile(Default#{steers := Count - 1}), State);
steer_reply(State) ->
    State.

%% Reconcile outstanding control requests with received events.
-spec reconcile(lane()) -> lane().
reconcile(#{ambiguous := 0} = Lane) ->
    Lane;
reconcile(#{buffers := Buffers, steers := Steers, ambiguous := Ambiguous} = Lane) ->
    Remaining = Buffers + Steers - Ambiguous,
    case Remaining > 0 andalso Buffers > 0 andalso Steers > 0 of
        true ->
            Lane;
        false ->
            Lane#{
                buffers := min(Buffers, Remaining),
                steers := min(Steers, Remaining),
                ambiguous := 0,
                steer_failed => Steers > 0 orelse maps:get(steer_failed, Lane, false)
            }
    end.

%% Keep a control reply until its consumer requests it.
-spec buffer_reply(lane()) -> lane().
buffer_reply(#{buffers := Count, preceding := Prior} = Lane) ->
    reconcile(Lane#{buffers := max(0, Count - 1), preceding := max(0, Prior - 1)}).

%% Dispatch a session control event without advancing a lane.
-spec control(map(), lane()) -> {lane(), boolean()}.
control(#{<<"type">> := Kind}, Lane) when
    Kind =:= <<"content_part_buffer.created">>;
    Kind =:= <<"content_part_buffer.appended">>;
    Kind =:= <<"content_part_buffer.deleted">>
->
    {buffer_reply(Lane), false};
control(#{<<"type">> := <<"error">>, <<"error">> := Error} = Data, Lane) when is_map(Error) ->
    case maps:get(<<"sequence_number">>, Data, null) of
        null -> control_error(Error, Lane);
        _ -> {Lane#{pending_ids := undefined}, false}
    end;
control(#{<<"type">> := Kind}, Lane) when
    Kind =:= <<"response.created">>;
    Kind =:= <<"response.completed">>;
    Kind =:= <<"response.failed">>;
    Kind =:= <<"response.incomplete">>
->
    {Lane#{pending_ids := undefined}, false};
control(_, Lane) ->
    {Lane, false}.

%% Associate the failure with its pending control request.
-spec control_error(map(), lane()) -> {lane(), boolean()}.
control_error(Error, #{pending_ids := IDs, steers := Steers, buffers := Buffers} = Lane) ->
    Earlier =
        case IDs of
            undefined -> Buffers;
            _ -> maps:get(preceding, Lane)
        end,
    Details = maps:get(<<"details">>, Error, null),
    Param = maps:get(<<"param">>, Error, null),
    Buffer =
        is_map(Details) orelse Param =:= <<"buffer_id">> orelse
            maps:get(<<"code">>, Error, null) =:= <<"buffer_not_found">>,
    ID =
        case Details of
            #{<<"buffer_id">> := Value} -> Value;
            _ -> null
        end,
    Referenced =
        is_list(IDs) andalso IDs =/= [] andalso
            (not is_binary(ID) orelse lists:member(ID, IDs)),
    Steer =
        case Param of
            <<"input.", _/binary>> -> true;
            <<"input[", _/binary>> -> true;
            _ -> lists:member(Param, [<<"input">>, <<"previous_response_id">>])
        end,
    Shared = lists:member(Param, [null, <<"type">>, <<"stream_id">>]),
    BufferField =
        case Param of
            <<"content.", _/binary>> -> true;
            _ -> Param =:= <<"content">> orelse Param =:= <<"data">>
        end,
    Misaligned = maps:get(<<"misalignment">>, Error, null) =/= null,
    case true of
        _ when Buffer, Earlier =:= 0, Referenced -> {Lane#{pending_ids := undefined}, false};
        _ when Buffer -> {buffer_reply(Lane), true};
        _ when Misaligned -> {Lane#{pending_ids := undefined}, false};
        _ when Steers > 0, IDs =:= undefined, (Steer orelse (Shared andalso Earlier =:= 0)) ->
            {
                reconcile(Lane#{steers := Steers - 1, steer_failed => maps:get(in_flight, Lane)}),
                true
            };
        _ when Earlier =:= 0 -> {Lane#{pending_ids := undefined}, false};
        _ when Steers > 0, Shared ->
            {reconcile(Lane#{ambiguous := maps:get(ambiguous, Lane) + 1}), true};
        _ when not BufferField, not Shared ->
            {Lane#{pending_ids := undefined}, false};
        _ ->
            {buffer_reply(Lane), true}
    end.

%% Deliver a data event to its registered lane and update accumulation.
-spec dispatch_data(state(), term(), map(), binary(), non_neg_integer()) -> route_result().
dispatch_data(State, Event, Data, Bytes, Size) ->
    Stream0 = maps:get(<<"stream_id">>, Data, null),
    Lanes = maps:get(lanes, State),
    Stream1 =
        case maps:is_key(Stream0, Lanes) of
            true -> Stream0;
            false -> null
        end,
    Lane0 = maps:get(Stream1, Lanes, maps:get(default, State)),
    case maps:get(error, Lane0) of
        Error when is_map(Error) -> {ok, State};
        null ->
            Stream =
                case maps:get(closed, Lane0) of
                    true -> null;
                    false -> Stream1
                end,
            Lane = maps:get(Stream, Lanes, maps:get(default, State)),
            case maps:get(closed, Lane) of
                true -> {ok, State};
                false -> enqueue(Stream, Lane, Event, Data, Bytes, Size, State)
            end
    end.

%% Buffer a lane event under the session's capacity limits.
-spec enqueue(null | binary(), lane(), term(), map(), binary(), non_neg_integer(), state()) ->
    route_result().
enqueue(Stream, Lane, Event, Data, _Bytes, Size, #{limits := Limits, isolate := Isolate} = State) ->
    LocalOverflow =
        length(maps:get(queue, Lane)) >= maps:get(max_events_per_lane, Limits) orelse
            maps:get(bytes, Lane) + Size > maps:get(max_bytes_per_lane, Limits),
    GlobalOverflow =
        maps:get(events, State) >= maps:get(max_events, Limits) orelse
            maps:get(bytes, State) + Size > maps:get(max_bytes, Limits),
    case {Isolate, LocalOverflow, GlobalOverflow, Size > maps:get(max_bytes, Limits)} of
        {true, true, _, _} ->
            detach(State, maps:get(token, Lane), error_value(capacity_exceeded));
        {true, _, _, true} ->
            detach(State, maps:get(token, Lane), error_value(capacity_exceeded));
        {false, true, _, _} ->
            fail_global(capacity_exceeded, State);
        {false, _, true, _} ->
            fail_global(capacity_exceeded, State);
        _ ->
            Created =
                maps:get(<<"stream_id">>, Data, null) =:= Stream andalso
                    maps:get(<<"type">>, Data, null) =:= <<"response.created">>,
            {Accounted, Control} =
                case maps:get(<<"stream_id">>, Data, null) of
                    Stream -> control(Data, Lane);
                    _ -> {Lane, false}
                end,
            New = Accounted#{
                queue := maps:get(queue, Lane) ++ [{Event, Data, Size, Control}],
                bytes := maps:get(bytes, Lane) + Size,
                received := maps:get(received, Lane) +
                    case Created of
                        true -> 1;
                        false -> 0
                    end,
                in_flight := Created orelse maps:get(in_flight, Lane)
            },
            Ready = put(Stream, New, State#{
                events := maps:get(events, State) + 1, bytes := maps:get(bytes, State) + Size
            }),
            case Isolate of
                true -> relieve(Stream, Size, Ready);
                false -> {ok, Ready}
            end
    end.

%% Release capacity once a queued event is consumed.
-spec relieve(null | binary(), non_neg_integer(), state()) -> {ok, state()}.
relieve(Stream, Size, #{limits := Limits} = State) ->
    case
        maps:get(events, State) > maps:get(max_events, Limits) orelse
            maps:get(bytes, State) > maps:get(max_bytes, Limits)
    of
        false ->
            {ok, State};
        true ->
            BytePressure = maps:get(bytes, State) > maps:get(max_bytes, Limits),
            {Largest, _} = lists:foldl(
                fun(ID, {Best, Count}) ->
                    Lane = maps:get(ID, maps:get(lanes, State)),
                    Base =
                        case BytePressure of
                            true -> maps:get(bytes, Lane);
                            false -> length(maps:get(queue, Lane))
                        end,
                    Incoming =
                        case {ID =:= Stream, BytePressure} of
                            {true, true} -> Size;
                            {true, false} -> 1;
                            _ -> 0
                        end,
                    Backlog = Base - Incoming,
                    case Backlog > Count of
                        true -> {ID, Backlog};
                        false -> {Best, Count}
                    end
                end,
                {Stream, 0},
                maps:get(order, State)
            ),
            Lane = maps:get(Largest, maps:get(lanes, State)),
            {ok, New} = detach(State, maps:get(token, Lane), error_value(capacity_exceeded)),
            relieve(Stream, Size, New)
    end.

-doc "Take the oldest event for the requested lane.".
-spec pop(state(), reference()) -> {ok, term(), state()} | empty | {error, openai:error()}.
pop(State, Token) ->
    case find(Token, State) of
        error ->
            failure(closed);
        {_, #{error := Error}} when is_map(Error) -> {error, Error};
        {_, #{closed := true}} ->
            failure(closed);
        {Stream, #{queue := [{Event, Data, Size, Control} | Rest]} = Lane} ->
            Ready = State#{
                events := maps:get(events, State) - 1, bytes := maps:get(bytes, State) - Size
            },
            Consumed = Lane#{queue := Rest, bytes := maps:get(bytes, Lane) - Size},
            New =
                case not Control andalso maps:get(<<"stream_id">>, Data, null) =:= Stream of
                    false ->
                        Consumed;
                    true ->
                        Acc = accumulate(
                            Data,
                            Size,
                            maps:get(accumulator, Lane),
                            maps:get(max_response_bytes, maps:get(limits, State))
                        ),
                        case maps:get(<<"type">>, Data, null) of
                            <<"response.created">> ->
                                Consumed#{
                                    accumulator := Acc,
                                    consumed := maps:get(consumed, Lane) + 1,
                                    in_flight := true
                                };
                            Kind ->
                                InFlight =
                                    case
                                        lists:member(Kind, [
                                            <<"response.completed">>,
                                            <<"response.failed">>,
                                            <<"response.incomplete">>,
                                            <<"error">>
                                        ])
                                    of
                                        true -> maps:get(received, Lane) > maps:get(consumed, Lane);
                                        false -> maps:get(in_flight, Lane)
                                    end,
                                Consumed#{accumulator := Acc, in_flight := InFlight}
                        end
                end,
            {ok, Event, put(Stream, New, Ready)};
        _ ->
            case {maps:get(ended, State), maps:get(error, State)} of
                {true, null} -> failure(closed);
                {true, Error} -> {error, Error};
                _ -> empty
            end
    end.

-doc "Return the lane's cached final result without reading the socket.".
-spec final(state(), reference()) ->
    {ok, openai_response:response()} | pending | {error, openai:error()}.
final(State, Token) ->
    case find(Token, State) of
        error ->
            failure(closed);
        {_, #{error := Error}} when is_map(Error) -> {error, Error};
        {_, #{accumulator := #{error := Error}}} when is_map(Error) -> {error, Error};
        {_, #{steer_failed := true}} ->
            failure(api_error);
        {_, #{accumulator := #{final := Final}, received := Received, consumed := Consumed}} when
            Final =/= null, Received =< Consumed
        ->
            {ok, Final};
        {_, #{closed := true}} ->
            failure(closed);
        _ ->
            pending
    end.

-doc "Prepare a lane transition for an outgoing operation before admission.".
-spec prepare(state(), reference(), {create, binary()} | buffer | steer) ->
    {ok, state()} | {error, openai:error()}.
prepare(#{ended := true}, _, _) ->
    failure(closed);
prepare(State, Token, Command) ->
    case find(Token, State) of
        error ->
            failure(closed);
        {_, #{closed := true}} ->
            failure(closed);
        {_, #{ambiguous := Pending}} when Pending > 0, Command =/= steer -> failure(busy);
        {_, #{in_flight := true}} when is_tuple(Command) -> failure(busy);
        {_, #{steers := Steers}} when Steers > 0, is_tuple(Command) -> failure(busy);
        {Stream, Lane} when is_tuple(Command) ->
            {create, Bytes} = Command,
            Data = json:decode(Bytes),
            IDs = [
                maps:get(<<"buffer_id">>, Part, null)
             || #{<<"content">> := Content} <- list_value(maps:get(<<"input">>, Data, [])),
                #{<<"type">> := <<"content_part_buffer_reference">>} = Part <- list_value(Content)
            ],
            case lists:all(fun(ID) -> is_binary(ID) andalso ID =/= <<>> end, IDs) of
                false ->
                    failure(invalid_argument);
                true ->
                    {ok,
                        put(
                            Stream,
                            Lane#{
                                accumulator := accumulator(),
                                in_flight := true,
                                preceding := maps:get(buffers, Lane),
                                pending_ids := IDs,
                                steer_failed => false
                            },
                            State
                        )}
            end;
        {Stream, Lane} when Command =:= buffer ->
            {ok, put(Stream, Lane#{buffers := maps:get(buffers, Lane) + 1}, State)};
        _ ->
            case maps:get(default, State) of
                #{closed := true} ->
                    failure(closed);
                #{pending_ids := undefined, ambiguous := 0, steers := Steers} = Default ->
                    {ok, put(null, Default#{steers := Steers + 1}, State)};
                _ ->
                    failure(busy)
            end
    end.

%% Normalize a list-valued event field.
-spec list_value(openai_request:json_value()) -> [openai_request:json_value()].
list_value(Value) when is_list(Value) -> Value;
list_value(_) -> [].

-doc "Reconcile lane state after reconnect without replaying requests.".
-spec reconnected(state(), term()) -> state().
reconnected(#{lanes := Lanes, order := Order} = State, Epoch) ->
    Kept = maps:filter(
        fun(_, Lane) ->
            not maps:get(closed, Lane) orelse maps:get(closed_epoch, Lane) =:= Epoch
        end,
        Lanes
    ),
    Reset = maps:map(
        fun(_, Lane) ->
            Lane#{
                buffers := 0, steers := 0, ambiguous := 0, pending_ids := undefined, preceding := 0
            }
        end,
        Kept
    ),
    State#{
        lanes := Reset,
        default => maps:get(null, Reset, maps:get(default, State)),
        order := [ID || ID <- Order, maps:is_key(ID, Kept)],
        epoch := Epoch
    }.

-doc "Record the terminal result and end the in-flight operation.".
-spec finish(state(), null | openai:error()) -> state().
finish(State, Error) ->
    State#{
        ended := true,
        error :=
            case maps:get(error, State) of
                null -> Error;
                Prior -> Prior
            end
    }.

%% Look up a registration by its current token.
-spec find(reference(), state()) -> error | {null | binary(), lane()}.
find(Token, #{lanes := Lanes}) ->
    case [{ID, Lane} || {ID, #{token := Ref} = Lane} <- maps:to_list(Lanes), Ref =:= Token] of
        [Found] -> Found;
        [] -> error
    end.
%% Replace a single lane in the routing state.
-spec put(null | binary(), lane(), state()) -> state().
put(Stream, Lane, #{lanes := Lanes} = State) ->
    New = State#{lanes := Lanes#{Stream => Lane}},
    case Stream of
        null -> New#{default := Lane};
        _ -> New
    end.
%% Mark all lanes failed after a session-wide error.
-spec fail_global(atom(), state()) -> {error, openai:error(), state()}.
fail_global(Kind, State) ->
    Error = error_value(Kind),
    {error, Error, finish(State, Error)}.
%% Construct the lane failure result.
-spec failure(api_error | busy | capacity_exceeded | closed | invalid_argument) ->
    {error, #{
        kind := api_error | busy | capacity_exceeded | closed | invalid_argument | invalid_response,
        message := <<_:272>>
    }}.
failure(Kind) -> {error, error_value(Kind)}.
%% Extract the public error value from the event.
-spec error_value(
    api_error | busy | capacity_exceeded | closed | invalid_argument | invalid_response
) ->
    #{
        kind := api_error | busy | capacity_exceeded | closed | invalid_argument | invalid_response,
        message := <<_:272>>
    }.
error_value(Kind) -> #{kind => Kind, message => <<"Responses WebSocket session failed">>}.

%% Create an empty accumulator for a new response.
-spec accumulator() -> #{bytes := 0, error := null, final := null, sse := null}.
accumulator() -> #{sse => null, bytes => 0, final => null, error => null}.

%% Apply a received event to the lane's accumulator.
-spec accumulate(map(), non_neg_integer(), map(), non_neg_integer() | null) -> map().
accumulate(#{<<"type">> := <<"error">>} = Event, _, _, _) ->
    (accumulator())#{error := (error_value(api_error))#{event => Event}};
accumulate(#{<<"type">> := <<"response.created">>} = Event, Size, _, Limit) ->
    accumulate_compatible(
        Event, Size, (accumulator())#{sse := openai_responses_stream:new(undefined, [])}, Limit
    );
accumulate(_, _, #{error := Error} = Acc, _) when is_map(Error) -> Acc;
accumulate(Event, Size, Acc, Limit) ->
    accumulate_compatible(Event, Size, Acc, Limit).

%% Accumulate events compatible with the selected response protocol.
-spec accumulate_compatible(map(), non_neg_integer(), map(), non_neg_integer() | null) -> map().
accumulate_compatible(Event, Size, Acc, Limit) ->
    Kind = maps:get(<<"type">>, Event, null),
    Compatible = lists:member(Kind, [
        <<"response.created">>, <<"response.output_item.done">>, <<"response.completed">>
    ]),
    Terminal = lists:member(Kind, [
        <<"response.completed">>, <<"response.failed">>, <<"response.incomplete">>
    ]),
    Bytes =
        maps:get(bytes, Acc) +
            case Compatible orelse Terminal of
                true -> Size;
                false -> 0
            end,
    case Limit =/= null andalso Bytes > Limit of
        true ->
            (accumulator())#{error := error_value(capacity_exceeded)};
        false ->
            try
                SSE =
                    case {maps:get(sse, Acc), Compatible} of
                        {null, _} -> null;
                        {State, true} -> openai_responses_stream:accumulate_event(Event, State);
                        {State, false} -> State
                    end,
                case Terminal of
                    false ->
                        Acc#{sse := SSE, bytes := Bytes};
                    true ->
                        Response = maps:get(<<"response">>, Event, null),
                        case is_map(Response) of
                            false ->
                                (accumulator())#{error := error_value(invalid_response)};
                            true ->
                                Data =
                                    case {Kind, SSE, maps:get(<<"output">>, Response, null)} of
                                        {<<"response.completed">>, #{api_data := Complete}, _} ->
                                            Complete;
                                        {_, #{completed := Completed}, null} ->
                                            Response#{
                                                <<"output">> => [
                                                    Item
                                                 || {_, Item} <- lists:sort(maps:to_list(Completed))
                                                ]
                                            };
                                        _ ->
                                            Response
                                    end,
                                {ok, Final} = openai_response:from_stream(Data, #{
                                    status => undefined, headers => [], request_id => undefined
                                }),
                                Acc#{sse := null, bytes := 0, final := Final}
                        end
                end
            catch
                error:invalid_response -> (accumulator())#{error := error_value(invalid_response)};
                error:{badmatch, _} -> (accumulator())#{error := error_value(invalid_response)};
                error:{badkey, _} -> (accumulator())#{error := error_value(invalid_response)}
            end
    end.
