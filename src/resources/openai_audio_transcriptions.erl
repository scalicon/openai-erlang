%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_transcriptions).

-moduledoc "Pinned finite audio.transcriptions resources over the existing Client/Response/multipart pipeline.".

-export([create/2, create/3]).

-export_type([params/0, options/0, result/0]).
-export_type([create_params/0]).

-type object_value() ::
    openai_request:json_value() | #{atom() | binary() => object_value()} | [object_value()].
%% Finite named request contracts. All names also accept their binary spelling;
%% the builder rejects unknown names and atom/binary collisions before credentials.
%% omit/undefined omit a value; null is supplied JSON null, without server-policy
%% validation. Required groups below are checked independently of optional fields.
% create: required file, model.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `file`, `model`, `chunking_strategy`, `include`.
""".
-type create_params() :: #{
    file =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    model => binary() | null | omit | undefined,
    chunking_strategy => binary() | object_value() | null | omit | undefined,
    include => [binary()] | null | omit | undefined,
    keywords => [binary()] | null | omit | undefined,
    known_speaker_names => [binary()] | null | omit | undefined,
    known_speaker_references => [binary()] | null | omit | undefined,
    language => binary() | null | omit | undefined,
    languages => [binary()] | null | omit | undefined,
    prompt => binary() | null | omit | undefined,
    response_format => binary() | null | omit | undefined,
    stream => boolean() | null | omit | undefined,
    temperature => number() | null | omit | undefined,
    timestamp_granularities => [binary()] | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-doc "Resource arguments for audio transcriptions requests before wire encoding.".
-type params() :: create_params().
-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().
-doc """
Successful audio transcriptions operation in the requested response mode or a public error.
""".
-type result() :: openai:result() | openai_page:result().

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "Pinned audio.transcriptions.create; POST /audio/transcriptions. Named fields: file, model, chunking_strategy, include, keywords, known_speaker_names, known_speaker_references, language, languages, prompt, response_format, stream, temperature, timestamp_granularities.".
-spec create(openai:client(), create_params(), options()) -> result().
create(Client, Params, Options) ->
    openai:request_resource(
        Client,
        #{
            method => post,
            path => <<"/audio/transcriptions">>,
            resource_id => undefined,
            allowed_params => [
                file,
                model,
                chunking_strategy,
                include,
                keywords,
                known_speaker_names,
                known_speaker_references,
                language,
                languages,
                prompt,
                response_format,
                stream,
                temperature,
                timestamp_granularities
            ],
            required_param_sets => [[file, model]],
            response_kind => transcription,
            file_fields => [file],
            encoding => multipart,
            body_policy => always
        },
        Params,
        Options
    ).
