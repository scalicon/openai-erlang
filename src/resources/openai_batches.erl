%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_batches).

-moduledoc "Finite pinned batches API over existing Client/Response/Page/Body; no extra transport.".

-export([create/2, create/3, retrieve/2, retrieve/3, list/2, list/3, cancel/2, cancel/3]).

-export_type([options/0, create_params/0, list_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required keys across atom/binary spellings: completion_window, endpoint, input_file_id.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `completion_window`, `endpoint`, `input_file_id`, `metadata`.
""".
-type create_params() :: #{
    completion_window => binary() | null | omit | undefined,
    endpoint => binary() | null | omit | undefined,
    input_file_id => binary() | null | omit | undefined,
    metadata => openai_request:named_value() | null | omit | undefined,
    output_expires_after => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`.
""".
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /batches; normal/raw/Body share the Client pipeline. Required Params: completion_window, endpoint, input_file_id.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/batches">>],
            keys => [completion_window, endpoint, input_file_id, metadata, output_expires_after],
            required => [completion_window, endpoint, input_file_id],
            schema => <<"openai.types.batch_create_params:BatchCreateParams">>,
            mode => batch,
            page_kind => none,
            beta => false
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, BatchId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, BatchId) ->
    retrieve(Client, BatchId, #{}).

-doc "GET /batches/{batch_id}; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, BatchId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/batches/">>, #{id => BatchId}],
            keys => [],
            required => [],
            schema => raw,
            mode => batch,
            page_kind => none,
            beta => false
        },
        #{},
        Options
    ).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "GET /batches; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/batches">>],
            keys => ['after', limit],
            required => [],
            schema => <<"openai.types.batch_list_params:BatchListParams">>,
            mode => batch,
            page_kind => cursor,
            beta => false
        },
        Params,
        Options
    ).

-doc "Equivalent to `cancel(Client, BatchId, #{})`.".
-spec cancel(openai:client(), binary()) -> openai:result().
cancel(Client, BatchId) ->
    cancel(Client, BatchId, #{}).

-doc "POST /batches/{batch_id}/cancel; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec cancel(openai:client(), binary(), options()) -> openai:result().
cancel(Client, BatchId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/batches/">>, #{id => BatchId}, <<"/cancel">>],
            keys => [],
            required => [],
            schema => raw,
            mode => batch,
            page_kind => none,
            beta => false
        },
        #{},
        Options
    ).
