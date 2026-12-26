%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_vaults).

-moduledoc "Operations on beta.agents.vaults: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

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

%% Required across atom/binary spellings: none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `metadata`, `name`.
""".
-type create_params() :: #{
    metadata => #{binary() => binary()} | null | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["active", "archived"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["active", "archived"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `metadata`, `order`, `status`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    metadata => #{binary() => binary()} | omit | undefined,
    order => binary() | omit | undefined,
    status => binary() | [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `metadata`, `name`.
""".
-type update_params() :: #{
    metadata => #{binary() => binary()} | omit | undefined,
    name => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "`POST /vaults`. Use bearer authentication. In Body mode, close the handle after use.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/vaults">>],
            keys => [metadata, name],
            required => [],
            schema => <<"openai.types.beta.agents.vault_create_params:VaultCreateParams">>,
            required_param_sets => [[]],
            mode => beta_agents_vaults_create,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, VaultId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, VaultId) ->
    delete(Client, VaultId, #{}).

-doc """
`DELETE /vaults/{vault_id}`. Use bearer authentication. In Body mode, close the handle after
use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, VaultId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/vaults/">>, #{id => VaultId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_vaults_delete,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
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
`GET /vaults`. Use bearer authentication. Fetch one page without prefetching subsequent pages.
In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/vaults">>],
            keys => ['after', limit, metadata, order, status],
            required => [],
            schema => <<"openai.types.beta.agents.vault_list_params:VaultListParams">>,
            required_param_sets => [[]],
            mode => beta_agents_vaults_list,
            page_kind => cursor,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => ['after', limit, metadata, order, status],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, VaultId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, VaultId) ->
    retrieve(Client, VaultId, #{}).

-doc """
`GET /vaults/{vault_id}`. Use bearer authentication. In Body mode, close the handle after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, VaultId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/vaults/">>, #{id => VaultId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_vaults_retrieve,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-doc "Equivalent to `update(Client, VaultId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, VaultId, Params) ->
    update(Client, VaultId, Params, #{}).

-doc """
`POST /vaults/{vault_id}`. Use bearer authentication. In Body mode, close the handle after use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, VaultId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/vaults/">>, #{id => VaultId}],
            keys => [metadata, name],
            required => [],
            schema => <<"openai.types.beta.agents.vault_update_params:VaultUpdateParams">>,
            required_param_sets => [[]],
            mode => beta_agents_vaults_update,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
