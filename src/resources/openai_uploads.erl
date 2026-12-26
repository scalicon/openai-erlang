%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_uploads).

-moduledoc "Pinned finite uploads resources over the existing Client/Response/multipart pipeline.".

-export([create/2, create/3, cancel/2, cancel/3, complete/3, complete/4]).

-export_type([params/0, options/0, result/0]).
-export_type([create_params/0, complete_params/0, chunked_params/0]).

-export([upload_file_chunked/2, upload_file_chunked/3]).

-type object_value() ::
    openai_request:json_value() | #{atom() | binary() => object_value()} | [object_value()].
%% Finite named request contracts. All names also accept their binary spelling;
%% the builder rejects unknown names and atom/binary collisions before credentials.
%% omit/undefined omit a value; null is supplied JSON null, without server-policy
%% validation. Required groups below are checked independently of optional fields.
% create: required bytes, filename, mime_type, purpose.
% complete: required part_ids.
% upload_file_chunked: file, mime_type, purpose; bytes/filename required for binary.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `bytes`, `filename`, `mime_type`, `purpose`.
""".
-type create_params() :: #{
    bytes => integer() | null | omit | undefined,
    filename => binary() | null | omit | undefined,
    mime_type => binary() | null | omit | undefined,
    purpose => binary() | null | omit | undefined,
    expires_after => binary() | object_value() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-doc """
Request fields for the complete operation, separate from transport settings. Supported keys
include `part_ids`, `md5`.
""".
-type complete_params() :: #{
    part_ids => [binary()] | null | omit | undefined,
    md5 => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-doc """
Request fields for the chunked operation, separate from transport settings. Supported keys
include `file`, `mime_type`, `purpose`, `filename`.
""".
-type chunked_params() :: #{
    file => binary() | {file | path, file:filename_all()},
    mime_type => binary(),
    purpose => binary(),
    filename => binary() | null | omit | undefined,
    bytes => integer() | null | omit | undefined,
    part_size => integer() | null | undefined,
    md5 => binary() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | omit | undefined
}.
-doc "Resource arguments for uploads requests before wire encoding.".
-type params() :: create_params() | complete_params() | chunked_params().
-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().
%% One sequential upload owns its file reader until the helper's finally block.
%% part_size_bytes preserves reference zero/negative semantics; options apply to
%% individual HTTP requests, not a hidden workflow deadline or remote cancellation.
-type chunk_reader() :: {bytes, binary()} | {file, file:io_device()}.
-type chunk_upload() :: #{
    client := openai:client(),
    upload_id := binary(),
    part_size_bytes := integer(),
    request_options := options()
}.
-type part_continuation() :: #{reader := chunk_reader(), completed_part_ids := [binary()]}.

-doc "Successful uploads operation in the requested response mode or a public error.".
-type result() :: openai:result() | openai_page:result().

-doc "Equivalent to `create(C, P, #{})`.".
-spec create(openai:client(), create_params()) -> result().
create(C, P) ->
    create(C, P, #{}).

-doc "Pinned uploads.create; POST /uploads. Named fields: bytes, filename, mime_type, purpose, expires_after.".
-spec create(openai:client(), create_params(), options()) -> result().
create(C, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => <<"/uploads">>,
            resource_id => undefined,
            allowed_params => [bytes, filename, mime_type, purpose, expires_after],
            required_param_sets => [[bytes, filename, mime_type, purpose]],
            response_kind => upload,
            file_fields => [],
            encoding => json,
            body_policy => always
        },
        P,
        O
    ).

-doc "Equivalent to `cancel(C, ID, #{})`.".
-spec cancel(openai:client(), binary()) -> result().
cancel(C, ID) ->
    cancel(C, ID, #{}).

-doc "Pinned uploads.cancel; POST /uploads/{upload_id}/cancel. Named fields: .".
-spec cancel(openai:client(), binary(), options()) -> result().
cancel(C, ID, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => {<<"/uploads/">>, <<"/cancel">>},
            resource_id => ID,
            allowed_params => [],
            required_param_sets => [[]],
            response_kind => upload,
            file_fields => [],
            encoding => json,
            body_policy => extras_only
        },
        #{},
        O
    ).

-doc "Equivalent to `complete(C, ID, P, #{})`.".
-spec complete(openai:client(), binary(), complete_params()) -> result().
complete(C, ID, P) ->
    complete(C, ID, P, #{}).

-doc "Pinned uploads.complete; POST /uploads/{upload_id}/complete. Named fields: part_ids, md5.".
-spec complete(openai:client(), binary(), complete_params(), options()) -> result().
complete(C, ID, P, O) ->
    openai:request_resource(
        C,
        #{
            method => post,
            path => {<<"/uploads/">>, <<"/complete">>},
            resource_id => ID,
            allowed_params => [part_ids, md5],
            required_param_sets => [[part_ids]],
            response_kind => upload,
            file_fields => [],
            encoding => json,
            body_policy => always
        },
        P,
        O
    ).

-doc """
Sequential create/parts/complete. Path metadata is inferred; binary requires filename/bytes.
Failure closes local file and does not automatically cancel remote Upload. Equivalent to
`upload_file_chunked(C, P, #{})`.
""".
-spec upload_file_chunked(openai:client(), chunked_params()) -> result().
upload_file_chunked(C, P) ->
    upload_file_chunked(C, P, #{}).

-doc """
Create an upload, submit ordered parts and complete it, closing the source even on failure.
""".
-spec upload_file_chunked(openai:client(), chunked_params(), options()) -> result().
upload_file_chunked(C, P, O) ->
    try
        false = maps:is_key(response_mode, O),
        {ok, N} = openai_request:resource_params(P, [
            file, mime_type, purpose, filename, bytes, part_size, md5
        ]),
        Source0 = maps:get(<<"file">>, N),
        {Filename, Size0} = chunk_metadata(Source0, N),
        Source =
            case Source0 of
                {path, Path} ->
                    {ok, Snapshot} = file:read_file(Path),
                    Snapshot;
                _ ->
                    Source0
            end,
        Size =
            case {Source0, maps:get(<<"bytes">>, N, null)} of
                {{path, _}, V} when V =:= null; V =:= undefined -> byte_size(Source);
                _ -> Size0
            end,
        Meta = #{
            filename => Filename,
            bytes => Size,
            mime_type => maps:get(<<"mime_type">>, N),
            purpose => maps:get(<<"purpose">>, N)
        },
        case create(C, Meta, O) of
            {ok, Created} ->
                Upload =
                    case openai_response:is_raw(Created) of
                        true ->
                            {ok, V0} = openai_response:parse(Created),
                            V0;
                        false ->
                            Created
                    end,
                #{<<"id">> := ID} = openai_response:to_map(Upload),
                PartSize =
                    case maps:get(<<"part_size">>, N, null) of
                        null -> 67108864;
                        undefined -> 67108864;
                        PartValue -> PartValue
                    end,
                true = is_integer(PartSize),
                case open_chunk_source(Source) of
                    {ok, Reader} ->
                        Parts =
                            try
                                upload_parts(
                                    #{
                                        client => C,
                                        upload_id => ID,
                                        part_size_bytes => PartSize,
                                        request_options => O
                                    },
                                    Reader,
                                    []
                                )
                            after
                                close_chunk_source(Reader)
                            end,
                        case Parts of
                            {ok, IDs} ->
                                complete(
                                    C,
                                    ID,
                                    #{part_ids => IDs, md5 => maps:get(<<"md5">>, N, omit)},
                                    O
                                );
                            Error ->
                                Error
                        end;
                    Error ->
                        Error
                end;
            Error ->
                Error
        end
    catch
        _:_ -> failure(invalid_argument)
    end.

%% Resolve filename and size from the supplied bytes or file path.
-spec chunk_metadata(binary() | {file | path, file:filename_all()}, map()) ->
    {binary(), non_neg_integer()}.
chunk_metadata(B, N) when is_binary(B) ->
    Filename = maps:get(<<"filename">>, N),
    Size = maps:get(<<"bytes">>, N),
    true = Filename =/= null andalso Filename =/= undefined,
    true = Size =/= null andalso Size =/= undefined,
    {Filename, Size};
chunk_metadata({Kind, Path}, N) when Kind =:= path; Kind =:= file ->
    Filename =
        case maps:get(<<"filename">>, N, null) of
            V when V =:= null; V =:= undefined; V =:= <<>> ->
                unicode:characters_to_binary(filename:basename(Path));
            V ->
                V
        end,
    Size =
        case maps:get(<<"bytes">>, N, null) of
            V0 when V0 =:= null; V0 =:= undefined ->
                {ok, I} = file:read_file_info(Path),
                element(2, I);
            V0 ->
                V0
        end,
    {Filename, Size}.

%% Borrow in-memory bytes or open the supplied path for chunk reads.
-spec open_chunk_source(binary() | {file | path, file:filename_all()}) ->
    {ok, {bytes, binary()} | {file, file:io_device()}} | {error, openai:error()}.
open_chunk_source(B) when is_binary(B) ->
    {ok, {bytes, B}};
open_chunk_source({_, Path}) ->
    case file:open(Path, [read, binary]) of
        {ok, F} -> {ok, {file, F}};
        _ -> failure(file_error)
    end.

%% Close only the file descriptor acquired for this upload.
-spec close_chunk_source({bytes, binary()} | {file, file:io_device()}) -> ok.
close_chunk_source({bytes, _}) ->
    ok;
close_chunk_source({file, F}) ->
    ok = file:close(F).

%% Collect ordered part IDs for the completion request.
-spec upload_parts(chunk_upload(), chunk_reader(), [binary()]) ->
    {ok, [binary()]} | {error, openai:error()}.
upload_parts(
    #{client := C, upload_id := ID, part_size_bytes := Size, request_options := O}, {bytes, B}, IDs
) ->
    Count =
        case Size < 0 of
            true -> byte_size(B);
            false -> erlang:min(Size, byte_size(B))
        end,
    case Count of
        0 ->
            {ok, lists:reverse(IDs)};
        _ ->
            <<Part:Count/binary, Rest/binary>> = B,
            upload_part(
                #{client => C, upload_id => ID, part_size_bytes => Size, request_options => O},
                Part,
                #{reader => {bytes, Rest}, completed_part_ids => IDs}
            )
    end;
upload_parts(
    #{client := C, upload_id := ID, part_size_bytes := Size, request_options := O},
    {file, F} = Reader,
    IDs
) ->
    Read =
        case Size of
            -1 -> read_all_chunks(F, []);
            V when V >= 0 -> file:read(F, V);
            _ -> {error, badarg}
        end,
    case Read of
        eof ->
            {ok, lists:reverse(IDs)};
        {ok, <<>>} ->
            {ok, lists:reverse(IDs)};
        {ok, Part} ->
            upload_part(
                #{client => C, upload_id => ID, part_size_bytes => Size, request_options => O},
                Part,
                #{reader => Reader, completed_part_ids => IDs}
            );
        {error, _} ->
            failure(file_error)
    end.

%% Read the file to EOF using a reversed chunk accumulator.
-spec read_all_chunks(file:io_device(), [iodata()]) -> {ok, binary()} | {error, term()}.
read_all_chunks(F, Acc) ->
    case file:read(F, 65536) of
        eof -> {ok, iolist_to_binary(lists:reverse(Acc))};
        {ok, B} -> read_all_chunks(F, [B | Acc]);
        Error -> Error
    end.

%% Send the next part using the original upload ID and request options.
-spec upload_part(chunk_upload(), binary(), part_continuation()) ->
    {ok, [binary()]} | {error, openai:error()}.
upload_part(
    #{client := C, upload_id := ID, part_size_bytes := Size, request_options := O}, Part, #{
        reader := Reader, completed_part_ids := IDs
    }
) ->
    case openai_uploads_parts:create(C, ID, #{data => Part}, O) of
        {ok, R} ->
            Parsed =
                case openai_response:is_raw(R) of
                    true ->
                        {ok, V0} = openai_response:parse(R),
                        V0;
                    false ->
                        R
                end,
            #{<<"id">> := PartID} = openai_response:to_map(Parsed),
            upload_parts(
                #{client => C, upload_id => ID, part_size_bytes => Size, request_options => O},
                Reader,
                [PartID | IDs]
            );
        Error ->
            Error
    end.

%% Distinguish file access failures from invalid upload arguments.
-spec failure(file_error | invalid_argument) ->
    {error, #{kind := file_error | invalid_argument, message := <<_:240>>}}.
failure(K) ->
    {error, #{kind => K, message => <<"Invalid media resource request">>}}.
