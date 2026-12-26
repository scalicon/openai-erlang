%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_sideband_connection).

-moduledoc "Namespace-specific typed and raw WebSocket messages and explicit event handlers.".

-export([
    send/2,
    recv/1, recv/2,
    parse_event/1,
    on/3,
    off/3,
    once/3,
    dispatch_events/1,
    send_raw/2,
    recv_bytes/1, recv_bytes/2,
    close/1, close/2
]).

-export_type([connection/0]).

-doc "WebSocket connection handle. Close it to release the transport.".
-type connection() :: openai_ws:connection().

-doc "Serialize a protocol event; transport acknowledgement is not server acceptance.".
-spec send(connection(), map() | openai_response:response()) -> ok | {error, openai:error()}.
send(Connection, Event) -> openai_protocol_connection:send(Connection, live_sideband, Event).

-doc """
Consume the owner queue; timeout uses milliseconds, null unlimited, zero poll. Equivalent to
`recv(Connection, null)`.
""".
-spec recv(connection()) -> {ok, openai_protocol_connection:event()} | {error, openai:error()}.
recv(Connection) -> recv(Connection, null).

-doc "Consume the owner queue; timeout uses milliseconds, null unlimited, zero poll.".
-spec recv(connection(), openai:duration_ms()) ->
    {ok, openai_protocol_connection:event()} | {error, openai:error()}.
recv(Connection, Timeout) -> openai_protocol_connection:recv(Connection, live_sideband, Timeout).

-doc "Pure pinned event construction; preserves unknown fields and JSON-native fallback.".
-spec parse_event(binary()) -> {ok, openai_protocol_connection:event()} | {error, openai:error()}.
parse_event(Bytes) -> openai_protocol_connection:parse(live_sideband, Bytes).

-doc "Append an explicit event handler; duplicate registrations are retained.".
-spec on(connection(), binary(), fun((openai_protocol_connection:event()) -> term())) ->
    ok | {error, openai:error()}.
on(Connection, Type, Handler) ->
    openai_protocol_connection:on(Connection, live_sideband, Type, Handler).

-doc "Remove the first matching event/handler registration.".
-spec off(connection(), binary(), fun((openai_protocol_connection:event()) -> term())) ->
    ok | {error, openai:error()}.
off(Connection, Type, Handler) ->
    openai_protocol_connection:off(Connection, live_sideband, Type, Handler).

-doc "Register a handler removed from the snapshot before its first dispatch.".
-spec once(connection(), binary(), fun((openai_protocol_connection:event()) -> term())) ->
    ok | {error, openai:error()}.
once(Connection, Type, Handler) ->
    openai_protocol_connection:once(Connection, live_sideband, Type, Handler).

-doc "Consume the owner event queue and invoke registered handlers in the caller.".
-spec dispatch_events(connection()) -> ok | {error, openai:error()}.
dispatch_events(Connection) ->
    openai_protocol_connection:dispatch_events(Connection, live_sideband).

-doc "Send one complete text or binary message without JSON transformation.".
-spec send_raw(connection(), openai_ws:message()) -> ok | {error, openai:error()}.
send_raw(Connection, Message) ->
    openai_protocol_connection:send_raw(Connection, live_sideband, Message).

-doc """
Receive the original complete application-message bytes. Equivalent to `recv_bytes(Connection,
null)`.
""".
-spec recv_bytes(connection()) -> {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection) -> recv_bytes(Connection, null).

-doc "Receive the original complete application-message bytes.".
-spec recv_bytes(connection(), openai:duration_ms()) -> {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection, Timeout) ->
    openai_protocol_connection:recv_bytes(Connection, live_sideband, Timeout).

-doc """
Close this namespace connection and confirm network/actor cleanup. Equivalent to
`close(Connection, #{})`.
""".
-spec close(connection()) -> ok | {error, openai:error()}.
close(Connection) -> close(Connection, #{}).

-doc "Close this namespace connection and confirm network/actor cleanup.".
-spec close(connection(), openai_realtime_connection:close_options()) ->
    ok | {error, openai:error()}.
close(Connection, Options) -> openai_protocol_connection:close(Connection, live_sideband, Options).
