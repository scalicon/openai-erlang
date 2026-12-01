%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_skills_versions_content).

-moduledoc "Finite skills.versions.content resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([retrieve/2, retrieve/3]).

-export_type([options/0, retrieve_ids/0]).

-type options() :: openai_request:resource_options().

-type retrieve_ids() :: #{skill_id := binary(), version := binary()}.

-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /skills/{skill_id}/versions/{version}/content; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, #{skill_id := SkillId, version := Version} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/skills/">>, #{id => SkillId}, <<"/versions/">>, #{id => Version}, <<"/content">>
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => media_bytes,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json,
            accept => <<"application/binary">>
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
