%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_skills_content).

-moduledoc "Finite skills.content resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([retrieve/2, retrieve/3]).

-export_type([options/0]).

-type options() :: openai_request:resource_options().

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, SkillId) ->
    retrieve(Client, SkillId, #{}).

-doc "GET /skills/{skill_id}/content; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, SkillId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/skills/">>, #{id => SkillId}, <<"/content">>],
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
    ).
