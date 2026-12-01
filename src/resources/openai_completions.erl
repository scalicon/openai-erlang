%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_completions).

-moduledoc "Finite completions resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/2, create/3]).

-export_type([options/0, create_params/0]).

%% Wire string enum values retain their exact API spelling; specs use binary().
%% ["gpt-3.5-turbo-instruct", "davinci-002", "babbage-002"]
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: model, prompt.
-type create_params() :: #{
    model => binary() | omit | undefined,
    prompt => binary() | [binary()] | [integer()] | [[integer()]] | null | omit | undefined,
    best_of => integer() | null | omit | undefined,
    echo => boolean() | null | omit | undefined,
    frequency_penalty => number() | null | omit | undefined,
    logit_bias => #{binary() => integer()} | null | omit | undefined,
    logprobs => integer() | null | omit | undefined,
    max_tokens => integer() | null | omit | undefined,
    n => integer() | null | omit | undefined,
    presence_penalty => number() | null | omit | undefined,
    seed => integer() | null | omit | undefined,
    stop => binary() | [binary()] | null | omit | undefined,
    stream => boolean() | null | omit | undefined,
    stream_options =>
        chat_completion_stream_options_param__chat_completion_stream_options_param()
        | null
        | omit
        | undefined,
    suffix => binary() | null | omit | undefined,
    temperature => number() | null | omit | undefined,
    top_p => number() | null | omit | undefined,
    user => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type chat_completion_stream_options_param__chat_completion_stream_options_param() :: #{
    include_obfuscation => boolean() | omit | undefined,
    include_usage => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /completions; required Params model, prompt; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/completions">>],
            keys => [
                model,
                prompt,
                best_of,
                echo,
                frequency_penalty,
                logit_bias,
                logprobs,
                max_tokens,
                n,
                presence_penalty,
                seed,
                stop,
                stream,
                stream_options,
                suffix,
                temperature,
                top_p,
                user
            ],
            required => [model, prompt],
            schema =>
                <<"openai.types.completion_create_params:CompletionCreateParamsNonStreaming">>,
            mode => completion,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
