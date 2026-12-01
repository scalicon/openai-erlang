%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_hosted_tool_permissions).

-moduledoc "Finite admin.organization.projects.hosted_tool_permissions resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([retrieve/2, retrieve/3, update/3, update/4]).

-export_type([options/0, update_params/0]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-type update_params() :: #{
    code_interpreter =>
        hosted_tool_permission_update_params__code_interpreter() | null | omit | undefined,
    file_search => hosted_tool_permission_update_params__file_search() | null | omit | undefined,
    image_generation =>
        hosted_tool_permission_update_params__image_generation() | null | omit | undefined,
    mcp => hosted_tool_permission_update_params__mcp() | null | omit | undefined,
    web_search => hosted_tool_permission_update_params__web_search() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type hosted_tool_permission_update_params__code_interpreter() :: #{
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type hosted_tool_permission_update_params__file_search() :: #{
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type hosted_tool_permission_update_params__image_generation() :: #{
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type hosted_tool_permission_update_params__mcp() :: #{
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type hosted_tool_permission_update_params__web_search() :: #{
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ProjectId) ->
    retrieve(Client, ProjectId, #{}).

-doc "GET /organization/projects/{project_id}/hosted_tool_permissions; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ProjectId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/hosted_tool_permissions">>
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_hosted_tool_permissions_retrieve,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, ProjectId, Params) ->
    update(Client, ProjectId, Params, #{}).

-doc "POST /organization/projects/{project_id}/hosted_tool_permissions; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/hosted_tool_permissions">>
            ],
            keys => [code_interpreter, file_search, image_generation, mcp, web_search],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:HostedToolPermissionUpdateParams">>,
            mode => admin_projects_hosted_tool_permissions_update,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
