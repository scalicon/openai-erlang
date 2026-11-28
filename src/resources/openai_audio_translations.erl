%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(openai_audio_translations).

-moduledoc "Pinned finite audio.translations resources over the existing Client/Response/multipart pipeline.".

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
-type create_params() :: #{
    file =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    model => binary() | null | omit | undefined,
    prompt => binary() | null | omit | undefined,
    response_format => binary() | null | omit | undefined,
    temperature => number() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-type params() :: create_params().
-type options() :: openai_request:resource_options().
-type result() :: openai:result() | openai_page:result().

-spec create(openai:client(), create_params()) -> result().
create(C, P) ->
    create(C, P, #{}).

-doc "Pinned audio.translations.create; POST /audio/translations. Named fields: file, model, prompt, response_format, temperature.".
-spec create(openai:client(), create_params(), options()) -> result().
create(C, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => <<"/audio/translations">>,
            resource_id => undefined,
            allowed_params => [file, model, prompt, response_format, temperature],
            required_param_sets => [[file, model]],
            response_kind => translation,
            file_fields => [file],
            encoding => multipart,
            body_policy => always
        },
        P,
        O
    ).
