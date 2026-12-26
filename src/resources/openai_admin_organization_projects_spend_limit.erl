%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_spend_limit).

-moduledoc "Operations on admin.organization.projects.spend_limit: delete, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([delete/2, delete/3, retrieve/2, retrieve/3, update/3, update/4]).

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

-doc "Equivalent to `delete(Client, ProjectId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, ProjectId) ->
    delete(Client, ProjectId, #{}).

-doc """
`DELETE /organization/projects/{project_id}/spend_limit`. Use an admin key. In Body mode, close
the handle after use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, ProjectId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/spend_limit">>],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_spend_limit_delete,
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

-doc "Equivalent to `retrieve(Client, ProjectId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ProjectId) ->
    retrieve(Client, ProjectId, #{}).

-doc """
`GET /organization/projects/{project_id}/spend_limit`. Use an admin key. In Body mode, close
the handle after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ProjectId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/spend_limit">>],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_spend_limit_retrieve,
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

-doc "Equivalent to `update(Client, ProjectId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, ProjectId, Params) ->
    update(Client, ProjectId, Params, #{}).

-doc """
`POST /organization/projects/{project_id}/spend_limit`. Use an admin key and supply `currency`,
`interval`, `threshold_amount`. In Body mode, close the handle after use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/spend_limit">>],
            keys => [currency, interval, threshold_amount, notification_channel],
            required => [currency, interval, threshold_amount],
            schema =>
                <<"openai.types.admin.organization.projects.spend_limit_update_params:SpendLimitUpdateParams">>,
            mode => admin_projects_spend_limit_update,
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
