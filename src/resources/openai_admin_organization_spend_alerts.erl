%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_spend_alerts).

-moduledoc "Operations on admin.organization.spend_alerts: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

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

%% Wire enum values: ["USD"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["month"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: currency, interval, notification_channel, threshold_amount.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `currency`, `interval`, `notification_channel`, `threshold_amount`.
""".
-type create_params() :: #{
    currency => binary() | omit | undefined,
    interval => binary() | omit | undefined,
    notification_channel => spend_alert_create_params__notification_channel() | omit | undefined,
    threshold_amount => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`before`, `limit`, `order`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    before => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["USD"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["month"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: currency, interval, notification_channel, threshold_amount.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `currency`, `interval`, `notification_channel`, `threshold_amount`.
""".
-type update_params() :: #{
    currency => binary() | omit | undefined,
    interval => binary() | omit | undefined,
    notification_channel => spend_alert_update_params__notification_channel() | omit | undefined,
    threshold_amount => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["email"]. Erlang specs express JSON strings as binary().
-type spend_alert_create_params__notification_channel() :: #{
    recipients => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    subject_prefix => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["email"]. Erlang specs express JSON strings as binary().
-type spend_alert_update_params__notification_channel() :: #{
    recipients => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    subject_prefix => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /organization/spend_alerts`. Use an admin key and supply `currency`, `interval`,
`notification_channel`, `threshold_amount`. In Body mode, close the handle after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/spend_alerts">>],
            keys => [currency, interval, notification_channel, threshold_amount],
            required => [currency, interval, notification_channel, threshold_amount],
            schema =>
                <<"openai.types.admin.organization.spend_alert_create_params:SpendAlertCreateParams">>,
            mode => admin_spend_alerts_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[currency, interval, notification_channel, threshold_amount]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, AlertId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, AlertId) ->
    delete(Client, AlertId, #{}).

-doc """
`DELETE /organization/spend_alerts/{alert_id}`. Use an admin key. In Body mode, close the
handle after use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, AlertId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/spend_alerts/">>, #{id => AlertId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_spend_alerts_delete,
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
`GET /organization/spend_alerts`. Use an admin key. Fetch one page without prefetching
subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/spend_alerts">>],
            keys => ['after', before, limit, order],
            required => [],
            schema =>
                <<"openai.types.admin.organization.spend_alert_list_params:SpendAlertListParams">>,
            mode => admin_spend_alerts_list,
            page_kind => conversation_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', before, limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, AlertId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, AlertId) ->
    retrieve(Client, AlertId, #{}).

-doc """
`GET /organization/spend_alerts/{alert_id}`. Use an admin key. In Body mode, close the handle
after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, AlertId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/spend_alerts/">>, #{id => AlertId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_spend_alerts_retrieve,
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

-doc "Equivalent to `update(Client, AlertId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, AlertId, Params) ->
    update(Client, AlertId, Params, #{}).

-doc """
`POST /organization/spend_alerts/{alert_id}`. Use an admin key and supply `currency`,
`interval`, `notification_channel`, `threshold_amount`. In Body mode, close the handle after
use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, AlertId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/spend_alerts/">>, #{id => AlertId}],
            keys => [currency, interval, notification_channel, threshold_amount],
            required => [currency, interval, notification_channel, threshold_amount],
            schema =>
                <<"openai.types.admin.organization.spend_alert_update_params:SpendAlertUpdateParams">>,
            mode => admin_spend_alerts_update,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[currency, interval, notification_channel, threshold_amount]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
