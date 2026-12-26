%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_skills).

-moduledoc "Operations on skills: create, delete, list, retrieve, update. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([
    create/2, create/3,
    delete/2, delete/3,
    list/2, list/3,
    retrieve/2, retrieve/3,
    update/3, update/4
]).

-export_type([options/0, create_params/0, list_params/0, update_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `files`.
""".
-type create_params() :: #{
    files => openai_upload:part() | [openai_upload:part()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `order`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: default_version.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `default_version`.
""".
-type update_params() :: #{
    default_version => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "`POST /skills`. Use bearer authentication. In Body mode, close the handle after use.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/skills">>],
            keys => [files],
            required => [],
            schema => <<"openai.types.skill_create_params:SkillCreateParams">>,
            mode => skill,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => {multipart, [files]}
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, SkillId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, SkillId) ->
    delete(Client, SkillId, #{}).

-doc """
`DELETE /skills/{skill_id}`. Use bearer authentication. In Body mode, close the handle after
use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, SkillId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/skills/">>, #{id => SkillId}],
            keys => [],
            required => [],
            schema => raw,
            mode => deleted_skill,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc """
`GET /skills`. Use bearer authentication. Fetch one page without prefetching subsequent pages.
In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/skills">>],
            keys => ['after', limit, order],
            required => [],
            schema => <<"openai.types.skill_list_params:SkillListParams">>,
            mode => skill,
            page_kind => cursor,
            beta => false,
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, SkillId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, SkillId) ->
    retrieve(Client, SkillId, #{}).

-doc """
`GET /skills/{skill_id}`. Use bearer authentication. In Body mode, close the handle after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, SkillId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/skills/">>, #{id => SkillId}],
            keys => [],
            required => [],
            schema => raw,
            mode => skill,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-doc "Equivalent to `update(Client, SkillId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, SkillId, Params) ->
    update(Client, SkillId, Params, #{}).

-doc """
`POST /skills/{skill_id}`. Use bearer authentication and supply `default_version`. In Body
mode, close the handle after use.
""".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, SkillId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/skills/">>, #{id => SkillId}],
            keys => [default_version],
            required => [default_version],
            schema => <<"openai.types.skill_update_params:SkillUpdateParams">>,
            mode => skill,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
