%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_containers_files).

-moduledoc "Finite containers.files resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/3, create/4, delete/2, delete/3, list/3, list/4, retrieve/2, retrieve/3]).

-export_type([options/0, create_params/0, delete_ids/0, list_params/0, retrieve_ids/0]).

%% Wire string enum values retain their exact API spelling; specs use binary().
%% ["asc", "desc"]
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-type create_params() :: #{
    file => openai_upload:part() | omit | undefined,
    file_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type delete_ids() :: #{container_id := binary(), file_id := binary()}.
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type retrieve_ids() :: #{container_id := binary(), file_id := binary()}.

-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, ContainerId, Params) ->
    create(Client, ContainerId, Params, #{}).

-doc "POST /containers/{container_id}/files; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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

-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc "DELETE /containers/{container_id}/files/{file_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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

-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, ContainerId, Params) ->
    list(Client, ContainerId, Params, #{}).

-doc "GET /containers/{container_id}/files; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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

-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /containers/{container_id}/files/{file_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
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
