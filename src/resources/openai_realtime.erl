%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%% See LICENSE.md in the project root for the full license text.

-module(openai_realtime).

-moduledoc "Stable Realtime direct WSS opening; raw Connection subset only.".

-export([connect/2]).

-export_type([connect_options/0]).

-type connect_options() :: openai_ws_request:options().

-doc """
Open a direct verified WSS connection and return after upgrade. Counterpart:
OpenAI.realtime.connect(...).enter() / AsyncOpenAI context entry.
model/call_id are optional binaries; extra_query/extra_headers override defaults.
websocket_connection_options must be empty and on_reconnecting null. Unsupported
proxy/mTLS/native/reconnect options fail before credentials or networking.
total_timeout_ms is an optional Erlang opening deadline, inherited from Client.
The caller owns reads/lifecycle. An opened Connection survives HTTP `openai:close/1`.
""".
-spec connect(openai:client(), connect_options()) ->
    {ok, openai_realtime_connection:connection()} | {error, openai:error()}.
connect(Client, Options) ->
    openai_ws:connect(Client, Options).
