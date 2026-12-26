%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_environments_files).

-moduledoc "Operations on beta.agents.environments.files: create, list, prepare, prepare_directory, upload. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([create/3, create/4, list/3, list/4]).
-export([prepare/2, prepare/3, prepare_directory/2, prepare_directory/3, upload/3, upload/4]).

-export_type([options/0, create_params/0, list_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["file_id"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["inline"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: path, type.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `file_id`, `path`, `type`, `data`.
""".
-type create_params() :: #{
    file_id => binary() | openai_request:named_value() | omit | undefined,
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    data => binary() | openai_request:named_value() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `order`, `page`, `path`.
""".
-type list_params() :: #{
    limit => integer() | null | omit | undefined,
    order => binary() | omit | undefined,
    page => binary() | omit | undefined,
    path => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, EnvironmentId, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, EnvironmentId, Params) ->
    create(Client, EnvironmentId, Params, #{}).

-doc """
`POST /agents/environments/{environment_id}/files`. Use bearer authentication and supply
`path`, `type`. In Body mode, close the handle after use.
""".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, EnvironmentId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/agents/environments/">>, #{id => EnvironmentId}, <<"/files">>],
            keys => [file_id, path, type, data],
            required => [path, type],
            schema =>
                {union, [
                    <<"openai.types.beta.agents.environments.file_create_params:HostedEnvironmentFileParamFileID">>,
                    <<"openai.types.beta.agents.environments.file_create_params:HostedEnvironmentFileParamInline">>
                ]},
            required_param_sets => [[file_id, path, type], [data, path, type]],
            mode => beta_agents_environments_files_create,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `list(Client, EnvironmentId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, EnvironmentId, Params) ->
    list(Client, EnvironmentId, Params, #{}).

-doc """
`GET /agents/environments/{environment_id}/files`. Use bearer authentication. Fetch one page
without prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, EnvironmentId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents/environments/">>, #{id => EnvironmentId}, <<"/files">>],
            keys => [limit, order, page, path],
            required => [],
            schema => <<"openai.types.beta.agents.environments.file_list_params:FileListParams">>,
            required_param_sets => [[]],
            mode => beta_agents_environments_files_list,
            page_kind => token,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [limit, order, page, path],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `prepare(Client, Files, #{})`.".
-spec prepare(openai:client(), openai_agent_files:selection()) ->
    {ok, openai_agent_files:prepared()} | {error, openai:error()}.
prepare(Client, Files) ->
    prepare(Client, Files, #{}).

-doc """
Validate the destination-to-file map before uploading. The caller owns uploaded files,
including those reported on partial failure.
""".
-spec prepare(openai:client(), openai_agent_files:selection(), options()) ->
    {ok, openai_agent_files:prepared()} | {error, openai:error()}.
prepare(Client, Files, Options) ->
    openai_agent_files:prepare(Client, Files, Options).

-doc "Equivalent to `prepare_directory(Client, Selection, #{})`.".
-spec prepare_directory(openai:client(), openai_agent_files:directory_selection()) ->
    {ok, openai_agent_files:prepared()} | {error, openai:error()}.
prepare_directory(Client, Selection) ->
    prepare_directory(Client, Selection, #{}).

-doc """
Select regular files under the root using the include patterns, then upload them under the
destination prefix. Retain the returned file IDs for cleanup.
""".
-spec prepare_directory(openai:client(), openai_agent_files:directory_selection(), options()) ->
    {ok, openai_agent_files:prepared()} | {error, openai:error()}.
prepare_directory(Client, Selection, Options) ->
    openai_agent_files:prepare_directory(Client, Selection, Options).

-doc "Equivalent to `upload(Client, EnvironmentID, Params, #{})`.".
-spec upload(openai:client(), binary(), openai_agent_files:upload_params()) ->
    {ok, #{uploaded_file_id := binary(), file := openai_response:response()}}
    | {error, openai:error()}.
upload(Client, EnvironmentID, Params) ->
    upload(Client, EnvironmentID, Params, #{}).

-doc """
Upload one file and stage it at the requested environment path. Check the uploaded file ID on
partial failure before retrying.
""".
-spec upload(openai:client(), binary(), openai_agent_files:upload_params(), options()) ->
    {ok, #{uploaded_file_id := binary(), file := openai_response:response()}}
    | {error, openai:error()}.
upload(Client, EnvironmentID, Params, Options) ->
    openai_agent_files:upload(Client, EnvironmentID, Params, Options).
