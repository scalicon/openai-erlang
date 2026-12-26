%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_users).

-moduledoc "Operations on admin.organization.projects.users: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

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

%% Required across atom/binary spellings: role.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `role`, `email`, `user_id`.
""".
-type create_params() :: #{
    role => binary() | omit | undefined,
    email => binary() | null | omit | undefined,
    user_id => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for delete.".
-type delete_ids() :: #{project_id := binary(), user_id := binary()}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{project_id := binary(), user_id := binary()}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `role`.
""".
-type update_params() :: #{
    role => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for update.".
-type update_ids() :: #{project_id := binary(), user_id := binary()}.

-doc "Equivalent to `create(Client, ProjectId, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, ProjectId, Params) ->
    create(Client, ProjectId, Params, #{}).

-doc """
`POST /organization/projects/{project_id}/users`. Use an admin key and supply `role`. In Body
mode, close the handle after use.
""".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/users">>],
            keys => [role, email, user_id],
            required => [role],
            schema =>
                <<"openai.types.admin.organization.projects.user_create_params:UserCreateParams">>,
            mode => admin_projects_users_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[role]],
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
`DELETE /organization/projects/{project_id}/users/{user_id}`. Use an admin key. In Body mode,
close the handle after use.
""".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{project_id := ProjectId, user_id := UserId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/users/">>, #{id => UserId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_users_delete,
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
`GET /organization/projects/{project_id}/users`. Use an admin key. Fetch one page without
prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/users">>],
            keys => ['after', limit],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.user_list_params:UserListParams">>,
            mode => admin_projects_users_list,
            page_kind => conversation_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit],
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
`GET /organization/projects/{project_id}/users/{user_id}`. Use an admin key. In Body mode,
close the handle after use.
""".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, #{project_id := ProjectId, user_id := UserId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/users/">>, #{id => UserId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_users_retrieve,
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
`POST /organization/projects/{project_id}/users/{user_id}`. Use an admin key. In Body mode,
close the handle after use.
""".
-spec update(openai:client(), update_ids(), update_params(), options()) -> openai:result().
update(Client, #{project_id := ProjectId, user_id := UserId} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/users/">>, #{id => UserId}
            ],
            keys => [role],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.user_update_params:UserUpdateParams">>,
            mode => admin_projects_users_update,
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
