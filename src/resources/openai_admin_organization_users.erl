%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_users).

-moduledoc "Operations on admin.organization.users: delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([delete/2, delete/3, list/2, list/3, retrieve/2, retrieve/3, update/3, update/4]).

-export_type([options/0, list_params/0, update_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`emails`, `limit`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    emails => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `developer_persona`, `role`, `role_id`, `technical_level`.
""".
-type update_params() :: #{
    developer_persona => binary() | null | omit | undefined,
    role => binary() | null | omit | undefined,
    role_id => binary() | null | omit | undefined,
    technical_level => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `delete(Client, UserId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, UserId) ->
    delete(Client, UserId, #{}).

-doc """
`DELETE /organization/users/{user_id}`. Use an admin key. In Body mode, close the handle after
use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, UserId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/users/">>, #{id => UserId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_users_delete,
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
`GET /organization/users`. Use an admin key. Fetch one page without prefetching subsequent
pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/users">>],
            keys => ['after', emails, limit],
            required => [],
            schema => <<"openai.types.admin.organization.user_list_params:UserListParams">>,
            mode => admin_users_list,
            page_kind => conversation_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', emails, limit],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, UserId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, UserId) ->
    retrieve(Client, UserId, #{}).

-doc """
`GET /organization/users/{user_id}`. Use an admin key. In Body mode, close the handle after
use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, UserId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/users/">>, #{id => UserId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_users_retrieve,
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

-doc "Equivalent to `update(Client, UserId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, UserId, Params) ->
    update(Client, UserId, Params, #{}).

-doc """
`POST /organization/users/{user_id}`. Use an admin key. In Body mode, close the handle after
use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, UserId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/users/">>, #{id => UserId}],
            keys => [developer_persona, role, role_id, technical_level],
            required => [],
            schema => <<"openai.types.admin.organization.user_update_params:UserUpdateParams">>,
            mode => admin_users_update,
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
