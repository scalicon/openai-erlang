%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_spend_limit).

-moduledoc "Finite admin.organization.spend_limit resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([delete/1, delete/2, retrieve/1, retrieve/2, update/2, update/3]).

-export_type([options/0, update_params/0]).

-type options() :: openai_request:resource_options().

%% Wire enum values: ["USD"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["month"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: currency, interval, threshold_amount.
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

-spec delete(openai:client()) -> openai:result().
delete(Client) ->
    delete(Client, #{}).

-doc "DELETE /organization/spend_limit; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec retrieve(openai:client()) -> openai:result().
retrieve(Client) ->
    retrieve(Client, #{}).

-doc "GET /organization/spend_limit; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec update(openai:client(), update_params()) -> openai:result().
update(Client, Params) ->
    update(Client, Params, #{}).

-doc "POST /organization/spend_limit; required Params currency, interval, threshold_amount; admin-only. Normal/raw/Body share existing lifecycle.".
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
