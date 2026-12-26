%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_sessions).

-moduledoc "Operations on beta.agents.sessions: create, delete, list, retrieve, update, stream. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([
    create/2, create/3,
    delete/2, delete/3,
    list/2, list/3,
    retrieve/2, retrieve/3,
    update/3, update/4
]).
-export([stream/3, stream/4]).

-export_type([options/0, create_params/0, list_params/0, update_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["none", "auto_review"]. Erlang specs express JSON strings as binary().
%% Wire enum values: [false]. Erlang specs express JSON strings as binary().
%% No required top-level fields; environment omission uses the agent's default.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `access_programs`, `events`, `expires_after`, `environment`.
""".
-type create_params() :: #{
    access_programs =>
        #{cyber => binary() | null | omit | undefined, binary() => openai_request:named_value()}
        | omit
        | undefined,
    events => [#{atom() | binary() => openai_request:named_value()}] | null | omit | undefined,
    expires_after =>
        #{
            anchor => binary() | omit | undefined,
            minutes => integer() | omit | undefined,
            binary() => openai_request:named_value()
        }
        | null
        | omit
        | undefined,
    environment =>
        environment_param__environment_param_none()
        | environment_param__environment_param_open_a_i_hosted()
        | environment_param__environment_param_self_hosted()
        | omit
        | undefined,
    text_format => openai_parsing:descriptor() | null,
    tool_handlers => #{binary() => fun((map()) -> binary() | map() | list() | null)} | null,
    agent => session_create_params__agent() | omit | undefined,
    agent_id => binary() | omit | undefined,
    input =>
        binary()
        | [agent_session_input_message_param__agent_session_input_message_param()]
        | null
        | omit
        | undefined,
    metadata => #{binary() => binary()} | null | omit | undefined,
    prompt_cache_options => session_create_params__prompt_cache_options() | null | omit | undefined,
    review => binary() | omit | undefined,
    spend_control => session_create_params__spend_control() | null | omit | undefined,
    stream => boolean() | null | omit | undefined,
    stream_options => session_create_params__stream_options() | omit | undefined,
    vault_ids => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`fleet_id`, `agent_id`, `limit`, `metadata`.
""".
-type list_params() :: #{
    fleet_id => binary() | omit | undefined,
    'after' => binary() | omit | undefined,
    agent_id => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    metadata => #{binary() => binary()} | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["none", "auto_review"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `access_programs`, `expires_after`, `vault_ids`, `agent`.
""".
-type update_params() :: #{
    access_programs =>
        #{cyber => binary() | null | omit | undefined, binary() => openai_request:named_value()}
        | null
        | omit
        | undefined,
    expires_after =>
        #{
            anchor => binary() | omit | undefined,
            minutes => integer() | omit | undefined,
            binary() => openai_request:named_value()
        }
        | null
        | omit
        | undefined,
    vault_ids => [binary()] | null | omit | undefined,
    agent => session_update_params__agent() | omit | undefined,
    metadata => #{binary() => binary()} | null | omit | undefined,
    prompt_cache_options => session_update_params__prompt_cache_options() | null | omit | undefined,
    review => binary() | omit | undefined,
    spend_control => session_update_params__spend_control() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["none"]. Erlang specs express JSON strings as binary().
-type environment_param__environment_param_none() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["openai_hosted"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["small", "medium", "large"]. Erlang specs express JSON strings as binary().
-type environment_param__environment_param_open_a_i_hosted() :: #{
    type => binary() | omit | undefined,
    capability_directories => [binary()] | null | omit | undefined,
    container_size => binary() | omit | undefined,
    desktop =>
        environment_param__environment_param_open_a_i_hosted_desktop() | null | omit | undefined,
    env => #{binary() => binary()} | null | omit | undefined,
    environment_id => binary() | omit | undefined,
    environment_template_id => binary() | omit | undefined,
    files =>
        [
            hosted_environment_file_param__hosted_environment_file_param_file_i_d()
            | hosted_environment_file_param__hosted_environment_file_param_inline()
        ]
        | null
        | omit
        | undefined,
    network =>
        environment_param__environment_param_open_a_i_hosted_network() | null | omit | undefined,
    packages =>
        environment_param__environment_param_open_a_i_hosted_packages() | null | omit | undefined,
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
%% Wire enum values: ["self_hosted"]. Erlang specs express JSON strings as binary().
-type environment_param__environment_param_self_hosted() :: #{
    type => binary() | omit | undefined,
    workspace_directory => binary() | omit | undefined,
    capability_directories => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["auto", "default", "flex", "priority", "fast", "ultrafast"]. Erlang specs express JSON strings as binary().
-type session_create_params__agent() :: #{
    default_environment =>
        #{atom() | binary() => openai_request:named_value()} | null | omit | undefined,
    compaction => session_create_params__agent_compaction() | null | omit | undefined,
    experimental => session_create_params__agent_experimental() | omit | undefined,
    instructions => binary() | null | omit | undefined,
    model => binary() | omit | undefined,
    multi_agent => multi_agent_config_param__multi_agent_config_param() | null | omit | undefined,
    reasoning => agent_reasoning_param__agent_reasoning_param() | null | omit | undefined,
    service_tier => binary() | null | omit | undefined,
    text => agent_text_param__agent_text_param() | null | omit | undefined,
    tools =>
        [
            agent_tool_param__agent_tool_config_param_function()
            | agent_tool_param__agent_tool_config_param_tool_search()
            | agent_tool_param__agent_tool_config_param_programmatic_tool_calling()
            | agent_tool_param__agent_tool_config_param_mcp()
            | agent_tool_param__agent_tool_config_param_web_search()
            | agent_tool_param__agent_tool_config_param_computer_use()
            | agent_tool_param__agent_tool_config_param_automations()
        ]
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["user"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["message"]. Erlang specs express JSON strings as binary().
-type agent_session_input_message_param__agent_session_input_message_param() :: #{
    content =>
        [
            input_content_param__input_content_param_input_text()
            | input_content_param__input_content_param_input_image()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["30m", "12h"]. Erlang specs express JSON strings as binary().
-type session_create_params__prompt_cache_options() :: #{
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type session_create_params__spend_control() :: #{
    limit => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type session_create_params__stream_options() :: #{
    include_obfuscation => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["auto", "default", "flex", "priority", "fast", "ultrafast"]. Erlang specs express JSON strings as binary().
-type session_update_params__agent() :: #{
    model => binary() | omit | undefined,
    reasoning => session_update_params__agent_reasoning() | omit | undefined,
    service_tier => binary() | null | omit | undefined,
    tools =>
        [
            agent_tool_param__agent_tool_config_param_function()
            | agent_tool_param__agent_tool_config_param_tool_search()
            | agent_tool_param__agent_tool_config_param_programmatic_tool_calling()
            | agent_tool_param__agent_tool_config_param_mcp()
            | agent_tool_param__agent_tool_config_param_web_search()
            | agent_tool_param__agent_tool_config_param_computer_use()
            | agent_tool_param__agent_tool_config_param_automations()
        ]
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["30m", "12h"]. Erlang specs express JSON strings as binary().
-type session_update_params__prompt_cache_options() :: #{
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type session_update_params__spend_control() :: #{
    limit => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type environment_param__environment_param_open_a_i_hosted_desktop() :: #{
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
-type environment_param__environment_param_open_a_i_hosted_network() :: #{
    access => binary() | omit | undefined,
    allowed_domains => [binary()] | null | omit | undefined,
    blocked_domains => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type environment_param__environment_param_open_a_i_hosted_packages() :: #{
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
-type session_create_params__agent_compaction() :: #{
    async => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type session_create_params__agent_experimental() :: #{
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
-type agent_tool_param__agent_tool_config_param_function() :: #{
    async => boolean() | omit | undefined,
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    parameters => #{binary() => openai_request:named_value()} | omit | undefined,
    type => binary() | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["tool_search"]. Erlang specs express JSON strings as binary().
-type agent_tool_param__agent_tool_config_param_tool_search() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["programmatic_tool_calling"]. Erlang specs express JSON strings as binary().
-type agent_tool_param__agent_tool_config_param_programmatic_tool_calling() :: #{
    type => binary() | omit | undefined,
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["service", "environment"]. Erlang specs express JSON strings as binary().
-type agent_tool_param__agent_tool_config_param_mcp() :: #{
    server_label => binary() | omit | undefined,
    transport =>
        mcp_transport_param__mcp_transport_config_param_h_t_t_p()
        | mcp_transport_param__mcp_transport_config_param_stdio()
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
-type agent_tool_param__agent_tool_config_param_web_search() :: #{
    type => binary() | omit | undefined,
    allowed_domains => [binary()] | null | omit | undefined,
    context_size => binary() | null | omit | undefined,
    location =>
        agent_tool_param__agent_tool_config_param_web_search_location() | null | omit | undefined,
    mode => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["computer_use"]. Erlang specs express JSON strings as binary().
-type agent_tool_param__agent_tool_config_param_computer_use() :: #{
    type => binary() | omit | undefined,
    include_screenshots => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["automations"]. Erlang specs express JSON strings as binary().
-type agent_tool_param__agent_tool_config_param_automations() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input_text"]. Erlang specs express JSON strings as binary().
-type input_content_param__input_content_param_input_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input_image"]. Erlang specs express JSON strings as binary().
-type input_content_param__input_content_param_input_image() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["none", "minimal", "low", "medium", "high", "xhigh", "max"]. Erlang specs express JSON strings as binary().
-type session_update_params__agent_reasoning() :: #{
    effort => binary() | null | omit | undefined,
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
-type mcp_transport_param__mcp_transport_config_param_h_t_t_p() :: #{
    server_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    authorization => binary() | null | omit | undefined,
    headers => #{binary() => binary()} | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["stdio"]. Erlang specs express JSON strings as binary().
-type mcp_transport_param__mcp_transport_config_param_stdio() :: #{
    command => binary() | omit | undefined,
    cwd => binary() | omit | undefined,
    type => binary() | omit | undefined,
    args => [binary()] | null | omit | undefined,
    env => #{binary() => binary()} | null | omit | undefined,
    env_vars => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type agent_tool_param__agent_tool_config_param_web_search_location() :: #{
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

-doc "POST /agents/sessions; environment is optional and no default is inserted. Initial events and expiry are passed to the service without implicit setup or polling.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_agent_stream:create(
        Client,
        #{
            method => post,
            path => [<<"/agents/sessions">>],
            keys => [
                access_programs,
                events,
                expires_after,
                environment,
                output_type,
                tool_handlers,
                agent,
                agent_id,
                input,
                metadata,
                prompt_cache_options,
                review,
                spend_control,
                stream,
                stream_options,
                vault_ids
            ],
            required => [],
            schema =>
                <<"openai.types.beta.agents.session_create_params:SessionCreateParamsNonStreaming">>,
            required_param_sets => [[]],
            mode => beta_agents_sessions_create,
            event_mode => beta_agent_event,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => optional,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, SessionId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, SessionId) ->
    delete(Client, SessionId, #{}).

-doc """
`DELETE /agents/sessions/{session_id}`. Use bearer authentication. In Body mode, close the
handle after use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, SessionId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/agents/sessions/">>, #{id => SessionId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_sessions_delete,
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
`GET /agents/sessions`. Use bearer authentication. Fetch one page without prefetching
subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents/sessions">>],
            keys => ['after', agent_id, fleet_id, limit, metadata, order],
            required => [],
            schema => <<"openai.types.beta.agents.session_list_params:SessionListParams">>,
            required_param_sets => [[]],
            mode => beta_agents_sessions_list,
            page_kind => cursor,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => ['after', agent_id, fleet_id, limit, metadata, order],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, SessionId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, SessionId) ->
    retrieve(Client, SessionId, #{}).

-doc """
`GET /agents/sessions/{session_id}`. Use bearer authentication. In Body mode, close the handle
after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, SessionId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents/sessions/">>, #{id => SessionId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_sessions_retrieve,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-doc "Equivalent to `update(Client, SessionId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, SessionId, Params) ->
    update(Client, SessionId, Params, #{}).

-doc """
`POST /agents/sessions/{session_id}`. Use bearer authentication. In Body mode, close the handle
after use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, SessionId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/agents/sessions/">>, #{id => SessionId}],
            keys => [
                access_programs,
                agent,
                expires_after,
                metadata,
                prompt_cache_options,
                review,
                spend_control,
                vault_ids
            ],
            required => [],
            schema => <<"openai.types.beta.agents.session_update_params:SessionUpdateParams">>,
            required_param_sets => [[]],
            mode => beta_agents_sessions_update,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `stream(Client, SessionID, Params, #{})`.".
-spec stream(openai:client(), binary(), openai_agent_stream:params()) ->
    {ok, openai_stream:stream()} | {error, openai:error()}.
stream(Client, SessionID, Params) ->
    stream(Client, SessionID, Params, #{}).

-doc "Equivalent to `openai_agent_stream:open(Client, SessionID, Params, Options)`.".
-spec stream(openai:client(), binary(), openai_agent_stream:params(), options()) ->
    {ok, openai_stream:stream()} | {error, openai:error()}.
stream(Client, SessionID, Params, Options) ->
    openai_agent_stream:open(Client, SessionID, Params, Options).
