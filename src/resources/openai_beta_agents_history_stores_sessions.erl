%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_history_stores_sessions).

-moduledoc "Explicit token-page traversal of sessions belonging to an Agents history store.".

-export([list/2, list/3, list/4]).

-export_type([params/0, options/0]).

-doc "Resource arguments for beta agents history stores sessions requests before wire encoding.".
-type params() :: openai_beta_agents_memory_stores:list_params().

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc """
Fetch the first session page for a store, without creating or modifying a session. Equivalent
to `list(Client, StoreID, #{})`.
""".
-spec list(openai:client(), binary()) -> openai_page:result().
list(Client, StoreID) ->
    list(Client, StoreID, #{}).

-doc "Equivalent to `list(Client, StoreID, Params, #{})`.".
-spec list(openai:client(), binary(), params()) -> openai_page:result().
list(Client, StoreID, Params) ->
    list(Client, StoreID, Params, #{}).

-doc "Fetch the first page of history stores sessions without prefetching later pages.".
-spec list(openai:client(), binary(), params(), options()) -> openai_page:result().
list(Client, StoreID, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents/history_stores/">>, #{id => StoreID}, <<"/sessions">>],
            keys => [limit, page],
            required => [],
            schema =>
                <<"openai.types.beta.agents.history_stores.session_list_params:SessionListParams">>,
            mode => beta_agents_history_stores_sessions_list,
            page_kind => token,
            beta => <<"agents=v1">>,
            security => #{bearer_auth => true},
            query_keys => [limit, page],
            encoding => json
        },
        Params,
        Options
    ).
