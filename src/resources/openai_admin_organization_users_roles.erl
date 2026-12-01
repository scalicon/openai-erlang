%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_users_roles).

-moduledoc "Finite admin.organization.users.roles resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/3, create/4, delete/2, delete/3, list/3, list/4, retrieve/2, retrieve/3]).

-export_type([options/0, create_params/0, delete_ids/0, list_params/0, retrieve_ids/0]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: role_id.
-type create_params() :: #{
    role_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type delete_ids() :: #{user_id := binary(), role_id := binary()}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type retrieve_ids() :: #{user_id := binary(), role_id := binary()}.

-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, UserId, Params) ->
    create(Client, UserId, Params, #{}).

-doc "POST /organization/users/{user_id}/roles; required Params role_id; admin-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, UserId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/users/">>, #{id => UserId}, <<"/roles">>],
            keys => [role_id],
            required => [role_id],
            schema =>
                <<"openai.types.admin.organization.users.role_create_params:RoleCreateParams">>,
            mode => admin_users_roles_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[role_id]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc "DELETE /organization/users/{user_id}/roles/{role_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{user_id := UserId, role_id := RoleId} = IDs, Options) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/users/">>, #{id => UserId}, <<"/roles/">>, #{id => RoleId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_users_roles_delete,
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
list(Client, UserId, Params) ->
    list(Client, UserId, Params, #{}).

-doc "GET /organization/users/{user_id}/roles; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, UserId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/users/">>, #{id => UserId}, <<"/roles">>],
            keys => ['after', limit, order],
            required => [],
            schema => <<"openai.types.admin.organization.users.role_list_params:RoleListParams">>,
            mode => admin_users_roles_list,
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

-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /organization/users/{user_id}/roles/{role_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, #{user_id := UserId, role_id := RoleId} = IDs, Options) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/users/">>, #{id => UserId}, <<"/roles/">>, #{id => RoleId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_users_roles_retrieve,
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
