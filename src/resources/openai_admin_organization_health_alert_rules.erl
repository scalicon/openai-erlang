%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_health_alert_rules).

-moduledoc "Organization health alert rules, optimistic versions and explicit lazy token pagination. Requires admin credentials.".

-export([
    create/2, create/3,
    retrieve/2, retrieve/3,
    update/3, update/4,
    list/1, list/2, list/3,
    delete/3, delete/4
]).

-export_type([options/0, create_params/0, update_params/0, list_params/0, delete_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `condition`, `name`, `enabled`, `filters`.
""".
-type create_params() :: #{
    condition => #{atom() | binary() => openai_request:named_value()} | omit | undefined,
    name => binary() | omit | undefined,
    enabled => boolean() | null | omit | undefined,
    filters => #{atom() | binary() => openai_request:named_value()} | null | omit | undefined,
    notifications => #{atom() | binary() => openai_request:named_value()} | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `expected_version`, `condition`, `name`, `enabled`.
""".
-type update_params() :: #{
    expected_version => integer() | omit | undefined,
    condition => #{atom() | binary() => openai_request:named_value()} | omit | undefined,
    name => binary() | omit | undefined,
    enabled => boolean() | omit | undefined,
    filters => #{atom() | binary() => openai_request:named_value()} | omit | undefined,
    notifications => #{atom() | binary() => openai_request:named_value()} | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`enabled`, `limit`, `page`, `type`.
""".
-type list_params() :: #{
    enabled => boolean() | omit | undefined,
    limit => integer() | omit | undefined,
    page => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request fields for the delete operation, separate from transport settings. Supported keys
include `expected_version`.
""".
-type delete_params() :: #{
    expected_version => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Create a rule with condition and name; optional null values are sent unchanged. Equivalent to
`create(Client, Params, #{})`.
""".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
Create a organization health alert rule using the supplied fields and transport overrides.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    request(Client, post, [], Params, Options, #{
        keys => [condition, name, enabled, filters, notifications],
        required => [condition, name],
        schema =>
            <<"openai.types.admin.organization.health.alert_rule_create_params:AlertRuleCreateParams">>
    }).

-doc """
Retrieve the current rule configuration and version. Equivalent to `retrieve(Client, RuleID,
#{})`.
""".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, RuleID) ->
    retrieve(Client, RuleID, #{}).

-doc "Fetch the selected organization health alert rule using per-call request options.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, RuleID, Options) ->
    request(Client, get, [<<"/">>, #{id => RuleID}], #{}, Options, #{}).

-doc """
Update a rule at expected_version. Omission and an empty notifications object remain distinct.
Equivalent to `update(Client, RuleID, Params, #{})`.
""".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, RuleID, Params) ->
    update(Client, RuleID, Params, #{}).

-doc "Apply the supplied changes to the selected organization health alert rule.".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, RuleID, Params, Options) ->
    request(Client, post, [<<"/">>, #{id => RuleID}], Params, Options, #{
        keys => [expected_version, condition, enabled, filters, name, notifications],
        required => [expected_version],
        schema =>
            <<"openai.types.admin.organization.health.alert_rule_update_params:AlertRuleUpdateParams">>
    }).

-doc """
Fetch one token page; continuations perform HTTP only when explicitly requested. Equivalent to
`list(Client, #{})`.
""".
-spec list(openai:client()) -> openai_page:result().
list(Client) ->
    list(Client, #{}).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "Fetch the first page of organization health alert rules without prefetching later pages.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    request(Client, get, [], Params, Options, #{
        keys => [enabled, limit, page, type],
        query_keys => [enabled, limit, page, type],
        schema =>
            <<"openai.types.admin.organization.health.alert_rule_list_params:AlertRuleListParams">>,
        mode => admin_health_rules_list,
        page_kind => token
    }).

-doc """
Delete a rule at expected_version, carried in the query rather than a JSON body. Equivalent to
`delete(Client, RuleID, Params, #{})`.
""".
-spec delete(openai:client(), binary(), delete_params()) -> openai:result().
delete(Client, RuleID, Params) ->
    delete(Client, RuleID, Params, #{}).

-doc "Delete the selected organization health alert rule and return the service result.".
-spec delete(openai:client(), binary(), delete_params(), options()) -> openai:result().
delete(Client, RuleID, Params, Options) ->
    request(Client, delete, [<<"/">>, #{id => RuleID}], Params, Options, #{
        keys => [expected_version],
        required => [expected_version],
        query_keys => [expected_version],
        schema =>
            <<"openai.types.admin.organization.health.alert_rule_delete_params:AlertRuleDeleteParams">>,
        mode => admin_health_rule_deleted
    }).

%% Build the organization health alert rules route and dispatch with the operation’s
%% authentication and response mode.
-spec request(
    openai:client(),
    get | post | delete,
    [binary() | #{id := binary()}],
    create_params() | update_params() | list_params() | delete_params(),
    options(),
    #{atom() => term()}
) -> openai:result() | openai_page:result().
request(Client, Method, Suffix, Params, Options, Descriptor) ->
    openai_request:resource_call(
        Client,
        maps:merge(
            #{
                method => Method,
                path => [<<"/organization/health/alert_rules">> | Suffix],
                keys => [],
                required => [],
                schema => raw,
                mode => admin_health_rule,
                page_kind => none,
                beta => false,
                security => #{admin_api_key_auth => true},
                query_keys => [],
                encoding => json
            },
            Descriptor
        ),
        Params,
        Options
    ).
