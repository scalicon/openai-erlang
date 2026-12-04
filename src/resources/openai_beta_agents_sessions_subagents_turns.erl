%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_sessions_subagents_turns).

-moduledoc "Finite beta.agents.sessions.subagents.turns resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([list/3, list/4, retrieve/2, retrieve/3]).

-export_type([options/0, list_params/0, list_ids/0, retrieve_ids/0]).

-type options() :: openai_request:resource_options().

%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type list_ids() :: #{session_id := binary(), subagent_id := binary()}.
-type retrieve_ids() :: #{session_id := binary(), subagent_id := binary(), turn_id := binary()}.

-spec list(openai:client(), list_ids(), list_params()) -> openai_page:result().
list(Client, IDs, Params) ->
    list(Client, IDs, Params, #{}).

-doc "GET /agents/sessions/{session_id}/subagents/{subagent_id}/turns; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), list_ids(), list_params(), options()) -> openai_page:result().
list(Client, #{session_id := SessionId, subagent_id := SubagentId} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/agents/sessions/">>,
                #{id => SessionId},
                <<"/subagents/">>,
                #{id => SubagentId},
                <<"/turns">>
            ],
            keys => ['after', limit, order],
            required => [],
            schema =>
                <<"openai.types.beta.agents.sessions.subagents.turn_list_params:TurnListParams">>,
            required_param_sets => [[]],
            mode => beta_agents_sessions_subagents_turns_list,
            page_kind => cursor,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    );
list(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /agents/sessions/{session_id}/subagents/{subagent_id}/turns/{turn_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(
    Client, #{session_id := SessionId, subagent_id := SubagentId, turn_id := TurnId} = IDs, Options
) when map_size(IDs) =:= 3 ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/agents/sessions/">>,
                #{id => SessionId},
                <<"/subagents/">>,
                #{id => SubagentId},
                <<"/turns/">>,
                #{id => TurnId}
            ],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_sessions_subagents_turns_retrieve,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
