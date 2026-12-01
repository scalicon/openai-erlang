%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_invites).

-moduledoc "Finite admin.organization.invites resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/2, create/3, delete/2, delete/3, list/2, list/3, retrieve/2, retrieve/3]).

-export_type([options/0, create_params/0, list_params/0]).

-type options() :: openai_request:resource_options().

%% Wire enum values: ["reader", "owner"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: email, role.
-type create_params() :: #{
    email => binary() | omit | undefined,
    role => binary() | omit | undefined,
    projects => [invite_create_params__project()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["member", "owner"]. Erlang specs express JSON strings as binary().
-type invite_create_params__project() :: #{
    id => binary() | omit | undefined,
    role => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /organization/invites; required Params email, role; admin-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/invites">>],
            keys => [email, role, projects],
            required => [email, role],
            schema => <<"openai.types.admin.organization.invite_create_params:InviteCreateParams">>,
            mode => admin_invites_create,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[email, role]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, InviteId) ->
    delete(Client, InviteId, #{}).

-doc "DELETE /organization/invites/{invite_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, InviteId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/organization/invites/">>, #{id => InviteId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_invites_delete,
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

-doc "GET /organization/invites; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/invites">>],
            keys => ['after', limit],
            required => [],
            schema => <<"openai.types.admin.organization.invite_list_params:InviteListParams">>,
            mode => admin_invites_list,
            page_kind => conversation_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit],
            encoding => json
        },
        Params,
        Options
    ).

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, InviteId) ->
    retrieve(Client, InviteId, #{}).

-doc "GET /organization/invites/{invite_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, InviteId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/invites/">>, #{id => InviteId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_invites_retrieve,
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
