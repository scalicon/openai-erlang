%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_sideband_connection_transport_dtmf).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([send/2]).

-export_type([send_params/0]).

-doc """
Request fields for the send operation, separate from transport settings. Required keys include
`event`.
""".
-type send_params() :: #{
    event := openai_request:named_value(), event_id => openai_request:named_value()
}.

-doc "Send transport.dtmf.send; successful send does not assert server acceptance or completion.".
-spec send(openai_ws:connection(), send_params()) -> ok | {error, openai:error()}.
send(Connection, Params) ->
    openai_protocol_event:send(
        Connection, live_sideband, <<"transport.dtmf.send">>, Params, [event, event_id], [event]
    ).
