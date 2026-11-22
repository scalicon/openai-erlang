%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%% See LICENSE.md in the project root for the full license text.

-module(openai_realtime_connection).

-moduledoc "Raw Realtime Connection: one owner reader, cross-process sends/close, no event parsing.".

-export([send_raw/2, recv_bytes/1, recv_bytes/2, close/1, close/2]).

-export_type([connection/0, message/0, close_options/0]).

-type connection() :: openai_ws:connection().
-type message() :: openai_ws:message().
-type close_options() :: #{code => integer(), reason => binary()}.

-doc """
Send {text, UTF8Binary} or {binary, Bytes}, mapping Python str/bytes explicitly.
ok confirms transport send completion, not server receipt. Internal admission/send
budget is 10 seconds; timeout closes this Connection without replay. Oversized
input or full send capacity is rejected without closing it. No JSON serialization.
""".
-spec send_raw(connection(), message()) -> ok | {error, openai:error()}.
send_raw(Connection, Message) ->
    openai_ws:send_raw(Connection, Message).

-doc "Receive original bytes of one complete text/binary application message; owner-only, no timeout.".
-spec recv_bytes(connection()) -> {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection) ->
    recv_bytes(Connection, null).

-doc "Erlang receive timeout in milliseconds, null unlimited, zero poll. Timeout does not consume data.".
-spec recv_bytes(connection(), openai:duration_ms()) -> {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection, Timeout) ->
    openai_ws:recv_bytes(Connection, Timeout).

-doc "Idempotent session close with code 1000/empty reason; does not close the HTTP Client.".
-spec close(connection()) -> ok | {error, openai:error()}.
close(Connection) ->
    close(Connection, #{}).

-doc "Close with RFC client code and UTF-8 reason (at most 123 bytes); confirms active resource cleanup.".
-spec close(connection(), close_options()) -> ok | {error, openai:error()}.
close(Connection, Options) ->
    openai_ws:close(Connection, Options).
