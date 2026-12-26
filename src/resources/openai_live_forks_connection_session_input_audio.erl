%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_forks_connection_session_input_audio).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([unmute/2, mute/2, append/2]).

-export_type([unmute_params/0, mute_params/0, append_params/0]).

-doc "Request fields for the unmute operation, separate from transport settings.".
-type unmute_params() :: #{event_id => openai_request:named_value()}.

-doc "Request fields for the mute operation, separate from transport settings.".
-type mute_params() :: #{event_id => openai_request:named_value()}.

-doc """
Request fields for the append operation, separate from transport settings. Required keys
include `audio`.
""".
-type append_params() :: #{
    audio := openai_request:named_value(), event_id => openai_request:named_value()
}.

-doc "Send session.input_audio.unmute; successful send does not assert server acceptance or completion.".
-spec unmute(openai_ws:connection(), unmute_params()) -> ok | {error, openai:error()}.
unmute(Connection, Params) ->
    openai_protocol_event:send(
        Connection, live_forks, <<"session.input_audio.unmute">>, Params, [event_id], []
    ).

-doc "Send session.input_audio.mute; successful send does not assert server acceptance or completion.".
-spec mute(openai_ws:connection(), mute_params()) -> ok | {error, openai:error()}.
mute(Connection, Params) ->
    openai_protocol_event:send(
        Connection, live_forks, <<"session.input_audio.mute">>, Params, [event_id], []
    ).

-doc "Send session.input_audio.append; successful send does not assert server acceptance or completion.".
-spec append(openai_ws:connection(), append_params()) -> ok | {error, openai:error()}.
append(Connection, Params) ->
    openai_protocol_event:send(
        Connection, live_forks, <<"session.input_audio.append">>, Params, [audio, event_id], [audio]
    ).
