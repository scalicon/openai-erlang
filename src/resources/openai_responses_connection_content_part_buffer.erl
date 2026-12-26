%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_connection_content_part_buffer).

-moduledoc "Responses connection-local audio buffer control frames; no polling, replay, devices or HTTP requests.".

-export([create/2, append/2, delete/2]).

-export_type([create_params/0, append_params/0, delete_params/0]).

-doc """
Request fields for the create operation, separate from transport settings. Required keys
include `buffer_id`.
""".
-type create_params() :: #{
    buffer_id := binary(), content := map(), stream_id => binary() | omit | undefined
}.
-doc """
Request fields for the append operation, separate from transport settings. Required keys
include `buffer_id`, `data`.
""".
-type append_params() :: #{
    buffer_id := binary(),
    data := binary() | {bytes, binary()} | {path, file:filename_all()} | {io, file:io_device()},
    stream_id => binary() | omit | undefined
}.
-doc "Request fields for the delete operation, separate from transport settings.".
-type delete_params() :: #{buffer_id := binary(), stream_id => binary() | omit | undefined}.

-doc "Send content_part_buffer.create; wait for the server acknowledgement before appending. Send success is not server acceptance.".
-spec create(openai_ws:connection(), create_params()) -> ok | {error, openai:error()}.
create(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        responses,
        <<"content_part_buffer.create">>,
        Params,
        [buffer_id, content, stream_id],
        [buffer_id, content]
    ).

-doc "Send one independently base64-encoded audio chunk; no automatic retry or replay after uncertain acceptance.".
-spec append(openai_ws:connection(), append_params()) -> ok | {error, openai:error()}.
append(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        responses,
        <<"content_part_buffer.append">>,
        Params,
        [buffer_id, data, stream_id],
        [buffer_id, data]
    ).

-doc "Send content_part_buffer.delete for an unused buffer; successful send does not confirm deletion.".
-spec delete(openai_ws:connection(), delete_params()) -> ok | {error, openai:error()}.
delete(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        responses,
        <<"content_part_buffer.delete">>,
        Params,
        [buffer_id, stream_id],
        [buffer_id]
    ).
