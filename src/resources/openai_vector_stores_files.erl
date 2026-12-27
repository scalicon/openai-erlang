%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_vector_stores_files).

-moduledoc "Finite pinned vector_stores.files API over existing Client/Response/Page/Body; no extra transport.".

-export([
    create/3, create/4,
    retrieve/2, retrieve/3,
    update/3, update/4,
    list/3, list/4,
    delete/2, delete/3,
    content/2, content/3
]).

-export_type([options/0, ids/0, create_params/0, update_params/0, list_params/0]).

-export([
    poll/2, poll/3,
    create_and_poll/3, create_and_poll/4,
    upload/3, upload/4,
    upload_and_poll/3, upload_and_poll/4
]).

-export_type([
    poll_options/0,
    create_poll_options/0,
    create_poll_params/0,
    upload_params/0,
    upload_poll_params/0,
    upload_options/0
]).

-doc "Per-call settings for the upload operation.".
-type upload_options() :: #{}.
-doc """
Request fields for the create poll operation, separate from transport settings. Supported keys
include `attributes`, `chunking_strategy`.
""".
-type create_poll_params() :: #{
    attributes => #{binary() => binary() | number() | boolean()} | null,
    chunking_strategy => openai_request:named_value(),
    binary() => openai_request:named_value()
}.
-doc "Polling cadence and timeout settings for a resource workflow.".
-type poll_options() :: openai_vector_store_helpers:poll_options().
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
include `file`, `chunking_strategy`.
""".
-type upload_params() :: #{
    file => openai_upload:part(),
    chunking_strategy => openai_request:named_value(),
    binary() => openai_request:named_value() | openai_upload:part()
}.
-doc """
Request fields for the upload poll operation, separate from transport settings. Supported keys
include `file`, `attributes`, `chunking_strategy`.
""".
-type upload_poll_params() :: #{
    file => openai_upload:part(),
    attributes => #{binary() => binary() | number() | boolean()} | null,
    chunking_strategy => openai_request:named_value(),
    binary() => openai_request:named_value() | openai_upload:part()
}.
-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().
-doc "Path identifiers supplied before URL escaping.".
-type ids() :: #{vector_store_id := binary(), file_id := binary()}.

-doc "Equivalent to `poll(Client, IDs, #{})`.".
-spec poll(openai:client(), ids()) -> openai:result().
poll(Client, IDs) ->
    poll(Client, IDs, #{}).

-doc "Poll using milliseconds; max_wait_ms default unbounded, zero performs no GET. Failed/cancelled objects are results.".
-spec poll(openai:client(), ids(), poll_options()) -> openai:result().
poll(Client, #{vector_store_id := VectorStoreID, file_id := FileID} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_vector_store_helpers:poll(
        Client, file, #{vector_store_id => VectorStoreID, file_id => FileID}, Options
    );
poll(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `create_and_poll(Client, IDs, Params, #{})`.".
-spec create_and_poll(openai:client(), ids(), create_poll_params()) -> openai:result().
create_and_poll(Client, IDs, Params) ->
    create_and_poll(Client, IDs, Params, #{}).

-doc "Attach existing file then poll. Poll clock begins after attachment; HTTP overrides apply to create only.".
-spec create_and_poll(openai:client(), ids(), create_poll_params(), create_poll_options()) ->
    openai:result().
create_and_poll(
    Client, #{vector_store_id := VectorStoreID, file_id := FileID} = IDs, Params, Options
) when
    map_size(IDs) =:= 2,
    is_binary(VectorStoreID),
    byte_size(VectorStoreID) > 0,
    is_binary(FileID),
    byte_size(FileID) > 0
->
    case openai_request:validate_resource_ids([VectorStoreID, FileID]) of
        ok ->
            openai_vector_store_helpers:create_and_poll(
                Client,
                file,
                #{ids => #{vector_store_id => VectorStoreID, file_id => FileID}, params => Params},
                Options
            );
        Error ->
            Error
    end;
create_and_poll(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `upload(Client, VectorStoreID, Params, #{})`.".
-spec upload(openai:client(), binary(), upload_params()) -> openai:result().
upload(Client, VectorStoreID, Params) ->
    upload(Client, VectorStoreID, Params, #{}).

-doc "Upload with purpose assistants and attach. Caller owns the remote File; no automatic remote rollback.".
-spec upload(openai:client(), binary(), upload_params(), upload_options()) -> openai:result().
upload(Client, VectorStoreID, Params, Options) when is_map(Options) ->
    openai_vector_store_helpers:upload(Client, VectorStoreID, Params, #{
        options => Options, poll => false
    });
upload(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid upload options">>}}.

-doc "Equivalent to `upload_and_poll(Client, VectorStoreID, Params, #{})`.".
-spec upload_and_poll(openai:client(), binary(), upload_poll_params()) -> openai:result().
upload_and_poll(Client, VectorStoreID, Params) ->
    upload_and_poll(Client, VectorStoreID, Params, #{}).

-doc "Upload, attach and poll; max_wait_ms starts after upload/attach. Errors retain known File IDs in upload_summary.".
-spec upload_and_poll(openai:client(), binary(), upload_poll_params(), poll_options()) ->
    openai:result().
upload_and_poll(Client, VectorStoreID, Params, Options) when is_map(Options) ->
    openai_vector_store_helpers:upload(Client, VectorStoreID, Params, #{
        options => Options, poll => true
    });
upload_and_poll(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid upload options">>}}.

%% Required keys across atom/binary spellings: file_id.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `file_id`, `attributes`, `chunking_strategy`.
""".
-type create_params() :: #{
    file_id => binary() | null | omit | undefined,
    attributes => openai_request:named_value() | null | omit | undefined,
    chunking_strategy => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: attributes.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `attributes`.
""".
-type update_params() :: #{
    attributes => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`before`, `filter`, `limit`, `order`.
""".
-type list_params() :: #{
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

-doc "POST /vector_stores/{vector_store_id}/files; normal/raw/Body share the Client pipeline. Required Params: file_id.".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, VectorStoreId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/vector_stores/">>, #{id => VectorStoreId}, <<"/files">>],
            keys => [file_id, attributes, chunking_strategy],
            required => [file_id],
            schema => <<"openai.types.vector_stores.file_create_params:FileCreateParams">>,
            mode => vector_store_file,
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

-doc "GET /vector_stores/{vector_store_id}/files/{file_id}; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec retrieve(openai:client(), ids(), options()) -> openai:result().
retrieve(Client, #{vector_store_id := VectorStoreId, file_id := FileId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/vector_stores/">>, #{id => VectorStoreId}, <<"/files/">>, #{id => FileId}],
            keys => [],
            required => [],
            schema => raw,
            mode => vector_store_file,
            page_kind => none,
            beta => true
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `update(Client, IDs, Params, #{})`.".
-spec update(openai:client(), ids(), update_params()) -> openai:result().
update(Client, IDs, Params) ->
    update(Client, IDs, Params, #{}).

-doc "POST /vector_stores/{vector_store_id}/files/{file_id}; normal/raw/Body share the Client pipeline. Required Params: attributes.".
-spec update(openai:client(), ids(), update_params(), options()) -> openai:result().
update(Client, #{vector_store_id := VectorStoreId, file_id := FileId} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/vector_stores/">>, #{id => VectorStoreId}, <<"/files/">>, #{id => FileId}],
            keys => [attributes],
            required => [attributes],
            schema => <<"openai.types.vector_stores.file_update_params:FileUpdateParams">>,
            mode => vector_store_file,
            page_kind => none,
            beta => true
        },
        Params,
        Options
    );
update(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `list(Client, VectorStoreId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, VectorStoreId, Params) ->
    list(Client, VectorStoreId, Params, #{}).

-doc "GET /vector_stores/{vector_store_id}/files; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, VectorStoreId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/vector_stores/">>, #{id => VectorStoreId}, <<"/files">>],
            keys => ['after', before, filter, limit, order],
            required => [],
            schema => <<"openai.types.vector_stores.file_list_params:FileListParams">>,
            mode => vector_store_file,
            page_kind => cursor,
            beta => true
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, IDs, #{})`.".
-spec delete(openai:client(), ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc "DELETE /vector_stores/{vector_store_id}/files/{file_id}; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec delete(openai:client(), ids(), options()) -> openai:result().
delete(Client, #{vector_store_id := VectorStoreId, file_id := FileId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/vector_stores/">>, #{id => VectorStoreId}, <<"/files/">>, #{id => FileId}],
            keys => [],
            required => [],
            schema => raw,
            mode => vector_store_file_deleted,
            page_kind => none,
            beta => true
        },
        #{},
        Options
    );
delete(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `content(Client, IDs, #{})`.".
-spec content(openai:client(), ids()) -> openai_page:result().
content(Client, IDs) ->
    content(Client, IDs, #{}).

-doc "GET /vector_stores/{vector_store_id}/files/{file_id}/content; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec content(openai:client(), ids(), options()) -> openai_page:result().
content(Client, #{vector_store_id := VectorStoreId, file_id := FileId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/vector_stores/">>,
                #{id => VectorStoreId},
                <<"/files/">>,
                #{id => FileId},
                <<"/content">>
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => file_content_response,
            page_kind => single,
            beta => true
        },
        #{},
        Options
    );
content(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
