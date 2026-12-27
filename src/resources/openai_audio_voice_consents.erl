%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_voice_consents).

-moduledoc "Pinned finite audio.voice_consents resources over the existing Client/Response/multipart pipeline.".

-export([
    create/2, create/3,
    retrieve/2, retrieve/3,
    update/3, update/4,
    list/2, list/3,
    delete/2, delete/3
]).

-export_type([params/0, options/0, result/0]).
-export_type([create_params/0, update_params/0, list_params/0]).

-type object_value() ::
    openai_request:json_value() | #{atom() | binary() => object_value()} | [object_value()].
%% Finite named request contracts. All names also accept their binary spelling;
%% the builder rejects unknown names and atom/binary collisions before credentials.
%% omit/undefined omit a value; null is supplied JSON null, without server-policy
%% validation. Required groups below are checked independently of optional fields.
% create: required language, name, recording.
% update: required name.
% list: required none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `language`, `name`, `recording`.
""".
-type create_params() :: #{
    language => binary() | null | omit | undefined,
    name => binary() | null | omit | undefined,
    recording =>
        openai_upload:part() | [openai_upload:part()] | object_value() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `name`.
""".
-type update_params() :: #{
    name => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`.
""".
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-doc "Resource arguments for audio voice consents requests before wire encoding.".
-type params() :: create_params() | update_params() | list_params().
-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().
-doc """
Successful audio voice consents operation in the requested response mode or a public error.
""".
-type result() :: openai:result() | openai_page:result().

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "Pinned audio.voice_consents.create; POST /audio/voice_consents. Named fields: language, name, recording.".
-spec create(openai:client(), create_params(), options()) -> result().
create(Client, Params, Options) ->
    openai:request_resource(
        Client,
        #{
            method => post,
            path => <<"/audio/voice_consents">>,
            resource_id => undefined,
            allowed_params => [language, name, recording],
            required_param_sets => [[language, name, recording]],
            response_kind => voice_consent,
            file_fields => [recording],
            encoding => multipart,
            body_policy => always
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, ID, #{})`.".
-spec retrieve(openai:client(), binary()) -> result().
retrieve(Client, ID) ->
    retrieve(Client, ID, #{}).

-doc "Pinned audio.voice_consents.retrieve; GET /audio/voice_consents/{consent_id}. Named fields: .".
-spec retrieve(openai:client(), binary(), options()) -> result().
retrieve(Client, ID, Options) ->
    openai:request_resource(
        Client,
        #{
            method => get,
            path => {<<"/audio/voice_consents/">>, <<"">>},
            resource_id => ID,
            allowed_params => [],
            required_param_sets => [[]],
            response_kind => voice_consent,
            file_fields => [],
            encoding => json,
            body_policy => extras_only
        },
        #{},
        Options
    ).

-doc "Equivalent to `update(Client, ID, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> result().
update(Client, ID, Params) ->
    update(Client, ID, Params, #{}).

-doc "Pinned audio.voice_consents.update; POST /audio/voice_consents/{consent_id}. Named fields: name.".
-spec update(openai:client(), binary(), update_params(), options()) -> result().
update(Client, ID, Params, Options) ->
    openai:request_resource(
        Client,
        #{
            method => post,
            path => {<<"/audio/voice_consents/">>, <<"">>},
            resource_id => ID,
            allowed_params => [name],
            required_param_sets => [[name]],
            response_kind => voice_consent,
            file_fields => [],
            encoding => json,
            body_policy => always
        },
        Params,
        Options
    ).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "Pinned audio.voice_consents.list; GET /audio/voice_consents. Named fields: after, limit.".
-spec list(openai:client(), list_params(), options()) -> result().
list(Client, Params, Options) ->
    openai_page:resource_request(
        Client,
        #{
            path => <<"/audio/voice_consents">>,
            item_mode => voice_consent,
            allowed_query_params => [
                'after', limit
            ]
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, ID, #{})`.".
-spec delete(openai:client(), binary()) -> result().
delete(Client, ID) ->
    delete(Client, ID, #{}).

-doc "Pinned audio.voice_consents.delete; DELETE /audio/voice_consents/{consent_id}. Named fields: .".
-spec delete(openai:client(), binary(), options()) -> result().
delete(Client, ID, Options) ->
    openai:request_resource(
        Client,
        #{
            method => delete,
            path => {<<"/audio/voice_consents/">>, <<"">>},
            resource_id => ID,
            allowed_params => [],
            required_param_sets => [[]],
            response_kind => voice_consent_deleted,
            file_fields => [],
            encoding => json,
            body_policy => extras_only
        },
        #{},
        Options
    ).
