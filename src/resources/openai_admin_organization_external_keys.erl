%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_external_keys).

-moduledoc "Operations on admin.organization.external_keys: create, delete, list, retrieve, validate. Calls share the client context. Closing a local handle does not roll back remote changes.".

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

%% Wire enum values: ["aws"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["gcp"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["azure"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["oci"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["ekm"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["psp_decryption"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: name, type.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `external_id`, `kms_arn`, `name`, `role_arn`.
""".
-type create_params() :: #{
    external_id => binary() | openai_request:named_value() | omit | undefined,
    kms_arn => binary() | openai_request:named_value() | omit | undefined,
    name => binary() | omit | undefined,
    role_arn => binary() | openai_request:named_value() | omit | undefined,
    type => binary() | omit | undefined,
    purpose => binary() | openai_request:named_value() | omit | undefined,
    audience => binary() | openai_request:named_value() | omit | undefined,
    kms_key_location => binary() | openai_request:named_value() | omit | undefined,
    kms_key_name => binary() | openai_request:named_value() | omit | undefined,
    kms_key_ring_name => binary() | openai_request:named_value() | omit | undefined,
    kms_project_id => binary() | openai_request:named_value() | omit | undefined,
    workload_identity_pool_id => binary() | openai_request:named_value() | omit | undefined,
    workload_identity_project_number => binary() | openai_request:named_value() | omit | undefined,
    workload_identity_provider_id => binary() | openai_request:named_value() | omit | undefined,
    kms_key_version => binary() | openai_request:named_value() | omit | undefined,
    key_name => binary() | openai_request:named_value() | omit | undefined,
    tenant_id => binary() | openai_request:named_value() | omit | undefined,
    vault_uri => binary() | openai_request:named_value() | omit | undefined,
    key_version => binary() | openai_request:named_value() | omit | undefined,
    key_ocid => binary() | openai_request:named_value() | omit | undefined,
    region => binary() | openai_request:named_value() | omit | undefined,
    vault_ocid => binary() | openai_request:named_value() | omit | undefined,
    key_version_ocid => binary() | openai_request:named_value() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["ekm", "psp_decryption"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `order`, `purpose`.
""".
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    purpose => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /organization/external_keys`. Use an admin key and supply `name`, `type`. In Body mode,
close the handle after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/external_keys">>],
            keys => [
                external_id,
                kms_arn,
                name,
                role_arn,
                type,
                purpose,
                audience,
                kms_key_location,
                kms_key_name,
                kms_key_ring_name,
                kms_project_id,
                workload_identity_pool_id,
                workload_identity_project_number,
                workload_identity_provider_id,
                kms_key_version,
                key_name,
                tenant_id,
                vault_uri,
                key_version,
                key_ocid,
                region,
                vault_ocid,
                key_version_ocid
            ],
            required => [name, type],
            schema =>
                {union, [
                    <<"openai.types.admin.organization.external_key_create_params:V1OrganizationExternalKeysPostRequestAws">>,
                    <<"openai.types.admin.organization.external_key_create_params:V1OrganizationExternalKeysPostRequestGcp">>,
                    <<"openai.types.admin.organization.external_key_create_params:V1OrganizationExternalKeysPostRequestAzure">>,
                    <<"openai.types.admin.organization.external_key_create_params:V1OrganizationExternalKeysPostRequestOci">>
                ]},
            mode => admin_external_keys_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [
                [external_id, kms_arn, name, role_arn, type],
                [
                    audience,
                    kms_key_location,
                    kms_key_name,
                    kms_key_ring_name,
                    kms_project_id,
                    name,
                    type,
                    workload_identity_pool_id,
                    workload_identity_project_number,
                    workload_identity_provider_id
                ],
                [key_name, name, tenant_id, type, vault_uri],
                [key_ocid, name, region, type, vault_ocid]
            ],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, ExternalKeyId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, ExternalKeyId) ->
    delete(Client, ExternalKeyId, #{}).

-doc """
`DELETE /organization/external_keys/{external_key_id}`. Use an admin key. In Body mode, close
the handle after use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, ExternalKeyId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/external_keys/">>, #{id => ExternalKeyId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_external_keys_delete,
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
`GET /organization/external_keys`. Use an admin key. Fetch one page without prefetching
subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/external_keys">>],
            keys => ['after', limit, order, purpose],
            required => [],
            schema =>
                <<"openai.types.admin.organization.external_key_list_params:ExternalKeyListParams">>,
            mode => admin_external_keys_list,
            page_kind => cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit, order, purpose],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, ExternalKeyId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ExternalKeyId) ->
    retrieve(Client, ExternalKeyId, #{}).

-doc """
`GET /organization/external_keys/{external_key_id}`. Use an admin key. In Body mode, close the
handle after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ExternalKeyId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/external_keys/">>, #{id => ExternalKeyId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_external_keys_retrieve,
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

-doc "Equivalent to `validate(Client, ExternalKeyId, #{})`.".
-spec validate(openai:client(), binary()) -> openai:result().
validate(Client, ExternalKeyId) ->
    validate(Client, ExternalKeyId, #{}).

-doc """
`POST /organization/external_keys/{external_key_id}/validate`. Use an admin key. In Body mode,
close the handle after use.
""".
-spec validate(openai:client(), binary(), options()) -> openai:result().
validate(Client, ExternalKeyId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/external_keys/">>, #{id => ExternalKeyId}, <<"/validate">>],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_external_keys_validate,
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
