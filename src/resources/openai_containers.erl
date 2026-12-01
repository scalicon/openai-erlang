%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_containers).

-moduledoc "Finite containers resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/2, create/3, delete/2, delete/3, list/2, list/3, retrieve/2, retrieve/3]).

-export_type([options/0, create_params/0, list_params/0]).

%% Wire string enum values retain their exact API spelling; specs use binary().
%% ["1g", "4g", "16g", "64g", "asc", "desc", "last_active_at", "disabled", "allowlist", "skill_reference", "inline", "application/zip", "base64"]
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: name.
-type create_params() :: #{
    name => binary() | omit | undefined,
    expires_after => container_create_params__expires_after() | omit | undefined,
    file_ids => [binary()] | omit | undefined,
    memory_limit => binary() | omit | undefined,
    network_policy =>
        container_network_policy_disabled_param__container_network_policy_disabled_param()
        | container_network_policy_allowlist_param__container_network_policy_allowlist_param()
        | omit
        | undefined,
    skills =>
        [skill_reference_param__skill_reference_param() | inline_skill_param__inline_skill_param()]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    name => binary() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type container_create_params__expires_after() :: #{
    anchor => binary() | omit | undefined,
    minutes => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type container_network_policy_disabled_param__container_network_policy_disabled_param() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type container_network_policy_allowlist_param__container_network_policy_allowlist_param() :: #{
    allowed_domains => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    domain_secrets =>
        [
            container_network_policy_domain_secret_param__container_network_policy_domain_secret_param()
        ]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type skill_reference_param__skill_reference_param() :: #{
    skill_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    version => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type inline_skill_param__inline_skill_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    source => inline_skill_source_param__inline_skill_source_param() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type container_network_policy_domain_secret_param__container_network_policy_domain_secret_param() :: #{
    domain => binary() | omit | undefined,
    name => binary() | omit | undefined,
    value => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type inline_skill_source_param__inline_skill_source_param() :: #{
    data => binary() | omit | undefined,
    media_type => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /containers; required Params name; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/containers">>],
            keys => [
                name, expires_after, file_ids, memory_limit, network_policy, skills
            ],
            required => [name],
            schema => <<"openai.types.container_create_params:ContainerCreateParams">>,
            mode => container_create_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, ContainerId) ->
    delete(Client, ContainerId, #{}).

-doc "DELETE /containers/{container_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, ContainerId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/containers/">>, #{id => ContainerId}],
            keys => [],
            required => [],
            schema => raw,
            mode => none,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json,
            accept => <<"*/*">>
        },
        #{},
        Options
    ).

-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "GET /containers; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/containers">>],
            keys => ['after', limit, name, order],
            required => [],
            schema => <<"openai.types.container_list_params:ContainerListParams">>,
            mode => container_list_response,
            page_kind => cursor,
            beta => false,
            query_keys => ['after', limit, name, order],
            encoding => json
        },
        Params,
        Options
    ).

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ContainerId) ->
    retrieve(Client, ContainerId, #{}).

-doc "GET /containers/{container_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ContainerId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/containers/">>, #{id => ContainerId}],
            keys => [],
            required => [],
            schema => raw,
            mode => container_retrieve_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).
