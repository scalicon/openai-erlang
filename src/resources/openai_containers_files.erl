%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_containers_files).

-moduledoc "Operations on containers.files: create, delete, list, retrieve. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([create/3, create/4, delete/2, delete/3, list/3, list/4, retrieve/2, retrieve/3]).

-export_type([options/0, create_params/0, delete_ids/0, list_params/0, retrieve_ids/0]).

%% Wire string enum values retain their exact API spelling; specs use binary().
%% ["asc", "desc"]
-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `file`, `file_id`.
""".
-type create_params() :: #{
    file => openai_upload:part() | omit | undefined,
    file_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for delete.".
-type delete_ids() :: #{container_id := binary(), file_id := binary()}.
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
-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{container_id := binary(), file_id := binary()}.

-doc "Equivalent to `create(Client, ContainerId, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, ContainerId, Params) ->
    create(Client, ContainerId, Params, #{}).

-doc """
`POST /containers/{container_id}/files`. Use bearer authentication. In Body mode, close the
handle after use.
""".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, ContainerId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/containers/">>, #{id => ContainerId}, <<"/files">>],
            keys => [file, file_id],
            required => [],
            schema => <<"openai.types.containers.file_create_params:FileCreateParams">>,
            mode => file_create_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => {multipart, [file]}
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, IDs, #{})`.".
-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc """
`DELETE /containers/{container_id}/files/{file_id}`. Use bearer authentication. In Body mode,
close the handle after use.
""".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{container_id := ContainerId, file_id := FileId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/containers/">>, #{id => ContainerId}, <<"/files/">>, #{id => FileId}],
            keys => [],
            required => [],
            schema => raw,
            mode => none,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json,
            accept => <<"*/*">>
        },
        #{},
        Options
    );
delete(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `list(Client, ContainerId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, ContainerId, Params) ->
    list(Client, ContainerId, Params, #{}).

-doc """
`GET /containers/{container_id}/files`. Use bearer authentication. Fetch one page without
prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, ContainerId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/containers/">>, #{id => ContainerId}, <<"/files">>],
            keys => ['after', limit, order],
            required => [],
            schema => <<"openai.types.containers.file_list_params:FileListParams">>,
            mode => file_list_response,
            page_kind => cursor,
            beta => false,
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, IDs, #{})`.".
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc """
`GET /containers/{container_id}/files/{file_id}`. Use bearer authentication. In Body mode,
close the handle after use.
""".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, #{container_id := ContainerId, file_id := FileId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/containers/">>, #{id => ContainerId}, <<"/files/">>, #{id => FileId}],
            keys => [],
            required => [],
            schema => raw,
            mode => file_retrieve_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
