%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_sessions_subagents_turns_items).

-moduledoc "Operations on beta.agents.sessions.subagents.turns.items: list. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([list/3, list/4]).

-export_type([options/0, list_params/0, list_ids/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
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
-doc "Path identifiers supplied before URL escaping for list.".
-type list_ids() :: #{session_id := binary(), subagent_id := binary(), turn_id := binary()}.

-doc "Equivalent to `list(Client, IDs, Params, #{})`.".
-spec list(openai:client(), list_ids(), list_params()) -> openai_page:result().
list(Client, IDs, Params) ->
    list(Client, IDs, Params, #{}).

-doc """
`GET /agents/sessions/{session_id}/subagents/{subagent_id}/turns/{turn_id}/items`. Use bearer
authentication. Fetch one page without prefetching subsequent pages. In Body mode, close the
handle after use.
""".
-spec list(openai:client(), list_ids(), list_params(), options()) -> openai_page:result().
list(
    Client,
    #{session_id := SessionId, subagent_id := SubagentId, turn_id := TurnId} = IDs,
    Params,
    Options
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
                #{id => TurnId},
                <<"/items">>
            ],
            keys => ['after', limit, order],
            required => [],
            schema =>
                <<"openai.types.beta.agents.sessions.subagents.turns.item_list_params:ItemListParams">>,
            required_param_sets => [[]],
            mode => beta_agents_sessions_subagents_turns_items_list,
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
