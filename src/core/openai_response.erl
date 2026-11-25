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
    construct/2,
    from_stream/2,
    from_chat_stream/2,
    close_stream_cursor/1,
    to_map/1, to_map/2,
    to_json/1, to_json/2,
    metadata/1,
    request_id/1,
    body/1,
    parse/1,
    output_text/1
]).

-export_type([response/0, mode/0, options/0, json_options/0, metadata/0]).

-type chat_mode() ::
    chat_completion | chat_completion_deleted | chat_chunk | chat_event | parsed_chat_completion.
-type mode() ::
    chat_mode()
    | responses
    | compaction
    | input_token_count
    | json
    | text
    | binary
    | none
    | stream_event
    | {raw,
        responses
        | compaction
        | input_token_count
        | chat_completion
        | chat_completion_deleted
        | json
        | text
        | binary
        | none}.
-type options() :: #{
    mode => python | json,
    use_api_names => boolean(),
    exclude_unset => boolean(),
    exclude_defaults => boolean(),
    exclude_none => boolean()
}.
-type json_options() :: #{
    use_api_names => boolean(),
    exclude_unset => boolean(),
    exclude_defaults => boolean(),
    exclude_none => boolean(),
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
    stream_model => true
}.
-type descriptor() ::
    chat_parsed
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
    | output
    | content.
-type result() ::
    {ok, response() | openai_stream:stream() | openai_request:json_value()}
    | {error, openai:error()}.

-doc "Construct an immutable ordinary Response value locally, without HTTP or metadata.".
-spec construct(map(), responses | stream_event | chat_mode()) ->
    {ok, response()} | {error, openai:error()}.
construct(Data, Mode) when is_map(Data) ->
    protect(fun() ->
        true = lists:member(Mode, [
            responses,
            stream_event,
            chat_completion,
            chat_completion_deleted,
            chat_chunk,
            chat_event,
            parsed_chat_completion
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
    Result = protect(fun() ->
        case raw_mode(Mode, maps:get(raw_response, Http, undefined)) of
            {raw, _} -> {ok, (value(<<>>, Mode, null, Meta))#{stream_cursor => Stream}};
            _ -> {ok, Stream}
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

adapt(Bytes, {raw, _} = Mode, Meta) ->
    {ok, value(Bytes, Mode, null, Meta)};
adapt(_, none, _) ->
    {ok, null};
adapt(Bytes, json, Meta) ->
    case json_content(Meta) of
        true -> {ok, json:decode(Bytes)};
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
    try json:decode(Bytes) of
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
    Mode =:= parsed_chat_completion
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
    Mode =:= parsed_chat_completion
->
    protect(fun() ->
        Map = model(Data, Mode, chat_options(Options, true)),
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
-spec parse(response()) -> result().
parse(#{'$openai_response' := true, stream_cursor := Stream}) ->
    {ok, Stream};
parse(#{'$openai_response' := true, bytes := Bytes, mode := {raw, Mode}, metadata := Meta}) ->
    protect(fun() ->
        parse_buffer(Bytes, Mode, Meta)
    end);
parse(_) ->
    error_value(invalid_argument).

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
    Mode = maps:get(mode, Map, python),
    case (Json andalso maps:is_key(mode, Map)) orelse not lists:member(Mode, [python, json]) of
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
        exclude_none => false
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

model(Data, Type, Opts) when is_map(Data) ->
    Fields =
        case Type of
            stream_event -> event_fields(maps:get(<<"type">>, Data, <<>>));
            chat_event -> chat_event_fields(maps:get(<<"type">>, Data, <<>>));
            _ -> fields(Type)
        end,
    Names = lists:flatmap(
        fun({Wire, Name, _, _}) ->
            case maps:is_key(Wire, Data) of
                true -> [Wire];
                false -> [Wire, Name]
            end
        end,
        Fields
    ),
    Extras = maps:filter(
        fun(K, V) ->
            not lists:member(K, Names) andalso not exclude_null(V, Opts)
        end,
        Data
    ),
    Known = lists:foldl(
        fun(Field, Acc) ->
            field(Field, Data, Opts, Acc)
        end,
        #{},
        Fields
    ),
    %% Model extras win collisions after aliases are selected for serialization.
    maps:merge(Known, Extras);
model(Data, _, _) ->
    Data.

field({Wire, Name, Default, Child}, Data, Opts, Acc) ->
    Found = maps:find(Wire, Data),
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
                    Acc#{Key => child(V, Child, Opts)}
            end
    end.

exclude_null(V, Opts) ->
    V =:= null andalso maps:get(exclude_none, Opts).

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
child(#{<<"type">> := Tag} = V, {chat_union, Types}, Opts) ->
    case lists:keyfind(Tag, 1, Types) of
        {_, Type} -> model(V, Type, Opts);
        false -> V
    end;
child(V, {chat_union, [{_, Type} | _]}, Opts) when is_map(V) ->
    model(V, Type, Opts);
child(V, {chat_union, _}, _) ->
    V;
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
