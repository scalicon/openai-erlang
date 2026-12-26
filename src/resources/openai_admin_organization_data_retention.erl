%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_data_retention).

-moduledoc "Operations on admin.organization.data_retention: retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([retrieve/1, retrieve/2, update/2, update/3]).

-export_type([options/0, update_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["zero_data_retention", "modified_abuse_monitoring", "enhanced_zero_data_retention", "enhanced_modified_abuse_monitoring"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: retention_type.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `retention_type`.
""".
-type update_params() :: #{
    retention_type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `retrieve(Client, #{})`.".
-spec retrieve(openai:client()) -> openai:result().
retrieve(Client) ->
    retrieve(Client, #{}).

-doc """
`GET /organization/data_retention`. Use an admin key. In Body mode, close the handle after use.
""".
-spec retrieve(openai:client(), options()) -> openai:result().
retrieve(Client, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/data_retention">>],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_data_retention_retrieve,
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
`POST /organization/data_retention`. Use an admin key and supply `retention_type`. In Body
mode, close the handle after use.
""".
-spec update(openai:client(), update_params(), options()) -> openai:result().
update(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/data_retention">>],
            keys => [retention_type],
            required => [retention_type],
            schema =>
                <<"openai.types.admin.organization.data_retention_update_params:DataRetentionUpdateParams">>,
            mode => admin_data_retention_update,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[retention_type]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
