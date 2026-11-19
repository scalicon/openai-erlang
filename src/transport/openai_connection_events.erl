%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_connection_events).

-moduledoc """
Internal Gun PID registration before networking, so worker failure cannot leave
an untracked connection. await_up would observe readiness too late for this role.
The remaining delegates are required gun_event callbacks using Gun defaults,
not copies of its client API. No response, SSE or WebSocket processing is added.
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
-spec init(gun_event:init_event(), {pid(), reference(), reference(), pid()}) -> undefined.
init(_, {Coordinator, Attempt, Lease, Worker}) ->
    case gen_server:call(Coordinator, {connection_started, Attempt, Lease, Worker, self()}, 1000) of
        ok -> undefined;
        _ -> exit(shutdown)
    end.

%% Gun's event behaviour requires these callbacks. Keep its default behaviour;
%% registration is the only SDK action, no response data goes to the coordinator.
domain_lookup_start(E, S) ->
    gun_default_event_h:domain_lookup_start(E, S).

domain_lookup_end(E, S) ->
    gun_default_event_h:domain_lookup_end(E, S).

connect_start(E, S) ->
    gun_default_event_h:connect_start(E, S).

connect_end(E, S) ->
    gun_default_event_h:connect_end(E, S).

tls_handshake_start(E, S) ->
    gun_default_event_h:tls_handshake_start(E, S).

tls_handshake_end(E, S) ->
    gun_default_event_h:tls_handshake_end(E, S).

request_start(E, S) ->
    gun_default_event_h:request_start(E, S).

request_headers(E, S) ->
    gun_default_event_h:request_headers(E, S).

request_end(E, S) ->
    gun_default_event_h:request_end(E, S).

push_promise_start(E, S) ->
    gun_default_event_h:push_promise_start(E, S).

push_promise_end(E, S) ->
    gun_default_event_h:push_promise_end(E, S).

response_start(E, S) ->
    gun_default_event_h:response_start(E, S).

response_inform(E, S) ->
    gun_default_event_h:response_inform(E, S).

response_headers(E, S) ->
    gun_default_event_h:response_headers(E, S).

response_trailers(E, S) ->
    gun_default_event_h:response_trailers(E, S).

response_end(E, S) ->
    gun_default_event_h:response_end(E, S).

ws_upgrade(E, S) ->
    gun_default_event_h:ws_upgrade(E, S).

ws_recv_frame_start(E, S) ->
    gun_default_event_h:ws_recv_frame_start(E, S).

ws_recv_frame_header(E, S) ->
    gun_default_event_h:ws_recv_frame_header(E, S).

ws_recv_frame_end(E, S) ->
    gun_default_event_h:ws_recv_frame_end(E, S).

ws_send_frame_start(E, S) ->
    gun_default_event_h:ws_send_frame_start(E, S).

ws_send_frame_end(E, S) ->
    gun_default_event_h:ws_send_frame_end(E, S).

protocol_changed(E, S) ->
    gun_default_event_h:protocol_changed(E, S).

origin_changed(E, S) ->
    gun_default_event_h:origin_changed(E, S).

cancel(E, S) ->
    gun_default_event_h:cancel(E, S).

disconnect(E, S) ->
    gun_default_event_h:disconnect(E, S).

terminate(E, S) ->
    gun_default_event_h:terminate(E, S).
