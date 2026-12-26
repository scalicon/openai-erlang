%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_sideband_connection_session).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([update/2, close/2]).

-export_type([update_params/0, close_params/0]).

-doc """
Request fields for the update operation, separate from transport settings. Required keys
include `session`.
""".
-type update_params() :: #{
    session := openai_request:named_value(), event_id => openai_request:named_value()
}.

-doc "Request fields for the close operation, separate from transport settings.".
-type close_params() :: #{event_id => openai_request:named_value()}.

-doc "Send session.update; successful send does not assert server acceptance or completion.".
-spec update(openai_ws:connection(), update_params()) -> ok | {error, openai:error()}.
update(Connection, Params) ->
    openai_protocol_event:send(
        Connection, live_sideband, <<"session.update">>, Params, [session, event_id], [session]
    ).

-doc "Send session.close; successful send does not assert server acceptance or completion.".
-spec close(openai_ws:connection(), close_params()) -> ok | {error, openai:error()}.
close(Connection, Params) ->
    openai_protocol_event:send(
        Connection, live_sideband, <<"session.close">>, Params, [event_id], []
    ).
