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
-doc "Start charging the connection budget during name resolution.".
-spec domain_lookup_start(gun_event:domain_lookup_event(), State) -> State.
domain_lookup_start(E, S) ->
    connect_event(E, S, start),
    gun_default_event_h:domain_lookup_start(E, S).

-doc "Stop charging the lookup phase before socket setup.".
-spec domain_lookup_end(gun_event:domain_lookup_event(), State) -> State.
domain_lookup_end(E, S) ->
    connect_event(E, S, stop),
    gun_default_event_h:domain_lookup_end(E, S).

-doc "Mark the beginning of a socket connection attempt.".
-spec connect_start(gun_event:connect_event(), State) -> State.
connect_start(E, S) ->
    connect_event(E, S, start),
    gun_default_event_h:connect_start(E, S).

-doc "Retain the TCP socket for interrupted writes and finish connect timing.".
-spec connect_end(gun_event:connect_event(), State) -> State.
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

-doc "Charge TLS negotiation to the connection budget.".
-spec tls_handshake_start(gun_event:tls_handshake_event(), State) -> State.
tls_handshake_start(E, S) ->
    connect_event(E, S, start),
    gun_default_event_h:tls_handshake_start(E, S).

-doc "Finish TLS timing on success or handshake failure.".
-spec tls_handshake_end(gun_event:tls_handshake_event(), State) -> State.
tls_handshake_end(E, S) ->
    connect_event(E, S, stop),
    gun_default_event_h:tls_handshake_end(E, S).

-doc "Notify the connection worker of the stream owner and start write timing.".
-spec request_start(gun_event:request_start_event(), State) -> State.
request_start(#{stream_ref := Stream, reply_to := Holder} = E, S) ->
    notify_worker(S, {stream_started, self(), Stream, Holder}),
    request_event(E, write, start),
    gun_default_event_h:request_start(E, S).

-doc "Forward outgoing header notification to Gun's default handler.".
-spec request_headers(gun_event:request_start_event(), State) -> State.
request_headers(E, S) ->
    gun_default_event_h:request_headers(E, S).

-doc "Mark the stream sent and update the request phase budget.".
-spec request_end(gun_event:request_end_event(), State) -> State.
request_end(#{stream_ref := Stream} = E, S) ->
    notify_worker(S, {stream_sent, self(), Stream}),
    request_event(E, write, stop),
    gun_default_event_h:request_end(E, S).

-doc "Delegate the start of a server push promise to Gun.".
-spec push_promise_start(gun_event:push_promise_start_event(), State) -> State.
push_promise_start(E, S) ->
    gun_default_event_h:push_promise_start(E, S).

-doc "Delegate the completed push promise to Gun.".
-spec push_promise_end(gun_event:push_promise_end_event(), State) -> State.
push_promise_end(E, S) ->
    gun_default_event_h:push_promise_end(E, S).

-doc "Report read progress when Gun starts receiving the response.".
-spec response_start(gun_event:response_start_event(), State) -> State.
response_start(E, S) ->
    request_event(E, read, progress),
    gun_default_event_h:response_start(E, S).

-doc "Pass informational status events through without completing the request.".
-spec response_inform(gun_event:response_headers_event(), State) -> State.
response_inform(E, S) ->
    gun_default_event_h:response_inform(E, S).

-doc "Delegate received headers without consuming the response body.".
-spec response_headers(gun_event:response_headers_event(), State) -> State.
response_headers(E, S) ->
    gun_default_event_h:response_headers(E, S).

-doc "Forward trailers to Gun's default handler.".
-spec response_trailers(gun_event:response_trailers_event(), State) -> State.
response_trailers(E, S) ->
    gun_default_event_h:response_trailers(E, S).

-doc "Notify the worker that the response stream finished.".
-spec response_end(gun_event:response_end_event(), State) -> State.
response_end(#{stream_ref := Stream} = E, S) ->
    notify_worker(S, {stream_finished, self(), Stream}),
    gun_default_event_h:response_end(E, S).

-doc "Preserve Gun's default upgrade handling.".
-spec ws_upgrade(gun_event:ws_upgrade_event(), State) -> State.
ws_upgrade(E, S) ->
    gun_default_event_h:ws_upgrade(E, S).

-doc "Delegate the incoming WebSocket frame boundary to Gun.".
-spec ws_recv_frame_start(gun_event:ws_recv_frame_start_event(), State) -> State.
ws_recv_frame_start(E, S) ->
    gun_default_event_h:ws_recv_frame_start(E, S).

-doc "Pass parsed frame headers through without consuming payload data.".
-spec ws_recv_frame_header(gun_event:ws_recv_frame_header_event(), State) -> State.
ws_recv_frame_header(E, S) ->
    gun_default_event_h:ws_recv_frame_header(E, S).

-doc "Preserve Gun's handling of completed incoming frames.".
-spec ws_recv_frame_end(gun_event:ws_recv_frame_end_event(), State) -> State.
ws_recv_frame_end(E, S) ->
    gun_default_event_h:ws_recv_frame_end(E, S).

-doc "Notify the WebSocket owner when Gun rejects an oversized frame.".
-spec ws_send_frame_start(gun_event:ws_send_frame_event(), State) -> State.
ws_send_frame_start(
    #{frame := {close, 1009, _}, stream_ref := Stream} = E, {ws, Parent, Ref, _} = S
) ->
    Parent ! {ws_oversize, Ref, self(), Stream},
    gun_default_event_h:ws_send_frame_start(E, S);
ws_send_frame_start(E, S) ->
    gun_default_event_h:ws_send_frame_start(E, S).

-doc "Signal completion of the outgoing WebSocket frame to the waiting sender.".
-spec ws_send_frame_end(gun_event:ws_send_frame_event(), State) -> State.
ws_send_frame_end(E, S) ->
    _ =
        case {S, maps:get(frame, E)} of
            {{ws, Parent, Ref, _}, {Type, _}} when Type =:= text; Type =:= binary ->
                Parent ! {ws_sent, Ref, self(), maps:get(stream_ref, E)};
            _ ->
                ok
        end,
    gun_default_event_h:ws_send_frame_end(E, S).

-doc "Forward a negotiated protocol change to the default handler.".
-spec protocol_changed(gun_event:protocol_changed_event(), State) -> State.
protocol_changed(E, S) ->
    gun_default_event_h:protocol_changed(E, S).

-doc "Forward a tunnel origin change to the default handler.".
-spec origin_changed(gun_event:origin_changed_event(), State) -> State.
origin_changed(E, S) ->
    gun_default_event_h:origin_changed(E, S).

-doc "Notify the worker that Gun cancelled the stream.".
-spec cancel(gun_event:cancel_event(), State) -> State.
cancel(#{stream_ref := Stream} = E, S) ->
    notify_worker(S, {stream_cancelled, self(), Stream}),
    gun_default_event_h:cancel(E, S).

-doc "Delegate socket disconnect notification to Gun.".
-spec disconnect(gun_event:disconnect_event(), State) -> State.
disconnect(E, S) ->
    gun_default_event_h:disconnect(E, S).

-doc "Run Gun's normal connection termination callback.".
-spec terminate(gun_event:terminate_event(), State) -> State.
terminate(E, S) ->
    gun_default_event_h:terminate(E, S).

%% Relay connection phase transitions to the configured worker.
-spec connect_event(map(), pid() | {ws, pid(), reference(), pid()}, start | stop) -> ok.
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

%% Send phase progress only to a request with a matching reply target.
-spec request_event(
    #{reply_to := pid(), stream_ref := gun:stream_ref(), atom() => term()},
    read | write,
    start | stop | progress
) -> ok.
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

%% Route transport notifications to the worker associated with the connection.
-spec notify_worker(pid() | {ws, pid(), reference(), pid()}, tuple()) -> ok.
notify_worker({ws, _, _, Worker}, Event) ->
    notify_worker(Worker, Event);
notify_worker(Worker, Event) when is_pid(Worker) ->
    Worker ! Event,
    ok;
notify_worker(_, _) ->
    ok.

%% Timestamp budget transitions in monotonic milliseconds.
-spec now_ms() -> integer().
now_ms() ->
    erlang:monotonic_time(millisecond).
