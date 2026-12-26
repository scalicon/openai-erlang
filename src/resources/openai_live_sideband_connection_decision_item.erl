%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live_sideband_connection_decision_item).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([delete/2, create/2]).

-export_type([delete_params/0, create_params/0]).

-doc """
Request fields for the delete operation, separate from transport settings. Required keys
include `item_id`.
""".
-type delete_params() :: #{
    item_id := openai_request:named_value(), event_id => openai_request:named_value()
}.

-doc """
Request fields for the create operation, separate from transport settings. Required keys
include `item`.
""".
-type create_params() :: #{
    item := openai_request:named_value(), event_id => openai_request:named_value()
}.

-doc "Send decision.item.delete; successful send does not assert server acceptance or completion.".
-spec delete(openai_ws:connection(), delete_params()) -> ok | {error, openai:error()}.
delete(Connection, Params) ->
    openai_protocol_event:send(
        Connection, live_sideband, <<"decision.item.delete">>, Params, [item_id, event_id], [
            item_id
        ]
    ).

-doc "Send decision.item.create; successful send does not assert server acceptance or completion.".
-spec create(openai_ws:connection(), create_params()) -> ok | {error, openai:error()}.
create(Connection, Params) ->
    openai_protocol_event:send(
        Connection, live_sideband, <<"decision.item.create">>, Params, [item, event_id], [item]
    ).
