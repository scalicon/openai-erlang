%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_ws).

-moduledoc false.

-export([connect/2, connect/3, send/4]).

-doc "Equivalent to `connect(Client, Options, responses)`.".
-spec connect(openai:client(), map()) ->
    {ok, openai_realtime_connection:connection()} | {error, openai:error()}.
connect(Client, Options) -> connect(Client, Options, responses).

-doc "Open a Responses WebSocket using the selected protocol and connection options.".
-spec connect(openai:client(), map(), responses | beta_responses) ->
    {ok, openai_realtime_connection:connection()} | {error, openai:error()}.
connect(Client, Options, Namespace) when is_map(Options) ->
    case
        lists:all(
            fun(Key) ->
                lists:member(Key, [
                    extra_headers,
                    extra_query,
                    websocket_connection_options,
                    on_reconnecting,
                    total_timeout_ms,
                    max_retries,
                    initial_delay_ms,
                    max_delay_ms,
                    max_queue_size
                ])
            end,
            maps:keys(Options)
        )
    of
        true -> openai_ws:connect(Client, Options, Namespace);
        false -> invalid()
    end;
connect(_, _, _) ->
    invalid().

-doc "Send a Responses operation after checking its event schema.".
-spec send(openai_realtime_connection:connection(), stable | beta, create | steer | inject, map()) ->
    ok | {error, openai:error()}.
send(Connection, Namespace, Method, Params) ->
    try
        {Names, Required, Event} = operation(Namespace, Method),
        {ok, Named} = openai_request:resource_params(Params, Names),
        true = lists:all(
            fun(Key) ->
                maps:is_key(Key, Named) andalso
                    not lists:member(maps:get(Key, Named), [omit, undefined])
            end,
            Required
        ),
        Schema = schema(Namespace, Method),
        {ok, JSON} = openai_request:typed_json(Named, Schema),
        Bytes = iolist_to_binary(json:encode(JSON#{<<"type">> => Event})),
        Protocol =
            case Namespace of
                stable -> responses;
                beta -> beta_responses
            end,
        openai_protocol_connection:send_raw(Connection, Protocol, {text, Bytes})
    catch
        _:_ -> invalid()
    end.

%% Select the declared event type for this protocol.
-spec schema(beta | stable, create | inject | steer) -> <<_:64, _:_*8>>.
schema(stable, create) ->
    <<"openai.types.responses.responses_client_event_param:ResponseCreate">>;
schema(beta, create) ->
    <<"openai.types.beta.beta_responses_client_event_param:ResponseCreate">>;
schema(stable, steer) ->
    <<"openai.types.responses.response_steer_event_param:ResponseSteerEventParam">>;
schema(beta, steer) ->
    <<"openai.types.beta.beta_response_steer_event_param:BetaResponseSteerEventParam">>;
schema(beta, inject) ->
    <<"openai.types.beta.beta_response_inject_event_param:BetaResponseInjectEventParam">>.

%% Map the requested action to its wire operation.
-spec operation('beta' | 'stable', 'create' | 'inject' | 'steer') ->
    {[atom(), ...], [<<_:40, _:_*24>>], <<_:64, _:_*8>>}.
operation(Namespace, create) when Namespace =:= stable; Namespace =:= beta ->
    Common = [
        access_programs,
        background,
        background_options,
        context_management,
        conversation,
        generate,
        image,
        include,
        input,
        instructions,
        max_output_tokens,
        max_tool_calls,
        metadata,
        model,
        moderation,
        parallel_tool_calls,
        previous_response_id,
        prompt,
        prompt_cache_key,
        prompt_cache_options,
        prompt_cache_retention,
        reasoning,
        safety_identifier,
        service_tier,
        storage_routing,
        store,
        stream,
        stream_id,
        stream_options,
        temperature,
        text,
        tool_choice,
        tools,
        top_logprobs,
        top_p,
        truncation,
        user
    ],
    Names =
        case Namespace of
            stable -> Common;
            beta -> [multi_agent | Common]
        end,
    {Names, [], <<"response.create">>};
operation(Namespace, steer) when Namespace =:= stable; Namespace =:= beta ->
    {
        [input, previous_response_id],
        [<<"input">>, <<"previous_response_id">>],
        <<"response.steer">>
    };
operation(beta, inject) ->
    {[input, response_id], [<<"input">>, <<"response_id">>], <<"response.inject">>}.

%% Reject a malformed Responses WebSocket argument.
-spec invalid() -> {error, openai:error()}.
invalid() ->
    {error, #{
        kind => invalid_argument, message => <<"Invalid Responses WebSocket frame or options">>
    }}.
