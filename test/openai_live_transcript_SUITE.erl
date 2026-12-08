%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_transcript_SUITE).

-moduledoc "Deterministic Live transcript projections, timing boundaries, duplicate IDs and immutable state; no audio, network or real clock.".

-include_lib("stdlib/include/assert.hrl").

-export([
    all/0,
    grouping_reference/1,
    state_reference/1,
    validation/1,
    callbacks/1,
    automatic_timers/1,
    owner_cleanup/1
]).

all() ->
    [grouping_reference, state_reference, validation, callbacks, automatic_timers, owner_cleanup].

-doc "Fixed seeded batches match the unmodified pinned pure grouping algorithm, including overlap, acknowledgments, silence, fractional deadlines and Unicode spacing.".
grouping_reference(Config) ->
    #{<<"grouping">> := Cases} = data(Config),
    lists:foreach(
        fun(#{<<"options">> := Options, <<"steps">> := Steps}) ->
            {ok, State} = openai_live_transcript_grouping:new(options(Options), <<"fixture">>),
            _ = lists:foldl(fun grouping_step/2, State, Steps)
        end,
        Cases
    ).

grouping_step(
    #{
        <<"action">> := Action,
        <<"expected">> := Expected,
        <<"deadline">> := Deadline,
        <<"speaker">> := Speaker
    },
    State
) ->
    {ok, Actual, New} =
        case maps:get(<<"method">>, Action) of
            <<"process">> ->
                openai_live_transcript_grouping:process(
                    State,
                    [fragment(Part) || Part <- maps:get(<<"fragments">>, Action)]
                );
            <<"advance">> ->
                openai_live_transcript_grouping:advance(
                    State,
                    maps:get(<<"time">>, Action),
                    maps:get(<<"incoming_user">>, Action, false)
                );
            <<"close">> ->
                openai_live_transcript_grouping:close(
                    State,
                    maps:get(<<"time">>, Action),
                    atom(maps:get(<<"reason">>, Action))
                )
        end,
    ?assertEqual(Expected, Actual),
    ?assertEqual(Deadline, openai_live_transcript_grouping:deadline(New)),
    ?assertEqual(Speaker, json_atom(openai_live_transcript_grouping:speaker(New))),
    New.

-doc "Public event projection matches pinned TranscriptState, duplicate filtering, 50ms overlap, source clock reset, immutable snapshots and finish.".
state_reference(Config) ->
    #{<<"state">> := Cases} = data(Config),
    lists:foreach(
        fun(#{<<"options">> := Options, <<"steps">> := Steps}) ->
            {ok, State} = openai_live_transcript_state:new(
                options(Options), fun() -> 0 end, <<"fixture">>
            ),
            _ = lists:foldl(fun state_step/2, State, Steps)
        end,
        Cases
    ).

state_step(#{<<"action">> := Action, <<"expected">> := Expected, <<"delay">> := Delay}, State) ->
    Now = maps:get(<<"now">>, Action),
    {ok, Actual, New} =
        case maps:get(<<"method">>, Action) of
            <<"push">> ->
                openai_live_transcript_state:push(State, maps:get(<<"event">>, Action), Now);
            <<"tick">> ->
                openai_live_transcript_state:tick(State, Now);
            <<"finish">> ->
                openai_live_transcript_state:finish(
                    State, atom(maps:get(<<"reason">>, Action)), Now
                )
        end,
    ?assertEqual(
        Expected,
        case Actual of
            ignored -> null;
            _ -> Actual
        end
    ),
    ?assertEqual(Delay, openai_live_transcript_state:delay(New, Now)),
    New.

-doc "Invalid options and consumed transcript intervals fail safely without changing the original state; unknown and empty events are harmless, closed state rejects push.".
validation(_) ->
    lists:foreach(
        fun(Options) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_live_transcript_grouping:new(Options, <<"fixture">>)
            )
        end,
        [
            #{assistant_silence_ms => -1},
            #{min_turn_separation_ms => true},
            #{unknown => 1},
            #{additional_acknowledgments => [<<255>>]}
        ]
    ),
    {ok, State} = openai_live_transcript_state:new(#{}, fun() -> 0 end),
    Event = #{
        <<"type">> => <<"session.input_transcript.delta">>,
        <<"event_id">> => <<"valid">>,
        <<"delta">> => <<"hello">>,
        <<"start_ms">> => 0,
        <<"end_ms">> => 1
    },
    lists:foreach(
        fun(Bad) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}}, openai_live_transcript_state:push(State, Bad)
            ),
            ?assertEqual(null, openai_live_transcript_state:delay(State))
        end,
        [
            Event#{<<"start_ms">> => true},
            Event#{<<"end_ms">> => -1},
            Event#{<<"start_ms">> => 0.5},
            Event#{<<"end_ms">> => 9007199254740992},
            Event#{<<"delta">> => <<255>>},
            Event#{<<"event_id">> => <<>>}
        ]
    ),
    {ok, ignored, State} = openai_live_transcript_state:push(State, #{<<"type">> => <<"unrelated">>}),
    {ok, [], New} = openai_live_transcript_state:push(State, Event),
    {ok, ignored, New} = openai_live_transcript_state:push(New, Event),
    {ok, _, Closed} = openai_live_transcript_state:finish(New, manual),
    ?assertMatch({error, #{kind := closed}}, openai_live_transcript_state:push(Closed, Event)),
    ?assertMatch({ok, [], Closed}, openai_live_transcript_state:finish(Closed, manual)).

-doc "Duplicate/once/off handlers, reentrant close and immutable snapshots drain outside the owner lock; callback errors return safely without logging callback data.".
callbacks(_) ->
    {ok, _} = application:ensure_all_started(openai),
    Parent = self(),
    {ok, Grouper} = openai_transcript_grouper:new(),
    Handler = fun(Update) -> Parent ! {snapshot, Update} end,
    Reentrant = fun(_) ->
        ok = openai_transcript_grouper:close(Grouper),
        Parent ! once_called
    end,
    try
        ok = openai_transcript_grouper:on(Grouper, 'segment.updated', Handler),
        ok = openai_transcript_grouper:on(Grouper, 'segment.updated', Handler),
        ok = openai_transcript_grouper:off(Grouper, 'segment.updated', Handler),
        ok = openai_transcript_grouper:once(Grouper, 'segment.updated', Reentrant),
        ok = openai_transcript_grouper:on(Grouper, 'segment.closed', Handler),
        ok = openai_transcript_grouper:push(Grouper, event(<<"first">>, user)),
        ok = openai_transcript_grouper:close(Grouper),
        Snapshot =
            receive
                {snapshot, First} -> First
            after 2000 -> error(no_snapshot)
            end,
        receive
            once_called -> ok
        after 2000 -> error(no_once_callback)
        end,
        receive
            {snapshot, #{<<"segment">> := Snapshot, <<"reason">> := <<"manual">>}} -> ok
        after 2000 -> error(no_final_snapshot)
        end,
        receive
            once_called -> error(repeated_once)
        after 0 -> ok
        end,
        ?assertEqual(<<"hello">>, maps:get(<<"text">>, Snapshot)),
        ok = openai_transcript_grouper:close(Grouper),
        ?assertMatch(
            {error, #{kind := closed}},
            openai_transcript_grouper:push(Grouper, event(<<"later">>, user))
        )
    after
        ok = openai_transcript_grouper:close(Grouper)
    end,
    {ok, Failing} = openai_transcript_grouper:new(),
    ok = openai_transcript_grouper:on(Failing, 'segment.updated', fun(Event) ->
        %% The fixture delivers a map; this application validation must fail.
        true = is_atom(Event),
        ok
    end),
    ok = openai_transcript_grouper:push(Failing, event(<<"failed">>, user)),
    ?assertMatch({error, #{kind := callback_failed}}, openai_transcript_grouper:close(Failing)),
    ok = openai_transcript_grouper:close(Failing).

-doc "A real bounded inactivity timer closes an assistant display segment without another push; timers dispatch sequentially and close confirms actor cleanup.".
automatic_timers(_) ->
    {ok, _} = application:ensure_all_started(openai),
    Parent = self(),
    {ok, Grouper} = openai_transcript_grouper:new(#{assistant_silence_ms => 0}),
    Driver = driver(Grouper),
    Monitor = monitor(process, Driver),
    try
        ok = openai_transcript_grouper:on(Grouper, 'segment.closed', fun(Update) ->
            Parent ! {timed, Update}
        end),
        ok = openai_transcript_grouper:push(Grouper, event(<<"timed">>, assistant)),
        receive
            {timed, #{<<"reason">> := <<"inactivity">>}} -> ok
        after 2000 -> error(no_inactivity)
        end,
        ok = openai_transcript_grouper:close(Grouper),
        receive
            {'DOWN', Monitor, process, Driver, normal} -> ok
        after 2000 -> error(timer_owner_leaked)
        end
    after
        _ = demonitor(Monitor, [flush]),
        ok = openai_transcript_grouper:close(Grouper)
    end.

-doc "The standalone grouper follows creator death, releases its timer and dispatcher, and never closes or reconnects any transport.".
owner_cleanup(_) ->
    {ok, _} = application:ensure_all_started(openai),
    Parent = self(),
    {Owner, OwnerMonitor} = spawn_monitor(fun() ->
        {ok, Grouper} = openai_transcript_grouper:new(),
        ok = openai_transcript_grouper:push(Grouper, event(<<"owned">>, assistant)),
        Parent ! {owned_grouper, Grouper},
        receive
            finish -> ok
        end
    end),
    Grouper =
        receive
            {owned_grouper, Handle} -> Handle
        after 2000 -> error(no_grouper)
        end,
    Driver = driver(Grouper),
    Monitor = monitor(process, Driver),
    Owner ! finish,
    receive
        {'DOWN', OwnerMonitor, process, Owner, normal} -> ok
    after 2000 -> error(owner_leaked)
    end,
    receive
        {'DOWN', Monitor, process, Driver, normal} -> ok
    after 2000 -> error(grouper_leaked)
    end,
    ok = openai_transcript_grouper:close(Grouper).

event(ID, Speaker) ->
    Type =
        case Speaker of
            user -> <<"session.input_transcript.delta">>;
            assistant -> <<"session.output_transcript.delta">>
        end,
    #{
        <<"type">> => Type,
        <<"event_id">> => ID,
        <<"delta">> => <<"hello">>,
        <<"start_ms">> => 0,
        <<"end_ms">> => 1
    }.

driver(Grouper) ->
    #{driver := Driver} = binary_to_term(term_to_binary(Grouper), [safe]),
    Driver.

data(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "pinned-algorithms.json")
    ),
    json:decode(Bytes).

options(Options) -> maps:from_list([{atom(Key), Value} || {Key, Value} <- maps:to_list(Options)]).

fragment(#{
    <<"speaker">> := Speaker, <<"text">> := Text, <<"start_ms">> := Start, <<"end_ms">> := End
}) ->
    #{speaker => atom(Speaker), text => Text, start_ms => Start, end_ms => End}.

atom(<<"min_turn_separation_ms">>) -> min_turn_separation_ms;
atom(<<"assistant_silence_ms">>) -> assistant_silence_ms;
atom(<<"backchannel_max_duration_ms">>) -> backchannel_max_duration_ms;
atom(<<"backchannel_isolation_ms">>) -> backchannel_isolation_ms;
atom(<<"additional_acknowledgments">>) -> additional_acknowledgments;
atom(<<"user">>) -> user;
atom(<<"assistant">>) -> assistant;
atom(<<"manual">>) -> manual;
atom(<<"session_closed">>) -> session_closed.
json_atom(null) -> null;
json_atom(Value) -> atom_to_binary(Value).
