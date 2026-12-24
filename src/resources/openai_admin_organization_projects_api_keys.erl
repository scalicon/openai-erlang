%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_api_keys).

-moduledoc "Finite admin.organization.projects.api_keys resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([delete/2, delete/3, list/3, list/4, retrieve/2, retrieve/3, update/3, update/4]).
-export([retrieve/4]).

-export_type([options/0, delete_ids/0, list_params/0, retrieve_ids/0, update_params/0, update_ids/0]).
-export_type([retrieve_params/0]).

-type options() :: openai_request:resource_options().

-type delete_ids() :: #{project_id := binary(), api_key_id := binary()}.
%% Wire enum values: ["active", "inactive", "any"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    owner_project_access => binary() | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type retrieve_ids() :: #{project_id := binary(), api_key_id := binary()}.

-type retrieve_params() :: #{
    include_disabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-type update_params() :: #{
    expires_in_seconds => integer() | omit | undefined,
    scopes => [binary()] | omit | undefined,
    spend_limit => spend_limit() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type update_ids() :: #{project_id := binary(), api_key_id := binary()}.

-type spend_limit() :: #{
    currency => binary() | omit | undefined,
    interval => binary() | omit | undefined,
    threshold_amount => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc "DELETE /organization/projects/{project_id}/api_keys/{api_key_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, ProjectId, Params) ->
    list(Client, ProjectId, Params, #{}).

-doc "GET /organization/projects/{project_id}/api_keys; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /organization/projects/{project_id}/api_keys/{api_key_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec update(openai:client(), update_ids(), update_params()) -> openai:result().
update(Client, IDs, Params) ->
    update(Client, IDs, Params, #{}).

-doc "POST /organization/projects/{project_id}/api_keys/{api_key_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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
