%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_health_alert_rules).

-moduledoc "Project-scoped health alert rules using shared admin authentication, model descriptors and token pages.".

-export([
    create/3, create/4,
    retrieve/2, retrieve/3,
    update/3, update/4,
    list/2, list/3, list/4,
    delete/3, delete/4
]).

-export_type([options/0, ids/0, create_params/0, update_params/0, list_params/0, delete_params/0]).

-type options() :: openai_request:resource_options().

-type ids() :: #{project_id := binary(), alert_rule_id := binary()}.

-type create_params() :: openai_admin_organization_health_alert_rules:create_params().

-type update_params() :: openai_admin_organization_health_alert_rules:update_params().

-type list_params() :: openai_admin_organization_health_alert_rules:list_params().

-type delete_params() :: openai_admin_organization_health_alert_rules:delete_params().

-doc "Create a project-owned health rule with condition and name.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, ProjectID, Params) ->
    create(Client, ProjectID, Params, #{}).

-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, ProjectID, Params, Options) ->
    request(Client, ProjectID, post, [], Params, Options, #{
        keys => [condition, name, enabled, filters, notifications],
        required => [condition, name],
        schema =>
            <<"openai.types.admin.organization.health.alert_rule_create_params:AlertRuleCreateParams">>
    }).

-doc "Retrieve a project rule using project_id and alert_rule_id.".
-spec retrieve(openai:client(), ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-spec retrieve(openai:client(), ids(), options()) -> openai:result().
retrieve(Client, #{project_id := ProjectID, alert_rule_id := RuleID} = IDs, Options) when
    map_size(IDs) =:= 2
->
    request(Client, ProjectID, get, [<<"/">>, #{id => RuleID}], #{}, Options, #{});
retrieve(_, _, _) ->
    invalid_ids().

-doc "Update a project rule with the current expected_version.".
-spec update(openai:client(), ids(), update_params()) -> openai:result().
update(Client, IDs, Params) ->
    update(Client, IDs, Params, #{}).

-spec update(openai:client(), ids(), update_params(), options()) -> openai:result().
update(Client, #{project_id := ProjectID, alert_rule_id := RuleID} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    request(Client, ProjectID, post, [<<"/">>, #{id => RuleID}], Params, Options, #{
        keys => [expected_version, condition, enabled, filters, name, notifications],
        required => [expected_version],
        schema =>
            <<"openai.types.admin.organization.health.alert_rule_update_params:AlertRuleUpdateParams">>
    });
update(_, _, _, _) ->
    invalid_ids().

-doc "Fetch the first project token page; no prefetch or polling.".
-spec list(openai:client(), binary()) -> openai_page:result().
list(Client, ProjectID) ->
    list(Client, ProjectID, #{}).

-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, ProjectID, Params) ->
    list(Client, ProjectID, Params, #{}).

-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, ProjectID, Params, Options) ->
    request(Client, ProjectID, get, [], Params, Options, #{
        keys => [enabled, limit, page, type],
        query_keys => [enabled, limit, page, type],
        schema =>
            <<"openai.types.admin.organization.health.alert_rule_list_params:AlertRuleListParams">>,
        mode => admin_health_rules_list,
        page_kind => token
    }).

-doc "Delete a project rule using expected_version in the query.".
-spec delete(openai:client(), ids(), delete_params()) -> openai:result().
delete(Client, IDs, Params) ->
    delete(Client, IDs, Params, #{}).

-spec delete(openai:client(), ids(), delete_params(), options()) -> openai:result().
delete(Client, #{project_id := ProjectID, alert_rule_id := RuleID} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    request(Client, ProjectID, delete, [<<"/">>, #{id => RuleID}], Params, Options, #{
        keys => [expected_version],
        required => [expected_version],
        query_keys => [expected_version],
        schema =>
            <<"openai.types.admin.organization.health.alert_rule_delete_params:AlertRuleDeleteParams">>,
        mode => admin_health_rule_deleted
    });
delete(_, _, _, _) ->
    invalid_ids().

request(Client, ProjectID, Method, Suffix, Params, Options, Descriptor) ->
    openai_request:resource_call(
        Client,
        maps:merge(
            #{
                method => Method,
                path => [
                    <<"/organization/projects/">>,
                    #{id => ProjectID},
                    <<"/health/alert_rules">>
                    | Suffix
                ],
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

invalid_ids() ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
