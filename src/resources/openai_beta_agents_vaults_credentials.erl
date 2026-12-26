%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_vaults_credentials).

-moduledoc "Operations on beta.agents.vaults.credentials: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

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

%% Required across atom/binary spellings: auth, name.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `auth`, `name`, `metadata`.
""".
-type create_params() :: #{
    auth =>
        credential_auth_create_param__create_vault_credential_auth_param_mcp_oauth()
        | credential_auth_create_param__create_vault_credential_auth_param_static_bearer()
        | credential_auth_create_param__create_vault_credential_auth_param_environment_variable()
        | omit
        | undefined,
    name => binary() | omit | undefined,
    metadata => #{binary() => binary()} | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for delete.".
-type delete_ids() :: #{vault_id := binary(), credential_id := binary()}.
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
-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{vault_id := binary(), credential_id := binary()}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `auth`, `metadata`.
""".
-type update_params() :: #{
    auth =>
        credential_auth_rotate_param__rotate_vault_credential_auth_param_mcp_oauth()
        | credential_auth_rotate_param__rotate_vault_credential_auth_param_static_bearer()
        | credential_auth_rotate_param__rotate_vault_credential_auth_param_environment_variable()
        | omit
        | undefined,
    metadata => #{binary() => binary()} | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for update.".
-type update_ids() :: #{vault_id := binary(), credential_id := binary()}.
%% Wire enum values: ["mcp_oauth"]. Erlang specs express JSON strings as binary().
-type credential_auth_create_param__create_vault_credential_auth_param_mcp_oauth() :: #{
    access_token => binary() | omit | undefined,
    mcp_server_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    expires_at => binary() | null | omit | undefined,
    refresh =>
        credential_auth_create_param__create_vault_credential_auth_param_mcp_oauth_refresh()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["static_bearer"]. Erlang specs express JSON strings as binary().
-type credential_auth_create_param__create_vault_credential_auth_param_static_bearer() :: #{
    token => binary() | omit | undefined,
    mcp_server_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["environment_variable"]. Erlang specs express JSON strings as binary().
-type credential_auth_create_param__create_vault_credential_auth_param_environment_variable() :: #{
    networking =>
        credential_networking_param__vault_credential_networking_param_unrestricted()
        | credential_networking_param__vault_credential_networking_param_limited()
        | omit
        | undefined,
    secret_name => binary() | omit | undefined,
    secret_value => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_oauth"]. Erlang specs express JSON strings as binary().
-type credential_auth_rotate_param__rotate_vault_credential_auth_param_mcp_oauth() :: #{
    type => binary() | omit | undefined,
    access_token => binary() | null | omit | undefined,
    expires_at => binary() | null | omit | undefined,
    refresh =>
        credential_auth_rotate_param__rotate_vault_credential_auth_param_mcp_oauth_refresh()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["static_bearer"]. Erlang specs express JSON strings as binary().
-type credential_auth_rotate_param__rotate_vault_credential_auth_param_static_bearer() :: #{
    token => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["environment_variable"]. Erlang specs express JSON strings as binary().
-type credential_auth_rotate_param__rotate_vault_credential_auth_param_environment_variable() :: #{
    secret_value => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type credential_auth_create_param__create_vault_credential_auth_param_mcp_oauth_refresh() :: #{
    client_id => binary() | omit | undefined,
    refresh_token => binary() | omit | undefined,
    token_endpoint => binary() | omit | undefined,
    token_endpoint_auth =>
        mcp_oauth_token_endpoint_auth_create_param__create_mcp_oauth_token_endpoint_auth_param_none()
        | mcp_oauth_token_endpoint_auth_create_param__create_mcp_oauth_token_endpoint_auth_param_client_secret_basic()
        | mcp_oauth_token_endpoint_auth_create_param__create_mcp_oauth_token_endpoint_auth_param_client_secret_post()
        | omit
        | undefined,
    resource => binary() | null | omit | undefined,
    scope => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["unrestricted"]. Erlang specs express JSON strings as binary().
-type credential_networking_param__vault_credential_networking_param_unrestricted() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["limited"]. Erlang specs express JSON strings as binary().
-type credential_networking_param__vault_credential_networking_param_limited() :: #{
    allowed_hosts => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type credential_auth_rotate_param__rotate_vault_credential_auth_param_mcp_oauth_refresh() :: #{
    refresh_token => binary() | null | omit | undefined,
    scope => binary() | null | omit | undefined,
    token_endpoint_auth =>
        mcp_oauth_token_endpoint_auth_rotate_param__rotate_mcp_oauth_token_endpoint_auth_param_client_secret_basic()
        | mcp_oauth_token_endpoint_auth_rotate_param__rotate_mcp_oauth_token_endpoint_auth_param_client_secret_post()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["none"]. Erlang specs express JSON strings as binary().
-type mcp_oauth_token_endpoint_auth_create_param__create_mcp_oauth_token_endpoint_auth_param_none() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["client_secret_basic"]. Erlang specs express JSON strings as binary().
-type mcp_oauth_token_endpoint_auth_create_param__create_mcp_oauth_token_endpoint_auth_param_client_secret_basic() :: #{
    client_secret => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["client_secret_post"]. Erlang specs express JSON strings as binary().
-type mcp_oauth_token_endpoint_auth_create_param__create_mcp_oauth_token_endpoint_auth_param_client_secret_post() :: #{
    client_secret => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["client_secret_basic"]. Erlang specs express JSON strings as binary().
-type mcp_oauth_token_endpoint_auth_rotate_param__rotate_mcp_oauth_token_endpoint_auth_param_client_secret_basic() :: #{
    type => binary() | omit | undefined,
    client_secret => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["client_secret_post"]. Erlang specs express JSON strings as binary().
-type mcp_oauth_token_endpoint_auth_rotate_param__rotate_mcp_oauth_token_endpoint_auth_param_client_secret_post() :: #{
    type => binary() | omit | undefined,
    client_secret => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, VaultId, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, VaultId, Params) ->
    create(Client, VaultId, Params, #{}).

-doc """
`POST /vaults/{vault_id}/credentials`. Use bearer authentication and supply `auth`, `name`. In
Body mode, close the handle after use.
""".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, VaultId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/vaults/">>, #{id => VaultId}, <<"/credentials">>],
            keys => [auth, name, metadata],
            required => [auth, name],
            schema =>
                <<"openai.types.beta.agents.vaults.credential_create_params:CredentialCreateParams">>,
            required_param_sets => [[auth, name]],
            mode => beta_agents_vaults_credentials_create,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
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
`DELETE /vaults/{vault_id}/credentials/{credential_id}`. Use bearer authentication. In Body
mode, close the handle after use.
""".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{vault_id := VaultId, credential_id := CredentialId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/vaults/">>, #{id => VaultId}, <<"/credentials/">>, #{id => CredentialId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_vaults_credentials_delete,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
delete(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `list(Client, VaultId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, VaultId, Params) ->
    list(Client, VaultId, Params, #{}).

-doc """
`GET /vaults/{vault_id}/credentials`. Use bearer authentication. Fetch one page without
prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, VaultId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/vaults/">>, #{id => VaultId}, <<"/credentials">>],
            keys => ['after', limit, metadata, order, status],
            required => [],
            schema =>
                <<"openai.types.beta.agents.vaults.credential_list_params:CredentialListParams">>,
            required_param_sets => [[]],
            mode => beta_agents_vaults_credentials_list,
            page_kind => cursor,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => ['after', limit, metadata, order, status],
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
`GET /vaults/{vault_id}/credentials/{credential_id}`. Use bearer authentication. In Body mode,
close the handle after use.
""".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, #{vault_id := VaultId, credential_id := CredentialId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/vaults/">>, #{id => VaultId}, <<"/credentials/">>, #{id => CredentialId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_vaults_credentials_retrieve,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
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
`POST /vaults/{vault_id}/credentials/{credential_id}`. Use bearer authentication. In Body mode,
close the handle after use.
""".
-spec update(openai:client(), update_ids(), update_params(), options()) -> openai:result().
update(Client, #{vault_id := VaultId, credential_id := CredentialId} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/vaults/">>, #{id => VaultId}, <<"/credentials/">>, #{id => CredentialId}],
            keys => [auth, metadata],
            required => [],
            schema =>
                <<"openai.types.beta.agents.vaults.credential_update_params:CredentialUpdateParams">>,
            required_param_sets => [[]],
            mode => beta_agents_vaults_credentials_update,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    );
update(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
