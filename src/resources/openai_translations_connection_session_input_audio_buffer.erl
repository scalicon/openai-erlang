%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_translations_connection_session_input_audio_buffer).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([append/2]).

-export_type([append_params/0]).

-doc """
Request fields for the append operation, separate from transport settings. Required keys
include `audio`.
""".
-type append_params() :: #{
    audio := openai_request:named_value(), event_id => openai_request:named_value()
}.

-doc "Send session.input_audio_buffer.append; successful send does not assert server acceptance or completion.".
-spec append(openai_ws:connection(), append_params()) -> ok | {error, openai:error()}.
append(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        translations,
        <<"session.input_audio_buffer.append">>,
        Params,
        [audio, event_id],
        [audio]
    ).
