%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_sse).

-moduledoc "Incremental SSE framing. Returns one event and an unparsed byte tail; no event queue.".

-export([new/1, next/2, finish/1]).

-export_type([state/0, event/0, limits/0]).

-doc "Retention limits for lines, events and streamed snapshots.".
-type limits() :: #{
    line_bytes => non_neg_integer() | null,
    event_bytes => non_neg_integer() | null,
    snapshot_bytes => non_neg_integer() | null
}.
-doc "Decoded event fields before protocol-specific JSON parsing.".
-type event() :: #{
    event := binary() | undefined,
    data := binary(),
    id := binary() | undefined,
    retry := integer() | undefined
}.
-doc "Incomplete line and event fields carried across transport chunks.".
-opaque state() :: #{
    line := [binary()],
    size := non_neg_integer(),
    cr := boolean(),
    data := [binary()],
    event := binary() | undefined,
    id := binary() | undefined,
    retry := integer() | undefined,
    limits := limits(),
    retained := non_neg_integer()
}.

-doc "Initialize the event parser with the configured byte limits.".
-spec new(limits()) -> state().
new(Limits) ->
    #{
        line => [],
        size => 0,
        cr => false,
        data => [],
        event => undefined,
        id => undefined,
        retry => undefined,
        limits => Limits,
        retained => 0
    }.

-doc "Consume available input until an event or an incomplete line is reached.".
-spec next(binary(), state()) ->
    {more, state()} | {event, event(), binary(), state()} | {error, openai:error()}.
next(Bytes, State) ->
    try
        scan(Bytes, State)
    catch
        throw:stream_limit_exceeded -> failure(stream_limit_exceeded);
        _:_ -> failure(invalid_response)
    end.

%% Finish parsing at EOF and resolve pending line data.
-doc false.
-spec finish(state()) -> ok | {error, openai:error()}.
finish(#{line := Parts}) ->
    %% Validate the last line just as the pinned decoder's EOF flush does.
    %% Without an empty-line delimiter it must not dispatch an SSE event.
    Line = iolist_to_binary(lists:reverse(Parts)),
    case unicode:characters_to_binary(Line, utf8, utf8) of
        Bytes when is_binary(Bytes) -> ok;
        _ -> failure(invalid_response)
    end.

%% Scan for line endings across input chunk boundaries.
-spec scan(binary(), state()) -> {more, state()} | {event, event(), binary(), state()}.
scan(<<>>, State) ->
    {more, State};
scan(<<10, Tail/binary>>, #{cr := true} = State) ->
    scan(Tail, State#{cr := false});
scan(Bytes, State) ->
    New = State#{cr := false},
    case binary:match(Bytes, [<<10>>, <<13>>]) of
        nomatch ->
            {more, append(Bytes, New)};
        {Pos, 1} ->
            <<Part:Pos/binary, End, Tail/binary>> = Bytes,
            LineState = append(Part, New),
            Line = iolist_to_binary(lists:reverse(maps:get(line, LineState))),
            true = is_binary(unicode:characters_to_binary(Line, utf8, utf8)),
            Empty = LineState#{line := [], size := 0, cr := End =:= 13},
            case line(Line, Empty) of
                {event, Event, Reset} -> {event, Event, Tail, Reset};
                Updated -> scan(Tail, Updated)
            end
    end.

%% Accumulate a partial line subject to its byte limit.
-spec append(binary(), state()) -> state().
append(Bytes, #{size := BufferedSize, line := Parts, limits := Limits} = State) ->
    Size = BufferedSize + byte_size(Bytes),
    check(Size, line_bytes, Limits),
    State#{size := Size, line := [Bytes | Parts]}.

%% Apply a field line or dispatch the event on a blank line.
-spec line(binary(), state()) -> state() | {event, event(), state()}.
line(<<>>, #{data := [], event := Name, id := ID, retry := undefined} = State) when
    (Name =:= undefined orelse Name =:= <<>>) andalso (ID =:= undefined orelse ID =:= <<>>)
->
    State#{event := undefined, retry := undefined, retained := 0};
line(<<>>, #{data := Data, event := Name, id := ID, retry := Retry} = State) ->
    Event = #{
        event =>
            case Name of
                <<>> -> undefined;
                _ -> Name
            end,
        data => iolist_to_binary(lists:join(<<10>>, lists:reverse(Data))),
        id => ID,
        retry => Retry
    },
    {event, Event, State#{data := [], event := undefined, retry := undefined, retained := 0}};
line(<<$:, _/binary>>, State) ->
    State;
line(Line, State) ->
    {Key, Value0} =
        case binary:split(Line, <<":">>) of
            [FieldName, FieldValue] -> {FieldName, FieldValue};
            [FieldName] -> {FieldName, <<>>}
        end,
    Value =
        case Value0 of
            <<32, TrimmedValue/binary>> -> TrimmedValue;
            _ -> Value0
        end,
    New =
        case Key of
            <<"data">> ->
                State#{
                    data := [Value | maps:get(data, State)],
                    retained := maps:get(retained, State) + byte_size(Value) +
                        case maps:get(data, State) of
                            [] -> 0;
                            _ -> 1
                        end
                };
            <<"event">> ->
                State#{event := Value};
            <<"id">> ->
                case binary:match(Value, <<0>>) of
                    nomatch -> State#{id := Value};
                    _ -> State
                end;
            <<"retry">> ->
                try
                    State#{retry := binary_to_integer(string:trim(Value))}
                catch
                    error:badarg -> State
                end;
            _ ->
                State
        end,
    Size = maps:get(retained, New) + size_of(maps:get(event, New)) + size_of(maps:get(id, New)),
    check(Size, event_bytes, maps:get(limits, New)),
    New.

%% Count bytes retained by the event parser.
-spec size_of(undefined | binary()) -> non_neg_integer().
size_of(undefined) ->
    0;
size_of(Binary) ->
    byte_size(Binary).

%% Enforce the selected parser budget before retaining more bytes.
-spec check(non_neg_integer(), atom(), limits()) -> ok.
check(Size, Key, Limits) ->
    case maps:get(Key, Limits, null) of
        null -> ok;
        Max when Size =< Max -> ok;
        _ -> throw(stream_limit_exceeded)
    end.

%% Report the exceeded parser limit without returning event contents.
-spec failure(invalid_response | stream_limit_exceeded) ->
    {error, #{kind := invalid_response | stream_limit_exceeded, message := <<_:144>>}}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"SSE framing failed">>}}.
