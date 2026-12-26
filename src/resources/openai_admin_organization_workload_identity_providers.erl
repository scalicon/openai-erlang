%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_workload_identity_providers).

-moduledoc "Operations on admin.organization.workload_identity_providers: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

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

%% Wire enum values: ["oidc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: audience, issuer, name, type.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `audience`, `issuer`, `name`, `type`.
""".
-type create_params() :: #{
    audience => binary() | omit | undefined,
    issuer => binary() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    attribute_transformations =>
        [workload_identity_provider_create_params__attribute_transformation()] | omit | undefined,
    description => binary() | omit | undefined,
    enabled => boolean() | omit | undefined,
    verification =>
        workload_identity_provider_create_params__verification_discovery()
        | workload_identity_provider_create_params__verification_uploaded_jwks()
        | omit
        | undefined,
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
include `attribute_transformations`, `audience`, `description`, `enabled`.
""".
-type update_params() :: #{
    attribute_transformations =>
        [workload_identity_provider_update_params__attribute_transformation()] | omit | undefined,
    audience => binary() | omit | undefined,
    description => binary() | null | omit | undefined,
    enabled => boolean() | omit | undefined,
    issuer => binary() | omit | undefined,
    name => binary() | omit | undefined,
    verification =>
        workload_identity_provider_update_params__verification_discovery_verification_param()
        | workload_identity_provider_update_params__verification_uploaded_jwks_verification_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type workload_identity_provider_create_params__attribute_transformation() :: #{
    attribute => binary() | omit | undefined,
    expression => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["discovery"]. Erlang specs express JSON strings as binary().
-type workload_identity_provider_create_params__verification_discovery() :: #{
    discovery_url => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["uploaded_jwks"]. Erlang specs express JSON strings as binary().
-type workload_identity_provider_create_params__verification_uploaded_jwks() :: #{
    jwks => #{binary() => openai_request:named_value()} | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type workload_identity_provider_update_params__attribute_transformation() :: #{
    attribute => binary() | omit | undefined,
    expression => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["discovery"]. Erlang specs express JSON strings as binary().
-type workload_identity_provider_update_params__verification_discovery_verification_param() :: #{
    discovery_url => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["uploaded_jwks"]. Erlang specs express JSON strings as binary().
-type workload_identity_provider_update_params__verification_uploaded_jwks_verification_param() :: #{
    jwks => #{binary() => openai_request:named_value()} | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /organization/workload_identity_providers`. Use an admin key and supply `audience`,
`issuer`, `name`, `type`. In Body mode, close the handle after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/workload_identity_providers">>],
            keys => [
                audience,
                issuer,
                name,
                type,
                attribute_transformations,
                description,
                enabled,
                verification
            ],
            required => [audience, issuer, name, type],
            schema =>
                <<"openai.types.admin.organization.workload_identity_provider_create_params:WorkloadIdentityProviderCreateParams">>,
            mode => admin_workload_identity_providers_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[audience, issuer, name, type]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, WorkloadIdentityProviderId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, WorkloadIdentityProviderId) ->
    delete(Client, WorkloadIdentityProviderId, #{}).

-doc """
`DELETE /organization/workload_identity_providers/{workload_identity_provider_id}`. Use an
admin key. In Body mode, close the handle after use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, WorkloadIdentityProviderId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [
                <<"/organization/workload_identity_providers/">>,
                #{id => WorkloadIdentityProviderId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_workload_identity_providers_delete,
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
`GET /organization/workload_identity_providers`. Use an admin key. Fetch one page without
prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/workload_identity_providers">>],
            keys => ['after', limit, order],
            required => [],
            schema =>
                <<"openai.types.admin.organization.workload_identity_provider_list_params:WorkloadIdentityProviderListParams">>,
            mode => admin_workload_identity_providers_list,
            page_kind => cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, WorkloadIdentityProviderId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, WorkloadIdentityProviderId) ->
    retrieve(Client, WorkloadIdentityProviderId, #{}).

-doc """
`GET /organization/workload_identity_providers/{workload_identity_provider_id}`. Use an admin
key. In Body mode, close the handle after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, WorkloadIdentityProviderId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/organization/workload_identity_providers/">>,
                #{id => WorkloadIdentityProviderId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_workload_identity_providers_retrieve,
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

-doc "Equivalent to `update(Client, WorkloadIdentityProviderId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, WorkloadIdentityProviderId, Params) ->
    update(Client, WorkloadIdentityProviderId, Params, #{}).

-doc """
`POST /organization/workload_identity_providers/{workload_identity_provider_id}`. Use an admin
key. In Body mode, close the handle after use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, WorkloadIdentityProviderId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/workload_identity_providers/">>,
                #{id => WorkloadIdentityProviderId}
            ],
            keys => [
                attribute_transformations,
                audience,
                description,
                enabled,
                issuer,
                name,
                verification
            ],
            required => [],
            schema =>
                <<"openai.types.admin.organization.workload_identity_provider_update_params:WorkloadIdentityProviderUpdateParams">>,
            mode => admin_workload_identity_providers_update,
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
