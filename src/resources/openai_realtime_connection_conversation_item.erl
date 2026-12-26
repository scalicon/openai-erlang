%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_connection_conversation_item).

-moduledoc "Protocol-specific client event builders; no implicit HTTP requests or native device effects.".

-export([truncate/2, retrieve/2, delete/2, create/2]).

-export_type([truncate_params/0, retrieve_params/0, delete_params/0, create_params/0]).

-doc """
Request fields for the truncate operation, separate from transport settings. Required keys
include `audio_end_ms`, `content_index`, `item_id`.
""".
-type truncate_params() :: #{
    audio_end_ms := openai_request:named_value(),
    content_index := openai_request:named_value(),
    item_id := openai_request:named_value(),
    event_id => openai_request:named_value()
}.

-doc """
Request fields for the retrieve operation, separate from transport settings. Required keys
include `item_id`.
""".
-type retrieve_params() :: #{
    item_id := openai_request:named_value(), event_id => openai_request:named_value()
}.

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
    item := openai_request:named_value(),
    event_id => openai_request:named_value(),
    previous_item_id => openai_request:named_value()
}.

-doc "Send conversation.item.truncate; successful send does not assert server acceptance or completion.".
-spec truncate(openai_ws:connection(), truncate_params()) -> ok | {error, openai:error()}.
truncate(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        realtime,
        <<"conversation.item.truncate">>,
        Params,
        [audio_end_ms, content_index, item_id, event_id],
        [audio_end_ms, content_index, item_id]
    ).

-doc "Send conversation.item.retrieve; successful send does not assert server acceptance or completion.".
-spec retrieve(openai_ws:connection(), retrieve_params()) -> ok | {error, openai:error()}.
retrieve(Connection, Params) ->
    openai_protocol_event:send(
        Connection, realtime, <<"conversation.item.retrieve">>, Params, [item_id, event_id], [
            item_id
        ]
    ).

-doc "Send conversation.item.delete; successful send does not assert server acceptance or completion.".
-spec delete(openai_ws:connection(), delete_params()) -> ok | {error, openai:error()}.
delete(Connection, Params) ->
    openai_protocol_event:send(
        Connection, realtime, <<"conversation.item.delete">>, Params, [item_id, event_id], [item_id]
    ).

-doc "Send conversation.item.create; successful send does not assert server acceptance or completion.".
-spec create(openai_ws:connection(), create_params()) -> ok | {error, openai:error()}.
create(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        realtime,
        <<"conversation.item.create">>,
        Params,
        [item, event_id, previous_item_id],
        [item]
    ).
