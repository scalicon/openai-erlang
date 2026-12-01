%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_skills_versions).

-moduledoc "Finite skills.versions resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/3, create/4, delete/2, delete/3, list/3, list/4, retrieve/2, retrieve/3]).

-export_type([options/0, create_params/0, delete_ids/0, list_params/0, retrieve_ids/0]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-type create_params() :: #{
    default => boolean() | omit | undefined,
    files => openai_upload:part() | [openai_upload:part()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type delete_ids() :: #{skill_id := binary(), version := binary()}.
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type retrieve_ids() :: #{skill_id := binary(), version := binary()}.

-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, SkillId, Params) ->
    create(Client, SkillId, Params, #{}).

-doc "POST /skills/{skill_id}/versions; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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

-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc "DELETE /skills/{skill_id}/versions/{version}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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

-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, SkillId, Params) ->
    list(Client, SkillId, Params, #{}).

-doc "GET /skills/{skill_id}/versions; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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

-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /skills/{skill_id}/versions/{version}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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
