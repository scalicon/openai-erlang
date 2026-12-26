%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_connection_input_audio_buffer).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([commit/2, clear/2, append/2]).

-export_type([commit_params/0, clear_params/0, append_params/0]).

-doc "Request fields for the commit operation, separate from transport settings.".
-type commit_params() :: #{event_id => openai_request:named_value()}.

-doc "Request fields for the clear operation, separate from transport settings.".
-type clear_params() :: #{event_id => openai_request:named_value()}.

-doc """
Request fields for the append operation, separate from transport settings. Required keys
include `audio`.
""".
-type append_params() :: #{
    audio := openai_request:named_value(), event_id => openai_request:named_value()
}.

-doc "Send input_audio_buffer.commit; successful send does not assert server acceptance or completion.".
-spec commit(openai_ws:connection(), commit_params()) -> ok | {error, openai:error()}.
commit(Connection, Params) ->
    openai_protocol_event:send(
        Connection, realtime, <<"input_audio_buffer.commit">>, Params, [event_id], []
    ).

-doc "Send input_audio_buffer.clear; successful send does not assert server acceptance or completion.".
-spec clear(openai_ws:connection(), clear_params()) -> ok | {error, openai:error()}.
clear(Connection, Params) ->
    openai_protocol_event:send(
        Connection, realtime, <<"input_audio_buffer.clear">>, Params, [event_id], []
    ).

-doc "Send input_audio_buffer.append; successful send does not assert server acceptance or completion.".
-spec append(openai_ws:connection(), append_params()) -> ok | {error, openai:error()}.
append(Connection, Params) ->
    openai_protocol_event:send(
        Connection, realtime, <<"input_audio_buffer.append">>, Params, [audio, event_id], [audio]
    ).
