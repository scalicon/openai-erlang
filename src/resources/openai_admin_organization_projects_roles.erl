%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_roles).

-moduledoc "Operations on admin.organization.projects.roles: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([
    create/3, create/4,
    delete/2, delete/3,
    list/3, list/4,
    retrieve/2, retrieve/3,
    update/3, update/4
]).

-export_type([
    options/0,
    create_params/0,
    delete_ids/0,
    list_params/0,
    retrieve_ids/0,
    update_params/0,
    update_ids/0
]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: permissions, role_name.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `permissions`, `role_name`, `description`.
""".
-type create_params() :: #{
    permissions => [binary()] | omit | undefined,
    role_name => binary() | omit | undefined,
    description => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for delete.".
-type delete_ids() :: #{project_id := binary(), role_id := binary()}.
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
-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{project_id := binary(), role_id := binary()}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `description`, `permissions`, `role_name`.
""".
-type update_params() :: #{
    description => binary() | null | omit | undefined,
    permissions => [binary()] | null | omit | undefined,
    role_name => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for update.".
-type update_ids() :: #{project_id := binary(), role_id := binary()}.

-doc "Equivalent to `create(Client, ProjectId, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, ProjectId, Params) ->
    create(Client, ProjectId, Params, #{}).

-doc """
`POST /projects/{project_id}/roles`. Use an admin key and supply `permissions`, `role_name`. In
Body mode, close the handle after use.
""".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/projects/">>, #{id => ProjectId}, <<"/roles">>],
            keys => [permissions, role_name, description],
            required => [permissions, role_name],
            schema =>
                <<"openai.types.admin.organization.projects.role_create_params:RoleCreateParams">>,
            mode => admin_projects_roles_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[permissions, role_name]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, IDs, #{})`.".
-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc """
`DELETE /projects/{project_id}/roles/{role_id}`. Use an admin key. In Body mode, close the
handle after use.
""".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{project_id := ProjectId, role_id := RoleId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/projects/">>, #{id => ProjectId}, <<"/roles/">>, #{id => RoleId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_roles_delete,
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

-doc "Equivalent to `list(Client, ProjectId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, ProjectId, Params) ->
    list(Client, ProjectId, Params, #{}).

-doc """
`GET /projects/{project_id}/roles`. Use an admin key. Fetch one page without prefetching
subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/projects/">>, #{id => ProjectId}, <<"/roles">>],
            keys => ['after', limit, order],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.role_list_params:RoleListParams">>,
            mode => admin_projects_roles_list,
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

-doc "Equivalent to `retrieve(Client, IDs, #{})`.".
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc """
`GET /projects/{project_id}/roles/{role_id}`. Use an admin key. In Body mode, close the handle
after use.
""".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, #{project_id := ProjectId, role_id := RoleId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/projects/">>, #{id => ProjectId}, <<"/roles/">>, #{id => RoleId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_roles_retrieve,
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
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `update(Client, IDs, Params, #{})`.".
-spec update(openai:client(), update_ids(), update_params()) -> openai:result().
update(Client, IDs, Params) ->
    update(Client, IDs, Params, #{}).

-doc """
`POST /projects/{project_id}/roles/{role_id}`. Use an admin key. In Body mode, close the handle
after use.
""".
-spec update(openai:client(), update_ids(), update_params(), options()) -> openai:result().
update(Client, #{project_id := ProjectId, role_id := RoleId} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/projects/">>, #{id => ProjectId}, <<"/roles/">>, #{id => RoleId}],
            keys => [description, permissions, role_name],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.role_update_params:RoleUpdateParams">>,
            mode => admin_projects_roles_update,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    );
update(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
