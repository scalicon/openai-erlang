%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_model_permissions).

-moduledoc "Finite admin.organization.projects.model_permissions resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([delete/2, delete/3, retrieve/2, retrieve/3, update/3, update/4]).

-export_type([options/0, update_params/0]).

-type options() :: openai_request:resource_options().

%% Wire enum values: ["allow_list", "deny_list"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: mode, model_ids.
-type update_params() :: #{
    mode => binary() | omit | undefined,
    model_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, ProjectId) ->
    delete(Client, ProjectId, #{}).

-doc "DELETE /organization/projects/{project_id}/model_permissions; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, ProjectId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/model_permissions">>],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_model_permissions_delete,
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

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ProjectId) ->
    retrieve(Client, ProjectId, #{}).

-doc "GET /organization/projects/{project_id}/model_permissions; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ProjectId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/model_permissions">>],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_model_permissions_retrieve,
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

-doc "POST /organization/projects/{project_id}/model_permissions; required Params mode, model_ids; admin-only. Normal/raw/Body share existing lifecycle.".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/model_permissions">>],
            keys => [mode, model_ids],
            required => [mode, model_ids],
            schema =>
                <<"openai.types.admin.organization.projects.model_permission_update_params:ModelPermissionUpdateParams">>,
            mode => admin_projects_model_permissions_update,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[mode, model_ids]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
