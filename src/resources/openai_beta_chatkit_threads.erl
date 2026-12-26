%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_chatkit_threads).

-moduledoc "Operations on beta.chatkit.threads: delete, list, list_items, retrieve. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([delete/2, delete/3, list/2, list/3, list_items/3, list_items/4, retrieve/2, retrieve/3]).

-export_type([options/0, list_params/0, list_items_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`before`, `limit`, `order`, `user`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    before => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    user => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list items operation, separate from transport settings. Supported keys
include `before`, `limit`, `order`.
""".
-type list_items_params() :: #{
    'after' => binary() | omit | undefined,
    before => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `delete(Client, ThreadId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, ThreadId) ->
    delete(Client, ThreadId, #{}).

-doc """
`DELETE /chatkit/threads/{thread_id}`. Use bearer authentication. In Body mode, close the
handle after use.
""".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, ThreadId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/chatkit/threads/">>, #{id => ThreadId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_chatkit_threads_delete,
            page_kind => none,
            beta => <<"chatkit_beta=v1">>,
            stream => false,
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
`GET /chatkit/threads`. Use bearer authentication. Fetch one page without prefetching
subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/chatkit/threads">>],
            keys => ['after', before, limit, order, user],
            required => [],
            schema => <<"openai.types.beta.chatkit.thread_list_params:ThreadListParams">>,
            required_param_sets => [[]],
            mode => beta_chatkit_threads_list,
            page_kind => conversation_cursor,
            beta => <<"chatkit_beta=v1">>,
            stream => false,
            query_keys => ['after', before, limit, order, user],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `list_items(Client, ThreadId, Params, #{})`.".
-spec list_items(openai:client(), binary(), list_items_params()) -> openai_page:result().
list_items(Client, ThreadId, Params) ->
    list_items(Client, ThreadId, Params, #{}).

-doc """
`GET /chatkit/threads/{thread_id}/items`. Use bearer authentication. Fetch one page without
prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list_items(openai:client(), binary(), list_items_params(), options()) -> openai_page:result().
list_items(Client, ThreadId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/chatkit/threads/">>, #{id => ThreadId}, <<"/items">>],
            keys => ['after', before, limit, order],
            required => [],
            schema =>
                <<"openai.types.beta.chatkit.thread_list_items_params:ThreadListItemsParams">>,
            required_param_sets => [[]],
            mode => beta_chatkit_threads_list_items,
            page_kind => conversation_cursor,
            beta => <<"chatkit_beta=v1">>,
            stream => false,
            query_keys => ['after', before, limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, ThreadId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ThreadId) ->
    retrieve(Client, ThreadId, #{}).

-doc """
`GET /chatkit/threads/{thread_id}`. Use bearer authentication. In Body mode, close the handle
after use.
""".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ThreadId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/chatkit/threads/">>, #{id => ThreadId}],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_chatkit_threads_retrieve,
            page_kind => none,
            beta => <<"chatkit_beta=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).
