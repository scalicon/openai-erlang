%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_sessions_artifacts).

-moduledoc "Operations on beta.agents.sessions.artifacts: content, delete, list, retrieve, for_result. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([content/2, content/3, delete/2, delete/3, list/3, list/4, retrieve/2, retrieve/3]).
-export([for_result/2, for_result/3]).

-export_type([options/0, content_ids/0, delete_ids/0, list_params/0, retrieve_ids/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc "Path identifiers supplied before URL escaping for content.".
-type content_ids() :: #{session_id := binary(), artifact_id := binary()}.
-doc "Path identifiers supplied before URL escaping for delete.".
-type delete_ids() :: #{session_id := binary(), artifact_id := binary()}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`environment_id`, `limit`, `order`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    environment_id => binary() | null | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{session_id := binary(), artifact_id := binary()}.

-doc "Equivalent to `content(Client, IDs, #{})`.".
-spec content(openai:client(), content_ids()) -> openai:result().
content(Client, IDs) ->
    content(Client, IDs, #{}).

-doc """
`GET /agents/sessions/{session_id}/artifacts/{artifact_id}/content`. Use bearer authentication.
In Body mode, close the handle after use.
""".
-spec content(openai:client(), content_ids(), options()) -> openai:result().
content(Client, #{session_id := SessionId, artifact_id := ArtifactId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/agents/sessions/">>,
                #{id => SessionId},
                <<"/artifacts/">>,
                #{id => ArtifactId},
                <<"/content">>
            ],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => media_bytes,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json,
            accept => <<"application/octet-stream">>
        },
        #{},
        Options
    );
content(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `delete(Client, IDs, #{})`.".
-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc """
`DELETE /agents/sessions/{session_id}/artifacts/{artifact_id}`. Use bearer authentication. In
Body mode, close the handle after use.
""".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{session_id := SessionId, artifact_id := ArtifactId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [
                <<"/agents/sessions/">>, #{id => SessionId}, <<"/artifacts/">>, #{id => ArtifactId}
            ],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_sessions_artifacts_delete,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
delete(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `list(Client, SessionId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, SessionId, Params) ->
    list(Client, SessionId, Params, #{}).

-doc """
`GET /agents/sessions/{session_id}/artifacts`. Use bearer authentication. Fetch one page
without prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, SessionId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents/sessions/">>, #{id => SessionId}, <<"/artifacts">>],
            keys => ['after', environment_id, limit, order],
            required => [],
            schema =>
                <<"openai.types.beta.agents.sessions.artifact_list_params:ArtifactListParams">>,
            required_param_sets => [[]],
            mode => beta_agents_sessions_artifacts_list,
            page_kind => cursor,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => ['after', environment_id, limit, order],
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
`GET /agents/sessions/{session_id}/artifacts/{artifact_id}`. Use bearer authentication. In Body
mode, close the handle after use.
""".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, #{session_id := SessionId, artifact_id := ArtifactId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/agents/sessions/">>, #{id => SessionId}, <<"/artifacts/">>, #{id => ArtifactId}
            ],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_sessions_artifacts_retrieve,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `for_result(Client, Result, #{})`.".
-spec for_result(openai:client(), #{turn := #{binary() => openai_request:json_value()}}) ->
    {ok, openai_beta_agents_result_artifacts:selector()} | {error, openai:error()}.
for_result(Client, Result) ->
    for_result(Client, Result, #{}).

-doc "Equivalent to `openai_beta_agents_result_artifacts:new(Client, Result, Options)`.".
-spec for_result(openai:client(), #{turn := #{binary() => openai_request:json_value()}}, options()) ->
    {ok, openai_beta_agents_result_artifacts:selector()} | {error, openai:error()}.
for_result(Client, Result, Options) ->
    openai_beta_agents_result_artifacts:new(Client, Result, Options).
