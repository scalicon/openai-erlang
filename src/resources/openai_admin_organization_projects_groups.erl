%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_groups).

-moduledoc "Finite admin.organization.projects.groups resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/3, create/4, delete/2, delete/3, list/3, list/4, retrieve/3, retrieve/4]).

-export_type([
    options/0, create_params/0, delete_ids/0, list_params/0, retrieve_params/0, retrieve_ids/0
]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: group_id, role.
-type create_params() :: #{
    group_id => binary() | omit | undefined,
    role => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type delete_ids() :: #{project_id := binary(), group_id := binary()}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["group", "tenant_group"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type retrieve_params() :: #{
    group_type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type retrieve_ids() :: #{project_id := binary(), group_id := binary()}.

-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, ProjectId, Params) ->
    create(Client, ProjectId, Params, #{}).

-doc "POST /organization/projects/{project_id}/groups; required Params group_id, role; admin-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/groups">>],
            keys => [group_id, role],
            required => [group_id, role],
            schema =>
                <<"openai.types.admin.organization.projects.group_create_params:GroupCreateParams">>,
            mode => admin_projects_groups_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[group_id, role]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc "DELETE /organization/projects/{project_id}/groups/{group_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{project_id := ProjectId, group_id := GroupId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/groups/">>, #{id => GroupId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_groups_delete,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
delete(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, ProjectId, Params) ->
    list(Client, ProjectId, Params, #{}).

-doc "GET /organization/projects/{project_id}/groups; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/groups">>],
            keys => ['after', limit, order],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.group_list_params:GroupListParams">>,
            mode => admin_projects_groups_list,
            page_kind => next_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-spec retrieve(openai:client(), retrieve_ids(), retrieve_params()) -> openai:result().
retrieve(Client, IDs, Params) ->
    retrieve(Client, IDs, Params, #{}).

-doc "GET /organization/projects/{project_id}/groups/{group_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), retrieve_ids(), retrieve_params(), options()) -> openai:result().
retrieve(Client, #{project_id := ProjectId, group_id := GroupId} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/groups/">>, #{id => GroupId}
            ],
            keys => [group_type],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.group_retrieve_params:GroupRetrieveParams">>,
            mode => admin_projects_groups_retrieve,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => [group_type],
            encoding => json
        },
        Params,
        Options
    );
retrieve(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
