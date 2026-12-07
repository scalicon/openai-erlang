%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_write_budget_SUITE).

-moduledoc "Real local TCP backpressure behind direct TLS or CONNECT; the peer stops reading instead of suspending SDK processes.".

-include_lib("stdlib/include/assert.hrl").

-export([
    all/0,
    suite/0,
    init_per_testcase/2,
    end_per_testcase/2,
    direct_tls/1,
    connect_tls/1,
    direct_cancel/1,
    connect_cancel/1,
    direct_close/1,
    connect_close/1
]).

all() -> [direct_tls, connect_tls, direct_cancel, connect_cancel, direct_close, connect_close].

suite() -> [{timetrap, {seconds, 30}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) -> ok = application:stop(openai).

-doc "A non-reading local TLS peer blocks a large write; the phase timeout must autonomously release Gun, its worker and every TLS socket process before peer teardown.".
direct_tls(_) -> blocked({direct, timeout}).

-doc "The same application write stalls behind a local CONNECT proxy; cleanup is asserted before the proxy or non-reading target is stopped.".
connect_tls(_) -> blocked({connect, timeout}).

-doc "Null write/total budgets remain pending until caller death, which autonomously releases direct TLS resources.".
direct_cancel(_) -> blocked({direct, cancel}).

-doc "Caller death releases a blocked CONNECT transport with null write/total budgets.".
connect_cancel(_) -> blocked({connect, cancel}).

-doc "Client close interrupts a blocked direct TLS upload and confirms cleanup.".
direct_close(_) -> blocked({direct, close}).

-doc "Client close interrupts a blocked CONNECT upload and confirms cleanup.".
connect_close(_) -> blocked({connect, close}).

blocked({Route, Action}) ->
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/neighbor">> => [
                #{response => #{status => 200, headers => #{}, body => <<"neighbor">>}}
            ]
        }
    }),
    Parent = self(),
    {ok, Listen} = ssl:listen(0, [
        binary, {active, false}, {ip, {127, 0, 0, 1}}, {recbuf, 1024} | maps:get(tls, Fixture)
    ]),
    {ok, {_, Port}} = ssl:sockname(Listen),
    URL = iolist_to_binary(["https://localhost:", integer_to_list(Port), "/"]),
    {Peer, PeerMonitor} = spawn_monitor(fun() ->
        {ok, Socket0} = ssl:transport_accept(Listen, 3000),
        {ok, Socket} = ssl:handshake(Socket0, 3000),
        try
            {ok, Headers} = ssl:recv(Socket, 0, 3000),
            ?assertNotEqual(nomatch, binary:match(Headers, <<"GET /v1/warmup ">>)),
            ok = ssl:send(Socket, <<"HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n">>),
            %% SSL's passive application mode may still consume TCP records.
            %% Pause this fixture's owned TLS reader/TCP port, never an SDK process,
            %% so the kernel receive window actually applies backpressure.
            [TCPPort] = socket_ports(Socket),
            Receiver =
                case element(3, Socket) of
                    Pid when is_pid(Pid) -> Pid;
                    [Pid | _] -> Pid
                end,
            ok = sys:suspend(Receiver),
            try
                ok = inet:setopts(TCPPort, [{active, false}, {recbuf, 1024}]),
                {ok, [{active, false}]} = inet:getopts(TCPPort, [active]),
                Parent ! {peer_not_reading, self()},
                receive
                    stop -> ok
                after 15000 -> error(peer_deadline)
                end
            after
                sys:resume(Receiver)
            end
        after
            ssl:close(Socket)
        end
    end),
    Proxy =
        case Route of
            direct ->
                undefined;
            connect ->
                openai_https_fixture:start(#{
                    plain_proxy => false,
                    proxy => #{
                        target => URL,
                        authorities => [iolist_to_binary(["localhost:", integer_to_list(Port)])]
                    }
                })
        end,
    ProxyOption =
        case Proxy of
            undefined -> null;
            _ -> #{url => maps:get(url, Proxy), tls => #{cacerts => maps:get(cacerts, Proxy)}}
        end,
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<URL/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        proxy => ProxyOption,
        timeout => #{
            connect => 3000,
            read => null,
            write =>
                case Action of
                    timeout -> 200;
                    _ -> null
                end,
            pool => null
        }
    }),
    Outcome =
        try
            {ok, _} = openai:get(Client, <<"/warmup">>, #{response_mode => binary}),
            receive
                {peer_not_reading, Peer} -> ok
            after 2000 -> error(no_backpressure_peer)
            end,
            {ok, Coordinator, _, _} = openai_client:http_target(Client),
            [#{gun := Gun, worker := Worker}] = maps:values(
                maps:get(connections, sys:get_state(Coordinator))
            ),
            %% Inspect only PIDs from this owned connection's public socket value.
            %% No socket data, credentials or TLS configuration is recorded.
            Socket = maps:get(socket, gun:info(Gun)),
            Pids = owned_tls_processes(lists:usort([Gun, Worker | socket_pids(Socket)])),
            Controllers = [
                Pid
             || Pid <- Pids,
                case safe_initial(Pid) of
                    {ssl_gen_statem, _, _} -> true;
                    _ -> false
                end
            ],
            Senders = [
                Pid
             || Pid <- Pids,
                case safe_initial(Pid) of
                    {tls_sender, _, _} -> true;
                    _ -> false
                end
            ],
            TLSConnections =
                case Route of
                    direct -> 1;
                    connect -> 2
                end,
            case length(Controllers) < TLSConnections orelse length(Senders) < TLSConnections of
                true -> ct:pal("Owned TLS metadata: ~p", [owned_metadata(Pids)]);
                false -> ok
            end,
            ?assert(length(Controllers) >= TLSConnections),
            ?assert(length(Senders) >= TLSConnections),
            Monitors = [{Pid, monitor(process, Pid)} || Pid <- Pids],
            Ref = make_ref(),
            {Caller, CallerMonitor} = spawn_monitor(fun() ->
                Result = openai:request(
                    Client,
                    #{
                        method => post,
                        path => <<"/blocked">>,
                        body =>
                            {producer, #{
                                length => 64 * 1024 * 1024,
                                open => fun() -> {ok, 0} end,
                                next => fun(Count, Max) ->
                                    case Count < 1024 of
                                        true ->
                                            {ok, binary:copy(<<"x">>, min(65536, Max)), Count + 1};
                                        false ->
                                            {eof, Count}
                                    end
                                end,
                                close => fun(_) ->
                                    Parent ! producer_closed,
                                    ok
                                end
                            }}
                    },
                    #{response_mode => binary}
                ),
                Parent ! {Ref, Result}
            end),
            wait_blocked(Gun, erlang:monotonic_time(millisecond) + 1000),
            case Action of
                timeout ->
                    receive
                        {Ref, Result} ->
                            ?assertMatch({error, #{kind := timeout, phase := write}}, Result)
                    after 4000 -> error(no_write_timeout)
                    end,
                    receive
                        {'DOWN', CallerMonitor, process, Caller, normal} -> ok
                    after 2000 -> error(caller_alive)
                    end;
                cancel ->
                    receive
                        {Ref, Unexpected} -> error({unexpected_completion, Unexpected})
                    after 0 -> ok
                    end,
                    exit(Caller, kill),
                    receive
                        {'DOWN', CallerMonitor, process, Caller, killed} -> ok
                    after 2000 -> error(caller_alive)
                    end;
                close ->
                    ?assertEqual(ok, openai:close(Client)),
                    receive
                        {Ref, Result} -> ?assertMatch({error, #{kind := closed}}, Result)
                    after 4000 -> error(no_close_result)
                    end,
                    receive
                        {'DOWN', CallerMonitor, process, Caller, normal} -> ok
                    after 2000 -> error(caller_alive)
                    end
            end,
            lists:foreach(
                fun({Pid, Monitor}) ->
                    receive
                        {'DOWN', Monitor, process, Pid, _} -> ok
                    after 2000 -> error({resource_still_alive, Pid})
                    end
                end,
                Monitors
            ),
            case Action of
                close -> ?assertNot(is_process_alive(Coordinator));
                _ -> ?assertEqual(#{}, maps:get(connections, sys:get_state(Coordinator)))
            end,
            receive
                producer_closed -> ok
            after 2000 -> error(producer_not_closed)
            end,
            %% A different verified origin is usable before the blocked peer is
            %% resumed. Copies exercise the same shared admission context; after
            %% Client.close a fresh Client exercises independent application use.
            NeighborOptions = #{
                base_url => <<(maps:get(url, Fixture))/binary, "v1">>, proxy => null
            },
            {ok, Neighbor} =
                case Action of
                    close ->
                        openai:new(NeighborOptions#{
                            api_key => <<"fake">>,
                            trust_env => false,
                            max_retries => 0,
                            tls => #{cacerts => maps:get(cacerts, Fixture)}
                        });
                    _ ->
                        openai:copy(Client, NeighborOptions)
                end,
            try
                {ok, NeighborResponse} = openai:get(Neighbor, <<"/neighbor">>, #{
                    response_mode => binary
                }),
                ?assertEqual(<<"neighbor">>, openai_response:body(NeighborResponse))
            after
                case Action of
                    close -> ?assertEqual(ok, openai:close(Neighbor));
                    _ -> ok
                end
            end,
            ok
        catch
            Class:Reason:Stack -> {raised, Class, Reason, Stack}
        end,
    Cleanup = openai:close(Client),
    try
        Peer ! stop,
        _ = ssl:close(Listen),
        receive
            {'DOWN', PeerMonitor, process, Peer, _} -> ok
        after 2000 -> error(peer_cleanup)
        end,
        case Proxy of
            undefined -> ok;
            _ -> ok = openai_https_fixture:stop(Proxy)
        end,
        ok = openai_https_fixture:stop(Fixture)
    after
        ok
    end,
    case Outcome of
        ok ->
            ?assertEqual(ok, Cleanup);
        {raised, Class0, Reason0, Stack0} ->
            ct:pal("Independent Client cleanup result: ~p", [Cleanup]),
            erlang:raise(Class0, Reason0, Stack0)
    end.

socket_pids(Pid) when is_pid(Pid) -> [Pid];
socket_pids(Tuple) when is_tuple(Tuple) -> lists:flatmap(fun socket_pids/1, tuple_to_list(Tuple));
socket_pids(List) when is_list(List) -> lists:flatmap(fun socket_pids/1, List);
socket_pids(_) -> [].

wait_blocked(Gun, Deadline) ->
    case process_info(Gun, current_stacktrace) of
        {current_stacktrace, Stack} ->
            case
                lists:any(
                    fun({Module, _, _, _}) -> lists:member(Module, [ssl, tls_sender, gen]) end,
                    Stack
                )
            of
                true ->
                    ok;
                false ->
                    true = erlang:monotonic_time(millisecond) < Deadline,
                    receive
                    after 1 -> wait_blocked(Gun, Deadline)
                    end
            end;
        _ ->
            error(no_observed_blocked_write)
    end.

socket_ports(Port) when is_port(Port) -> [Port];
socket_ports(Tuple) when is_tuple(Tuple) -> lists:flatmap(fun socket_ports/1, tuple_to_list(Tuple));
socket_ports(List) when is_list(List) -> lists:flatmap(fun socket_ports/1, List);
socket_ports(_) -> [].

%% Proxy sockets expose the owned proxy PID rather than its inner SSL socket.
%% Follow only TLS/proxy links and controlling-process monitors from owned roots, never supervisor
%% children or unrelated peers. Metadata-only discovery is test-local.
owned_tls_processes(Roots) -> owned_tls_processes(Roots, []).

owned_tls_processes([], Seen) ->
    lists:usort(Seen);
owned_tls_processes([Pid | Rest], Seen) ->
    case lists:member(Pid, Seen) of
        true ->
            owned_tls_processes(Rest, Seen);
        false ->
            Links =
                case process_info(Pid, links) of
                    {links, Values} -> Values;
                    undefined -> []
                end,
            Watchers =
                case process_info(Pid, monitored_by) of
                    {monitored_by, Values2} -> Values2;
                    undefined -> []
                end,
            Owned = [
                Linked
             || Linked <- Links ++ Watchers, is_pid(Linked), owned_tls_initial(safe_initial(Linked))
            ],
            owned_tls_processes(Rest ++ Owned, [Pid | Seen])
    end.

owned_metadata(Pids) ->
    [
        {Pid, safe_initial(Pid), [
            {Key, [
                {Linked, safe_initial(Linked)}
             || Linked <-
                    case process_info(Pid, Key) of
                        {Key, Members} -> Members;
                        undefined -> []
                    end,
                is_pid(Linked)
            ]}
         || Key <- [links, monitored_by]
        ]}
     || Pid <- Pids
    ].

safe_initial(Pid) ->
    case proc_lib:initial_call(Pid) of
        {Module, Function, Arguments} -> {Module, Function, length(Arguments)};
        _ -> unknown
    end.

owned_tls_initial({supervisor, tls_dyn_connection_sup, 1}) ->
    true;
owned_tls_initial({Module, _, _}) ->
    lists:member(Module, [
        tls_sender,
        tls_connection,
        tls_client_connection_1_3,
        tls_gen_connection,
        ssl_gen_statem,
        gun_tls_proxy
    ]);
owned_tls_initial(_) ->
    false.
