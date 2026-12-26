%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_connection_session).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([update/2]).

-export_type([update_params/0]).

-doc """
Request fields for the update operation, separate from transport settings. Required keys
include `session`.
""".
-type update_params() :: #{
    session := openai_request:named_value(), event_id => openai_request:named_value()
}.

-doc "Send session.update; successful send does not assert server acceptance or completion.".
-spec update(openai_ws:connection(), update_params()) -> ok | {error, openai:error()}.
update(Connection, Params) ->
    openai_protocol_event:send(
        Connection, realtime, <<"session.update">>, Params, [session, event_id], [session]
    ).
