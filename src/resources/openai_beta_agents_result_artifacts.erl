%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_result_artifacts).

-moduledoc "Immutable selector for the exact artifacts of a completed Agents turn. No I/O during construction, no remote deletion.".

-export([new/3, content/2, content/3, download/3, download/4]).

-export_type([selector/0]).

-doc "Artifact identity used to select a result for retrieval.".
-opaque selector() :: #{
    client := openai:client(),
    session_id := binary(),
    turn_id := binary(),
    options := openai_request:resource_options()
}.

%% Capture the session and turn identifiers for later artifact lookup without network I/O.
-doc false.
-spec new(
    openai:client(),
    #{turn := #{binary() => openai_request:json_value()}},
    openai_request:resource_options()
) -> {ok, selector()} | {error, openai:error()}.
new(Client, #{turn := #{<<"id">> := TurnID, <<"session_id">> := SessionID}}, Options) when
    is_binary(TurnID),
    byte_size(TurnID) > 0,
    is_binary(SessionID),
    byte_size(SessionID) > 0,
    is_map(Options)
->
    {ok, #{client => Client, session_id => SessionID, turn_id => TurnID, options => Options}};
new(_, _, _) ->
    failure(invalid_argument).

-doc "Equivalent to `content(Selector, Path, #{})`.".
-spec content(selector(), binary()) -> openai:result().
content(Selector, Path) ->
    content(Selector, Path, #{}).

-doc "List all pages, require one exact session/turn/path match, then GET decoded bytes (or explicit raw/Body).".
-spec content(selector(), binary(), openai_request:resource_options()) -> openai:result().
content(#{client := Client} = Selector, Path, Overrides) ->
    case find(Selector, Path, Overrides) of
        {ok, Artifact, Options} ->
            openai_beta_agents_sessions_artifacts:content(Client, ids(Selector, Artifact), Options);
        Error ->
            Error
    end.

-doc "Equivalent to `download(Selector, Path, Destination, #{})`.".
-spec download(selector(), binary(), file:name_all()) ->
    {ok, openai_response:response()} | {error, openai:error()}.
download(Selector, Path, Destination) ->
    download(Selector, Path, Destination, #{}).

-doc "Stream content to a caller-owned destination; release Body on every path. No remote cleanup or rollback.".
-spec download(selector(), binary(), file:name_all(), openai_request:resource_options()) ->
    {ok, openai_response:response()} | {error, openai:error()}.
download(#{client := Client} = Selector, Path, Destination, Overrides) ->
    case find(Selector, Path, Overrides) of
        {ok, Artifact, Options} ->
            case
                openai_beta_agents_sessions_artifacts:content(
                    Client,
                    ids(Selector, Artifact),
                    (openai_request:without_raw_header(Options))#{response_mode => {body, binary}}
                )
            of
                {ok, Body} ->
                    try
                        Result = openai_body:stream_to_file(Body, Destination, #{}),
                        Released = openai_body:release(Body),
                        case {Result, Released} of
                            {ok, ok} ->
                                {ok, Artifact};
                            {{error, _} = Error, ok} ->
                                Error;
                            {Original, {error, Error}} ->
                                {error, Error#{original_result => Original}}
                        end
                    catch
                        Class:Reason:Stack ->
                            _ = openai_body:release(Body),
                            erlang:raise(Class, Reason, Stack)
                    end;
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

%% Pair the selected session with the artifact ID from the decoded response.
-spec ids(selector(), openai_response:response()) ->
    openai_beta_agents_sessions_artifacts:content_ids().
ids(#{session_id := SessionID}, Artifact) ->
    #{<<"id">> := ArtifactID} = openai_response:to_map(Artifact),
    #{session_id => SessionID, artifact_id => ArtifactID}.

%% List artifacts with per-call overrides and require a unique path in this turn.
-spec find(selector(), binary(), openai_request:resource_options()) ->
    {ok, openai_response:response(), openai_request:resource_options()} | {error, openai:error()}.
find(
    #{client := Client, session_id := SessionID, options := Defaults} = Selector, Path, Overrides
) when is_binary(Path), is_map(Overrides) ->
    Options = maps:merge(Defaults, Overrides),
    case
        openai_beta_agents_sessions_artifacts:list(
            Client,
            SessionID,
            #{},
            openai_request:without_raw_header(maps:remove(response_mode, Options))
        )
    of
        {ok, Page} ->
            case scan(Page, Selector, Path, []) of
                {ok, [Artifact]} ->
                    case openai_response:to_map(Artifact) of
                        #{<<"id">> := ArtifactID} when
                            is_binary(ArtifactID), byte_size(ArtifactID) > 0
                        ->
                            {ok, Artifact, Options};
                        _ ->
                            failure(invalid_response)
                    end;
                {ok, []} ->
                    failure(artifact_not_found);
                {ok, _} ->
                    failure(ambiguous_artifact);
                Error ->
                    Error
            end;
        Error ->
            Error
    end;
find(_, _, _) ->
    failure(invalid_argument).

%% Follow continuation pages while retaining matches for this session, turn and path.
-spec scan(openai_page:page(), selector(), binary(), [openai_response:response()]) ->
    {ok, [openai_response:response()]} | {error, openai:error()}.
scan(Page, #{session_id := SessionID, turn_id := TurnID} = Selector, Path, Matches) ->
    Found = [
        Artifact
     || Artifact <- openai_page:items(Page),
        #{<<"session_id">> := FoundSession, <<"turn_id">> := FoundTurn, <<"path">> := FoundPath} <- [
            openai_response:to_map(Artifact)
        ],
        FoundSession =:= SessionID,
        FoundTurn =:= TurnID,
        FoundPath =:= Path
    ],
    case openai_page:has_next_page(Page) of
        false ->
            {ok, Matches ++ Found};
        true ->
            case openai_page:get_next_page(Page) of
                {ok, Next} -> scan(Next, Selector, Path, Matches ++ Found);
                Error -> Error
            end
    end.

%% Report lookup failure without including artifact contents.
-spec failure(artifact_not_found | ambiguous_artifact | invalid_argument | invalid_response) ->
    {error, #{
        kind := artifact_not_found | ambiguous_artifact | invalid_argument | invalid_response,
        message := <<_:224>>
    }}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Agent artifact lookup failed">>}}.
