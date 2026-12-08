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

-type limits() :: #{
    max_lanes := pos_integer(),
    max_events_per_lane := pos_integer(),
    max_events := pos_integer(),
    max_bytes_per_lane := pos_integer(),
    max_bytes := pos_integer(),
    max_response_bytes => pos_integer() | null
}.

-opaque state() :: #{
    limits := limits(),
    isolate := boolean(),
    lanes := map(),
    order := [null | binary()],
    events := non_neg_integer(),
    bytes := non_neg_integer(),
    ended := boolean(),
    error := null | openai:error(),
    epoch := term()
}.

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

-spec valid_stream(term()) -> boolean().
valid_stream(null) ->
    true;
valid_stream(Stream) when is_binary(Stream), byte_size(Stream) >= 1, byte_size(Stream) =< 256 ->
    re:run(Stream, <<"^[A-Za-z0-9_.-]+$">>, [{capture, none}]) =:= match;
valid_stream(_) ->
    false.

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

-spec lane_token(state(), null | binary()) -> reference().
lane_token(#{lanes := Lanes}, Stream) -> maps:get(token, maps:get(Stream, Lanes)).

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
    dispatch_data(State, Event, Data, Bytes, Size).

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
            New = Lane#{
                queue := maps:get(queue, Lane) ++ [{Event, Data, Size}],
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

-spec pop(state(), reference()) -> {ok, term(), state()} | empty | {error, openai:error()}.
pop(State, Token) ->
    case find(Token, State) of
        error ->
            failure(closed);
        {_, #{error := Error}} when is_map(Error) -> {error, Error};
        {_, #{closed := true}} ->
            failure(closed);
        {Stream, #{queue := [{Event, Data, Size} | Rest]} = Lane} ->
            Ready = State#{
                events := maps:get(events, State) - 1, bytes := maps:get(bytes, State) - Size
            },
            Consumed = Lane#{queue := Rest, bytes := maps:get(bytes, Lane) - Size},
            New =
                case maps:get(<<"stream_id">>, Data, null) =:= Stream of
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

-spec final(state(), reference()) ->
    {ok, openai_response:response()} | pending | {error, openai:error()}.
final(State, Token) ->
    case find(Token, State) of
        error ->
            failure(closed);
        {_, #{error := Error}} when is_map(Error) -> {error, Error};
        {_, #{accumulator := #{error := Error}}} when is_map(Error) -> {error, Error};
        {_, #{accumulator := #{final := Final}, received := Received, consumed := Consumed}} when
            Final =/= null, Received =< Consumed
        ->
            {ok, Final};
        {_, #{closed := true}} ->
            failure(closed);
        _ ->
            pending
    end.

-spec prepare(state(), reference(), boolean()) -> {ok, state()} | {error, openai:error()}.
prepare(#{ended := true}, _, _) ->
    failure(closed);
prepare(State, Token, Create) ->
    case find(Token, State) of
        error ->
            failure(closed);
        {_, #{closed := true}} ->
            failure(closed);
        {_, #{in_flight := true}} when Create -> failure(busy);
        {Stream, Lane} when Create ->
            {ok, put(Stream, Lane#{accumulator := accumulator(), in_flight := true}, State)};
        _ ->
            {ok, State}
    end.

-spec reconnected(state(), term()) -> state().
reconnected(#{lanes := Lanes, order := Order} = State, Epoch) ->
    Kept = maps:filter(
        fun(_, Lane) ->
            not maps:get(closed, Lane) orelse maps:get(closed_epoch, Lane) =:= Epoch
        end,
        Lanes
    ),
    State#{lanes := Kept, order := [ID || ID <- Order, maps:is_key(ID, Kept)], epoch := Epoch}.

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

find(Token, #{lanes := Lanes}) ->
    case [{ID, Lane} || {ID, #{token := Ref} = Lane} <- maps:to_list(Lanes), Ref =:= Token] of
        [Found] -> Found;
        [] -> error
    end.
put(Stream, Lane, #{lanes := Lanes} = State) ->
    New = State#{lanes := Lanes#{Stream => Lane}},
    case Stream of
        null -> New#{default := Lane};
        _ -> New
    end.
fail_global(Kind, State) ->
    Error = error_value(Kind),
    {error, Error, finish(State, Error)}.
failure(Kind) -> {error, error_value(Kind)}.
error_value(Kind) -> #{kind => Kind, message => <<"Responses WebSocket session failed">>}.

accumulator() -> #{sse => null, bytes => 0, final => null, error => null}.

accumulate(#{<<"type">> := <<"error">>} = Event, _, _, _) ->
    (accumulator())#{error := (error_value(api_error))#{event => Event}};
accumulate(#{<<"type">> := <<"response.created">>} = Event, Size, _, Limit) ->
    accumulate_compatible(
        Event, Size, (accumulator())#{sse := openai_responses_stream:new(undefined, [])}, Limit
    );
accumulate(_, _, #{error := Error} = Acc, _) when is_map(Error) -> Acc;
accumulate(Event, Size, Acc, Limit) ->
    accumulate_compatible(Event, Size, Acc, Limit).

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
