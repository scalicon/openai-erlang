%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_responses_connection_content_part_buffer).

-moduledoc "Beta Responses connection-local audio buffer frames over the shared protocol pipeline.".

-export([create/2, append/2, delete/2]).

-doc "Send buffer creation; server acknowledgement and subsequent actions remain explicit.".
-spec create(
    openai_ws:connection(), openai_responses_connection_content_part_buffer:create_params()
) -> ok | {error, openai:error()}.
create(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        beta_responses,
        <<"content_part_buffer.create">>,
        Params,
        [buffer_id, content, stream_id],
        [buffer_id, content]
    ).

-doc "Send a base64 audio chunk without automatic replay or retry.".
-spec append(
    openai_ws:connection(), openai_responses_connection_content_part_buffer:append_params()
) -> ok | {error, openai:error()}.
append(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        beta_responses,
        <<"content_part_buffer.append">>,
        Params,
        [buffer_id, data, stream_id],
        [buffer_id, data]
    ).

-doc "Send explicit buffer deletion; send success does not assert remote completion.".
-spec delete(
    openai_ws:connection(), openai_responses_connection_content_part_buffer:delete_params()
) -> ok | {error, openai:error()}.
delete(Connection, Params) ->
    openai_protocol_event:send(
        Connection,
        beta_responses,
        <<"content_part_buffer.delete">>,
        Params,
        [buffer_id, stream_id],
        [buffer_id]
    ).
