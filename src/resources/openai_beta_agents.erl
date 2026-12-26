%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents).

-moduledoc "Operations on beta.agents: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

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

%% Wire enum values: ["auto", "default", "flex", "priority", "fast", "ultrafast"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: model.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `default_environment`, `model`, `compaction`, `experimental`.
""".
-type create_params() :: #{
    default_environment =>
        #{atom() | binary() => openai_request:named_value()} | null | omit | undefined,
    model => binary() | omit | undefined,
    compaction => agent_create_params__compaction() | null | omit | undefined,
    experimental => agent_create_params__experimental() | omit | undefined,
    instructions => binary() | null | omit | undefined,
    metadata => #{binary() => binary()} | null | omit | undefined,
    multi_agent => multi_agent_config_param__multi_agent_config_param() | null | omit | undefined,
    name => binary() | null | omit | undefined,
    reasoning => agent_reasoning_param__agent_reasoning_param() | null | omit | undefined,
    service_tier => binary() | null | omit | undefined,
    text => agent_text_param__agent_text_param() | null | omit | undefined,
    tools =>
        [
            persisted_agent_tool_param__persisted_agent_tool_config_param_function()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_tool_search()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_programmatic_tool_calling()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_mcp()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_web_search()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_computer_use()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_automations()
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
%% Wire enum values: ["auto", "default", "flex", "priority", "fast", "ultrafast"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `default_environment`, `compaction`, `experimental`, `instructions`.
""".
-type update_params() :: #{
    default_environment =>
        #{atom() | binary() => openai_request:named_value()} | null | omit | undefined,
    compaction => agent_update_params__compaction() | null | omit | undefined,
    experimental => agent_update_params__experimental() | omit | undefined,
    instructions => binary() | null | omit | undefined,
    metadata => #{binary() => binary()} | null | omit | undefined,
    model => binary() | omit | undefined,
    multi_agent => multi_agent_config_param__multi_agent_config_param() | null | omit | undefined,
    name => binary() | null | omit | undefined,
    reasoning => agent_reasoning_param__agent_reasoning_param() | null | omit | undefined,
    service_tier => binary() | null | omit | undefined,
    text => agent_text_param__agent_text_param() | null | omit | undefined,
    tools =>
        [
            persisted_agent_tool_param__persisted_agent_tool_config_param_function()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_tool_search()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_programmatic_tool_calling()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_mcp()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_web_search()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_computer_use()
            | persisted_agent_tool_param__persisted_agent_tool_config_param_automations()
        ]
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type agent_create_params__compaction() :: #{
    async => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type agent_create_params__experimental() :: #{
    time_awareness => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type multi_agent_config_param__multi_agent_config_param() :: #{
    enabled => boolean() | omit | undefined,
    max_concurrent_subagents => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["none", "minimal", "low", "medium", "high", "xhigh", "max"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["auto", "concise", "detailed"]. Erlang specs express JSON strings as binary().
-type agent_reasoning_param__agent_reasoning_param() :: #{
    effort => binary() | null | omit | undefined,
    summary => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["low", "medium", "high"]. Erlang specs express JSON strings as binary().
-type agent_text_param__agent_text_param() :: #{
    format =>
        text_format_param__text_format_param_text()
        | text_format_param__text_format_param_j_s_o_n_schema()
        | null
        | omit
        | undefined,
    verbosity => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["function"]. Erlang specs express JSON strings as binary().
-type persisted_agent_tool_param__persisted_agent_tool_config_param_function() :: #{
    async => boolean() | omit | undefined,
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    parameters => #{binary() => openai_request:named_value()} | omit | undefined,
    type => binary() | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["tool_search"]. Erlang specs express JSON strings as binary().
-type persisted_agent_tool_param__persisted_agent_tool_config_param_tool_search() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["programmatic_tool_calling"]. Erlang specs express JSON strings as binary().
-type persisted_agent_tool_param__persisted_agent_tool_config_param_programmatic_tool_calling() :: #{
    type => binary() | omit | undefined,
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["service", "environment"]. Erlang specs express JSON strings as binary().
-type persisted_agent_tool_param__persisted_agent_tool_config_param_mcp() :: #{
    server_label => binary() | omit | undefined,
    transport =>
        persisted_mcp_transport_param__persisted_mcp_transport_config_param_h_t_t_p()
        | persisted_mcp_transport_param__persisted_mcp_transport_config_param_stdio()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    allowed_tools => [binary()] | null | omit | undefined,
    connection_origin => binary() | null | omit | undefined,
    credential_id => binary() | null | omit | undefined,
    request_metadata => #{binary() => openai_request:named_value()} | null | omit | undefined,
    required => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["web_search"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "medium", "high"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["disabled", "cached", "live"]. Erlang specs express JSON strings as binary().
-type persisted_agent_tool_param__persisted_agent_tool_config_param_web_search() :: #{
    type => binary() | omit | undefined,
    allowed_domains => [binary()] | null | omit | undefined,
    context_size => binary() | null | omit | undefined,
    location =>
        persisted_agent_tool_param__persisted_agent_tool_config_param_web_search_location()
        | null
        | omit
        | undefined,
    mode => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["computer_use"]. Erlang specs express JSON strings as binary().
-type persisted_agent_tool_param__persisted_agent_tool_config_param_computer_use() :: #{
    type => binary() | omit | undefined,
    include_screenshots => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["automations"]. Erlang specs express JSON strings as binary().
-type persisted_agent_tool_param__persisted_agent_tool_config_param_automations() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type agent_update_params__compaction() :: #{
    async => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type agent_update_params__experimental() :: #{
    time_awareness => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["text"]. Erlang specs express JSON strings as binary().
-type text_format_param__text_format_param_text() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["json_schema"]. Erlang specs express JSON strings as binary().
-type text_format_param__text_format_param_j_s_o_n_schema() :: #{
    schema => #{binary() => openai_request:named_value()} | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["http"]. Erlang specs express JSON strings as binary().
-type persisted_mcp_transport_param__persisted_mcp_transport_config_param_h_t_t_p() :: #{
    server_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    headers => #{binary() => binary()} | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["stdio"]. Erlang specs express JSON strings as binary().
-type persisted_mcp_transport_param__persisted_mcp_transport_config_param_stdio() :: #{
    command => binary() | omit | undefined,
    cwd => binary() | omit | undefined,
    type => binary() | omit | undefined,
    args => [binary()] | null | omit | undefined,
    env_vars => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type persisted_agent_tool_param__persisted_agent_tool_config_param_web_search_location() :: #{
    city => binary() | null | omit | undefined,
    country => binary() | null | omit | undefined,
    region => binary() | null | omit | undefined,
    timezone => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /agents`. Use bearer authentication and supply `model`. In Body mode, close the handle
after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/agents">>],
            keys => [
                default_environment,
                model,
                compaction,
                experimental,
                instructions,
                metadata,
                multi_agent,
                name,
                reasoning,
                service_tier,
                text,
                tools
            ],
            required => [model],
            schema => <<"openai.types.beta.agent_create_params:AgentCreateParams">>,
            required_param_sets => [[model]],
            mode => beta_agents_create,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, AgentId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, AgentId) ->
    delete(Client, AgentId, #{}).

-doc """
`DELETE /agents/{agent_id}`. Use bearer authentication. In Body mode, close the handle after
use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, AgentId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/agents/">>, #{id => AgentId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_delete,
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
`GET /agents`. Use bearer authentication. Fetch one page without prefetching subsequent pages.
In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents">>],
            keys => ['after', limit, order],
            required => [],
            schema => <<"openai.types.beta.agent_list_params:AgentListParams">>,
            required_param_sets => [[]],
            mode => beta_agents_list,
            page_kind => cursor,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, AgentId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, AgentId) ->
    retrieve(Client, AgentId, #{}).

-doc """
`GET /agents/{agent_id}`. Use bearer authentication. In Body mode, close the handle after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, AgentId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents/">>, #{id => AgentId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_retrieve,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-doc "Equivalent to `update(Client, AgentId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, AgentId, Params) ->
    update(Client, AgentId, Params, #{}).

-doc """
`POST /agents/{agent_id}`. Use bearer authentication. In Body mode, close the handle after use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, AgentId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/agents/">>, #{id => AgentId}],
            keys => [
                default_environment,
                compaction,
                experimental,
                instructions,
                metadata,
                model,
                multi_agent,
                name,
                reasoning,
                service_tier,
                text,
                tools
            ],
            required => [],
            schema => <<"openai.types.beta.agent_update_params:AgentUpdateParams">>,
            required_param_sets => [[]],
            mode => beta_agents_update,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
