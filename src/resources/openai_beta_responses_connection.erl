%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_responses_connection).

-moduledoc "Verified Responses WSS and finite client frames; opt-in recovery without frame replay or server-completion inference.".

-export([connect/2, create/2, steer/2, recv_bytes/1, recv_bytes/2, close/1, inject/2]).

-export_type([connection/0, connect_options/0, create_params/0, steer_params/0]).

-type connection() :: openai_realtime_connection:connection().

-type connect_options() :: #{
    extra_headers => openai_request:headers(),
    extra_query => openai_request:query(),
    websocket_connection_options => #{},
    on_reconnecting =>
        null
        | fun(
            (openai_realtime:reconnecting_event()) ->
                openai_realtime:reconnecting_overrides() | null
        ),
    max_retries => non_neg_integer(),
    initial_delay_ms => non_neg_integer(),
    max_delay_ms => non_neg_integer(),
    total_timeout_ms => openai:duration_ms()
}.

-type create_params() :: #{
    access_programs => map() | omit | undefined,
    background => boolean() | null | omit | undefined,
    context_management => [map()] | null | omit | undefined,
    conversation => binary() | map() | null | omit | undefined,
    generate => boolean() | omit | undefined,
    image => map() | omit | undefined,
    include => [binary()] | null | omit | undefined,
    input => binary() | [openai_request:named_value()] | omit | undefined,
    instructions => binary() | null | omit | undefined,
    max_output_tokens => integer() | null | omit | undefined,
    max_tool_calls => integer() | null | omit | undefined,
    metadata => #{binary() => binary()} | null | omit | undefined,
    model => binary() | omit | undefined,
    moderation => map() | null | omit | undefined,
    multi_agent => map() | null | omit | undefined,
    parallel_tool_calls => boolean() | null | omit | undefined,
    previous_response_id => binary() | null | omit | undefined,
    prompt => map() | null | omit | undefined,
    prompt_cache_key => binary() | null | omit | undefined,
    prompt_cache_options => map() | omit | undefined,
    prompt_cache_retention => binary() | null | omit | undefined,
    reasoning => map() | null | omit | undefined,
    safety_identifier => binary() | null | omit | undefined,
    service_tier => binary() | null | omit | undefined,
    store => boolean() | null | omit | undefined,
    stream => boolean() | null | omit | undefined,
    stream_id => binary() | omit | undefined,
    stream_options => map() | null | omit | undefined,
    temperature => number() | null | omit | undefined,
    text => map() | omit | undefined,
    tool_choice => binary() | map() | omit | undefined,
    tools => [map()] | omit | undefined,
    top_logprobs => integer() | null | omit | undefined,
    top_p => number() | null | omit | undefined,
    truncation => binary() | null | omit | undefined,
    user => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-type steer_params() :: #{
    input := binary() | [openai_request:named_value()], previous_response_id := binary()
}.

-spec connect(openai:client(), connect_options()) -> {ok, connection()} | {error, openai:error()}.
connect(Client, Options) ->
    openai_responses_ws:connect(Client, Options).

-spec create(connection(), create_params()) -> ok | {error, openai:error()}.
create(Connection, Params) ->
    openai_responses_ws:send(Connection, beta, create, Params).

-spec steer(connection(), steer_params()) -> ok | {error, openai:error()}.
steer(Connection, Params) ->
    openai_responses_ws:send(Connection, beta, steer, Params).

-spec recv_bytes(connection()) -> {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection) ->
    recv_bytes(Connection, null).

-spec recv_bytes(connection(), openai:duration_ms()) -> {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection, Timeout) ->
    openai_realtime_connection:recv_bytes(Connection, Timeout).

-spec close(connection()) -> ok | {error, openai:error()}.
close(Connection) ->
    openai_realtime_connection:close(Connection).

-spec inject(connection(), #{input := [openai_request:named_value()], response_id := binary()}) ->
    ok | {error, openai:error()}.
inject(Connection, Params) ->
    openai_responses_ws:send(Connection, beta, inject, Params).
