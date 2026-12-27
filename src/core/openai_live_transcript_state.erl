%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_transcript_state).

-moduledoc "Clock-driven Live transcript state; caller-threaded values, no timer, transport or callbacks.".

-export([
    new/2, new/3,
    push/2, push/3,
    tick/1, tick/2,
    finish/2, finish/3,
    delay/1, delay/2,
    is_closed/1
]).

-export_type([state/0]).

-doc "Pending transcript fragments and grouping clock for one transcript.".
-opaque state() :: #{
    '$openai_transcript_state' := true,
    grouping := openai_live_transcript_grouping:state(),
    clock := fun(() -> number()),
    seen := #{binary() => true},
    pending := [map()],
    anchor := null | {integer(), number()},
    last_start := null | integer(),
    closed := boolean()
}.

-doc """
Create one immutable state; the clock returns monotonic milliseconds. Equivalent to `new(
Options, Clock, <<"segment_", (integer_to_binary(erlang:unique_integer([positive,
monotonic])))/binary>> )`.
""".
-spec new(openai_live_transcript_grouping:options(), fun(() -> number())) ->
    {ok, state()} | {error, openai:error()}.
new(Options, Clock) ->
    new(
        Options,
        Clock,
        <<"segment_", (integer_to_binary(erlang:unique_integer([positive, monotonic])))/binary>>
    ).

-doc "Use an explicit segment prefix for deterministic offline projections.".
-spec new(openai_live_transcript_grouping:options(), fun(() -> number()), binary()) ->
    {ok, state()} | {error, openai:error()}.
new(Options, Clock, Prefix) when is_function(Clock, 0) ->
    case openai_live_transcript_grouping:new(Options, Prefix) of
        {ok, Grouping} ->
            {ok, #{
                '$openai_transcript_state' => true,
                grouping => Grouping,
                clock => Clock,
                seen => #{},
                pending => [],
                anchor => null,
                last_start => null,
                closed => false
            }};
        Error ->
            Error
    end;
new(_, _, _) ->
    failure(invalid_argument).

-doc "Consume a public Live event; unrelated/duplicate/empty events return ignored without restarting inactivity.".
-spec push(state(), map() | openai_response:response()) ->
    {ok, ignored | [map()], state()} | {error, openai:error()}.
push(State, Event) -> with_clock(State, fun(Now) -> push(State, Event, Now) end).

%% Push timestamped transcript fragments under the selected clock.
-doc false.
-spec push(state(), map() | openai_response:response(), number()) ->
    {ok, ignored | [map()], state()} | {error, openai:error()}.
push(#{'$openai_transcript_state' := true, closed := true}, _, _) ->
    failure(closed);
push(#{'$openai_transcript_state' := true} = State, Event, Now) when is_number(Now) ->
    case openai_response:protocol_data(Event) of
        {ok, Map} -> push_map(State, Map, Now);
        _ -> failure(invalid_argument)
    end;
push(_, _, _) ->
    failure(invalid_argument).

%% Apply a validated transcript event to the grouping state.
-spec push_map(state(), map(), number()) ->
    {ok, ignored | [map()], state()} | {error, openai:error()}.
push_map(State, #{<<"type">> := <<"session.closed">>}, Now) ->
    finish(State, session_closed, Now);
push_map(State, #{<<"type">> := Type} = Event, Now) when
    Type =:= <<"session.input_transcript.delta">>; Type =:= <<"session.output_transcript.delta">>
->
    ID = maps:get(<<"event_id">>, Event, null),
    Text = maps:get(<<"delta">>, Event, null),
    Start = maps:get(<<"start_ms">>, Event, null),
    End = maps:get(<<"end_ms">>, Event, null),
    case
        is_binary(ID) andalso ID =/= <<>> andalso valid_text(ID) andalso valid_text(Text) andalso
            timestamp(Start) andalso timestamp(End) andalso End >= Start
    of
        false ->
            failure(invalid_argument);
        true ->
            Seen = maps:get(seen, State),
            case maps:is_key(ID, Seen) of
                true ->
                    {ok, ignored, State};
                false when Text =:= <<>> -> {ok, ignored, State#{seen := Seen#{ID => true}}};
                false ->
                    Speaker =
                        case Type of
                            <<"session.input_transcript.delta">> -> user;
                            _ -> assistant
                        end,
                    Received = #{
                        fragment => #{
                            speaker => Speaker,
                            text => Text,
                            start_ms => trunc(Start),
                            end_ms => trunc(End)
                        },
                        received_at => Now
                    },
                    append_received(Received, State#{seen := Seen#{ID => true}}, Now)
            end
    end;
push_map(State, _, _) ->
    {ok, ignored, State}.

%% Retain received fragments until their grouping deadline.
-spec append_received(#{fragment := map(), atom() => term()}, state(), number()) ->
    {ok, [map()], state()}.
append_received(
    #{fragment := Fragment} = Received,
    #{pending := [#{fragment := First} | _] = Pending} = State,
    Now
) when
    map_get(start_ms, Fragment) =:= map_get(start_ms, First),
    map_get(end_ms, Fragment) =:= map_get(end_ms, First)
->
    New = State#{pending := Pending ++ [Received]},
    case
        lists:any(
            fun(#{fragment := Part}) -> maps:get(speaker, Part) =/= maps:get(speaker, Fragment) end,
            maps:get(pending, New)
        )
    of
        true -> flush(New, Now);
        false -> {ok, [], New}
    end;
append_received(#{fragment := Fragment} = Received, State, Now) ->
    {ok, First, Ready} = flush(State, Now),
    case
        openai_live_transcript_grouping:speaker(maps:get(grouping, Ready)) =:=
            maps:get(speaker, Fragment)
    of
        true ->
            {ok, Last, New} = commit([Received], Ready, Now),
            {ok, First ++ Last, New};
        false ->
            {ok, First, Ready#{pending := maps:get(pending, Ready) ++ [Received]}}
    end.

-doc "Flush pending overlap and advance inactivity using the supplied clock.".
-spec tick(state()) -> {ok, [map()], state()} | {error, openai:error()}.
tick(State) -> with_clock(State, fun(Now) -> tick(State, Now) end).

%% Advance pending turns using the current clock reading.
-doc false.
-spec tick(state(), number()) -> {ok, [map()], state()} | {error, openai:error()}.
tick(#{'$openai_transcript_state' := true} = State, Now) when is_number(Now) ->
    {ok, First, Ready} = flush(State, Now),
    {ok, Last, Grouping} = openai_live_transcript_grouping:advance(
        maps:get(grouping, Ready), source_now(Ready, Now)
    ),
    {ok, First ++ Last, Ready#{grouping := Grouping}};
tick(_, _) ->
    failure(invalid_argument).

-doc "Finalize once, retain immutable results and clear duplicate IDs; no transport operation.".
-spec finish(state(), manual | session_closed) -> {ok, [map()], state()} | {error, openai:error()}.
finish(State, Reason) -> with_clock(State, fun(Now) -> finish(State, Reason, Now) end).

%% Flush remaining updates and mark the transcript complete.
-doc false.
-spec finish(state(), manual | session_closed, number()) ->
    {ok, [map()], state()} | {error, openai:error()}.
finish(#{'$openai_transcript_state' := true, closed := true} = State, _, _) ->
    {ok, [], State};
finish(#{'$openai_transcript_state' := true} = State, Reason, Now) when
    (Reason =:= manual orelse Reason =:= session_closed), is_number(Now)
->
    {ok, First, Ready} = flush(State#{closed := true}, Now),
    {ok, Last, Grouping} = openai_live_transcript_grouping:close(
        maps:get(grouping, Ready), source_now(Ready, Now), Reason
    ),
    {ok, First ++ Last, Ready#{grouping := Grouping, seen := #{}}};
finish(_, _, _) ->
    failure(invalid_argument).

-doc "Return a bounded timer delay in milliseconds, or null; no timer is started.".
-spec delay(state()) -> non_neg_integer() | null | {error, openai:error()}.
delay(State) -> with_clock(State, fun(Now) -> delay(State, Now) end).

%% Calculate the next grouping delay in milliseconds.
-doc false.
-spec delay(state(), number()) -> non_neg_integer() | null | {error, openai:error()}.
delay(#{'$openai_transcript_state' := true, closed := true}, _) ->
    null;
delay(#{'$openai_transcript_state' := true} = State, Now) when is_number(Now) ->
    Delay =
        case maps:get(pending, State) of
            [#{received_at := Received} | _] ->
                Received + 50 - Now;
            [] ->
                case openai_live_transcript_grouping:deadline(maps:get(grouping, State)) of
                    null -> null;
                    Boundary -> Boundary - source_now(State, Now)
                end
        end,
    case Delay of
        null -> null;
        _ -> min(2147483647, max(0, ceil(Delay)))
    end;
delay(_, _) ->
    failure(invalid_argument).

%% Check whether further transcript events can be accepted.
-doc false.
-spec is_closed(state()) -> boolean().
is_closed(#{closed := Closed}) -> Closed.

%% Flush eligible buffered fragments in timestamp order.
-spec flush(state(), number()) -> {ok, [map()], state()}.
flush(#{pending := Pending} = State, Now) -> commit(Pending, State#{pending := []}, Now).
%% Commit the new grouping state and emitted updates.
-spec commit([map()], state(), number()) -> {ok, [map()], state()}.
commit([], State, _) ->
    {ok, [], State};
commit([#{fragment := First} | _] = Received, State, Now) ->
    Start = maps:get(start_ms, First),
    {Before, Ready} =
        case maps:get(last_start, State) of
            Last when is_number(Last), Start < Last ->
                {ok, Updates, Reset} = openai_live_transcript_grouping:close(
                    maps:get(grouping, State), source_now(State, Now), timestamp_reset
                ),
                {Updates, State#{grouping := Reset, anchor := null}};
            _ ->
                {[], State}
        end,
    Previous =
        case maps:get(anchor, Ready) of
            null -> 0;
            {Source, _} -> Source
        end,
    End = lists:max([Previous | [maps:get(end_ms, Fragment) || #{fragment := Fragment} <- Received]]),
    Latest = lists:max([At || #{received_at := At} <- Received]),
    {ok, After, Grouping} = openai_live_transcript_grouping:process(maps:get(grouping, Ready), [
        Fragment
     || #{fragment := Fragment} <- Received
    ]),
    {ok, Before ++ After, Ready#{
        grouping := Grouping, last_start := Start, anchor := {End, Latest}
    }}.

%% Resolve event time relative to the configured clock source.
-spec source_now(state(), number()) -> number().
source_now(#{anchor := null}, _) -> 0;
source_now(#{anchor := {Source, At}}, Now) -> Source + max(0, Now - At).
%% Validate a transcript timestamp before ordering events.
-spec timestamp(openai_request:json_value()) -> boolean().
timestamp(Value) ->
    is_number(Value) andalso Value >= 0 andalso Value =< 9007199254740991 andalso
        trunc(Value) == Value.
%% Require nonempty valid transcript text.
-spec valid_text(openai_request:json_value()) -> boolean().
valid_text(Value) -> is_binary(Value) andalso unicode:characters_to_binary(Value) =:= Value.
%% Apply a clock reading consistently across one state transition.
-spec with_clock(state(), fun((number()) -> Result)) -> Result | {error, openai:error()}.
with_clock(#{'$openai_transcript_state' := true, clock := Clock}, Call) ->
    Time =
        try
            Clock()
        catch
            _:_ -> invalid
        end,
    case is_number(Time) of
        true -> Call(Time);
        false -> failure(invalid_callback)
    end;
with_clock(_, _) ->
    failure(invalid_argument).
%% Return a sanitized transcript failure.
-spec failure(closed | invalid_argument | invalid_callback) ->
    {error, #{kind := closed | invalid_argument | invalid_callback, message := <<_:312>>}}.
failure(Kind) -> {error, #{kind => Kind, message => <<"Invalid Live transcript state operation">>}}.
