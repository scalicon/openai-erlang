%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_websocket_SUITE).

-moduledoc "Responses WebSocket immutable projections and lane/session lifecycle. Pinned expectations and controlled local peers, never model inference.".

-include_lib("stdlib/include/assert.hrl").

-export([
    all/0,
    accumulator_reference/1,
    session_routing/1,
    session_limits/1,
    session_waiters/1,
    session_recovery/1,
    lane_send_admission/1
]).

all() ->
    [
        accumulator_reference,
        session_routing,
        session_limits,
        session_waiters,
        session_recovery,
        lane_send_admission
    ].

-doc "A locally rejected oversized create never reaches the peer, preserves the previous immutable final and does not strand the lane's next create admission.".
lane_send_admission(_) ->
    with_session(#{}, fun(Connection, Session, Peer) ->
        {ok, Lane} = openai_responses_ws_session:lane(Session, <<"admission">>),
        send_events(Peer, [
            event(<<"response.created">>, <<"admission">>, #{
                <<"id">> => <<"resp_cached">>, <<"output">> => []
            }),
            event(<<"response.completed">>, <<"admission">>, #{
                <<"id">> => <<"resp_cached">>,
                <<"status">> => <<"completed">>,
                <<"output">> => []
            })
        ]),
        {ok, Cached} = openai_responses_ws_lane:get_final_response(Lane, 2000),
        Oversized = #{
            type => <<"response.create">>,
            model => <<"fixture-model">>,
            input => binary:copy(<<"x">>, 1048576)
        },
        {error, Rejected} = openai_responses_ws_lane:send(Lane, Oversized),
        ?assertEqual(body_too_large, maps:get(kind, Rejected)),
        ?assertNot(maps:is_key(unknown_frames, Rejected)),
        ?assertEqual({ok, Cached}, openai_responses_ws_lane:get_final_response(Lane, 0)),
        receive
            {fixture_ws, Peer, {text, _}} -> error(rejected_frame_reached_peer)
        after 0 -> ok
        end,
        ok = openai_responses_ws_lane:send(Lane, #{
            type => <<"response.create">>, model => <<"fixture-model">>
        }),
        receive
            {fixture_ws, Peer, {text, Sent}} ->
                ?assertEqual(<<"admission">>, maps:get(<<"stream_id">>, json:decode(Sent)))
        after 2000 -> error(next_create_not_sent)
        end,
        ?assertMatch(
            {error, #{kind := busy}},
            openai_responses_ws_lane:send(Lane, #{type => <<"response.create">>})
        ),
        ?assertMatch(
            {error, #{kind := timeout}}, openai_responses_ws_lane:get_final_response(Lane, 0)
        ),
        ?assertEqual(open, maps:get(stage, state(Connection)))
    end).

-doc "All93 pinned events: text/tool/rich progress, replacement and retired IDs, sparse annotations, terminal missing/null/empty outputs, failed/incomplete finals and sticky errors. No tool execution.".
accumulator_reference(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "pinned-accumulator.json")
    ),
    lists:foreach(
        fun(Steps) ->
            Initial = openai_responses_ws_accumulator:new(),
            Final = lists:foldl(fun accumulator_step/2, Initial, Steps),
            ?assertEqual(Initial, openai_responses_ws_accumulator:reset(Final))
        end,
        json:decode(Bytes)
    ).

accumulator_step(
    #{
        <<"event">> := Event,
        <<"outcome">> := Outcome,
        <<"snapshot">> := Snapshot,
        <<"detailed">> := Detailed,
        <<"final">> := Final
    },
    State
) ->
    {ActualOutcome, New} =
        case openai_responses_ws_accumulator:add_event(State, Event) of
            {ok, Value} -> {true, Value};
            {error, #{kind := _}, Value} -> {false, Value}
        end,
    ?assertEqual(Outcome =:= <<"ok">>, ActualOutcome),
    ?assertEqual(Snapshot, wire(openai_responses_ws_accumulator:snapshot(New))),
    ?assertEqual(Detailed, openai_responses_ws_accumulator:detailed_snapshot(New)),
    case Final of
        null ->
            ?assertMatch({error, _}, openai_responses_ws_accumulator:get_final_response(New));
        _ ->
            {ok, Response} = openai_responses_ws_accumulator:get_final_response(New),
            ?assertEqual(Final, openai_response:to_map(Response)),
            ?assertEqual({ok, Response}, openai_responses_ws_accumulator:get_final_response(New))
    end,
    New.

-doc "One physical reader routes two named lanes and default unknown-stream events; stream agreement, one in-flight create, failed/incomplete finals, successor generations and cached immutable responses.".
session_routing(_) ->
    with_session(#{}, fun(Connection, Session, Peer) ->
        ?assertMatch(
            {error, #{kind := busy}}, openai_responses_connection:recv_bytes(Connection, 0)
        ),
        ?assertMatch(
            {error, #{kind := busy}},
            openai_responses_ws_session:new(Connection, #{limits => limits()})
        ),
        {ok, Default} = openai_responses_ws_session:lane(Session),
        {ok, First} = openai_responses_ws_session:lane(Session, <<"first">>),
        {ok, Second} = openai_responses_ws_session:lane(Session, <<"second">>),
        Buffer = #{type => <<"content_part_buffer.delete">>, buffer_id => <<"obsolete">>},
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_responses_ws_lane:send(First, Buffer#{stream_id => <<"second">>})
        ),
        ok = openai_responses_ws_lane:send(First, Buffer),
        receive
            {fixture_ws, Peer, {text, BufferBytes}} ->
                ?assertEqual(<<"first">>, maps:get(<<"stream_id">>, json:decode(BufferBytes)))
        after 2000 -> error(no_buffer_frame)
        end,
        send_events(Peer, [
            #{
                <<"type">> => <<"error">>,
                <<"stream_id">> => <<"first">>,
                <<"error">> => #{<<"code">> => <<"buffer_not_found">>}
            }
        ]),
        ?assertMatch({ok, _}, openai_responses_ws_lane:recv(First, 2000)),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_responses_ws_session:lane(Session, <<"first">>)
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_responses_ws_session:lane(Session, <<"unsafe/path">>)
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_responses_ws_lane, close, Session)
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_responses_ws_session, close, First)
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_responses_ws_lane:send(
                First,
                #{type => <<"response.create">>, stream_id => <<"second">>}
            )
        ),
        ok = openai_responses_ws_lane:send(First, #{
            type => <<"response.create">>, model => <<"fixture-model">>
        }),
        ?assertMatch(
            {error, #{kind := busy}},
            openai_responses_ws_lane:send(First, #{type => <<"response.create">>})
        ),
        receive
            {fixture_ws, Peer, {text, Sent}} ->
                ?assertEqual(<<"first">>, maps:get(<<"stream_id">>, json:decode(Sent)))
        after 2000 -> error(no_create_frame)
        end,
        send_events(Peer, [
            event(<<"response.created">>, <<"first">>, #{
                <<"id">> => <<"resp_first">>, <<"output">> => []
            }),
            event(<<"response.created">>, <<"second">>, #{
                <<"id">> => <<"resp_second">>, <<"output">> => []
            }),
            event(<<"response.failed">>, <<"first">>, #{
                <<"id">> => <<"resp_first">>, <<"status">> => <<"failed">>, <<"output">> => []
            }),
            event(<<"response.incomplete">>, <<"second">>, #{
                <<"id">> => <<"resp_second">>, <<"status">> => <<"incomplete">>, <<"output">> => []
            }),
            #{<<"type">> => <<"future.event">>, <<"stream_id">> => <<"unregistered">>}
        ]),
        {ok, FirstFinal} = openai_responses_ws_lane:get_final_response(First, 2000),
        {ok, SecondFinal} = openai_responses_ws_lane:get_final_response(Second, 2000),
        ?assertEqual(<<"failed">>, maps:get(<<"status">>, openai_response:to_map(FirstFinal))),
        ?assertEqual(<<"incomplete">>, maps:get(<<"status">>, openai_response:to_map(SecondFinal))),
        ?assertEqual({ok, FirstFinal}, openai_responses_ws_lane:get_final_response(First, 0)),
        {ok, Unknown} = openai_responses_ws_lane:recv(Default, 2000),
        ?assertEqual(
            <<"unregistered">>, maps:get(<<"stream_id">>, openai_response:to_map(Unknown))
        ),
        NativeEvents = [null, 1, true, <<"native">>, [1, 2]],
        send_events(Peer, NativeEvents),
        lists:foreach(
            fun(Native) ->
                ?assertEqual({ok, Native}, openai_responses_ws_lane:recv(Default, 2000))
            end,
            NativeEvents
        ),
        send_events(Peer, [
            event(<<"response.created">>, <<"first">>, #{
                <<"id">> => <<"resp_successor">>, <<"output">> => []
            }),
            event(<<"response.completed">>, <<"first">>, #{
                <<"id">> => <<"resp_successor">>,
                <<"status">> => <<"completed">>,
                <<"output">> => []
            })
        ]),
        await_events(Connection, 2),
        {ok, Successor} = openai_responses_ws_lane:get_final_response(First, 2000),
        ?assertEqual(<<"resp_successor">>, maps:get(<<"id">>, openai_response:to_map(Successor))),
        ok = openai_responses_ws_lane:close(Second),
        ok = openai_responses_ws_lane:close(Second),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_responses_ws_session:lane(Session, <<"second">>)
        ),
        ok = openai_responses_ws_session:close(Session),
        ?assertEqual(<<"resp_first">>, maps:get(<<"id">>, openai_response:to_map(FirstFinal)))
    end).

-doc "Explicit local/global event and byte limits, isolated overflow, reserved capacity and response-accumulation budget; overflow closes only the agreed scope.".
session_limits(_) ->
    with_session(
        #{
            limits => (limits())#{max_lanes => 2, max_events_per_lane => 1},
            isolate_lane_overflow => true
        },
        fun(Connection, Session, Peer) ->
            {ok, Lane} = openai_responses_ws_session:lane(Session, <<"limited">>),
            ?assertMatch(
                {error, #{kind := capacity_exceeded}},
                openai_responses_ws_session:lane(Session, <<"third">>)
            ),
            send_events(Peer, [
                #{<<"type">> => <<"future.event">>, <<"stream_id">> => <<"limited">>},
                #{<<"type">> => <<"future.event">>, <<"stream_id">> => <<"limited">>}
            ]),
            await_lane_failure(Connection),
            ?assertMatch(
                {error, #{kind := capacity_exceeded}}, openai_responses_ws_lane:recv(Lane, 0)
            ),
            {ok, Default} = openai_responses_ws_session:lane(Session),
            send_events(Peer, [#{<<"type">> => <<"future.event">>}]),
            ?assertMatch({ok, _}, openai_responses_ws_lane:recv(Default, 2000))
        end
    ),
    with_session(#{limits => (limits())#{max_events => 1}}, fun(Connection, Session, Peer) ->
        {ok, Default} = openai_responses_ws_session:lane(Session),
        send_events(Peer, [#{<<"type">> => <<"future.event">>}, #{<<"type">> => <<"future.event">>}]),
        await_session_end(Connection),
        ?assertMatch({ok, _}, openai_responses_ws_lane:recv(Default, 0)),
        ?assertMatch(
            {error, #{kind := capacity_exceeded}}, openai_responses_ws_lane:recv(Default, 0)
        )
    end),
    with_session(#{limits => (limits())#{max_response_bytes => 1}}, fun(_, Session, Peer) ->
        {ok, Lane} = openai_responses_ws_session:lane(Session),
        send_events(Peer, [
            event(<<"response.created">>, null, #{<<"id">> => <<"resp_budget">>, <<"output">> => []})
        ]),
        ?assertMatch(
            {error, #{kind := capacity_exceeded}},
            openai_responses_ws_lane:get_final_response(Lane, 2000)
        )
    end).

-doc "Timeout leaves later data intact, waiter death removes only admission, overlapping readers fail busy, close releases waiting callers and confirms physical cleanup.".
session_waiters(_) ->
    with_session(#{}, fun(Connection, Session, Peer) ->
        {ok, Lane} = openai_responses_ws_session:lane(Session),
        ?assertMatch({error, #{kind := timeout}}, openai_responses_ws_lane:recv(Lane, 0)),
        Parent = self(),
        {Reader, Monitor} = spawn_monitor(fun() ->
            Parent ! {reader_result, openai_responses_ws_lane:recv(Lane, null)}
        end),
        await_waiters(Connection, 1),
        ?assertMatch({error, #{kind := busy}}, openai_responses_ws_lane:recv(Lane, 0)),
        exit(Reader, kill),
        receive
            {'DOWN', Monitor, process, Reader, killed} -> ok
        after 2000 -> error(reader_not_stopped)
        end,
        await_waiters(Connection, 0),
        send_events(Peer, [#{<<"type">> => <<"future.event">>, <<"value">> => <<"preserved">>}]),
        {ok, Event} = openai_responses_ws_lane:recv(Lane, 2000),
        ?assertEqual(<<"preserved">>, maps:get(<<"value">>, openai_response:to_map(Event))),
        {ClosingReader, ClosingMonitor} = spawn_monitor(fun() ->
            Parent ! {close_result, openai_responses_ws_lane:recv(Lane, null)}
        end),
        await_waiters(Connection, 1),
        ok = openai_responses_ws_session:close(Session),
        receive
            {close_result, {error, #{kind := closed}}} -> ok
        after 2000 -> error(waiter_not_released)
        end,
        receive
            {'DOWN', ClosingMonitor, process, ClosingReader, normal} -> ok
        after 2000 -> error(closing_reader_leaked)
        end,
        receive
            {reader_result, _} -> error(abandoned_reply)
        after 0 -> ok
        end
    end).

-doc "Recovery frees only old detached reservations, pins sends to the new physical socket and never replays prior frames or server state.".
session_recovery(_) ->
    with_session(
        #{limits => (limits())#{max_lanes => 2}},
        #{
            on_reconnecting => fun(_) -> null end,
            max_retries => 1,
            initial_delay_ms => 0,
            max_delay_ms => 0
        },
        fun(Connection, Session, Peer) ->
            {ok, OldLane} = openai_responses_ws_session:lane(Session, <<"reused">>),
            ok = openai_responses_ws_lane:close(OldLane),
            ?assertMatch(
                {error, #{kind := capacity_exceeded}},
                openai_responses_ws_session:lane(Session, <<"other">>)
            ),
            Peer ! {send, {close, 1012, <<"fixture recovery">>}},
            receive
                {fixture_ws, _, {request, _}} -> ok
            after 3000 -> error(no_recovery_handshake)
            end,
            NewPeer =
                receive
                    {fixture_ws, Ready, ready} -> Ready
                after 3000 -> error(no_recovery_peer)
                end,
            await(fun() -> maps:get(stage, state(Connection)) =:= open end),
            {ok, NewLane} = openai_responses_ws_session:lane(Session, <<"reused">>),
            ok = openai_responses_ws_lane:close(OldLane),
            ?assertMatch({error, #{kind := closed}}, openai_responses_ws_lane:recv(OldLane, 0)),
            receive
                {fixture_ws, NewPeer, {text, _}} -> error(replayed_frame)
            after 0 -> ok
            end,
            ok = openai_responses_ws_lane:send(NewLane, #{
                type => <<"response.create">>, model => <<"fixture-model">>
            }),
            receive
                {fixture_ws, NewPeer, {text, Bytes}} ->
                    ?assertEqual(<<"reused">>, maps:get(<<"stream_id">>, json:decode(Bytes)))
            after 2000 -> error(new_lane_not_sent)
            end
        end
    ).

limits() ->
    #{
        max_lanes => 4,
        max_events_per_lane => 32,
        max_events => 64,
        max_bytes_per_lane => 65536,
        max_bytes => 131072
    }.

event(Type, Stream, Response) ->
    #{<<"type">> => Type, <<"stream_id">> => Stream, <<"response">> => Response}.
send_events(Peer, Events) ->
    Peer ! {send_many, [{text, iolist_to_binary(json:encode(Event))} || Event <- Events]},
    ok.

with_session(Options, Check) -> with_session(Options, #{}, Check).

with_session(Options, ConnectionOptions, Check) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Fixture = openai_https_fixture:start(#{observer => self()}),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-responses-ws">>,
        trust_env => false,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    try
        {ok, Connection} = openai_responses:connect(Client, ConnectionOptions),
        receive
            {fixture_ws, _, {request, _}} -> ok
        after 2000 -> error(no_handshake)
        end,
        Peer =
            receive
                {fixture_ws, Handler, ready} -> Handler
            after 2000 -> error(no_peer)
            end,
        try
            {ok, Session} = openai_responses_ws_session:new(
                Connection, maps:merge(#{limits => limits()}, Options)
            ),
            try
                Check(Connection, Session, Peer)
            after
                ok = openai_responses_ws_session:close(Session)
            end
        after
            ok = openai_responses_connection:close(Connection)
        end
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

state(Connection) ->
    #{driver := Driver} = binary_to_term(term_to_binary(Connection), [safe]),
    sys:get_state(Driver).
await_events(Connection, Count) ->
    await(fun() ->
        {_, Router} = maps:get(response_session, state(Connection)),
        maps:get(events, Router) >= Count
    end).
await_waiters(Connection, Count) ->
    await(fun() -> map_size(maps:get(response_waiters, state(Connection))) =:= Count end).
await_session_end(Connection) ->
    await(fun() ->
        {_, Router} = maps:get(response_session, state(Connection)),
        maps:get(ended, Router)
    end).
await_lane_failure(Connection) ->
    await(fun() ->
        {_, Router} = maps:get(response_session, state(Connection)),
        lists:any(fun(#{error := Error}) -> is_map(Error) end, maps:values(maps:get(lanes, Router)))
    end).
await(Check) -> await(Check, erlang:monotonic_time(millisecond) + 2000).
await(Check, Deadline) ->
    case Check() of
        true ->
            ok;
        false ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            erlang:yield(),
            await(Check, Deadline)
    end.

wire(Map) when is_map(Map) ->
    maps:from_list([{key(Key), wire(Value)} || {Key, Value} <- maps:to_list(Map)]);
wire(List) when is_list(List) -> [wire(Value) || Value <- List];
wire(Tuple) when is_tuple(Tuple) -> [wire(Value) || Value <- tuple_to_list(Tuple)];
wire(Value) ->
    Value.

key(Key) when is_atom(Key) -> atom_to_binary(Key);
key(Key) -> Key.

%% Deliberate negative opaque-boundary calls must not pretend to be well typed.
boundary_call(Module, Method, Handle) -> erlang:apply(Module, Method, [Handle]).
