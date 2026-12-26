%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_connection_output_audio_buffer).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([clear/2]).

-export_type([clear_params/0]).

-doc "Request fields for the clear operation, separate from transport settings.".
-type clear_params() :: #{event_id => openai_request:named_value()}.

-doc "Send output_audio_buffer.clear; successful send does not assert server acceptance or completion.".
-spec clear(openai_ws:connection(), clear_params()) -> ok | {error, openai:error()}.
clear(Connection, Params) ->
    openai_protocol_event:send(
        Connection, realtime, <<"output_audio_buffer.clear">>, Params, [event_id], []
    ).
