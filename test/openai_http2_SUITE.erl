%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_http2_SUITE).

-moduledoc "Opt-in HTTP/2 stream sharing and independent cleanup against local TLS peers; fake credentials only.".

-include_lib("stdlib/include/assert.hrl").

-export([goaway_draining/1, settings_queue/1]).
-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([concurrent_streams/1, body_release_neighbor/1, owner_death_neighbor/1]).

all() ->
    [
        concurrent_streams,
        body_release_neighbor,
        owner_death_neighbor,
        goaway_draining,
        settings_queue
    ].

suite() -> [{timetrap, {seconds, 30}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) -> ok = application:stop(openai).

-doc "Two simultaneously held requests share one verified HTTP/2 connection under a one-connection budget, and release independent request slots.".
concurrent_streams(_) ->
    with_client(fun(Client, Coordinator) ->
        First = request(Client, <<"/hold">>),
        {FirstPeer, Connection} = observed(<<"/v1/hold">>),
        settings(Coordinator),
        Second = request(Client, <<"/hold">>),
        {SecondPeer, Connection} = observed(<<"/v1/hold">>),
        ?assertNotEqual(FirstPeer, SecondPeer),
        ?assertEqual(1, map_size(maps:get(connections, sys:get_state(Coordinator)))),
        FirstPeer ! release,
        ?assertEqual({ok, <<"released">>}, result(First)),
        ?assert(is_process_alive(Connection)),
        SecondPeer ! release,
        ?assertEqual({ok, <<"released">>}, result(Second)),
        ?assertEqual(
            {ok, <<>>}, buffered(openai:get(Client, <<"/ok">>, #{response_mode => binary}))
        )
    end).

-doc "Releasing an unread Body sends a per-stream cancellation and preserves a neighboring held request on the same connection.".
body_release_neighbor(_) ->
    with_client(fun(Client, Coordinator) ->
        {ok, ResponseBody} = openai:get(Client, <<"/chunks">>, #{response_mode => {body, binary}}),
        {_, Connection} = observed(<<"/v1/chunks">>),
        receive
            {fixture_stream, _} -> ok
        after 2000 -> error(no_body_stream)
        end,
        settings(Coordinator),
        Neighbor = request(Client, <<"/hold">>),
        {Peer, Connection} = observed(<<"/v1/hold">>),
        ok = openai_body:release(ResponseBody),
        ?assert(is_process_alive(Connection)),
        Peer ! release,
        ?assertEqual({ok, <<"released">>}, result(Neighbor)),
        ?assertEqual(
            {ok, <<>>}, buffered(openai:get(Client, <<"/ok">>, #{response_mode => binary}))
        )
    end).

-doc "Death of a request owner cancels only its registered stream, retaining its neighboring stream and admission for a subsequent request.".
owner_death_neighbor(_) ->
    with_client(fun(Client, Coordinator) ->
        {Owner, Monitor, _} = request(Client, <<"/hold">>),
        {_, Connection} = observed(<<"/v1/hold">>),
        settings(Coordinator),
        Second = request(Client, <<"/hold">>),
        {Peer, Connection} = observed(<<"/v1/hold">>),
        exit(Owner, kill),
        receive
            {'DOWN', Monitor, process, Owner, killed} -> ok
        after 2000 -> error(owner_alive)
        end,
        ?assert(is_process_alive(Connection)),
        Peer ! release,
        ?assertEqual({ok, <<"released">>}, result(Second)),
        ?assertEqual(
            {ok, <<>>}, buffered(openai:get(Client, <<"/ok">>, #{response_mode => binary}))
        )
    end).

with_client(Check) ->
    Fixture = openai_https_fixture:start(#{observer => self()}),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        protocols => [http2, http],
        max_retries => 0,
        timeout => 3000,
        transport_limits => #{max_requests => 3, max_connections => 1},
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    {ok, Coordinator, _, _} = openai_client:http_target(Client),
    try
        Check(Client, Coordinator)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

request(Client, Path) ->
    Parent = self(),
    Ref = make_ref(),
    {Worker, Monitor} = spawn_monitor(fun() ->
        Parent ! {Ref, openai:get(Client, Path, #{response_mode => binary})}
    end),
    {Worker, Monitor, Ref}.

result({Worker, Monitor, Ref}) ->
    receive
        {Ref, Result} ->
            receive
                {'DOWN', Monitor, process, Worker, normal} -> buffered(Result)
            after 2000 -> error(worker_alive)
            end
    after 4000 -> error(missing_result)
    end.

observed(Path) ->
    receive
        {fixture_request, Peer, #{path := Path, connection := Connection, version := 'HTTP/2'}} ->
            {Peer, Connection}
    after 2000 -> error({missing_request, Path})
    end.

settings(Coordinator) -> settings(Coordinator, erlang:monotonic_time(millisecond) + 2000).

settings(Coordinator, Deadline) ->
    [Entry] = maps:values(maps:get(connections, sys:get_state(Coordinator))),
    case maps:is_key(peer_stream_limit, Entry) of
        true ->
            ok;
        false ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            receive
            after 1 -> settings(Coordinator, Deadline)
            end
    end.

buffered({ok, Response}) -> openai_response:read(Response);
buffered(Error) -> Error.

-doc "After the peer acknowledges processing GOAWAY, Gun rejects a new reservation without a new wire stream or replay; the prior stream completes and the physical entry drains.".
goaway_draining(_) ->
    Fixture = openai_https_fixture:start(),
    {ok, Listen} = ssl:listen(0, [
        {ip, {127, 0, 0, 1}},
        binary,
        {active, false},
        {alpn_preferred_protocols, [<<"h2">>]}
        | maps:get(tls, Fixture)
    ]),
    {ok, {_, Port}} = ssl:sockname(Listen),
    Parent = self(),
    {Peer, PeerMonitor} = spawn_monitor(fun() ->
        {ok, Socket0} = ssl:transport_accept(Listen, 3000),
        {ok, Socket} = ssl:handshake(Socket0, 3000),
        try
            {ok, <<"PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n">>} = ssl:recv(Socket, 24, 3000),
            ok = ssl:send(Socket, cow_http2:settings(#{max_concurrent_streams => 2})),
            peer_loop(Socket, Parent, <<>>)
        after
            ssl:close(Socket)
        end
    end),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        protocols => [http2, http],
        max_retries => 0,
        timeout => 3000,
        base_url => iolist_to_binary(["https://localhost:", integer_to_list(Port), "/v1"]),
        transport_limits => #{max_requests => 3, max_connections => 1},
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    {ok, Coordinator, _, _} = openai_client:http_target(Client),
    try
        First = request(Client, <<"/first">>),
        Stream = peer_headers(Peer),
        settings(Coordinator),
        Peer ! {goaway, Stream},
        %% Receiving Gun's GOAWAY proves the peer's frame has been processed,
        %% not merely sent. The receive loop finishes before Gun handles casts.
        receive
            {peer_goaway, Peer} -> ok
        after 2000 -> error(no_goaway_ack)
        end,
        ?assertMatch(
            {error, #{kind := connection_error}},
            result(request(Client, <<"/after-goaway">>))
        ),
        Peer ! {reply, Stream},
        ?assertEqual({ok, <<"done">>}, result(First)),
        %% Stream completion can precede the coordinator's worker and Gun DOWNs.
        await_retirement(Coordinator, erlang:monotonic_time(millisecond) + 2000),
        receive
            {peer_headers, Peer, _} -> error(new_stream_after_goaway)
        after 0 -> ok
        end,
        %% A different permitted origin can now take the one physical slot.
        {ok, Copy} = openai:copy(Client, #{base_url => <<(maps:get(url, Fixture))/binary, "v1">>}),
        ?assertEqual({ok, <<>>}, buffered(openai:get(Copy, <<"/ok">>, #{response_mode => binary})))
    after
        ok = openai:close(Client),
        Peer ! stop,
        _ = ssl:close(Listen),
        receive
            {'DOWN', PeerMonitor, process, Peer, normal} -> ok
        after 2000 -> error(peer_cleanup_failed)
        end,
        ok = openai_https_fixture:stop(Fixture)
    end.

await_retirement(Coordinator, Deadline) ->
    Remaining = Deadline - erlang:monotonic_time(millisecond),
    case Remaining > 0 of
        false ->
            error(connection_not_retired);
        true ->
            #{connections := Entries} = sys:get_state(Coordinator, Remaining),
            case map_size(Entries) of
                0 -> ok;
                1 -> await_retirement(Coordinator, Deadline)
            end
    end.

peer_headers(Peer) ->
    receive
        {peer_headers, Peer, Stream} -> Stream
    after 3000 -> error(no_peer_headers)
    end.

peer_loop(Socket, Parent, Buffer) ->
    ok = ssl:setopts(Socket, [{active, once}]),
    receive
        {ssl, Socket, Bytes} ->
            Rest = peer_frames(Socket, Parent, <<Buffer/binary, Bytes/binary>>),
            peer_loop(Socket, Parent, Rest);
        {settings, Limit} ->
            ok = ssl:send(Socket, cow_http2:settings(#{max_concurrent_streams => Limit})),
            peer_loop(Socket, Parent, Buffer);
        {goaway, Stream} ->
            ok = ssl:send(Socket, cow_http2:goaway(Stream, no_error, <<>>)),
            peer_loop(Socket, Parent, Buffer);
        {reply, Stream} ->
            {Headers, _} = cow_hpack:encode([{<<":status">>, <<"200">>}]),
            ok = ssl:send(Socket, [
                cow_http2:headers(Stream, nofin, Headers),
                cow_http2:data(Stream, fin, <<"done">>)
            ]),
            peer_loop(Socket, Parent, Buffer);
        {ssl_closed, Socket} ->
            ok;
        stop ->
            ok
    after 5000 -> error(peer_deadline)
    end.

peer_frames(Socket, Parent, Buffer) ->
    case cow_http2:parse(Buffer) of
        more ->
            Buffer;
        {ok, Frame, Rest} ->
            _ =
                case Frame of
                    {settings, _} -> ok = ssl:send(Socket, cow_http2:settings_ack());
                    settings_ack -> Parent ! {peer_settings_ack, self()};
                    {headers, Stream, _, _, _} -> Parent ! {peer_headers, self(), Stream};
                    {goaway, _, _, _} -> Parent ! {peer_goaway, self()};
                    _ -> ok
                end,
            peer_frames(Socket, Parent, Rest)
    end.

-doc "Peer SETTINGS reductions, including zero, stop new wire streams while active work completes. Finite queued admissions are FIFO and overflow remains distinct from capacity exhaustion.".
settings_queue(_) ->
    Fixture = openai_https_fixture:start(),
    Parent = self(),
    {ok, Listen} = ssl:listen(0, [
        {ip, {127, 0, 0, 1}},
        binary,
        {active, false},
        {alpn_preferred_protocols, [<<"h2">>]}
        | maps:get(tls, Fixture)
    ]),
    {ok, {_, Port}} = ssl:sockname(Listen),
    {Peer, Monitor} = spawn_monitor(fun() ->
        {ok, Socket0} = ssl:transport_accept(Listen, 3000),
        {ok, Socket} = ssl:handshake(Socket0, 3000),
        try
            {ok, <<"PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n">>} = ssl:recv(Socket, 24, 3000),
            ok = ssl:send(Socket, cow_http2:settings(#{max_concurrent_streams => 2})),
            peer_loop(Socket, Parent, <<>>)
        after
            ssl:close(Socket)
        end
    end),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        protocols => [http2, http],
        max_retries => 0,
        timeout => 3000,
        base_url => iolist_to_binary(["https://localhost:", integer_to_list(Port), "/v1"]),
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        transport_limits => #{
            max_requests => 5, max_connections => 1, pool_wait => true, max_waiters => 2
        }
    }),
    {ok, Coordinator, _, _} = openai_client:http_target(Client),
    try
        First = request(Client, <<"/first">>),
        FirstStream = peer_headers(Peer),
        settings_ack(Peer),
        await_limit(Coordinator, 2, erlang:monotonic_time(millisecond) + 2000),
        Peer ! {settings, 0},
        settings_ack(Peer),
        await_limit(Coordinator, 0, erlang:monotonic_time(millisecond) + 2000),
        Second = request(Client, <<"/second">>),
        await_waiters(Coordinator, 1),
        Third = request(Client, <<"/third">>),
        await_waiters(Coordinator, 2),
        ?assertMatch({error, #{kind := pool_queue_full}}, result(request(Client, <<"/overflow">>))),
        Peer ! {settings, 1},
        settings_ack(Peer),
        await_limit(Coordinator, 1, erlang:monotonic_time(millisecond) + 2000),
        receive
            {peer_headers, Peer, _} -> error(stream_above_settings_limit)
        after 0 -> ok
        end,
        Peer ! {reply, FirstStream},
        ?assertEqual({ok, <<"done">>}, result(First)),
        SecondStream = peer_headers(Peer),
        Peer ! {reply, SecondStream},
        ?assertEqual({ok, <<"done">>}, result(Second)),
        ThirdStream = peer_headers(Peer),
        ?assert(ThirdStream > SecondStream),
        Peer ! {reply, ThirdStream},
        ?assertEqual({ok, <<"done">>}, result(Third))
    after
        ok = openai:close(Client),
        Peer ! stop,
        _ = ssl:close(Listen),
        receive
            {'DOWN', Monitor, process, Peer, normal} -> ok
        after 2000 -> error(peer_alive)
        end,
        ok = openai_https_fixture:stop(Fixture)
    end.

settings_ack(Peer) ->
    receive
        {peer_settings_ack, Peer} -> ok
    after 2000 -> error(no_settings_ack)
    end.

await_limit(Coordinator, Expected, Deadline) ->
    [Entry] = maps:values(maps:get(connections, sys:get_state(Coordinator))),
    case maps:get(peer_stream_limit, Entry, undefined) of
        Expected ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            receive
            after 1 -> await_limit(Coordinator, Expected, Deadline)
            end
    end.

await_waiters(Coordinator, Count) ->
    await_waiters(Coordinator, Count, erlang:monotonic_time(millisecond) + 2000).

await_waiters(Coordinator, Count, Deadline) ->
    case length(maps:get(pool_waiters, sys:get_state(Coordinator))) of
        Count ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            receive
            after 1 -> await_waiters(Coordinator, Count, Deadline)
            end
    end.
