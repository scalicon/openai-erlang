%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_sideband_connection_session_output_audio_fixture).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([play/2]).

-export_type([play_params/0]).

-doc """
Request fields for the play operation, separate from transport settings. Required keys include
`audio`.
""".
-type play_params() :: #{
    audio := openai_request:named_value(), event_id => openai_request:named_value()
}.

-doc "Send session.output_audio.fixture.play; successful send does not assert server acceptance or completion.".
-spec play(openai_ws:connection(), play_params()) -> ok | {error, openai:error()}.
play(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        live_sideband,
        <<"session.output_audio.fixture.play">>,
        Params,
        [audio, event_id],
        [audio]
    ).
