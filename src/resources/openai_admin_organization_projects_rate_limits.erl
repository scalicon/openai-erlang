%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_rate_limits).

-moduledoc "Operations on admin.organization.projects.rate_limits: list_rate_limits, update_rate_limit. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([list_rate_limits/3, list_rate_limits/4, update_rate_limit/3, update_rate_limit/4]).

-export_type([
    options/0, list_rate_limits_params/0, update_rate_limit_params/0, update_rate_limit_ids/0
]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-doc """
Request fields for the list rate limits operation, separate from transport settings. Supported
keys include `before`, `limit`.
""".
-type list_rate_limits_params() :: #{
    'after' => binary() | omit | undefined,
    before => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update rate limit operation, separate from transport settings. Supported
keys include `batch_1_day_max_input_tokens`, `max_audio_megabytes_per_1_minute`,
`max_images_per_1_minute`, `max_requests_per_1_day`.
""".
-type update_rate_limit_params() :: #{
    batch_1_day_max_input_tokens => integer() | omit | undefined,
    max_audio_megabytes_per_1_minute => integer() | omit | undefined,
    max_images_per_1_minute => integer() | omit | undefined,
    max_requests_per_1_day => integer() | omit | undefined,
    max_requests_per_1_minute => integer() | omit | undefined,
    max_tokens_per_1_minute => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for update rate limit.".
-type update_rate_limit_ids() :: #{project_id := binary(), rate_limit_id := binary()}.

-doc "Equivalent to `list_rate_limits(Client, ProjectId, Params, #{})`.".
-spec list_rate_limits(openai:client(), binary(), list_rate_limits_params()) ->
    openai_page:result().
list_rate_limits(Client, ProjectId, Params) ->
    list_rate_limits(Client, ProjectId, Params, #{}).

-doc """
`GET /organization/projects/{project_id}/rate_limits`. Use an admin key. In Body mode, close
the handle after use.
""".
-spec list_rate_limits(openai:client(), binary(), list_rate_limits_params(), options()) ->
    openai_page:result().
list_rate_limits(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/rate_limits">>],
            keys => ['after', before, limit],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.rate_limit_list_rate_limits_params:RateLimitListRateLimitsParams">>,
            mode => admin_projects_rate_limits_list_rate_limits,
            page_kind => conversation_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', before, limit],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `update_rate_limit(Client, IDs, Params, #{})`.".
-spec update_rate_limit(openai:client(), update_rate_limit_ids(), update_rate_limit_params()) ->
    openai:result().
update_rate_limit(Client, IDs, Params) ->
    update_rate_limit(Client, IDs, Params, #{}).

-doc """
`POST /organization/projects/{project_id}/rate_limits/{rate_limit_id}`. Use an admin key. In
Body mode, close the handle after use.
""".
-spec update_rate_limit(
    openai:client(), update_rate_limit_ids(), update_rate_limit_params(), options()
) -> openai:result().
update_rate_limit(
    Client, #{project_id := ProjectId, rate_limit_id := RateLimitId} = IDs, Params, Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/projects/">>,
                #{id => ProjectId},
                <<"/rate_limits/">>,
                #{id => RateLimitId}
            ],
            keys => [
                batch_1_day_max_input_tokens,
                max_audio_megabytes_per_1_minute,
                max_images_per_1_minute,
                max_requests_per_1_day,
                max_requests_per_1_minute,
                max_tokens_per_1_minute
            ],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.rate_limit_update_rate_limit_params:RateLimitUpdateRateLimitParams">>,
            mode => admin_projects_rate_limits_update_rate_limit,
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
update_rate_limit(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
