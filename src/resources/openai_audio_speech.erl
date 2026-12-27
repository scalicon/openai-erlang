%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_speech).

-moduledoc "Pinned finite audio.speech resources over the existing Client/Response/multipart pipeline.".

-export([create/2, create/3]).

-export_type([params/0, options/0, result/0]).
-export_type([create_params/0]).

-type object_value() ::
    openai_request:json_value() | #{atom() | binary() => object_value()} | [object_value()].
%% Finite named request contracts. All names also accept their binary spelling;
%% the builder rejects unknown names and atom/binary collisions before credentials.
%% omit/undefined omit a value; null is supplied JSON null, without server-policy
%% validation. Required groups below are checked independently of optional fields.
% create: required input, model, voice.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `input`, `model`, `voice`, `instructions`.
""".
-type create_params() :: #{
    input => binary() | null | omit | undefined,
    model => binary() | null | omit | undefined,
    voice => binary() | object_value() | null | omit | undefined,
    instructions => binary() | null | omit | undefined,
    response_format => binary() | null | omit | undefined,
    speed => number() | null | omit | undefined,
    stream_format => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-doc "Resource arguments for audio speech requests before wire encoding.".
-type params() :: create_params().
-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().
-doc "Successful audio speech operation in the requested response mode or a public error.".
-type result() :: openai:result() | openai_page:result().

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "Pinned audio.speech.create; POST /audio/speech. Named fields: input, model, voice, instructions, response_format, speed, stream_format.".
-spec create(openai:client(), create_params(), options()) -> result().
create(Client, Params, Options) ->
    openai:request_resource(
        Client,
        #{
            method => post,
            path => <<"/audio/speech">>,
            resource_id => undefined,
            allowed_params => [
                input, model, voice, instructions, response_format, speed, stream_format
            ],
            required_param_sets => [[input, model, voice]],
            response_kind => file_bytes,
            file_fields => [],
            encoding => json,
            body_policy => always
        },
        Params,
        Options
    ).
