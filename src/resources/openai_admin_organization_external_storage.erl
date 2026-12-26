%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_external_storage).

-moduledoc "Operations on admin.organization.external_storage: create, delete, list, retrieve, validate. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([
    create/2, create/3,
    delete/2, delete/3,
    list/2, list/3,
    retrieve/2, retrieve/3,
    validate/2, validate/3
]).

-export_type([options/0, create_params/0, list_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: project_id, provider.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `project_id`, `provider`.
""".
-type create_params() :: #{
    project_id => binary() | omit | undefined,
    provider =>
        external_storage_create_params__provider_aws()
        | external_storage_create_params__provider_azure()
        | external_storage_create_params__provider_gcp()
        | external_storage_create_params__provider_oci()
        | external_storage_create_params__provider_custom_endpoint()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `order`, `project_id`.
""".
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    project_id => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Custom endpoint policy is enforced by the service; no endpoint is contacted locally.
-type external_storage_create_params__provider_custom_endpoint() :: #{
    endpoint_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    geography => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

%% Wire enum values: ["aws"]. Erlang specs express JSON strings as binary().
-type external_storage_create_params__provider_aws() :: #{
    bucket => binary() | omit | undefined,
    role_arn => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["azure"]. Erlang specs express JSON strings as binary().
-type external_storage_create_params__provider_azure() :: #{
    account_name => binary() | omit | undefined,
    container => binary() | omit | undefined,
    resource_group => binary() | omit | undefined,
    subscription_id => binary() | omit | undefined,
    tenant_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["gcp"]. Erlang specs express JSON strings as binary().
-type external_storage_create_params__provider_gcp() :: #{
    bucket => binary() | omit | undefined,
    type => binary() | omit | undefined,
    workload_identity_pool_id => binary() | omit | undefined,
    workload_identity_project_number => binary() | omit | undefined,
    workload_identity_provider_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["oci"]. Erlang specs express JSON strings as binary().
-type external_storage_create_params__provider_oci() :: #{
    bucket => binary() | omit | undefined,
    region => binary() | omit | undefined,
    tenancy_ocid => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /organization/external_storage`. Use an admin key and supply `project_id`, `provider`. In
Body mode, close the handle after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/external_storage">>],
            keys => [project_id, provider],
            required => [project_id, provider],
            schema =>
                <<"openai.types.admin.organization.external_storage_create_params:ExternalStorageCreateParams">>,
            mode => admin_external_storage_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[project_id, provider]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, ExternalStorageId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, ExternalStorageId) ->
    delete(Client, ExternalStorageId, #{}).

-doc """
`DELETE /organization/external_storage/{external_storage_id}`. Use an admin key. In Body mode,
close the handle after use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, ExternalStorageId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/external_storage/">>, #{id => ExternalStorageId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_external_storage_delete,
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
`GET /organization/external_storage`. Use an admin key. Fetch one page without prefetching
subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/external_storage">>],
            keys => ['after', limit, order, project_id],
            required => [],
            schema =>
                <<"openai.types.admin.organization.external_storage_list_params:ExternalStorageListParams">>,
            mode => admin_external_storage_list,
            page_kind => cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit, order, project_id],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, ExternalStorageId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ExternalStorageId) ->
    retrieve(Client, ExternalStorageId, #{}).

-doc """
`GET /organization/external_storage/{external_storage_id}`. Use an admin key. In Body mode,
close the handle after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ExternalStorageId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/external_storage/">>, #{id => ExternalStorageId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_external_storage_retrieve,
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

-doc "Equivalent to `validate(Client, ExternalStorageId, #{})`.".
-spec validate(openai:client(), binary()) -> openai:result().
validate(Client, ExternalStorageId) ->
    validate(Client, ExternalStorageId, #{}).

-doc """
`POST /organization/external_storage/{external_storage_id}/validate`. Use an admin key. In Body
mode, close the handle after use.
""".
-spec validate(openai:client(), binary(), options()) -> openai:result().
validate(Client, ExternalStorageId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/external_storage/">>, #{id => ExternalStorageId}, <<"/validate">>
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_external_storage_validate,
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
