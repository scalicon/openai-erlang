%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_api_keys).

-moduledoc "Operations on admin.organization.projects.api_keys: delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([delete/2, delete/3, list/3, list/4, retrieve/2, retrieve/3, update/3, update/4]).
-export([retrieve/4]).

-export_type([options/0, delete_ids/0, list_params/0, retrieve_ids/0, update_params/0, update_ids/0]).
-export_type([retrieve_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc "Path identifiers supplied before URL escaping for delete.".
-type delete_ids() :: #{project_id := binary(), api_key_id := binary()}.
%% Wire enum values: ["active", "inactive", "any"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `owner_project_access`, `status`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    owner_project_access => binary() | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{project_id := binary(), api_key_id := binary()}.

-doc """
Request fields for the retrieve operation, separate from transport settings. Supported keys
include `include_disabled`.
""".
-type retrieve_params() :: #{
    include_disabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `expires_in_seconds`, `scopes`, `spend_limit`.
""".
-type update_params() :: #{
    expires_in_seconds => integer() | omit | undefined,
    scopes => [binary()] | omit | undefined,
    spend_limit => spend_limit() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for update.".
-type update_ids() :: #{project_id := binary(), api_key_id := binary()}.

-type spend_limit() :: #{
    currency => binary() | omit | undefined,
    interval => binary() | omit | undefined,
    threshold_amount => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `delete(Client, IDs, #{})`.".
-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc """
`DELETE /organization/projects/{project_id}/api_keys/{api_key_id}`. Use an admin key. In Body
mode, close the handle after use.
""".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{project_id := ProjectId, api_key_id := ApiKeyId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [
                <<"/organization/projects/">>,
                #{id => ProjectId},
                <<"/api_keys/">>,
                #{id => ApiKeyId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_api_keys_delete,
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
`GET /organization/projects/{project_id}/api_keys`. Use an admin key. Fetch one page without
prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/api_keys">>],
            keys => ['after', limit, owner_project_access, status],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.api_key_list_params:APIKeyListParams">>,
            mode => admin_projects_api_keys_list,
            page_kind => conversation_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit, owner_project_access, status],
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
GET /organization/projects/{project_id}/api_keys/{api_key_id}; required Params none;
admin-only. Normal/raw/Body share existing lifecycle. Equivalent to `retrieve(Client, IDs, #{},
Options)`.
""".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, IDs, Options) ->
    retrieve(Client, IDs, #{}, Options).

-doc "Retrieve with named include_disabled query; retrieve/3 retains its existing Options argument.".
-spec retrieve(openai:client(), retrieve_ids(), retrieve_params(), options()) -> openai:result().
retrieve(Client, #{project_id := ProjectId, api_key_id := ApiKeyId} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/organization/projects/">>,
                #{id => ProjectId},
                <<"/api_keys/">>,
                #{id => ApiKeyId}
            ],
            keys => [include_disabled],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.api_key_retrieve_params:APIKeyRetrieveParams">>,
            mode => admin_projects_api_keys_retrieve,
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
retrieve(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `update(Client, IDs, Params, #{})`.".
-spec update(openai:client(), update_ids(), update_params()) -> openai:result().
update(Client, IDs, Params) ->
    update(Client, IDs, Params, #{}).

-doc """
`POST /organization/projects/{project_id}/api_keys/{api_key_id}`. Use an admin key. In Body
mode, close the handle after use.
""".
-spec update(openai:client(), update_ids(), update_params(), options()) -> openai:result().
update(Client, #{project_id := ProjectId, api_key_id := ApiKeyId} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/projects/">>,
                #{id => ProjectId},
                <<"/api_keys/">>,
                #{id => ApiKeyId}
            ],
            keys => [expires_in_seconds, scopes, spend_limit],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.api_key_update_params:APIKeyUpdateParams">>,
            mode => admin_projects_api_keys_update,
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
