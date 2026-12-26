%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_service_accounts_api_keys).

-moduledoc "Operations on admin.organization.projects.service_accounts.api_keys: create. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([create/3, create/4]).

-export_type([options/0, create_params/0, create_ids/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-type spend_limit() :: #{
    currency => binary() | omit | undefined,
    interval => binary() | omit | undefined,
    threshold_amount => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.

%% Required across atom/binary spellings: none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `spend_limit`, `expires_in_seconds`, `name`, `scopes`.
""".
-type create_params() :: #{
    spend_limit => spend_limit() | null | omit | undefined,
    expires_in_seconds => integer() | null | omit | undefined,
    name => binary() | omit | undefined,
    scopes => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for create.".
-type create_ids() :: #{project_id := binary(), service_account_id := binary()}.

-doc "Equivalent to `create(Client, IDs, Params, #{})`.".
-spec create(openai:client(), create_ids(), create_params()) -> openai:result().
create(Client, IDs, Params) ->
    create(Client, IDs, Params, #{}).

-doc """
`POST /organization/projects/{project_id}/service_accounts/{service_account_id}/api_keys`. Use
an admin key. In Body mode, close the handle after use.
""".
-spec create(openai:client(), create_ids(), create_params(), options()) -> openai:result().
create(
    Client,
    #{project_id := ProjectId, service_account_id := ServiceAccountId} = IDs,
    Params,
    Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/projects/">>,
                #{id => ProjectId},
                <<"/service_accounts/">>,
                #{id => ServiceAccountId},
                <<"/api_keys">>
            ],
            keys => [expires_in_seconds, name, scopes, spend_limit],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.service_accounts.api_key_create_params:APIKeyCreateParams">>,
            mode => admin_projects_service_accounts_api_keys_create,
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
create(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
