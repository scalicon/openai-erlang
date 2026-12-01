%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_data_retention).

-moduledoc "Finite admin.organization.data_retention resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([retrieve/1, retrieve/2, update/2, update/3]).

-export_type([options/0, update_params/0]).

-type options() :: openai_request:resource_options().

%% Wire enum values: ["zero_data_retention", "modified_abuse_monitoring", "enhanced_zero_data_retention", "enhanced_modified_abuse_monitoring"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: retention_type.
-type update_params() :: #{
    retention_type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec retrieve(openai:client()) -> openai:result().
retrieve(Client) ->
    retrieve(Client, #{}).

-doc "GET /organization/data_retention; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec update(openai:client(), update_params()) -> openai:result().
update(Client, Params) ->
    update(Client, Params, #{}).

-doc "POST /organization/data_retention; required Params retention_type; admin-only. Normal/raw/Body share existing lifecycle.".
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
