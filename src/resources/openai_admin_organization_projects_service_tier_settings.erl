%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_service_tier_settings).

-moduledoc "Finite admin.organization.projects.service_tier_settings resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([retrieve/2, retrieve/3, update/3, update/4]).

-export_type([options/0, update_params/0]).

-type options() :: openai_request:resource_options().

%% Wire enum values: ["standard", "fast", "scale"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["all"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["flex", "fast", "ultrafast"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type update_params() :: #{
    default => binary() | omit | undefined,
    enabled_tiers => binary() | [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ProjectId) ->
    retrieve(Client, ProjectId, #{}).

-doc "GET /organization/projects/{project_id}/service_tier_settings; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, ProjectId, Params) ->
    update(Client, ProjectId, Params, #{}).

-doc "POST /organization/projects/{project_id}/service_tier_settings; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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
