%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_response).

-moduledoc """
Immutable buffered response values; no process, owner or network operations.
Values are returned by buffered Client requests and Responses resources. The internal
from_http adapter is also used in tests; manually adapted values are not public resource results.
Serialization covers the audited ordinary Response, CompactedResponse and
InputTokenCountResponse subsets, each selected by its own finite mode.
""".

-export([
    from_http/2,
    from_decoded/4,
    construct/2,
    from_stream/2,
    from_media_stream/3,
    is_media_mode/1,
    from_chat_stream/2,
    close_stream_cursor/1,
    with_page/2,
    page_model/3,
    to_map/1, to_map/2,
    to_json/1, to_json/2,
    metadata/1,
    request_id/1,
    body/1,
    parse/1,
    parsed/1,
    with_parsed/2,
    source_data/1,
    is_raw/1,
    output_text/1
]).

-export_type([response/0, mode/0, resource_mode/0, options/0, json_options/0, metadata/0]).

-type chat_mode() ::
    chat_completion | chat_completion_deleted | chat_chunk | chat_event | parsed_chat_completion.
-type resource_mode() ::
    embedding_response
    | embedding_response_explicit
    | file_object
    | file_deleted
    | model
    | model_deleted
    | moderation_response
    | file_bytes
    | media_bytes
    | transcription
    | transcription_verbose
    | transcription_diarized
    | translation
    | translation_verbose
    | voice_consent
    | voice_consent_deleted
    | voice
    | voice_deleted
    | images_response
    | upload
    | upload_part
    | video
    | video_delete_response
    | video_create_character_response
    | video_get_character_response
    | transcription_event
    | image_gen_event
    | image_edit_event
    | batch
    | grader_run_response
    | grader_validate_response
    | permission_create_response
    | permission_retrieve_response
    | permission_list_response
    | permission_delete_response
    | fine_tuning_job
    | fine_tuning_job_event
    | fine_tuning_job_checkpoint
    | vector_store
    | vector_store_deleted
    | vector_store_search_response
    | vector_store_file
    | vector_store_file_deleted
    | file_content_response
    | vector_store_file_batch.

%% Pinned GraderInputs array variants differ from singular score/label items.
-define(GRADER_ARRAY_TYPES, [
    {<<"input_text">>, {chat, <<"types.responses.response_input_text:ResponseInputText">>}},
    {<<"output_text">>, {chat, <<"types.graders.grader_inputs:GraderInputItemOutputText">>}},
    {<<"input_image">>, {chat, <<"types.graders.grader_inputs:GraderInputItemInputImage">>}},
    {<<"input_audio">>, {chat, <<"types.responses.response_input_audio:ResponseInputAudio">>}}
]).

-define(RESOURCE_MODE(M),
    ((M) =:= embedding_response orelse (M) =:= embedding_response_explicit orelse
        (M) =:= file_object orelse (M) =:= file_deleted orelse (M) =:= model orelse
        (M) =:= model_deleted orelse (M) =:= moderation_response orelse
        (M) =:= transcription orelse (M) =:= transcription_verbose orelse
        (M) =:= transcription_diarized orelse (M) =:= translation orelse (M) =:= translation_verbose orelse
        (M) =:= voice_consent orelse (M) =:= voice_consent_deleted orelse (M) =:= voice orelse
        (M) =:= voice_deleted orelse (M) =:= images_response orelse (M) =:= upload orelse
        (M) =:= upload_part orelse (M) =:= video orelse (M) =:= video_delete_response orelse
        (M) =:= video_create_character_response orelse (M) =:= video_get_character_response orelse
        (M) =:= transcription_event orelse (M) =:= image_gen_event orelse (M) =:= image_edit_event orelse
        (M) =:= batch orelse (M) =:= grader_run_response orelse (M) =:= grader_validate_response orelse
        (M) =:= permission_create_response orelse (M) =:= permission_retrieve_response orelse
        (M) =:= permission_list_response orelse (M) =:= permission_delete_response orelse
        (M) =:= fine_tuning_job orelse (M) =:= fine_tuning_job_event orelse
        (M) =:= fine_tuning_job_checkpoint orelse (M) =:= vector_store orelse
        (M) =:= vector_store_deleted orelse (M) =:= vector_store_search_response orelse
        (M) =:= vector_store_file orelse (M) =:= vector_store_file_deleted orelse
        (M) =:= file_content_response orelse (M) =:= vector_store_file_batch)
).

-type mode() ::
    {body,
        resource_mode()
        | responses
        | compaction
        | input_token_count
        | chat_completion
        | chat_completion_deleted
        | json
        | text
        | binary
        | none}
    | chat_mode()
    | resource_mode()
    | chat_completion_store_message
    | response_item
    | {page_model, openai_page:kind(), openai_page:item_mode()}
    | responses
    | compaction
    | input_token_count
    | json
    | text
    | binary
    | none
    | stream_event
    | {raw,
        resource_mode()
        | responses
        | compaction
        | input_token_count
        | chat_completion
        | chat_completion_deleted
        | json
        | text
        | binary
        | none}.
-type options() :: #{
    mode => native | json,
    use_api_names => boolean(),
    exclude_unset => boolean(),
    exclude_defaults => boolean(),
    exclude_null => boolean()
}.
-type json_options() :: #{
    use_api_names => boolean(),
    exclude_unset => boolean(),
    exclude_defaults => boolean(),
    exclude_null => boolean(),
    indent => non_neg_integer() | compact
}.
-type metadata() :: #{
    status := 200..599 | undefined,
    headers := [{binary(), binary()}],
    request_id := binary() | undefined
}.
-opaque response() :: #{
    '$openai_response' := true,
    mode := mode(),
    data := openai_partial_json:value(),
    bytes := binary(),
    metadata := metadata(),
    stream_cursor => openai_stream:stream(),
    stream_model => true,
    page_config => map(),
    parsed_values => [{[binary() | non_neg_integer()], openai_partial_json:value()}]
}.

-doc "Derived structured values, separate from API data and metadata; never performs HTTP or validation.".
-spec parsed(response()) ->
    {ok, #{values := [{[binary() | non_neg_integer()], openai_partial_json:value()}]}}
    | {error, openai:error()}.
parsed(#{'$openai_response' := true} = R) ->
    {ok, #{values => maps:get(parsed_values, R, [])}};
parsed(_) ->
    error_value(invalid_argument).

-doc false.
-spec with_parsed(response(), [{[binary() | non_neg_integer()], openai_partial_json:value()}]) ->
    {ok, response()}.
with_parsed(#{'$openai_response' := true} = R, Values) ->
    {ok, R#{parsed_values => Values}}.

-doc false.
-spec source_data(response()) -> openai_partial_json:value().
source_data(#{'$openai_response' := true, data := Data}) ->
    Data.

-doc false.
-spec is_raw(response() | openai_request:json_value()) -> boolean().
is_raw(#{'$openai_response' := true, mode := {raw, _}}) ->
    true;
is_raw(_) ->
    false.

-type descriptor() ::
    chat_completion_store_message
    | response_item
    | {json_union, [descriptor()]}
    | {model_or_raw, descriptor()}
    | chat_parsed
    | chat_float
    | {chat, binary()}
    | {chat_union, [{binary(), descriptor()}]}
    | responses
    | compaction
    | compaction_image
    | compaction_item
    | compact_output
    | input_token_count
    | message
    | output_text
    | refusal
    | text_config
    | json_schema
    | format
    | raw
    | opaque
    | usage
    | input_tokens
    | output_tokens
    | cache_write
    | response_error
    | incomplete
    | reasoning
    | {list, descriptor()}
    | {grader_content, [{binary(), descriptor()}]}
    | output
    | content.
-type result() ::
    {ok, response() | openai_stream:stream() | openai_request:json_value()}
    | {error, openai:error()}.

-doc "Construct an immutable ordinary Response value locally, without HTTP or metadata.".
-spec construct(
    map(),
    responses
    | stream_event
    | chat_mode()
    | resource_mode()
    | chat_completion_store_message
    | response_item
) ->
    {ok, response()} | {error, openai:error()}.
construct(Data, Mode) when is_map(Data) ->
    protect(fun() ->
        true =
            openai_resource_schema:materializes(Mode) orelse
                lists:member(Mode, [
                    responses,
                    stream_event,
                    chat_completion,
                    chat_completion_deleted,
                    chat_chunk,
                    chat_event,
                    parsed_chat_completion,
                    chat_completion_store_message,
                    response_item,
                    embedding_response,
                    embedding_response_explicit,
                    file_object,
                    file_deleted,
                    model,
                    model_deleted,
                    moderation_response,
                    transcription,
                    transcription_verbose,
                    transcription_diarized,
                    translation,
                    translation_verbose,
                    voice_consent,
                    voice_consent_deleted,
                    voice,
                    voice_deleted,
                    images_response,
                    upload,
                    upload_part,
                    video,
                    video_delete_response,
                    video_create_character_response,
                    video_get_character_response,
                    transcription_event,
                    image_gen_event,
                    image_edit_event
                ]),
        Encodable =
            case lists:member(Mode, [responses, stream_event]) of
                true -> Data;
                false -> chat_json_fields(Data)
            end,
        Bytes = iolist_to_binary(json:encode(Encodable)),
        {ok,
            (value(Bytes, Mode, Data, #{status => undefined, headers => [], request_id => undefined}))#{
                stream_model => true
            }}
    end);
construct(_, _) ->
    error_value(invalid_argument).

-doc false.
-spec from_decoded(binary(), binary(), mode(), metadata()) -> result().
from_decoded(Decoded, Raw, Mode, Meta) ->
    protect(fun() ->
        true = valid_mode(Mode),
        case adapt(Decoded, Mode, Meta) of
            {ok, #{'$openai_response' := true} = Value} ->
                {ok, Value#{bytes := Raw, decoded_bytes => Decoded}};
            Other ->
                Other
        end
    end).

-doc false.
-spec from_media_stream(map(), resource_mode(), metadata()) ->
    {ok, response()} | {error, openai:error()}.
from_media_stream(Data, Mode, Meta) ->
    protect(fun() ->
        {ok, (value(<<>>, Mode, Data, Meta))#{stream_model => true}}
    end).

-doc false.
-spec close_stream_cursor(term()) -> ok | {error, openai:error()}.
close_stream_cursor(#{'$openai_response' := true, stream_cursor := Cursor}) ->
    openai_stream:close(Cursor);
close_stream_cursor(_) ->
    error_value(invalid_argument).

-doc false.
-spec from_stream(map(), metadata()) -> {ok, response()} | {error, openai:error()}.
from_stream(Data, Meta) ->
    protect(fun() ->
        {ok, (value(<<>>, responses, Data, Meta))#{stream_model => true}}
    end).

-doc false.
-spec from_chat_stream(map(), metadata()) -> {ok, response()} | {error, openai:error()}.
from_chat_stream(Data, Meta) ->
    protect(fun() ->
        {ok, (value(<<>>, parsed_chat_completion, Data, Meta))#{stream_model => true}}
    end).

-doc """
Internal buffered HTTP adapter. responses selects the audited ordinary Response
model, json follows Content-Type/non-strict fallback, text returns decoded UTF-8,
none returns null without decoding, and
{raw, Mode} defers parsing. Non-2xx
results are classified here; the underlying HTTP transport remains raw.
""".
-spec from_http(openai_error:http(), mode()) -> result().
from_http(#{stream_cursor := Stream, status := Status, headers := Headers} = Http, Mode) ->
    Meta = #{status => Status, headers => Headers, request_id => header_id(Headers)},
    Cursor =
        case Mode of
            {raw, M} when
                M =:= transcription_event; M =:= image_gen_event; M =:= image_edit_event
            ->
                openai_stream:as_media(Stream, M);
            M when M =:= transcription_event; M =:= image_gen_event; M =:= image_edit_event ->
                openai_stream:as_media(Stream, M);
            _ ->
                Stream
        end,
    Result = protect(fun() ->
        case raw_mode(Mode, maps:get(raw_response, Http, undefined)) of
            {raw, _} -> {ok, (value(<<>>, Mode, null, Meta))#{stream_cursor => Cursor}};
            _ -> {ok, Cursor}
        end
    end),
    case Result of
        {error, _} ->
            _ = openai_stream:close(Stream),
            Result;
        _ ->
            Result
    end;
from_http(#{status := Status} = Http, Mode) when Status >= 200, Status < 300 ->
    protect(fun() ->
        true = valid_mode(Mode),
        #{body := Bytes, headers := Headers} = Http,
        Meta = #{status => Status, headers => Headers, request_id => header_id(Headers)},
        parse_buffer(Bytes, raw_mode(Mode, maps:get(raw_response, Http, undefined)), Meta)
    end);
from_http(#{status := _, body := Bytes, headers := Headers} = Http, _) ->
    case openai_content:decode(Bytes, Headers) of
        {ok, Decoded} -> {error, openai_error:from_http(Http#{body := Decoded, raw_body => Bytes})};
        Error -> Error
    end.

valid_mode(Mode) when
    ?RESOURCE_MODE(Mode); Mode =:= file_bytes; Mode =:= media_bytes
->
    true;
valid_mode(compaction) ->
    true;
valid_mode(chat_completion) ->
    true;
valid_mode(chat_completion_deleted) ->
    true;
valid_mode(input_token_count) ->
    true;
valid_mode(responses) ->
    true;
valid_mode(json) ->
    true;
valid_mode(text) ->
    true;
valid_mode(binary) ->
    true;
valid_mode(none) ->
    true;
valid_mode({raw, Mode}) ->
    ?RESOURCE_MODE(Mode) orelse Mode =:= file_bytes orelse Mode =:= media_bytes orelse
        lists:member(Mode, [
            responses,
            compaction,
            input_token_count,
            chat_completion,
            chat_completion_deleted,
            json,
            text,
            binary,
            none
        ]);
valid_mode(_) ->
    false.

raw_mode(Mode, Marker) when Marker =:= undefined; Marker =:= <<>> ->
    Mode;
raw_mode({raw, _} = Mode, <<"true">>) ->
    Mode;
raw_mode(Mode, <<"true">>) ->
    {raw, Mode};
raw_mode(_, _) ->
    throw(unsupported_option).

adapt(Bytes, Mode, _) when Mode =:= file_bytes; Mode =:= media_bytes ->
    {ok, Bytes};
adapt(Bytes, Mode, Meta) when ?RESOURCE_MODE(Mode) ->
    case model_data(Bytes, Meta) of
        {json, Data} when is_map(Data) ->
            Effective =
                case Mode of
                    embedding_response -> openai_embeddings:decode_response(Data);
                    _ -> Data
                end,
            {ok, value(Bytes, Mode, Effective, Meta)};
        {json, _} when Mode =:= embedding_response ->
            throw(invalid_response);
        {text, _} when Mode =:= embedding_response ->
            throw(invalid_response);
        {json, Data} ->
            {ok, Data};
        {text, Text} ->
            {ok, Text}
    end;
adapt(Bytes, {raw, _} = Mode, Meta) ->
    {ok, value(Bytes, Mode, null, Meta)};
adapt(_, none, _) ->
    {ok, null};
adapt(Bytes, json, Meta) ->
    case json_content(Meta) of
        true -> {ok, json:decode(openai_text:json_bytes(Bytes))};
        false -> {ok, text(Bytes, Meta)}
    end;
adapt(Bytes, Mode, Meta) when
    Mode =:= responses;
    Mode =:= compaction;
    Mode =:= input_token_count;
    Mode =:= stream_event;
    Mode =:= chat_completion;
    Mode =:= chat_completion_deleted
->
    case model_data(Bytes, Meta) of
        {json, Data} when is_map(Data) -> {ok, value(Bytes, Mode, Data, Meta)};
        {json, Data} -> {ok, Data};
        {text, Text} -> {ok, Text}
    end;
adapt(Bytes, text, Meta) ->
    {ok, text(Bytes, Meta)};
adapt(Bytes, binary, Meta) ->
    {ok, value(Bytes, binary, null, Meta)}.

json_content(#{headers := Headers}) ->
    Type = content_type(Headers),
    lists:suffix("json", binary_to_list(hd(binary:split(Type, <<";">>)))).

content_type(Headers) ->
    case [V || {K, V} <- Headers, string:lowercase(K) =:= <<"content-type">>] of
        [V | _] -> V;
        [] -> <<>>
    end.

model_data(Bytes, Meta) ->
    try json:decode(openai_text:json_bytes(Bytes)) of
        Data -> {json, Data}
    catch
        error:_ ->
            case json_content(Meta) of
                true -> throw(invalid_response);
                false -> {text, text(Bytes, Meta)}
            end
    end.

text(Bytes, #{headers := Headers}) ->
    case openai_text:decode(Bytes, Headers) of
        {ok, Text} -> Text;
        {error, #{kind := Kind}} -> throw(Kind)
    end.

value(Bytes, Mode, Data, Meta) ->
    #{'$openai_response' => true, bytes => Bytes, mode => Mode, data => Data, metadata => Meta}.

parse_buffer(Bytes, Mode, #{status := Status, headers := Headers, request_id := Id} = Meta) ->
    case
        protect(fun() ->
            case openai_content:decode(Bytes, Headers) of
                {ok, Decoded} ->
                    case adapt(Decoded, Mode, Meta) of
                        {ok, #{'$openai_response' := true} = Value} -> {ok, Value#{bytes := Bytes}};
                        Other -> Other
                    end;
                Error ->
                    Error
            end
        end)
    of
        {error, Error} ->
            Available = Error#{
                status => Status, headers => Headers, body => Bytes, raw_body => Bytes
            },
            case Id of
                undefined -> {error, Available};
                _ -> {error, Available#{request_id => Id}}
            end;
        Success ->
            Success
    end.

-doc "Returns API data, e.g. #{<<\"id\">> => <<\"resp_1\">>}; metadata is excluded.".
-spec to_map(response()) -> map() | {error, openai:error()}.
to_map(Response) ->
    to_map(Response, #{}).

-doc "Serialization defaults: API names, exclude unset; retain explicit nulls and defaults.".
-spec to_map(response(), options()) -> map() | {error, openai:error()}.
to_map(#{'$openai_response' := true, mode := Mode, data := Data}, Options) when
    Mode =:= responses; Mode =:= compaction; Mode =:= input_token_count; Mode =:= stream_event
->
    protect(fun() ->
        Opts = options(Options, false),
        model(Data, Mode, Opts)
    end);
to_map(#{'$openai_response' := true, mode := Mode, data := Data}, Options) when
    Mode =:= chat_completion;
    Mode =:= chat_completion_deleted;
    Mode =:= chat_chunk;
    Mode =:= chat_event;
    Mode =:= parsed_chat_completion;
    Mode =:= chat_completion_store_message;
    Mode =:= response_item;
    ?RESOURCE_MODE(Mode);
    is_tuple(Mode), element(1, Mode) =:= page_model
->
    protect(fun() ->
        model(Data, Mode, chat_options(Options, false))
    end);
to_map(_, _) ->
    error_value(invalid_argument).

-doc "Returns UTF-8 JSON bytes, default indent 2; API metadata is never serialized.".
-spec to_json(response()) -> binary() | {error, openai:error()}.
to_json(Response) ->
    to_json(Response, #{}).

-doc "Use #{indent => compact} for compact JSON. Unknown options return an error.".
-spec to_json(response(), json_options()) -> binary() | {error, openai:error()}.
to_json(#{'$openai_response' := true, mode := Mode, data := Data}, Options) when
    Mode =:= responses; Mode =:= compaction; Mode =:= input_token_count; Mode =:= stream_event
->
    protect(fun() ->
        Opts = options(Options, true),
        Map = model(Data, Mode, Opts),
        Encoded =
            case maps:get(indent, Options, 2) of
                compact -> json:encode(Map);
                N -> json:format(Map, #{indent => N, max => 0})
            end,
        iolist_to_binary(Encoded)
    end);
to_json(#{'$openai_response' := true, mode := Mode, data := Data}, Options) when
    Mode =:= chat_completion;
    Mode =:= chat_completion_deleted;
    Mode =:= chat_chunk;
    Mode =:= chat_event;
    Mode =:= parsed_chat_completion;
    Mode =:= chat_completion_store_message;
    Mode =:= response_item;
    ?RESOURCE_MODE(Mode);
    is_tuple(Mode), element(1, Mode) =:= page_model
->
    protect(fun() ->
        Map0 = model(Data, Mode, chat_options(Options, true)),
        Map =
            case ?RESOURCE_MODE(Mode) of
                true -> chat_json_value(Map0);
                false -> Map0
            end,
        iolist_to_binary(
            case maps:get(indent, Options, 2) of
                compact -> json:encode(Map);
                N -> json:format(Map, #{indent => N, max => 0})
            end
        )
    end);
to_json(_, _) ->
    error_value(invalid_argument).

-doc "Returns #{status => 200, headers => [...], request_id => BinaryOrUndefined}, without I/O.".
-spec metadata(response()) -> metadata() | {error, openai:error()}.
metadata(#{'$openai_response' := true, metadata := Meta}) ->
    Meta;
metadata(_) ->
    error_value(invalid_argument).

-doc "Returns the top-level HTTP x-request-id as a binary; undefined when absent.".
-spec request_id(response()) -> binary() | undefined | {error, openai:error()}.
request_id(#{'$openai_response' := true, metadata := #{request_id := Id}}) ->
    Id;
request_id(_) ->
    error_value(invalid_argument).

-doc "Returns original buffered body bytes, e.g. <<\"hello\">>; never encodes model data.".
-spec body(response()) -> binary() | {error, openai:error()}.
body(#{stream_cursor := _}) ->
    error_value(unsupported_option);
body(#{stream_model := true}) ->
    error_value(unsupported_option);
body(#{'$openai_response' := true, bytes := Bytes}) ->
    Bytes;
body(_) ->
    error_value(invalid_argument).

-doc "Parses a buffered raw value with its original mode/metadata; returns {ok, Parsed} or error.".
-spec parse(response()) -> result() | {ok, openai_page:page()}.
parse(#{'$openai_response' := true, stream_cursor := Stream}) ->
    {ok, Stream};
parse(#{'$openai_response' := true, page_config := Context} = Raw) ->
    case parse(maps:remove(page_config, Raw)) of
        {ok, Response} -> openai_page:from_response(Response, Context);
        Error -> Error
    end;
parse(#{
    '$openai_response' := true,
    bytes := Bytes,
    decoded_bytes := Decoded,
    mode := {raw, Mode},
    metadata := Meta
}) ->
    from_decoded(Decoded, Bytes, Mode, Meta);
parse(#{'$openai_response' := true, bytes := Bytes, mode := {raw, Mode}, metadata := Meta}) ->
    protect(fun() ->
        parse_buffer(Bytes, Mode, Meta)
    end);
parse(_) ->
    error_value(invalid_argument).

-doc false.
-spec with_page(response() | openai_body:body(), map()) -> openai_page:result().
with_page(#{'$openai_response' := true, mode := {raw, binary}} = Raw, Context) ->
    {ok, Raw#{page_config => Context}};
with_page(#{'$openai_response' := true} = Response, Context) ->
    openai_page:from_response(Response, Context);
with_page(Body, Context) ->
    openai_body:with_page(Body, Context).

-doc false.
-spec page_model(response(), openai_page:kind(), openai_page:item_mode()) ->
    {ok, response(), map()} | {error, openai:error()}.
page_model(
    #{'$openai_response' := true, bytes := Bytes, metadata := #{headers := Headers} = Meta} =
        Response,
    Kind,
    Item
) ->
    Result = protect(fun() ->
        case response_decoded(Response, Bytes, Headers) of
            {ok, Decoded} ->
                case json:decode(Decoded) of
                    Original when is_map(Original) ->
                        Data = page_data(Original, Kind),
                        {ok, value(Bytes, {page_model, Kind, Item}, Data, Meta), Data};
                    _ ->
                        throw(invalid_response)
                end;
            Error ->
                Error
        end
    end),
    case Result of
        {error, E} -> {error, maps:merge(E, Meta#{body => Bytes, raw_body => Bytes})};
        Success -> Success
    end;
page_model(_, _, _) ->
    error_value(invalid_argument).

response_decoded(#{decoded_bytes := Decoded}, _, _) ->
    {ok, openai_text:json_bytes(Decoded)};
response_decoded(_, Bytes, Headers) ->
    openai_content:decode(Bytes, Headers).

page_data(Data, single) ->
    Data;
page_data(Data, _) ->
    case maps:find(<<"has_more">>, Data) of
        {ok, Value} ->
            case checked_value(Value, {one_of, [boolean, null]}) of
                {ok, Effective} -> Data#{<<"has_more">> := Effective};
                error -> Data
            end;
        error ->
            Data
    end.

-doc "Concatenates message/content output_text.text without separators; no matches => <<>>.".
-spec output_text(response()) -> binary() | {error, openai:error()}.
output_text(#{'$openai_response' := true, mode := responses, data := Data}) ->
    protect(fun() ->
        Outputs = maps:get(<<"output">>, Data),
        iolist_to_binary(lists:flatmap(fun output_parts/1, Outputs))
    end);
output_text(_) ->
    error_value(invalid_argument).

output_parts(#{<<"type">> := <<"message">>, <<"content">> := Content}) ->
    lists:flatmap(
        fun
            (#{<<"type">> := <<"output_text">>, <<"text">> := null}) ->
                [];
            (#{<<"type">> := <<"output_text">>, <<"text">> := Text}) when is_binary(Text) ->
                [Text];
            (#{<<"type">> := <<"output_text">>}) ->
                throw(invalid_response);
            (#{<<"type">> := _}) ->
                [];
            (_) ->
                throw(invalid_response)
        end,
        Content
    );
output_parts(#{<<"type">> := Type}) when Type =/= <<"message">> ->
    [];
output_parts(_) ->
    throw(invalid_response).

chat_options(Map, Json) when is_map(Map) ->
    Mode = maps:get(mode, Map, native),
    case (Json andalso maps:is_key(mode, Map)) orelse not lists:member(Mode, [native, json]) of
        true -> throw(unsupported_option);
        false -> (options(maps:remove(mode, Map), Json))#{json_mode => Json orelse Mode =:= json}
    end;
chat_options(_, _) ->
    throw(invalid_argument).

chat_json_fields(Map) when is_map(Map) ->
    maps:map(
        fun(K, V) ->
            case K =:= <<"parsed">> orelse K =:= <<"parsed_arguments">> of
                true -> chat_json_value(V);
                false -> chat_json_fields(V)
            end
        end,
        Map
    );
chat_json_fields(List) when is_list(List) ->
    [chat_json_fields(V) || V <- List];
chat_json_fields(V) ->
    V.

chat_json_value(V) when
    V =:= json_nan; V =:= json_positive_infinity; V =:= json_negative_infinity
->
    null;
chat_json_value(V) when is_map(V) ->
    maps:map(
        fun(_, X) ->
            chat_json_value(X)
        end,
        V
    );
chat_json_value(V) when is_list(V) ->
    [chat_json_value(X) || X <- V];
chat_json_value(V) ->
    V.

options(Map, Json) when is_map(Map) ->
    Defaults = #{
        use_api_names => true,
        exclude_unset => true,
        exclude_defaults => false,
        exclude_null => false
    },
    maps:foreach(
        fun(K, V) ->
            case {K, Json} of
                {indent, true} ->
                    true = (V =:= compact orelse (is_integer(V) andalso V >= 0));
                _ ->
                    case maps:is_key(K, Defaults) of
                        true -> true = is_boolean(V);
                        false -> throw(unsupported_option)
                    end
            end
        end,
        Map
    ),
    maps:merge(Defaults, maps:remove(indent, Map));
options(_, _) ->
    throw(invalid_argument).

model(Data, Type, Opts) when ?RESOURCE_MODE(Type), is_map(Data) ->
    model_resource(Data, Type, Opts);
model(Data, chat_completion_store_message, Opts) when is_map(Data) ->
    model(
        Data,
        {chat, <<"types.chat.chat_completion_store_message:ChatCompletionStoreMessage">>},
        Opts#{unchecked => true}
    );
model(#{<<"type">> := <<"message">>} = Data, response_item, Opts) ->
    Type =
        case input_message_variant(Data) of
            true ->
                {chat, <<"types.responses.response_input_message_item:ResponseInputMessageItem">>};
            false ->
                {chat, <<"types.responses.response_output_message:ResponseOutputMessage">>}
        end,
    model(Data, Type, Opts#{unchecked => model_unchecked(Data, Type)});
model(Data, response_item, Opts) when is_map(Data) ->
    child(Data, response_item_type(), Opts);
model(Original, Type, Opts) when is_map(Original) ->
    Data =
        case maps:find(unchecked, Opts) of
            {ok, false} ->
                case checked_model(Original, Type) of
                    {ok, V} -> V;
                    error -> Original
                end;
            {ok, true} ->
                loose_unions(Original, Type);
            error ->
                Original
        end,
    Fields =
        case Type of
            stream_event -> event_fields(maps:get(<<"type">>, Data, <<>>));
            chat_event -> chat_event_fields(maps:get(<<"type">>, Data, <<>>));
            _ -> fields(Type)
        end,
    Names = lists:flatmap(
        fun({Wire, Name, _, _}) ->
            case {Wire =/= Name, maps:find(unchecked, Opts), maps:is_key(Wire, Data)} of
                {true, {ok, true}, _} -> [Name];
                {true, {ok, false}, _} -> [Wire];
                {_, _, true} -> [Wire];
                _ -> [Wire, Name]
            end
        end,
        Fields
    ),
    Extras = maps:filter(
        fun(K, V) ->
            %% API-name output must retain a literal model-name key as an extra.
            %% Keep the existing wire-field and named-view precedence unchanged.
            ModelNameExtra =
                maps:get(use_api_names, Opts) andalso
                    lists:keymember(K, 2, Fields) andalso not lists:keymember(K, 1, Fields),
            (not lists:member(K, Names) orelse ModelNameExtra) andalso not exclude_null(V, Opts)
        end,
        Original
    ),
    Known = lists:foldl(
        fun(Field, Acc) ->
            field(Field, Data, Opts#{field_model => Type}, Acc)
        end,
        #{},
        Fields
    ),
    %% Model extras win collisions after aliases are selected for serialization.
    maps:merge(Known, Extras);
model(Data, _, _) ->
    Data.

-doc false.
-spec is_media_mode(atom() | tuple()) -> boolean().
is_media_mode({raw, M}) ->
    is_media_mode(M);
is_media_mode(M) ->
    lists:member(M, [
        media_bytes,
        transcription,
        transcription_verbose,
        transcription_diarized,
        translation,
        translation_verbose,
        voice,
        voice_deleted,
        voice_consent,
        voice_consent_deleted,
        images_response,
        upload,
        upload_part,
        video,
        video_delete_response,
        video_create_character_response,
        video_get_character_response,
        transcription_event,
        image_gen_event,
        image_edit_event
    ]).

model_resource(Data, Mode, Opts) ->
    Key =
        case Mode of
            embedding_response ->
                <<"types.create_embedding_response:CreateEmbeddingResponse">>;
            embedding_response_explicit ->
                <<"types.create_embedding_response:CreateEmbeddingResponse">>;
            file_object ->
                <<"types.file_object:FileObject">>;
            file_deleted ->
                <<"types.file_deleted:FileDeleted">>;
            model ->
                <<"types.model:Model">>;
            model_deleted ->
                <<"types.model_deleted:ModelDeleted">>;
            moderation_response ->
                <<"types.moderation_create_response:ModerationCreateResponse">>;
            _ ->
                media_type(Mode)
        end,
    Type =
        case Key of
            K when is_binary(K) -> {chat, K};
            Descriptor -> Descriptor
        end,
    %% These are direct model casts, not a union validation/selection branch.
    case Type of
        {chat_union, Types} ->
            Selected =
                case lists:keyfind(maps:get(<<"type">>, Data, undefined), 1, Types) of
                    {_, Choice} ->
                        Choice;
                    false ->
                        {_, First} = hd(Types),
                        First
                end,
            model(Data, Selected, Opts#{
                unchecked => model_unchecked(Data, Selected), resource_model => true
            });
        _ ->
            model(Data, Type, Opts#{unchecked => true, resource_model => true})
    end.

media_type(batch) ->
    {chat, <<"types.batch:Batch">>};
media_type(grader_run_response) ->
    {chat, <<"types.fine_tuning.alpha.grader_run_response:GraderRunResponse">>};
media_type(grader_validate_response) ->
    {chat, <<"types.fine_tuning.alpha.grader_validate_response:GraderValidateResponse">>};
media_type(permission_create_response) ->
    {chat, <<"types.fine_tuning.checkpoints.permission_create_response:PermissionCreateResponse">>};
media_type(permission_retrieve_response) ->
    {chat,
        <<"types.fine_tuning.checkpoints.permission_retrieve_response:PermissionRetrieveResponse">>};
media_type(permission_list_response) ->
    {chat, <<"types.fine_tuning.checkpoints.permission_list_response:PermissionListResponse">>};
media_type(permission_delete_response) ->
    {chat, <<"types.fine_tuning.checkpoints.permission_delete_response:PermissionDeleteResponse">>};
media_type(fine_tuning_job) ->
    {chat, <<"types.fine_tuning.fine_tuning_job:FineTuningJob">>};
media_type(fine_tuning_job_event) ->
    {chat, <<"types.fine_tuning.fine_tuning_job_event:FineTuningJobEvent">>};
media_type(fine_tuning_job_checkpoint) ->
    {chat, <<"types.fine_tuning.jobs.fine_tuning_job_checkpoint:FineTuningJobCheckpoint">>};
media_type(vector_store) ->
    {chat, <<"types.vector_store:VectorStore">>};
media_type(vector_store_deleted) ->
    {chat, <<"types.vector_store_deleted:VectorStoreDeleted">>};
media_type(vector_store_search_response) ->
    {chat, <<"types.vector_store_search_response:VectorStoreSearchResponse">>};
media_type(vector_store_file) ->
    {chat, <<"types.vector_stores.vector_store_file:VectorStoreFile">>};
media_type(vector_store_file_deleted) ->
    {chat, <<"types.vector_stores.vector_store_file_deleted:VectorStoreFileDeleted">>};
media_type(file_content_response) ->
    {chat, <<"types.vector_stores.file_content_response:FileContentResponse">>};
media_type(vector_store_file_batch) ->
    {chat, <<"types.vector_stores.vector_store_file_batch:VectorStoreFileBatch">>};
media_type(transcription) ->
    {chat, <<"types.audio.transcription:Transcription">>};
media_type(transcription_verbose) ->
    {chat, <<"types.audio.transcription_verbose:TranscriptionVerbose">>};
media_type(transcription_diarized) ->
    {chat, <<"types.audio.transcription_diarized:TranscriptionDiarized">>};
media_type(translation) ->
    {chat, <<"types.audio.translation:Translation">>};
media_type(translation_verbose) ->
    {chat, <<"types.audio.translation_verbose:TranslationVerbose">>};
media_type(voice_consent) ->
    {chat, <<"types.audio.voice_consent:VoiceConsent">>};
media_type(voice_consent_deleted) ->
    {chat, <<"types.audio.voice_consent_deleted:VoiceConsentDeleted">>};
media_type(voice) ->
    {chat, <<"types.audio.voice:Voice">>};
media_type(voice_deleted) ->
    {chat, <<"types.audio.voice_deleted:VoiceDeleted">>};
media_type(images_response) ->
    {chat, <<"types.images_response:ImagesResponse">>};
media_type(upload) ->
    {chat, <<"types.upload:Upload">>};
media_type(upload_part) ->
    {chat, <<"types.uploads.upload_part:UploadPart">>};
media_type(video) ->
    {chat, <<"types.video:Video">>};
media_type(video_delete_response) ->
    {chat, <<"types.video_delete_response:VideoDeleteResponse">>};
media_type(video_create_character_response) ->
    {chat, <<"types.video_create_character_response:VideoCreateCharacterResponse">>};
media_type(video_get_character_response) ->
    {chat, <<"types.video_get_character_response:VideoGetCharacterResponse">>};
media_type(transcription_event) ->
    {chat_union, [
        {<<"transcript.text.segment">>,
            {chat,
                <<"types.audio.transcription_text_segment_event:TranscriptionTextSegmentEvent">>}},
        {<<"transcript.text.delta">>,
            {chat, <<"types.audio.transcription_text_delta_event:TranscriptionTextDeltaEvent">>}},
        {<<"transcript.text.done">>,
            {chat, <<"types.audio.transcription_text_done_event:TranscriptionTextDoneEvent">>}}
    ]};
media_type(image_gen_event) ->
    {chat_union, [
        {<<"image_generation.partial_image">>,
            {chat, <<"types.image_gen_partial_image_event:ImageGenPartialImageEvent">>}},
        {<<"image_generation.completed">>,
            {chat, <<"types.image_gen_completed_event:ImageGenCompletedEvent">>}}
    ]};
media_type(image_edit_event) ->
    {chat_union, [
        {<<"image_edit.partial_image">>,
            {chat, <<"types.image_edit_partial_image_event:ImageEditPartialImageEvent">>}},
        {<<"image_edit.completed">>,
            {chat, <<"types.image_edit_completed_event:ImageEditCompletedEvent">>}}
    ]}.

field({Wire, Name, Default, Child}, Data, Opts, Acc) ->
    Found =
        case maps:find(Wire, Data) of
            error when Wire =/= Name ->
                case maps:find(unchecked, Opts) =:= {ok, false} andalso maps:is_key(Name, Data) of
                    true -> {ok, null};
                    false -> error
                end;
            PresentValue ->
                PresentValue
        end,
    Present =
        case {Found, maps:get(exclude_unset, Opts), Default} of
            {error, false, _} -> {ok, null};
            _ -> Found
        end,
    case Present of
        error ->
            Acc;
        {ok, V} ->
            Drop =
                exclude_null(V, Opts) orelse
                    (maps:get(exclude_defaults, Opts) andalso Default =:= null andalso V =:= null),
            case Drop of
                true ->
                    Acc;
                false ->
                    Key =
                        case maps:get(use_api_names, Opts) of
                            true -> Wire;
                            false -> Name
                        end,
                    Projected = child(V, Child, maps:remove(field_model, Opts)),
                    Value =
                        case maps:get(json_mode, Opts, false) of
                            true ->
                                json_scalar_projection(
                                    Projected,
                                    proplists:get_value(
                                        Wire, checks(maps:get(field_model, Opts, undefined)), any
                                    )
                                );
                            false ->
                                Projected
                        end,
                    Acc#{Key => Value}
            end
    end.

exclude_null(V, Opts) ->
    V =:= null andalso maps:get(exclude_null, Opts).

%% Finite list-model checks choose the reference's checked/loose alias path.
%% Invalid API data is retained, not rejected as an application schema error.
model_unchecked(Data, Type) when is_map(Data) ->
    case checks(Type) of
        [] ->
            lists:any(
                fun({Wire, _, Default, Child}) ->
                    case maps:find(Wire, Data) of
                        error -> Default =:= required;
                        {ok, null} -> Default =:= required;
                        {ok, V} -> child_unchecked(V, Child)
                    end
                end,
                fields(Type)
            );
        _ ->
            checked_model(Data, Type) =:= error
    end;
model_unchecked(_, _) ->
    true.

checked_model(Data, Type) when is_map(Data) ->
    lists:foldl(
        fun
            (_, error) ->
                error;
            ({Wire, _, Default, _}, {ok, Acc}) ->
                case maps:find(Wire, Data) of
                    error when Default =:= required -> error;
                    error ->
                        {ok, Acc};
                    {ok, V} ->
                        Rule = proplists:get_value(Wire, checks(Type), any),
                        case checked_value(V, Rule) of
                            {ok, Checked} -> {ok, Acc#{Wire => Checked}};
                            error -> error
                        end
                end
        end,
        {ok, Data},
        fields(Type)
    );
checked_model(_, _) ->
    error.

loose_unions(Data, Type) ->
    lists:foldl(
        fun
            ({Wire, {one_of, _} = Rule}, Acc) ->
                case maps:find(Wire, Acc) of
                    {ok, V} ->
                        Acc#{Wire := loose_value(V, Rule)};
                    error ->
                        Acc
                end;
            (_, Acc) ->
                Acc
        end,
        Data,
        checks(Type)
    ).

checked_value(V, any) ->
    {ok, V};
checked_value(null, null) ->
    {ok, null};
checked_value(V, string) when is_binary(V) ->
    {ok, V};
checked_value(V, {enum, Values}) ->
    case lists:member(V, Values) of
        true -> {ok, V};
        false -> error
    end;
checked_value(V, boolean) when is_boolean(V) ->
    {ok, V};
checked_value(V, boolean) when V == 0 ->
    {ok, false};
checked_value(V, boolean) when V == 1 ->
    {ok, true};
checked_value(V, boolean) when is_binary(V) ->
    case string:lowercase(V) of
        B when
            B =:= <<"0">>;
            B =:= <<"false">>;
            B =:= <<"f">>;
            B =:= <<"off">>;
            B =:= <<"n">>;
            B =:= <<"no">>
        ->
            {ok, false};
        B when
            B =:= <<"1">>;
            B =:= <<"true">>;
            B =:= <<"t">>;
            B =:= <<"on">>;
            B =:= <<"y">>;
            B =:= <<"yes">>
        ->
            {ok, true};
        _ ->
            error
    end;
checked_value(V, integer) when is_integer(V) ->
    {ok, V};
checked_value(V, integer) when is_float(V), trunc(V) == V ->
    {ok, trunc(V)};
checked_value(true, integer) ->
    {ok, 1};
checked_value(false, integer) ->
    {ok, 0};
checked_value(V, integer) when is_binary(V) ->
    try
        {ok, binary_to_integer(string:trim(V))}
    catch
        error:badarg -> error
    end;
checked_value(V, number) when is_float(V) ->
    {ok, V};
checked_value(V, number) when is_integer(V) ->
    try
        {ok, float(V)}
    catch
        error:badarg -> error
    end;
checked_value(true, number) ->
    {ok, 1.0};
checked_value(false, number) ->
    {ok, 0.0};
checked_value(V, number) when is_binary(V) ->
    try
        {ok, binary_to_float(string:trim(V))}
    catch
        error:badarg ->
            case checked_value(V, integer) of
                {ok, I} ->
                    try
                        {ok, float(I)}
                    catch
                        error:badarg -> error
                    end;
                error ->
                    error
            end
    end;
checked_value(V, {model, Name}) ->
    checked_model(V, {chat, Name});
checked_value(V, {array, Rule}) when is_list(V) ->
    checked_array(V, Rule, []);
checked_value(V, {object, Rule}) when is_map(V) ->
    maps:fold(
        fun
            (_, _, error) ->
                error;
            (K, X, {ok, A}) ->
                case checked_value(X, Rule) of
                    {ok, N} -> {ok, A#{K => N}};
                    error -> error
                end
        end,
        {ok, #{}},
        V
    );
checked_value(V, object) when is_map(V) ->
    {ok, V};
checked_value(V, {one_of, Rules}) ->
    %% Prefer a branch matching the JSON value's original kind before coercion.
    %% This is scoped to the finite list-model descriptors, including containers.
    Eligible =
        case lists:member(any, Rules) of
            true -> [R || R <- Rules, strict_alternative(V, R)];
            false -> Rules
        end,
    case checked_alternative(V, [R || R <- Eligible, original_kind(V, R)]) of
        error -> checked_alternative(V, Eligible);
        Result -> Result
    end;
checked_value(_, _) ->
    error.

checked_alternative(_, []) ->
    error;
checked_alternative(V, [Rule | Rest]) ->
    case checked_value(V, Rule) of
        error -> checked_alternative(V, Rest);
        Result -> Result
    end.

original_kind(null, null) ->
    true;
original_kind(V, string) ->
    is_binary(V);
original_kind(V, boolean) ->
    is_boolean(V);
original_kind(V, integer) ->
    is_integer(V);
original_kind(V, number) ->
    is_float(V);
original_kind(V, {enum, Values}) ->
    lists:member(V, Values);
original_kind(V, {one_of, Rules}) ->
    lists:any(
        fun(R) ->
            original_kind(V, R)
        end,
        Rules
    );
original_kind(V, {array, Rule}) when is_list(V) ->
    lists:all(
        fun(X) ->
            original_kind(X, Rule)
        end,
        V
    );
original_kind(V, {object, Rule}) when is_map(V) ->
    lists:all(
        fun(X) ->
            original_kind(X, Rule)
        end,
        maps:values(V)
    );
original_kind(_, _) ->
    false.

loose_value(V, {one_of, Rules} = Rule) ->
    case checked_value(V, Rule) of
        {ok, N} ->
            N;
        error ->
            case Rules of
                [First | _] -> loose_value(V, First);
                [] -> V
            end
    end;
loose_value(V, {object, Rule}) when is_map(V) ->
    maps:map(
        fun(_, X) ->
            loose_value(X, Rule)
        end,
        V
    );
loose_value(V, {array, Rule}) when is_list(V) ->
    [loose_value(X, Rule) || X <- V];
loose_value(V, number) ->
    child(V, chat_float, #{});
loose_value(V, _) ->
    V.

%% JSON serialization of a non-strict scalar container can still use its float
%% descriptor after union validation failed. Other data is not revalidated.
json_scalar_projection(V, number) when is_integer(V) ->
    child(V, chat_float, #{});
json_scalar_projection(V, number) when is_boolean(V) ->
    child(V, chat_float, #{});
json_scalar_projection(V, {array, Rule}) when is_list(V) ->
    [json_scalar_projection(X, Rule) || X <- V];
json_scalar_projection(V, {object, Rule}) when is_map(V) ->
    maps:map(
        fun(_, X) ->
            json_scalar_projection(X, Rule)
        end,
        V
    );
json_scalar_projection(V, {one_of, Rules}) ->
    Exact = [R || R <- Rules, original_kind(V, R)],
    Matches =
        case Exact of
            [] -> [R || R <- Rules, projection_kind(V, R)];
            _ -> Exact
        end,
    case Matches of
        [Rule | _] -> json_scalar_projection(V, Rule);
        [] -> V
    end;
json_scalar_projection(V, _) ->
    V.

projection_kind(V, number) ->
    is_number(V) orelse is_boolean(V);
projection_kind(V, {array, _}) ->
    is_list(V);
projection_kind(V, {object, _}) ->
    is_map(V);
projection_kind(V, {one_of, Rules}) ->
    lists:any(
        fun(R) ->
            projection_kind(V, R)
        end,
        Rules
    );
projection_kind(V, Rule) ->
    original_kind(V, Rule).

strict_scalar(V, number) ->
    is_number(V);
strict_scalar(V, {array, Rule}) when is_list(V) ->
    lists:all(
        fun(X) ->
            strict_scalar(X, Rule)
        end,
        V
    );
strict_scalar(V, {object, Rule}) when is_map(V) ->
    lists:all(
        fun(X) ->
            strict_scalar(X, Rule)
        end,
        maps:values(V)
    );
strict_scalar(V, {one_of, Rules}) ->
    lists:any(
        fun(R) ->
            strict_scalar(V, R)
        end,
        Rules
    );
strict_scalar(V, Rule) ->
    original_kind(V, Rule).

strict_alternative(V, {model, Name}) when is_map(V) ->
    strict_model_fields(V, {chat, Name});
strict_alternative(_, {model, _}) ->
    false;
strict_alternative(_, _) ->
    true.

strict_model_fields(V, Type) ->
    lists:all(
        fun({Wire, Rule}) ->
            case maps:find(Wire, V) of
                {ok, X} -> strict_scalar(X, Rule);
                error -> true
            end
        end,
        checks(Type)
    ).

checked_array([], _, Acc) ->
    {ok, lists:reverse(Acc)};
checked_array([V | Rest], Rule, Acc) ->
    case checked_value(V, Rule) of
        {ok, N} -> checked_array(Rest, Rule, [N | Acc]);
        error -> error
    end.

child_unchecked(null, _) ->
    false;
child_unchecked(V, {chat, _} = Type) ->
    model_unchecked(V, Type);
child_unchecked(V, {chat_union, Types}) when is_map(V) ->
    case lists:keyfind(maps:get(<<"type">>, V, undefined), 1, Types) of
        {_, Type} -> model_unchecked(V, Type);
        false -> true
    end;
child_unchecked(V, {list, Type}) when is_list(V) ->
    lists:any(
        fun(X) ->
            child_unchecked(X, Type)
        end,
        V
    );
child_unchecked(V, {grader_content, _}) when is_list(V) ->
    child_unchecked(V, {list, {chat_union, ?GRADER_ARRAY_TYPES}});
child_unchecked(V, {grader_content, Types}) ->
    child_unchecked(V, {chat_union, Types});
child_unchecked(V, {json_union, Types}) when is_list(V) ->
    case [T || {list, _} = T <- Types] of
        [Type | _] -> child_unchecked(V, Type);
        [] -> false
    end;
child_unchecked(_, _) ->
    false.

%% The two ResponseItem message alternatives share a discriminator. The
%% reference selects valid input messages first, then falls back to output.
input_message_variant(Data) ->
    checked_model(
        Data, {chat, <<"types.responses.response_input_message_item:ResponseInputMessageItem">>}
    ) =/= error.

-spec child(openai_request:json_value(), descriptor(), options()) -> openai_request:json_value().
child(null, _, _) ->
    null;
child(true, chat_float, _) ->
    1.0;
child(false, chat_float, _) ->
    0.0;
child(V, chat_float, _) when is_integer(V) ->
    try float(V) of
        F when F == V -> F;
        _ -> V
    catch
        error:badarg -> V
    end;
child(V, chat_float, _) ->
    V;
child(V, chat_parsed, Opts) ->
    case maps:get(json_mode, Opts, false) of
        true -> chat_json_value(V);
        false -> V
    end;
child(V, {model_or_raw, Type}, Opts) when is_map(V) ->
    %% Any wins over a model requiring lax scalar conversions. An int accepted
    %% by a float field is still strict-compatible; bool-to-float is not.
    Strict = strict_model_fields(V, Type),
    case {Strict, checked_model(V, Type)} of
        {true, {ok, Checked}} -> model(Checked, Type, Opts#{unchecked => false});
        _ -> V
    end;
child(V, {model_or_raw, _}, _) ->
    V;
child(V, {json_union, Types}, Opts) when is_list(V) ->
    case [T || {list, _} = T <- Types] of
        [Type | _] -> child(V, Type, Opts);
        [] -> V
    end;
child(V, {json_union, _}, _) ->
    V;
child(V, {grader_content, _}, Opts) when is_list(V) ->
    child(V, {list, {chat_union, ?GRADER_ARRAY_TYPES}}, Opts);
child(V, {grader_content, Types}, Opts) ->
    child(V, {chat_union, Types}, Opts);
child(#{<<"type">> := Tag} = V, {chat_union, Types}, Opts) ->
    case lists:keyfind(Tag, 1, Types) of
        {_, Type} ->
            model(V, Type, Opts#{unchecked => model_unchecked(V, Type)});
        false ->
            [{_, First} | _] = Types,
            model(V, First, Opts#{unchecked => true})
    end;
child(V, {chat_union, [{_, Type} | _]}, Opts) when is_map(V) ->
    model(V, Type, Opts#{unchecked => true});
child(V, {chat_union, _}, _) ->
    V;
child(Values, {chat, _} = Type, #{resource_model := true} = Opts) when is_list(Values) ->
    %% The finite direct-model graph also constructs model entries supplied as
    %% a list in a nominally singular model field, retaining scalar entries.
    [model(V, Type, Opts) || V <- Values];
child(V, raw, _) ->
    V;
child([], opaque, _) ->
    [];
child(V, opaque, _) when not is_map(V), not is_list(V) ->
    V;
child(V, opaque, Opts) ->
    case Opts =:= options(#{}, false) of
        true -> V;
        false -> throw(unsupported_option)
    end;
child(V, {list, Type}, Opts) when is_list(V) ->
    [child(X, Type, Opts) || X <- V];
child(#{<<"type">> := <<"compaction">>} = V, compact_output, Opts) ->
    model(V, compaction_item, Opts);
child(
    #{<<"type">> := <<"message">>, <<"role">> := <<"assistant">>} = V,
    compact_output,
    Opts
) ->
    model(V, message, Opts);
child(V, compact_output, Opts) ->
    child(V, opaque, Opts);
child(#{<<"type">> := <<"message">>} = V, output, Opts) ->
    model(V, message, Opts);
child(#{<<"type">> := <<"output_text">>} = V, content, Opts) ->
    model(V, output_text, Opts);
child(#{<<"type">> := <<"refusal">>} = V, content, Opts) ->
    model(V, refusal, Opts);
child(#{<<"type">> := <<"json_schema">>} = V, format, Opts) ->
    model(V, json_schema, Opts);
child(#{<<"type">> := Type} = V, format, Opts) when
    Type =:= <<"text">>; Type =:= <<"json_object">>
->
    model(V, format, Opts);
child(V, Type, Opts) when Type =:= output; Type =:= content; Type =:= format ->
    child(V, opaque, Opts);
child(V, {list, _}, _) ->
    V;
child(V, Type, Opts) ->
    model(V, Type, Opts).

checks({chat, <<"types.chat.chat_completion_audio:ChatCompletionAudio">>}) ->
    [
        {<<"id">>, string},
        {<<"data">>, string},
        {<<"expires_at">>, integer},
        {<<"transcript">>, string}
    ];
checks({chat, <<"types.chat.chat_completion_content_part_image:ChatCompletionContentPartImage">>}) ->
    [
        {<<"image_url">>, {model, <<"types.chat.chat_completion_content_part_image:ImageURL">>}},
        {<<"type">>, {enum, [<<"image_url">>]}},
        {<<"prompt_cache_breakpoint">>,
            {one_of, [
                {model, <<"types.chat.chat_completion_content_part_image:PromptCacheBreakpoint">>},
                null
            ]}}
    ];
checks({chat, <<"types.chat.chat_completion_content_part_image:ImageURL">>}) ->
    [
        {<<"url">>, string},
        {<<"detail">>,
            {one_of, [{enum, [<<"auto">>, <<"low">>, <<"high">>, <<"original">>]}, null]}}
    ];
checks({chat, <<"types.chat.chat_completion_content_part_image:PromptCacheBreakpoint">>}) ->
    [
        {<<"mode">>, {enum, [<<"explicit">>]}},
        {<<"ttl">>, {one_of, [{enum, [<<"30m">>, <<"12h">>]}, null]}}
    ];
checks({chat, <<"types.chat.chat_completion_content_part_text:ChatCompletionContentPartText">>}) ->
    [
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"text">>]}},
        {<<"prompt_cache_breakpoint">>,
            {one_of, [
                {model, <<"types.chat.chat_completion_content_part_text:PromptCacheBreakpoint">>},
                null
            ]}}
    ];
checks({chat, <<"types.chat.chat_completion_content_part_text:PromptCacheBreakpoint">>}) ->
    [
        {<<"mode">>, {enum, [<<"explicit">>]}},
        {<<"ttl">>, {one_of, [{enum, [<<"30m">>, <<"12h">>]}, null]}}
    ];
checks({chat, <<"types.chat.chat_completion_message:Annotation">>}) ->
    [
        {<<"type">>, {enum, [<<"url_citation">>]}},
        {<<"url_citation">>,
            {model, <<"types.chat.chat_completion_message:AnnotationURLCitation">>}}
    ];
checks({chat, <<"types.chat.chat_completion_message:AnnotationURLCitation">>}) ->
    [
        {<<"end_index">>, integer},
        {<<"start_index">>, integer},
        {<<"title">>, string},
        {<<"url">>, string}
    ];
checks({chat, <<"types.chat.chat_completion_message:FunctionCall">>}) ->
    [
        {<<"arguments">>, string},
        {<<"name">>, string}
    ];
checks(
    {chat,
        <<"types.chat.chat_completion_message_custom_tool_call:ChatCompletionMessageCustomToolCall">>}
) ->
    [
        {<<"id">>, string},
        {<<"custom">>, {model, <<"types.chat.chat_completion_message_custom_tool_call:Custom">>}},
        {<<"type">>, {enum, [<<"custom">>]}}
    ];
checks({chat, <<"types.chat.chat_completion_message_custom_tool_call:Custom">>}) ->
    [
        {<<"input">>, string},
        {<<"name">>, string}
    ];
checks(
    {chat,
        <<"types.chat.chat_completion_message_function_tool_call:ChatCompletionMessageFunctionToolCall">>}
) ->
    [
        {<<"id">>, string},
        {<<"function">>,
            {model, <<"types.chat.chat_completion_message_function_tool_call:Function">>}},
        {<<"type">>, {enum, [<<"function">>]}}
    ];
checks({chat, <<"types.chat.chat_completion_message_function_tool_call:Function">>}) ->
    [
        {<<"arguments">>, string},
        {<<"name">>, string}
    ];
checks({chat, <<"types.chat.chat_completion_store_message:ChatCompletionStoreMessage">>}) ->
    [
        {<<"content">>, {one_of, [string, null]}},
        {<<"refusal">>, {one_of, [string, null]}},
        {<<"role">>, {enum, [<<"assistant">>]}},
        {<<"annotations">>,
            {one_of, [{array, {model, <<"types.chat.chat_completion_message:Annotation">>}}, null]}},
        {<<"audio">>,
            {one_of, [{model, <<"types.chat.chat_completion_audio:ChatCompletionAudio">>}, null]}},
        {<<"function_call">>,
            {one_of, [{model, <<"types.chat.chat_completion_message:FunctionCall">>}, null]}},
        {<<"tool_calls">>,
            {one_of, [
                {array,
                    {one_of, [
                        {model,
                            <<"types.chat.chat_completion_message_function_tool_call:ChatCompletionMessageFunctionToolCall">>},
                        {model,
                            <<"types.chat.chat_completion_message_custom_tool_call:ChatCompletionMessageCustomToolCall">>}
                    ]}},
                null
            ]}},
        {<<"id">>, string},
        {<<"content_parts">>,
            {one_of, [
                {array,
                    {one_of, [
                        {model,
                            <<"types.chat.chat_completion_content_part_text:ChatCompletionContentPartText">>},
                        {model,
                            <<"types.chat.chat_completion_content_part_image:ChatCompletionContentPartImage">>}
                    ]}},
                null
            ]}}
    ];
checks({chat, <<"types.responses.apply_patch_tool:ApplyPatchTool">>}) ->
    [
        {<<"type">>, {enum, [<<"apply_patch">>]}},
        {<<"allowed_callers">>,
            {one_of, [{array, {enum, [<<"direct">>, <<"programmatic">>]}}, null]}}
    ];
checks({chat, <<"types.responses.computer_action:Click">>}) ->
    [
        {<<"button">>, {enum, [<<"left">>, <<"right">>, <<"wheel">>, <<"back">>, <<"forward">>]}},
        {<<"type">>, {enum, [<<"click">>]}},
        {<<"x">>, integer},
        {<<"y">>, integer},
        {<<"keys">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.computer_action:DoubleClick">>}) ->
    [
        {<<"keys">>, {one_of, [{array, string}, null]}},
        {<<"type">>, {enum, [<<"double_click">>]}},
        {<<"x">>, integer},
        {<<"y">>, integer}
    ];
checks({chat, <<"types.responses.computer_action:Drag">>}) ->
    [
        {<<"path">>, {array, {model, <<"types.responses.computer_action:DragPath">>}}},
        {<<"type">>, {enum, [<<"drag">>]}},
        {<<"keys">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.computer_action:DragPath">>}) ->
    [
        {<<"x">>, integer},
        {<<"y">>, integer}
    ];
checks({chat, <<"types.responses.computer_action:Keypress">>}) ->
    [
        {<<"keys">>, {array, string}},
        {<<"type">>, {enum, [<<"keypress">>]}}
    ];
checks({chat, <<"types.responses.computer_action:Move">>}) ->
    [
        {<<"type">>, {enum, [<<"move">>]}},
        {<<"x">>, integer},
        {<<"y">>, integer},
        {<<"keys">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.computer_action:Screenshot">>}) ->
    [
        {<<"type">>, {enum, [<<"screenshot">>]}}
    ];
checks({chat, <<"types.responses.computer_action:Scroll">>}) ->
    [
        {<<"scroll_x">>, integer},
        {<<"scroll_y">>, integer},
        {<<"type">>, {enum, [<<"scroll">>]}},
        {<<"x">>, integer},
        {<<"y">>, integer},
        {<<"keys">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.computer_action:Type">>}) ->
    [
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"type">>]}}
    ];
checks({chat, <<"types.responses.computer_action:Wait">>}) ->
    [
        {<<"type">>, {enum, [<<"wait">>]}}
    ];
checks({chat, <<"types.responses.computer_tool:ComputerTool">>}) ->
    [
        {<<"type">>, {enum, [<<"computer">>]}}
    ];
checks({chat, <<"types.responses.computer_use_preview_tool:ComputerUsePreviewTool">>}) ->
    [
        {<<"display_height">>, integer},
        {<<"display_width">>, integer},
        {<<"environment">>,
            {enum, [<<"windows">>, <<"mac">>, <<"linux">>, <<"ubuntu">>, <<"browser">>]}},
        {<<"type">>, {enum, [<<"computer_use_preview">>]}}
    ];
checks({chat, <<"types.responses.container_auto:ContainerAuto">>}) ->
    [
        {<<"type">>, {enum, [<<"container_auto">>]}},
        {<<"file_ids">>, {one_of, [{array, string}, null]}},
        {<<"memory_limit">>, {one_of, [{enum, [<<"1g">>, <<"4g">>, <<"16g">>, <<"64g">>]}, null]}},
        {<<"network_policy">>,
            {one_of, [
                {one_of, [
                    {model,
                        <<"types.responses.container_network_policy_disabled:ContainerNetworkPolicyDisabled">>},
                    {model,
                        <<"types.responses.container_network_policy_allowlist:ContainerNetworkPolicyAllowlist">>}
                ]},
                null
            ]}},
        {<<"skills">>,
            {one_of, [
                {array,
                    {one_of, [
                        {model, <<"types.responses.skill_reference:SkillReference">>},
                        {model, <<"types.responses.inline_skill:InlineSkill">>}
                    ]}},
                null
            ]}}
    ];
checks(
    {chat, <<"types.responses.container_network_policy_allowlist:ContainerNetworkPolicyAllowlist">>}
) ->
    [
        {<<"allowed_domains">>, {array, string}},
        {<<"type">>, {enum, [<<"allowlist">>]}},
        {<<"domain_secrets">>,
            {one_of, [
                {array,
                    {model,
                        <<"types.responses.container_network_policy_domain_secret:ContainerNetworkPolicyDomainSecret">>}},
                null
            ]}}
    ];
checks(
    {chat, <<"types.responses.container_network_policy_disabled:ContainerNetworkPolicyDisabled">>}
) ->
    [
        {<<"type">>, {enum, [<<"disabled">>]}}
    ];
checks(
    {chat,
        <<"types.responses.container_network_policy_domain_secret:ContainerNetworkPolicyDomainSecret">>}
) ->
    [
        {<<"domain">>, string},
        {<<"name">>, string},
        {<<"value">>, string}
    ];
checks({chat, <<"types.responses.container_reference:ContainerReference">>}) ->
    [
        {<<"container_id">>, string},
        {<<"type">>, {enum, [<<"container_reference">>]}}
    ];
checks({chat, <<"types.responses.custom_tool:CustomTool">>}) ->
    [
        {<<"name">>, string},
        {<<"type">>, {enum, [<<"custom">>]}},
        {<<"allowed_callers">>,
            {one_of, [{array, {enum, [<<"direct">>, <<"programmatic">>]}}, null]}},
        {<<"async">>, {one_of, [boolean, null]}},
        {<<"defer_loading">>, {one_of, [boolean, null]}},
        {<<"description">>, {one_of, [string, null]}},
        {<<"format">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.shared.custom_tool_input_format:Text">>},
                    {model, <<"types.shared.custom_tool_input_format:Grammar">>}
                ]},
                null
            ]}}
    ];
checks({chat, <<"types.responses.file_search_tool:FileSearchTool">>}) ->
    [
        {<<"type">>, {enum, [<<"file_search">>]}},
        {<<"vector_store_ids">>, {array, string}},
        {<<"filters">>,
            {one_of, [
                {model, <<"types.shared.comparison_filter:ComparisonFilter">>},
                {model, <<"types.shared.compound_filter:CompoundFilter">>},
                null
            ]}},
        {<<"max_num_results">>, {one_of, [integer, null]}},
        {<<"ranking_options">>,
            {one_of, [{model, <<"types.responses.file_search_tool:RankingOptions">>}, null]}}
    ];
checks({chat, <<"types.responses.file_search_tool:RankingOptions">>}) ->
    [
        {<<"hybrid_search">>,
            {one_of, [
                {model, <<"types.responses.file_search_tool:RankingOptionsHybridSearch">>}, null
            ]}},
        {<<"ranker">>, {one_of, [{enum, [<<"auto">>, <<"default-2024-11-15">>]}, null]}},
        {<<"score_threshold">>, {one_of, [number, null]}}
    ];
checks({chat, <<"types.responses.file_search_tool:RankingOptionsHybridSearch">>}) ->
    [
        {<<"embedding_weight">>, number},
        {<<"text_weight">>, number}
    ];
checks({chat, <<"types.responses.function_shell_tool:FunctionShellTool">>}) ->
    [
        {<<"type">>, {enum, [<<"shell">>]}},
        {<<"allowed_callers">>,
            {one_of, [{array, {enum, [<<"direct">>, <<"programmatic">>]}}, null]}},
        {<<"environment">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.responses.container_auto:ContainerAuto">>},
                    {model, <<"types.responses.local_environment:LocalEnvironment">>},
                    {model, <<"types.responses.container_reference:ContainerReference">>},
                    null
                ]},
                null
            ]}}
    ];
checks({chat, <<"types.responses.function_tool:FunctionTool">>}) ->
    [
        {<<"name">>, string},
        {<<"parameters">>, {one_of, [{object, any}, null]}},
        {<<"strict">>, {one_of, [boolean, null]}},
        {<<"type">>, {enum, [<<"function">>]}},
        {<<"allowed_callers">>,
            {one_of, [{array, {enum, [<<"direct">>, <<"programmatic">>]}}, null]}},
        {<<"async">>, {one_of, [boolean, null]}},
        {<<"defer_loading">>, {one_of, [boolean, null]}},
        {<<"description">>, {one_of, [string, null]}},
        {<<"output_schema">>, {one_of, [{object, any}, null]}}
    ];
checks({chat, <<"types.responses.inline_skill:InlineSkill">>}) ->
    [
        {<<"description">>, string},
        {<<"name">>, string},
        {<<"source">>, {model, <<"types.responses.inline_skill_source:InlineSkillSource">>}},
        {<<"type">>, {enum, [<<"inline">>]}}
    ];
checks({chat, <<"types.responses.inline_skill_source:InlineSkillSource">>}) ->
    [
        {<<"data">>, string},
        {<<"media_type">>, {enum, [<<"application/zip">>]}},
        {<<"type">>, {enum, [<<"base64">>]}}
    ];
checks({chat, <<"types.responses.local_environment:LocalEnvironment">>}) ->
    [
        {<<"type">>, {enum, [<<"local">>]}},
        {<<"skills">>,
            {one_of, [{array, {model, <<"types.responses.local_skill:LocalSkill">>}}, null]}}
    ];
checks({chat, <<"types.responses.local_skill:LocalSkill">>}) ->
    [
        {<<"description">>, string},
        {<<"name">>, string},
        {<<"path">>, string}
    ];
checks({chat, <<"types.responses.mcp_tool_call_error:HTTPError">>}) ->
    [
        {<<"code">>, integer},
        {<<"message">>, string},
        {<<"type">>, {enum, [<<"http_error">>]}}
    ];
checks({chat, <<"types.responses.mcp_tool_call_error:McpProtocolError">>}) ->
    [
        {<<"code">>, integer},
        {<<"message">>, string},
        {<<"type">>, {enum, [<<"mcp_protocol_error">>]}}
    ];
checks({chat, <<"types.responses.mcp_tool_call_error:McpToolExecutionError">>}) ->
    [
        {<<"content">>, any},
        {<<"type">>, {enum, [<<"mcp_tool_execution_error">>]}}
    ];
checks({chat, <<"types.responses.namespace_tool:NamespaceTool">>}) ->
    [
        {<<"description">>, string},
        {<<"name">>, string},
        {<<"tools">>,
            {array,
                {one_of, [
                    {model, <<"types.responses.namespace_tool:ToolFunction">>},
                    {model, <<"types.responses.custom_tool:CustomTool">>}
                ]}}},
        {<<"type">>, {enum, [<<"namespace">>]}}
    ];
checks({chat, <<"types.responses.namespace_tool:ToolFunction">>}) ->
    [
        {<<"name">>, string},
        {<<"type">>, {enum, [<<"function">>]}},
        {<<"allowed_callers">>,
            {one_of, [{array, {enum, [<<"direct">>, <<"programmatic">>]}}, null]}},
        {<<"async">>, {one_of, [boolean, null]}},
        {<<"defer_loading">>, {one_of, [boolean, null]}},
        {<<"description">>, {one_of, [string, null]}},
        {<<"output_schema">>, {one_of, [{object, any}, null]}},
        {<<"parameters">>, {one_of, [any, null]}},
        {<<"strict">>, {one_of, [boolean, null]}}
    ];
checks({chat, <<"types.responses.response_apply_patch_tool_call:CallerDirect">>}) ->
    [
        {<<"type">>, {enum, [<<"direct">>]}}
    ];
checks({chat, <<"types.responses.response_apply_patch_tool_call:CallerProgram">>}) ->
    [
        {<<"caller_id">>, string},
        {<<"type">>, {enum, [<<"program">>]}}
    ];
checks({chat, <<"types.responses.response_apply_patch_tool_call:OperationCreateFile">>}) ->
    [
        {<<"diff">>, string},
        {<<"path">>, string},
        {<<"type">>, {enum, [<<"create_file">>]}}
    ];
checks({chat, <<"types.responses.response_apply_patch_tool_call:OperationDeleteFile">>}) ->
    [
        {<<"path">>, string},
        {<<"type">>, {enum, [<<"delete_file">>]}}
    ];
checks({chat, <<"types.responses.response_apply_patch_tool_call:OperationUpdateFile">>}) ->
    [
        {<<"diff">>, string},
        {<<"path">>, string},
        {<<"type">>, {enum, [<<"update_file">>]}}
    ];
checks({chat, <<"types.responses.response_apply_patch_tool_call:ResponseApplyPatchToolCall">>}) ->
    [
        {<<"id">>, string},
        {<<"call_id">>, string},
        {<<"operation">>,
            {one_of, [
                {model, <<"types.responses.response_apply_patch_tool_call:OperationCreateFile">>},
                {model, <<"types.responses.response_apply_patch_tool_call:OperationDeleteFile">>},
                {model, <<"types.responses.response_apply_patch_tool_call:OperationUpdateFile">>}
            ]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>]}},
        {<<"type">>, {enum, [<<"apply_patch_call">>]}},
        {<<"caller">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.responses.response_apply_patch_tool_call:CallerDirect">>},
                    {model, <<"types.responses.response_apply_patch_tool_call:CallerProgram">>},
                    null
                ]},
                null
            ]}},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_apply_patch_tool_call_output:CallerDirect">>}) ->
    [
        {<<"type">>, {enum, [<<"direct">>]}}
    ];
checks({chat, <<"types.responses.response_apply_patch_tool_call_output:CallerProgram">>}) ->
    [
        {<<"caller_id">>, string},
        {<<"type">>, {enum, [<<"program">>]}}
    ];
checks(
    {chat,
        <<"types.responses.response_apply_patch_tool_call_output:ResponseApplyPatchToolCallOutput">>}
) ->
    [
        {<<"id">>, string},
        {<<"call_id">>, string},
        {<<"status">>, {enum, [<<"completed">>, <<"failed">>]}},
        {<<"type">>, {enum, [<<"apply_patch_call_output">>]}},
        {<<"caller">>,
            {one_of, [
                {one_of, [
                    {model,
                        <<"types.responses.response_apply_patch_tool_call_output:CallerDirect">>},
                    {model,
                        <<"types.responses.response_apply_patch_tool_call_output:CallerProgram">>},
                    null
                ]},
                null
            ]}},
        {<<"created_by">>, {one_of, [string, null]}},
        {<<"output">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_code_interpreter_tool_call:OutputImage">>}) ->
    [
        {<<"type">>, {enum, [<<"image">>]}},
        {<<"url">>, string}
    ];
checks({chat, <<"types.responses.response_code_interpreter_tool_call:OutputLogs">>}) ->
    [
        {<<"logs">>, string},
        {<<"type">>, {enum, [<<"logs">>]}}
    ];
checks(
    {chat,
        <<"types.responses.response_code_interpreter_tool_call:ResponseCodeInterpreterToolCall">>}
) ->
    [
        {<<"id">>, string},
        {<<"code">>, {one_of, [string, null]}},
        {<<"container_id">>, string},
        {<<"outputs">>,
            {one_of, [
                {array,
                    {one_of, [
                        {model,
                            <<"types.responses.response_code_interpreter_tool_call:OutputLogs">>},
                        {model,
                            <<"types.responses.response_code_interpreter_tool_call:OutputImage">>}
                    ]}},
                null
            ]}},
        {<<"status">>,
            {enum, [
                <<"in_progress">>,
                <<"completed">>,
                <<"incomplete">>,
                <<"interpreting">>,
                <<"failed">>
            ]}},
        {<<"type">>, {enum, [<<"code_interpreter_call">>]}}
    ];
checks({chat, <<"types.responses.response_compaction_item:ResponseCompactionItem">>}) ->
    [
        {<<"id">>, string},
        {<<"encrypted_content">>, string},
        {<<"type">>, {enum, [<<"compaction">>]}},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ActionClick">>}) ->
    [
        {<<"button">>, {enum, [<<"left">>, <<"right">>, <<"wheel">>, <<"back">>, <<"forward">>]}},
        {<<"type">>, {enum, [<<"click">>]}},
        {<<"x">>, integer},
        {<<"y">>, integer},
        {<<"keys">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ActionDoubleClick">>}) ->
    [
        {<<"keys">>, {one_of, [{array, string}, null]}},
        {<<"type">>, {enum, [<<"double_click">>]}},
        {<<"x">>, integer},
        {<<"y">>, integer}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ActionDrag">>}) ->
    [
        {<<"path">>,
            {array, {model, <<"types.responses.response_computer_tool_call:ActionDragPath">>}}},
        {<<"type">>, {enum, [<<"drag">>]}},
        {<<"keys">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ActionDragPath">>}) ->
    [
        {<<"x">>, integer},
        {<<"y">>, integer}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ActionKeypress">>}) ->
    [
        {<<"keys">>, {array, string}},
        {<<"type">>, {enum, [<<"keypress">>]}}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ActionMove">>}) ->
    [
        {<<"type">>, {enum, [<<"move">>]}},
        {<<"x">>, integer},
        {<<"y">>, integer},
        {<<"keys">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ActionScreenshot">>}) ->
    [
        {<<"type">>, {enum, [<<"screenshot">>]}}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ActionScroll">>}) ->
    [
        {<<"scroll_x">>, integer},
        {<<"scroll_y">>, integer},
        {<<"type">>, {enum, [<<"scroll">>]}},
        {<<"x">>, integer},
        {<<"y">>, integer},
        {<<"keys">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ActionType">>}) ->
    [
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"type">>]}}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ActionWait">>}) ->
    [
        {<<"type">>, {enum, [<<"wait">>]}}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:PendingSafetyCheck">>}) ->
    [
        {<<"id">>, string},
        {<<"code">>, {one_of, [string, null]}},
        {<<"message">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_computer_tool_call:ResponseComputerToolCall">>}) ->
    [
        {<<"id">>, string},
        {<<"call_id">>, string},
        {<<"pending_safety_checks">>,
            {array, {model, <<"types.responses.response_computer_tool_call:PendingSafetyCheck">>}}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"type">>, {enum, [<<"computer_call">>]}},
        {<<"action">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.responses.response_computer_tool_call:ActionClick">>},
                    {model, <<"types.responses.response_computer_tool_call:ActionDoubleClick">>},
                    {model, <<"types.responses.response_computer_tool_call:ActionDrag">>},
                    {model, <<"types.responses.response_computer_tool_call:ActionKeypress">>},
                    {model, <<"types.responses.response_computer_tool_call:ActionMove">>},
                    {model, <<"types.responses.response_computer_tool_call:ActionScreenshot">>},
                    {model, <<"types.responses.response_computer_tool_call:ActionScroll">>},
                    {model, <<"types.responses.response_computer_tool_call:ActionType">>},
                    {model, <<"types.responses.response_computer_tool_call:ActionWait">>}
                ]},
                null
            ]}},
        {<<"actions">>,
            {one_of, [
                {array,
                    {one_of, [
                        {model, <<"types.responses.computer_action:Click">>},
                        {model, <<"types.responses.computer_action:DoubleClick">>},
                        {model, <<"types.responses.computer_action:Drag">>},
                        {model, <<"types.responses.computer_action:Keypress">>},
                        {model, <<"types.responses.computer_action:Move">>},
                        {model, <<"types.responses.computer_action:Screenshot">>},
                        {model, <<"types.responses.computer_action:Scroll">>},
                        {model, <<"types.responses.computer_action:Type">>},
                        {model, <<"types.responses.computer_action:Wait">>}
                    ]}},
                null
            ]}}
    ];
checks(
    {chat, <<"types.responses.response_computer_tool_call_output_item:AcknowledgedSafetyCheck">>}
) ->
    [
        {<<"id">>, string},
        {<<"code">>, {one_of, [string, null]}},
        {<<"message">>, {one_of, [string, null]}}
    ];
checks(
    {chat,
        <<"types.responses.response_computer_tool_call_output_item:ResponseComputerToolCallOutputItem">>}
) ->
    [
        {<<"id">>, string},
        {<<"call_id">>, string},
        {<<"output">>,
            {model,
                <<"types.responses.response_computer_tool_call_output_screenshot:ResponseComputerToolCallOutputScreenshot">>}},
        {<<"status">>,
            {enum, [<<"completed">>, <<"incomplete">>, <<"failed">>, <<"in_progress">>]}},
        {<<"type">>, {enum, [<<"computer_call_output">>]}},
        {<<"acknowledged_safety_checks">>,
            {one_of, [
                {array,
                    {model,
                        <<"types.responses.response_computer_tool_call_output_item:AcknowledgedSafetyCheck">>}},
                null
            ]}},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks(
    {chat,
        <<"types.responses.response_computer_tool_call_output_screenshot:ResponseComputerToolCallOutputScreenshot">>}
) ->
    [
        {<<"type">>, {enum, [<<"computer_screenshot">>]}},
        {<<"file_id">>, {one_of, [string, null]}},
        {<<"image_url">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_configuration_update_item:Reasoning">>}) ->
    [
        {<<"effort">>,
            {one_of, [
                {enum, [
                    <<"none">>,
                    <<"minimal">>,
                    <<"low">>,
                    <<"medium">>,
                    <<"high">>,
                    <<"xhigh">>,
                    <<"max">>
                ]},
                null
            ]}}
    ];
checks(
    {chat, <<"types.responses.response_configuration_update_item:ResponseConfigurationUpdateItem">>}
) ->
    [
        {<<"id">>, string},
        {<<"type">>, {enum, [<<"configuration_update">>]}},
        {<<"reasoning">>,
            {one_of, [
                {model, <<"types.responses.response_configuration_update_item:Reasoning">>}, null
            ]}},
        {<<"text">>,
            {one_of, [{model, <<"types.responses.response_configuration_update_item:Text">>}, null]}}
    ];
checks({chat, <<"types.responses.response_configuration_update_item:Text">>}) ->
    [
        {<<"format">>,
            {one_of, [
                {model, <<"types.shared.response_format_text:ResponseFormatText">>},
                {model,
                    <<"types.responses.response_format_text_json_schema_config:ResponseFormatTextJSONSchemaConfig">>}
            ]}}
    ];
checks({chat, <<"types.responses.response_container_reference:ResponseContainerReference">>}) ->
    [
        {<<"container_id">>, string},
        {<<"type">>, {enum, [<<"container_reference">>]}}
    ];
checks({chat, <<"types.responses.response_custom_tool_call:CallerDirect">>}) ->
    [
        {<<"type">>, {enum, [<<"direct">>]}}
    ];
checks({chat, <<"types.responses.response_custom_tool_call:CallerProgram">>}) ->
    [
        {<<"caller_id">>, string},
        {<<"type">>, {enum, [<<"program">>]}}
    ];
checks({chat, <<"types.responses.response_custom_tool_call_item:ResponseCustomToolCallItem">>}) ->
    [
        {<<"call_id">>, string},
        {<<"input">>, string},
        {<<"name">>, string},
        {<<"type">>, {enum, [<<"custom_tool_call">>]}},
        {<<"id">>, string},
        {<<"async">>, {one_of, [boolean, null]}},
        {<<"caller">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.responses.response_custom_tool_call:CallerDirect">>},
                    {model, <<"types.responses.response_custom_tool_call:CallerProgram">>},
                    null
                ]},
                null
            ]}},
        {<<"namespace">>, {one_of, [string, null]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_custom_tool_call_output:CallerDirect">>}) ->
    [
        {<<"type">>, {enum, [<<"direct">>]}}
    ];
checks({chat, <<"types.responses.response_custom_tool_call_output:CallerProgram">>}) ->
    [
        {<<"caller_id">>, string},
        {<<"type">>, {enum, [<<"program">>]}}
    ];
checks(
    {chat,
        <<"types.responses.response_custom_tool_call_output_item:ResponseCustomToolCallOutputItem">>}
) ->
    [
        {<<"call_id">>, string},
        {<<"output">>,
            {one_of, [
                string,
                {array,
                    {one_of, [
                        {model, <<"types.responses.response_input_text:ResponseInputText">>},
                        {model, <<"types.responses.response_input_image:ResponseInputImage">>},
                        {model, <<"types.responses.response_input_file:ResponseInputFile">>}
                    ]}}
            ]}},
        {<<"type">>, {enum, [<<"custom_tool_call_output">>]}},
        {<<"id">>, string},
        {<<"caller">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.responses.response_custom_tool_call_output:CallerDirect">>},
                    {model, <<"types.responses.response_custom_tool_call_output:CallerProgram">>},
                    null
                ]},
                null
            ]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_file_search_tool_call:ResponseFileSearchToolCall">>}) ->
    [
        {<<"id">>, string},
        {<<"queries">>, {array, string}},
        {<<"status">>,
            {enum, [
                <<"in_progress">>, <<"searching">>, <<"completed">>, <<"incomplete">>, <<"failed">>
            ]}},
        {<<"type">>, {enum, [<<"file_search_call">>]}},
        {<<"results">>,
            {one_of, [
                {array, {model, <<"types.responses.response_file_search_tool_call:Result">>}}, null
            ]}}
    ];
checks({chat, <<"types.responses.response_file_search_tool_call:Result">>}) ->
    [
        {<<"attributes">>, {one_of, [{object, {one_of, [string, number, boolean]}}, null]}},
        {<<"file_id">>, {one_of, [string, null]}},
        {<<"filename">>, {one_of, [string, null]}},
        {<<"score">>, {one_of, [number, null]}},
        {<<"text">>, {one_of, [string, null]}}
    ];
checks(
    {chat,
        <<"types.responses.response_format_text_json_schema_config:ResponseFormatTextJSONSchemaConfig">>}
) ->
    [
        {<<"name">>, string},
        {<<"schema">>, {object, any}},
        {<<"type">>, {enum, [<<"json_schema">>]}},
        {<<"description">>, {one_of, [string, null]}},
        {<<"strict">>, {one_of, [boolean, null]}}
    ];
checks({chat, <<"types.responses.response_function_shell_tool_call:Action">>}) ->
    [
        {<<"commands">>, {array, string}},
        {<<"max_output_length">>, {one_of, [integer, null]}},
        {<<"timeout_ms">>, {one_of, [integer, null]}}
    ];
checks({chat, <<"types.responses.response_function_shell_tool_call:CallerDirect">>}) ->
    [
        {<<"type">>, {enum, [<<"direct">>]}}
    ];
checks({chat, <<"types.responses.response_function_shell_tool_call:CallerProgram">>}) ->
    [
        {<<"caller_id">>, string},
        {<<"type">>, {enum, [<<"program">>]}}
    ];
checks(
    {chat, <<"types.responses.response_function_shell_tool_call:ResponseFunctionShellToolCall">>}
) ->
    [
        {<<"id">>, string},
        {<<"action">>, {model, <<"types.responses.response_function_shell_tool_call:Action">>}},
        {<<"call_id">>, string},
        {<<"environment">>,
            {one_of, [
                {one_of, [
                    {model,
                        <<"types.responses.response_local_environment:ResponseLocalEnvironment">>},
                    {model,
                        <<"types.responses.response_container_reference:ResponseContainerReference">>},
                    null
                ]},
                null
            ]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"type">>, {enum, [<<"shell_call">>]}},
        {<<"caller">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.responses.response_function_shell_tool_call:CallerDirect">>},
                    {model, <<"types.responses.response_function_shell_tool_call:CallerProgram">>},
                    null
                ]},
                null
            ]}},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_function_shell_tool_call_output:CallerDirect">>}) ->
    [
        {<<"type">>, {enum, [<<"direct">>]}}
    ];
checks({chat, <<"types.responses.response_function_shell_tool_call_output:CallerProgram">>}) ->
    [
        {<<"caller_id">>, string},
        {<<"type">>, {enum, [<<"program">>]}}
    ];
checks({chat, <<"types.responses.response_function_shell_tool_call_output:Output">>}) ->
    [
        {<<"outcome">>,
            {one_of, [
                {model,
                    <<"types.responses.response_function_shell_tool_call_output:OutputOutcomeTimeout">>},
                {model,
                    <<"types.responses.response_function_shell_tool_call_output:OutputOutcomeExit">>}
            ]}},
        {<<"stderr">>, string},
        {<<"stdout">>, string},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_function_shell_tool_call_output:OutputOutcomeExit">>}) ->
    [
        {<<"exit_code">>, integer},
        {<<"type">>, {enum, [<<"exit">>]}}
    ];
checks({chat, <<"types.responses.response_function_shell_tool_call_output:OutputOutcomeTimeout">>}) ->
    [
        {<<"type">>, {enum, [<<"timeout">>]}}
    ];
checks(
    {chat,
        <<"types.responses.response_function_shell_tool_call_output:ResponseFunctionShellToolCallOutput">>}
) ->
    [
        {<<"id">>, string},
        {<<"call_id">>, string},
        {<<"max_output_length">>, {one_of, [integer, null]}},
        {<<"output">>,
            {array, {model, <<"types.responses.response_function_shell_tool_call_output:Output">>}}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"type">>, {enum, [<<"shell_call_output">>]}},
        {<<"caller">>,
            {one_of, [
                {one_of, [
                    {model,
                        <<"types.responses.response_function_shell_tool_call_output:CallerDirect">>},
                    {model,
                        <<"types.responses.response_function_shell_tool_call_output:CallerProgram">>},
                    null
                ]},
                null
            ]}},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_function_tool_call:CallerDirect">>}) ->
    [
        {<<"type">>, {enum, [<<"direct">>]}}
    ];
checks({chat, <<"types.responses.response_function_tool_call:CallerProgram">>}) ->
    [
        {<<"caller_id">>, string},
        {<<"type">>, {enum, [<<"program">>]}}
    ];
checks({chat, <<"types.responses.response_function_tool_call_item:ResponseFunctionToolCallItem">>}) ->
    [
        {<<"arguments">>, string},
        {<<"call_id">>, string},
        {<<"name">>, string},
        {<<"type">>, {enum, [<<"function_call">>]}},
        {<<"id">>, string},
        {<<"async">>, {one_of, [boolean, null]}},
        {<<"caller">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.responses.response_function_tool_call:CallerDirect">>},
                    {model, <<"types.responses.response_function_tool_call:CallerProgram">>},
                    null
                ]},
                null
            ]}},
        {<<"namespace">>, {one_of, [string, null]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_function_tool_call_output_item:CallerDirect">>}) ->
    [
        {<<"type">>, {enum, [<<"direct">>]}}
    ];
checks({chat, <<"types.responses.response_function_tool_call_output_item:CallerProgram">>}) ->
    [
        {<<"caller_id">>, string},
        {<<"type">>, {enum, [<<"program">>]}}
    ];
checks(
    {chat,
        <<"types.responses.response_function_tool_call_output_item:ResponseFunctionToolCallOutputItem">>}
) ->
    [
        {<<"id">>, string},
        {<<"output">>,
            {one_of, [
                string,
                {array,
                    {one_of, [
                        {model, <<"types.responses.response_input_text:ResponseInputText">>},
                        {model, <<"types.responses.response_input_image:ResponseInputImage">>},
                        {model, <<"types.responses.response_input_file:ResponseInputFile">>}
                    ]}}
            ]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"type">>, {enum, [<<"function_call_output">>]}},
        {<<"call_id">>, {one_of, [string, null]}},
        {<<"caller">>,
            {one_of, [
                {one_of, [
                    {model,
                        <<"types.responses.response_function_tool_call_output_item:CallerDirect">>},
                    {model,
                        <<"types.responses.response_function_tool_call_output_item:CallerProgram">>},
                    null
                ]},
                null
            ]}},
        {<<"created_by">>, {one_of, [string, null]}},
        {<<"name">>, {one_of, [string, null]}},
        {<<"namespace">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_function_web_search:ActionFind">>}) ->
    [
        {<<"pattern">>, string},
        {<<"type">>, {enum, [<<"find_in_page">>]}},
        {<<"url">>, string}
    ];
checks({chat, <<"types.responses.response_function_web_search:ActionOpenPage">>}) ->
    [
        {<<"type">>, {enum, [<<"open_page">>]}},
        {<<"url">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_function_web_search:ActionSearch">>}) ->
    [
        {<<"type">>, {enum, [<<"search">>]}},
        {<<"queries">>, {one_of, [{array, string}, null]}},
        {<<"query">>, {one_of, [string, null]}},
        {<<"sources">>,
            {one_of, [
                {array,
                    {model, <<"types.responses.response_function_web_search:ActionSearchSource">>}},
                null
            ]}}
    ];
checks({chat, <<"types.responses.response_function_web_search:ActionSearchSource">>}) ->
    [
        {<<"type">>, {enum, [<<"url">>]}},
        {<<"url">>, string}
    ];
checks({chat, <<"types.responses.response_function_web_search:ResponseFunctionWebSearch">>}) ->
    [
        {<<"id">>, string},
        {<<"action">>,
            {one_of, [
                {model, <<"types.responses.response_function_web_search:ActionSearch">>},
                {model, <<"types.responses.response_function_web_search:ActionOpenPage">>},
                {model, <<"types.responses.response_function_web_search:ActionFind">>}
            ]}},
        {<<"status">>,
            {enum, [
                <<"in_progress">>, <<"searching">>, <<"completed">>, <<"failed">>, <<"incomplete">>
            ]}},
        {<<"type">>, {enum, [<<"web_search_call">>]}}
    ];
checks({chat, <<"types.responses.response_input_file:PromptCacheBreakpoint">>}) ->
    [
        {<<"mode">>, {enum, [<<"explicit">>]}},
        {<<"ttl">>, {one_of, [{enum, [<<"30m">>, <<"12h">>]}, null]}}
    ];
checks({chat, <<"types.responses.response_input_file:ResponseInputFile">>}) ->
    [
        {<<"type">>, {enum, [<<"input_file">>]}},
        {<<"detail">>, {one_of, [{enum, [<<"auto">>, <<"low">>, <<"high">>]}, null]}},
        {<<"file_data">>, {one_of, [string, null]}},
        {<<"file_id">>, {one_of, [string, null]}},
        {<<"file_url">>, {one_of, [string, null]}},
        {<<"filename">>, {one_of, [string, null]}},
        {<<"prompt_cache_breakpoint">>,
            {one_of, [
                {model, <<"types.responses.response_input_file:PromptCacheBreakpoint">>}, null
            ]}}
    ];
checks({chat, <<"types.responses.response_input_image:PromptCacheBreakpoint">>}) ->
    [
        {<<"mode">>, {enum, [<<"explicit">>]}},
        {<<"ttl">>, {one_of, [{enum, [<<"30m">>, <<"12h">>]}, null]}}
    ];
checks({chat, <<"types.responses.response_input_image:ResponseInputImage">>}) ->
    [
        {<<"detail">>, {enum, [<<"low">>, <<"high">>, <<"auto">>, <<"original">>]}},
        {<<"type">>, {enum, [<<"input_image">>]}},
        {<<"file_id">>, {one_of, [string, null]}},
        {<<"image_url">>, {one_of, [string, null]}},
        {<<"prompt_cache_breakpoint">>,
            {one_of, [
                {model, <<"types.responses.response_input_image:PromptCacheBreakpoint">>}, null
            ]}}
    ];
checks({chat, <<"types.responses.response_input_message_item:ResponseInputMessageItem">>}) ->
    [
        {<<"id">>, string},
        {<<"content">>,
            {array,
                {one_of, [
                    {model, <<"types.responses.response_input_text:ResponseInputText">>},
                    {model, <<"types.responses.response_input_image:ResponseInputImage">>},
                    {model, <<"types.responses.response_input_file:ResponseInputFile">>}
                ]}}},
        {<<"role">>, {enum, [<<"user">>, <<"system">>, <<"developer">>]}},
        {<<"type">>, {enum, [<<"message">>]}},
        {<<"status">>,
            {one_of, [{enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}, null]}}
    ];
checks({chat, <<"types.responses.response_input_text:PromptCacheBreakpoint">>}) ->
    [
        {<<"mode">>, {enum, [<<"explicit">>]}},
        {<<"ttl">>, {one_of, [{enum, [<<"30m">>, <<"12h">>]}, null]}}
    ];
checks({chat, <<"types.responses.response_input_text:ResponseInputText">>}) ->
    [
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"input_text">>]}},
        {<<"prompt_cache_breakpoint">>,
            {one_of, [
                {model, <<"types.responses.response_input_text:PromptCacheBreakpoint">>}, null
            ]}}
    ];
checks({chat, <<"types.responses.response_item:AdditionalTools">>}) ->
    [
        {<<"id">>, string},
        {<<"role">>,
            {enum, [
                <<"unknown">>,
                <<"user">>,
                <<"assistant">>,
                <<"system">>,
                <<"critic">>,
                <<"discriminator">>,
                <<"developer">>,
                <<"tool">>
            ]}},
        {<<"tools">>,
            {array,
                {one_of, [
                    {model, <<"types.responses.function_tool:FunctionTool">>},
                    {model, <<"types.responses.file_search_tool:FileSearchTool">>},
                    {model, <<"types.responses.computer_tool:ComputerTool">>},
                    {model, <<"types.responses.computer_use_preview_tool:ComputerUsePreviewTool">>},
                    {model, <<"types.responses.web_search_tool:WebSearchTool">>},
                    {model, <<"types.responses.tool:Mcp">>},
                    {model, <<"types.responses.tool:CodeInterpreter">>},
                    {model, <<"types.responses.tool:ProgrammaticToolCalling">>},
                    {model, <<"types.responses.tool:ImageGeneration">>},
                    {model, <<"types.responses.tool:LocalShell">>},
                    {model, <<"types.responses.function_shell_tool:FunctionShellTool">>},
                    {model, <<"types.responses.custom_tool:CustomTool">>},
                    {model, <<"types.responses.namespace_tool:NamespaceTool">>},
                    {model, <<"types.responses.tool_search_tool:ToolSearchTool">>},
                    {model, <<"types.responses.web_search_preview_tool:WebSearchPreviewTool">>},
                    {model, <<"types.responses.apply_patch_tool:ApplyPatchTool">>}
                ]}}},
        {<<"type">>, {enum, [<<"additional_tools">>]}}
    ];
checks({chat, <<"types.responses.response_item:ImageGenerationCall">>}) ->
    [
        {<<"id">>, string},
        {<<"result">>, {one_of, [string, null]}},
        {<<"status">>,
            {enum, [<<"in_progress">>, <<"completed">>, <<"generating">>, <<"failed">>]}},
        {<<"type">>, {enum, [<<"image_generation_call">>]}},
        {<<"action">>, {one_of, [{enum, [<<"generate">>, <<"edit">>, <<"auto">>]}, null]}},
        {<<"background">>, {one_of, [{enum, [<<"transparent">>, <<"opaque">>, <<"auto">>]}, null]}},
        {<<"error">>,
            {one_of, [{model, <<"types.responses.response_item:ImageGenerationCallError">>}, null]}},
        {<<"output_format">>,
            {one_of, [{enum, [<<"png">>, <<"webp">>, <<"jpeg">>, <<"gif">>, <<"svg">>]}, null]}},
        {<<"quality">>,
            {one_of, [
                {enum, [<<"low">>, <<"medium">>, <<"high">>, <<"xhigh">>, <<"max">>, <<"auto">>]},
                null
            ]}},
        {<<"revised_prompt">>, {one_of, [string, null]}},
        {<<"size">>,
            {one_of, [string, {enum, [<<"1024x1024">>, <<"1024x1536">>, <<"1536x1024">>]}, null]}},
        {<<"svg_usage">>,
            {one_of, [
                {model, <<"types.responses.response_item:ImageGenerationCallSvgUsage">>}, null
            ]}}
    ];
checks({chat, <<"types.responses.response_item:ImageGenerationCallError">>}) ->
    [
        {<<"code">>, {one_of, [string, null]}},
        {<<"message">>, string},
        {<<"param">>, {one_of, [string, null]}},
        {<<"type">>, string},
        {<<"moderation_details">>,
            {one_of, [
                {model,
                    <<"types.responses.response_item:ImageGenerationCallErrorModerationDetails">>},
                null
            ]}}
    ];
checks({chat, <<"types.responses.response_item:ImageGenerationCallErrorModerationDetails">>}) ->
    [
        {<<"categories">>, {array, string}},
        {<<"moderation_stage">>, {enum, [<<"input">>, <<"output">>, <<"unknown">>]}}
    ];
checks({chat, <<"types.responses.response_item:ImageGenerationCallSvgUsage">>}) ->
    [
        {<<"input_tokens">>, integer},
        {<<"model">>, string},
        {<<"output_tokens">>, integer},
        {<<"reasoning_tokens">>, integer},
        {<<"total_tokens">>, integer}
    ];
checks({chat, <<"types.responses.response_item:LocalShellCall">>}) ->
    [
        {<<"id">>, string},
        {<<"action">>, {model, <<"types.responses.response_item:LocalShellCallAction">>}},
        {<<"call_id">>, string},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"type">>, {enum, [<<"local_shell_call">>]}}
    ];
checks({chat, <<"types.responses.response_item:LocalShellCallAction">>}) ->
    [
        {<<"command">>, {array, string}},
        {<<"env">>, {object, string}},
        {<<"type">>, {enum, [<<"exec">>]}},
        {<<"timeout_ms">>, {one_of, [integer, null]}},
        {<<"user">>, {one_of, [string, null]}},
        {<<"working_directory">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_item:LocalShellCallOutput">>}) ->
    [
        {<<"id">>, string},
        {<<"output">>, string},
        {<<"type">>, {enum, [<<"local_shell_call_output">>]}},
        {<<"status">>,
            {one_of, [{enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}, null]}}
    ];
checks({chat, <<"types.responses.response_item:McpApprovalRequest">>}) ->
    [
        {<<"id">>, string},
        {<<"arguments">>, string},
        {<<"name">>, string},
        {<<"server_label">>, string},
        {<<"type">>, {enum, [<<"mcp_approval_request">>]}}
    ];
checks({chat, <<"types.responses.response_item:McpApprovalResponse">>}) ->
    [
        {<<"id">>, string},
        {<<"approval_request_id">>, string},
        {<<"approve">>, boolean},
        {<<"type">>, {enum, [<<"mcp_approval_response">>]}},
        {<<"reason">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_item:McpCall">>}) ->
    [
        {<<"id">>, string},
        {<<"arguments">>, string},
        {<<"name">>, string},
        {<<"server_label">>, string},
        {<<"type">>, {enum, [<<"mcp_call">>]}},
        {<<"approval_request_id">>, {one_of, [string, null]}},
        {<<"error">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.responses.mcp_tool_call_error:McpProtocolError">>},
                    {model, <<"types.responses.mcp_tool_call_error:McpToolExecutionError">>},
                    {model, <<"types.responses.mcp_tool_call_error:HTTPError">>}
                ]},
                null
            ]}},
        {<<"output">>, {one_of, [string, null]}},
        {<<"status">>,
            {one_of, [
                {enum, [
                    <<"in_progress">>,
                    <<"completed">>,
                    <<"incomplete">>,
                    <<"calling">>,
                    <<"failed">>
                ]},
                null
            ]}}
    ];
checks({chat, <<"types.responses.response_item:McpListTools">>}) ->
    [
        {<<"id">>, string},
        {<<"server_label">>, string},
        {<<"tools">>, {array, {model, <<"types.responses.response_item:McpListToolsTool">>}}},
        {<<"type">>, {enum, [<<"mcp_list_tools">>]}},
        {<<"error">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_item:McpListToolsTool">>}) ->
    [
        {<<"input_schema">>, any},
        {<<"name">>, string},
        {<<"annotations">>, {one_of, [any, null]}},
        {<<"description">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_item:Program">>}) ->
    [
        {<<"id">>, string},
        {<<"call_id">>, string},
        {<<"code">>, string},
        {<<"fingerprint">>, string},
        {<<"type">>, {enum, [<<"program">>]}}
    ];
checks({chat, <<"types.responses.response_item:ProgramOutput">>}) ->
    [
        {<<"id">>, string},
        {<<"call_id">>, string},
        {<<"result">>, string},
        {<<"status">>, {enum, [<<"completed">>, <<"incomplete">>]}},
        {<<"type">>, {enum, [<<"program_output">>]}}
    ];
checks({chat, <<"types.responses.response_local_environment:ResponseLocalEnvironment">>}) ->
    [
        {<<"type">>, {enum, [<<"local">>]}}
    ];
checks({chat, <<"types.responses.response_output_message:ResponseOutputMessage">>}) ->
    [
        {<<"id">>, string},
        {<<"content">>,
            {array,
                {one_of, [
                    {model, <<"types.responses.response_output_text:ResponseOutputText">>},
                    {model, <<"types.responses.response_output_refusal:ResponseOutputRefusal">>}
                ]}}},
        {<<"role">>, {enum, [<<"assistant">>]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"type">>, {enum, [<<"message">>]}},
        {<<"phase">>, {one_of, [{enum, [<<"commentary">>, <<"final_answer">>]}, null]}}
    ];
checks({chat, <<"types.responses.response_output_refusal:ResponseOutputRefusal">>}) ->
    [
        {<<"refusal">>, string},
        {<<"type">>, {enum, [<<"refusal">>]}}
    ];
checks({chat, <<"types.responses.response_output_text:AnnotationContainerFileCitation">>}) ->
    [
        {<<"container_id">>, string},
        {<<"end_index">>, integer},
        {<<"file_id">>, string},
        {<<"filename">>, string},
        {<<"start_index">>, integer},
        {<<"type">>, {enum, [<<"container_file_citation">>]}}
    ];
checks({chat, <<"types.responses.response_output_text:AnnotationFileCitation">>}) ->
    [
        {<<"file_id">>, string},
        {<<"filename">>, string},
        {<<"index">>, integer},
        {<<"type">>, {enum, [<<"file_citation">>]}}
    ];
checks({chat, <<"types.responses.response_output_text:AnnotationFilePath">>}) ->
    [
        {<<"file_id">>, string},
        {<<"index">>, integer},
        {<<"type">>, {enum, [<<"file_path">>]}}
    ];
checks({chat, <<"types.responses.response_output_text:AnnotationURLCitation">>}) ->
    [
        {<<"end_index">>, integer},
        {<<"start_index">>, integer},
        {<<"title">>, string},
        {<<"type">>, {enum, [<<"url_citation">>]}},
        {<<"url">>, string}
    ];
checks({chat, <<"types.responses.response_output_text:Logprob">>}) ->
    [
        {<<"token">>, string},
        {<<"bytes">>, {array, integer}},
        {<<"logprob">>, number},
        {<<"top_logprobs">>,
            {array, {model, <<"types.responses.response_output_text:LogprobTopLogprob">>}}}
    ];
checks({chat, <<"types.responses.response_output_text:LogprobTopLogprob">>}) ->
    [
        {<<"token">>, string},
        {<<"bytes">>, {array, integer}},
        {<<"logprob">>, number}
    ];
checks({chat, <<"types.responses.response_output_text:ResponseOutputText">>}) ->
    [
        {<<"annotations">>,
            {array,
                {one_of, [
                    {model, <<"types.responses.response_output_text:AnnotationFileCitation">>},
                    {model, <<"types.responses.response_output_text:AnnotationURLCitation">>},
                    {model,
                        <<"types.responses.response_output_text:AnnotationContainerFileCitation">>},
                    {model, <<"types.responses.response_output_text:AnnotationFilePath">>}
                ]}}},
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"output_text">>]}},
        {<<"logprobs">>,
            {one_of, [{array, {model, <<"types.responses.response_output_text:Logprob">>}}, null]}}
    ];
checks({chat, <<"types.responses.response_reasoning_item:Content">>}) ->
    [
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"reasoning_text">>]}}
    ];
checks({chat, <<"types.responses.response_reasoning_item:ResponseReasoningItem">>}) ->
    [
        {<<"id">>, string},
        {<<"summary">>, {array, {model, <<"types.responses.response_reasoning_item:Summary">>}}},
        {<<"type">>, {enum, [<<"reasoning">>]}},
        {<<"content">>,
            {one_of, [
                {array, {model, <<"types.responses.response_reasoning_item:Content">>}}, null
            ]}},
        {<<"encrypted_content">>, {one_of, [string, null]}},
        {<<"status">>,
            {one_of, [{enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}, null]}}
    ];
checks({chat, <<"types.responses.response_reasoning_item:Summary">>}) ->
    [
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"summary_text">>]}}
    ];
checks({chat, <<"types.responses.response_tool_search_call:ResponseToolSearchCall">>}) ->
    [
        {<<"id">>, string},
        {<<"arguments">>, any},
        {<<"call_id">>, {one_of, [string, null]}},
        {<<"execution">>, {enum, [<<"server">>, <<"client">>]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"type">>, {enum, [<<"tool_search_call">>]}},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.response_tool_search_output_item:ResponseToolSearchOutputItem">>}) ->
    [
        {<<"id">>, string},
        {<<"call_id">>, {one_of, [string, null]}},
        {<<"execution">>, {enum, [<<"server">>, <<"client">>]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"incomplete">>]}},
        {<<"tools">>,
            {array,
                {one_of, [
                    {model, <<"types.responses.function_tool:FunctionTool">>},
                    {model, <<"types.responses.file_search_tool:FileSearchTool">>},
                    {model, <<"types.responses.computer_tool:ComputerTool">>},
                    {model, <<"types.responses.computer_use_preview_tool:ComputerUsePreviewTool">>},
                    {model, <<"types.responses.web_search_tool:WebSearchTool">>},
                    {model, <<"types.responses.tool:Mcp">>},
                    {model, <<"types.responses.tool:CodeInterpreter">>},
                    {model, <<"types.responses.tool:ProgrammaticToolCalling">>},
                    {model, <<"types.responses.tool:ImageGeneration">>},
                    {model, <<"types.responses.tool:LocalShell">>},
                    {model, <<"types.responses.function_shell_tool:FunctionShellTool">>},
                    {model, <<"types.responses.custom_tool:CustomTool">>},
                    {model, <<"types.responses.namespace_tool:NamespaceTool">>},
                    {model, <<"types.responses.tool_search_tool:ToolSearchTool">>},
                    {model, <<"types.responses.web_search_preview_tool:WebSearchPreviewTool">>},
                    {model, <<"types.responses.apply_patch_tool:ApplyPatchTool">>}
                ]}}},
        {<<"type">>, {enum, [<<"tool_search_output">>]}},
        {<<"created_by">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.skill_reference:SkillReference">>}) ->
    [
        {<<"skill_id">>, string},
        {<<"type">>, {enum, [<<"skill_reference">>]}},
        {<<"version">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.tool:CodeInterpreter">>}) ->
    [
        {<<"container">>,
            {one_of, [
                string,
                {model, <<"types.responses.tool:CodeInterpreterContainerCodeInterpreterToolAuto">>}
            ]}},
        {<<"type">>, {enum, [<<"code_interpreter">>]}},
        {<<"allowed_callers">>,
            {one_of, [{array, {enum, [<<"direct">>, <<"programmatic">>]}}, null]}}
    ];
checks({chat, <<"types.responses.tool:CodeInterpreterContainerCodeInterpreterToolAuto">>}) ->
    [
        {<<"type">>, {enum, [<<"auto">>]}},
        {<<"file_ids">>, {one_of, [{array, string}, null]}},
        {<<"memory_limit">>, {one_of, [{enum, [<<"1g">>, <<"4g">>, <<"16g">>, <<"64g">>]}, null]}},
        {<<"network_policy">>,
            {one_of, [
                {one_of, [
                    {model,
                        <<"types.responses.container_network_policy_disabled:ContainerNetworkPolicyDisabled">>},
                    {model,
                        <<"types.responses.container_network_policy_allowlist:ContainerNetworkPolicyAllowlist">>}
                ]},
                null
            ]}}
    ];
checks({chat, <<"types.responses.tool:ImageGeneration">>}) ->
    [
        {<<"type">>, {enum, [<<"image_generation">>]}},
        {<<"action">>, {one_of, [{enum, [<<"generate">>, <<"edit">>, <<"auto">>]}, null]}},
        {<<"background">>, {one_of, [{enum, [<<"transparent">>, <<"opaque">>, <<"auto">>]}, null]}},
        {<<"complexity">>, {one_of, [{enum, [<<"low">>, <<"medium">>, <<"high">>]}, null]}},
        {<<"frame_count">>, {one_of, [integer, null]}},
        {<<"frame_duration_ms">>, {one_of, [integer, null]}},
        {<<"input_fidelity">>, {one_of, [{enum, [<<"high">>, <<"low">>]}, null]}},
        {<<"input_image_mask">>,
            {one_of, [{model, <<"types.responses.tool:ImageGenerationInputImageMask">>}, null]}},
        {<<"model">>,
            {one_of, [
                string,
                {enum, [
                    <<"gpt-image-1">>,
                    <<"gpt-image-1-mini">>,
                    <<"gpt-image-2">>,
                    <<"gpt-image-2-2026-04-21">>,
                    <<"gpt-image-2.5-sunburst">>,
                    <<"gpt-image-2.5-sunburst-2026-09-08">>,
                    <<"gpt-image-2.5-flare">>,
                    <<"gpt-image-2.5-flare-2026-09-08">>,
                    <<"gpt-image-2.6-sunburst">>,
                    <<"gpt-image-2.6-flare">>,
                    <<"gpt-image-1.5">>,
                    <<"chatgpt-image-latest">>
                ]},
                null
            ]}},
        {<<"moderation">>, {one_of, [{enum, [<<"auto">>, <<"low">>]}, null]}},
        {<<"output_compression">>, {one_of, [integer, null]}},
        {<<"output_format">>,
            {one_of, [{enum, [<<"png">>, <<"webp">>, <<"jpeg">>, <<"gif">>, <<"svg">>]}, null]}},
        {<<"partial_images">>, {one_of, [integer, null]}},
        {<<"quality">>,
            {one_of, [
                {enum, [<<"low">>, <<"medium">>, <<"high">>, <<"xhigh">>, <<"max">>, <<"auto">>]},
                null
            ]}},
        {<<"size">>,
            {one_of, [
                string,
                {enum, [<<"1024x1024">>, <<"1024x1536">>, <<"1536x1024">>, <<"auto">>]},
                null
            ]}},
        {<<"svg">>, {one_of, [{model, <<"types.responses.tool:ImageGenerationSvg">>}, null]}}
    ];
checks({chat, <<"types.responses.tool:ImageGenerationInputImageMask">>}) ->
    [
        {<<"file_id">>, {one_of, [string, null]}},
        {<<"image_url">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.tool:ImageGenerationSvg">>}) ->
    [
        {<<"model">>, {one_of, [string, null]}},
        {<<"reasoning">>,
            {one_of, [{model, <<"types.responses.tool:ImageGenerationSvgReasoning">>}, null]}}
    ];
checks({chat, <<"types.responses.tool:ImageGenerationSvgReasoning">>}) ->
    [
        {<<"effort">>,
            {one_of, [
                {enum, [
                    <<"none">>,
                    <<"minimal">>,
                    <<"low">>,
                    <<"medium">>,
                    <<"high">>,
                    <<"xhigh">>,
                    <<"max">>
                ]},
                null
            ]}}
    ];
checks({chat, <<"types.responses.tool:LocalShell">>}) ->
    [
        {<<"type">>, {enum, [<<"local_shell">>]}}
    ];
checks({chat, <<"types.responses.tool:Mcp">>}) ->
    [
        {<<"server_label">>, string},
        {<<"type">>, {enum, [<<"mcp">>]}},
        {<<"allowed_callers">>,
            {one_of, [{array, {enum, [<<"direct">>, <<"programmatic">>]}}, null]}},
        {<<"allowed_tools">>,
            {one_of, [
                {array, string},
                {model, <<"types.responses.tool:McpAllowedToolsMcpToolFilter">>},
                null
            ]}},
        {<<"authorization">>, {one_of, [string, null]}},
        {<<"connector_id">>,
            {one_of, [
                {enum, [
                    <<"connector_dropbox">>,
                    <<"connector_gmail">>,
                    <<"connector_googlecalendar">>,
                    <<"connector_googledrive">>,
                    <<"connector_microsoftteams">>,
                    <<"connector_outlookcalendar">>,
                    <<"connector_outlookemail">>,
                    <<"connector_sharepoint">>
                ]},
                null
            ]}},
        {<<"defer_loading">>, {one_of, [boolean, null]}},
        {<<"headers">>, {one_of, [{object, string}, null]}},
        {<<"require_approval">>,
            {one_of, [
                {model, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilter">>},
                {enum, [<<"always">>, <<"never">>]},
                null
            ]}},
        {<<"server_description">>, {one_of, [string, null]}},
        {<<"server_url">>, {one_of, [string, null]}},
        {<<"tunnel_id">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.tool:McpAllowedToolsMcpToolFilter">>}) ->
    [
        {<<"read_only">>, {one_of, [boolean, null]}},
        {<<"tool_names">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilter">>}) ->
    [
        {<<"always">>,
            {one_of, [
                {model, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilterAlways">>},
                null
            ]}},
        {<<"never">>,
            {one_of, [
                {model, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilterNever">>},
                null
            ]}}
    ];
checks({chat, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilterAlways">>}) ->
    [
        {<<"read_only">>, {one_of, [boolean, null]}},
        {<<"tool_names">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilterNever">>}) ->
    [
        {<<"read_only">>, {one_of, [boolean, null]}},
        {<<"tool_names">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.tool:ProgrammaticToolCalling">>}) ->
    [
        {<<"type">>, {enum, [<<"programmatic_tool_calling">>]}}
    ];
checks({chat, <<"types.responses.tool_search_tool:ToolSearchTool">>}) ->
    [
        {<<"type">>, {enum, [<<"tool_search">>]}},
        {<<"description">>, {one_of, [string, null]}},
        {<<"execution">>, {one_of, [{enum, [<<"server">>, <<"client">>]}, null]}},
        {<<"parameters">>, {one_of, [any, null]}}
    ];
checks({chat, <<"types.responses.web_search_preview_tool:UserLocation">>}) ->
    [
        {<<"type">>, {enum, [<<"approximate">>]}},
        {<<"city">>, {one_of, [string, null]}},
        {<<"country">>, {one_of, [string, null]}},
        {<<"region">>, {one_of, [string, null]}},
        {<<"timezone">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.responses.web_search_preview_tool:WebSearchPreviewTool">>}) ->
    [
        {<<"type">>, {enum, [<<"web_search_preview">>, <<"web_search_preview_2025_03_11">>]}},
        {<<"search_content_types">>, {one_of, [{array, {enum, [<<"text">>, <<"image">>]}}, null]}},
        {<<"search_context_size">>,
            {one_of, [{enum, [<<"low">>, <<"medium">>, <<"high">>]}, null]}},
        {<<"user_location">>,
            {one_of, [{model, <<"types.responses.web_search_preview_tool:UserLocation">>}, null]}}
    ];
checks({chat, <<"types.responses.web_search_tool:Filters">>}) ->
    [
        {<<"allowed_domains">>, {one_of, [{array, string}, null]}}
    ];
checks({chat, <<"types.responses.web_search_tool:UserLocation">>}) ->
    [
        {<<"city">>, {one_of, [string, null]}},
        {<<"country">>, {one_of, [string, null]}},
        {<<"region">>, {one_of, [string, null]}},
        {<<"timezone">>, {one_of, [string, null]}},
        {<<"type">>, {one_of, [{enum, [<<"approximate">>]}, null]}}
    ];
checks({chat, <<"types.responses.web_search_tool:WebSearchTool">>}) ->
    [
        {<<"type">>, {enum, [<<"web_search">>, <<"web_search_2025_08_26">>]}},
        {<<"external_web_access">>, {one_of, [boolean, null]}},
        {<<"filters">>, {one_of, [{model, <<"types.responses.web_search_tool:Filters">>}, null]}},
        {<<"search_context_size">>,
            {one_of, [{enum, [<<"low">>, <<"medium">>, <<"high">>]}, null]}},
        {<<"user_location">>,
            {one_of, [{model, <<"types.responses.web_search_tool:UserLocation">>}, null]}}
    ];
checks({chat, <<"types.shared.comparison_filter:ComparisonFilter">>}) ->
    [
        {<<"key">>, string},
        {<<"type">>,
            {enum, [
                <<"eq">>, <<"ne">>, <<"gt">>, <<"gte">>, <<"lt">>, <<"lte">>, <<"in">>, <<"nin">>
            ]}},
        {<<"value">>, {one_of, [string, number, boolean, {array, {one_of, [string, number]}}]}}
    ];
checks({chat, <<"types.shared.compound_filter:CompoundFilter">>}) ->
    [
        {<<"filters">>,
            {array,
                {one_of, [{model, <<"types.shared.comparison_filter:ComparisonFilter">>}, any]}}},
        {<<"type">>, {enum, [<<"and">>, <<"or">>]}}
    ];
checks({chat, <<"types.shared.custom_tool_input_format:Grammar">>}) ->
    [
        {<<"definition">>, string},
        {<<"syntax">>, {enum, [<<"lark">>, <<"regex">>]}},
        {<<"type">>, {enum, [<<"grammar">>]}}
    ];
checks({chat, <<"types.shared.custom_tool_input_format:Text">>}) ->
    [
        {<<"type">>, {enum, [<<"text">>]}}
    ];
checks({chat, <<"types.shared.response_format_text:ResponseFormatText">>}) ->
    [
        {<<"type">>, {enum, [<<"text">>]}}
    ];
checks(embedding_response) ->
    checks({chat, <<"types.create_embedding_response:CreateEmbeddingResponse">>});
checks(file_object) ->
    checks({chat, <<"types.file_object:FileObject">>});
checks(file_deleted) ->
    checks({chat, <<"types.file_deleted:FileDeleted">>});
checks(model) ->
    checks({chat, <<"types.model:Model">>});
checks(model_deleted) ->
    checks({chat, <<"types.model_deleted:ModelDeleted">>});
checks(moderation_response) ->
    checks({chat, <<"types.moderation_create_response:ModerationCreateResponse">>});
checks(embedding_response_explicit) ->
    checks(embedding_response);
checks({chat, <<"types.create_embedding_response:CreateEmbeddingResponse">>}) ->
    [
        {<<"data">>, {array, {model, <<"types.embedding:Embedding">>}}},
        {<<"model">>, string},
        {<<"object">>, {enum, [<<"list">>]}},
        {<<"usage">>, {model, <<"types.create_embedding_response:Usage">>}}
    ];
checks({chat, <<"types.create_embedding_response:Usage">>}) ->
    [
        {<<"prompt_tokens">>, integer},
        {<<"total_tokens">>, integer}
    ];
checks({chat, <<"types.embedding:Embedding">>}) ->
    [
        {<<"embedding">>, {array, number}},
        {<<"index">>, integer},
        {<<"object">>, {enum, [<<"embedding">>]}}
    ];
checks({chat, <<"types.file_deleted:FileDeleted">>}) ->
    [
        {<<"id">>, string},
        {<<"deleted">>, boolean},
        {<<"object">>, {enum, [<<"file">>]}}
    ];
checks({chat, <<"types.file_object:FileObject">>}) ->
    [
        {<<"id">>, string},
        {<<"bytes">>, integer},
        {<<"created_at">>, integer},
        {<<"filename">>, string},
        {<<"object">>, {enum, [<<"file">>]}},
        {<<"purpose">>,
            {enum, [
                <<"assistants">>,
                <<"assistants_output">>,
                <<"batch">>,
                <<"batch_output">>,
                <<"fine-tune">>,
                <<"fine-tune-results">>,
                <<"vision">>,
                <<"user_data">>
            ]}},
        {<<"status">>, {enum, [<<"uploaded">>, <<"processed">>, <<"error">>]}},
        {<<"expires_at">>, {one_of, [integer, null]}},
        {<<"status_details">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.model:Model">>}) ->
    [
        {<<"id">>, string},
        {<<"created">>, integer},
        {<<"object">>, {enum, [<<"model">>]}},
        {<<"owned_by">>, string},
        {<<"shutdown_date">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.model_deleted:ModelDeleted">>}) ->
    [
        {<<"id">>, string},
        {<<"deleted">>, boolean},
        {<<"object">>, string}
    ];
checks({chat, <<"types.moderation:Categories">>}) ->
    [
        {<<"harassment">>, boolean},
        {<<"harassment/threatening">>, boolean},
        {<<"hate">>, boolean},
        {<<"hate/threatening">>, boolean},
        {<<"illicit">>, {one_of, [boolean, null]}},
        {<<"illicit/violent">>, {one_of, [boolean, null]}},
        {<<"self-harm">>, boolean},
        {<<"self-harm/instructions">>, boolean},
        {<<"self-harm/intent">>, boolean},
        {<<"sexual">>, boolean},
        {<<"sexual/minors">>, boolean},
        {<<"violence">>, boolean},
        {<<"violence/graphic">>, boolean}
    ];
checks({chat, <<"types.moderation:CategoryAppliedInputTypes">>}) ->
    [
        {<<"harassment">>, {array, {enum, [<<"text">>]}}},
        {<<"harassment/threatening">>, {array, {enum, [<<"text">>]}}},
        {<<"hate">>, {array, {enum, [<<"text">>]}}},
        {<<"hate/threatening">>, {array, {enum, [<<"text">>]}}},
        {<<"illicit">>, {array, {enum, [<<"text">>]}}},
        {<<"illicit/violent">>, {array, {enum, [<<"text">>]}}},
        {<<"self-harm">>, {array, {enum, [<<"text">>, <<"image">>]}}},
        {<<"self-harm/instructions">>, {array, {enum, [<<"text">>, <<"image">>]}}},
        {<<"self-harm/intent">>, {array, {enum, [<<"text">>, <<"image">>]}}},
        {<<"sexual">>, {array, {enum, [<<"text">>, <<"image">>]}}},
        {<<"sexual/minors">>, {array, {enum, [<<"text">>]}}},
        {<<"violence">>, {array, {enum, [<<"text">>, <<"image">>]}}},
        {<<"violence/graphic">>, {array, {enum, [<<"text">>, <<"image">>]}}}
    ];
checks({chat, <<"types.moderation:CategoryScores">>}) ->
    [
        {<<"harassment">>, number},
        {<<"harassment/threatening">>, number},
        {<<"hate">>, number},
        {<<"hate/threatening">>, number},
        {<<"illicit">>, number},
        {<<"illicit/violent">>, number},
        {<<"self-harm">>, number},
        {<<"self-harm/instructions">>, number},
        {<<"self-harm/intent">>, number},
        {<<"sexual">>, number},
        {<<"sexual/minors">>, number},
        {<<"violence">>, number},
        {<<"violence/graphic">>, number}
    ];
checks({chat, <<"types.moderation:Moderation">>}) ->
    [
        {<<"categories">>, {model, <<"types.moderation:Categories">>}},
        {<<"category_applied_input_types">>,
            {model, <<"types.moderation:CategoryAppliedInputTypes">>}},
        {<<"category_scores">>, {model, <<"types.moderation:CategoryScores">>}},
        {<<"flagged">>, boolean}
    ];
checks({chat, <<"types.moderation_create_response:ModerationCreateResponse">>}) ->
    [
        {<<"id">>, string},
        {<<"model">>, string},
        {<<"results">>, {array, {model, <<"types.moderation:Moderation">>}}}
    ];
checks({chat, <<"types.audio.transcription:Logprob">>}) ->
    [
        {<<"token">>, {one_of, [string, null]}},
        {<<"bytes">>, {one_of, [{array, number}, null]}},
        {<<"logprob">>, {one_of, [number, null]}}
    ];
checks({chat, <<"types.audio.transcription:Transcription">>}) ->
    [
        {<<"text">>, string},
        {<<"languages">>,
            {one_of, [
                {array, {model, <<"types.audio.transcription_language:TranscriptionLanguage">>}},
                null
            ]}},
        {<<"logprobs">>,
            {one_of, [{array, {model, <<"types.audio.transcription:Logprob">>}}, null]}},
        {<<"usage">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.audio.transcription:UsageTokens">>},
                    {model, <<"types.audio.transcription:UsageDuration">>}
                ]},
                null
            ]}}
    ];
checks({chat, <<"types.audio.transcription:UsageDuration">>}) ->
    [
        {<<"seconds">>, number},
        {<<"type">>, {enum, [<<"duration">>]}}
    ];
checks({chat, <<"types.audio.transcription:UsageTokens">>}) ->
    [
        {<<"input_tokens">>, integer},
        {<<"output_tokens">>, integer},
        {<<"total_tokens">>, integer},
        {<<"type">>, {enum, [<<"tokens">>]}},
        {<<"input_token_details">>,
            {one_of, [{model, <<"types.audio.transcription:UsageTokensInputTokenDetails">>}, null]}}
    ];
checks({chat, <<"types.audio.transcription:UsageTokensInputTokenDetails">>}) ->
    [
        {<<"audio_tokens">>, {one_of, [integer, null]}},
        {<<"text_tokens">>, {one_of, [integer, null]}}
    ];
checks({chat, <<"types.audio.transcription_diarized:TranscriptionDiarized">>}) ->
    [
        {<<"duration">>, number},
        {<<"segments">>,
            {array,
                {model,
                    <<"types.audio.transcription_diarized_segment:TranscriptionDiarizedSegment">>}}},
        {<<"task">>, {enum, [<<"transcribe">>]}},
        {<<"text">>, string},
        {<<"usage">>,
            {one_of, [
                {one_of, [
                    {model, <<"types.audio.transcription_diarized:UsageTokens">>},
                    {model, <<"types.audio.transcription_diarized:UsageDuration">>}
                ]},
                null
            ]}}
    ];
checks({chat, <<"types.audio.transcription_diarized:UsageDuration">>}) ->
    [
        {<<"seconds">>, number},
        {<<"type">>, {enum, [<<"duration">>]}}
    ];
checks({chat, <<"types.audio.transcription_diarized:UsageTokens">>}) ->
    [
        {<<"input_tokens">>, integer},
        {<<"output_tokens">>, integer},
        {<<"total_tokens">>, integer},
        {<<"type">>, {enum, [<<"tokens">>]}},
        {<<"input_token_details">>,
            {one_of, [
                {model, <<"types.audio.transcription_diarized:UsageTokensInputTokenDetails">>}, null
            ]}}
    ];
checks({chat, <<"types.audio.transcription_diarized:UsageTokensInputTokenDetails">>}) ->
    [
        {<<"audio_tokens">>, {one_of, [integer, null]}},
        {<<"text_tokens">>, {one_of, [integer, null]}}
    ];
checks({chat, <<"types.audio.transcription_diarized_segment:TranscriptionDiarizedSegment">>}) ->
    [
        {<<"id">>, string},
        {<<"end">>, number},
        {<<"speaker">>, string},
        {<<"start">>, number},
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"transcript.text.segment">>]}}
    ];
checks({chat, <<"types.audio.transcription_language:TranscriptionLanguage">>}) ->
    [
        {<<"code">>, string}
    ];
checks({chat, <<"types.audio.transcription_segment:TranscriptionSegment">>}) ->
    [
        {<<"id">>, integer},
        {<<"avg_logprob">>, number},
        {<<"compression_ratio">>, number},
        {<<"end">>, number},
        {<<"no_speech_prob">>, number},
        {<<"seek">>, integer},
        {<<"start">>, number},
        {<<"temperature">>, number},
        {<<"text">>, string},
        {<<"tokens">>, {array, integer}}
    ];
checks({chat, <<"types.audio.transcription_text_delta_event:Logprob">>}) ->
    [
        {<<"token">>, {one_of, [string, null]}},
        {<<"bytes">>, {one_of, [{array, integer}, null]}},
        {<<"logprob">>, {one_of, [number, null]}}
    ];
checks({chat, <<"types.audio.transcription_text_delta_event:TranscriptionTextDeltaEvent">>}) ->
    [
        {<<"delta">>, string},
        {<<"type">>, {enum, [<<"transcript.text.delta">>]}},
        {<<"logprobs">>,
            {one_of, [
                {array, {model, <<"types.audio.transcription_text_delta_event:Logprob">>}}, null
            ]}},
        {<<"segment_id">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.audio.transcription_text_done_event:Logprob">>}) ->
    [
        {<<"token">>, {one_of, [string, null]}},
        {<<"bytes">>, {one_of, [{array, integer}, null]}},
        {<<"logprob">>, {one_of, [number, null]}}
    ];
checks({chat, <<"types.audio.transcription_text_done_event:TranscriptionTextDoneEvent">>}) ->
    [
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"transcript.text.done">>]}},
        {<<"languages">>,
            {one_of, [
                {array, {model, <<"types.audio.transcription_language:TranscriptionLanguage">>}},
                null
            ]}},
        {<<"logprobs">>,
            {one_of, [
                {array, {model, <<"types.audio.transcription_text_done_event:Logprob">>}}, null
            ]}},
        {<<"usage">>,
            {one_of, [{model, <<"types.audio.transcription_text_done_event:Usage">>}, null]}}
    ];
checks({chat, <<"types.audio.transcription_text_done_event:Usage">>}) ->
    [
        {<<"input_tokens">>, integer},
        {<<"output_tokens">>, integer},
        {<<"total_tokens">>, integer},
        {<<"type">>, {enum, [<<"tokens">>]}},
        {<<"input_token_details">>,
            {one_of, [
                {model, <<"types.audio.transcription_text_done_event:UsageInputTokenDetails">>},
                null
            ]}}
    ];
checks({chat, <<"types.audio.transcription_text_done_event:UsageInputTokenDetails">>}) ->
    [
        {<<"audio_tokens">>, {one_of, [integer, null]}},
        {<<"text_tokens">>, {one_of, [integer, null]}}
    ];
checks({chat, <<"types.audio.transcription_text_segment_event:TranscriptionTextSegmentEvent">>}) ->
    [
        {<<"id">>, string},
        {<<"end">>, number},
        {<<"speaker">>, string},
        {<<"start">>, number},
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"transcript.text.segment">>]}}
    ];
checks({chat, <<"types.audio.transcription_verbose:TranscriptionVerbose">>}) ->
    [
        {<<"duration">>, number},
        {<<"language">>, string},
        {<<"text">>, string},
        {<<"segments">>,
            {one_of, [
                {array, {model, <<"types.audio.transcription_segment:TranscriptionSegment">>}}, null
            ]}},
        {<<"usage">>, {one_of, [{model, <<"types.audio.transcription_verbose:Usage">>}, null]}},
        {<<"words">>,
            {one_of, [
                {array, {model, <<"types.audio.transcription_word:TranscriptionWord">>}}, null
            ]}}
    ];
checks({chat, <<"types.audio.transcription_verbose:Usage">>}) ->
    [
        {<<"seconds">>, number},
        {<<"type">>, {enum, [<<"duration">>]}}
    ];
checks({chat, <<"types.audio.transcription_word:TranscriptionWord">>}) ->
    [
        {<<"end">>, number},
        {<<"start">>, number},
        {<<"word">>, string}
    ];
checks({chat, <<"types.audio.translation:Translation">>}) ->
    [
        {<<"text">>, string}
    ];
checks({chat, <<"types.audio.translation_verbose:TranslationVerbose">>}) ->
    [
        {<<"duration">>, number},
        {<<"language">>, string},
        {<<"text">>, string},
        {<<"segments">>,
            {one_of, [
                {array, {model, <<"types.audio.transcription_segment:TranscriptionSegment">>}}, null
            ]}}
    ];
checks({chat, <<"types.audio.voice:Voice">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"name">>, string},
        {<<"object">>, {enum, [<<"audio.voice">>]}},
        {<<"type">>, {enum, [<<"audio_sample">>, <<"prompt">>]}},
        {<<"prompt">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.audio.voice_consent:VoiceConsent">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"language">>, string},
        {<<"name">>, string},
        {<<"object">>, {enum, [<<"audio.voice_consent">>]}}
    ];
checks({chat, <<"types.audio.voice_consent_deleted:VoiceConsentDeleted">>}) ->
    [
        {<<"id">>, string},
        {<<"deleted">>, boolean},
        {<<"object">>, {enum, [<<"audio.voice_consent">>]}}
    ];
checks({chat, <<"types.audio.voice_deleted:VoiceDeleted">>}) ->
    [
        {<<"id">>, string},
        {<<"deleted">>, boolean},
        {<<"object">>, {enum, [<<"audio.voice.deleted">>]}}
    ];
checks({chat, <<"types.image:Image">>}) ->
    [
        {<<"b64_json">>, {one_of, [string, null]}},
        {<<"revised_prompt">>, {one_of, [string, null]}},
        {<<"url">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.image_edit_completed_event:ImageEditCompletedEvent">>}) ->
    [
        {<<"b64_json">>, string},
        {<<"background">>, {enum, [<<"transparent">>, <<"opaque">>, <<"auto">>]}},
        {<<"created_at">>, integer},
        {<<"output_format">>, {enum, [<<"png">>, <<"webp">>, <<"jpeg">>]}},
        {<<"quality">>,
            {enum, [<<"low">>, <<"medium">>, <<"high">>, <<"xhigh">>, <<"max">>, <<"auto">>]}},
        {<<"size">>,
            {one_of, [
                string, {enum, [<<"1024x1024">>, <<"1024x1536">>, <<"1536x1024">>, <<"auto">>]}
            ]}},
        {<<"type">>, {enum, [<<"image_edit.completed">>]}},
        {<<"usage">>, {model, <<"types.image_edit_completed_event:Usage">>}},
        {<<"safety_identifier">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.image_edit_completed_event:Usage">>}) ->
    [
        {<<"input_tokens">>, integer},
        {<<"input_tokens_details">>,
            {model, <<"types.image_edit_completed_event:UsageInputTokensDetails">>}},
        {<<"output_tokens">>, integer},
        {<<"total_tokens">>, integer}
    ];
checks({chat, <<"types.image_edit_completed_event:UsageInputTokensDetails">>}) ->
    [
        {<<"image_tokens">>, integer},
        {<<"text_tokens">>, integer}
    ];
checks({chat, <<"types.image_edit_partial_image_event:ImageEditPartialImageEvent">>}) ->
    [
        {<<"b64_json">>, string},
        {<<"background">>, {enum, [<<"transparent">>, <<"opaque">>, <<"auto">>]}},
        {<<"created_at">>, integer},
        {<<"output_format">>, {enum, [<<"png">>, <<"webp">>, <<"jpeg">>]}},
        {<<"partial_image_index">>, integer},
        {<<"quality">>,
            {enum, [<<"low">>, <<"medium">>, <<"high">>, <<"xhigh">>, <<"max">>, <<"auto">>]}},
        {<<"size">>,
            {one_of, [
                string, {enum, [<<"1024x1024">>, <<"1024x1536">>, <<"1536x1024">>, <<"auto">>]}
            ]}},
        {<<"type">>, {enum, [<<"image_edit.partial_image">>]}}
    ];
checks({chat, <<"types.image_gen_completed_event:ImageGenCompletedEvent">>}) ->
    [
        {<<"b64_json">>, string},
        {<<"background">>, {enum, [<<"transparent">>, <<"opaque">>, <<"auto">>]}},
        {<<"created_at">>, integer},
        {<<"output_format">>, {enum, [<<"png">>, <<"webp">>, <<"jpeg">>]}},
        {<<"quality">>,
            {enum, [<<"low">>, <<"medium">>, <<"high">>, <<"xhigh">>, <<"max">>, <<"auto">>]}},
        {<<"size">>,
            {one_of, [
                string, {enum, [<<"1024x1024">>, <<"1024x1536">>, <<"1536x1024">>, <<"auto">>]}
            ]}},
        {<<"type">>, {enum, [<<"image_generation.completed">>]}},
        {<<"usage">>, {model, <<"types.image_gen_completed_event:Usage">>}},
        {<<"safety_identifier">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.image_gen_completed_event:Usage">>}) ->
    [
        {<<"input_tokens">>, integer},
        {<<"input_tokens_details">>,
            {model, <<"types.image_gen_completed_event:UsageInputTokensDetails">>}},
        {<<"output_tokens">>, integer},
        {<<"total_tokens">>, integer}
    ];
checks({chat, <<"types.image_gen_completed_event:UsageInputTokensDetails">>}) ->
    [
        {<<"image_tokens">>, integer},
        {<<"text_tokens">>, integer}
    ];
checks({chat, <<"types.image_gen_partial_image_event:ImageGenPartialImageEvent">>}) ->
    [
        {<<"b64_json">>, string},
        {<<"background">>, {enum, [<<"transparent">>, <<"opaque">>, <<"auto">>]}},
        {<<"created_at">>, integer},
        {<<"output_format">>, {enum, [<<"png">>, <<"webp">>, <<"jpeg">>]}},
        {<<"partial_image_index">>, integer},
        {<<"quality">>,
            {enum, [<<"low">>, <<"medium">>, <<"high">>, <<"xhigh">>, <<"max">>, <<"auto">>]}},
        {<<"size">>,
            {one_of, [
                string, {enum, [<<"1024x1024">>, <<"1024x1536">>, <<"1536x1024">>, <<"auto">>]}
            ]}},
        {<<"type">>, {enum, [<<"image_generation.partial_image">>]}}
    ];
checks({chat, <<"types.images_response:ImagesResponse">>}) ->
    [
        {<<"created">>, integer},
        {<<"background">>, {one_of, [{enum, [<<"transparent">>, <<"opaque">>]}, null]}},
        {<<"data">>, {one_of, [{array, {model, <<"types.image:Image">>}}, null]}},
        {<<"output_format">>,
            {one_of, [{enum, [<<"png">>, <<"webp">>, <<"jpeg">>, <<"gif">>, <<"svg">>]}, null]}},
        {<<"quality">>,
            {one_of, [{enum, [<<"low">>, <<"medium">>, <<"high">>, <<"xhigh">>, <<"max">>]}, null]}},
        {<<"safety_identifier">>, {one_of, [string, null]}},
        {<<"size">>,
            {one_of, [string, {enum, [<<"1024x1024">>, <<"1024x1536">>, <<"1536x1024">>]}, null]}},
        {<<"svg_usage">>, {one_of, [{model, <<"types.images_response:SvgUsage">>}, null]}},
        {<<"usage">>, {one_of, [{model, <<"types.images_response:Usage">>}, null]}}
    ];
checks({chat, <<"types.images_response:SvgUsage">>}) ->
    [
        {<<"input_tokens">>, integer},
        {<<"model">>, string},
        {<<"output_tokens">>, integer},
        {<<"reasoning_tokens">>, integer},
        {<<"total_tokens">>, integer}
    ];
checks({chat, <<"types.images_response:Usage">>}) ->
    [
        {<<"input_tokens">>, integer},
        {<<"input_tokens_details">>, {model, <<"types.images_response:UsageInputTokensDetails">>}},
        {<<"output_tokens">>, integer},
        {<<"total_tokens">>, integer},
        {<<"output_tokens_details">>,
            {one_of, [{model, <<"types.images_response:UsageOutputTokensDetails">>}, null]}}
    ];
checks({chat, <<"types.images_response:UsageInputTokensDetails">>}) ->
    [
        {<<"image_tokens">>, integer},
        {<<"text_tokens">>, integer}
    ];
checks({chat, <<"types.images_response:UsageOutputTokensDetails">>}) ->
    [
        {<<"image_tokens">>, integer},
        {<<"text_tokens">>, integer}
    ];
checks({chat, <<"types.upload:Upload">>}) ->
    [
        {<<"id">>, string},
        {<<"bytes">>, integer},
        {<<"created_at">>, integer},
        {<<"expires_at">>, integer},
        {<<"filename">>, string},
        {<<"object">>, {enum, [<<"upload">>]}},
        {<<"purpose">>, string},
        {<<"status">>, {enum, [<<"pending">>, <<"completed">>, <<"cancelled">>, <<"expired">>]}},
        {<<"file">>, {one_of, [{model, <<"types.file_object:FileObject">>}, null]}}
    ];
checks({chat, <<"types.uploads.upload_part:UploadPart">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"object">>, {enum, [<<"upload.part">>]}},
        {<<"upload_id">>, string}
    ];
checks({chat, <<"types.video:Video">>}) ->
    [
        {<<"id">>, string},
        {<<"completed_at">>, {one_of, [integer, null]}},
        {<<"created_at">>, integer},
        {<<"error">>, {one_of, [{model, <<"types.video_create_error:VideoCreateError">>}, null]}},
        {<<"expires_at">>, {one_of, [integer, null]}},
        {<<"model">>,
            {one_of, [
                string,
                {enum, [
                    <<"sora-2">>,
                    <<"sora-2-pro">>,
                    <<"sora-2-2025-10-06">>,
                    <<"sora-2-pro-2025-10-06">>,
                    <<"sora-2-2025-12-08">>
                ]}
            ]}},
        {<<"object">>, {enum, [<<"video">>]}},
        {<<"progress">>, integer},
        {<<"prompt">>, {one_of, [string, null]}},
        {<<"remixed_from_video_id">>, {one_of, [string, null]}},
        {<<"seconds">>, {one_of, [string, {enum, [<<"4">>, <<"8">>, <<"12">>]}]}},
        {<<"size">>, {enum, [<<"720x1280">>, <<"1280x720">>, <<"1024x1792">>, <<"1792x1024">>]}},
        {<<"status">>, {enum, [<<"queued">>, <<"in_progress">>, <<"completed">>, <<"failed">>]}}
    ];
checks({chat, <<"types.video_create_character_response:VideoCreateCharacterResponse">>}) ->
    [
        {<<"id">>, {one_of, [string, null]}},
        {<<"created_at">>, integer},
        {<<"name">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.video_create_error:Misalignment">>}) ->
    [
        {<<"detailed_explanation">>, {one_of, [string, null]}},
        {<<"error_type">>,
            {one_of, [
                string,
                {enum, [
                    <<"potentially_unintended_data_transfer">>,
                    <<"potentially_unintended_data_access">>,
                    <<"potentially_unintended_destructive_activity">>,
                    <<"other">>
                ]},
                null
            ]}},
        {<<"review_target">>, {one_of, [string, null]}},
        {<<"steer">>, {one_of, [{model, <<"types.video_create_error:MisalignmentSteer">>}, null]}}
    ];
checks({chat, <<"types.video_create_error:MisalignmentSteer">>}) ->
    [
        {<<"message">>, string}
    ];
checks({chat, <<"types.video_create_error:VideoCreateError">>}) ->
    [
        {<<"code">>, string},
        {<<"message">>, string},
        {<<"headers">>, {one_of, [{object, string}, null]}},
        {<<"misalignment">>,
            {one_of, [{model, <<"types.video_create_error:Misalignment">>}, null]}},
        {<<"param">>, {one_of, [string, null]}},
        {<<"type">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.video_delete_response:VideoDeleteResponse">>}) ->
    [
        {<<"id">>, string},
        {<<"deleted">>, boolean},
        {<<"object">>, {enum, [<<"video.deleted">>]}}
    ];
checks({chat, <<"types.video_get_character_response:VideoGetCharacterResponse">>}) ->
    [
        {<<"id">>, {one_of, [string, null]}},
        {<<"created_at">>, integer},
        {<<"name">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.batch:Batch">>}) ->
    [
        {<<"id">>, string},
        {<<"completion_window">>, string},
        {<<"created_at">>, integer},
        {<<"endpoint">>, string},
        {<<"input_file_id">>, string},
        {<<"object">>, {enum, [<<"batch">>]}},
        {<<"status">>,
            {enum, [
                <<"validating">>,
                <<"failed">>,
                <<"in_progress">>,
                <<"finalizing">>,
                <<"completed">>,
                <<"expired">>,
                <<"cancelling">>,
                <<"cancelled">>
            ]}},
        {<<"cancelled_at">>, {one_of, [integer, null]}},
        {<<"cancelling_at">>, {one_of, [integer, null]}},
        {<<"completed_at">>, {one_of, [integer, null]}},
        {<<"error_file_id">>, {one_of, [string, null]}},
        {<<"errors">>, {one_of, [{model, <<"types.batch:Errors">>}, null]}},
        {<<"expired_at">>, {one_of, [integer, null]}},
        {<<"expires_at">>, {one_of, [integer, null]}},
        {<<"failed_at">>, {one_of, [integer, null]}},
        {<<"finalizing_at">>, {one_of, [integer, null]}},
        {<<"in_progress_at">>, {one_of, [integer, null]}},
        {<<"metadata">>, {one_of, [{object, string}, null]}},
        {<<"model">>, {one_of, [string, null]}},
        {<<"output_file_id">>, {one_of, [string, null]}},
        {<<"request_counts">>,
            {one_of, [{model, <<"types.batch_request_counts:BatchRequestCounts">>}, null]}},
        {<<"usage">>, {one_of, [{model, <<"types.batch_usage:BatchUsage">>}, null]}}
    ];
checks({chat, <<"types.batch:Errors">>}) ->
    [
        {<<"data">>, {one_of, [{array, {model, <<"types.batch_error:BatchError">>}}, null]}},
        {<<"object">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.batch_error:BatchError">>}) ->
    [
        {<<"code">>, {one_of, [string, null]}},
        {<<"line">>, {one_of, [integer, null]}},
        {<<"message">>, {one_of, [string, null]}},
        {<<"param">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.batch_request_counts:BatchRequestCounts">>}) ->
    [
        {<<"completed">>, integer},
        {<<"failed">>, integer},
        {<<"total">>, integer}
    ];
checks({chat, <<"types.batch_usage:BatchUsage">>}) ->
    [
        {<<"input_tokens">>, integer},
        {<<"input_tokens_details">>, {model, <<"types.batch_usage:InputTokensDetails">>}},
        {<<"output_tokens">>, integer},
        {<<"output_tokens_details">>, {model, <<"types.batch_usage:OutputTokensDetails">>}},
        {<<"total_tokens">>, integer}
    ];
checks({chat, <<"types.batch_usage:InputTokensDetails">>}) ->
    [{<<"cached_tokens">>, integer}];
checks({chat, <<"types.batch_usage:OutputTokensDetails">>}) ->
    [{<<"reasoning_tokens">>, integer}];
checks({chat, <<"types.fine_tuning.alpha.grader_run_response:GraderRunResponse">>}) ->
    [
        {<<"metadata">>, {model, <<"types.fine_tuning.alpha.grader_run_response:Metadata">>}},
        {<<"model_grader_token_usage_per_model">>, {object, any}},
        {<<"reward">>, number},
        {<<"sub_rewards">>, {object, any}}
    ];
checks({chat, <<"types.fine_tuning.alpha.grader_run_response:Metadata">>}) ->
    [
        {<<"errors">>, {model, <<"types.fine_tuning.alpha.grader_run_response:MetadataErrors">>}},
        {<<"execution_time">>, number},
        {<<"name">>, string},
        {<<"sampled_model_name">>, {one_of, [string, null]}},
        {<<"scores">>, {object, any}},
        {<<"token_usage">>, {one_of, [integer, null]}},
        {<<"type">>, string}
    ];
checks({chat, <<"types.fine_tuning.alpha.grader_run_response:MetadataErrors">>}) ->
    [
        {<<"formula_parse_error">>, boolean},
        {<<"invalid_variable_error">>, boolean},
        {<<"model_grader_parse_error">>, boolean},
        {<<"model_grader_refusal_error">>, boolean},
        {<<"model_grader_server_error">>, boolean},
        {<<"model_grader_server_error_details">>, {one_of, [string, null]}},
        {<<"other_error">>, boolean},
        {<<"python_grader_runtime_error">>, boolean},
        {<<"python_grader_runtime_error_details">>, {one_of, [string, null]}},
        {<<"python_grader_server_error">>, boolean},
        {<<"python_grader_server_error_type">>, {one_of, [string, null]}},
        {<<"sample_parse_error">>, boolean},
        {<<"truncated_observation_error">>, boolean},
        {<<"unresponsive_reward_error">>, boolean}
    ];
checks({chat, <<"types.fine_tuning.alpha.grader_validate_response:GraderValidateResponse">>}) ->
    [
        {<<"grader">>,
            {one_of, [
                {model, <<"types.graders.string_check_grader:StringCheckGrader">>},
                {model, <<"types.graders.text_similarity_grader:TextSimilarityGrader">>},
                {model, <<"types.graders.python_grader:PythonGrader">>},
                {model, <<"types.graders.score_model_grader:ScoreModelGrader">>},
                {model, <<"types.graders.multi_grader:MultiGrader">>},
                null
            ]}}
    ];
checks(
    {chat, <<"types.fine_tuning.checkpoints.permission_create_response:PermissionCreateResponse">>}
) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"object">>, {enum, [<<"checkpoint.permission">>]}},
        {<<"project_id">>, string}
    ];
checks(
    {chat, <<"types.fine_tuning.checkpoints.permission_delete_response:PermissionDeleteResponse">>}
) ->
    [
        {<<"id">>, string},
        {<<"deleted">>, boolean},
        {<<"object">>, {enum, [<<"checkpoint.permission">>]}}
    ];
checks({chat, <<"types.fine_tuning.checkpoints.permission_list_response:PermissionListResponse">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"object">>, {enum, [<<"checkpoint.permission">>]}},
        {<<"project_id">>, string}
    ];
checks({chat, <<"types.fine_tuning.checkpoints.permission_retrieve_response:Data">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"object">>, {enum, [<<"checkpoint.permission">>]}},
        {<<"project_id">>, string}
    ];
checks(
    {chat,
        <<"types.fine_tuning.checkpoints.permission_retrieve_response:PermissionRetrieveResponse">>}
) ->
    [
        {<<"data">>,
            {array, {model, <<"types.fine_tuning.checkpoints.permission_retrieve_response:Data">>}}},
        {<<"has_more">>, boolean},
        {<<"object">>, {enum, [<<"list">>]}},
        {<<"first_id">>, {one_of, [string, null]}},
        {<<"last_id">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.fine_tuning.dpo_hyperparameters:DpoHyperparameters">>}) ->
    [
        {<<"batch_size">>, {one_of, [{enum, [<<"auto">>]}, integer, null]}},
        {<<"beta">>, {one_of, [{enum, [<<"auto">>]}, number, null]}},
        {<<"learning_rate_multiplier">>, {one_of, [{enum, [<<"auto">>]}, number, null]}},
        {<<"n_epochs">>, {one_of, [{enum, [<<"auto">>]}, integer, null]}}
    ];
checks({chat, <<"types.fine_tuning.dpo_method:DpoMethod">>}) ->
    [
        {<<"hyperparameters">>,
            {one_of, [
                {model, <<"types.fine_tuning.dpo_hyperparameters:DpoHyperparameters">>}, null
            ]}}
    ];
checks({chat, <<"types.fine_tuning.fine_tuning_job:Error">>}) ->
    [
        {<<"code">>, string},
        {<<"message">>, string},
        {<<"param">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.fine_tuning.fine_tuning_job:FineTuningJob">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"error">>, {one_of, [{model, <<"types.fine_tuning.fine_tuning_job:Error">>}, null]}},
        {<<"fine_tuned_model">>, {one_of, [string, null]}},
        {<<"finished_at">>, {one_of, [integer, null]}},
        {<<"hyperparameters">>, {model, <<"types.fine_tuning.fine_tuning_job:Hyperparameters">>}},
        {<<"model">>, string},
        {<<"object">>, {enum, [<<"fine_tuning.job">>]}},
        {<<"organization_id">>, string},
        {<<"result_files">>, {array, string}},
        {<<"seed">>, integer},
        {<<"status">>,
            {enum, [
                <<"validating_files">>,
                <<"queued">>,
                <<"running">>,
                <<"succeeded">>,
                <<"failed">>,
                <<"cancelled">>
            ]}},
        {<<"trained_tokens">>, {one_of, [integer, null]}},
        {<<"training_file">>, string},
        {<<"validation_file">>, {one_of, [string, null]}},
        {<<"estimated_finish">>, {one_of, [integer, null]}},
        {<<"integrations">>,
            {one_of, [
                {array,
                    {model,
                        <<"types.fine_tuning.fine_tuning_job_wandb_integration_object:FineTuningJobWandbIntegrationObject">>}},
                null
            ]}},
        {<<"metadata">>, {one_of, [{object, string}, null]}},
        {<<"method">>, {one_of, [{model, <<"types.fine_tuning.fine_tuning_job:Method">>}, null]}}
    ];
checks({chat, <<"types.fine_tuning.fine_tuning_job:Hyperparameters">>}) ->
    [
        {<<"batch_size">>, {one_of, [{enum, [<<"auto">>]}, integer, null]}},
        {<<"learning_rate_multiplier">>, {one_of, [{enum, [<<"auto">>]}, number, null]}},
        {<<"n_epochs">>, {one_of, [{enum, [<<"auto">>]}, integer, null]}}
    ];
checks({chat, <<"types.fine_tuning.fine_tuning_job:Method">>}) ->
    [
        {<<"type">>, {enum, [<<"supervised">>, <<"dpo">>, <<"reinforcement">>]}},
        {<<"dpo">>, {one_of, [{model, <<"types.fine_tuning.dpo_method:DpoMethod">>}, null]}},
        {<<"reinforcement">>,
            {one_of, [
                {model, <<"types.fine_tuning.reinforcement_method:ReinforcementMethod">>}, null
            ]}},
        {<<"supervised">>,
            {one_of, [{model, <<"types.fine_tuning.supervised_method:SupervisedMethod">>}, null]}}
    ];
checks({chat, <<"types.fine_tuning.fine_tuning_job_event:FineTuningJobEvent">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"level">>, {enum, [<<"info">>, <<"warn">>, <<"error">>]}},
        {<<"message">>, string},
        {<<"object">>, {enum, [<<"fine_tuning.job.event">>]}},
        {<<"data">>, {one_of, [any, null]}},
        {<<"type">>, {one_of, [{enum, [<<"message">>, <<"metrics">>]}, null]}}
    ];
checks(
    {chat, <<"types.fine_tuning.fine_tuning_job_wandb_integration:FineTuningJobWandbIntegration">>}
) ->
    [
        {<<"project">>, string},
        {<<"entity">>, {one_of, [string, null]}},
        {<<"name">>, {one_of, [string, null]}},
        {<<"tags">>, {one_of, [{array, string}, null]}}
    ];
checks(
    {chat,
        <<"types.fine_tuning.fine_tuning_job_wandb_integration_object:FineTuningJobWandbIntegrationObject">>}
) ->
    [
        {<<"type">>, {enum, [<<"wandb">>]}},
        {<<"wandb">>,
            {model,
                <<"types.fine_tuning.fine_tuning_job_wandb_integration:FineTuningJobWandbIntegration">>}}
    ];
checks({chat, <<"types.fine_tuning.jobs.fine_tuning_job_checkpoint:FineTuningJobCheckpoint">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"fine_tuned_model_checkpoint">>, string},
        {<<"fine_tuning_job_id">>, string},
        {<<"metrics">>, {model, <<"types.fine_tuning.jobs.fine_tuning_job_checkpoint:Metrics">>}},
        {<<"object">>, {enum, [<<"fine_tuning.job.checkpoint">>]}},
        {<<"step_number">>, integer}
    ];
checks({chat, <<"types.fine_tuning.jobs.fine_tuning_job_checkpoint:Metrics">>}) ->
    [
        {<<"full_valid_loss">>, {one_of, [number, null]}},
        {<<"full_valid_mean_token_accuracy">>, {one_of, [number, null]}},
        {<<"step">>, {one_of, [number, null]}},
        {<<"train_loss">>, {one_of, [number, null]}},
        {<<"train_mean_token_accuracy">>, {one_of, [number, null]}},
        {<<"valid_loss">>, {one_of, [number, null]}},
        {<<"valid_mean_token_accuracy">>, {one_of, [number, null]}}
    ];
checks({chat, <<"types.fine_tuning.reinforcement_hyperparameters:ReinforcementHyperparameters">>}) ->
    [
        {<<"batch_size">>, {one_of, [{enum, [<<"auto">>]}, integer, null]}},
        {<<"compute_multiplier">>, {one_of, [{enum, [<<"auto">>]}, number, null]}},
        {<<"eval_interval">>, {one_of, [{enum, [<<"auto">>]}, integer, null]}},
        {<<"eval_samples">>, {one_of, [{enum, [<<"auto">>]}, integer, null]}},
        {<<"learning_rate_multiplier">>, {one_of, [{enum, [<<"auto">>]}, number, null]}},
        {<<"n_epochs">>, {one_of, [{enum, [<<"auto">>]}, integer, null]}},
        {<<"reasoning_effort">>,
            {one_of, [{enum, [<<"default">>, <<"low">>, <<"medium">>, <<"high">>]}, null]}}
    ];
checks({chat, <<"types.fine_tuning.reinforcement_method:ReinforcementMethod">>}) ->
    [
        {<<"grader">>,
            {one_of, [
                {model, <<"types.graders.string_check_grader:StringCheckGrader">>},
                {model, <<"types.graders.text_similarity_grader:TextSimilarityGrader">>},
                {model, <<"types.graders.python_grader:PythonGrader">>},
                {model, <<"types.graders.score_model_grader:ScoreModelGrader">>},
                {model, <<"types.graders.multi_grader:MultiGrader">>}
            ]}},
        {<<"hyperparameters">>,
            {one_of, [
                {model,
                    <<"types.fine_tuning.reinforcement_hyperparameters:ReinforcementHyperparameters">>},
                null
            ]}}
    ];
checks({chat, <<"types.fine_tuning.supervised_hyperparameters:SupervisedHyperparameters">>}) ->
    [
        {<<"batch_size">>, {one_of, [{enum, [<<"auto">>]}, integer, null]}},
        {<<"learning_rate_multiplier">>, {one_of, [{enum, [<<"auto">>]}, number, null]}},
        {<<"n_epochs">>, {one_of, [{enum, [<<"auto">>]}, integer, null]}}
    ];
checks({chat, <<"types.fine_tuning.supervised_method:SupervisedMethod">>}) ->
    [
        {<<"hyperparameters">>,
            {one_of, [
                {model,
                    <<"types.fine_tuning.supervised_hyperparameters:SupervisedHyperparameters">>},
                null
            ]}}
    ];
checks({chat, <<"types.graders.label_model_grader:Input">>}) ->
    [
        {<<"content">>,
            {one_of, [
                string,
                {model, <<"types.responses.response_input_text:ResponseInputText">>},
                {model, <<"types.graders.label_model_grader:InputContentOutputText">>},
                {model, <<"types.graders.label_model_grader:InputContentInputImage">>},
                {model, <<"types.responses.response_input_audio:ResponseInputAudio">>},
                {array,
                    {one_of, [
                        string,
                        {model, <<"types.responses.response_input_text:ResponseInputText">>},
                        {model, <<"types.graders.grader_inputs:GraderInputItemOutputText">>},
                        {model, <<"types.graders.grader_inputs:GraderInputItemInputImage">>},
                        {model, <<"types.responses.response_input_audio:ResponseInputAudio">>}
                    ]}}
            ]}},
        {<<"role">>, {enum, [<<"user">>, <<"assistant">>, <<"system">>, <<"developer">>]}},
        {<<"type">>, {one_of, [{enum, [<<"message">>]}, null]}}
    ];
checks({chat, <<"types.graders.label_model_grader:InputContentInputImage">>}) ->
    [
        {<<"image_url">>, string},
        {<<"type">>, {enum, [<<"input_image">>]}},
        {<<"detail">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.graders.label_model_grader:InputContentOutputText">>}) ->
    [
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"output_text">>]}}
    ];
checks({chat, <<"types.graders.label_model_grader:LabelModelGrader">>}) ->
    [
        {<<"input">>, {array, {model, <<"types.graders.label_model_grader:Input">>}}},
        {<<"labels">>, {array, string}},
        {<<"model">>, string},
        {<<"name">>, string},
        {<<"passing_labels">>, {array, string}},
        {<<"type">>, {enum, [<<"label_model">>]}}
    ];
checks({chat, <<"types.graders.multi_grader:MultiGrader">>}) ->
    [
        {<<"calculate_output">>, string},
        {<<"graders">>,
            {one_of, [
                {model, <<"types.graders.string_check_grader:StringCheckGrader">>},
                {model, <<"types.graders.text_similarity_grader:TextSimilarityGrader">>},
                {model, <<"types.graders.python_grader:PythonGrader">>},
                {model, <<"types.graders.score_model_grader:ScoreModelGrader">>},
                {model, <<"types.graders.label_model_grader:LabelModelGrader">>}
            ]}},
        {<<"name">>, string},
        {<<"type">>, {enum, [<<"multi">>]}}
    ];
checks({chat, <<"types.graders.python_grader:PythonGrader">>}) ->
    [
        {<<"name">>, string},
        {<<"source">>, string},
        {<<"type">>, {enum, [<<"python">>]}},
        {<<"image_tag">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.graders.score_model_grader:Input">>}) ->
    [
        {<<"content">>,
            {one_of, [
                string,
                {model, <<"types.responses.response_input_text:ResponseInputText">>},
                {model, <<"types.graders.score_model_grader:InputContentOutputText">>},
                {model, <<"types.graders.score_model_grader:InputContentInputImage">>},
                {model, <<"types.responses.response_input_audio:ResponseInputAudio">>},
                {array,
                    {one_of, [
                        string,
                        {model, <<"types.responses.response_input_text:ResponseInputText">>},
                        {model, <<"types.graders.grader_inputs:GraderInputItemOutputText">>},
                        {model, <<"types.graders.grader_inputs:GraderInputItemInputImage">>},
                        {model, <<"types.responses.response_input_audio:ResponseInputAudio">>}
                    ]}}
            ]}},
        {<<"role">>, {enum, [<<"user">>, <<"assistant">>, <<"system">>, <<"developer">>]}},
        {<<"type">>, {one_of, [{enum, [<<"message">>]}, null]}}
    ];
checks({chat, <<"types.graders.score_model_grader:InputContentInputImage">>}) ->
    [
        {<<"image_url">>, string},
        {<<"type">>, {enum, [<<"input_image">>]}},
        {<<"detail">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.graders.score_model_grader:InputContentOutputText">>}) ->
    [
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"output_text">>]}}
    ];
checks({chat, <<"types.graders.score_model_grader:SamplingParams">>}) ->
    [
        {<<"max_completions_tokens">>, {one_of, [integer, null]}},
        {<<"reasoning_effort">>,
            {one_of, [
                {enum, [
                    <<"none">>,
                    <<"minimal">>,
                    <<"low">>,
                    <<"medium">>,
                    <<"high">>,
                    <<"xhigh">>,
                    <<"max">>
                ]},
                null
            ]}},
        {<<"seed">>, {one_of, [integer, null]}},
        {<<"temperature">>, {one_of, [number, null]}},
        {<<"top_p">>, {one_of, [number, null]}}
    ];
checks({chat, <<"types.graders.score_model_grader:ScoreModelGrader">>}) ->
    [
        {<<"input">>, {array, {model, <<"types.graders.score_model_grader:Input">>}}},
        {<<"model">>, string},
        {<<"name">>, string},
        {<<"type">>, {enum, [<<"score_model">>]}},
        {<<"range">>, {one_of, [{array, number}, null]}},
        {<<"sampling_params">>,
            {one_of, [{model, <<"types.graders.score_model_grader:SamplingParams">>}, null]}}
    ];
checks({chat, <<"types.graders.string_check_grader:StringCheckGrader">>}) ->
    [
        {<<"input">>, string},
        {<<"name">>, string},
        {<<"operation">>, {enum, [<<"eq">>, <<"ne">>, <<"like">>, <<"ilike">>]}},
        {<<"reference">>, string},
        {<<"type">>, {enum, [<<"string_check">>]}}
    ];
checks({chat, <<"types.graders.text_similarity_grader:TextSimilarityGrader">>}) ->
    [
        {<<"evaluation_metric">>,
            {enum, [
                <<"cosine">>,
                <<"fuzzy_match">>,
                <<"bleu">>,
                <<"gleu">>,
                <<"meteor">>,
                <<"rouge_1">>,
                <<"rouge_2">>,
                <<"rouge_3">>,
                <<"rouge_4">>,
                <<"rouge_5">>,
                <<"rouge_l">>
            ]}},
        {<<"input">>, string},
        {<<"name">>, string},
        {<<"reference">>, string},
        {<<"type">>, {enum, [<<"text_similarity">>]}}
    ];
checks({chat, <<"types.other_file_chunking_strategy_object:OtherFileChunkingStrategyObject">>}) ->
    [{<<"type">>, {enum, [<<"other">>]}}];
checks({chat, <<"types.responses.response_input_audio:InputAudio">>}) ->
    [
        {<<"data">>, string},
        {<<"format">>, {enum, [<<"mp3">>, <<"wav">>]}}
    ];
checks({chat, <<"types.responses.response_input_audio:ResponseInputAudio">>}) ->
    [
        {<<"input_audio">>, {model, <<"types.responses.response_input_audio:InputAudio">>}},
        {<<"type">>, {enum, [<<"input_audio">>]}}
    ];
checks({chat, <<"types.static_file_chunking_strategy:StaticFileChunkingStrategy">>}) ->
    [
        {<<"chunk_overlap_tokens">>, integer},
        {<<"max_chunk_size_tokens">>, integer}
    ];
checks({chat, <<"types.static_file_chunking_strategy_object:StaticFileChunkingStrategyObject">>}) ->
    [
        {<<"static">>,
            {model, <<"types.static_file_chunking_strategy:StaticFileChunkingStrategy">>}},
        {<<"type">>, {enum, [<<"static">>]}}
    ];
checks({chat, <<"types.vector_store:ExpiresAfter">>}) ->
    [
        {<<"anchor">>, {enum, [<<"last_active_at">>]}},
        {<<"days">>, integer}
    ];
checks({chat, <<"types.vector_store:FileCounts">>}) ->
    [
        {<<"cancelled">>, integer},
        {<<"completed">>, integer},
        {<<"failed">>, integer},
        {<<"in_progress">>, integer},
        {<<"total">>, integer}
    ];
checks({chat, <<"types.vector_store:VectorStore">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"file_counts">>, {model, <<"types.vector_store:FileCounts">>}},
        {<<"last_active_at">>, {one_of, [integer, null]}},
        {<<"metadata">>, {one_of, [{object, string}, null]}},
        {<<"name">>, string},
        {<<"object">>, {enum, [<<"vector_store">>]}},
        {<<"status">>, {enum, [<<"expired">>, <<"in_progress">>, <<"completed">>]}},
        {<<"usage_bytes">>, integer},
        {<<"expires_after">>, {one_of, [{model, <<"types.vector_store:ExpiresAfter">>}, null]}},
        {<<"expires_at">>, {one_of, [integer, null]}}
    ];
checks({chat, <<"types.vector_store_deleted:VectorStoreDeleted">>}) ->
    [
        {<<"id">>, string},
        {<<"deleted">>, boolean},
        {<<"object">>, {enum, [<<"vector_store.deleted">>]}}
    ];
checks({chat, <<"types.vector_store_search_response:Content">>}) ->
    [
        {<<"text">>, string},
        {<<"type">>, {enum, [<<"text">>]}}
    ];
checks({chat, <<"types.vector_store_search_response:VectorStoreSearchResponse">>}) ->
    [
        {<<"attributes">>, {one_of, [{object, {one_of, [string, number, boolean]}}, null]}},
        {<<"content">>, {array, {model, <<"types.vector_store_search_response:Content">>}}},
        {<<"file_id">>, string},
        {<<"filename">>, string},
        {<<"score">>, number}
    ];
checks({chat, <<"types.vector_stores.file_content_response:FileContentResponse">>}) ->
    [
        {<<"text">>, {one_of, [string, null]}},
        {<<"type">>, {one_of, [string, null]}}
    ];
checks({chat, <<"types.vector_stores.vector_store_file:LastError">>}) ->
    [
        {<<"code">>, {enum, [<<"server_error">>, <<"unsupported_file">>, <<"invalid_file">>]}},
        {<<"message">>, string}
    ];
checks({chat, <<"types.vector_stores.vector_store_file:VectorStoreFile">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"last_error">>,
            {one_of, [{model, <<"types.vector_stores.vector_store_file:LastError">>}, null]}},
        {<<"object">>, {enum, [<<"vector_store.file">>]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"cancelled">>, <<"failed">>]}},
        {<<"usage_bytes">>, integer},
        {<<"vector_store_id">>, string},
        {<<"attributes">>, {one_of, [{object, {one_of, [string, number, boolean]}}, null]}},
        {<<"chunking_strategy">>,
            {one_of, [
                {one_of, [
                    {model,
                        <<"types.static_file_chunking_strategy_object:StaticFileChunkingStrategyObject">>},
                    {model,
                        <<"types.other_file_chunking_strategy_object:OtherFileChunkingStrategyObject">>}
                ]},
                null
            ]}}
    ];
checks({chat, <<"types.vector_stores.vector_store_file_batch:FileCounts">>}) ->
    [
        {<<"cancelled">>, integer},
        {<<"completed">>, integer},
        {<<"failed">>, integer},
        {<<"in_progress">>, integer},
        {<<"total">>, integer}
    ];
checks({chat, <<"types.vector_stores.vector_store_file_batch:VectorStoreFileBatch">>}) ->
    [
        {<<"id">>, string},
        {<<"created_at">>, integer},
        {<<"file_counts">>, {model, <<"types.vector_stores.vector_store_file_batch:FileCounts">>}},
        {<<"object">>, {enum, [<<"vector_store.files_batch">>]}},
        {<<"status">>, {enum, [<<"in_progress">>, <<"completed">>, <<"cancelled">>, <<"failed">>]}},
        {<<"vector_store_id">>, string}
    ];
checks({chat, <<"types.vector_stores.vector_store_file_deleted:VectorStoreFileDeleted">>}) ->
    [
        {<<"id">>, string},
        {<<"deleted">>, boolean},
        {<<"object">>, {enum, [<<"vector_store.file.deleted">>]}}
    ];
checks({chat, <<"types.graders.grader_inputs:GraderInputItemOutputText">>}) ->
    [{<<"text">>, string}, {<<"type">>, {enum, [<<"output_text">>]}}];
checks({chat, <<"types.graders.grader_inputs:GraderInputItemInputImage">>}) ->
    [
        {<<"image_url">>, string},
        {<<"type">>, {enum, [<<"input_image">>]}},
        {<<"detail">>, {one_of, [string, null]}}
    ];
checks(_) ->
    [].

response_item_type() ->
    {chat_union, [
        {<<"message">>,
            {chat, <<"types.responses.response_input_message_item:ResponseInputMessageItem">>}},
        {<<"message">>,
            {chat, <<"types.responses.response_output_message:ResponseOutputMessage">>}},
        {<<"file_search_call">>,
            {chat, <<"types.responses.response_file_search_tool_call:ResponseFileSearchToolCall">>}},
        {<<"computer_call">>,
            {chat, <<"types.responses.response_computer_tool_call:ResponseComputerToolCall">>}},
        {<<"computer_call_output">>,
            {chat,
                <<"types.responses.response_computer_tool_call_output_item:ResponseComputerToolCallOutputItem">>}},
        {<<"web_search_call">>,
            {chat, <<"types.responses.response_function_web_search:ResponseFunctionWebSearch">>}},
        {<<"function_call">>,
            {chat,
                <<"types.responses.response_function_tool_call_item:ResponseFunctionToolCallItem">>}},
        {<<"function_call_output">>,
            {chat,
                <<"types.responses.response_function_tool_call_output_item:ResponseFunctionToolCallOutputItem">>}},
        {<<"tool_search_call">>,
            {chat, <<"types.responses.response_tool_search_call:ResponseToolSearchCall">>}},
        {<<"tool_search_output">>,
            {chat,
                <<"types.responses.response_tool_search_output_item:ResponseToolSearchOutputItem">>}},
        {<<"additional_tools">>, {chat, <<"types.responses.response_item:AdditionalTools">>}},
        {<<"configuration_update">>,
            {chat,
                <<"types.responses.response_configuration_update_item:ResponseConfigurationUpdateItem">>}},
        {<<"reasoning">>,
            {chat, <<"types.responses.response_reasoning_item:ResponseReasoningItem">>}},
        {<<"program">>, {chat, <<"types.responses.response_item:Program">>}},
        {<<"program_output">>, {chat, <<"types.responses.response_item:ProgramOutput">>}},
        {<<"compaction">>,
            {chat, <<"types.responses.response_compaction_item:ResponseCompactionItem">>}},
        {<<"image_generation_call">>,
            {chat, <<"types.responses.response_item:ImageGenerationCall">>}},
        {<<"code_interpreter_call">>,
            {chat,
                <<"types.responses.response_code_interpreter_tool_call:ResponseCodeInterpreterToolCall">>}},
        {<<"local_shell_call">>, {chat, <<"types.responses.response_item:LocalShellCall">>}},
        {<<"local_shell_call_output">>,
            {chat, <<"types.responses.response_item:LocalShellCallOutput">>}},
        {<<"shell_call">>,
            {chat,
                <<"types.responses.response_function_shell_tool_call:ResponseFunctionShellToolCall">>}},
        {<<"shell_call_output">>,
            {chat,
                <<"types.responses.response_function_shell_tool_call_output:ResponseFunctionShellToolCallOutput">>}},
        {<<"apply_patch_call">>,
            {chat, <<"types.responses.response_apply_patch_tool_call:ResponseApplyPatchToolCall">>}},
        {<<"apply_patch_call_output">>,
            {chat,
                <<"types.responses.response_apply_patch_tool_call_output:ResponseApplyPatchToolCallOutput">>}},
        {<<"mcp_list_tools">>, {chat, <<"types.responses.response_item:McpListTools">>}},
        {<<"mcp_approval_request">>,
            {chat, <<"types.responses.response_item:McpApprovalRequest">>}},
        {<<"mcp_approval_response">>,
            {chat, <<"types.responses.response_item:McpApprovalResponse">>}},
        {<<"mcp_call">>, {chat, <<"types.responses.response_item:McpCall">>}},
        {<<"custom_tool_call">>,
            {chat, <<"types.responses.response_custom_tool_call_item:ResponseCustomToolCallItem">>}},
        {<<"custom_tool_call_output">>,
            {chat,
                <<"types.responses.response_custom_tool_call_output_item:ResponseCustomToolCallOutputItem">>}}
    ]}.

%% Explicit descriptors for the audited ordinary Responses subset only.
%% Audited pinned event-root descriptors; nested unsupported models remain JSON-native.
chat_event_fields(<<"chunk">>) ->
    fields({chat, <<"lib.streaming.chat._events:ChunkEvent">>});
chat_event_fields(<<"content.delta">>) ->
    fields({chat, <<"lib.streaming.chat._events:ContentDeltaEvent">>});
chat_event_fields(<<"content.done">>) ->
    fields({chat, <<"lib.streaming.chat._events:ContentDoneEvent">>});
chat_event_fields(<<"refusal.delta">>) ->
    fields({chat, <<"lib.streaming.chat._events:RefusalDeltaEvent">>});
chat_event_fields(<<"refusal.done">>) ->
    fields({chat, <<"lib.streaming.chat._events:RefusalDoneEvent">>});
chat_event_fields(<<"tool_calls.function.arguments.delta">>) ->
    fields({chat, <<"lib.streaming.chat._events:FunctionToolCallArgumentsDeltaEvent">>});
chat_event_fields(<<"tool_calls.function.arguments.done">>) ->
    fields({chat, <<"lib.streaming.chat._events:FunctionToolCallArgumentsDoneEvent">>});
chat_event_fields(<<"logprobs.content.delta">>) ->
    fields({chat, <<"lib.streaming.chat._events:LogprobsContentDeltaEvent">>});
chat_event_fields(<<"logprobs.content.done">>) ->
    fields({chat, <<"lib.streaming.chat._events:LogprobsContentDoneEvent">>});
chat_event_fields(<<"logprobs.refusal.delta">>) ->
    fields({chat, <<"lib.streaming.chat._events:LogprobsRefusalDeltaEvent">>});
chat_event_fields(<<"logprobs.refusal.done">>) ->
    fields({chat, <<"lib.streaming.chat._events:LogprobsRefusalDoneEvent">>});
chat_event_fields(_) ->
    [].

event_fields(<<"response.audio.delta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.audio.done">>) ->
    [
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.audio.transcript.delta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.audio.transcript.done">>) ->
    [
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.code_interpreter_call_code.delta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.code_interpreter_call_code.done">>) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.code_interpreter_call.completed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.code_interpreter_call.in_progress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.code_interpreter_call.interpreting">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.compaction.compacting">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.completed">>) ->
    [
        {<<"response">>, <<"response">>, required, responses},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"reasoning_text">>) ->
    [{<<"text">>, <<"text">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
event_fields(<<"response.content_part.added">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required, content},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.content_part.done">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required, content},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.created">>) ->
    [
        {<<"response">>, <<"response">>, required, responses},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.custom_tool_call_input.delta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.custom_tool_call_input.done">>) ->
    [
        {<<"input">>, <<"input">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"error">>) ->
    [
        {<<"code">>, <<"code">>, null, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"param">>, <<"param">>, null, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.failed">>) ->
    [
        {<<"response">>, <<"response">>, required, responses},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.file_search_call.completed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.file_search_call.in_progress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.file_search_call.searching">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.function_call_arguments.delta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"snapshot">>, <<"snapshot">>, required, raw}
    ];
event_fields(<<"response.function_call_arguments.done">>) ->
    [
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.image_generation_call.completed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.image_generation_call.generating">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.image_generation_call.in_progress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.image_generation_call.partial_image">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"partial_image_b64">>, <<"partial_image_b64">>, required, raw},
        {<<"partial_image_index">>, <<"partial_image_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"background">>, <<"background">>, null, raw},
        {<<"output_format">>, <<"output_format">>, null, raw},
        {<<"quality">>, <<"quality">>, null, raw},
        {<<"size">>, <<"size">>, null, raw}
    ];
event_fields(<<"response.in_progress">>) ->
    [
        {<<"response">>, <<"response">>, required, responses},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.incomplete">>) ->
    [
        {<<"response">>, <<"response">>, required, responses},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.mcp_call_arguments.delta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.mcp_call_arguments.done">>) ->
    [
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.mcp_call.completed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.mcp_call.failed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.mcp_call.in_progress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.mcp_list_tools.completed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.mcp_list_tools.failed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.mcp_list_tools.in_progress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.output_item.added">>) ->
    [
        {<<"item">>, <<"item">>, required, output},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.output_item.done">>) ->
    [
        {<<"item">>, <<"item">>, required, output},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"file_citation">>) ->
    [
        {<<"file_id">>, <<"file_id">>, required, raw},
        {<<"filename">>, <<"filename">>, required, raw},
        {<<"index">>, <<"index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"url_citation">>) ->
    [
        {<<"end_index">>, <<"end_index">>, required, raw},
        {<<"start_index">>, <<"start_index">>, required, raw},
        {<<"title">>, <<"title">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"url">>, <<"url">>, required, raw}
    ];
event_fields(<<"container_file_citation">>) ->
    [
        {<<"container_id">>, <<"container_id">>, required, raw},
        {<<"end_index">>, <<"end_index">>, required, raw},
        {<<"file_id">>, <<"file_id">>, required, raw},
        {<<"filename">>, <<"filename">>, required, raw},
        {<<"start_index">>, <<"start_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"file_path">>) ->
    [
        {<<"file_id">>, <<"file_id">>, required, raw},
        {<<"index">>, <<"index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.output_text.annotation.added">>) ->
    [
        {<<"annotation">>, <<"annotation">>, null, raw},
        {<<"annotation_index">>, <<"annotation_index">>, required, raw},
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.queued">>) ->
    [
        {<<"response">>, <<"response">>, required, responses},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"summary_text">>) ->
    [{<<"text">>, <<"text">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
event_fields(<<"response.reasoning_summary_part.added">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required, content},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.reasoning_summary_part.done">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required, content},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"status">>, <<"status">>, null, raw}
    ];
event_fields(<<"response.reasoning_summary_text.delta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.reasoning_summary_text.done">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.reasoning_text.delta">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.reasoning_text.done">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.refusal.delta">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.refusal.done">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"refusal">>, <<"refusal">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.shell_call_command.added">>) ->
    [
        {<<"command">>, <<"command">>, required, raw},
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.shell_call_command.delta">>) ->
    [
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"obfuscation">>, <<"obfuscation">>, null, raw}
    ];
event_fields(<<"response.shell_call_command.done">>) ->
    [
        {<<"command">>, <<"command">>, required, raw},
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.shell_call_output_content.delta">>) ->
    [
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"timeout">>) ->
    [{<<"type">>, <<"type">>, required, raw}];
event_fields(<<"exit">>) ->
    [{<<"exit_code">>, <<"exit_code">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
event_fields(<<"response.shell_call_output_content.done">>) ->
    [
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output">>, <<"output">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.steer.accepted">>) ->
    [
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"steer">>, <<"steer">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
event_fields(<<"response.steer">>) ->
    [
        {<<"input">>, <<"input">>, required, raw},
        {<<"previous_response_id">>, <<"previous_response_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"invalid_request_error">>) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.steer.failed">>) ->
    [
        {<<"error">>, <<"error">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"steer">>, <<"steer">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
event_fields(<<"response.steer.pending">>) ->
    [
        {<<"reason">>, <<"reason">>, required, raw},
        {<<"required_input">>, <<"required_input">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"steer">>, <<"steer">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
event_fields(<<"response.output_text.delta">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"logprobs">>, <<"logprobs">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"snapshot">>, <<"snapshot">>, required, raw}
    ];
event_fields(<<"response.output_text.done">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"logprobs">>, <<"logprobs">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"parsed">>, <<"parsed">>, null, raw}
    ];
event_fields(<<"response.web_search_call.completed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.web_search_call.in_progress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(<<"response.web_search_call.searching">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
event_fields(_) ->
    [].

fields({page_model, Kind, Item}) ->
    Child =
        case Item of
            json -> raw;
            _ -> Item
        end,
    Base = [{<<"data">>, <<"data">>, required, {list, Child}}],
    case Kind of
        single ->
            Base ++ [{<<"object">>, <<"object">>, required, raw}];
        cursor ->
            Base ++ [{<<"has_more">>, <<"has_more">>, null, raw}];
        conversation_cursor ->
            Base ++
                [
                    {<<"has_more">>, <<"has_more">>, null, raw},
                    {<<"last_id">>, <<"last_id">>, null, raw}
                ];
        _ ->
            Base ++
                [{<<"has_more">>, <<"has_more">>, null, raw}, {<<"next">>, <<"next">>, null, raw}]
    end;
fields(chat_completion) ->
    fields({chat, <<"types.chat.chat_completion:ChatCompletion">>});
fields(chat_completion_deleted) ->
    fields({chat, <<"types.chat.chat_completion_deleted:ChatCompletionDeleted">>});
fields(chat_chunk) ->
    fields({chat, <<"types.chat.chat_completion_chunk:ChatCompletionChunk">>});
fields(parsed_chat_completion) ->
    fields({chat, <<"lib.streaming.chat._types:ParsedChatCompletion[object]">>});
fields({chat, <<"lib.streaming.chat._events:ChunkEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"chunk">>, <<"chunk">>, required,
            {chat, <<"types.chat.chat_completion_chunk:ChatCompletionChunk">>}},
        {<<"snapshot">>, <<"snapshot">>, required,
            {chat, <<"lib.streaming.chat._types:ParsedChatCompletion[object]">>}}
    ];
fields({chat, <<"lib.streaming.chat._events:ContentDeltaEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"snapshot">>, <<"snapshot">>, required, raw},
        {<<"parsed">>, <<"parsed">>, null, chat_parsed}
    ];
fields({chat, <<"lib.streaming.chat._events:ContentDoneEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"content">>, <<"content">>, required, raw},
        {<<"parsed">>, <<"parsed">>, null, chat_parsed}
    ];
fields({chat, <<"lib.streaming.chat._events:FunctionToolCallArgumentsDeltaEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"index">>, <<"index">>, required, raw},
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"parsed_arguments">>, <<"parsed_arguments">>, required, chat_parsed},
        {<<"arguments_delta">>, <<"arguments_delta">>, required, raw}
    ];
fields({chat, <<"lib.streaming.chat._events:FunctionToolCallArgumentsDoneEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"index">>, <<"index">>, required, raw},
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"parsed_arguments">>, <<"parsed_arguments">>, required, chat_parsed}
    ];
fields({chat, <<"lib.streaming.chat._events:LogprobsContentDeltaEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"content">>, <<"content">>, required,
            {list,
                {chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}}},
        {<<"snapshot">>, <<"snapshot">>, required,
            {list,
                {chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}}}
    ];
fields({chat, <<"lib.streaming.chat._events:LogprobsContentDoneEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"content">>, <<"content">>, required,
            {list,
                {chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}}}
    ];
fields({chat, <<"lib.streaming.chat._events:LogprobsRefusalDeltaEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"refusal">>, <<"refusal">>, required,
            {list,
                {chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}}},
        {<<"snapshot">>, <<"snapshot">>, required,
            {list,
                {chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}}}
    ];
fields({chat, <<"lib.streaming.chat._events:LogprobsRefusalDoneEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"refusal">>, <<"refusal">>, required,
            {list,
                {chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}}}
    ];
fields({chat, <<"lib.streaming.chat._events:RefusalDeltaEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"snapshot">>, <<"snapshot">>, required, raw}
    ];
fields({chat, <<"lib.streaming.chat._events:RefusalDoneEvent">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"refusal">>, <<"refusal">>, required, raw}
    ];
fields({chat, <<"lib.streaming.chat._types:ParsedChatCompletion[object]">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"choices">>, <<"choices">>, required,
            {list, {chat, <<"types.chat.parsed_chat_completion:ParsedChoice[object]">>}}},
        {<<"created">>, <<"created">>, required, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"metadata">>, <<"metadata">>, null, raw},
        {<<"moderation">>, <<"moderation">>, null,
            {chat, <<"types.chat.chat_completion:Moderation">>}},
        {<<"service_tier">>, <<"service_tier">>, null, raw},
        {<<"system_fingerprint">>, <<"system_fingerprint">>, null, raw},
        {<<"usage">>, <<"usage">>, null, {chat, <<"types.completion_usage:CompletionUsage">>}}
    ];
fields({chat, <<"types.chat.chat_completion:ChatCompletion">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"choices">>, <<"choices">>, required,
            {list, {chat, <<"types.chat.chat_completion:Choice">>}}},
        {<<"created">>, <<"created">>, required, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"metadata">>, <<"metadata">>, null, raw},
        {<<"moderation">>, <<"moderation">>, null,
            {chat, <<"types.chat.chat_completion:Moderation">>}},
        {<<"service_tier">>, <<"service_tier">>, null, raw},
        {<<"system_fingerprint">>, <<"system_fingerprint">>, null, raw},
        {<<"usage">>, <<"usage">>, null, {chat, <<"types.completion_usage:CompletionUsage">>}}
    ];
fields({chat, <<"types.chat.chat_completion:Choice">>}) ->
    [
        {<<"finish_reason">>, <<"finish_reason">>, required, raw},
        {<<"index">>, <<"index">>, required, raw},
        {<<"logprobs">>, <<"logprobs">>, null,
            {chat, <<"types.chat.chat_completion:ChoiceLogprobs">>}},
        {<<"message">>, <<"message">>, required,
            {chat, <<"types.chat.chat_completion_message:ChatCompletionMessage">>}}
    ];
fields({chat, <<"types.chat.chat_completion:ChoiceLogprobs">>}) ->
    [
        {<<"content">>, <<"content">>, null,
            {list,
                {chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}}},
        {<<"refusal">>, <<"refusal">>, null,
            {list,
                {chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}}}
    ];
fields({chat, <<"types.chat.chat_completion:Moderation">>}) ->
    [
        {<<"input">>, <<"input">>, required,
            {chat_union, [
                {<<"moderation_results">>,
                    {chat, <<"types.chat.chat_completion:ModerationInputModerationResults">>}},
                {<<"error">>, {chat, <<"types.chat.chat_completion:ModerationInputError">>}}
            ]}},
        {<<"output">>, <<"output">>, required,
            {chat_union, [
                {<<"moderation_results">>,
                    {chat, <<"types.chat.chat_completion:ModerationOutputModerationResults">>}},
                {<<"error">>, {chat, <<"types.chat.chat_completion:ModerationOutputError">>}}
            ]}}
    ];
fields({chat, <<"types.chat.chat_completion:ModerationInputError">>}) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion:ModerationInputModerationResults">>}) ->
    [
        {<<"model">>, <<"model">>, required, raw},
        {<<"results">>, <<"results">>, required,
            {list, {chat, <<"types.chat.chat_completion:ModerationInputModerationResultsResult">>}}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion:ModerationInputModerationResultsResult">>}) ->
    [
        {<<"categories">>, <<"categories">>, required, raw},
        {<<"category_applied_input_types">>, <<"category_applied_input_types">>, required, raw},
        {<<"category_scores">>, <<"category_scores">>, required, raw},
        {<<"flagged">>, <<"flagged">>, required, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion:ModerationOutputError">>}) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion:ModerationOutputModerationResults">>}) ->
    [
        {<<"model">>, <<"model">>, required, raw},
        {<<"results">>, <<"results">>, required,
            {list,
                {chat, <<"types.chat.chat_completion:ModerationOutputModerationResultsResult">>}}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion:ModerationOutputModerationResultsResult">>}) ->
    [
        {<<"categories">>, <<"categories">>, required, raw},
        {<<"category_applied_input_types">>, <<"category_applied_input_types">>, required, raw},
        {<<"category_scores">>, <<"category_scores">>, required, raw},
        {<<"flagged">>, <<"flagged">>, required, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_audio:ChatCompletionAudio">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"data">>, <<"data">>, required, raw},
        {<<"expires_at">>, <<"expires_at">>, required, raw},
        {<<"transcript">>, <<"transcript">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ChatCompletionChunk">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"choices">>, <<"choices">>, required,
            {list, {chat, <<"types.chat.chat_completion_chunk:Choice">>}}},
        {<<"created">>, <<"created">>, required, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"moderation">>, <<"moderation">>, null,
            {chat, <<"types.chat.chat_completion_chunk:Moderation">>}},
        {<<"obfuscation">>, <<"obfuscation">>, null, raw},
        {<<"service_tier">>, <<"service_tier">>, null, raw},
        {<<"system_fingerprint">>, <<"system_fingerprint">>, null, raw},
        {<<"usage">>, <<"usage">>, null, {chat, <<"types.completion_usage:CompletionUsage">>}}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:Choice">>}) ->
    [
        {<<"delta">>, <<"delta">>, required,
            {chat, <<"types.chat.chat_completion_chunk:ChoiceDelta">>}},
        {<<"index">>, <<"index">>, required, raw},
        {<<"finish_reason">>, <<"finish_reason">>, null, raw},
        {<<"logprobs">>, <<"logprobs">>, null,
            {chat, <<"types.chat.chat_completion_chunk:ChoiceLogprobs">>}}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ChoiceDelta">>}) ->
    [
        {<<"audio">>, <<"audio">>, null,
            {chat, <<"types.chat.chat_completion_chunk:ChoiceDeltaAudio">>}},
        {<<"content">>, <<"content">>, null, raw},
        {<<"function_call">>, <<"function_call">>, null,
            {chat, <<"types.chat.chat_completion_chunk:ChoiceDeltaFunctionCall">>}},
        {<<"refusal">>, <<"refusal">>, null, raw},
        {<<"role">>, <<"role">>, null, raw},
        {<<"tool_calls">>, <<"tool_calls">>, null,
            {list, {chat, <<"types.chat.chat_completion_chunk:ChoiceDeltaToolCall">>}}}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ChoiceDeltaAudio">>}) ->
    [
        {<<"id">>, <<"id">>, null, raw},
        {<<"data">>, <<"data">>, null, raw},
        {<<"expires_at">>, <<"expires_at">>, null, raw},
        {<<"transcript">>, <<"transcript">>, null, raw}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ChoiceDeltaFunctionCall">>}) ->
    [
        {<<"arguments">>, <<"arguments">>, null, raw},
        {<<"name">>, <<"name">>, null, raw}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ChoiceDeltaToolCall">>}) ->
    [
        {<<"index">>, <<"index">>, required, raw},
        {<<"id">>, <<"id">>, null, raw},
        {<<"function">>, <<"function">>, null,
            {chat, <<"types.chat.chat_completion_chunk:ChoiceDeltaToolCallFunction">>}},
        {<<"type">>, <<"type">>, null, raw}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ChoiceDeltaToolCallFunction">>}) ->
    [
        {<<"arguments">>, <<"arguments">>, null, raw},
        {<<"name">>, <<"name">>, null, raw}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ChoiceLogprobs">>}) ->
    [
        {<<"content">>, <<"content">>, null,
            {list,
                {chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}}},
        {<<"refusal">>, <<"refusal">>, null,
            {list,
                {chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}}}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:Moderation">>}) ->
    [
        {<<"input">>, <<"input">>, required,
            {chat_union, [
                {<<"moderation_results">>,
                    {chat, <<"types.chat.chat_completion_chunk:ModerationInputModerationResults">>}},
                {<<"error">>, {chat, <<"types.chat.chat_completion_chunk:ModerationInputError">>}}
            ]}},
        {<<"output">>, <<"output">>, required,
            {chat_union, [
                {<<"moderation_results">>,
                    {chat,
                        <<"types.chat.chat_completion_chunk:ModerationOutputModerationResults">>}},
                {<<"error">>, {chat, <<"types.chat.chat_completion_chunk:ModerationOutputError">>}}
            ]}}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ModerationInputError">>}) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ModerationInputModerationResults">>}) ->
    [
        {<<"model">>, <<"model">>, required, raw},
        {<<"results">>, <<"results">>, required,
            {list,
                {chat,
                    <<"types.chat.chat_completion_chunk:ModerationInputModerationResultsResult">>}}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ModerationInputModerationResultsResult">>}) ->
    [
        {<<"categories">>, <<"categories">>, required, raw},
        {<<"category_applied_input_types">>, <<"category_applied_input_types">>, required, raw},
        {<<"category_scores">>, <<"category_scores">>, required, raw},
        {<<"flagged">>, <<"flagged">>, required, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ModerationOutputError">>}) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ModerationOutputModerationResults">>}) ->
    [
        {<<"model">>, <<"model">>, required, raw},
        {<<"results">>, <<"results">>, required,
            {list,
                {chat,
                    <<"types.chat.chat_completion_chunk:ModerationOutputModerationResultsResult">>}}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_chunk:ModerationOutputModerationResultsResult">>}) ->
    [
        {<<"categories">>, <<"categories">>, required, raw},
        {<<"category_applied_input_types">>, <<"category_applied_input_types">>, required, raw},
        {<<"category_scores">>, <<"category_scores">>, required, raw},
        {<<"flagged">>, <<"flagged">>, required, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_deleted:ChatCompletionDeleted">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"deleted">>, <<"deleted">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_message:Annotation">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"url_citation">>, <<"url_citation">>, required,
            {chat, <<"types.chat.chat_completion_message:AnnotationURLCitation">>}}
    ];
fields({chat, <<"types.chat.chat_completion_message:AnnotationURLCitation">>}) ->
    [
        {<<"end_index">>, <<"end_index">>, required, raw},
        {<<"start_index">>, <<"start_index">>, required, raw},
        {<<"title">>, <<"title">>, required, raw},
        {<<"url">>, <<"url">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_message:ChatCompletionMessage">>}) ->
    [
        {<<"content">>, <<"content">>, null, raw},
        {<<"refusal">>, <<"refusal">>, null, raw},
        {<<"role">>, <<"role">>, required, raw},
        {<<"annotations">>, <<"annotations">>, null,
            {list, {chat, <<"types.chat.chat_completion_message:Annotation">>}}},
        {<<"audio">>, <<"audio">>, null,
            {chat, <<"types.chat.chat_completion_audio:ChatCompletionAudio">>}},
        {<<"function_call">>, <<"function_call">>, null,
            {chat, <<"types.chat.chat_completion_message:FunctionCall">>}},
        {<<"tool_calls">>, <<"tool_calls">>, null,
            {list,
                {chat_union, [
                    {<<"function">>,
                        {chat,
                            <<"types.chat.chat_completion_message_function_tool_call:ChatCompletionMessageFunctionToolCall">>}},
                    {<<"custom">>,
                        {chat,
                            <<"types.chat.chat_completion_message_custom_tool_call:ChatCompletionMessageCustomToolCall">>}}
                ]}}}
    ];
fields({chat, <<"types.chat.chat_completion_message:FunctionCall">>}) ->
    [
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"name">>, <<"name">>, required, raw}
    ];
fields(
    {chat,
        <<"types.chat.chat_completion_message_custom_tool_call:ChatCompletionMessageCustomToolCall">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"custom">>, <<"custom">>, required,
            {chat, <<"types.chat.chat_completion_message_custom_tool_call:Custom">>}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_message_custom_tool_call:Custom">>}) ->
    [
        {<<"input">>, <<"input">>, required, raw},
        {<<"name">>, <<"name">>, required, raw}
    ];
fields(
    {chat,
        <<"types.chat.chat_completion_message_function_tool_call:ChatCompletionMessageFunctionToolCall">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"function">>, <<"function">>, required,
            {chat, <<"types.chat.chat_completion_message_function_tool_call:Function">>}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_message_function_tool_call:Function">>}) ->
    [
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"name">>, <<"name">>, required, raw}
    ];
fields({chat, <<"types.chat.chat_completion_token_logprob:ChatCompletionTokenLogprob">>}) ->
    [
        {<<"token">>, <<"token">>, required, raw},
        {<<"bytes">>, <<"bytes">>, null, {list, raw}},
        {<<"logprob">>, <<"logprob">>, required, chat_float},
        {<<"top_logprobs">>, <<"top_logprobs">>, required,
            {list, {chat, <<"types.chat.chat_completion_token_logprob:TopLogprob">>}}}
    ];
fields({chat, <<"types.chat.chat_completion_token_logprob:TopLogprob">>}) ->
    [
        {<<"token">>, <<"token">>, required, raw},
        {<<"bytes">>, <<"bytes">>, null, {list, raw}},
        {<<"logprob">>, <<"logprob">>, required, chat_float}
    ];
fields({chat, <<"types.chat.parsed_chat_completion:ParsedChatCompletionMessage[object]">>}) ->
    [
        {<<"content">>, <<"content">>, null, raw},
        {<<"refusal">>, <<"refusal">>, null, raw},
        {<<"role">>, <<"role">>, required, raw},
        {<<"annotations">>, <<"annotations">>, null,
            {list, {chat, <<"types.chat.chat_completion_message:Annotation">>}}},
        {<<"audio">>, <<"audio">>, null,
            {chat, <<"types.chat.chat_completion_audio:ChatCompletionAudio">>}},
        {<<"function_call">>, <<"function_call">>, null,
            {chat, <<"types.chat.chat_completion_message:FunctionCall">>}},
        {<<"tool_calls">>, <<"tool_calls">>, null,
            {list, {chat, <<"types.chat.parsed_function_tool_call:ParsedFunctionToolCall">>}}},
        {<<"parsed">>, <<"parsed">>, null, chat_parsed}
    ];
fields({chat, <<"types.chat.parsed_chat_completion:ParsedChoice[object]">>}) ->
    [
        {<<"finish_reason">>, <<"finish_reason">>, required, raw},
        {<<"index">>, <<"index">>, required, raw},
        {<<"logprobs">>, <<"logprobs">>, null,
            {chat, <<"types.chat.chat_completion:ChoiceLogprobs">>}},
        {<<"message">>, <<"message">>, required,
            {chat, <<"types.chat.parsed_chat_completion:ParsedChatCompletionMessage[object]">>}}
    ];
fields({chat, <<"types.chat.parsed_function_tool_call:ParsedFunction">>}) ->
    [
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"parsed_arguments">>, <<"parsed_arguments">>, null, chat_parsed}
    ];
fields({chat, <<"types.chat.parsed_function_tool_call:ParsedFunctionToolCall">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"function">>, <<"function">>, required,
            {chat, <<"types.chat.parsed_function_tool_call:ParsedFunction">>}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.completion_usage:CompletionTokensDetails">>}) ->
    [
        {<<"accepted_prediction_tokens">>, <<"accepted_prediction_tokens">>, null, raw},
        {<<"audio_tokens">>, <<"audio_tokens">>, null, raw},
        {<<"reasoning_tokens">>, <<"reasoning_tokens">>, null, raw},
        {<<"rejected_prediction_tokens">>, <<"rejected_prediction_tokens">>, null, raw},
        {<<"text_tokens">>, <<"text_tokens">>, null, raw}
    ];
fields({chat, <<"types.completion_usage:CompletionUsage">>}) ->
    [
        {<<"completion_tokens">>, <<"completion_tokens">>, required, raw},
        {<<"prompt_tokens">>, <<"prompt_tokens">>, required, raw},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw},
        {<<"completion_tokens_details">>, <<"completion_tokens_details">>, null,
            {chat, <<"types.completion_usage:CompletionTokensDetails">>}},
        {<<"prompt_tokens_details">>, <<"prompt_tokens_details">>, null,
            {chat, <<"types.completion_usage:PromptTokensDetails">>}}
    ];
fields({chat, <<"types.completion_usage:PromptTokensDetails">>}) ->
    [
        {<<"audio_tokens">>, <<"audio_tokens">>, null, raw},
        {<<"cache_write_tokens">>, <<"cache_write_tokens">>, null, raw},
        {<<"cached_tokens">>, <<"cached_tokens">>, null, raw},
        {<<"image_tokens">>, <<"image_tokens">>, null, raw},
        {<<"text_tokens">>, <<"text_tokens">>, null, raw}
    ];
fields(chat_completion_store_message) ->
    fields({chat, <<"types.chat.chat_completion_store_message:ChatCompletionStoreMessage">>});
fields(response_item) ->
    [];
fields({chat, <<"types.chat.chat_completion_content_part_image:ChatCompletionContentPartImage">>}) ->
    [
        {<<"image_url">>, <<"image_url">>, required,
            {chat, <<"types.chat.chat_completion_content_part_image:ImageURL">>}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"prompt_cache_breakpoint">>, <<"prompt_cache_breakpoint">>, null,
            {chat, <<"types.chat.chat_completion_content_part_image:PromptCacheBreakpoint">>}}
    ];
fields({chat, <<"types.chat.chat_completion_content_part_image:ImageURL">>}) ->
    [
        {<<"url">>, <<"url">>, required, raw},
        {<<"detail">>, <<"detail">>, null, raw}
    ];
fields({chat, <<"types.chat.chat_completion_content_part_image:PromptCacheBreakpoint">>}) ->
    [
        {<<"mode">>, <<"mode">>, required, raw},
        {<<"ttl">>, <<"ttl">>, null, raw}
    ];
fields({chat, <<"types.chat.chat_completion_content_part_text:ChatCompletionContentPartText">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"prompt_cache_breakpoint">>, <<"prompt_cache_breakpoint">>, null,
            {chat, <<"types.chat.chat_completion_content_part_text:PromptCacheBreakpoint">>}}
    ];
fields({chat, <<"types.chat.chat_completion_content_part_text:PromptCacheBreakpoint">>}) ->
    [
        {<<"mode">>, <<"mode">>, required, raw},
        {<<"ttl">>, <<"ttl">>, null, raw}
    ];
fields({chat, <<"types.chat.chat_completion_store_message:ChatCompletionStoreMessage">>}) ->
    [
        {<<"content">>, <<"content">>, null, raw},
        {<<"refusal">>, <<"refusal">>, null, raw},
        {<<"role">>, <<"role">>, required, raw},
        {<<"annotations">>, <<"annotations">>, null,
            {list, {chat, <<"types.chat.chat_completion_message:Annotation">>}}},
        {<<"audio">>, <<"audio">>, null,
            {chat, <<"types.chat.chat_completion_audio:ChatCompletionAudio">>}},
        {<<"function_call">>, <<"function_call">>, null,
            {chat, <<"types.chat.chat_completion_message:FunctionCall">>}},
        {<<"tool_calls">>, <<"tool_calls">>, null,
            {list,
                {chat_union, [
                    {<<"function">>,
                        {chat,
                            <<"types.chat.chat_completion_message_function_tool_call:ChatCompletionMessageFunctionToolCall">>}},
                    {<<"custom">>,
                        {chat,
                            <<"types.chat.chat_completion_message_custom_tool_call:ChatCompletionMessageCustomToolCall">>}}
                ]}}},
        {<<"id">>, <<"id">>, required, raw},
        {<<"content_parts">>, <<"content_parts">>, null,
            {list,
                {chat_union, [
                    {<<"text">>,
                        {chat,
                            <<"types.chat.chat_completion_content_part_text:ChatCompletionContentPartText">>}},
                    {<<"image_url">>,
                        {chat,
                            <<"types.chat.chat_completion_content_part_image:ChatCompletionContentPartImage">>}}
                ]}}}
    ];
fields({chat, <<"types.responses.apply_patch_tool:ApplyPatchTool">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"allowed_callers">>, <<"allowed_callers">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.computer_action:Click">>}) ->
    [
        {<<"button">>, <<"button">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"x">>, <<"x">>, required, raw},
        {<<"y">>, <<"y">>, required, raw},
        {<<"keys">>, <<"keys">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.computer_action:DoubleClick">>}) ->
    [
        {<<"keys">>, <<"keys">>, null, {list, raw}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"x">>, <<"x">>, required, raw},
        {<<"y">>, <<"y">>, required, raw}
    ];
fields({chat, <<"types.responses.computer_action:Drag">>}) ->
    [
        {<<"path">>, <<"path">>, required,
            {list, {chat, <<"types.responses.computer_action:DragPath">>}}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"keys">>, <<"keys">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.computer_action:DragPath">>}) ->
    [
        {<<"x">>, <<"x">>, required, raw},
        {<<"y">>, <<"y">>, required, raw}
    ];
fields({chat, <<"types.responses.computer_action:Keypress">>}) ->
    [
        {<<"keys">>, <<"keys">>, required, {list, raw}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.computer_action:Move">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"x">>, <<"x">>, required, raw},
        {<<"y">>, <<"y">>, required, raw},
        {<<"keys">>, <<"keys">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.computer_action:Screenshot">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.computer_action:Scroll">>}) ->
    [
        {<<"scroll_x">>, <<"scroll_x">>, required, raw},
        {<<"scroll_y">>, <<"scroll_y">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"x">>, <<"x">>, required, raw},
        {<<"y">>, <<"y">>, required, raw},
        {<<"keys">>, <<"keys">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.computer_action:Type">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.computer_action:Wait">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.computer_tool:ComputerTool">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.computer_use_preview_tool:ComputerUsePreviewTool">>}) ->
    [
        {<<"display_height">>, <<"display_height">>, required, raw},
        {<<"display_width">>, <<"display_width">>, required, raw},
        {<<"environment">>, <<"environment">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.container_auto:ContainerAuto">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"file_ids">>, <<"file_ids">>, null, {list, raw}},
        {<<"memory_limit">>, <<"memory_limit">>, null, raw},
        {<<"network_policy">>, <<"network_policy">>, null,
            {chat_union, [
                {<<"disabled">>,
                    {chat,
                        <<"types.responses.container_network_policy_disabled:ContainerNetworkPolicyDisabled">>}},
                {<<"allowlist">>,
                    {chat,
                        <<"types.responses.container_network_policy_allowlist:ContainerNetworkPolicyAllowlist">>}}
            ]}},
        {<<"skills">>, <<"skills">>, null,
            {list,
                {chat_union, [
                    {<<"skill_reference">>,
                        {chat, <<"types.responses.skill_reference:SkillReference">>}},
                    {<<"inline">>, {chat, <<"types.responses.inline_skill:InlineSkill">>}}
                ]}}}
    ];
fields(
    {chat, <<"types.responses.container_network_policy_allowlist:ContainerNetworkPolicyAllowlist">>}
) ->
    [
        {<<"allowed_domains">>, <<"allowed_domains">>, required, {list, raw}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"domain_secrets">>, <<"domain_secrets">>, null,
            {list,
                {chat,
                    <<"types.responses.container_network_policy_domain_secret:ContainerNetworkPolicyDomainSecret">>}}}
    ];
fields(
    {chat, <<"types.responses.container_network_policy_disabled:ContainerNetworkPolicyDisabled">>}
) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(
    {chat,
        <<"types.responses.container_network_policy_domain_secret:ContainerNetworkPolicyDomainSecret">>}
) ->
    [
        {<<"domain">>, <<"domain">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"value">>, <<"value">>, required, raw}
    ];
fields({chat, <<"types.responses.container_reference:ContainerReference">>}) ->
    [
        {<<"container_id">>, <<"container_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.custom_tool:CustomTool">>}) ->
    [
        {<<"name">>, <<"name">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"allowed_callers">>, <<"allowed_callers">>, null, {list, raw}},
        {<<"async">>, <<"async_">>, null, raw},
        {<<"defer_loading">>, <<"defer_loading">>, null, raw},
        {<<"description">>, <<"description">>, null, raw},
        {<<"format">>, <<"format">>, null,
            {chat_union, [
                {<<"text">>, {chat, <<"types.shared.custom_tool_input_format:Text">>}},
                {<<"grammar">>, {chat, <<"types.shared.custom_tool_input_format:Grammar">>}}
            ]}}
    ];
fields({chat, <<"types.responses.file_search_tool:FileSearchTool">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"vector_store_ids">>, <<"vector_store_ids">>, required, {list, raw}},
        {<<"filters">>, <<"filters">>, null,
            {chat_union, [
                {<<"eq">>, {chat, <<"types.shared.comparison_filter:ComparisonFilter">>}},
                {<<"and">>, {chat, <<"types.shared.compound_filter:CompoundFilter">>}}
            ]}},
        {<<"max_num_results">>, <<"max_num_results">>, null, raw},
        {<<"ranking_options">>, <<"ranking_options">>, null,
            {chat, <<"types.responses.file_search_tool:RankingOptions">>}}
    ];
fields({chat, <<"types.responses.file_search_tool:RankingOptions">>}) ->
    [
        {<<"hybrid_search">>, <<"hybrid_search">>, null,
            {chat, <<"types.responses.file_search_tool:RankingOptionsHybridSearch">>}},
        {<<"ranker">>, <<"ranker">>, null, raw},
        {<<"score_threshold">>, <<"score_threshold">>, null, chat_float}
    ];
fields({chat, <<"types.responses.file_search_tool:RankingOptionsHybridSearch">>}) ->
    [
        {<<"embedding_weight">>, <<"embedding_weight">>, required, chat_float},
        {<<"text_weight">>, <<"text_weight">>, required, chat_float}
    ];
fields({chat, <<"types.responses.function_shell_tool:FunctionShellTool">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"allowed_callers">>, <<"allowed_callers">>, null, {list, raw}},
        {<<"environment">>, <<"environment">>, null,
            {chat_union, [
                {<<"container_auto">>, {chat, <<"types.responses.container_auto:ContainerAuto">>}},
                {<<"local">>, {chat, <<"types.responses.local_environment:LocalEnvironment">>}},
                {<<"container_reference">>,
                    {chat, <<"types.responses.container_reference:ContainerReference">>}}
            ]}}
    ];
fields({chat, <<"types.responses.function_tool:FunctionTool">>}) ->
    [
        {<<"name">>, <<"name">>, required, raw},
        {<<"parameters">>, <<"parameters">>, null, raw},
        {<<"strict">>, <<"strict">>, null, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"allowed_callers">>, <<"allowed_callers">>, null, {list, raw}},
        {<<"async">>, <<"async_">>, null, raw},
        {<<"defer_loading">>, <<"defer_loading">>, null, raw},
        {<<"description">>, <<"description">>, null, raw},
        {<<"output_schema">>, <<"output_schema">>, null, raw}
    ];
fields({chat, <<"types.responses.inline_skill:InlineSkill">>}) ->
    [
        {<<"description">>, <<"description">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"source">>, <<"source">>, required,
            {chat, <<"types.responses.inline_skill_source:InlineSkillSource">>}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.inline_skill_source:InlineSkillSource">>}) ->
    [
        {<<"data">>, <<"data">>, required, raw},
        {<<"media_type">>, <<"media_type">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.local_environment:LocalEnvironment">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"skills">>, <<"skills">>, null,
            {list, {chat, <<"types.responses.local_skill:LocalSkill">>}}}
    ];
fields({chat, <<"types.responses.local_skill:LocalSkill">>}) ->
    [
        {<<"description">>, <<"description">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"path">>, <<"path">>, required, raw}
    ];
fields({chat, <<"types.responses.mcp_tool_call_error:HTTPError">>}) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.mcp_tool_call_error:McpProtocolError">>}) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.mcp_tool_call_error:McpToolExecutionError">>}) ->
    [
        {<<"content">>, <<"content">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.namespace_tool:NamespaceTool">>}) ->
    [
        {<<"description">>, <<"description">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"tools">>, <<"tools">>, required,
            {list,
                {chat_union, [
                    {<<"function">>, {chat, <<"types.responses.namespace_tool:ToolFunction">>}},
                    {<<"custom">>, {chat, <<"types.responses.custom_tool:CustomTool">>}}
                ]}}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.namespace_tool:ToolFunction">>}) ->
    [
        {<<"name">>, <<"name">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"allowed_callers">>, <<"allowed_callers">>, null, {list, raw}},
        {<<"async">>, <<"async_">>, null, raw},
        {<<"defer_loading">>, <<"defer_loading">>, null, raw},
        {<<"description">>, <<"description">>, null, raw},
        {<<"output_schema">>, <<"output_schema">>, null, raw},
        {<<"parameters">>, <<"parameters">>, null, raw},
        {<<"strict">>, <<"strict">>, null, raw}
    ];
fields({chat, <<"types.responses.response_apply_patch_tool_call:CallerDirect">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_apply_patch_tool_call:CallerProgram">>}) ->
    [
        {<<"caller_id">>, <<"caller_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_apply_patch_tool_call:OperationCreateFile">>}) ->
    [
        {<<"diff">>, <<"diff">>, required, raw},
        {<<"path">>, <<"path">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_apply_patch_tool_call:OperationDeleteFile">>}) ->
    [
        {<<"path">>, <<"path">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_apply_patch_tool_call:OperationUpdateFile">>}) ->
    [
        {<<"diff">>, <<"diff">>, required, raw},
        {<<"path">>, <<"path">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_apply_patch_tool_call:ResponseApplyPatchToolCall">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"operation">>, <<"operation">>, required,
            {chat_union, [
                {<<"create_file">>,
                    {chat,
                        <<"types.responses.response_apply_patch_tool_call:OperationCreateFile">>}},
                {<<"delete_file">>,
                    {chat,
                        <<"types.responses.response_apply_patch_tool_call:OperationDeleteFile">>}},
                {<<"update_file">>,
                    {chat,
                        <<"types.responses.response_apply_patch_tool_call:OperationUpdateFile">>}}
            ]}},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"caller">>, <<"caller">>, null,
            {chat_union, [
                {<<"direct">>,
                    {chat, <<"types.responses.response_apply_patch_tool_call:CallerDirect">>}},
                {<<"program">>,
                    {chat, <<"types.responses.response_apply_patch_tool_call:CallerProgram">>}}
            ]}},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields({chat, <<"types.responses.response_apply_patch_tool_call_output:CallerDirect">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_apply_patch_tool_call_output:CallerProgram">>}) ->
    [
        {<<"caller_id">>, <<"caller_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(
    {chat,
        <<"types.responses.response_apply_patch_tool_call_output:ResponseApplyPatchToolCallOutput">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"caller">>, <<"caller">>, null,
            {chat_union, [
                {<<"direct">>,
                    {chat,
                        <<"types.responses.response_apply_patch_tool_call_output:CallerDirect">>}},
                {<<"program">>,
                    {chat,
                        <<"types.responses.response_apply_patch_tool_call_output:CallerProgram">>}}
            ]}},
        {<<"created_by">>, <<"created_by">>, null, raw},
        {<<"output">>, <<"output">>, null, raw}
    ];
fields({chat, <<"types.responses.response_code_interpreter_tool_call:OutputImage">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"url">>, <<"url">>, required, raw}
    ];
fields({chat, <<"types.responses.response_code_interpreter_tool_call:OutputLogs">>}) ->
    [
        {<<"logs">>, <<"logs">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(
    {chat,
        <<"types.responses.response_code_interpreter_tool_call:ResponseCodeInterpreterToolCall">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"code">>, <<"code">>, null, raw},
        {<<"container_id">>, <<"container_id">>, required, raw},
        {<<"outputs">>, <<"outputs">>, null,
            {list,
                {chat_union, [
                    {<<"logs">>,
                        {chat,
                            <<"types.responses.response_code_interpreter_tool_call:OutputLogs">>}},
                    {<<"image">>,
                        {chat,
                            <<"types.responses.response_code_interpreter_tool_call:OutputImage">>}}
                ]}}},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_compaction_item:ResponseCompactionItem">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"encrypted_content">>, <<"encrypted_content">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ActionClick">>}) ->
    [
        {<<"button">>, <<"button">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"x">>, <<"x">>, required, raw},
        {<<"y">>, <<"y">>, required, raw},
        {<<"keys">>, <<"keys">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ActionDoubleClick">>}) ->
    [
        {<<"keys">>, <<"keys">>, null, {list, raw}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"x">>, <<"x">>, required, raw},
        {<<"y">>, <<"y">>, required, raw}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ActionDrag">>}) ->
    [
        {<<"path">>, <<"path">>, required,
            {list, {chat, <<"types.responses.response_computer_tool_call:ActionDragPath">>}}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"keys">>, <<"keys">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ActionDragPath">>}) ->
    [
        {<<"x">>, <<"x">>, required, raw},
        {<<"y">>, <<"y">>, required, raw}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ActionKeypress">>}) ->
    [
        {<<"keys">>, <<"keys">>, required, {list, raw}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ActionMove">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"x">>, <<"x">>, required, raw},
        {<<"y">>, <<"y">>, required, raw},
        {<<"keys">>, <<"keys">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ActionScreenshot">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ActionScroll">>}) ->
    [
        {<<"scroll_x">>, <<"scroll_x">>, required, raw},
        {<<"scroll_y">>, <<"scroll_y">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"x">>, <<"x">>, required, raw},
        {<<"y">>, <<"y">>, required, raw},
        {<<"keys">>, <<"keys">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ActionType">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ActionWait">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:PendingSafetyCheck">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"code">>, <<"code">>, null, raw},
        {<<"message">>, <<"message">>, null, raw}
    ];
fields({chat, <<"types.responses.response_computer_tool_call:ResponseComputerToolCall">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"pending_safety_checks">>, <<"pending_safety_checks">>, required,
            {list, {chat, <<"types.responses.response_computer_tool_call:PendingSafetyCheck">>}}},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"action">>, <<"action">>, null,
            {chat_union, [
                {<<"click">>,
                    {chat, <<"types.responses.response_computer_tool_call:ActionClick">>}},
                {<<"double_click">>,
                    {chat, <<"types.responses.response_computer_tool_call:ActionDoubleClick">>}},
                {<<"drag">>, {chat, <<"types.responses.response_computer_tool_call:ActionDrag">>}},
                {<<"keypress">>,
                    {chat, <<"types.responses.response_computer_tool_call:ActionKeypress">>}},
                {<<"move">>, {chat, <<"types.responses.response_computer_tool_call:ActionMove">>}},
                {<<"screenshot">>,
                    {chat, <<"types.responses.response_computer_tool_call:ActionScreenshot">>}},
                {<<"scroll">>,
                    {chat, <<"types.responses.response_computer_tool_call:ActionScroll">>}},
                {<<"type">>, {chat, <<"types.responses.response_computer_tool_call:ActionType">>}},
                {<<"wait">>, {chat, <<"types.responses.response_computer_tool_call:ActionWait">>}}
            ]}},
        {<<"actions">>, <<"actions">>, null,
            {list,
                {chat_union, [
                    {<<"click">>, {chat, <<"types.responses.computer_action:Click">>}},
                    {<<"double_click">>, {chat, <<"types.responses.computer_action:DoubleClick">>}},
                    {<<"drag">>, {chat, <<"types.responses.computer_action:Drag">>}},
                    {<<"keypress">>, {chat, <<"types.responses.computer_action:Keypress">>}},
                    {<<"move">>, {chat, <<"types.responses.computer_action:Move">>}},
                    {<<"screenshot">>, {chat, <<"types.responses.computer_action:Screenshot">>}},
                    {<<"scroll">>, {chat, <<"types.responses.computer_action:Scroll">>}},
                    {<<"type">>, {chat, <<"types.responses.computer_action:Type">>}},
                    {<<"wait">>, {chat, <<"types.responses.computer_action:Wait">>}}
                ]}}}
    ];
fields(
    {chat, <<"types.responses.response_computer_tool_call_output_item:AcknowledgedSafetyCheck">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"code">>, <<"code">>, null, raw},
        {<<"message">>, <<"message">>, null, raw}
    ];
fields(
    {chat,
        <<"types.responses.response_computer_tool_call_output_item:ResponseComputerToolCallOutputItem">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"output">>, <<"output">>, required,
            {chat,
                <<"types.responses.response_computer_tool_call_output_screenshot:ResponseComputerToolCallOutputScreenshot">>}},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"acknowledged_safety_checks">>, <<"acknowledged_safety_checks">>, null,
            {list,
                {chat,
                    <<"types.responses.response_computer_tool_call_output_item:AcknowledgedSafetyCheck">>}}},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields(
    {chat,
        <<"types.responses.response_computer_tool_call_output_screenshot:ResponseComputerToolCallOutputScreenshot">>}
) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"file_id">>, <<"file_id">>, null, raw},
        {<<"image_url">>, <<"image_url">>, null, raw}
    ];
fields({chat, <<"types.responses.response_configuration_update_item:Reasoning">>}) ->
    [
        {<<"effort">>, <<"effort">>, null, raw}
    ];
fields(
    {chat, <<"types.responses.response_configuration_update_item:ResponseConfigurationUpdateItem">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"reasoning">>, <<"reasoning">>, null,
            {chat, <<"types.responses.response_configuration_update_item:Reasoning">>}},
        {<<"text">>, <<"text">>, null,
            {chat, <<"types.responses.response_configuration_update_item:Text">>}}
    ];
fields({chat, <<"types.responses.response_configuration_update_item:Text">>}) ->
    [
        {<<"format">>, <<"format">>, required,
            {chat_union, [
                {<<"text">>, {chat, <<"types.shared.response_format_text:ResponseFormatText">>}},
                {<<"json_schema">>,
                    {chat,
                        <<"types.responses.response_format_text_json_schema_config:ResponseFormatTextJSONSchemaConfig">>}}
            ]}}
    ];
fields({chat, <<"types.responses.response_container_reference:ResponseContainerReference">>}) ->
    [
        {<<"container_id">>, <<"container_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_custom_tool_call:CallerDirect">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_custom_tool_call:CallerProgram">>}) ->
    [
        {<<"caller_id">>, <<"caller_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_custom_tool_call_item:ResponseCustomToolCallItem">>}) ->
    [
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"input">>, <<"input">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"id">>, <<"id">>, required, raw},
        {<<"async">>, <<"async_">>, null, raw},
        {<<"caller">>, <<"caller">>, null,
            {chat_union, [
                {<<"direct">>,
                    {chat, <<"types.responses.response_custom_tool_call:CallerDirect">>}},
                {<<"program">>,
                    {chat, <<"types.responses.response_custom_tool_call:CallerProgram">>}}
            ]}},
        {<<"namespace">>, <<"namespace">>, null, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields({chat, <<"types.responses.response_custom_tool_call_output:CallerDirect">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_custom_tool_call_output:CallerProgram">>}) ->
    [
        {<<"caller_id">>, <<"caller_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(
    {chat,
        <<"types.responses.response_custom_tool_call_output_item:ResponseCustomToolCallOutputItem">>}
) ->
    [
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"output">>, <<"output">>, required,
            {json_union, [
                raw,
                {list,
                    {chat_union, [
                        {<<"input_text">>,
                            {chat, <<"types.responses.response_input_text:ResponseInputText">>}},
                        {<<"input_image">>,
                            {chat, <<"types.responses.response_input_image:ResponseInputImage">>}},
                        {<<"input_file">>,
                            {chat, <<"types.responses.response_input_file:ResponseInputFile">>}}
                    ]}}
            ]}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"id">>, <<"id">>, required, raw},
        {<<"caller">>, <<"caller">>, null,
            {chat_union, [
                {<<"direct">>,
                    {chat, <<"types.responses.response_custom_tool_call_output:CallerDirect">>}},
                {<<"program">>,
                    {chat, <<"types.responses.response_custom_tool_call_output:CallerProgram">>}}
            ]}},
        {<<"status">>, <<"status">>, required, raw},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields({chat, <<"types.responses.response_file_search_tool_call:ResponseFileSearchToolCall">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"queries">>, <<"queries">>, required, {list, raw}},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"results">>, <<"results">>, null,
            {list, {chat, <<"types.responses.response_file_search_tool_call:Result">>}}}
    ];
fields({chat, <<"types.responses.response_file_search_tool_call:Result">>}) ->
    [
        {<<"attributes">>, <<"attributes">>, null, raw},
        {<<"file_id">>, <<"file_id">>, null, raw},
        {<<"filename">>, <<"filename">>, null, raw},
        {<<"score">>, <<"score">>, null, chat_float},
        {<<"text">>, <<"text">>, null, raw}
    ];
fields(
    {chat,
        <<"types.responses.response_format_text_json_schema_config:ResponseFormatTextJSONSchemaConfig">>}
) ->
    [
        {<<"name">>, <<"name">>, required, raw},
        {<<"schema">>, <<"schema_">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"description">>, <<"description">>, null, raw},
        {<<"strict">>, <<"strict">>, null, raw}
    ];
fields({chat, <<"types.responses.response_function_shell_tool_call:Action">>}) ->
    [
        {<<"commands">>, <<"commands">>, required, {list, raw}},
        {<<"max_output_length">>, <<"max_output_length">>, null, raw},
        {<<"timeout_ms">>, <<"timeout_ms">>, null, raw}
    ];
fields({chat, <<"types.responses.response_function_shell_tool_call:CallerDirect">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_function_shell_tool_call:CallerProgram">>}) ->
    [
        {<<"caller_id">>, <<"caller_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(
    {chat, <<"types.responses.response_function_shell_tool_call:ResponseFunctionShellToolCall">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"action">>, <<"action">>, required,
            {chat, <<"types.responses.response_function_shell_tool_call:Action">>}},
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"environment">>, <<"environment">>, null,
            {chat_union, [
                {<<"local">>,
                    {chat,
                        <<"types.responses.response_local_environment:ResponseLocalEnvironment">>}},
                {<<"container_reference">>,
                    {chat,
                        <<"types.responses.response_container_reference:ResponseContainerReference">>}}
            ]}},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"caller">>, <<"caller">>, null,
            {chat_union, [
                {<<"direct">>,
                    {chat, <<"types.responses.response_function_shell_tool_call:CallerDirect">>}},
                {<<"program">>,
                    {chat, <<"types.responses.response_function_shell_tool_call:CallerProgram">>}}
            ]}},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields({chat, <<"types.responses.response_function_shell_tool_call_output:CallerDirect">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_function_shell_tool_call_output:CallerProgram">>}) ->
    [
        {<<"caller_id">>, <<"caller_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_function_shell_tool_call_output:Output">>}) ->
    [
        {<<"outcome">>, <<"outcome">>, required,
            {chat_union, [
                {<<"timeout">>,
                    {chat,
                        <<"types.responses.response_function_shell_tool_call_output:OutputOutcomeTimeout">>}},
                {<<"exit">>,
                    {chat,
                        <<"types.responses.response_function_shell_tool_call_output:OutputOutcomeExit">>}}
            ]}},
        {<<"stderr">>, <<"stderr">>, required, raw},
        {<<"stdout">>, <<"stdout">>, required, raw},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields({chat, <<"types.responses.response_function_shell_tool_call_output:OutputOutcomeExit">>}) ->
    [
        {<<"exit_code">>, <<"exit_code">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_function_shell_tool_call_output:OutputOutcomeTimeout">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(
    {chat,
        <<"types.responses.response_function_shell_tool_call_output:ResponseFunctionShellToolCallOutput">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"max_output_length">>, <<"max_output_length">>, null, raw},
        {<<"output">>, <<"output">>, required,
            {list, {chat, <<"types.responses.response_function_shell_tool_call_output:Output">>}}},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"caller">>, <<"caller">>, null,
            {chat_union, [
                {<<"direct">>,
                    {chat,
                        <<"types.responses.response_function_shell_tool_call_output:CallerDirect">>}},
                {<<"program">>,
                    {chat,
                        <<"types.responses.response_function_shell_tool_call_output:CallerProgram">>}}
            ]}},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields({chat, <<"types.responses.response_function_tool_call:CallerDirect">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_function_tool_call:CallerProgram">>}) ->
    [
        {<<"caller_id">>, <<"caller_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_function_tool_call_item:ResponseFunctionToolCallItem">>}) ->
    [
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"id">>, <<"id">>, required, raw},
        {<<"async">>, <<"async_">>, null, raw},
        {<<"caller">>, <<"caller">>, null,
            {chat_union, [
                {<<"direct">>,
                    {chat, <<"types.responses.response_function_tool_call:CallerDirect">>}},
                {<<"program">>,
                    {chat, <<"types.responses.response_function_tool_call:CallerProgram">>}}
            ]}},
        {<<"namespace">>, <<"namespace">>, null, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields({chat, <<"types.responses.response_function_tool_call_output_item:CallerDirect">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_function_tool_call_output_item:CallerProgram">>}) ->
    [
        {<<"caller_id">>, <<"caller_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(
    {chat,
        <<"types.responses.response_function_tool_call_output_item:ResponseFunctionToolCallOutputItem">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"output">>, <<"output">>, required,
            {json_union, [
                raw,
                {list,
                    {chat_union, [
                        {<<"input_text">>,
                            {chat, <<"types.responses.response_input_text:ResponseInputText">>}},
                        {<<"input_image">>,
                            {chat, <<"types.responses.response_input_image:ResponseInputImage">>}},
                        {<<"input_file">>,
                            {chat, <<"types.responses.response_input_file:ResponseInputFile">>}}
                    ]}}
            ]}},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"call_id">>, <<"call_id">>, null, raw},
        {<<"caller">>, <<"caller">>, null,
            {chat_union, [
                {<<"direct">>,
                    {chat,
                        <<"types.responses.response_function_tool_call_output_item:CallerDirect">>}},
                {<<"program">>,
                    {chat,
                        <<"types.responses.response_function_tool_call_output_item:CallerProgram">>}}
            ]}},
        {<<"created_by">>, <<"created_by">>, null, raw},
        {<<"name">>, <<"name">>, null, raw},
        {<<"namespace">>, <<"namespace">>, null, raw}
    ];
fields({chat, <<"types.responses.response_function_web_search:ActionFind">>}) ->
    [
        {<<"pattern">>, <<"pattern">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"url">>, <<"url">>, required, raw}
    ];
fields({chat, <<"types.responses.response_function_web_search:ActionOpenPage">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"url">>, <<"url">>, null, raw}
    ];
fields({chat, <<"types.responses.response_function_web_search:ActionSearch">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"queries">>, <<"queries">>, null, {list, raw}},
        {<<"query">>, <<"query">>, null, raw},
        {<<"sources">>, <<"sources">>, null,
            {list, {chat, <<"types.responses.response_function_web_search:ActionSearchSource">>}}}
    ];
fields({chat, <<"types.responses.response_function_web_search:ActionSearchSource">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"url">>, <<"url">>, required, raw}
    ];
fields({chat, <<"types.responses.response_function_web_search:ResponseFunctionWebSearch">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"action">>, <<"action">>, required,
            {chat_union, [
                {<<"search">>,
                    {chat, <<"types.responses.response_function_web_search:ActionSearch">>}},
                {<<"open_page">>,
                    {chat, <<"types.responses.response_function_web_search:ActionOpenPage">>}},
                {<<"find_in_page">>,
                    {chat, <<"types.responses.response_function_web_search:ActionFind">>}}
            ]}},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_input_file:PromptCacheBreakpoint">>}) ->
    [
        {<<"mode">>, <<"mode">>, required, raw},
        {<<"ttl">>, <<"ttl">>, null, raw}
    ];
fields({chat, <<"types.responses.response_input_file:ResponseInputFile">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"detail">>, <<"detail">>, null, raw},
        {<<"file_data">>, <<"file_data">>, null, raw},
        {<<"file_id">>, <<"file_id">>, null, raw},
        {<<"file_url">>, <<"file_url">>, null, raw},
        {<<"filename">>, <<"filename">>, null, raw},
        {<<"prompt_cache_breakpoint">>, <<"prompt_cache_breakpoint">>, null,
            {chat, <<"types.responses.response_input_file:PromptCacheBreakpoint">>}}
    ];
fields({chat, <<"types.responses.response_input_image:PromptCacheBreakpoint">>}) ->
    [
        {<<"mode">>, <<"mode">>, required, raw},
        {<<"ttl">>, <<"ttl">>, null, raw}
    ];
fields({chat, <<"types.responses.response_input_image:ResponseInputImage">>}) ->
    [
        {<<"detail">>, <<"detail">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"file_id">>, <<"file_id">>, null, raw},
        {<<"image_url">>, <<"image_url">>, null, raw},
        {<<"prompt_cache_breakpoint">>, <<"prompt_cache_breakpoint">>, null,
            {chat, <<"types.responses.response_input_image:PromptCacheBreakpoint">>}}
    ];
fields({chat, <<"types.responses.response_input_message_item:ResponseInputMessageItem">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"content">>, <<"content">>, required,
            {list,
                {chat_union, [
                    {<<"input_text">>,
                        {chat, <<"types.responses.response_input_text:ResponseInputText">>}},
                    {<<"input_image">>,
                        {chat, <<"types.responses.response_input_image:ResponseInputImage">>}},
                    {<<"input_file">>,
                        {chat, <<"types.responses.response_input_file:ResponseInputFile">>}}
                ]}}},
        {<<"role">>, <<"role">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"status">>, <<"status">>, null, raw}
    ];
fields({chat, <<"types.responses.response_input_text:PromptCacheBreakpoint">>}) ->
    [
        {<<"mode">>, <<"mode">>, required, raw},
        {<<"ttl">>, <<"ttl">>, null, raw}
    ];
fields({chat, <<"types.responses.response_input_text:ResponseInputText">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"prompt_cache_breakpoint">>, <<"prompt_cache_breakpoint">>, null,
            {chat, <<"types.responses.response_input_text:PromptCacheBreakpoint">>}}
    ];
fields({chat, <<"types.responses.response_item:AdditionalTools">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"role">>, <<"role">>, required, raw},
        {<<"tools">>, <<"tools">>, required,
            {list,
                {chat_union, [
                    {<<"function">>, {chat, <<"types.responses.function_tool:FunctionTool">>}},
                    {<<"file_search">>,
                        {chat, <<"types.responses.file_search_tool:FileSearchTool">>}},
                    {<<"computer">>, {chat, <<"types.responses.computer_tool:ComputerTool">>}},
                    {<<"computer_use_preview">>,
                        {chat,
                            <<"types.responses.computer_use_preview_tool:ComputerUsePreviewTool">>}},
                    {<<"web_search">>, {chat, <<"types.responses.web_search_tool:WebSearchTool">>}},
                    {<<"mcp">>, {chat, <<"types.responses.tool:Mcp">>}},
                    {<<"code_interpreter">>, {chat, <<"types.responses.tool:CodeInterpreter">>}},
                    {<<"programmatic_tool_calling">>,
                        {chat, <<"types.responses.tool:ProgrammaticToolCalling">>}},
                    {<<"image_generation">>, {chat, <<"types.responses.tool:ImageGeneration">>}},
                    {<<"local_shell">>, {chat, <<"types.responses.tool:LocalShell">>}},
                    {<<"shell">>,
                        {chat, <<"types.responses.function_shell_tool:FunctionShellTool">>}},
                    {<<"custom">>, {chat, <<"types.responses.custom_tool:CustomTool">>}},
                    {<<"namespace">>, {chat, <<"types.responses.namespace_tool:NamespaceTool">>}},
                    {<<"tool_search">>,
                        {chat, <<"types.responses.tool_search_tool:ToolSearchTool">>}},
                    {<<"web_search_preview">>,
                        {chat, <<"types.responses.web_search_preview_tool:WebSearchPreviewTool">>}},
                    {<<"apply_patch">>,
                        {chat, <<"types.responses.apply_patch_tool:ApplyPatchTool">>}}
                ]}}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_item:ImageGenerationCall">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"result">>, <<"result">>, null, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"action">>, <<"action">>, null, raw},
        {<<"background">>, <<"background">>, null, raw},
        {<<"error">>, <<"error">>, null,
            {chat, <<"types.responses.response_item:ImageGenerationCallError">>}},
        {<<"output_format">>, <<"output_format">>, null, raw},
        {<<"quality">>, <<"quality">>, null, raw},
        {<<"revised_prompt">>, <<"revised_prompt">>, null, raw},
        {<<"size">>, <<"size">>, null, raw},
        {<<"svg_usage">>, <<"svg_usage">>, null,
            {chat, <<"types.responses.response_item:ImageGenerationCallSvgUsage">>}}
    ];
fields({chat, <<"types.responses.response_item:ImageGenerationCallError">>}) ->
    [
        {<<"code">>, <<"code">>, null, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"param">>, <<"param">>, null, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"moderation_details">>, <<"moderation_details">>, null,
            {chat, <<"types.responses.response_item:ImageGenerationCallErrorModerationDetails">>}}
    ];
fields({chat, <<"types.responses.response_item:ImageGenerationCallErrorModerationDetails">>}) ->
    [
        {<<"categories">>, <<"categories">>, required, {list, raw}},
        {<<"moderation_stage">>, <<"moderation_stage">>, required, raw}
    ];
fields({chat, <<"types.responses.response_item:ImageGenerationCallSvgUsage">>}) ->
    [
        {<<"input_tokens">>, <<"input_tokens">>, required, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"output_tokens">>, <<"output_tokens">>, required, raw},
        {<<"reasoning_tokens">>, <<"reasoning_tokens">>, required, raw},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw}
    ];
fields({chat, <<"types.responses.response_item:LocalShellCall">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"action">>, <<"action">>, required,
            {chat, <<"types.responses.response_item:LocalShellCallAction">>}},
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_item:LocalShellCallAction">>}) ->
    [
        {<<"command">>, <<"command">>, required, {list, raw}},
        {<<"env">>, <<"env">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"timeout_ms">>, <<"timeout_ms">>, null, raw},
        {<<"user">>, <<"user">>, null, raw},
        {<<"working_directory">>, <<"working_directory">>, null, raw}
    ];
fields({chat, <<"types.responses.response_item:LocalShellCallOutput">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"output">>, <<"output">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"status">>, <<"status">>, null, raw}
    ];
fields({chat, <<"types.responses.response_item:McpApprovalRequest">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"server_label">>, <<"server_label">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_item:McpApprovalResponse">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"approval_request_id">>, <<"approval_request_id">>, required, raw},
        {<<"approve">>, <<"approve">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"reason">>, <<"reason">>, null, raw}
    ];
fields({chat, <<"types.responses.response_item:McpCall">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"server_label">>, <<"server_label">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"approval_request_id">>, <<"approval_request_id">>, null, raw},
        {<<"error">>, <<"error">>, null,
            {chat_union, [
                {<<"mcp_protocol_error">>,
                    {chat, <<"types.responses.mcp_tool_call_error:McpProtocolError">>}},
                {<<"mcp_tool_execution_error">>,
                    {chat, <<"types.responses.mcp_tool_call_error:McpToolExecutionError">>}},
                {<<"http_error">>, {chat, <<"types.responses.mcp_tool_call_error:HTTPError">>}}
            ]}},
        {<<"output">>, <<"output">>, null, raw},
        {<<"status">>, <<"status">>, null, raw}
    ];
fields({chat, <<"types.responses.response_item:McpListTools">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"server_label">>, <<"server_label">>, required, raw},
        {<<"tools">>, <<"tools">>, required,
            {list, {chat, <<"types.responses.response_item:McpListToolsTool">>}}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"error">>, <<"error">>, null, raw}
    ];
fields({chat, <<"types.responses.response_item:McpListToolsTool">>}) ->
    [
        {<<"input_schema">>, <<"input_schema">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"annotations">>, <<"annotations">>, null, raw},
        {<<"description">>, <<"description">>, null, raw}
    ];
fields({chat, <<"types.responses.response_item:Program">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"code">>, <<"code">>, required, raw},
        {<<"fingerprint">>, <<"fingerprint">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_item:ProgramOutput">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"result">>, <<"result">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_local_environment:ResponseLocalEnvironment">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_output_message:ResponseOutputMessage">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"content">>, <<"content">>, required,
            {list,
                {chat_union, [
                    {<<"output_text">>,
                        {chat, <<"types.responses.response_output_text:ResponseOutputText">>}},
                    {<<"refusal">>,
                        {chat, <<"types.responses.response_output_refusal:ResponseOutputRefusal">>}}
                ]}}},
        {<<"role">>, <<"role">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"phase">>, <<"phase">>, null, raw}
    ];
fields({chat, <<"types.responses.response_output_refusal:ResponseOutputRefusal">>}) ->
    [
        {<<"refusal">>, <<"refusal">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_output_text:AnnotationContainerFileCitation">>}) ->
    [
        {<<"container_id">>, <<"container_id">>, required, raw},
        {<<"end_index">>, <<"end_index">>, required, raw},
        {<<"file_id">>, <<"file_id">>, required, raw},
        {<<"filename">>, <<"filename">>, required, raw},
        {<<"start_index">>, <<"start_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_output_text:AnnotationFileCitation">>}) ->
    [
        {<<"file_id">>, <<"file_id">>, required, raw},
        {<<"filename">>, <<"filename">>, required, raw},
        {<<"index">>, <<"index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_output_text:AnnotationFilePath">>}) ->
    [
        {<<"file_id">>, <<"file_id">>, required, raw},
        {<<"index">>, <<"index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_output_text:AnnotationURLCitation">>}) ->
    [
        {<<"end_index">>, <<"end_index">>, required, raw},
        {<<"start_index">>, <<"start_index">>, required, raw},
        {<<"title">>, <<"title">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"url">>, <<"url">>, required, raw}
    ];
fields({chat, <<"types.responses.response_output_text:Logprob">>}) ->
    [
        {<<"token">>, <<"token">>, required, raw},
        {<<"bytes">>, <<"bytes">>, required, {list, raw}},
        {<<"logprob">>, <<"logprob">>, required, chat_float},
        {<<"top_logprobs">>, <<"top_logprobs">>, required,
            {list, {chat, <<"types.responses.response_output_text:LogprobTopLogprob">>}}}
    ];
fields({chat, <<"types.responses.response_output_text:LogprobTopLogprob">>}) ->
    [
        {<<"token">>, <<"token">>, required, raw},
        {<<"bytes">>, <<"bytes">>, required, {list, raw}},
        {<<"logprob">>, <<"logprob">>, required, chat_float}
    ];
fields({chat, <<"types.responses.response_output_text:ResponseOutputText">>}) ->
    [
        {<<"annotations">>, <<"annotations">>, required,
            {list,
                {chat_union, [
                    {<<"file_citation">>,
                        {chat, <<"types.responses.response_output_text:AnnotationFileCitation">>}},
                    {<<"url_citation">>,
                        {chat, <<"types.responses.response_output_text:AnnotationURLCitation">>}},
                    {<<"container_file_citation">>,
                        {chat,
                            <<"types.responses.response_output_text:AnnotationContainerFileCitation">>}},
                    {<<"file_path">>,
                        {chat, <<"types.responses.response_output_text:AnnotationFilePath">>}}
                ]}}},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"logprobs">>, <<"logprobs">>, null,
            {list, {chat, <<"types.responses.response_output_text:Logprob">>}}}
    ];
fields({chat, <<"types.responses.response_reasoning_item:Content">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_reasoning_item:ResponseReasoningItem">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"summary">>, <<"summary">>, required,
            {list, {chat, <<"types.responses.response_reasoning_item:Summary">>}}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"content">>, <<"content">>, null,
            {list, {chat, <<"types.responses.response_reasoning_item:Content">>}}},
        {<<"encrypted_content">>, <<"encrypted_content">>, null, raw},
        {<<"status">>, <<"status">>, null, raw}
    ];
fields({chat, <<"types.responses.response_reasoning_item:Summary">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.response_tool_search_call:ResponseToolSearchCall">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"call_id">>, <<"call_id">>, null, raw},
        {<<"execution">>, <<"execution">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields({chat, <<"types.responses.response_tool_search_output_item:ResponseToolSearchOutputItem">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"call_id">>, <<"call_id">>, null, raw},
        {<<"execution">>, <<"execution">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"tools">>, <<"tools">>, required,
            {list,
                {chat_union, [
                    {<<"function">>, {chat, <<"types.responses.function_tool:FunctionTool">>}},
                    {<<"file_search">>,
                        {chat, <<"types.responses.file_search_tool:FileSearchTool">>}},
                    {<<"computer">>, {chat, <<"types.responses.computer_tool:ComputerTool">>}},
                    {<<"computer_use_preview">>,
                        {chat,
                            <<"types.responses.computer_use_preview_tool:ComputerUsePreviewTool">>}},
                    {<<"web_search">>, {chat, <<"types.responses.web_search_tool:WebSearchTool">>}},
                    {<<"mcp">>, {chat, <<"types.responses.tool:Mcp">>}},
                    {<<"code_interpreter">>, {chat, <<"types.responses.tool:CodeInterpreter">>}},
                    {<<"programmatic_tool_calling">>,
                        {chat, <<"types.responses.tool:ProgrammaticToolCalling">>}},
                    {<<"image_generation">>, {chat, <<"types.responses.tool:ImageGeneration">>}},
                    {<<"local_shell">>, {chat, <<"types.responses.tool:LocalShell">>}},
                    {<<"shell">>,
                        {chat, <<"types.responses.function_shell_tool:FunctionShellTool">>}},
                    {<<"custom">>, {chat, <<"types.responses.custom_tool:CustomTool">>}},
                    {<<"namespace">>, {chat, <<"types.responses.namespace_tool:NamespaceTool">>}},
                    {<<"tool_search">>,
                        {chat, <<"types.responses.tool_search_tool:ToolSearchTool">>}},
                    {<<"web_search_preview">>,
                        {chat, <<"types.responses.web_search_preview_tool:WebSearchPreviewTool">>}},
                    {<<"apply_patch">>,
                        {chat, <<"types.responses.apply_patch_tool:ApplyPatchTool">>}}
                ]}}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields({chat, <<"types.responses.skill_reference:SkillReference">>}) ->
    [
        {<<"skill_id">>, <<"skill_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"version">>, <<"version">>, null, raw}
    ];
fields({chat, <<"types.responses.tool:CodeInterpreter">>}) ->
    [
        {<<"container">>, <<"container">>, required,
            {chat_union, [
                {<<"auto">>,
                    {chat,
                        <<"types.responses.tool:CodeInterpreterContainerCodeInterpreterToolAuto">>}}
            ]}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"allowed_callers">>, <<"allowed_callers">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.tool:CodeInterpreterContainerCodeInterpreterToolAuto">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"file_ids">>, <<"file_ids">>, null, {list, raw}},
        {<<"memory_limit">>, <<"memory_limit">>, null, raw},
        {<<"network_policy">>, <<"network_policy">>, null,
            {chat_union, [
                {<<"disabled">>,
                    {chat,
                        <<"types.responses.container_network_policy_disabled:ContainerNetworkPolicyDisabled">>}},
                {<<"allowlist">>,
                    {chat,
                        <<"types.responses.container_network_policy_allowlist:ContainerNetworkPolicyAllowlist">>}}
            ]}}
    ];
fields({chat, <<"types.responses.tool:ImageGeneration">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"action">>, <<"action">>, null, raw},
        {<<"background">>, <<"background">>, null, raw},
        {<<"complexity">>, <<"complexity">>, null, raw},
        {<<"frame_count">>, <<"frame_count">>, null, raw},
        {<<"frame_duration_ms">>, <<"frame_duration_ms">>, null, raw},
        {<<"input_fidelity">>, <<"input_fidelity">>, null, raw},
        {<<"input_image_mask">>, <<"input_image_mask">>, null,
            {chat, <<"types.responses.tool:ImageGenerationInputImageMask">>}},
        {<<"model">>, <<"model">>, null, raw},
        {<<"moderation">>, <<"moderation">>, null, raw},
        {<<"output_compression">>, <<"output_compression">>, null, raw},
        {<<"output_format">>, <<"output_format">>, null, raw},
        {<<"partial_images">>, <<"partial_images">>, null, raw},
        {<<"quality">>, <<"quality">>, null, raw},
        {<<"size">>, <<"size">>, null, raw},
        {<<"svg">>, <<"svg">>, null, {chat, <<"types.responses.tool:ImageGenerationSvg">>}}
    ];
fields({chat, <<"types.responses.tool:ImageGenerationInputImageMask">>}) ->
    [
        {<<"file_id">>, <<"file_id">>, null, raw},
        {<<"image_url">>, <<"image_url">>, null, raw}
    ];
fields({chat, <<"types.responses.tool:ImageGenerationSvg">>}) ->
    [
        {<<"model">>, <<"model">>, null, raw},
        {<<"reasoning">>, <<"reasoning">>, null,
            {chat, <<"types.responses.tool:ImageGenerationSvgReasoning">>}}
    ];
fields({chat, <<"types.responses.tool:ImageGenerationSvgReasoning">>}) ->
    [
        {<<"effort">>, <<"effort">>, null, raw}
    ];
fields({chat, <<"types.responses.tool:LocalShell">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.tool:Mcp">>}) ->
    [
        {<<"server_label">>, <<"server_label">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"allowed_callers">>, <<"allowed_callers">>, null, {list, raw}},
        {<<"allowed_tools">>, <<"allowed_tools">>, null,
            {chat_union, [
                {<<"">>, {chat, <<"types.responses.tool:McpAllowedToolsMcpToolFilter">>}}
            ]}},
        {<<"authorization">>, <<"authorization">>, null, raw},
        {<<"connector_id">>, <<"connector_id">>, null, raw},
        {<<"defer_loading">>, <<"defer_loading">>, null, raw},
        {<<"headers">>, <<"headers">>, null, raw},
        {<<"require_approval">>, <<"require_approval">>, null,
            {chat_union, [
                {<<"">>, {chat, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilter">>}}
            ]}},
        {<<"server_description">>, <<"server_description">>, null, raw},
        {<<"server_url">>, <<"server_url">>, null, raw},
        {<<"tunnel_id">>, <<"tunnel_id">>, null, raw}
    ];
fields({chat, <<"types.responses.tool:McpAllowedToolsMcpToolFilter">>}) ->
    [
        {<<"read_only">>, <<"read_only">>, null, raw},
        {<<"tool_names">>, <<"tool_names">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilter">>}) ->
    [
        {<<"always">>, <<"always">>, null,
            {chat, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilterAlways">>}},
        {<<"never">>, <<"never">>, null,
            {chat, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilterNever">>}}
    ];
fields({chat, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilterAlways">>}) ->
    [
        {<<"read_only">>, <<"read_only">>, null, raw},
        {<<"tool_names">>, <<"tool_names">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.tool:McpRequireApprovalMcpToolApprovalFilterNever">>}) ->
    [
        {<<"read_only">>, <<"read_only">>, null, raw},
        {<<"tool_names">>, <<"tool_names">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.tool:ProgrammaticToolCalling">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.responses.tool_search_tool:ToolSearchTool">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"description">>, <<"description">>, null, raw},
        {<<"execution">>, <<"execution">>, null, raw},
        {<<"parameters">>, <<"parameters">>, null, raw}
    ];
fields({chat, <<"types.responses.web_search_preview_tool:UserLocation">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"city">>, <<"city">>, null, raw},
        {<<"country">>, <<"country">>, null, raw},
        {<<"region">>, <<"region">>, null, raw},
        {<<"timezone">>, <<"timezone">>, null, raw}
    ];
fields({chat, <<"types.responses.web_search_preview_tool:WebSearchPreviewTool">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"search_content_types">>, <<"search_content_types">>, null, {list, raw}},
        {<<"search_context_size">>, <<"search_context_size">>, null, raw},
        {<<"user_location">>, <<"user_location">>, null,
            {chat, <<"types.responses.web_search_preview_tool:UserLocation">>}}
    ];
fields({chat, <<"types.responses.web_search_tool:Filters">>}) ->
    [
        {<<"allowed_domains">>, <<"allowed_domains">>, null, {list, raw}}
    ];
fields({chat, <<"types.responses.web_search_tool:UserLocation">>}) ->
    [
        {<<"city">>, <<"city">>, null, raw},
        {<<"country">>, <<"country">>, null, raw},
        {<<"region">>, <<"region">>, null, raw},
        {<<"timezone">>, <<"timezone">>, null, raw},
        {<<"type">>, <<"type">>, null, raw}
    ];
fields({chat, <<"types.responses.web_search_tool:WebSearchTool">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"external_web_access">>, <<"external_web_access">>, null, raw},
        {<<"filters">>, <<"filters">>, null, {chat, <<"types.responses.web_search_tool:Filters">>}},
        {<<"search_context_size">>, <<"search_context_size">>, null, raw},
        {<<"user_location">>, <<"user_location">>, null,
            {chat, <<"types.responses.web_search_tool:UserLocation">>}}
    ];
fields({chat, <<"types.shared.comparison_filter:ComparisonFilter">>}) ->
    [
        {<<"key">>, <<"key">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"value">>, <<"value">>, required, {json_union, [raw, chat_float, raw, {list, raw}]}}
    ];
fields({chat, <<"types.shared.compound_filter:CompoundFilter">>}) ->
    [
        {<<"filters">>, <<"filters">>, required,
            {list, {model_or_raw, {chat, <<"types.shared.comparison_filter:ComparisonFilter">>}}}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.shared.custom_tool_input_format:Grammar">>}) ->
    [
        {<<"definition">>, <<"definition">>, required, raw},
        {<<"syntax">>, <<"syntax">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.shared.custom_tool_input_format:Text">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.shared.response_format_text:ResponseFormatText">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(embedding_response) ->
    fields({chat, <<"types.create_embedding_response:CreateEmbeddingResponse">>});
fields(file_object) ->
    fields({chat, <<"types.file_object:FileObject">>});
fields(file_deleted) ->
    fields({chat, <<"types.file_deleted:FileDeleted">>});
fields(model) ->
    fields({chat, <<"types.model:Model">>});
fields(model_deleted) ->
    fields({chat, <<"types.model_deleted:ModelDeleted">>});
fields(moderation_response) ->
    fields({chat, <<"types.moderation_create_response:ModerationCreateResponse">>});
fields(embedding_response_explicit) ->
    fields(embedding_response);
fields({chat, <<"types.create_embedding_response:CreateEmbeddingResponse">>}) ->
    [
        {<<"data">>, <<"data">>, required, {list, {chat, <<"types.embedding:Embedding">>}}},
        {<<"model">>, <<"model">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"usage">>, <<"usage">>, required, {chat, <<"types.create_embedding_response:Usage">>}}
    ];
fields({chat, <<"types.create_embedding_response:Usage">>}) ->
    [
        {<<"prompt_tokens">>, <<"prompt_tokens">>, required, raw},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw}
    ];
fields({chat, <<"types.embedding:Embedding">>}) ->
    [
        {<<"embedding">>, <<"embedding">>, required, {list, chat_float}},
        {<<"index">>, <<"index">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.file_deleted:FileDeleted">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"deleted">>, <<"deleted">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.file_object:FileObject">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"bytes">>, <<"bytes">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"filename">>, <<"filename">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"purpose">>, <<"purpose">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"expires_at">>, <<"expires_at">>, null, raw},
        {<<"status_details">>, <<"status_details">>, null, raw}
    ];
fields({chat, <<"types.model:Model">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created">>, <<"created">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"owned_by">>, <<"owned_by">>, required, raw},
        {<<"shutdown_date">>, <<"shutdown_date">>, null, raw}
    ];
fields({chat, <<"types.model_deleted:ModelDeleted">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"deleted">>, <<"deleted">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.moderation:Categories">>}) ->
    [
        {<<"harassment">>, <<"harassment">>, required, raw},
        {<<"harassment/threatening">>, <<"harassment_threatening">>, required, raw},
        {<<"hate">>, <<"hate">>, required, raw},
        {<<"hate/threatening">>, <<"hate_threatening">>, required, raw},
        {<<"illicit">>, <<"illicit">>, null, raw},
        {<<"illicit/violent">>, <<"illicit_violent">>, null, raw},
        {<<"self-harm">>, <<"self_harm">>, required, raw},
        {<<"self-harm/instructions">>, <<"self_harm_instructions">>, required, raw},
        {<<"self-harm/intent">>, <<"self_harm_intent">>, required, raw},
        {<<"sexual">>, <<"sexual">>, required, raw},
        {<<"sexual/minors">>, <<"sexual_minors">>, required, raw},
        {<<"violence">>, <<"violence">>, required, raw},
        {<<"violence/graphic">>, <<"violence_graphic">>, required, raw}
    ];
fields({chat, <<"types.moderation:CategoryAppliedInputTypes">>}) ->
    [
        {<<"harassment">>, <<"harassment">>, required, {list, raw}},
        {<<"harassment/threatening">>, <<"harassment_threatening">>, required, {list, raw}},
        {<<"hate">>, <<"hate">>, required, {list, raw}},
        {<<"hate/threatening">>, <<"hate_threatening">>, required, {list, raw}},
        {<<"illicit">>, <<"illicit">>, required, {list, raw}},
        {<<"illicit/violent">>, <<"illicit_violent">>, required, {list, raw}},
        {<<"self-harm">>, <<"self_harm">>, required, {list, raw}},
        {<<"self-harm/instructions">>, <<"self_harm_instructions">>, required, {list, raw}},
        {<<"self-harm/intent">>, <<"self_harm_intent">>, required, {list, raw}},
        {<<"sexual">>, <<"sexual">>, required, {list, raw}},
        {<<"sexual/minors">>, <<"sexual_minors">>, required, {list, raw}},
        {<<"violence">>, <<"violence">>, required, {list, raw}},
        {<<"violence/graphic">>, <<"violence_graphic">>, required, {list, raw}}
    ];
fields({chat, <<"types.moderation:CategoryScores">>}) ->
    [
        {<<"harassment">>, <<"harassment">>, required, chat_float},
        {<<"harassment/threatening">>, <<"harassment_threatening">>, required, chat_float},
        {<<"hate">>, <<"hate">>, required, chat_float},
        {<<"hate/threatening">>, <<"hate_threatening">>, required, chat_float},
        {<<"illicit">>, <<"illicit">>, required, chat_float},
        {<<"illicit/violent">>, <<"illicit_violent">>, required, chat_float},
        {<<"self-harm">>, <<"self_harm">>, required, chat_float},
        {<<"self-harm/instructions">>, <<"self_harm_instructions">>, required, chat_float},
        {<<"self-harm/intent">>, <<"self_harm_intent">>, required, chat_float},
        {<<"sexual">>, <<"sexual">>, required, chat_float},
        {<<"sexual/minors">>, <<"sexual_minors">>, required, chat_float},
        {<<"violence">>, <<"violence">>, required, chat_float},
        {<<"violence/graphic">>, <<"violence_graphic">>, required, chat_float}
    ];
fields({chat, <<"types.moderation:Moderation">>}) ->
    [
        {<<"categories">>, <<"categories">>, required, {chat, <<"types.moderation:Categories">>}},
        {<<"category_applied_input_types">>, <<"category_applied_input_types">>, required,
            {chat, <<"types.moderation:CategoryAppliedInputTypes">>}},
        {<<"category_scores">>, <<"category_scores">>, required,
            {chat, <<"types.moderation:CategoryScores">>}},
        {<<"flagged">>, <<"flagged">>, required, raw}
    ];
fields({chat, <<"types.moderation_create_response:ModerationCreateResponse">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"results">>, <<"results">>, required, {list, {chat, <<"types.moderation:Moderation">>}}}
    ];
fields({chat, <<"types.audio.transcription:Logprob">>}) ->
    [
        {<<"token">>, <<"token">>, null, raw},
        {<<"bytes">>, <<"bytes">>, null, {list, chat_float}},
        {<<"logprob">>, <<"logprob">>, null, chat_float}
    ];
fields({chat, <<"types.audio.transcription:Transcription">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"languages">>, <<"languages">>, null,
            {list, {chat, <<"types.audio.transcription_language:TranscriptionLanguage">>}}},
        {<<"logprobs">>, <<"logprobs">>, null,
            {list, {chat, <<"types.audio.transcription:Logprob">>}}},
        {<<"usage">>, <<"usage">>, null,
            {chat_union, [
                {<<"tokens">>, {chat, <<"types.audio.transcription:UsageTokens">>}},
                {<<"duration">>, {chat, <<"types.audio.transcription:UsageDuration">>}}
            ]}}
    ];
fields({chat, <<"types.audio.transcription:UsageDuration">>}) ->
    [
        {<<"seconds">>, <<"seconds">>, required, chat_float},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.audio.transcription:UsageTokens">>}) ->
    [
        {<<"input_tokens">>, <<"input_tokens">>, required, raw},
        {<<"output_tokens">>, <<"output_tokens">>, required, raw},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"input_token_details">>, <<"input_token_details">>, null,
            {chat, <<"types.audio.transcription:UsageTokensInputTokenDetails">>}}
    ];
fields({chat, <<"types.audio.transcription:UsageTokensInputTokenDetails">>}) ->
    [
        {<<"audio_tokens">>, <<"audio_tokens">>, null, raw},
        {<<"text_tokens">>, <<"text_tokens">>, null, raw}
    ];
fields({chat, <<"types.audio.transcription_diarized:TranscriptionDiarized">>}) ->
    [
        {<<"duration">>, <<"duration">>, required, chat_float},
        {<<"segments">>, <<"segments">>, required,
            {list,
                {chat,
                    <<"types.audio.transcription_diarized_segment:TranscriptionDiarizedSegment">>}}},
        {<<"task">>, <<"task">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"usage">>, <<"usage">>, null,
            {chat_union, [
                {<<"tokens">>, {chat, <<"types.audio.transcription_diarized:UsageTokens">>}},
                {<<"duration">>, {chat, <<"types.audio.transcription_diarized:UsageDuration">>}}
            ]}}
    ];
fields({chat, <<"types.audio.transcription_diarized:UsageDuration">>}) ->
    [
        {<<"seconds">>, <<"seconds">>, required, chat_float},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.audio.transcription_diarized:UsageTokens">>}) ->
    [
        {<<"input_tokens">>, <<"input_tokens">>, required, raw},
        {<<"output_tokens">>, <<"output_tokens">>, required, raw},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"input_token_details">>, <<"input_token_details">>, null,
            {chat, <<"types.audio.transcription_diarized:UsageTokensInputTokenDetails">>}}
    ];
fields({chat, <<"types.audio.transcription_diarized:UsageTokensInputTokenDetails">>}) ->
    [
        {<<"audio_tokens">>, <<"audio_tokens">>, null, raw},
        {<<"text_tokens">>, <<"text_tokens">>, null, raw}
    ];
fields({chat, <<"types.audio.transcription_diarized_segment:TranscriptionDiarizedSegment">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"end">>, <<"end">>, required, chat_float},
        {<<"speaker">>, <<"speaker">>, required, raw},
        {<<"start">>, <<"start">>, required, chat_float},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.audio.transcription_language:TranscriptionLanguage">>}) ->
    [
        {<<"code">>, <<"code">>, required, raw}
    ];
fields({chat, <<"types.audio.transcription_segment:TranscriptionSegment">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"avg_logprob">>, <<"avg_logprob">>, required, chat_float},
        {<<"compression_ratio">>, <<"compression_ratio">>, required, chat_float},
        {<<"end">>, <<"end">>, required, chat_float},
        {<<"no_speech_prob">>, <<"no_speech_prob">>, required, chat_float},
        {<<"seek">>, <<"seek">>, required, raw},
        {<<"start">>, <<"start">>, required, chat_float},
        {<<"temperature">>, <<"temperature">>, required, chat_float},
        {<<"text">>, <<"text">>, required, raw},
        {<<"tokens">>, <<"tokens">>, required, {list, raw}}
    ];
fields({chat, <<"types.audio.transcription_text_delta_event:Logprob">>}) ->
    [
        {<<"token">>, <<"token">>, null, raw},
        {<<"bytes">>, <<"bytes">>, null, {list, raw}},
        {<<"logprob">>, <<"logprob">>, null, chat_float}
    ];
fields({chat, <<"types.audio.transcription_text_delta_event:TranscriptionTextDeltaEvent">>}) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"logprobs">>, <<"logprobs">>, null,
            {list, {chat, <<"types.audio.transcription_text_delta_event:Logprob">>}}},
        {<<"segment_id">>, <<"segment_id">>, null, raw}
    ];
fields({chat, <<"types.audio.transcription_text_done_event:Logprob">>}) ->
    [
        {<<"token">>, <<"token">>, null, raw},
        {<<"bytes">>, <<"bytes">>, null, {list, raw}},
        {<<"logprob">>, <<"logprob">>, null, chat_float}
    ];
fields({chat, <<"types.audio.transcription_text_done_event:TranscriptionTextDoneEvent">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"languages">>, <<"languages">>, null,
            {list, {chat, <<"types.audio.transcription_language:TranscriptionLanguage">>}}},
        {<<"logprobs">>, <<"logprobs">>, null,
            {list, {chat, <<"types.audio.transcription_text_done_event:Logprob">>}}},
        {<<"usage">>, <<"usage">>, null,
            {chat, <<"types.audio.transcription_text_done_event:Usage">>}}
    ];
fields({chat, <<"types.audio.transcription_text_done_event:Usage">>}) ->
    [
        {<<"input_tokens">>, <<"input_tokens">>, required, raw},
        {<<"output_tokens">>, <<"output_tokens">>, required, raw},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"input_token_details">>, <<"input_token_details">>, null,
            {chat, <<"types.audio.transcription_text_done_event:UsageInputTokenDetails">>}}
    ];
fields({chat, <<"types.audio.transcription_text_done_event:UsageInputTokenDetails">>}) ->
    [
        {<<"audio_tokens">>, <<"audio_tokens">>, null, raw},
        {<<"text_tokens">>, <<"text_tokens">>, null, raw}
    ];
fields({chat, <<"types.audio.transcription_text_segment_event:TranscriptionTextSegmentEvent">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"end">>, <<"end">>, required, chat_float},
        {<<"speaker">>, <<"speaker">>, required, raw},
        {<<"start">>, <<"start">>, required, chat_float},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.audio.transcription_verbose:TranscriptionVerbose">>}) ->
    [
        {<<"duration">>, <<"duration">>, required, chat_float},
        {<<"language">>, <<"language">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"segments">>, <<"segments">>, null,
            {list, {chat, <<"types.audio.transcription_segment:TranscriptionSegment">>}}},
        {<<"usage">>, <<"usage">>, null, {chat, <<"types.audio.transcription_verbose:Usage">>}},
        {<<"words">>, <<"words">>, null,
            {list, {chat, <<"types.audio.transcription_word:TranscriptionWord">>}}}
    ];
fields({chat, <<"types.audio.transcription_verbose:Usage">>}) ->
    [
        {<<"seconds">>, <<"seconds">>, required, chat_float},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.audio.transcription_word:TranscriptionWord">>}) ->
    [
        {<<"end">>, <<"end">>, required, chat_float},
        {<<"start">>, <<"start">>, required, chat_float},
        {<<"word">>, <<"word">>, required, raw}
    ];
fields({chat, <<"types.audio.translation:Translation">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw}
    ];
fields({chat, <<"types.audio.translation_verbose:TranslationVerbose">>}) ->
    [
        {<<"duration">>, <<"duration">>, required, chat_float},
        {<<"language">>, <<"language">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"segments">>, <<"segments">>, null,
            {list, {chat, <<"types.audio.transcription_segment:TranscriptionSegment">>}}}
    ];
fields({chat, <<"types.audio.voice:Voice">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"prompt">>, <<"prompt">>, null, raw}
    ];
fields({chat, <<"types.audio.voice_consent:VoiceConsent">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"language">>, <<"language">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.audio.voice_consent_deleted:VoiceConsentDeleted">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"deleted">>, <<"deleted">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.audio.voice_deleted:VoiceDeleted">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"deleted">>, <<"deleted">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.image:Image">>}) ->
    [
        {<<"b64_json">>, <<"b64_json">>, null, raw},
        {<<"revised_prompt">>, <<"revised_prompt">>, null, raw},
        {<<"url">>, <<"url">>, null, raw}
    ];
fields({chat, <<"types.image_edit_completed_event:ImageEditCompletedEvent">>}) ->
    [
        {<<"b64_json">>, <<"b64_json">>, required, raw},
        {<<"background">>, <<"background">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"output_format">>, <<"output_format">>, required, raw},
        {<<"quality">>, <<"quality">>, required, raw},
        {<<"size">>, <<"size">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"usage">>, <<"usage">>, required, {chat, <<"types.image_edit_completed_event:Usage">>}},
        {<<"safety_identifier">>, <<"safety_identifier">>, null, raw}
    ];
fields({chat, <<"types.image_edit_completed_event:Usage">>}) ->
    [
        {<<"input_tokens">>, <<"input_tokens">>, required, raw},
        {<<"input_tokens_details">>, <<"input_tokens_details">>, required,
            {chat, <<"types.image_edit_completed_event:UsageInputTokensDetails">>}},
        {<<"output_tokens">>, <<"output_tokens">>, required, raw},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw}
    ];
fields({chat, <<"types.image_edit_completed_event:UsageInputTokensDetails">>}) ->
    [
        {<<"image_tokens">>, <<"image_tokens">>, required, raw},
        {<<"text_tokens">>, <<"text_tokens">>, required, raw}
    ];
fields({chat, <<"types.image_edit_partial_image_event:ImageEditPartialImageEvent">>}) ->
    [
        {<<"b64_json">>, <<"b64_json">>, required, raw},
        {<<"background">>, <<"background">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"output_format">>, <<"output_format">>, required, raw},
        {<<"partial_image_index">>, <<"partial_image_index">>, required, raw},
        {<<"quality">>, <<"quality">>, required, raw},
        {<<"size">>, <<"size">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.image_gen_completed_event:ImageGenCompletedEvent">>}) ->
    [
        {<<"b64_json">>, <<"b64_json">>, required, raw},
        {<<"background">>, <<"background">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"output_format">>, <<"output_format">>, required, raw},
        {<<"quality">>, <<"quality">>, required, raw},
        {<<"size">>, <<"size">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"usage">>, <<"usage">>, required, {chat, <<"types.image_gen_completed_event:Usage">>}},
        {<<"safety_identifier">>, <<"safety_identifier">>, null, raw}
    ];
fields({chat, <<"types.image_gen_completed_event:Usage">>}) ->
    [
        {<<"input_tokens">>, <<"input_tokens">>, required, raw},
        {<<"input_tokens_details">>, <<"input_tokens_details">>, required,
            {chat, <<"types.image_gen_completed_event:UsageInputTokensDetails">>}},
        {<<"output_tokens">>, <<"output_tokens">>, required, raw},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw}
    ];
fields({chat, <<"types.image_gen_completed_event:UsageInputTokensDetails">>}) ->
    [
        {<<"image_tokens">>, <<"image_tokens">>, required, raw},
        {<<"text_tokens">>, <<"text_tokens">>, required, raw}
    ];
fields({chat, <<"types.image_gen_partial_image_event:ImageGenPartialImageEvent">>}) ->
    [
        {<<"b64_json">>, <<"b64_json">>, required, raw},
        {<<"background">>, <<"background">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"output_format">>, <<"output_format">>, required, raw},
        {<<"partial_image_index">>, <<"partial_image_index">>, required, raw},
        {<<"quality">>, <<"quality">>, required, raw},
        {<<"size">>, <<"size">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.images_response:ImagesResponse">>}) ->
    [
        {<<"created">>, <<"created">>, required, raw},
        {<<"background">>, <<"background">>, null, raw},
        {<<"data">>, <<"data">>, null, {list, {chat, <<"types.image:Image">>}}},
        {<<"output_format">>, <<"output_format">>, null, raw},
        {<<"quality">>, <<"quality">>, null, raw},
        {<<"safety_identifier">>, <<"safety_identifier">>, null, raw},
        {<<"size">>, <<"size">>, null, raw},
        {<<"svg_usage">>, <<"svg_usage">>, null, {chat, <<"types.images_response:SvgUsage">>}},
        {<<"usage">>, <<"usage">>, null, {chat, <<"types.images_response:Usage">>}}
    ];
fields({chat, <<"types.images_response:SvgUsage">>}) ->
    [
        {<<"input_tokens">>, <<"input_tokens">>, required, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"output_tokens">>, <<"output_tokens">>, required, raw},
        {<<"reasoning_tokens">>, <<"reasoning_tokens">>, required, raw},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw}
    ];
fields({chat, <<"types.images_response:Usage">>}) ->
    [
        {<<"input_tokens">>, <<"input_tokens">>, required, raw},
        {<<"input_tokens_details">>, <<"input_tokens_details">>, required,
            {chat, <<"types.images_response:UsageInputTokensDetails">>}},
        {<<"output_tokens">>, <<"output_tokens">>, required, raw},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw},
        {<<"output_tokens_details">>, <<"output_tokens_details">>, null,
            {chat, <<"types.images_response:UsageOutputTokensDetails">>}}
    ];
fields({chat, <<"types.images_response:UsageInputTokensDetails">>}) ->
    [
        {<<"image_tokens">>, <<"image_tokens">>, required, raw},
        {<<"text_tokens">>, <<"text_tokens">>, required, raw}
    ];
fields({chat, <<"types.images_response:UsageOutputTokensDetails">>}) ->
    [
        {<<"image_tokens">>, <<"image_tokens">>, required, raw},
        {<<"text_tokens">>, <<"text_tokens">>, required, raw}
    ];
fields({chat, <<"types.upload:Upload">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"bytes">>, <<"bytes">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"expires_at">>, <<"expires_at">>, required, raw},
        {<<"filename">>, <<"filename">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"purpose">>, <<"purpose">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"file">>, <<"file">>, null, {chat, <<"types.file_object:FileObject">>}}
    ];
fields({chat, <<"types.uploads.upload_part:UploadPart">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"upload_id">>, <<"upload_id">>, required, raw}
    ];
fields({chat, <<"types.video:Video">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"completed_at">>, <<"completed_at">>, null, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"error">>, <<"error">>, null, {chat, <<"types.video_create_error:VideoCreateError">>}},
        {<<"expires_at">>, <<"expires_at">>, null, raw},
        {<<"model">>, <<"model">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"progress">>, <<"progress">>, required, raw},
        {<<"prompt">>, <<"prompt">>, null, raw},
        {<<"remixed_from_video_id">>, <<"remixed_from_video_id">>, null, raw},
        {<<"seconds">>, <<"seconds">>, required, raw},
        {<<"size">>, <<"size">>, required, raw},
        {<<"status">>, <<"status">>, required, raw}
    ];
fields({chat, <<"types.video_create_character_response:VideoCreateCharacterResponse">>}) ->
    [
        {<<"id">>, <<"id">>, null, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"name">>, <<"name">>, null, raw}
    ];
fields({chat, <<"types.video_create_error:Misalignment">>}) ->
    [
        {<<"detailed_explanation">>, <<"detailed_explanation">>, null, raw},
        {<<"error_type">>, <<"error_type">>, null, raw},
        {<<"review_target">>, <<"review_target">>, null, raw},
        {<<"steer">>, <<"steer">>, null, {chat, <<"types.video_create_error:MisalignmentSteer">>}}
    ];
fields({chat, <<"types.video_create_error:MisalignmentSteer">>}) ->
    [
        {<<"message">>, <<"message">>, required, raw}
    ];
fields({chat, <<"types.video_create_error:VideoCreateError">>}) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"headers">>, <<"headers">>, null, raw},
        {<<"misalignment">>, <<"misalignment">>, null,
            {chat, <<"types.video_create_error:Misalignment">>}},
        {<<"param">>, <<"param">>, null, raw},
        {<<"type">>, <<"type">>, null, raw}
    ];
fields({chat, <<"types.video_delete_response:VideoDeleteResponse">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"deleted">>, <<"deleted">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.video_get_character_response:VideoGetCharacterResponse">>}) ->
    [
        {<<"id">>, <<"id">>, null, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"name">>, <<"name">>, null, raw}
    ];
fields({chat, <<"types.batch:Batch">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"completion_window">>, <<"completion_window">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"endpoint">>, <<"endpoint">>, required, raw},
        {<<"input_file_id">>, <<"input_file_id">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"cancelled_at">>, <<"cancelled_at">>, null, raw},
        {<<"cancelling_at">>, <<"cancelling_at">>, null, raw},
        {<<"completed_at">>, <<"completed_at">>, null, raw},
        {<<"error_file_id">>, <<"error_file_id">>, null, raw},
        {<<"errors">>, <<"errors">>, null, {chat, <<"types.batch:Errors">>}},
        {<<"expired_at">>, <<"expired_at">>, null, raw},
        {<<"expires_at">>, <<"expires_at">>, null, raw},
        {<<"failed_at">>, <<"failed_at">>, null, raw},
        {<<"finalizing_at">>, <<"finalizing_at">>, null, raw},
        {<<"in_progress_at">>, <<"in_progress_at">>, null, raw},
        {<<"metadata">>, <<"metadata">>, null, raw},
        {<<"model">>, <<"model">>, null, raw},
        {<<"output_file_id">>, <<"output_file_id">>, null, raw},
        {<<"request_counts">>, <<"request_counts">>, null,
            {chat, <<"types.batch_request_counts:BatchRequestCounts">>}},
        {<<"usage">>, <<"usage">>, null, {chat, <<"types.batch_usage:BatchUsage">>}}
    ];
fields({chat, <<"types.batch:Errors">>}) ->
    [
        {<<"data">>, <<"data">>, null, {list, {chat, <<"types.batch_error:BatchError">>}}},
        {<<"object">>, <<"object">>, null, raw}
    ];
fields({chat, <<"types.batch_error:BatchError">>}) ->
    [
        {<<"code">>, <<"code">>, null, raw},
        {<<"line">>, <<"line">>, null, raw},
        {<<"message">>, <<"message">>, null, raw},
        {<<"param">>, <<"param">>, null, raw}
    ];
fields({chat, <<"types.batch_request_counts:BatchRequestCounts">>}) ->
    [
        {<<"completed">>, <<"completed">>, required, raw},
        {<<"failed">>, <<"failed">>, required, raw},
        {<<"total">>, <<"total">>, required, raw}
    ];
fields({chat, <<"types.batch_usage:BatchUsage">>}) ->
    [
        {<<"input_tokens">>, <<"input_tokens">>, required, raw},
        {<<"input_tokens_details">>, <<"input_tokens_details">>, required,
            {chat, <<"types.batch_usage:InputTokensDetails">>}},
        {<<"output_tokens">>, <<"output_tokens">>, required, raw},
        {<<"output_tokens_details">>, <<"output_tokens_details">>, required,
            {chat, <<"types.batch_usage:OutputTokensDetails">>}},
        {<<"total_tokens">>, <<"total_tokens">>, required, raw}
    ];
fields({chat, <<"types.batch_usage:InputTokensDetails">>}) ->
    [{<<"cached_tokens">>, <<"cached_tokens">>, required, raw}];
fields({chat, <<"types.batch_usage:OutputTokensDetails">>}) ->
    [{<<"reasoning_tokens">>, <<"reasoning_tokens">>, required, raw}];
fields({chat, <<"types.fine_tuning.alpha.grader_run_response:GraderRunResponse">>}) ->
    [
        {<<"metadata">>, <<"metadata">>, required,
            {chat, <<"types.fine_tuning.alpha.grader_run_response:Metadata">>}},
        {<<"model_grader_token_usage_per_model">>, <<"api_model_grader_token_usage_per_model">>,
            required, raw},
        {<<"reward">>, <<"reward">>, required, chat_float},
        {<<"sub_rewards">>, <<"sub_rewards">>, required, raw}
    ];
fields({chat, <<"types.fine_tuning.alpha.grader_run_response:Metadata">>}) ->
    [
        {<<"errors">>, <<"errors">>, required,
            {chat, <<"types.fine_tuning.alpha.grader_run_response:MetadataErrors">>}},
        {<<"execution_time">>, <<"execution_time">>, required, chat_float},
        {<<"name">>, <<"name">>, required, raw},
        {<<"sampled_model_name">>, <<"sampled_model_name">>, null, raw},
        {<<"scores">>, <<"scores">>, required, raw},
        {<<"token_usage">>, <<"token_usage">>, null, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.fine_tuning.alpha.grader_run_response:MetadataErrors">>}) ->
    [
        {<<"formula_parse_error">>, <<"formula_parse_error">>, required, raw},
        {<<"invalid_variable_error">>, <<"invalid_variable_error">>, required, raw},
        {<<"model_grader_parse_error">>, <<"api_model_grader_parse_error">>, required, raw},
        {<<"model_grader_refusal_error">>, <<"api_model_grader_refusal_error">>, required, raw},
        {<<"model_grader_server_error">>, <<"api_model_grader_server_error">>, required, raw},
        {<<"model_grader_server_error_details">>, <<"api_model_grader_server_error_details">>, null,
            raw},
        {<<"other_error">>, <<"other_error">>, required, raw},
        {<<"python_grader_runtime_error">>, <<"python_grader_runtime_error">>, required, raw},
        {<<"python_grader_runtime_error_details">>, <<"python_grader_runtime_error_details">>, null,
            raw},
        {<<"python_grader_server_error">>, <<"python_grader_server_error">>, required, raw},
        {<<"python_grader_server_error_type">>, <<"python_grader_server_error_type">>, null, raw},
        {<<"sample_parse_error">>, <<"sample_parse_error">>, required, raw},
        {<<"truncated_observation_error">>, <<"truncated_observation_error">>, required, raw},
        {<<"unresponsive_reward_error">>, <<"unresponsive_reward_error">>, required, raw}
    ];
fields({chat, <<"types.fine_tuning.alpha.grader_validate_response:GraderValidateResponse">>}) ->
    [
        {<<"grader">>, <<"grader">>, null,
            {chat_union, [
                {<<"string_check">>,
                    {chat, <<"types.graders.string_check_grader:StringCheckGrader">>}},
                {<<"text_similarity">>,
                    {chat, <<"types.graders.text_similarity_grader:TextSimilarityGrader">>}},
                {<<"python">>, {chat, <<"types.graders.python_grader:PythonGrader">>}},
                {<<"score_model">>,
                    {chat, <<"types.graders.score_model_grader:ScoreModelGrader">>}},
                {<<"multi">>, {chat, <<"types.graders.multi_grader:MultiGrader">>}}
            ]}}
    ];
fields(
    {chat, <<"types.fine_tuning.checkpoints.permission_create_response:PermissionCreateResponse">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"project_id">>, <<"project_id">>, required, raw}
    ];
fields(
    {chat, <<"types.fine_tuning.checkpoints.permission_delete_response:PermissionDeleteResponse">>}
) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"deleted">>, <<"deleted">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.fine_tuning.checkpoints.permission_list_response:PermissionListResponse">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"project_id">>, <<"project_id">>, required, raw}
    ];
fields({chat, <<"types.fine_tuning.checkpoints.permission_retrieve_response:Data">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"project_id">>, <<"project_id">>, required, raw}
    ];
fields(
    {chat,
        <<"types.fine_tuning.checkpoints.permission_retrieve_response:PermissionRetrieveResponse">>}
) ->
    [
        {<<"data">>, <<"data">>, required,
            {list, {chat, <<"types.fine_tuning.checkpoints.permission_retrieve_response:Data">>}}},
        {<<"has_more">>, <<"has_more">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"first_id">>, <<"first_id">>, null, raw},
        {<<"last_id">>, <<"last_id">>, null, raw}
    ];
fields({chat, <<"types.fine_tuning.dpo_hyperparameters:DpoHyperparameters">>}) ->
    [
        {<<"batch_size">>, <<"batch_size">>, null, raw},
        {<<"beta">>, <<"beta">>, null, raw},
        {<<"learning_rate_multiplier">>, <<"learning_rate_multiplier">>, null, raw},
        {<<"n_epochs">>, <<"n_epochs">>, null, raw}
    ];
fields({chat, <<"types.fine_tuning.dpo_method:DpoMethod">>}) ->
    [
        {<<"hyperparameters">>, <<"hyperparameters">>, null,
            {chat, <<"types.fine_tuning.dpo_hyperparameters:DpoHyperparameters">>}}
    ];
fields({chat, <<"types.fine_tuning.fine_tuning_job:Error">>}) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"param">>, <<"param">>, null, raw}
    ];
fields({chat, <<"types.fine_tuning.fine_tuning_job:FineTuningJob">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"error">>, <<"error">>, null, {chat, <<"types.fine_tuning.fine_tuning_job:Error">>}},
        {<<"fine_tuned_model">>, <<"fine_tuned_model">>, null, raw},
        {<<"finished_at">>, <<"finished_at">>, null, raw},
        {<<"hyperparameters">>, <<"hyperparameters">>, required,
            {chat, <<"types.fine_tuning.fine_tuning_job:Hyperparameters">>}},
        {<<"model">>, <<"model">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"organization_id">>, <<"organization_id">>, required, raw},
        {<<"result_files">>, <<"result_files">>, required, {list, raw}},
        {<<"seed">>, <<"seed">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"trained_tokens">>, <<"trained_tokens">>, null, raw},
        {<<"training_file">>, <<"training_file">>, required, raw},
        {<<"validation_file">>, <<"validation_file">>, null, raw},
        {<<"estimated_finish">>, <<"estimated_finish">>, null, raw},
        {<<"integrations">>, <<"integrations">>, null,
            {list,
                {chat,
                    <<"types.fine_tuning.fine_tuning_job_wandb_integration_object:FineTuningJobWandbIntegrationObject">>}}},
        {<<"metadata">>, <<"metadata">>, null, raw},
        {<<"method">>, <<"method">>, null, {chat, <<"types.fine_tuning.fine_tuning_job:Method">>}}
    ];
fields({chat, <<"types.fine_tuning.fine_tuning_job:Hyperparameters">>}) ->
    [
        {<<"batch_size">>, <<"batch_size">>, null, raw},
        {<<"learning_rate_multiplier">>, <<"learning_rate_multiplier">>, null, raw},
        {<<"n_epochs">>, <<"n_epochs">>, null, raw}
    ];
fields({chat, <<"types.fine_tuning.fine_tuning_job:Method">>}) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"dpo">>, <<"dpo">>, null, {chat, <<"types.fine_tuning.dpo_method:DpoMethod">>}},
        {<<"reinforcement">>, <<"reinforcement">>, null,
            {chat, <<"types.fine_tuning.reinforcement_method:ReinforcementMethod">>}},
        {<<"supervised">>, <<"supervised">>, null,
            {chat, <<"types.fine_tuning.supervised_method:SupervisedMethod">>}}
    ];
fields({chat, <<"types.fine_tuning.fine_tuning_job_event:FineTuningJobEvent">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"level">>, <<"level">>, required, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"data">>, <<"data">>, null, raw},
        {<<"type">>, <<"type">>, null, raw}
    ];
fields(
    {chat, <<"types.fine_tuning.fine_tuning_job_wandb_integration:FineTuningJobWandbIntegration">>}
) ->
    [
        {<<"project">>, <<"project">>, required, raw},
        {<<"entity">>, <<"entity">>, null, raw},
        {<<"name">>, <<"name">>, null, raw},
        {<<"tags">>, <<"tags">>, null, {list, raw}}
    ];
fields(
    {chat,
        <<"types.fine_tuning.fine_tuning_job_wandb_integration_object:FineTuningJobWandbIntegrationObject">>}
) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"wandb">>, <<"wandb">>, required,
            {chat,
                <<"types.fine_tuning.fine_tuning_job_wandb_integration:FineTuningJobWandbIntegration">>}}
    ];
fields({chat, <<"types.fine_tuning.jobs.fine_tuning_job_checkpoint:FineTuningJobCheckpoint">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"fine_tuned_model_checkpoint">>, <<"fine_tuned_model_checkpoint">>, required, raw},
        {<<"fine_tuning_job_id">>, <<"fine_tuning_job_id">>, required, raw},
        {<<"metrics">>, <<"metrics">>, required,
            {chat, <<"types.fine_tuning.jobs.fine_tuning_job_checkpoint:Metrics">>}},
        {<<"object">>, <<"object">>, required, raw},
        {<<"step_number">>, <<"step_number">>, required, raw}
    ];
fields({chat, <<"types.fine_tuning.jobs.fine_tuning_job_checkpoint:Metrics">>}) ->
    [
        {<<"full_valid_loss">>, <<"full_valid_loss">>, null, chat_float},
        {<<"full_valid_mean_token_accuracy">>, <<"full_valid_mean_token_accuracy">>, null,
            chat_float},
        {<<"step">>, <<"step">>, null, chat_float},
        {<<"train_loss">>, <<"train_loss">>, null, chat_float},
        {<<"train_mean_token_accuracy">>, <<"train_mean_token_accuracy">>, null, chat_float},
        {<<"valid_loss">>, <<"valid_loss">>, null, chat_float},
        {<<"valid_mean_token_accuracy">>, <<"valid_mean_token_accuracy">>, null, chat_float}
    ];
fields({chat, <<"types.fine_tuning.reinforcement_hyperparameters:ReinforcementHyperparameters">>}) ->
    [
        {<<"batch_size">>, <<"batch_size">>, null, raw},
        {<<"compute_multiplier">>, <<"compute_multiplier">>, null, raw},
        {<<"eval_interval">>, <<"eval_interval">>, null, raw},
        {<<"eval_samples">>, <<"eval_samples">>, null, raw},
        {<<"learning_rate_multiplier">>, <<"learning_rate_multiplier">>, null, raw},
        {<<"n_epochs">>, <<"n_epochs">>, null, raw},
        {<<"reasoning_effort">>, <<"reasoning_effort">>, null, raw}
    ];
fields({chat, <<"types.fine_tuning.reinforcement_method:ReinforcementMethod">>}) ->
    [
        {<<"grader">>, <<"grader">>, required,
            {chat_union, [
                {<<"string_check">>,
                    {chat, <<"types.graders.string_check_grader:StringCheckGrader">>}},
                {<<"text_similarity">>,
                    {chat, <<"types.graders.text_similarity_grader:TextSimilarityGrader">>}},
                {<<"python">>, {chat, <<"types.graders.python_grader:PythonGrader">>}},
                {<<"score_model">>,
                    {chat, <<"types.graders.score_model_grader:ScoreModelGrader">>}},
                {<<"multi">>, {chat, <<"types.graders.multi_grader:MultiGrader">>}}
            ]}},
        {<<"hyperparameters">>, <<"hyperparameters">>, null,
            {chat,
                <<"types.fine_tuning.reinforcement_hyperparameters:ReinforcementHyperparameters">>}}
    ];
fields({chat, <<"types.fine_tuning.supervised_hyperparameters:SupervisedHyperparameters">>}) ->
    [
        {<<"batch_size">>, <<"batch_size">>, null, raw},
        {<<"learning_rate_multiplier">>, <<"learning_rate_multiplier">>, null, raw},
        {<<"n_epochs">>, <<"n_epochs">>, null, raw}
    ];
fields({chat, <<"types.fine_tuning.supervised_method:SupervisedMethod">>}) ->
    [
        {<<"hyperparameters">>, <<"hyperparameters">>, null,
            {chat, <<"types.fine_tuning.supervised_hyperparameters:SupervisedHyperparameters">>}}
    ];
fields({chat, <<"types.graders.label_model_grader:Input">>}) ->
    [
        {<<"content">>, <<"content">>, required,
            {grader_content, [
                {<<"input_text">>,
                    {chat, <<"types.responses.response_input_text:ResponseInputText">>}},
                {<<"output_text">>,
                    {chat, <<"types.graders.label_model_grader:InputContentOutputText">>}},
                {<<"input_image">>,
                    {chat, <<"types.graders.label_model_grader:InputContentInputImage">>}},
                {<<"input_audio">>,
                    {chat, <<"types.responses.response_input_audio:ResponseInputAudio">>}}
            ]}},
        {<<"role">>, <<"role">>, required, raw},
        {<<"type">>, <<"type">>, null, raw}
    ];
fields({chat, <<"types.graders.label_model_grader:InputContentInputImage">>}) ->
    [
        {<<"image_url">>, <<"image_url">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"detail">>, <<"detail">>, null, raw}
    ];
fields({chat, <<"types.graders.label_model_grader:InputContentOutputText">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.graders.label_model_grader:LabelModelGrader">>}) ->
    [
        {<<"input">>, <<"input">>, required,
            {list, {chat, <<"types.graders.label_model_grader:Input">>}}},
        {<<"labels">>, <<"labels">>, required, {list, raw}},
        {<<"model">>, <<"model">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"passing_labels">>, <<"passing_labels">>, required, {list, raw}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.graders.multi_grader:MultiGrader">>}) ->
    [
        {<<"calculate_output">>, <<"calculate_output">>, required, raw},
        {<<"graders">>, <<"graders">>, required,
            {chat_union, [
                {<<"string_check">>,
                    {chat, <<"types.graders.string_check_grader:StringCheckGrader">>}},
                {<<"text_similarity">>,
                    {chat, <<"types.graders.text_similarity_grader:TextSimilarityGrader">>}},
                {<<"python">>, {chat, <<"types.graders.python_grader:PythonGrader">>}},
                {<<"score_model">>,
                    {chat, <<"types.graders.score_model_grader:ScoreModelGrader">>}},
                {<<"label_model">>, {chat, <<"types.graders.label_model_grader:LabelModelGrader">>}}
            ]}},
        {<<"name">>, <<"name">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.graders.python_grader:PythonGrader">>}) ->
    [
        {<<"name">>, <<"name">>, required, raw},
        {<<"source">>, <<"source">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"image_tag">>, <<"image_tag">>, null, raw}
    ];
fields({chat, <<"types.graders.score_model_grader:Input">>}) ->
    [
        {<<"content">>, <<"content">>, required,
            {grader_content, [
                {<<"input_text">>,
                    {chat, <<"types.responses.response_input_text:ResponseInputText">>}},
                {<<"output_text">>,
                    {chat, <<"types.graders.score_model_grader:InputContentOutputText">>}},
                {<<"input_image">>,
                    {chat, <<"types.graders.score_model_grader:InputContentInputImage">>}},
                {<<"input_audio">>,
                    {chat, <<"types.responses.response_input_audio:ResponseInputAudio">>}}
            ]}},
        {<<"role">>, <<"role">>, required, raw},
        {<<"type">>, <<"type">>, null, raw}
    ];
fields({chat, <<"types.graders.score_model_grader:InputContentInputImage">>}) ->
    [
        {<<"image_url">>, <<"image_url">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"detail">>, <<"detail">>, null, raw}
    ];
fields({chat, <<"types.graders.score_model_grader:InputContentOutputText">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.graders.score_model_grader:SamplingParams">>}) ->
    [
        {<<"max_completions_tokens">>, <<"max_completions_tokens">>, null, raw},
        {<<"reasoning_effort">>, <<"reasoning_effort">>, null, raw},
        {<<"seed">>, <<"seed">>, null, raw},
        {<<"temperature">>, <<"temperature">>, null, chat_float},
        {<<"top_p">>, <<"top_p">>, null, chat_float}
    ];
fields({chat, <<"types.graders.score_model_grader:ScoreModelGrader">>}) ->
    [
        {<<"input">>, <<"input">>, required,
            {list, {chat, <<"types.graders.score_model_grader:Input">>}}},
        {<<"model">>, <<"model">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"range">>, <<"range">>, null, {list, chat_float}},
        {<<"sampling_params">>, <<"sampling_params">>, null,
            {chat, <<"types.graders.score_model_grader:SamplingParams">>}}
    ];
fields({chat, <<"types.graders.string_check_grader:StringCheckGrader">>}) ->
    [
        {<<"input">>, <<"input">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"operation">>, <<"operation">>, required, raw},
        {<<"reference">>, <<"reference">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.graders.text_similarity_grader:TextSimilarityGrader">>}) ->
    [
        {<<"evaluation_metric">>, <<"evaluation_metric">>, required, raw},
        {<<"input">>, <<"input">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"reference">>, <<"reference">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.other_file_chunking_strategy_object:OtherFileChunkingStrategyObject">>}) ->
    [{<<"type">>, <<"type">>, required, raw}];
fields({chat, <<"types.responses.response_input_audio:InputAudio">>}) ->
    [
        {<<"data">>, <<"data">>, required, raw},
        {<<"format">>, <<"format">>, required, raw}
    ];
fields({chat, <<"types.responses.response_input_audio:ResponseInputAudio">>}) ->
    [
        {<<"input_audio">>, <<"input_audio">>, required,
            {chat, <<"types.responses.response_input_audio:InputAudio">>}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.static_file_chunking_strategy:StaticFileChunkingStrategy">>}) ->
    [
        {<<"chunk_overlap_tokens">>, <<"chunk_overlap_tokens">>, required, raw},
        {<<"max_chunk_size_tokens">>, <<"max_chunk_size_tokens">>, required, raw}
    ];
fields({chat, <<"types.static_file_chunking_strategy_object:StaticFileChunkingStrategyObject">>}) ->
    [
        {<<"static">>, <<"static">>, required,
            {chat, <<"types.static_file_chunking_strategy:StaticFileChunkingStrategy">>}},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.vector_store:ExpiresAfter">>}) ->
    [
        {<<"anchor">>, <<"anchor">>, required, raw},
        {<<"days">>, <<"days">>, required, raw}
    ];
fields({chat, <<"types.vector_store:FileCounts">>}) ->
    [
        {<<"cancelled">>, <<"cancelled">>, required, raw},
        {<<"completed">>, <<"completed">>, required, raw},
        {<<"failed">>, <<"failed">>, required, raw},
        {<<"in_progress">>, <<"in_progress">>, required, raw},
        {<<"total">>, <<"total">>, required, raw}
    ];
fields({chat, <<"types.vector_store:VectorStore">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"file_counts">>, <<"file_counts">>, required,
            {chat, <<"types.vector_store:FileCounts">>}},
        {<<"last_active_at">>, <<"last_active_at">>, null, raw},
        {<<"metadata">>, <<"metadata">>, null, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"object">>, <<"object">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"usage_bytes">>, <<"usage_bytes">>, required, raw},
        {<<"expires_after">>, <<"expires_after">>, null,
            {chat, <<"types.vector_store:ExpiresAfter">>}},
        {<<"expires_at">>, <<"expires_at">>, null, raw}
    ];
fields({chat, <<"types.vector_store_deleted:VectorStoreDeleted">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"deleted">>, <<"deleted">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.vector_store_search_response:Content">>}) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields({chat, <<"types.vector_store_search_response:VectorStoreSearchResponse">>}) ->
    [
        {<<"attributes">>, <<"attributes">>, null, raw},
        {<<"content">>, <<"content">>, required,
            {list, {chat, <<"types.vector_store_search_response:Content">>}}},
        {<<"file_id">>, <<"file_id">>, required, raw},
        {<<"filename">>, <<"filename">>, required, raw},
        {<<"score">>, <<"score">>, required, chat_float}
    ];
fields({chat, <<"types.vector_stores.file_content_response:FileContentResponse">>}) ->
    [
        {<<"text">>, <<"text">>, null, raw},
        {<<"type">>, <<"type">>, null, raw}
    ];
fields({chat, <<"types.vector_stores.vector_store_file:LastError">>}) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"message">>, <<"message">>, required, raw}
    ];
fields({chat, <<"types.vector_stores.vector_store_file:VectorStoreFile">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"last_error">>, <<"last_error">>, null,
            {chat, <<"types.vector_stores.vector_store_file:LastError">>}},
        {<<"object">>, <<"object">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"usage_bytes">>, <<"usage_bytes">>, required, raw},
        {<<"vector_store_id">>, <<"vector_store_id">>, required, raw},
        {<<"attributes">>, <<"attributes">>, null, raw},
        {<<"chunking_strategy">>, <<"chunking_strategy">>, null,
            {chat_union, [
                {<<"static">>,
                    {chat,
                        <<"types.static_file_chunking_strategy_object:StaticFileChunkingStrategyObject">>}},
                {<<"other">>,
                    {chat,
                        <<"types.other_file_chunking_strategy_object:OtherFileChunkingStrategyObject">>}}
            ]}}
    ];
fields({chat, <<"types.vector_stores.vector_store_file_batch:FileCounts">>}) ->
    [
        {<<"cancelled">>, <<"cancelled">>, required, raw},
        {<<"completed">>, <<"completed">>, required, raw},
        {<<"failed">>, <<"failed">>, required, raw},
        {<<"in_progress">>, <<"in_progress">>, required, raw},
        {<<"total">>, <<"total">>, required, raw}
    ];
fields({chat, <<"types.vector_stores.vector_store_file_batch:VectorStoreFileBatch">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"created_at">>, <<"created_at">>, required, raw},
        {<<"file_counts">>, <<"file_counts">>, required,
            {chat, <<"types.vector_stores.vector_store_file_batch:FileCounts">>}},
        {<<"object">>, <<"object">>, required, raw},
        {<<"status">>, <<"status">>, required, raw},
        {<<"vector_store_id">>, <<"vector_store_id">>, required, raw}
    ];
fields({chat, <<"types.vector_stores.vector_store_file_deleted:VectorStoreFileDeleted">>}) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"deleted">>, <<"deleted">>, required, raw},
        {<<"object">>, <<"object">>, required, raw}
    ];
fields({chat, <<"types.graders.grader_inputs:GraderInputItemOutputText">>}) ->
    [{<<"text">>, <<"text">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields({chat, <<"types.graders.grader_inputs:GraderInputItemInputImage">>}) ->
    [
        {<<"image_url">>, <<"image_url">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"detail">>, <<"detail">>, null, raw}
    ];
fields(compaction) ->
    required([<<"id">>, <<"created_at">>, <<"object">>]) ++
        [
            {<<"output">>, <<"output">>, required, {list, compact_output}},
            {<<"usage">>, <<"usage">>, required, usage},
            {<<"image">>, <<"image">>, null, compaction_image}
        ];
fields(compaction_image) ->
    required([<<"context_compression">>]);
fields(compaction_item) ->
    required([<<"id">>, <<"encrypted_content">>, <<"type">>]) ++
        [
            {<<"created_by">>, <<"created_by">>, null, raw}
        ];
fields(input_token_count) ->
    required([<<"input_tokens">>, <<"object">>]);
fields(responses) ->
    required([
        <<"id">>,
        <<"created_at">>,
        <<"model">>,
        <<"object">>,
        <<"parallel_tool_calls">>
    ]) ++
        [
            {<<"output">>, <<"output">>, required, {list, output}},
            {<<"tool_choice">>, <<"tool_choice">>, required, opaque},
            {<<"tools">>, <<"tools">>, required, opaque},
            {<<"text">>, <<"text">>, null, text_config},
            {<<"usage">>, <<"usage">>, null, usage},
            {<<"error">>, <<"error">>, null, response_error},
            {<<"incomplete_details">>, <<"incomplete_details">>, null, incomplete},
            {<<"reasoning">>, <<"reasoning">>, null, reasoning}
        ] ++
        defaults([
            <<"access_programs">>,
            <<"instructions">>,
            <<"metadata">>,
            <<"temperature">>,
            <<"top_p">>,
            <<"background">>,
            <<"completed_at">>,
            <<"conversation">>,
            <<"image">>,
            <<"input_transformations">>,
            <<"max_output_tokens">>,
            <<"max_tool_calls">>,
            <<"moderation">>,
            <<"previous_response_id">>,
            <<"prompt">>,
            <<"prompt_cache_diagnostics">>,
            <<"prompt_cache_key">>,
            <<"prompt_cache_options">>,
            <<"prompt_cache_retention">>,
            <<"safety_identifier">>,
            <<"service_tier">>,
            <<"status">>,
            <<"tool_usage">>,
            <<"top_logprobs">>,
            <<"truncation">>,
            <<"user">>
        ]);
fields(message) ->
    required([<<"id">>, <<"role">>, <<"status">>, <<"type">>]) ++
        [
            {<<"content">>, <<"content">>, required, {list, content}},
            {<<"phase">>, <<"phase">>, null, raw}
        ];
fields(output_text) ->
    required([<<"text">>, <<"type">>]) ++
        [
            {<<"annotations">>, <<"annotations">>, required, opaque},
            {<<"logprobs">>, <<"logprobs">>, null, opaque}
        ];
fields(refusal) ->
    required([<<"refusal">>, <<"type">>]);
fields(text_config) ->
    [{<<"format">>, <<"format">>, null, format}, {<<"verbosity">>, <<"verbosity">>, null, raw}];
fields(json_schema) ->
    required([<<"name">>, <<"type">>]) ++
        [
            {<<"schema">>, <<"schema_">>, required, raw},
            {<<"description">>, <<"description">>, null, raw},
            {<<"strict">>, <<"strict">>, null, raw}
        ];
fields(format) ->
    required([<<"type">>]);
fields(usage) ->
    required([<<"input_tokens">>, <<"output_tokens">>, <<"total_tokens">>]) ++
        [
            {<<"input_tokens_details">>, <<"input_tokens_details">>, required, input_tokens},
            {<<"output_tokens_details">>, <<"output_tokens_details">>, required, output_tokens}
        ];
fields(input_tokens) ->
    required([<<"cached_tokens">>, <<"cache_write_tokens">>]) ++
        [{<<"cache_write_tokens_details">>, <<"cache_write_tokens_details">>, null, cache_write}];
fields(output_tokens) ->
    required([<<"reasoning_tokens">>]);
fields(cache_write) ->
    required([<<"ttl_12h_tokens">>, <<"ttl_30m_tokens">>]);
fields(response_error) ->
    required([<<"code">>, <<"message">>]) ++
        [
            {<<"param">>, <<"param">>, null, raw},
            {<<"type">>, <<"type">>, null, raw},
            {<<"misalignment">>, <<"misalignment">>, null, opaque}
        ];
fields(incomplete) ->
    [{<<"reason">>, <<"reason">>, null, raw}];
fields(reasoning) ->
    [
        {N, N, null, raw}
     || N <- [
            <<"context">>,
            <<"effort">>,
            <<"generate_summary">>,
            <<"mode">>,
            <<"summary">>
        ]
    ].

required(Names) ->
    [{N, N, required, raw} || N <- Names].

defaults(Names) ->
    Raw = [
        <<"metadata">>,
        <<"temperature">>,
        <<"top_p">>,
        <<"background">>,
        <<"completed_at">>,
        <<"max_output_tokens">>,
        <<"max_tool_calls">>,
        <<"previous_response_id">>,
        <<"prompt_cache_key">>,
        <<"prompt_cache_retention">>,
        <<"safety_identifier">>,
        <<"service_tier">>,
        <<"status">>,
        <<"top_logprobs">>,
        <<"truncation">>,
        <<"user">>
    ],
    [
        {N, N, null,
            case lists:member(N, Raw) of
                true -> raw;
                false -> opaque
            end}
     || N <- Names
    ].

header_id(Headers) ->
    case [V || {K, V} <- Headers, string:lowercase(K) =:= <<"x-request-id">>] of
        [] -> undefined;
        Values -> iolist_to_binary(lists:join(<<", ">>, Values))
    end.

protect(Fun) ->
    try
        Fun()
    catch
        throw:Kind when
            Kind =:= invalid_argument; Kind =:= invalid_response; Kind =:= unsupported_option
        ->
            error_value(Kind);
        error:{badmatch, false} ->
            error_value(invalid_argument);
        error:_ ->
            error_value(invalid_response)
    end.

error_value(Kind) ->
    Error = #{
        kind => Kind,
        message =>
            case Kind of
                unsupported_option -> <<"Unsupported response serialization capability">>;
                invalid_argument -> <<"Invalid response value or options">>;
                invalid_response -> <<"Invalid buffered response data">>
            end
    },
    {error, Error}.
