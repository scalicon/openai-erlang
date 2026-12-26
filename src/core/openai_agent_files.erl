%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_agent_files).

-moduledoc false.

-include_lib("kernel/include/file.hrl").

-export([prepare/3, prepare_directory/3, upload/4]).

-export_type([selection/0, prepared/0, summary/0, directory_selection/0, upload_params/0]).

%% Destination -> local regular file. The caller retains ownership of sources
%% and every created remote File; helpers never perform remote rollback.
-doc "Explicit local file selection for an agent file operation.".
-type selection() :: #{binary() => file:name_all()}.
-doc "Directory root and pattern selection for preparing local files.".
-type directory_selection() :: #{
    root := file:name_all(), destination := binary(), include := [binary()]
}.
-doc "Request fields for the upload operation, separate from transport settings.".
-type upload_params() :: #{file := openai_upload:part(), path := binary()}.
-doc "Validated file selection retained for a subsequent transfer.".
-type prepared() :: #{files := [#{binary() => binary()}], uploaded_file_ids := [binary()]}.
-doc "Completed files and remaining work reported by a transfer.".
-type summary() :: #{
    confirmed_file_ids := [binary()],
    unknown_outcomes := [binary()],
    local_cleanup := confirmed | unconfirmed
}.
-type selected() :: #{destination := binary(), source := file:name_all(), identity := #file_info{}}.
-type failure() :: {error, openai:error()}.

-doc """
Validate the entire destination map before uploading files and preserve completed entries on
failure.
""".
-spec prepare(openai:client(), selection(), openai_request:resource_options()) ->
    {ok, prepared()} | failure().
prepare(Client, Files, Options) ->
    Selection =
        try
            true = is_map(Files),
            ok = options(Options),
            ok = multiple_key(Client, map_size(Files), Options),
            Entries = [
                select(Destination, Source)
             || {Destination, Source} <- lists:sort(maps:to_list(Files))
            ],
            Destinations = maps:keys(Files),
            false = lists:any(
                fun(Path) ->
                    lists:any(
                        fun(Other) ->
                            Path =/= Other andalso prefix(Other, Path)
                        end,
                        Destinations
                    )
                end,
                Destinations
            ),
            {ok, Entries}
        catch
            _:_ -> invalid()
        end,
    case Selection of
        {ok, Selected} ->
            prepare_selected(Client, Selected, Options, #{files => [], uploaded_file_ids => []});
        Error ->
            Error
    end.

%% Recheck each selected file before transfer and accumulate successful destinations.
-spec prepare_selected(
    openai:client(), [selected()], openai_request:resource_options(), prepared()
) -> {ok, prepared()} | failure().
prepare_selected(_, [], _, Prepared) ->
    {ok, Prepared};
prepare_selected(
    Client,
    [#{destination := Destination, source := Source, identity := Identity} | Rest],
    Options,
    Prepared
) ->
    Snapshot =
        try
            {ok, Before} = file:read_link_info(Source),
            true = same_identity(Identity, Before),
            {ok, Bytes} = file:read_file(Source),
            true = byte_size(Bytes) =:= Identity#file_info.size,
            {ok, After} = file:read_link_info(Source),
            true = same_identity(Identity, After),
            {ok, Bytes}
        catch
            _:_ -> invalid()
        end,
    Result =
        case Snapshot of
            {ok, Data} ->
                openai_files:create(
                    Client,
                    #{
                        file => {unicode:characters_to_binary(filename:basename(Source)), Data},
                        purpose => <<"user_data">>
                    },
                    Options
                );
            Error ->
                Error
        end,
    case Result of
        {ok, Response} ->
            case file_id(Response) of
                {ok, FileID} ->
                    Next = Prepared#{
                        files := maps:get(files, Prepared) ++
                            [
                                #{
                                    <<"type">> => <<"file_id">>,
                                    <<"file_id">> => FileID,
                                    <<"path">> => Destination
                                }
                            ],
                        uploaded_file_ids := maps:get(uploaded_file_ids, Prepared) ++ [FileID]
                    },
                    prepare_selected(Client, Rest, Options, Next);
                {error, FileIDError} ->
                    partial(
                        {error, FileIDError},
                        Prepared,
                        Destination,
                        true
                    )
            end;
        {error, _} = Failure ->
            partial(Failure, Prepared, Destination, element(1, Snapshot) =:= ok)
    end.

%% Distinguish completed paths from an attempted upload with unknown outcome.
-spec partial(failure(), prepared(), binary(), boolean()) -> failure().
partial({error, Error}, Prepared, Destination, Attempted) ->
    Unknown =
        case {Attempted, maps:get(status, Error, undefined)} of
            {false, _} -> [];
            {true, Status} when is_integer(Status), Status >= 400, Status < 500 -> [];
            {true, _} -> [Destination]
        end,
    {error, Error#{
        prepared => Prepared,
        upload_summary => #{
            confirmed_file_ids => maps:get(uploaded_file_ids, Prepared),
            unknown_outcomes => Unknown,
            local_cleanup =>
                case maps:get(kind, Error) of
                    cleanup_timeout -> unconfirmed;
                    _ -> confirmed
                end
        }
    }}.

%% Compare device, inode and byte count against the original selection.
-spec same_identity(#file_info{}, #file_info{}) -> boolean().
same_identity(#file_info{inode = Inode, major_device = Device, size = Size}, #file_info{
    inode = Inode, major_device = Device, size = Size, type = regular
}) ->
    true;
same_identity(_, _) ->
    false.

%% Resolve the local source and record its identity for a validated destination.
-spec select(binary(), file:name_all()) -> selected().
select(Destination, Source) ->
    ok = destination(Destination),
    Absolute = filename:absname(Source),
    {ok, #file_info{type = regular} = Identity} = file:read_link_info(Absolute),
    #{destination => Destination, source => Absolute, identity => Identity}.

%% Require a safe absolute workspace path with no traversal components.
-spec destination(<<_:64, _:_*8>>) -> ok.
destination(<<"/workspace/", Rest/binary>> = Path) ->
    [First | _] = Components = binary:split(Rest, <<"/">>, [global]),
    false = lists:any(
        fun(Component) ->
            lists:member(Component, [<<>>, <<".">>, <<"..">>])
        end,
        Components
    ),
    nomatch = binary:match(Path, [<<0>>, <<"\\">>]),
    false = lists:member(First, [<<".codex">>, <<".managed-agents">>]),
    false = prefix(<<".managed-agents-">>, First, literal),
    false = Path =:= <<"/workspace/outputs">>,
    ok.

%% Require a directory separator so sibling paths cannot match a partial directory name.
-spec prefix(binary(), binary()) -> boolean().
prefix(Parent, Child) ->
    prefix(<<Parent/binary, "/">>, Child, literal).

%% Compare path prefixes using the requested matching convention.
-spec prefix(binary(), binary(), literal) -> boolean().
prefix(Prefix, Value, literal) ->
    byte_size(Value) >= byte_size(Prefix) andalso
        binary:part(Value, 0, byte_size(Prefix)) =:= Prefix.

%% Reject reuse of a single idempotency key for multiple uploads.
-spec multiple_key(openai:client(), non_neg_integer(), openai_request:resource_options()) -> ok.
multiple_key(_, Count, _) when Count =< 1 ->
    ok;
multiple_key(Client, _, Options) ->
    {ok, Config} = openai_client:config(Client),
    ExtraHeaders =
        case maps:get(extra_headers, Options, []) of
            Empty when Empty =:= null; Empty =:= undefined -> [];
            Headers -> Headers
        end,
    Layers = maps:get(default_headers, Config, []) ++ ExtraHeaders,
    Effective = lists:foldl(
        fun({Key, Value}, Acc) ->
            Acc#{string:lowercase(Key) => Value}
        end,
        #{},
        Layers
    ),
    case maps:get(<<"idempotency-key">>, Effective, omit) of
        omit -> ok;
        undefined -> ok
    end.

-doc """
Select matching files under a UTF-8 or character-list root, reject symlinks and return partial
progress on failure.
""".
-spec prepare_directory(openai:client(), directory_selection(), openai_request:resource_options()) ->
    {ok, prepared()} | failure().
prepare_directory(Client, Selection, Options) ->
    Selected =
        try
            ok = options(Options),
            #{root := Root, destination := Destination, include := Patterns} = Selection,
            true = is_list(Patterns) andalso Patterns =/= [],
            {ok, #file_info{type = directory, inode = Inode, major_device = Device}} =
                file:read_link_info(Root),
            Directory = #file_info{type = directory, inode = Inode, major_device = Device},
            ok = check_directory(filename:absname(Root), Directory),
            WildcardRoot = unicode:characters_to_list(Root, file:native_name_encoding()),
            ok = destination(<<Destination/binary, "/a">>),
            Files = lists:foldl(
                fun(Pattern, Acc) ->
                    true = is_binary(Pattern) andalso byte_size(Pattern) > 0,
                    relative = filename:pathtype(Pattern),
                    false = lists:member(<<"..">>, filename:split(Pattern)),
                    WildcardPattern = unicode:characters_to_list(Pattern),
                    true = is_list(WildcardPattern),
                    Matches = filelib:wildcard(WildcardPattern, WildcardRoot),
                    lists:foldl(
                        fun(Relative, Found) ->
                            Source = filename:join(Root, Relative),
                            ok = no_links(Root, filename:split(Relative)),
                            case file:read_link_info(Source) of
                                {ok, #file_info{type = directory}} ->
                                    Found;
                                {ok, #file_info{type = regular}} ->
                                    Found#{
                                        <<Destination/binary, "/",
                                            (unicode:characters_to_binary(Relative))/binary>> =>
                                            Source
                                    }
                            end
                        end,
                        Acc,
                        Matches
                    )
                end,
                #{},
                Patterns
            ),
            true = map_size(Files) > 0,
            ok = check_directory(Root, Directory),
            {ok, Files}
        catch
            _:_ -> invalid()
        end,
    case Selected of
        {ok, FilesToPrepare} -> prepare(Client, FilesToPrepare, Options);
        Error -> Error
    end.

%% Detect directory replacement by comparing device and inode.
-spec check_directory(file:filename_all(), #file_info{}) -> ok.
check_directory(Path, #file_info{inode = Inode, major_device = Device}) ->
    {ok, #file_info{type = directory, inode = Inode, major_device = Device}} = file:read_link_info(
        Path
    ),
    ok.

%% Inspect every path component without following symbolic links.
-spec no_links(file:name_all(), [file:name_all()]) -> ok.
no_links(_, []) ->
    ok;
no_links(Root, [Part | Rest]) ->
    Path = filename:join(Root, Part),
    {ok, #file_info{type = Type}} = file:read_link_info(Path),
    true = Type =/= symlink,
    no_links(Path, Rest).

-doc "Prepare the source and deliver it to the specified environment.".
-spec upload(openai:client(), binary(), upload_params(), openai_request:resource_options()) ->
    {ok, #{uploaded_file_id := binary(), file := openai_response:response()}} | failure().
upload(Client, EnvironmentID, Params, Options) ->
    Prepared =
        try
            true = is_binary(EnvironmentID) andalso byte_size(EnvironmentID) > 0,
            #{file := Part, path := Path} = Params,
            ok = destination(Path),
            ok = options(Options),
            {ok, Part, Path}
        catch
            _:_ -> invalid()
        end,
    case Prepared of
        {ok, File, Target} ->
            case
                openai_files:create(Client, #{file => File, purpose => <<"user_data">>}, Options)
            of
                {ok, Uploaded} ->
                    case file_id(Uploaded) of
                        {ok, FileID} ->
                            stage(
                                Client,
                                #{
                                    environment_id => EnvironmentID,
                                    file_id => FileID,
                                    path => Target
                                },
                                Options
                            );
                        {error, _} = Failure ->
                            partial(Failure, #{files => [], uploaded_file_ids => []}, Target, true)
                    end;
                {error, _} = Failure ->
                    partial(Failure, #{files => [], uploaded_file_ids => []}, Target, true)
            end;
        Error ->
            Error
    end.

%% Attach the uploaded file ID at its environment destination.
-spec stage(
    openai:client(),
    #{environment_id := binary(), file_id := binary(), path := binary()},
    openai_request:resource_options()
) -> {ok, #{uploaded_file_id := binary(), file := openai_response:response()}} | failure().
stage(Client, #{environment_id := EnvironmentID, file_id := FileID, path := Target}, Options) ->
    case
        openai_beta_agents_environments_files:create(
            Client,
            EnvironmentID,
            #{type => <<"file_id">>, file_id => FileID, path => Target},
            Options
        )
    of
        {ok, Staged} ->
            {ok, #{uploaded_file_id => FileID, file => Staged}};
        {error, _} = Failure ->
            {error, Error} = partial(
                Failure, #{files => [], uploaded_file_ids => [FileID]}, Target, true
            ),
            {error, Error#{uploaded_file_id => FileID}}
    end.

%% Parse raw responses when needed before extracting the uploaded ID.
-spec file_id(openai_response:response() | openai_request:json_value()) ->
    {ok, binary()} | failure().
file_id(Response) ->
    Parsed =
        case openai_response:is_raw(Response) of
            true -> openai_response:parse(Response);
            false -> {ok, Response}
        end,
    case Parsed of
        {ok, Value} ->
            case openai_response:to_map(Value) of
                #{<<"id">> := FileID} when is_binary(FileID), byte_size(FileID) > 0 -> {ok, FileID};
                _ -> {error, #{kind => invalid_response, message => <<"Missing uploaded File ID">>}}
            end;
        Error ->
            Error
    end.

%% Return a local validation failure without disclosing filesystem paths.
-spec invalid() -> failure().
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid agent file selection">>}}.

%% Check file workflow options before starting any transfer.
-spec options(openai_request:resource_options()) -> ok.
options(Options) ->
    false = maps:is_key(response_mode, Options),
    true = openai_body:valid_limits(maps:get(body_limits, Options, #{})),
    {ok, _} = openai_request:resource_options(#{}, Options, file_object),
    ok.
