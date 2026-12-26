%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_responses_connection).

-moduledoc "Verified Responses WSS and finite client frames; opt-in recovery without frame replay or server-completion inference.".

-export([
    send/2,
    recv/1, recv/2,
    parse_event/1,
    on/3,
    off/3,
    once/3,
    dispatch_events/1,
    send_raw/2,
    close/2
]).

-export([connect/2, create/2, steer/2, recv_bytes/1, recv_bytes/2, close/1, inject/2]).

-export_type([connection/0, connect_options/0, create_params/0, steer_params/0]).

-doc "WebSocket connection handle. Close it to release the transport.".
-type connection() :: openai_realtime_connection:connection().

-doc "Overrides applied when opening a WebSocket connection.".
-type connect_options() :: #{
    extra_headers => openai_request:headers(),
    extra_query => openai_request:query(),
    websocket_connection_options => openai_ws_options:options(),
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

-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `access_programs`, `background`, `background_options`, `context_management`.
""".
-type create_params() :: #{
    access_programs => map() | omit | undefined,
    background => boolean() | null | omit | undefined,
    background_options => map() | omit | undefined,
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
    storage_routing => map() | omit | undefined,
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

-doc """
Request fields for the steer operation, separate from transport settings. Required keys include
`input`.
""".
-type steer_params() :: #{
    input := binary() | [openai_request:named_value()], previous_response_id := binary()
}.

-doc """
Open a verified Responses WebSocket with the supplied connection options. The caller owns the
connection and must close it after use.
""".
-spec connect(openai:client(), connect_options()) -> {ok, connection()} | {error, openai:error()}.
connect(Client, Options) ->
    openai_responses_ws:connect(Client, Options, beta_responses).

-doc """
Send a response creation event. A successful send does not imply that generation has
completed.
""".
-spec create(connection(), create_params()) -> ok | {error, openai:error()}.
create(Connection, Params) ->
    openai_responses_ws:send(Connection, beta, create, Params).

-doc "Send steering input with the previous response ID. Read subsequent events separately.".
-spec steer(connection(), steer_params()) -> ok | {error, openai:error()}.
steer(Connection, Params) ->
    openai_responses_ws:send(Connection, beta, steer, Params).

-doc "Equivalent to `recv_bytes(Connection, null)`.".
-spec recv_bytes(connection()) -> {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection) ->
    recv_bytes(Connection, null).

-doc """
Read the next unparsed message as bytes. The timeout is in milliseconds. Use null to wait
indefinitely or zero to poll.
""".
-spec recv_bytes(connection(), openai:duration_ms()) -> {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection, Timeout) ->
    openai_protocol_connection:recv_bytes(Connection, beta_responses, Timeout).

-doc "Equivalent to `close(Connection, #{})`.".
-spec close(connection()) -> ok | {error, openai:error()}.
close(Connection) ->
    close(Connection, #{}).

-doc "Send input items to the specified response without waiting for a server event.".
-spec inject(connection(), #{input := [openai_request:named_value()], response_id := binary()}) ->
    ok | {error, openai:error()}.
inject(Connection, Params) ->
    openai_responses_ws:send(Connection, beta, inject, Params).

-doc "Serialize a protocol event; transport acknowledgement is not server acceptance.".
-spec send(connection(), map() | openai_response:response()) -> ok | {error, openai:error()}.
send(Connection, Event) -> openai_protocol_connection:send(Connection, beta_responses, Event).

-doc """
Consume the owner queue; timeout uses milliseconds, null unlimited, zero poll. Equivalent to
`recv(Connection, null)`.
""".
-spec recv(connection()) -> {ok, openai_protocol_connection:event()} | {error, openai:error()}.
recv(Connection) -> recv(Connection, null).

-doc "Consume the owner queue; timeout uses milliseconds, null unlimited, zero poll.".
-spec recv(connection(), openai:duration_ms()) ->
    {ok, openai_protocol_connection:event()} | {error, openai:error()}.
recv(Connection, Timeout) -> openai_protocol_connection:recv(Connection, beta_responses, Timeout).

-doc "Pure pinned event construction; preserves unknown fields and JSON-native fallback.".
-spec parse_event(binary()) -> {ok, openai_protocol_connection:event()} | {error, openai:error()}.
parse_event(Bytes) -> openai_protocol_connection:parse(beta_responses, Bytes).

-doc "Append an explicit event handler; duplicate registrations are retained.".
-spec on(connection(), binary(), fun((openai_protocol_connection:event()) -> term())) ->
    ok | {error, openai:error()}.
on(Connection, Type, Handler) ->
    openai_protocol_connection:on(Connection, beta_responses, Type, Handler).

-doc "Remove the first matching event/handler registration.".
-spec off(connection(), binary(), fun((openai_protocol_connection:event()) -> term())) ->
    ok | {error, openai:error()}.
off(Connection, Type, Handler) ->
    openai_protocol_connection:off(Connection, beta_responses, Type, Handler).

-doc "Register a handler removed from the snapshot before its first dispatch.".
-spec once(connection(), binary(), fun((openai_protocol_connection:event()) -> term())) ->
    ok | {error, openai:error()}.
once(Connection, Type, Handler) ->
    openai_protocol_connection:once(Connection, beta_responses, Type, Handler).

-doc "Consume the owner event queue and invoke registered handlers in the caller.".
-spec dispatch_events(connection()) -> ok | {error, openai:error()}.
dispatch_events(Connection) ->
    openai_protocol_connection:dispatch_events(Connection, beta_responses).

-doc "Send one complete text or binary message without JSON transformation.".
-spec send_raw(connection(), openai_ws:message()) -> ok | {error, openai:error()}.
send_raw(Connection, Message) ->
    openai_protocol_connection:send_raw(Connection, beta_responses, Message).

-doc "Close this namespace connection and confirm network/actor cleanup.".
-spec close(connection(), openai_realtime_connection:close_options()) ->
    ok | {error, openai:error()}.
close(Connection, Options) -> openai_protocol_connection:close(Connection, beta_responses, Options).
