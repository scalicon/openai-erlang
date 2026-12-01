%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_admin_api_keys).

-moduledoc "Finite admin.organization.admin_api_keys resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/2, create/3, delete/2, delete/3, list/2, list/3, retrieve/2, retrieve/3]).

-export_type([options/0, create_params/0, list_params/0]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: name.
-type create_params() :: #{
    name => binary() | omit | undefined,
    expires_in_seconds => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /organization/admin_api_keys; required Params name; admin-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/admin_api_keys">>],
            keys => [name, expires_in_seconds],
            required => [name],
            schema =>
                <<"openai.types.admin.organization.admin_api_key_create_params:AdminAPIKeyCreateParams">>,
            mode => admin_admin_api_keys_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[name]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, KeyId) ->
    delete(Client, KeyId, #{}).

-doc "DELETE /organization/admin_api_keys/{key_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, KeyId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/admin_api_keys/">>, #{id => KeyId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_admin_api_keys_delete,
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

-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "GET /organization/admin_api_keys; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/admin_api_keys">>],
            keys => ['after', limit, order],
            required => [],
            schema =>
                <<"openai.types.admin.organization.admin_api_key_list_params:AdminAPIKeyListParams">>,
            mode => admin_admin_api_keys_list,
            page_kind => cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, KeyId) ->
    retrieve(Client, KeyId, #{}).

-doc "GET /organization/admin_api_keys/{key_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, KeyId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/admin_api_keys/">>, #{id => KeyId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_admin_api_keys_retrieve,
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
