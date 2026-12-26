%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime).

-moduledoc "Stable Realtime verified WSS opening, typed/raw events, checked CONNECT and opt-in recovery.".

-export([connect/2]).

-export_type([connect_options/0, reconnecting_event/0, reconnecting_overrides/0]).

-doc "Information passed to the reconnect callback before another handshake.".
-type reconnecting_event() :: #{
    attempt := pos_integer(),
    max_attempts := non_neg_integer(),
    delay_ms := non_neg_integer(),
    close_code := integer(),
    extra_query := openai_request:query(),
    extra_headers := openai_request:headers()
}.

-doc "Replacement handshake options for one reconnect attempt.".
-type reconnecting_overrides() :: #{
    extra_query => openai_request:query(),
    extra_headers => openai_request:headers(),
    abort => boolean()
}.

-doc "Overrides applied when opening a WebSocket connection.".
-type connect_options() :: openai_ws_request:options().

-doc """
Open a verified WSS connection and return after upgrade. Counterpart:
OpenAI.realtime.connect(...).enter() / AsyncOpenAI context entry.
model/call_id are optional binaries; extra_query/extra_headers override defaults.
websocket_connection_options accepts the documented bounded subset. on_reconnecting is opt-in; it receives
a reconnecting_event map and returns null or reconnecting_overrides. Direct and
CONNECT target TLS verification remain mandatory; native backends are not added.
total_timeout_ms is an optional Erlang opening deadline, inherited from Client.
The caller owns reads/lifecycle. An opened Connection survives HTTP `openai:close/1`.
""".
-spec connect(openai:client(), connect_options()) ->
    {ok, openai_realtime_connection:connection()} | {error, openai:error()}.
connect(Client, Options) ->
    openai_ws:connect(Client, Options).
