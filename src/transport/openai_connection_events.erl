%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_connection_events).

-moduledoc """
Internal Gun PID registration before networking, so worker failure cannot leave
an untracked connection. await_up would observe readiness too late for this role.
Phase notifications contain only identities and timestamps, never request headers
or payload. The remaining delegates are required gun_event callbacks.
""".

-behaviour(gun_event).

-export([
    init/2,
    domain_lookup_start/2,
    domain_lookup_end/2,
    connect_start/2,
    connect_end/2,
    tls_handshake_start/2,
    tls_handshake_end/2,
    request_start/2,
    request_headers/2,
    request_end/2,
    push_promise_start/2,
    push_promise_end/2,
    response_start/2,
    response_inform/2,
    response_headers/2,
    response_trailers/2,
    response_end/2,
    ws_upgrade/2,
    ws_recv_frame_start/2,
    ws_recv_frame_header/2,
    ws_recv_frame_end/2,
    ws_send_frame_start/2,
    ws_send_frame_end/2,
    protocol_changed/2,
    origin_changed/2,
    cancel/2,
    disconnect/2,
    terminate/2
]).

-doc "Gun cannot start networking unless the live attempt has registered its PID and monitor.".
-spec init(
    gun_event:init_event(),
    {pid(), reference(), reference(), pid()}
    | {ws, pid(), reference(), reference(), pid()}
) -> pid() | {ws, pid(), reference(), pid()}.
init(_, {ws, Parent, Ref, Lease, Worker}) ->
    ok = gen_server:call(Parent, {connection_started, Ref, Lease, Worker, self()}, 2000),
    {ws, Parent, Ref, Worker};
init(_, {Coordinator, Attempt, Lease, Worker}) ->
    case
        gen_server:call(Coordinator, {connection_started, Attempt, Lease, Worker, self()}, infinity)
    of
        ok -> Worker;
        _ -> exit(shutdown)
    end.

%% Gun's event behaviour requires these callbacks. Keep its default behaviour;
%% Only registration and phase metadata are added; no response data goes to the coordinator.
domain_lookup_start(E, S) ->
    connect_event(E, S, start),
    gun_default_event_h:domain_lookup_start(E, S).

domain_lookup_end(E, S) ->
    connect_event(E, S, stop),
    gun_default_event_h:domain_lookup_end(E, S).

connect_start(E, S) ->
    connect_event(E, S, start),
    gun_default_event_h:connect_start(E, S).

connect_end(E, S) ->
    %% Gun exposes the pre-TLS TCP socket in this public event. Retaining its
    %% identity lets the owner abort a blocked physical connection without
    %% inspecting opaque SSL records or leaving a blocked TLS sender behind.
    case maps:find(socket, E) of
        {ok, Socket} -> notify_worker(S, {connection_socket, self(), Socket});
        error -> ok
    end,
    connect_event(E, S, stop),
    gun_default_event_h:connect_end(E, S).

tls_handshake_start(E, S) ->
    connect_event(E, S, start),
    gun_default_event_h:tls_handshake_start(E, S).

tls_handshake_end(E, S) ->
    connect_event(E, S, stop),
    gun_default_event_h:tls_handshake_end(E, S).

request_start(#{stream_ref := Stream, reply_to := Holder} = E, S) ->
    notify_worker(S, {stream_started, self(), Stream, Holder}),
    request_event(E, write, start),
    gun_default_event_h:request_start(E, S).

request_headers(E, S) ->
    gun_default_event_h:request_headers(E, S).

request_end(#{stream_ref := Stream} = E, S) ->
    notify_worker(S, {stream_sent, self(), Stream}),
    request_event(E, write, stop),
    gun_default_event_h:request_end(E, S).

push_promise_start(E, S) ->
    gun_default_event_h:push_promise_start(E, S).

push_promise_end(E, S) ->
    gun_default_event_h:push_promise_end(E, S).

response_start(E, S) ->
    request_event(E, read, progress),
    gun_default_event_h:response_start(E, S).

response_inform(E, S) ->
    gun_default_event_h:response_inform(E, S).

response_headers(E, S) ->
    gun_default_event_h:response_headers(E, S).

response_trailers(E, S) ->
    gun_default_event_h:response_trailers(E, S).

response_end(#{stream_ref := Stream} = E, S) ->
    notify_worker(S, {stream_finished, self(), Stream}),
    gun_default_event_h:response_end(E, S).

ws_upgrade(E, S) ->
    gun_default_event_h:ws_upgrade(E, S).

ws_recv_frame_start(E, S) ->
    gun_default_event_h:ws_recv_frame_start(E, S).

ws_recv_frame_header(E, S) ->
    gun_default_event_h:ws_recv_frame_header(E, S).

ws_recv_frame_end(E, S) ->
    gun_default_event_h:ws_recv_frame_end(E, S).

ws_send_frame_start(
    #{frame := {close, 1009, _}, stream_ref := Stream} = E, {ws, Parent, Ref, _} = S
) ->
    Parent ! {ws_oversize, Ref, self(), Stream},
    gun_default_event_h:ws_send_frame_start(E, S);
ws_send_frame_start(E, S) ->
    gun_default_event_h:ws_send_frame_start(E, S).

ws_send_frame_end(E, S) ->
    _ =
        case {S, maps:get(frame, E)} of
            {{ws, Parent, Ref, _}, {Type, _}} when Type =:= text; Type =:= binary ->
                Parent ! {ws_sent, Ref, self(), maps:get(stream_ref, E)};
            _ ->
                ok
        end,
    gun_default_event_h:ws_send_frame_end(E, S).

protocol_changed(E, S) ->
    gun_default_event_h:protocol_changed(E, S).

origin_changed(E, S) ->
    gun_default_event_h:origin_changed(E, S).

cancel(#{stream_ref := Stream} = E, S) ->
    notify_worker(S, {stream_cancelled, self(), Stream}),
    gun_default_event_h:cancel(E, S).

disconnect(E, S) ->
    gun_default_event_h:disconnect(E, S).

terminate(E, S) ->
    gun_default_event_h:terminate(E, S).

connect_event(E, {ws, _, _, Worker}, Action) ->
    connect_event(E, Worker, Action);
connect_event(E, Worker, Action) ->
    _ =
        case maps:get(error, E, undefined) of
            timeout -> Worker ! {http_phase, self(), connect, connect, expired, now_ms()};
            {error, timeout} -> Worker ! {http_phase, self(), connect, connect, expired, now_ms()};
            _ -> Worker ! {http_phase, self(), connect, connect, Action, now_ms()}
        end,
    ok.

request_event(#{reply_to := To, stream_ref := Ref}, Phase, Action) ->
    %% Raw Gun users of a lease must not receive SDK lifecycle messages.
    _ =
        case is_pid(To) andalso node(To) =:= node() andalso proc_lib:initial_call(To) of
            {openai_http, _, _} ->
                To ! {http_phase, self(), Ref, Phase, Action, now_ms()};
            {openai_connection_worker, _, _} ->
                To ! {http_phase, self(), Ref, Phase, Action, now_ms()};
            _ ->
                ok
        end,
    ok.

notify_worker({ws, _, _, Worker}, Event) ->
    notify_worker(Worker, Event);
notify_worker(Worker, Event) when is_pid(Worker) ->
    Worker ! Event,
    ok;
notify_worker(_, _) ->
    ok.

now_ms() ->
    erlang:monotonic_time(millisecond).
