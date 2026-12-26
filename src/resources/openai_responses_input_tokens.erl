%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_input_tokens).

-moduledoc """
Buffered input-token counting over the public Client pipeline.
Named fields follow the pinned Python client.responses.input_tokens.count signature. Typed text-input,
reasoning and text-format positions reuse the audited Responses subset; other
input/tool unions remain JSON-native, without recursive model-specific conversion.
""".

-export([count/2, count/3]).

-export_type([count_params/0, count_options/0]).

-type optional(T) :: T | omit | undefined.
-type object() :: #{binary() => openai_request:json_value() | omit | undefined}.
-type input_item() :: #{binary() => openai_request:json_value() | omit | undefined | [object()]}.
-type text_config() :: #{binary() => openai_request:json_value() | omit | undefined | object()}.
-doc """
Request fields for the count operation, separate from transport settings. Supported keys
include `conversation`, `input`, `instructions`, `model`.
""".
-type count_params() :: #{
    conversation => optional(binary() | object() | null),
    input => optional(binary() | [input_item()] | null),
    instructions => optional(binary() | null),
    model => optional(binary() | null),
    parallel_tool_calls => optional(boolean() | null),
    personality => optional(binary()),
    previous_response_id => optional(binary() | null),
    reasoning => optional(object() | null),
    text => optional(text_config() | null),
    tool_choice => optional(binary() | object() | null),
    tools => optional([object()] | null),
    truncation => optional(binary())
}.
-doc "Per-call settings for the count operation.".
-type count_options() :: openai_responses:model_options(input_token_count).

-doc """
Count input tokens with optional named Params; shorthand for count(Client, Params, #{}).
Equivalent to `count(Client, Params, #{})`.
""".
-spec count(openai:client(), count_params()) -> openai_responses:result().
count(Client, Params) ->
    count(Client, Params, #{}).

-doc """
POST /responses/input_tokens. No named parameter is locally required; use #{} for
the pinned no-argument call. Modes input_token_count (default), {raw,input_token_count}
and {body,input_token_count}
returns the distinct count model, not ordinary Response; output_text is invalid.
extra_body overrides named JSON shallowly; extra_headers/query, timeout and retries
reuse the Client pipeline. Raw bytes/metadata survive repeat parse and Client close.
This does not generate an answer, create a stored Response or implement a tokenizer.
Lazy Body mode uses explicit openai_body release; semantic SSE and full nested-union
coercion are not provided.
""".
-spec count(openai:client(), count_params(), count_options()) -> openai_responses:result().
count(Client, Params, Options) ->
    case openai_responses:prepare_body(Params, Options, input_token_count) of
        {ok, RequestOptions} ->
            openai:post(Client, <<"/responses/input_tokens">>, RequestOptions);
        {error, _} = Error ->
            Error
    end.
