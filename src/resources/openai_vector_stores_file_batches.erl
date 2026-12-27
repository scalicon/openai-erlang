%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_vector_stores_file_batches).

-export([poll/2, poll/3, create_and_poll/3, create_and_poll/4, upload_and_poll/3, upload_and_poll/4]).

-export_type([poll_options/0, create_poll_options/0, upload_params/0, bulk_options/0]).

-doc "Polling cadence and timeout settings for a resource workflow.".
-type poll_options() :: openai_vector_store_helpers:poll_options().
-doc "Upload concurrency and polling settings for a file batch.".
-type bulk_options() :: openai_vector_store_helpers:bulk_options().
-doc """
Per-call settings for the create poll operation. Supported keys include `poll_interval_ms`,
`max_wait_ms`, `extra_headers`, `extra_query`.
""".
-type create_poll_options() :: #{
    poll_interval_ms => non_neg_integer(),
    max_wait_ms => non_neg_integer(),
    extra_headers => openai_request:headers(),
    extra_query => openai_request:query(),
    extra_body => map(),
    timeout => openai:request_timeout(),
    total_timeout_ms => openai:duration_ms(),
    max_retries => non_neg_integer(),
    follow_redirects => boolean()
}.
-doc """
Request fields for the upload operation, separate from transport settings. Supported keys
include `files`, `file_ids`, `chunking_strategy`.
""".
-type upload_params() :: #{
    files => [openai_upload:part()],
    file_ids => [binary()],
    chunking_strategy => openai_request:named_value(),
    binary() => openai_request:named_value() | [openai_upload:part()]
}.

-moduledoc "Finite pinned vector_stores.file_batches API over existing Client/Response/Page/Body; no extra transport.".

-export([create/3, create/4, retrieve/2, retrieve/3, cancel/2, cancel/3, list_files/3, list_files/4]).

-export_type([options/0, ids/0, create_params/0, list_files_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().
-doc "Path identifiers supplied before URL escaping.".
-type ids() :: #{vector_store_id := binary(), batch_id := binary()}.

-doc "Equivalent to `poll(Client, IDs, #{})`.".
-spec poll(openai:client(), ids()) -> openai:result().
poll(Client, IDs) ->
    poll(Client, IDs, #{}).

-doc "Poll the in_progress key in the file_counts object; failed counts are returned. Optional max_wait_ms is an explicit Erlang extension, default unbounded.".
-spec poll(openai:client(), ids(), poll_options()) -> openai:result().
poll(Client, #{vector_store_id := VectorStoreID, batch_id := BatchID} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_vector_store_helpers:poll(
        Client, batch, #{vector_store_id => VectorStoreID, batch_id => BatchID}, Options
    );
poll(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `create_and_poll(Client, VectorStoreID, Params, #{})`.".
-spec create_and_poll(openai:client(), binary(), create_params()) -> openai:result().
create_and_poll(Client, VectorStoreID, Params) ->
    create_and_poll(Client, VectorStoreID, Params, #{}).

-doc "Create a scoped file batch then poll; no hidden deadline or automatic server cancellation.".
-spec create_and_poll(openai:client(), binary(), create_params(), create_poll_options()) ->
    openai:result().
create_and_poll(Client, VectorStoreID, Params, Options) ->
    openai_vector_store_helpers:create_and_poll(
        Client, batch, #{ids => VectorStoreID, params => Params}, Options
    ).

-doc "Equivalent to `upload_and_poll(Client, VectorStoreID, Params, #{})`.".
-spec upload_and_poll(openai:client(), binary(), upload_params()) -> openai:result().
upload_and_poll(Client, VectorStoreID, Params) ->
    upload_and_poll(Client, VectorStoreID, Params, #{}).

-doc "Upload concurrently (default5), then create/poll. Ordinary errors finish queued uploads; cancellation stops them. No remote rollback.".
-spec upload_and_poll(openai:client(), binary(), upload_params(), bulk_options()) ->
    openai:result().
upload_and_poll(Client, VectorStoreID, Params, Options) ->
    openai_vector_store_helpers:bulk(Client, VectorStoreID, Params, Options).

%% Required keys across atom/binary spellings: none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `attributes`, `chunking_strategy`, `file_ids`, `files`.
""".
-type create_params() :: #{
    attributes => openai_request:named_value() | null | omit | undefined,
    chunking_strategy => openai_request:named_value() | null | omit | undefined,
    file_ids => openai_request:named_value() | null | omit | undefined,
    files => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: none.
-doc """
Request fields for the list files operation, separate from transport settings. Supported keys
include `before`, `filter`, `limit`, `order`.
""".
-type list_files_params() :: #{
    'after' => binary() | null | omit | undefined,
    before => binary() | null | omit | undefined,
    filter => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    order => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, VectorStoreId, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, VectorStoreId, Params) ->
    create(Client, VectorStoreId, Params, #{}).

-doc "POST /vector_stores/{vector_store_id}/file_batches; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, VectorStoreId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/vector_stores/">>, #{id => VectorStoreId}, <<"/file_batches">>],
            keys => [attributes, chunking_strategy, file_ids, files],
            required => [],
            schema =>
                <<"openai.types.vector_stores.file_batch_create_params:FileBatchCreateParams">>,
            mode => vector_store_file_batch,
            page_kind => none,
            beta => true
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, IDs, #{})`.".
-spec retrieve(openai:client(), ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /vector_stores/{vector_store_id}/file_batches/{batch_id}; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec retrieve(openai:client(), ids(), options()) -> openai:result().
retrieve(Client, #{vector_store_id := VectorStoreId, batch_id := BatchId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/vector_stores/">>,
                #{id => VectorStoreId},
                <<"/file_batches/">>,
                #{id => BatchId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => vector_store_file_batch,
            page_kind => none,
            beta => true
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `cancel(Client, IDs, #{})`.".
-spec cancel(openai:client(), ids()) -> openai:result().
cancel(Client, IDs) ->
    cancel(Client, IDs, #{}).

-doc "POST /vector_stores/{vector_store_id}/file_batches/{batch_id}/cancel; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec cancel(openai:client(), ids(), options()) -> openai:result().
cancel(Client, #{vector_store_id := VectorStoreId, batch_id := BatchId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/vector_stores/">>,
                #{id => VectorStoreId},
                <<"/file_batches/">>,
                #{id => BatchId},
                <<"/cancel">>
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => vector_store_file_batch,
            page_kind => none,
            beta => true
        },
        #{},
        Options
    );
cancel(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `list_files(Client, IDs, Params, #{})`.".
-spec list_files(openai:client(), ids(), list_files_params()) -> openai_page:result().
list_files(Client, IDs, Params) ->
    list_files(Client, IDs, Params, #{}).

-doc "GET /vector_stores/{vector_store_id}/file_batches/{batch_id}/files; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec list_files(openai:client(), ids(), list_files_params(), options()) -> openai_page:result().
list_files(
    Client, #{vector_store_id := VectorStoreId, batch_id := BatchId} = IDs, Params, Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/vector_stores/">>,
                #{id => VectorStoreId},
                <<"/file_batches/">>,
                #{id => BatchId},
                <<"/files">>
            ],
            keys => ['after', before, filter, limit, order],
            required => [],
            schema =>
                <<"openai.types.vector_stores.file_batch_list_files_params:FileBatchListFilesParams">>,
            mode => vector_store_file,
            page_kind => cursor,
            beta => true
        },
        Params,
        Options
    );
list_files(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
