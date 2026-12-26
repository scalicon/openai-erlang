%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_vector_stores).

-moduledoc "Finite pinned vector_stores API over existing Client/Response/Page/Body; no extra transport.".

-export([
    create/2, create/3,
    retrieve/2, retrieve/3,
    update/3, update/4,
    list/2, list/3,
    delete/2, delete/3,
    search/3, search/4
]).

-export_type([options/0, create_params/0, update_params/0, list_params/0, search_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required keys across atom/binary spellings: none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `chunking_strategy`, `description`, `expires_after`, `file_ids`.
""".
-type create_params() :: #{
    chunking_strategy => openai_request:named_value() | null | omit | undefined,
    description => binary() | null | omit | undefined,
    expires_after => openai_request:named_value() | null | omit | undefined,
    file_ids => openai_request:named_value() | null | omit | undefined,
    metadata => openai_request:named_value() | null | omit | undefined,
    name => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `expires_after`, `metadata`, `name`.
""".
-type update_params() :: #{
    expires_after => openai_request:named_value() | null | omit | undefined,
    metadata => openai_request:named_value() | null | omit | undefined,
    name => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`before`, `limit`, `order`.
""".
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    before => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    order => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: query.
-doc """
Request fields for the search operation, separate from transport settings. Supported keys
include `query`, `filters`, `max_num_results`, `ranking_options`.
""".
-type search_params() :: #{
    query => openai_request:named_value() | null | omit | undefined,
    filters => openai_request:named_value() | null | omit | undefined,
    max_num_results => integer() | null | omit | undefined,
    ranking_options => openai_request:named_value() | null | omit | undefined,
    rewrite_query => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /vector_stores; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/vector_stores">>],
            keys => [chunking_strategy, description, expires_after, file_ids, metadata, name],
            required => [],
            schema => <<"openai.types.vector_store_create_params:VectorStoreCreateParams">>,
            mode => vector_store,
            page_kind => none,
            beta => true
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, VectorStoreId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, VectorStoreId) ->
    retrieve(Client, VectorStoreId, #{}).

-doc "GET /vector_stores/{vector_store_id}; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, VectorStoreId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/vector_stores/">>, #{id => VectorStoreId}],
            keys => [],
            required => [],
            schema => raw,
            mode => vector_store,
            page_kind => none,
            beta => true
        },
        #{},
        Options
    ).

-doc "Equivalent to `update(Client, VectorStoreId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, VectorStoreId, Params) ->
    update(Client, VectorStoreId, Params, #{}).

-doc "POST /vector_stores/{vector_store_id}; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, VectorStoreId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/vector_stores/">>, #{id => VectorStoreId}],
            keys => [expires_after, metadata, name],
            required => [],
            schema => <<"openai.types.vector_store_update_params:VectorStoreUpdateParams">>,
            mode => vector_store,
            page_kind => none,
            beta => true
        },
        Params,
        Options
    ).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "GET /vector_stores; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/vector_stores">>],
            keys => ['after', before, limit, order],
            required => [],
            schema => <<"openai.types.vector_store_list_params:VectorStoreListParams">>,
            mode => vector_store,
            page_kind => cursor,
            beta => true
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, VectorStoreId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, VectorStoreId) ->
    delete(Client, VectorStoreId, #{}).

-doc "DELETE /vector_stores/{vector_store_id}; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, VectorStoreId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/vector_stores/">>, #{id => VectorStoreId}],
            keys => [],
            required => [],
            schema => raw,
            mode => vector_store_deleted,
            page_kind => none,
            beta => true
        },
        #{},
        Options
    ).

-doc "Equivalent to `search(Client, VectorStoreId, Params, #{})`.".
-spec search(openai:client(), binary(), search_params()) -> openai_page:result().
search(Client, VectorStoreId, Params) ->
    search(Client, VectorStoreId, Params, #{}).

-doc "POST /vector_stores/{vector_store_id}/search; normal/raw/Body share the Client pipeline. Required Params: query.".
-spec search(openai:client(), binary(), search_params(), options()) -> openai_page:result().
search(Client, VectorStoreId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/vector_stores/">>, #{id => VectorStoreId}, <<"/search">>],
            keys => [query, filters, max_num_results, ranking_options, rewrite_query],
            required => [query],
            schema => <<"openai.types.vector_store_search_params:VectorStoreSearchParams">>,
            mode => vector_store_search_response,
            page_kind => single,
            beta => true
        },
        Params,
        Options
    ).
