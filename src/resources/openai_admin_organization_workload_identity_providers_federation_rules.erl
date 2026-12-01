%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_workload_identity_providers_federation_rules).

-moduledoc "Finite admin.organization.workload_identity_providers.federation_rules resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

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

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: attribute_matchers, project_id, service_account_id.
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
-type delete_ids() :: #{
    workload_identity_provider_id := binary(), workload_identity_federation_rule_id := binary()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    service_account_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type retrieve_ids() :: #{
    workload_identity_provider_id := binary(), workload_identity_federation_rule_id := binary()
}.
%% Required across atom/binary spellings: none.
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

-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, WorkloadIdentityProviderId, Params) ->
    create(Client, WorkloadIdentityProviderId, Params, #{}).

-doc "POST /organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules; required Params attribute_matchers, project_id, service_account_id; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc "DELETE /organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules/{workload_identity_federation_rule_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, WorkloadIdentityProviderId, Params) ->
    list(Client, WorkloadIdentityProviderId, Params, #{}).

-doc "GET /organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules/{workload_identity_federation_rule_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec update(openai:client(), update_ids(), update_params()) -> openai:result().
update(Client, IDs, Params) ->
    update(Client, IDs, Params, #{}).

-doc "POST /organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules/{workload_identity_federation_rule_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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
