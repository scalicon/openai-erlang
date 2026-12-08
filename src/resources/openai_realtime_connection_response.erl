%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_connection_response).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([create/2, cancel/2]).

-export_type([create_params/0, cancel_params/0]).

-type create_params() :: #{
    event_id => openai_request:named_value(), response => openai_request:named_value()
}.

-type cancel_params() :: #{
    event_id => openai_request:named_value(), response_id => openai_request:named_value()
}.

-doc "Send response.create; successful send does not assert server acceptance or completion.".
-spec create(openai_ws:connection(), create_params()) -> ok | {error, openai:error()}.
create(Connection, Params) ->
    openai_protocol_event:send(
        Connection, realtime, <<"response.create">>, Params, [event_id, response], []
    ).

-doc "Send response.cancel; successful send does not assert server acceptance or completion.".
-spec cancel(openai_ws:connection(), cancel_params()) -> ok | {error, openai:error()}.
cancel(Connection, Params) ->
    openai_protocol_event:send(
        Connection, realtime, <<"response.cancel">>, Params, [event_id, response_id], []
    ).
