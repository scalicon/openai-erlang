%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_sideband_connection_session_instructions).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([append/2]).

-export_type([append_params/0]).

-doc """
Request fields for the append operation, separate from transport settings. Required keys
include `content`, `delegation_id`.
""".
-type append_params() :: #{
    content := openai_request:named_value(),
    delegation_id := openai_request:named_value(),
    event_id => openai_request:named_value()
}.

-doc "Send session.instructions.append; successful send does not assert server acceptance or completion.".
-spec append(openai_ws:connection(), append_params()) -> ok | {error, openai:error()}.
append(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        live_sideband,
        <<"session.instructions.append">>,
        Params,
        [content, delegation_id, event_id],
        [content, delegation_id]
    ).
