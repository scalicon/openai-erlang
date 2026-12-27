%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_voices).

-moduledoc "Pinned finite audio.voices resources over the existing Client/Response/multipart pipeline.".

-export([create/2, create/3, delete/2, delete/3]).

-export_type([params/0, options/0, result/0]).
-export_type([create_params/0]).

-type object_value() ::
    openai_request:json_value() | #{atom() | binary() => object_value()} | [object_value()].
%% Finite named request contracts. All names also accept their binary spelling;
%% the builder rejects unknown names and atom/binary collisions before credentials.
%% omit/undefined omit a value; null is supplied JSON null, without server-policy
%% validation. Required groups below are checked independently of optional fields.
% create: required name + audio_sample + consent OR name + prompt + type.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `audio_sample`, `consent`, `name`, `type`.
""".
-type create_params() :: #{
    audio_sample =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    consent => binary() | null | omit | undefined,
    name => binary() | null | omit | undefined,
    type => binary() | null | omit | undefined,
    prompt => binary() | null | omit | undefined,
    model => binary() | null | omit | undefined,
    script_hint => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-doc "Resource arguments for audio voices requests before wire encoding.".
-type params() :: create_params().
-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().
-doc "Successful audio voices operation in the requested response mode or a public error.".
-type result() :: openai:result() | openai_page:result().

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "Pinned audio.voices.create; POST /audio/voices. Named fields: audio_sample, consent, name, type, prompt, model, script_hint.".
-spec create(openai:client(), create_params(), options()) -> result().
create(Client, Params, Options) ->
    openai:request_resource(
        Client,
        #{
            method => post,
            path => <<"/audio/voices">>,
            resource_id => undefined,
            allowed_params => [audio_sample, consent, name, type, prompt, model, script_hint],
            required_param_sets => [[name, audio_sample, consent], [name, prompt, type]],
            response_kind => voice,
            file_fields => [audio_sample],
            encoding => multipart,
            body_policy => always
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, ID, #{})`.".
-spec delete(openai:client(), binary()) -> result().
delete(Client, ID) ->
    delete(Client, ID, #{}).

-doc "Pinned audio.voices.delete; DELETE /audio/voices/{voice_id}. Named fields: .".
-spec delete(openai:client(), binary(), options()) -> result().
delete(Client, ID, Options) ->
    openai:request_resource(
        Client,
        #{
            method => delete,
            path => {<<"/audio/voices/">>, <<"">>},
            resource_id => ID,
            allowed_params => [],
            required_param_sets => [[]],
            response_kind => voice_deleted,
            file_fields => [],
            encoding => json,
            body_policy => extras_only
        },
        #{},
        Options
    ).
