%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_skills_content).

-moduledoc "Operations on skills.content: retrieve. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([retrieve/2, retrieve/3]).

-export_type([options/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc "Equivalent to `retrieve(Client, SkillId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, SkillId) ->
    retrieve(Client, SkillId, #{}).

-doc """
`GET /skills/{skill_id}/content`. Use bearer authentication. In Body mode, close the handle
after use.
""".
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
