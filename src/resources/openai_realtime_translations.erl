%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_translations).

-moduledoc "Open a verified, protocol-specific WebSocket Connection; no implicit media devices.".

-export([connect/2]).

-doc "Open verified WSS and return after upgrade; caller owns reads and explicit close.".
-spec connect(openai:client(), openai_ws_request:options()) ->
    {ok, openai_realtime_translations_connection:connection()} | {error, openai:error()}.
connect(Client, Options) -> openai_ws:connect(Client, Options, translations).
