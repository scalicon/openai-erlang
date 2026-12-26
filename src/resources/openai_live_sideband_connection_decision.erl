%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_sideband_connection_decision).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([create/2]).

-export_type([create_params/0]).

-doc "Request fields for the create operation, separate from transport settings.".
-type create_params() :: #{event_id := openai_request:named_value()}.

-doc "Send decision.create; successful send does not assert server acceptance or completion.".
-spec create(openai_ws:connection(), create_params()) -> ok | {error, openai:error()}.
create(Connection, Params) ->
    openai_protocol_event:send(
        Connection, live_sideband, <<"decision.create">>, Params, [event_id], [event_id]
    ).
