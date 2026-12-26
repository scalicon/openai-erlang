%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_service_tier_settings).

-moduledoc "Operations on admin.organization.projects.service_tier_settings: retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([retrieve/2, retrieve/3, update/3, update/4]).

-export_type([options/0, update_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["standard", "fast", "scale"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["all"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["flex", "fast", "ultrafast"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `default`, `enabled_tiers`.
""".
-type update_params() :: #{
    default => binary() | omit | undefined,
    enabled_tiers => binary() | [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `retrieve(Client, ProjectId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ProjectId) ->
    retrieve(Client, ProjectId, #{}).

-doc """
`GET /organization/projects/{project_id}/service_tier_settings`. Use an admin key. In Body
mode, close the handle after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ProjectId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/service_tier_settings">>
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_service_tier_settings_retrieve,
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
`POST /organization/projects/{project_id}/service_tier_settings`. Use an admin key. In Body
mode, close the handle after use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/service_tier_settings">>
            ],
            keys => [default, enabled_tiers],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.service_tier_setting_update_params:ServiceTierSettingUpdateParams">>,
            mode => admin_projects_service_tier_settings_update,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
