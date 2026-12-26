%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_containers_files_content).

-moduledoc "Operations on containers.files.content: retrieve. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([retrieve/2, retrieve/3]).

-export_type([options/0, retrieve_ids/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{container_id := binary(), file_id := binary()}.

-doc "Equivalent to `retrieve(Client, IDs, #{})`.".
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc """
`GET /containers/{container_id}/files/{file_id}/content`. Use bearer authentication. In Body
mode, close the handle after use.
""".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, #{container_id := ContainerId, file_id := FileId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/containers/">>,
                #{id => ContainerId},
                <<"/files/">>,
                #{id => FileId},
                <<"/content">>
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => media_bytes,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json,
            accept => <<"application/binary">>
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
