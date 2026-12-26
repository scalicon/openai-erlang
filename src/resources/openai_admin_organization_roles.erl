%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_roles).

-moduledoc "Operations on admin.organization.roles: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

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
include `description`, `permissions`, `role_name`.
""".
-type update_params() :: #{
    description => binary() | null | omit | undefined,
    permissions => [binary()] | null | omit | undefined,
    role_name => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /organization/roles`. Use an admin key and supply `permissions`, `role_name`. In Body
mode, close the handle after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/roles">>],
            keys => [permissions, role_name, description],
            required => [permissions, role_name],
            schema => <<"openai.types.admin.organization.role_create_params:RoleCreateParams">>,
            mode => admin_roles_create,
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

-doc "Equivalent to `delete(Client, RoleId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, RoleId) ->
    delete(Client, RoleId, #{}).

-doc """
`DELETE /organization/roles/{role_id}`. Use an admin key. In Body mode, close the handle after
use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, RoleId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/roles/">>, #{id => RoleId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_roles_delete,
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

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc """
`GET /organization/roles`. Use an admin key. Fetch one page without prefetching subsequent
pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/roles">>],
            keys => ['after', limit, order],
            required => [],
            schema => <<"openai.types.admin.organization.role_list_params:RoleListParams">>,
            mode => admin_roles_list,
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

-doc "Equivalent to `retrieve(Client, RoleId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, RoleId) ->
    retrieve(Client, RoleId, #{}).

-doc """
`GET /organization/roles/{role_id}`. Use an admin key. In Body mode, close the handle after
use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, RoleId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/roles/">>, #{id => RoleId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_roles_retrieve,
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

-doc "Equivalent to `update(Client, RoleId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, RoleId, Params) ->
    update(Client, RoleId, Params, #{}).

-doc """
`POST /organization/roles/{role_id}`. Use an admin key. In Body mode, close the handle after
use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, RoleId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/roles/">>, #{id => RoleId}],
            keys => [description, permissions, role_name],
            required => [],
            schema => <<"openai.types.admin.organization.role_update_params:RoleUpdateParams">>,
            mode => admin_roles_update,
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
