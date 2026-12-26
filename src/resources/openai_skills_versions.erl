%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_skills_versions).

-moduledoc "Operations on skills.versions: create, delete, list, retrieve. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([create/3, create/4, delete/2, delete/3, list/3, list/4, retrieve/2, retrieve/3]).

-export_type([options/0, create_params/0, delete_ids/0, list_params/0, retrieve_ids/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `default`, `files`.
""".
-type create_params() :: #{
    default => boolean() | omit | undefined,
    files => openai_upload:part() | [openai_upload:part()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for delete.".
-type delete_ids() :: #{skill_id := binary(), version := binary()}.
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
-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{skill_id := binary(), version := binary()}.

-doc "Equivalent to `create(Client, SkillId, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, SkillId, Params) ->
    create(Client, SkillId, Params, #{}).

-doc """
`POST /skills/{skill_id}/versions`. Use bearer authentication. In Body mode, close the handle
after use.
""".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, SkillId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/skills/">>, #{id => SkillId}, <<"/versions">>],
            keys => [default, files],
            required => [],
            schema => <<"openai.types.skills.version_create_params:VersionCreateParams">>,
            mode => skill_version,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => {multipart, [files]}
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, IDs, #{})`.".
-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc """
`DELETE /skills/{skill_id}/versions/{version}`. Use bearer authentication. In Body mode, close
the handle after use.
""".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{skill_id := SkillId, version := Version} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/skills/">>, #{id => SkillId}, <<"/versions/">>, #{id => Version}],
            keys => [],
            required => [],
            schema => raw,
            mode => deleted_skill_version,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
delete(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `list(Client, SkillId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, SkillId, Params) ->
    list(Client, SkillId, Params, #{}).

-doc """
`GET /skills/{skill_id}/versions`. Use bearer authentication. Fetch one page without
prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, SkillId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/skills/">>, #{id => SkillId}, <<"/versions">>],
            keys => ['after', limit, order],
            required => [],
            schema => <<"openai.types.skills.version_list_params:VersionListParams">>,
            mode => skill_version,
            page_kind => cursor,
            beta => false,
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, IDs, #{})`.".
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc """
`GET /skills/{skill_id}/versions/{version}`. Use bearer authentication. In Body mode, close the
handle after use.
""".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, #{skill_id := SkillId, version := Version} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/skills/">>, #{id => SkillId}, <<"/versions/">>, #{id => Version}],
            keys => [],
            required => [],
            schema => raw,
            mode => skill_version,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
