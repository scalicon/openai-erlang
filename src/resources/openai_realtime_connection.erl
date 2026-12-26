%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_connection).

-moduledoc "Typed/raw Realtime Connection: one owner reader, cross-process sends/close, immutable event parsing and explicit caller-dispatched handlers.".

-export([send/2, recv/1, recv/2, parse_event/1, on/3, off/3, once/3, dispatch_events/1]).

-export([send_raw/2, recv_bytes/1, recv_bytes/2, close/1, close/2]).

-export_type([connection/0, message/0, close_options/0]).

-doc "WebSocket connection handle. Close it to release the transport.".
-type connection() :: openai_ws:connection().
-doc "Raw text or binary frame exchanged with the Realtime endpoint.".
-type message() :: openai_ws:message().
-doc "Per-call settings for the close operation.".
-type close_options() :: #{code => integer(), reason => binary()}.

-doc """
Send {text, UTF8Binary} or {binary, Bytes}, mapping Python str/bytes explicitly.
ok confirms transport send completion, not server receipt. Internal admission/send
budget is 10 seconds; timeout closes this Connection without replay. Oversized
input or full send capacity is rejected without closing it. No JSON serialization.
""".
-spec send_raw(connection(), message()) -> ok | {error, openai:error()}.
send_raw(Connection, Message) ->
    openai_protocol_connection:send_raw(Connection, realtime, Message).

-doc """
Receive original bytes of one complete text/binary application message; owner-only, no timeout.
Equivalent to `recv_bytes(Connection, null)`.
""".
-spec recv_bytes(connection()) -> {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection) ->
    recv_bytes(Connection, null).

-doc "Erlang receive timeout in milliseconds, null unlimited, zero poll. Timeout does not consume data.".
-spec recv_bytes(connection(), openai:duration_ms()) -> {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection, Timeout) ->
    openai_protocol_connection:recv_bytes(Connection, realtime, Timeout).

-doc """
Idempotent session close with code 1000/empty reason; does not close the HTTP Client.
Equivalent to `close(Connection, #{})`.
""".
-spec close(connection()) -> ok | {error, openai:error()}.
close(Connection) ->
    close(Connection, #{}).

-doc "Close with RFC client code and UTF-8 reason (at most 123 bytes); confirms active resource cleanup.".
-spec close(connection(), close_options()) -> ok | {error, openai:error()}.
close(Connection, Options) ->
    openai_protocol_connection:close(Connection, realtime, Options).

-doc "Serialize a protocol event; transport acknowledgement is not server acceptance.".
-spec send(connection(), map() | openai_response:response()) -> ok | {error, openai:error()}.
send(Connection, Event) -> openai_protocol_connection:send(Connection, realtime, Event).

-doc """
Consume the owner queue; timeout uses milliseconds, null unlimited, zero poll. Equivalent to
`recv(Connection, null)`.
""".
-spec recv(connection()) -> {ok, openai_protocol_connection:event()} | {error, openai:error()}.
recv(Connection) -> recv(Connection, null).

-doc "Consume the owner queue; timeout uses milliseconds, null unlimited, zero poll.".
-spec recv(connection(), openai:duration_ms()) ->
    {ok, openai_protocol_connection:event()} | {error, openai:error()}.
recv(Connection, Timeout) -> openai_protocol_connection:recv(Connection, realtime, Timeout).

-doc "Pure pinned event construction; preserves unknown fields and JSON-native fallback.".
-spec parse_event(binary()) -> {ok, openai_protocol_connection:event()} | {error, openai:error()}.
parse_event(Bytes) -> openai_protocol_connection:parse(realtime, Bytes).

-doc "Append an explicit event handler; duplicate registrations are retained.".
-spec on(connection(), binary(), fun((openai_protocol_connection:event()) -> term())) ->
    ok | {error, openai:error()}.
on(Connection, Type, Handler) -> openai_protocol_connection:on(Connection, realtime, Type, Handler).

-doc "Remove the first matching event/handler registration.".
-spec off(connection(), binary(), fun((openai_protocol_connection:event()) -> term())) ->
    ok | {error, openai:error()}.
off(Connection, Type, Handler) ->
    openai_protocol_connection:off(Connection, realtime, Type, Handler).

-doc "Register a handler removed from the snapshot before its first dispatch.".
-spec once(connection(), binary(), fun((openai_protocol_connection:event()) -> term())) ->
    ok | {error, openai:error()}.
once(Connection, Type, Handler) ->
    openai_protocol_connection:once(Connection, realtime, Type, Handler).

-doc "Consume the owner event queue and invoke registered handlers in the caller.".
-spec dispatch_events(connection()) -> ok | {error, openai:error()}.
dispatch_events(Connection) -> openai_protocol_connection:dispatch_events(Connection, realtime).
