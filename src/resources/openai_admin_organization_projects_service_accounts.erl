%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_service_accounts).

-moduledoc "Operations on admin.organization.projects.service_accounts: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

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

-type spend_limit() :: #{
    currency => binary() | omit | undefined,
    interval => binary() | omit | undefined,
    threshold_amount => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.

%% Required across atom/binary spellings: name.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `spend_limit`, `name`, `create_service_account_only`, `expires_in_seconds`.
""".
-type create_params() :: #{
    spend_limit => spend_limit() | null | omit | undefined,
    name => binary() | omit | undefined,
    create_service_account_only => boolean() | null | omit | undefined,
    expires_in_seconds => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for delete.".
-type delete_ids() :: #{project_id := binary(), service_account_id := binary()}.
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
-type retrieve_ids() :: #{project_id := binary(), service_account_id := binary()}.
%% Wire enum values: ["member", "owner"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `name`, `role`.
""".
-type update_params() :: #{
    name => binary() | omit | undefined,
    role => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for update.".
-type update_ids() :: #{project_id := binary(), service_account_id := binary()}.

-doc "Equivalent to `create(Client, ProjectId, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, ProjectId, Params) ->
    create(Client, ProjectId, Params, #{}).

-doc """
`POST /organization/projects/{project_id}/service_accounts`. Use an admin key and supply
`name`. In Body mode, close the handle after use.
""".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/service_accounts">>],
            keys => [name, create_service_account_only, expires_in_seconds, spend_limit],
            required => [name],
            schema =>
                <<"openai.types.admin.organization.projects.service_account_create_params:ServiceAccountCreateParams">>,
            mode => admin_projects_service_accounts_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[name]],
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
`DELETE /organization/projects/{project_id}/service_accounts/{service_account_id}`. Use an
admin key. In Body mode, close the handle after use.
""".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(
    Client, #{project_id := ProjectId, service_account_id := ServiceAccountId} = IDs, Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [
                <<"/organization/projects/">>,
                #{id => ProjectId},
                <<"/service_accounts/">>,
                #{id => ServiceAccountId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_service_accounts_delete,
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
`GET /organization/projects/{project_id}/service_accounts`. Use an admin key. Fetch one page
without prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/service_accounts">>],
            keys => ['after', limit],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.service_account_list_params:ServiceAccountListParams">>,
            mode => admin_projects_service_accounts_list,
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
`GET /organization/projects/{project_id}/service_accounts/{service_account_id}`. Use an admin
key. In Body mode, close the handle after use.
""".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(
    Client, #{project_id := ProjectId, service_account_id := ServiceAccountId} = IDs, Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/organization/projects/">>,
                #{id => ProjectId},
                <<"/service_accounts/">>,
                #{id => ServiceAccountId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_service_accounts_retrieve,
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
`POST /organization/projects/{project_id}/service_accounts/{service_account_id}`. Use an admin
key. In Body mode, close the handle after use.
""".
-spec update(openai:client(), update_ids(), update_params(), options()) -> openai:result().
update(
    Client,
    #{project_id := ProjectId, service_account_id := ServiceAccountId} = IDs,
    Params,
    Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/projects/">>,
                #{id => ProjectId},
                <<"/service_accounts/">>,
                #{id => ServiceAccountId}
            ],
            keys => [name, role],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.service_account_update_params:ServiceAccountUpdateParams">>,
            mode => admin_projects_service_accounts_update,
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
