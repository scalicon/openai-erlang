%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_environments_templates).

-moduledoc "Operations on beta.agents.environments.templates: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([
    create/2, create/3,
    delete/2, delete/3,
    list/2, list/3,
    retrieve/2, retrieve/3,
    update/3, update/4
]).

-export_type([options/0, create_params/0, list_params/0, update_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `capability_directories`, `desktop`, `env`, `files`.
""".
-type create_params() :: #{
    capability_directories => [binary()] | null | omit | undefined,
    desktop => template_create_params__desktop() | null | omit | undefined,
    env => #{binary() => binary()} | null | omit | undefined,
    files =>
        [
            hosted_environment_file_param__hosted_environment_file_param_file_i_d()
            | hosted_environment_file_param__hosted_environment_file_param_inline()
        ]
        | null
        | omit
        | undefined,
    name => binary() | null | omit | undefined,
    network => template_create_params__network() | null | omit | undefined,
    packages => template_create_params__packages() | null | omit | undefined,
    plugins => [hosted_plugin_param__hosted_plugin_param()] | null | omit | undefined,
    setup_commands => [setup_command_param__setup_command_param()] | null | omit | undefined,
    skills =>
        [
            hosted_skill_param__hosted_skill_param_skill_reference()
            | hosted_skill_param__hosted_skill_param_inline()
        ]
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `order`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `capability_directories`, `desktop`, `env`, `files`.
""".
-type update_params() :: #{
    capability_directories => [binary()] | null | omit | undefined,
    desktop => template_update_params__desktop() | null | omit | undefined,
    env => #{binary() => binary()} | null | omit | undefined,
    files =>
        [
            hosted_environment_file_param__hosted_environment_file_param_file_i_d()
            | hosted_environment_file_param__hosted_environment_file_param_inline()
        ]
        | null
        | omit
        | undefined,
    name => binary() | null | omit | undefined,
    network => template_update_params__network() | null | omit | undefined,
    packages => template_update_params__packages() | null | omit | undefined,
    plugins => [hosted_plugin_param__hosted_plugin_param()] | null | omit | undefined,
    setup_commands => [setup_command_param__setup_command_param()] | null | omit | undefined,
    skills =>
        [
            hosted_skill_param__hosted_skill_param_skill_reference()
            | hosted_skill_param__hosted_skill_param_inline()
        ]
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type template_create_params__desktop() :: #{
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["file_id"]. Erlang specs express JSON strings as binary().
-type hosted_environment_file_param__hosted_environment_file_param_file_i_d() :: #{
    file_id => binary() | omit | undefined,
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["inline"]. Erlang specs express JSON strings as binary().
-type hosted_environment_file_param__hosted_environment_file_param_inline() :: #{
    data => binary() | omit | undefined,
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["enabled", "disabled", "restricted"]. Erlang specs express JSON strings as binary().
-type template_create_params__network() :: #{
    access => binary() | omit | undefined,
    allowed_domains => [binary()] | null | omit | undefined,
    blocked_domains => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type template_create_params__packages() :: #{
    npm => [binary()] | null | omit | undefined,
    python => [binary()] | null | omit | undefined,
    system => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["inline"]. Erlang specs express JSON strings as binary().
-type hosted_plugin_param__hosted_plugin_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    source => inline_capability_source_param__inline_capability_source_param() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type setup_command_param__setup_command_param() :: #{
    command => binary() | omit | undefined,
    cwd => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["skill_reference"]. Erlang specs express JSON strings as binary().
-type hosted_skill_param__hosted_skill_param_skill_reference() :: #{
    skill_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    version => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["inline"]. Erlang specs express JSON strings as binary().
-type hosted_skill_param__hosted_skill_param_inline() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    source => inline_capability_source_param__inline_capability_source_param() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type template_update_params__desktop() :: #{
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["enabled", "disabled", "restricted"]. Erlang specs express JSON strings as binary().
-type template_update_params__network() :: #{
    access => binary() | omit | undefined,
    allowed_domains => [binary()] | null | omit | undefined,
    blocked_domains => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type template_update_params__packages() :: #{
    npm => [binary()] | null | omit | undefined,
    python => [binary()] | null | omit | undefined,
    system => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["application/zip"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["base64"]. Erlang specs express JSON strings as binary().
-type inline_capability_source_param__inline_capability_source_param() :: #{
    data => binary() | omit | undefined,
    media_type => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /agents/environments/templates`. Use bearer authentication. In Body mode, close the
handle after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/agents/environments/templates">>],
            keys => [
                capability_directories,
                desktop,
                env,
                files,
                name,
                network,
                packages,
                plugins,
                setup_commands,
                skills
            ],
            required => [],
            schema =>
                <<"openai.types.beta.agents.environments.template_create_params:TemplateCreateParams">>,
            required_param_sets => [[]],
            mode => beta_agents_environments_templates_create,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, EnvironmentTemplateId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, EnvironmentTemplateId) ->
    delete(Client, EnvironmentTemplateId, #{}).

-doc """
`DELETE /agents/environments/templates/{environment_template_id}`. Use bearer authentication.
In Body mode, close the handle after use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, EnvironmentTemplateId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/agents/environments/templates/">>, #{id => EnvironmentTemplateId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_environments_templates_delete,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc """
`GET /agents/environments/templates`. Use bearer authentication. Fetch one page without
prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents/environments/templates">>],
            keys => ['after', limit, order],
            required => [],
            schema =>
                <<"openai.types.beta.agents.environments.template_list_params:TemplateListParams">>,
            required_param_sets => [[]],
            mode => beta_agents_environments_templates_list,
            page_kind => cursor,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, EnvironmentTemplateId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, EnvironmentTemplateId) ->
    retrieve(Client, EnvironmentTemplateId, #{}).

-doc """
`GET /agents/environments/templates/{environment_template_id}`. Use bearer authentication. In
Body mode, close the handle after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, EnvironmentTemplateId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents/environments/templates/">>, #{id => EnvironmentTemplateId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_environments_templates_retrieve,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-doc "Equivalent to `update(Client, EnvironmentTemplateId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, EnvironmentTemplateId, Params) ->
    update(Client, EnvironmentTemplateId, Params, #{}).

-doc """
`POST /agents/environments/templates/{environment_template_id}`. Use bearer authentication. In
Body mode, close the handle after use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, EnvironmentTemplateId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/agents/environments/templates/">>, #{id => EnvironmentTemplateId}],
            keys => [
                capability_directories,
                desktop,
                env,
                files,
                name,
                network,
                packages,
                plugins,
                setup_commands,
                skills
            ],
            required => [],
            schema =>
                <<"openai.types.beta.agents.environments.template_update_params:TemplateUpdateParams">>,
            required_param_sets => [[]],
            mode => beta_agents_environments_templates_update,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
