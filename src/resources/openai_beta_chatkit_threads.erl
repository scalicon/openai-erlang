%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_chatkit_threads).

-moduledoc "Finite beta.chatkit.threads resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([delete/2, delete/3, list/2, list/3, list_items/3, list_items/4, retrieve/2, retrieve/3]).

-export_type([options/0, list_params/0, list_items_params/0]).

-type options() :: openai_request:resource_options().

%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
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
-type list_items_params() :: #{
    'after' => binary() | omit | undefined,
    before => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, ThreadId) ->
    delete(Client, ThreadId, #{}).

-doc "DELETE /chatkit/threads/{thread_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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

-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "GET /chatkit/threads; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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

-spec list_items(openai:client(), binary(), list_items_params()) -> openai_page:result().
list_items(Client, ThreadId, Params) ->
    list_items(Client, ThreadId, Params, #{}).

-doc "GET /chatkit/threads/{thread_id}/items; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ThreadId) ->
    retrieve(Client, ThreadId, #{}).

-doc "GET /chatkit/threads/{thread_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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
