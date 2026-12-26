%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_spend_limit).

-moduledoc "Operations on admin.organization.spend_limit: delete, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([delete/1, delete/2, retrieve/1, retrieve/2, update/2, update/3]).

-export_type([options/0, update_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["USD"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["month"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: currency, interval, threshold_amount.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `currency`, `interval`, `notification_channel`, `threshold_amount`.
""".
-type update_params() :: #{
    currency => binary() | omit | undefined,
    interval => binary() | omit | undefined,
    notification_channel => notification_channel() | null | omit | undefined,
    threshold_amount => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.

-type notification_channel() :: #{
    type => binary() | omit | undefined,
    recipients => [binary()] | omit | undefined,
    subject_prefix => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `delete(Client, #{})`.".
-spec delete(openai:client()) -> openai:result().
delete(Client) ->
    delete(Client, #{}).

-doc """
`DELETE /organization/spend_limit`. Use an admin key. In Body mode, close the handle after use.
""".
-spec delete(openai:client(), options()) -> openai:result().
delete(Client, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/spend_limit">>],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_spend_limit_delete,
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

-doc "Equivalent to `retrieve(Client, #{})`.".
-spec retrieve(openai:client()) -> openai:result().
retrieve(Client) ->
    retrieve(Client, #{}).

-doc """
`GET /organization/spend_limit`. Use an admin key. In Body mode, close the handle after use.
""".
-spec retrieve(openai:client(), options()) -> openai:result().
retrieve(Client, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/spend_limit">>],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_spend_limit_retrieve,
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

-doc "Equivalent to `update(Client, Params, #{})`.".
-spec update(openai:client(), update_params()) -> openai:result().
update(Client, Params) ->
    update(Client, Params, #{}).

-doc """
`POST /organization/spend_limit`. Use an admin key and supply `currency`, `interval`,
`threshold_amount`. In Body mode, close the handle after use.
""".
-spec update(openai:client(), update_params(), options()) -> openai:result().
update(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/spend_limit">>],
            keys => [currency, interval, threshold_amount, notification_channel],
            required => [currency, interval, threshold_amount],
            schema =>
                <<"openai.types.admin.organization.spend_limit_update_params:SpendLimitUpdateParams">>,
            mode => admin_spend_limit_update,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[currency, interval, threshold_amount]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
