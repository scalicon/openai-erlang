%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_workload_identity_providers_federation_rules).

-moduledoc "Operations on admin.organization.workload_identity_providers.federation_rules: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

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

%% Required across atom/binary spellings: attribute_matchers, project_id, service_account_id.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `attribute_matchers`, `project_id`, `service_account_id`, `description`.
""".
-type create_params() :: #{
    attribute_matchers =>
        #{binary() => binary() | boolean() | integer() | number()} | omit | undefined,
    project_id => binary() | omit | undefined,
    service_account_id => binary() | omit | undefined,
    description => binary() | omit | undefined,
    enabled => boolean() | omit | undefined,
    name => binary() | omit | undefined,
    permissions =>
        federation_rule_create_params__permissions_service_account_default()
        | federation_rule_create_params__permissions_restricted()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for delete.".
-type delete_ids() :: #{
    workload_identity_provider_id := binary(), workload_identity_federation_rule_id := binary()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `order`, `service_account_id`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    service_account_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{
    workload_identity_provider_id := binary(), workload_identity_federation_rule_id := binary()
}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `attribute_matchers`, `description`, `enabled`, `name`.
""".
-type update_params() :: #{
    attribute_matchers =>
        #{binary() => binary() | boolean() | integer() | number()} | omit | undefined,
    description => binary() | null | omit | undefined,
    enabled => boolean() | omit | undefined,
    name => binary() | null | omit | undefined,
    permissions =>
        federation_rule_update_params__permissions_default_permissions_param()
        | federation_rule_update_params__permissions_restricted_permissions_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for update.".
-type update_ids() :: #{
    workload_identity_provider_id := binary(), workload_identity_federation_rule_id := binary()
}.
%% Wire enum values: ["service_account_default"]. Erlang specs express JSON strings as binary().
-type federation_rule_create_params__permissions_service_account_default() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["restricted"]. Erlang specs express JSON strings as binary().
-type federation_rule_create_params__permissions_restricted() :: #{
    scopes => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["service_account_default"]. Erlang specs express JSON strings as binary().
-type federation_rule_update_params__permissions_default_permissions_param() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["restricted"]. Erlang specs express JSON strings as binary().
-type federation_rule_update_params__permissions_restricted_permissions_param() :: #{
    scopes => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, WorkloadIdentityProviderId, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, WorkloadIdentityProviderId, Params) ->
    create(Client, WorkloadIdentityProviderId, Params, #{}).

-doc """
`POST
/organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules`.
Use an admin key and supply `attribute_matchers`, `project_id`, `service_account_id`. In Body
mode, close the handle after use.
""".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, WorkloadIdentityProviderId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/workload_identity_providers/">>,
                #{id => WorkloadIdentityProviderId},
                <<"/federation_rules">>
            ],
            keys => [
                attribute_matchers,
                project_id,
                service_account_id,
                description,
                enabled,
                name,
                permissions
            ],
            required => [attribute_matchers, project_id, service_account_id],
            schema =>
                <<"openai.types.admin.organization.workload_identity_providers.federation_rule_create_params:FederationRuleCreateParams">>,
            mode => admin_workload_identity_providers_federation_rules_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[attribute_matchers, project_id, service_account_id]],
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
`DELETE
/organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules/{workload_identity_federation_rule_id}`.
Use an admin key. In Body mode, close the handle after use.
""".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(
    Client,
    #{
        workload_identity_provider_id := WorkloadIdentityProviderId,
        workload_identity_federation_rule_id := WorkloadIdentityFederationRuleId
    } = IDs,
    Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [
                <<"/organization/workload_identity_providers/">>,
                #{id => WorkloadIdentityProviderId},
                <<"/federation_rules/">>,
                #{id => WorkloadIdentityFederationRuleId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_workload_identity_providers_federation_rules_delete,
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

-doc "Equivalent to `list(Client, WorkloadIdentityProviderId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, WorkloadIdentityProviderId, Params) ->
    list(Client, WorkloadIdentityProviderId, Params, #{}).

-doc """
`GET
/organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules`.
Use an admin key. Fetch one page without prefetching subsequent pages. In Body mode, close the
handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, WorkloadIdentityProviderId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/organization/workload_identity_providers/">>,
                #{id => WorkloadIdentityProviderId},
                <<"/federation_rules">>
            ],
            keys => ['after', limit, order, service_account_id],
            required => [],
            schema =>
                <<"openai.types.admin.organization.workload_identity_providers.federation_rule_list_params:FederationRuleListParams">>,
            mode => admin_workload_identity_providers_federation_rules_list,
            page_kind => cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit, order, service_account_id],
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
`GET
/organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules/{workload_identity_federation_rule_id}`.
Use an admin key. In Body mode, close the handle after use.
""".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(
    Client,
    #{
        workload_identity_provider_id := WorkloadIdentityProviderId,
        workload_identity_federation_rule_id := WorkloadIdentityFederationRuleId
    } = IDs,
    Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/organization/workload_identity_providers/">>,
                #{id => WorkloadIdentityProviderId},
                <<"/federation_rules/">>,
                #{id => WorkloadIdentityFederationRuleId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_workload_identity_providers_federation_rules_retrieve,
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
`POST
/organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules/{workload_identity_federation_rule_id}`.
Use an admin key. In Body mode, close the handle after use.
""".
-spec update(openai:client(), update_ids(), update_params(), options()) -> openai:result().
update(
    Client,
    #{
        workload_identity_provider_id := WorkloadIdentityProviderId,
        workload_identity_federation_rule_id := WorkloadIdentityFederationRuleId
    } = IDs,
    Params,
    Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/workload_identity_providers/">>,
                #{id => WorkloadIdentityProviderId},
                <<"/federation_rules/">>,
                #{id => WorkloadIdentityFederationRuleId}
            ],
            keys => [attribute_matchers, description, enabled, name, permissions],
            required => [],
            schema =>
                <<"openai.types.admin.organization.workload_identity_providers.federation_rule_update_params:FederationRuleUpdateParams">>,
            mode => admin_workload_identity_providers_federation_rules_update,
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
