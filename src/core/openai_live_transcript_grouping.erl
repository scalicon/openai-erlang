%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_transcript_grouping).

-moduledoc "Pure Live display-segment grouping; immutable state, no clock, transport or callbacks.".

-export([new/2, options/1, process/2, advance/2, advance/3, deadline/1, close/3, speaker/1]).

-export_type([state/0, options/0, fragment/0, update/0]).

-doc "Active turn and buffered speech used to group transcript fragments.".
-opaque state() :: #{
    '$openai_transcript_grouping' := true,
    options := map(),
    prefix := binary(),
    next := non_neg_integer(),
    current := null | map(),
    buffered := null | map(),
    last_id := null | binary(),
    last_assistant_end := null | number()
}.

-doc "Turn separation, silence and acknowledgment settings in milliseconds.".
-type options() :: #{
    min_turn_separation_ms => number() | null,
    assistant_silence_ms => number() | null,
    backchannel_max_duration_ms => number() | null,
    backchannel_isolation_ms => number() | null,
    additional_acknowledgments => [binary()] | null
}.
-doc "Time-bounded speech from one speaker, with timestamps in milliseconds.".
-type fragment() :: #{
    speaker := user | assistant, text := binary(), start_ms := integer(), end_ms := integer()
}.
-doc "Transcript segment update represented with wire field names.".
-type update() :: #{binary() => term()}.

-doc "Validate timing options in milliseconds; null inherits the pinned default.".
-spec options(map()) -> {ok, map()} | {error, openai:error()}.
options(Input) when is_map(Input) ->
    Defaults = #{
        min_turn_separation_ms => 500,
        assistant_silence_ms => 2000,
        backchannel_max_duration_ms => 1000,
        backchannel_isolation_ms => 2000,
        additional_acknowledgments => []
    },
    Known = maps:keys(Defaults),
    Clean = maps:filter(
        fun(_, OptionValue) ->
            OptionValue =/= null andalso OptionValue =/= undefined andalso OptionValue =/= omit
        end,
        Input
    ),
    Values = maps:merge(Defaults, Clean),
    Acknowledgments = maps:get(additional_acknowledgments, Values),
    Valid =
        maps:keys(Input) -- Known =:= [] andalso
            lists:all(
                fun(Key) ->
                    Value = maps:get(Key, Values),
                    is_number(Value) andalso Value >= 0 andalso Value =< 2147483647
                end,
                Known -- [additional_acknowledgments]
            ) andalso
            is_list(Acknowledgments) andalso lists:all(fun valid_text/1, Acknowledgments),
    case Valid of
        true -> {ok, Values};
        false -> invalid()
    end;
options(_) ->
    invalid().

-doc "Create a pure grouping state with a stable application-selected ID prefix.".
-spec new(options(), binary()) -> {ok, state()} | {error, openai:error()}.
new(Options, Prefix) when is_binary(Prefix) ->
    case {options(Options), valid_text(Prefix)} of
        {{ok, Values}, true} ->
            {ok, #{
                '$openai_transcript_grouping' => true,
                options => Values,
                prefix => Prefix,
                next => 0,
                current => null,
                buffered => null,
                last_id => null,
                last_assistant_end => null
            }};
        _ ->
            invalid()
    end;
new(_, _) ->
    invalid().

-doc "Apply a complete batch; all fragments are validated before any returned state changes.".
-spec process(state(), [fragment()]) -> {ok, [update()], state()} | {error, openai:error()}.
process(#{'$openai_transcript_grouping' := true} = State, Fragments) when is_list(Fragments) ->
    case lists:all(fun valid_fragment/1, Fragments) of
        true ->
            Preferred =
                case speaker(State) of
                    null -> user;
                    Current -> Current
                end,
            {Same, Other} = lists:partition(
                fun(Fragment) -> maps:get(speaker, Fragment) =:= Preferred end, Fragments
            ),
            {Updates, New} = process_ordered(Same ++ Other, State),
            {ok, Updates, New};
        false ->
            invalid()
    end;
process(_, _) ->
    invalid().

-doc """
Advance source time without an incoming user fragment. Equivalent to `advance(State, Time,
false)`.
""".
-spec advance(state(), number()) -> {ok, [update()], state()} | {error, openai:error()}.
advance(State, Time) -> advance(State, Time, false).

-doc "Advance source time; an incoming user suppresses assistant inactivity finalization.".
-spec advance(state(), number(), boolean()) -> {ok, [update()], state()} | {error, openai:error()}.
advance(#{'$openai_transcript_grouping' := true} = State, Time, User) when
    is_number(Time), is_boolean(User)
->
    {Updates, New} = advance_state(Time, User, State),
    {ok, Updates, New};
advance(_, _, _) ->
    invalid().

-doc "Return the next source-time boundary, or null when no automatic boundary applies.".
-spec deadline(state()) -> number() | null.
deadline(#{current := null}) ->
    null;
deadline(#{current := Current, buffered := Buffered} = State) when is_map(Buffered) ->
    Separation = maps:get(end_ms, Current) + option(min_turn_separation_ms, State),
    case
        might_be_backchannel(State) andalso maps:get(can_drop, Buffered) andalso
            not user_continued(State) andalso not recent_assistant(State)
    of
        true ->
            max(Separation, maps:get(end_ms, Buffered) + option(backchannel_isolation_ms, State));
        false ->
            Separation
    end;
deadline(#{current := #{speaker := assistant, end_ms := End}} = State) ->
    End + option(assistant_silence_ms, State);
deadline(_) ->
    null.

-doc "Finalize current/buffered segments; timestamp_reset also resets assistant isolation history.".
-spec close(
    state(), number(), speaker_change | inactivity | timestamp_reset | session_closed | manual
) ->
    {ok, [update()], state()} | {error, openai:error()}.
close(#{'$openai_transcript_grouping' := true} = State, Time, Reason) when is_number(Time) ->
    case
        lists:member(Reason, [speaker_change, inactivity, timestamp_reset, session_closed, manual])
    of
        true ->
            Buffered = maybe_drop(State, Time, null),
            {First, New0} = finish_current(Reason, State),
            New1 = New0#{buffered := null},
            {Last, New2} =
                case Buffered of
                    #{text := Text} when Text =/= <<>> ->
                        {Emitted, Snapshot, EmissionState} = emit_turn(Buffered, New1),
                        {Closed, ClosedState} = finish_turn(Emitted, Reason, EmissionState),
                        {Snapshot ++ Closed, ClosedState};
                    _ ->
                        {[], New1}
                end,
            New =
                case Reason of
                    timestamp_reset -> New2#{last_assistant_end := null};
                    _ -> New2
                end,
            {ok, First ++ Last, New};
        false ->
            invalid()
    end;
close(_, _, _) ->
    invalid().

%% Identify the speaker currently holding the turn.
-doc false.
-spec speaker(state()) -> user | assistant | null.
speaker(#{current := #{speaker := Speaker}}) -> Speaker;
speaker(_) -> null.

%% Process fragments in time order and combine emitted updates.
-spec process_ordered([fragment()], state()) -> {[update()], state()}.
process_ordered([], State) ->
    {[], State};
process_ordered([First | _] = Fragments, State) ->
    {Expired, Ready} = expire_before(maps:get(start_ms, First), State),
    {Before, Started} =
        case
            maps:get(current, Ready) =/= null andalso
                not lists:any(
                    fun(InputFragment) -> maps:get(speaker, InputFragment) =:= speaker(Ready) end,
                    Fragments
                )
        of
            true ->
                advance_state(
                    maps:get(start_ms, First),
                    lists:any(
                        fun(InputFragment) -> maps:get(speaker, InputFragment) =:= user end,
                        Fragments
                    ),
                    Ready
                );
            false ->
                {[], Ready}
        end,
    lists:foldl(
        fun(Fragment, {Out, Acc}) ->
            {More, New} = ingest(Fragment, Acc),
            {Out ++ More, New}
        end,
        {Expired ++ Before, Started},
        Fragments
    ).

%% Finish turns whose deadlines precede the next fragment.
-spec expire_before(integer(), state()) -> {[update()], state()}.
expire_before(Time, State) ->
    case deadline(State) of
        Boundary when is_number(Boundary), Boundary < Time ->
            {First, New} = advance_state(Boundary, false, State),
            {Last, Final} = expire_before(Time, New),
            {First ++ Last, Final};
        _ ->
            {[], State}
    end.

%% Advance silence and backchannel timers for the active speaker.
-spec advance_state(integer(), boolean(), state()) -> {[update()], state()}.
advance_state(Time, User, #{current := Current, buffered := Buffered} = State) ->
    Promote =
        is_map(Current) andalso is_map(Buffered) andalso
            Time >= maps:get(end_ms, Current) + option(min_turn_separation_ms, State) andalso
            not keep_backchannel(State, Time),
    Ready =
        case Promote of
            true -> State#{buffered := maybe_drop(State, Time, null)};
            false -> State
        end,
    case Promote andalso maps:get(buffered, Ready) =/= null of
        true ->
            promote(Ready);
        false ->
            case
                speaker(Ready) =:= assistant andalso not User andalso
                    Time >=
                        maps:get(end_ms, maps:get(current, Ready)) +
                            option(assistant_silence_ms, Ready)
            of
                true -> finish_current(inactivity, Ready);
                false -> {[], Ready}
            end
    end.

%% Route a fragment according to its speaker and current turn.
-spec ingest(fragment(), state()) -> {[update()], state()}.
ingest(Fragment, #{current := null} = State) ->
    {Turn, New} = new_turn(Fragment, State),
    emit_current(New#{current := Turn});
ingest(#{speaker := Speaker} = Fragment, #{current := #{speaker := Speaker} = Current} = State) ->
    emit_current(State#{current := append(Current, Fragment, maps:get(buffered, State) =/= null)});
ingest(Fragment, State0) ->
    State =
        case speaker(State0) =:= user andalso user_continued(State0) of
            true -> State0#{buffered := null};
            false -> State0
        end,
    Current = maps:get(current, State),
    Buffered = maps:get(buffered, State),
    Separation = maps:get(start_ms, Fragment) - maps:get(end_ms, Current),
    case speaker(State) of
        assistant ->
            promote(buffer(Fragment, unchanged, State));
        user ->
            case {Separation < option(min_turn_separation_ms, State), Buffered} of
                {true, _} ->
                    {[], buffer(Fragment, possible_ack(Fragment, State), State)};
                {false, Existing} when is_map(Existing) ->
                    case standalone_ack(Fragment, Existing, State) of
                        true -> {[], buffer(Fragment, true, State)};
                        false -> switch(Fragment, State)
                    end;
                _ ->
                    case standalone_ack(Fragment, null, State) of
                        true -> {[], buffer(Fragment, false, State)};
                        false -> switch(Fragment, State)
                    end
            end
    end.

%% Resolve a speaker change with any buffered interjection.
-spec switch(
    #{
        speaker := user | assistant,
        text := nonempty_binary(),
        start_ms := integer(),
        end_ms := integer()
    },
    state()
) -> {[update()], state()}.
switch(Fragment, State) ->
    Buffered = maybe_drop(State, null, Fragment),
    {First, New0} = finish_current(speaker_change, State),
    {Current, New1} =
        case Buffered of
            null -> new_turn(Fragment, New0);
            _ -> {append(Buffered, Fragment, false), New0}
        end,
    {Last, New} = emit_current(New1#{current := Current, buffered := null}),
    {First ++ Last, New}.

%% Assign the next turn identifier and initial timestamps.
-spec new_turn(fragment(), state()) -> {map(), state()}.
new_turn(Fragment, #{prefix := Prefix, next := Next} = State) ->
    {
        Fragment#{
            id => <<Prefix/binary, "_", (integer_to_binary(Next))/binary>>,
            previous_id => null,
            emitted => false,
            can_drop => true
        },
        State#{next := Next + 1}
    }.

%% Extend a turn with another fragment and update its end time.
-spec append(map(), fragment(), boolean()) -> map().
append(Turn, Fragment, Separate) ->
    Text = maps:get(text, Turn),
    Delta = maps:get(text, Fragment),
    Gap =
        case
            Separate andalso Text =/= <<>> andalso Delta =/= <<>> andalso
                letter_or_number(lists:last(unicode:characters_to_list(Text))) andalso
                letter_or_number(hd(unicode:characters_to_list(Delta)))
        of
            true -> <<" ">>;
            false -> <<>>
        end,
    Turn#{
        text := <<Text/binary, Gap/binary, Delta/binary>>,
        end_ms := max(maps:get(end_ms, Turn), maps:get(end_ms, Fragment))
    }.

%% Hold a possible acknowledgment until its role is clear.
-spec buffer(fragment(), boolean() | unchanged, state()) -> state().
buffer(Fragment, CanDrop, State) ->
    {Turn, New} =
        case maps:get(buffered, State) of
            null -> new_turn(Fragment, State);
            Existing -> {append(Existing, Fragment, false), State}
        end,
    Buffered =
        case CanDrop of
            unchanged -> Turn;
            _ -> Turn#{can_drop := CanDrop}
        end,
    New#{buffered := Buffered}.

%% Promote a buffered fragment to an active turn.
-spec promote(state()) -> {[update()], state()}.
promote(#{buffered := null} = State) ->
    {[], State};
promote(#{buffered := Buffered} = State) ->
    {First, New0} = finish_current(speaker_change, State),
    {Last, New} = emit_current(New0#{current := Buffered, buffered := null}),
    {First ++ Last, New}.

%% Finish the current turn if one is active.
-spec finish_current(atom(), state()) -> {[update()], state()}.
finish_current(_, #{current := null} = State) ->
    {[], State};
finish_current(Reason, #{current := Current} = State) ->
    finish_turn(Current, Reason, State#{current := null}).

%% Emit the terminal update and record the last speaking interval.
-spec finish_turn(map(), atom(), state()) -> {[update()], state()}.
finish_turn(Turn, Reason, State) ->
    New =
        case maps:get(speaker, Turn) of
            assistant -> State#{last_assistant_end := maps:get(end_ms, Turn)};
            user -> State
        end,
    Events =
        case maps:get(emitted, Turn) of
            true -> [#{<<"segment">> => snapshot(Turn), <<"reason">> => atom_to_binary(Reason)}];
            false -> []
        end,
    {Events, New}.

%% Produce an update for the active turn when available.
-spec emit_current(state()) -> {[#{binary() => binary() | integer() | null}], state()}.
emit_current(#{current := Current} = State) ->
    {Turn, Events, New} = emit_turn(Current, State),
    {Events, New#{current := Turn}}.

%% Record the current turn snapshot as an emitted update.
-spec emit_turn(map(), state()) -> {map(), [update()], state()}.
emit_turn(#{text := <<>>} = Turn, State) ->
    {Turn, [], State};
emit_turn(Turn, State) ->
    {Current, New} =
        case maps:get(emitted, Turn) of
            true ->
                {Turn, State};
            false ->
                {Turn#{previous_id := maps:get(last_id, State), emitted := true}, State#{
                    last_id := maps:get(id, Turn)
                }}
        end,
    {Current, [snapshot(Current)], New}.

%% Project turn data into the public transcript update.
-spec snapshot(map()) -> update().
snapshot(Turn) ->
    maps:from_list([
        {
            atom_to_binary(Key),
            case Key of
                speaker -> atom_to_binary(maps:get(Key, Turn));
                _ -> maps:get(Key, Turn)
            end
        }
     || Key <- [id, previous_id, speaker, text, start_ms, end_ms]
    ]).

%% Check whether a short utterance could be a backchannel.
-spec might_be_backchannel(state()) -> boolean().
might_be_backchannel(
    #{
        current := #{speaker := user},
        buffered := #{speaker := assistant, start_ms := Start, end_ms := End}
    } = State
) ->
    End - Start < option(backchannel_max_duration_ms, State);
might_be_backchannel(_) ->
    false.

%% Determine whether the user continued after an interjection.
-spec user_continued(state()) -> boolean().
user_continued(State) ->
    might_be_backchannel(State) andalso maps:get(can_drop, maps:get(buffered, State)) andalso
        maps:get(end_ms, maps:get(current, State)) > maps:get(end_ms, maps:get(buffered, State)).

%% Check whether the assistant spoke within the isolation window.
-spec recent_assistant(state()) -> boolean().
recent_assistant(
    #{current := Current, buffered := Buffered, last_assistant_end := End} = State
) when is_map(Current), is_map(Buffered), is_number(End) ->
    maps:get(start_ms, Buffered) - End < option(backchannel_isolation_ms, State) andalso
        maps:get(start_ms, Buffered) =< maps:get(start_ms, Current);
recent_assistant(_) ->
    false.

%% Decide whether to retain a candidate backchannel.
-spec keep_backchannel(state(), integer()) -> boolean().
keep_backchannel(State, Time) ->
    might_be_backchannel(State) andalso maps:get(can_drop, maps:get(buffered, State)) andalso
        not user_continued(State) andalso not recent_assistant(State) andalso
        Time <
            maps:get(end_ms, maps:get(buffered, State)) + option(backchannel_isolation_ms, State).

%% Resolve a pending acknowledgment against the next turn.
-spec maybe_drop(state(), integer() | null, null | fragment()) -> null | map().
maybe_drop(State, Time, Next) ->
    Buffered = maps:get(buffered, State),
    case might_be_backchannel(State) of
        false ->
            Buffered;
        true ->
            case user_continued(State) of
                true ->
                    null;
                false ->
                    KeepNext =
                        is_map(Next) andalso
                            maps:get(start_ms, Next) - maps:get(end_ms, Buffered) <
                                option(backchannel_isolation_ms, State),
                    KeepTime =
                        Next =:= null andalso
                            (Time =:= null orelse
                                Time <
                                    maps:get(end_ms, Buffered) +
                                        option(backchannel_isolation_ms, State)),
                    case
                        recent_assistant(State) orelse KeepNext orelse KeepTime orelse
                            not maps:get(can_drop, Buffered)
                    of
                        true -> Buffered;
                        false -> null
                    end
            end
    end.

%% Check whether the acknowledgment forms an independent turn.
-spec standalone_ack(fragment(), null | map(), state()) -> boolean().
standalone_ack(Fragment, Previous, State) ->
    {Start, Text} =
        case Previous of
            null -> {maps:get(start_ms, Fragment), <<>>};
            _ -> {maps:get(start_ms, Previous), maps:get(text, Previous)}
        end,
    maps:get(end_ms, Fragment) - Start < option(backchannel_max_duration_ms, State) andalso
        lists:member(
            normalize(<<Text/binary, (maps:get(text, Fragment))/binary>>), acknowledgments(State)
        ).

%% Match a short turn against the configured acknowledgment rules.
-spec possible_ack(fragment(), state()) -> boolean().
possible_ack(Fragment, State) ->
    Buffered = maps:get(buffered, State),
    {Start, Prefix} =
        case Buffered of
            null -> {maps:get(start_ms, Fragment), <<>>};
            _ -> {maps:get(start_ms, Buffered), maps:get(text, Buffered)}
        end,
    Text = normalize(<<Prefix/binary, (maps:get(text, Fragment))/binary>>),
    maps:get(end_ms, Fragment) - Start < option(backchannel_max_duration_ms, State) andalso
        Text =/= <<>> andalso
        lists:any(
            fun(Ack) ->
                byte_size(Ack) >= byte_size(Text) andalso
                    binary:part(Ack, 0, byte_size(Text)) =:= Text
            end,
            acknowledgments(State)
        ).

%% Combine built-in and configured acknowledgment vocabulary.
-spec acknowledgments(state()) -> nonempty_list(binary()).
acknowledgments(State) ->
    [
        <<"aha">>,
        <<"alright">>,
        <<"gotcha">>,
        <<"hm">>,
        <<"hmm">>,
        <<"mhm">>,
        <<"mm">>,
        <<"mm hmm">>,
        <<"okay">>,
        <<"ok">>,
        <<"right">>,
        <<"sure">>,
        <<"uh huh">>,
        <<"yeah">>,
        <<"yep">>,
        <<"yes">>
    ] ++
        [
            Value
         || Phrase <- option(additional_acknowledgments, State),
            Value <- [normalize(Phrase)],
            Value =/= <<>>
        ].

%% Normalize transcript text for acknowledgment matching.
-spec normalize(binary()) -> binary().
normalize(Text) ->
    Characters = string:lowercase(
        unicode:characters_to_list(binary:replace(Text, <<"-">>, <<" ">>, [global]))
    ),
    Whitespace = [
        9,
        10,
        11,
        12,
        13,
        32,
        160,
        5760,
        8192,
        8193,
        8194,
        8195,
        8196,
        8197,
        8198,
        8199,
        8200,
        8201,
        8202,
        8232,
        8233,
        8239,
        8287,
        12288,
        65279
    ],
    Trim = Whitespace ++ ".,!?;:\"'()[]{}",
    Stripped = trim(lists:reverse(trim(lists:reverse(Characters), Trim)), Trim),
    iolist_to_binary(
        lists:join(<<" ">>, [
            unicode:characters_to_binary(Part)
         || Part <- split_whitespace(Stripped, Whitespace, [], [])
        ])
    ).

%% Remove surrounding characters that do not contribute to a word.
-spec trim([char() | binary()], [char()]) -> [char() | binary()].
trim([Character | Rest], Set) ->
    case lists:member(Character, Set) of
        true -> trim(Rest, Set);
        false -> [Character | Rest]
    end;
trim([], _) ->
    [].
%% Split Unicode text into words while retaining character order.
-spec split_whitespace([binary() | char()], nonempty_list(1..16#10FFFF), [binary() | char()], [
    [binary() | char()]
]) -> [[binary() | char()]].
split_whitespace([], _, [], Parts) ->
    lists:reverse(Parts);
split_whitespace([], _, Current, Parts) ->
    lists:reverse([lists:reverse(Current) | Parts]);
split_whitespace([Character | Rest], Set, Current, Parts) ->
    case lists:member(Character, Set) of
        true when Current =:= [] -> split_whitespace(Rest, Set, [], Parts);
        true -> split_whitespace(Rest, Set, [], [lists:reverse(Current) | Parts]);
        false -> split_whitespace(Rest, Set, [Character | Current], Parts)
    end.

%% Recognize letters and numbers for acknowledgment comparison.
-spec letter_or_number(char()) -> boolean().
letter_or_number(Character) ->
    re:run(unicode:characters_to_binary([Character]), <<"^[\\p{L}\\p{N}]$">>, [
        unicode, {capture, none}
    ]) =:= match.
%% Check the transcript text encoding.
-spec valid_text(binary()) -> boolean().
valid_text(Value) -> is_binary(Value) andalso unicode:characters_to_binary(Value) =:= Value.
%% Require a speaker, text and a valid time interval.
-spec valid_fragment(map()) -> boolean().
valid_fragment(#{speaker := Speaker, text := Text, start_ms := Start, end_ms := End}) ->
    (Speaker =:= user orelse Speaker =:= assistant) andalso valid_text(Text) andalso
        is_integer(Start) andalso Start >= 0 andalso is_integer(End) andalso End >= Start;
valid_fragment(_) ->
    false.
%% Resolve a grouping option against its default.
-spec option(atom(), state()) -> non_neg_integer() | [binary()] | boolean().
option(Key, State) -> maps:get(Key, maps:get(options, State)).
%% Report invalid grouping input without echoing the transcript.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:264>>}}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid transcript grouping input">>}}.
