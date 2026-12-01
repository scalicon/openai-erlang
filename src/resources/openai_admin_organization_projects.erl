%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects).

-moduledoc "Finite admin.organization.projects resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([
    archive/2, archive/3,
    create/2, create/3,
    list/2, list/3,
    retrieve/2, retrieve/3,
    update/3, update/4
]).

-export_type([options/0, create_params/0, list_params/0, update_params/0]).

-type options() :: openai_request:resource_options().

%% Wire enum values: ["GLOBAL", "US_STORAGE_PROCESSING", "EU_STORAGE_PROCESSING", "JP_STORAGE", "JP_STORAGE_PROCESSING", "KR_STORAGE", "CA_STORAGE", "SG_STORAGE", "IN_STORAGE", "IN_STORAGE_PROCESSING", "AU_STORAGE", "AU_STORAGE_PROCESSING", "GB_STORAGE", "AE_STORAGE", "AE_STORAGE_PROCESSING"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: name.
-type create_params() :: #{
    name => binary() | omit | undefined,
    external_key_id => binary() | null | omit | undefined,
    geography => binary() | null | omit | undefined,
    residency => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    include_archived => boolean() | omit | undefined,
    limit => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-type update_params() :: #{
    external_key_id => binary() | null | omit | undefined,
    geography => binary() | null | omit | undefined,
    name => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec archive(openai:client(), binary()) -> openai:result().
archive(Client, ProjectId) ->
    archive(Client, ProjectId, #{}).

-doc "POST /organization/projects/{project_id}/archive; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec archive(openai:client(), binary(), options()) -> openai:result().
archive(Client, ProjectId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/archive">>],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_archive,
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

-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /organization/projects; required Params name; admin-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/projects">>],
            keys => [name, external_key_id, geography, residency],
            required => [name],
            schema =>
                <<"openai.types.admin.organization.project_create_params:ProjectCreateParams">>,
            mode => admin_projects_create,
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

-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "GET /organization/projects; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/projects">>],
            keys => ['after', include_archived, limit],
            required => [],
            schema => <<"openai.types.admin.organization.project_list_params:ProjectListParams">>,
            mode => admin_projects_list,
            page_kind => conversation_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', include_archived, limit],
            encoding => json
        },
        Params,
        Options
    ).

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ProjectId) ->
    retrieve(Client, ProjectId, #{}).

-doc "GET /organization/projects/{project_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ProjectId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/projects/">>, #{id => ProjectId}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_projects_retrieve,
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

-doc "POST /organization/projects/{project_id}; required Params none; admin-only. Normal/raw/Body share existing lifecycle.".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/organization/projects/">>, #{id => ProjectId}],
            keys => [external_key_id, geography, name],
            required => [],
            schema =>
                <<"openai.types.admin.organization.project_update_params:ProjectUpdateParams">>,
            mode => admin_projects_update,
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
