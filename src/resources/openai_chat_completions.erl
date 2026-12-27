%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_chat_completions).

-moduledoc "Chat Completions over the shared Client pipeline. No tool execution or implicit model validation.".

-export([
    create/2, create/3,
    parse/2, parse/3,
    retrieve/2, retrieve/3,
    update/3, update/4,
    delete/2, delete/3,
    stream/2, stream/3
]).
-export([prepare/3]).
-export([list/2, list/3]).

-export_type([create_params/0, options/0, result/0, parse_params/0, parse_options/0]).

%% A stored resource operation owns only finite params/method; request overrides
%% remain a separate later-precedence layer. No extra HTTP or server workaround.
-type stored_operation() :: #{params := map(), method := retrieve | update | delete}.

-doc "Request fields for the parse operation, separate from transport settings.".
-type parse_params() :: #{
    atom() | binary() =>
        openai_request:json_value()
        | omit
        | undefined
        | {typed, openai_parsing:descriptor()}
        | [map()]
}.
-doc "Response mode and per-request options for structured output parsing.".
-type parse_options() :: #{
    response_mode =>
        parsed_chat_completion | {raw, parsed_chat_completion} | {body, parsed_chat_completion},
    extra_headers => openai_request:headers() | null,
    extra_query => openai_request:query() | null,
    extra_body => map() | null,
    timeout => openai_timeout:request_timeout() | undefined,
    total_timeout_ms => non_neg_integer() | null | undefined,
    max_retries => non_neg_integer(),
    follow_redirects => boolean(),
    body_limits => openai_body:limits()
}.

-doc """
Buffered structured Chat parsing with explicit schema/application validator; no tool execution.
Equivalent to `parse(Client, Params, #{})`.
""".
-spec parse(openai:client(), parse_params()) -> openai_parsing:result().
parse(Client, Params) ->
    parse(Client, Params, #{}).

-doc "New parsed raw returns an eagerly buffered Body handle; parse lazily and always release it.".
-spec parse(openai:client(), parse_params(), parse_options()) -> openai_parsing:result().
parse(Client, Params, Options) ->
    openai_parsing:request(Client, chat, Params, Options).

-doc "Request fields for the create operation, separate from transport settings.".
-type create_params() :: #{atom() | binary() => openai_request:json_value() | omit | undefined}.
-doc """
Per-call settings for chat completions requests, separate from resource parameters. Supported
keys include `response_mode`, `body_limits`, `extra_headers`, `extra_query`.
""".
-type options() :: #{
    response_mode =>
        chat_completion
        | chat_completion_deleted
        | {raw, chat_completion | chat_completion_deleted}
        | {body, chat_completion | chat_completion_deleted},
    body_limits => openai_body:limits(),
    extra_headers => openai_request:headers() | null,
    extra_query => openai_request:query() | null,
    extra_body => map() | null,
    timeout => openai_timeout:request_timeout() | undefined,
    total_timeout_ms => non_neg_integer() | null | undefined,
    max_retries => non_neg_integer(),
    follow_redirects => boolean(),
    stream_limits => openai_sse:limits()
}.
-doc "Successful chat completions operation in the requested response mode or a public error.".
-type result() ::
    {ok,
        openai_response:response()
        | openai_body:body()
        | binary()
        | openai_stream:stream()
        | openai_request:json_value()}
    | {error, openai:error()}.

-doc """
Create a buffered ChatCompletion, or a raw chunk cursor when stream=true. Equivalent to
`create(Client, Params, #{})`.
""".
-spec create(openai:client(), create_params()) -> result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "Named parameters include messages/model, stream and response_format; extras override wire values.".
-spec create(openai:client(), create_params(), options()) -> result().
create(Client, Params, Options) ->
    case prepare(Params, Options, create) of
        {ok, Prepared} -> openai:post(Client, <<"/chat/completions">>, Prepared);
        Error -> Error
    end.

-doc """
List stored Chat Completions, fetching only the first cursor page.
after/limit/metadata/model/order are optional. Equivalent to `list(Client, Params, #{})`.
""".
-spec list(openai:client(), map()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "List with request extras/timing/retry overrides; {raw,page} defers first-page parse and preserves metadata.".
-spec list(openai:client(), map(), openai_page:resource_options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_page:resource_request(
        Client,
        #{
            path => <<"/chat/completions">>,
            item_mode => chat_completion,
            allowed_query_params => ['after', limit, metadata, model, order]
        },
        Params,
        Options
    ).

-doc """
Retrieve a stored ChatCompletion by its unescaped nonempty ID. Equivalent to `retrieve(Client,
ID, #{})`.
""".
-spec retrieve(openai:client(), binary()) -> result().
retrieve(Client, ID) ->
    retrieve(Client, ID, #{}).

-doc "Buffered retrieve; options support headers/query/body extras, raw mode and timing/retries.".
-spec retrieve(openai:client(), binary(), options()) -> result().
retrieve(Client, ID, Options) ->
    existing(Client, ID, #{params => #{}, method => retrieve}, Options).

-doc """
Replace stored completion metadata, including explicit null. Equivalent to `update(Client, ID,
Params, #{})`.
""".
-spec update(openai:client(), binary(), #{metadata := map() | null}) -> result().
update(Client, ID, Params) ->
    update(Client, ID, Params, #{}).

-doc "POST metadata update through the shared Client; no local object mutation.".
-spec update(openai:client(), binary(), #{metadata := map() | null}, options()) -> result().
update(Client, ID, Params, Options) ->
    existing(Client, ID, #{params => Params, method => update}, Options).

-doc """
Delete a stored completion; returns ChatCompletionDeleted, never a fabricated null. Equivalent
to `delete(Client, ID, #{})`.
""".
-spec delete(openai:client(), binary()) -> result().
delete(Client, ID) ->
    delete(Client, ID, #{}).

-doc "Raw delete preserves bytes/status/request_id and repeatable model parse.".
-spec delete(openai:client(), binary(), options()) -> result().
delete(Client, ID, Options) ->
    existing(Client, ID, #{params => #{}, method => delete}, Options).

-doc """
Open a high-level Chat event cursor. Close it in try/after. Equivalent to `stream(Client,
Params, #{})`.
""".
-spec stream(openai:client(), map()) -> {ok, openai_stream:stream()} | {error, openai:error()}.
stream(Client, Params) ->
    stream(Client, Params, #{}).

-doc "Typed response_format uses an explicit strict schema and application parse callback.".
-spec stream(openai:client(), map(), options()) ->
    {ok, openai_stream:stream()} | {error, openai:error()}.
stream(Client, Params, Options) ->
    openai_chat_completions_stream:open(Client, Params, Options).

%% Escape the stored completion ID before dispatching the requested operation.
-spec existing(openai:client(), binary(), stored_operation(), options()) -> result().
existing(Client, ID, #{params := Params, method := Method}, Options) when
    is_binary(ID), byte_size(ID) > 0
->
    case openai_request:escape_path_segment(ID) of
        {ok, Segment} ->
            case prepare(Params, Options, Method) of
                {ok, Prepared} ->
                    Verb =
                        case Method of
                            retrieve -> get;
                            update -> post;
                            delete -> delete
                        end,
                    apply(openai, Verb, [Client, <<"/chat/completions/", Segment/binary>>, Prepared]);
                Error ->
                    Error
            end;
        Error ->
            Error
    end;
existing(_, _, #{params := _, method := _}, _) ->
    failure(invalid_argument).

%% Check method-specific options and normalize completion parameters before dispatch.
-doc false.
-spec prepare(map(), options(), create | retrieve | update | delete) ->
    {ok, openai:verb_options()} | {error, openai:error()}.
prepare(Params, Options, Method) when is_map(Params), is_map(Options) ->
    try
        Allowed = [
            response_mode,
            extra_headers,
            extra_query,
            extra_body,
            timeout,
            total_timeout_ms,
            max_retries,
            follow_redirects,
            stream_limits,
            body_limits
        ],
        true = lists:all(
            fun(Key) ->
                lists:member(Key, Allowed)
            end,
            maps:keys(Options)
        ),
        Named = named(Params),
        case Method of
            create ->
                true = maps:is_key(<<"messages">>, Named) andalso maps:is_key(<<"model">>, Named);
            update ->
                true = maps:is_key(<<"metadata">>, Named) andalso map_size(Named) =:= 1;
            _ ->
                true = map_size(Named) =:= 0
        end,
        case maps:get(<<"response_format">>, Named, undefined) of
            {typed, _} -> throw(unsupported_option);
            _ -> ok
        end,
        Type =
            case Method of
                create -> create;
                _ -> update
            end,
        Body = typed(Named, Type),
        Extra = absent(maps:get(extra_body, Options, undefined), #{}),
        true = is_map(Extra),
        Combined = maps:fold(
            fun
                (Key, omit, Acc) when is_binary(Key) ->
                    maps:remove(Key, Acc);
                (Key, undefined, Acc) when is_binary(Key) ->
                    Acc;
                (Key, Value, Acc) when is_binary(Key) ->
                    Acc#{Key => Value};
                (_, _, _) ->
                    throw(invalid_argument)
            end,
            Body,
            Extra
        ),
        Model =
            case Method of
                delete -> chat_completion_deleted;
                _ -> chat_completion
            end,
        Mode = maps:get(response_mode, Options, Model),
        case Mode =:= Model orelse Mode =:= {raw, Model} orelse Mode =:= {body, Model} of
            true -> ok;
            false -> throw(unsupported_option)
        end,
        Streaming =
            case maps:get(<<"stream">>, Named, false) of
                true when Method =:= create -> true;
                Value when Value =:= false; Value =:= null; Value =:= omit; Value =:= undefined ->
                    false;
                _ ->
                    throw(invalid_argument)
            end,
        Base = (maps:with(
            [timeout, total_timeout_ms, max_retries, follow_redirects, stream_limits, body_limits],
            Options
        ))#{
            response_mode => Mode,
            security => #{bearer_auth => true},
            stream => Streaming,
            headers => absent(maps:get(extra_headers, Options, undefined), []),
            query => absent(maps:get(extra_query, Options, undefined), [])
        },
        HasBody =
            Method =:= create orelse Method =:= update orelse
                maps:get(extra_body, Options, undefined) =/= undefined andalso
                    maps:get(extra_body, Options, undefined) =/= null,
        {ok,
            case HasBody of
                true -> Base#{json => Combined};
                false -> Base
            end}
    catch
        throw:Kind when Kind =:= invalid_argument; Kind =:= unsupported_option -> failure(Kind);
        _:_ -> failure(invalid_argument)
    end;
prepare(_, _, _) ->
    failure(invalid_argument).

%% Resolve atom field names to wire keys and reject ambiguous input.
-spec named(#{atom() | binary() => term()}) -> map().
named(Params) ->
    maps:fold(
        fun(FieldKey, Value, Acc) ->
            Key =
                case FieldKey of
                    Atom when is_atom(Atom) -> atom_to_binary(Atom);
                    Bin when is_binary(Bin) -> Bin
                end,
            case maps:is_key(Key, request_fields(create)) of
                false -> throw(unsupported_option);
                true -> ok
            end,
            true = not maps:is_key(Key, Acc),
            Acc#{Key => Value}
        end,
        #{},
        Params
    ).

%% Use the fallback for null or undefined fields.
-spec absent(Value, [] | #{}) -> Value | [] | #{}.
absent(Value, Default) when Value =:= undefined; Value =:= null ->
    Default;
absent(Value, _) ->
    Value.

%% Apply the selected field shape recursively while leaving raw values untouched.
-spec typed(term(), create | update | raw | binary() | tuple()) -> term().
typed(Value, raw) ->
    Value;
typed(Value, {list, Type}) when is_list(Value) ->
    [typed(FieldValue, Type) || FieldValue <- Value];
typed(Value, {list, _}) ->
    Value;
typed(Value, {union, Types}) ->
    lists:foldl(
        fun(Type, FieldValue) ->
            typed(FieldValue, Type)
        end,
        Value,
        Types
    );
typed(Value, Type) when is_map(Value) ->
    Fields = request_fields(Type),
    maps:fold(
        fun
            (Key, FieldValue, Acc) when
                is_binary(Key), FieldValue =:= omit; is_binary(Key), FieldValue =:= undefined
            ->
                Acc;
            (Key, FieldValue, Acc) when is_binary(Key) ->
                Acc#{Key => typed(FieldValue, maps:get(Key, Fields, raw))};
            (_, _, _) ->
                throw(invalid_argument)
        end,
        #{},
        Value
    );
typed(Value, _) ->
    Value.

-type request_field() ::
    raw | binary() | {list, request_field()} | {union, nonempty_list(request_field())}.

%% Select nested request fields to encode while passing arbitrary JSON Schema and metadata through.
-spec request_fields(create | update | nonempty_binary()) ->
    #{nonempty_binary() => request_field()}.
request_fields(update) ->
    #{<<"metadata">> => raw};
request_fields(create) ->
    request_fields(
        <<"openai.types.chat.completion_create_params:CompletionCreateParamsNonStreaming">>
    );
request_fields(
    <<"openai.types.chat.chat_completion_allowed_tool_choice_param:ChatCompletionAllowedToolChoiceParam">>
) ->
    #{
        <<"allowed_tools">> =>
            <<"openai.types.chat.chat_completion_allowed_tools_param:ChatCompletionAllowedToolsParam">>,
        <<"type">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_allowed_tools_param:ChatCompletionAllowedToolsParam">>
) ->
    #{
        <<"mode">> => raw,
        <<"tools">> => {list, raw}
    };
request_fields(<<"openai.types.chat.chat_completion_assistant_message_param:Audio">>) ->
    #{<<"id">> => raw};
request_fields(
    <<"openai.types.chat.chat_completion_assistant_message_param:ChatCompletionAssistantMessageParam">>
) ->
    #{
        <<"role">> => raw,
        <<"audio">> => <<"openai.types.chat.chat_completion_assistant_message_param:Audio">>,
        <<"content">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.chat.chat_completion_content_part_text_param:ChatCompletionContentPartTextParam">>,
                        <<"openai.types.chat.chat_completion_content_part_refusal_param:ChatCompletionContentPartRefusalParam">>
                    ]}}
            ]},
        <<"function_call">> =>
            <<"openai.types.chat.chat_completion_assistant_message_param:FunctionCall">>,
        <<"name">> => raw,
        <<"refusal">> => raw,
        <<"tool_calls">> =>
            {list,
                {union, [
                    <<"openai.types.chat.chat_completion_message_function_tool_call_param:ChatCompletionMessageFunctionToolCallParam">>,
                    <<"openai.types.chat.chat_completion_message_custom_tool_call_param:ChatCompletionMessageCustomToolCallParam">>
                ]}}
    };
request_fields(<<"openai.types.chat.chat_completion_assistant_message_param:FunctionCall">>) ->
    #{
        <<"arguments">> => raw,
        <<"name">> => raw
    };
request_fields(<<"openai.types.chat.chat_completion_audio_param:ChatCompletionAudioParam">>) ->
    #{
        <<"format">> => raw,
        <<"voice">> => {union, [raw, <<"openai.types.chat.chat_completion_audio_param:VoiceID">>]}
    };
request_fields(<<"openai.types.chat.chat_completion_audio_param:VoiceID">>) ->
    #{<<"id">> => raw};
request_fields(
    <<"openai.types.chat.chat_completion_content_part_image_param:ChatCompletionContentPartImageParam">>
) ->
    #{
        <<"image_url">> =>
            <<"openai.types.chat.chat_completion_content_part_image_param:ImageURL">>,
        <<"type">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.chat.chat_completion_content_part_image_param:PromptCacheBreakpoint">>
    };
request_fields(<<"openai.types.chat.chat_completion_content_part_image_param:ImageURL">>) ->
    #{
        <<"url">> => raw,
        <<"detail">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_content_part_image_param:PromptCacheBreakpoint">>
) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_content_part_input_audio_param:ChatCompletionContentPartInputAudioParam">>
) ->
    #{
        <<"input_audio">> =>
            <<"openai.types.chat.chat_completion_content_part_input_audio_param:InputAudio">>,
        <<"type">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.chat.chat_completion_content_part_input_audio_param:PromptCacheBreakpoint">>
    };
request_fields(<<"openai.types.chat.chat_completion_content_part_input_audio_param:InputAudio">>) ->
    #{
        <<"data">> => raw,
        <<"format">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_content_part_input_audio_param:PromptCacheBreakpoint">>
) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
request_fields(<<"openai.types.chat.chat_completion_content_part_param:File">>) ->
    #{
        <<"file">> => <<"openai.types.chat.chat_completion_content_part_param:FileFile">>,
        <<"type">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.chat.chat_completion_content_part_param:FilePromptCacheBreakpoint">>
    };
request_fields(<<"openai.types.chat.chat_completion_content_part_param:FileFile">>) ->
    #{
        <<"file_data">> => raw,
        <<"file_id">> => raw,
        <<"filename">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_content_part_param:FilePromptCacheBreakpoint">>
) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_content_part_refusal_param:ChatCompletionContentPartRefusalParam">>
) ->
    #{
        <<"refusal">> => raw,
        <<"type">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_content_part_text_param:ChatCompletionContentPartTextParam">>
) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.chat.chat_completion_content_part_text_param:PromptCacheBreakpoint">>
    };
request_fields(
    <<"openai.types.chat.chat_completion_content_part_text_param:PromptCacheBreakpoint">>
) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_custom_tool_param:ChatCompletionCustomToolParam">>
) ->
    #{
        <<"custom">> => <<"openai.types.chat.chat_completion_custom_tool_param:Custom">>,
        <<"type">> => raw
    };
request_fields(<<"openai.types.chat.chat_completion_custom_tool_param:Custom">>) ->
    #{
        <<"name">> => raw,
        <<"description">> => raw,
        <<"format">> =>
            {union, [
                <<"openai.types.chat.chat_completion_custom_tool_param:CustomFormatText">>,
                <<"openai.types.chat.chat_completion_custom_tool_param:CustomFormatGrammar">>
            ]}
    };
request_fields(<<"openai.types.chat.chat_completion_custom_tool_param:CustomFormatGrammar">>) ->
    #{
        <<"grammar">> =>
            <<"openai.types.chat.chat_completion_custom_tool_param:CustomFormatGrammarGrammar">>,
        <<"type">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_custom_tool_param:CustomFormatGrammarGrammar">>
) ->
    #{
        <<"definition">> => raw,
        <<"syntax">> => raw
    };
request_fields(<<"openai.types.chat.chat_completion_custom_tool_param:CustomFormatText">>) ->
    #{<<"type">> => raw};
request_fields(
    <<"openai.types.chat.chat_completion_developer_message_param:ChatCompletionDeveloperMessageParam">>
) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    <<"openai.types.chat.chat_completion_content_part_text_param:ChatCompletionContentPartTextParam">>}
            ]},
        <<"role">> => raw,
        <<"name">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_function_call_option_param:ChatCompletionFunctionCallOptionParam">>
) ->
    #{<<"name">> => raw};
request_fields(
    <<"openai.types.chat.chat_completion_function_message_param:ChatCompletionFunctionMessageParam">>
) ->
    #{
        <<"content">> => raw,
        <<"name">> => raw,
        <<"role">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_function_tool_param:ChatCompletionFunctionToolParam">>
) ->
    #{
        <<"function">> => <<"openai.types.shared_params.function_definition:FunctionDefinition">>,
        <<"type">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_message_custom_tool_call_param:ChatCompletionMessageCustomToolCallParam">>
) ->
    #{
        <<"id">> => raw,
        <<"custom">> =>
            <<"openai.types.chat.chat_completion_message_custom_tool_call_param:Custom">>,
        <<"type">> => raw
    };
request_fields(<<"openai.types.chat.chat_completion_message_custom_tool_call_param:Custom">>) ->
    #{
        <<"input">> => raw,
        <<"name">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_message_function_tool_call_param:ChatCompletionMessageFunctionToolCallParam">>
) ->
    #{
        <<"id">> => raw,
        <<"function">> =>
            <<"openai.types.chat.chat_completion_message_function_tool_call_param:Function">>,
        <<"type">> => raw
    };
request_fields(<<"openai.types.chat.chat_completion_message_function_tool_call_param:Function">>) ->
    #{
        <<"arguments">> => raw,
        <<"name">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_named_tool_choice_custom_param:ChatCompletionNamedToolChoiceCustomParam">>
) ->
    #{
        <<"custom">> =>
            <<"openai.types.chat.chat_completion_named_tool_choice_custom_param:Custom">>,
        <<"type">> => raw
    };
request_fields(<<"openai.types.chat.chat_completion_named_tool_choice_custom_param:Custom">>) ->
    #{<<"name">> => raw};
request_fields(
    <<"openai.types.chat.chat_completion_named_tool_choice_param:ChatCompletionNamedToolChoiceParam">>
) ->
    #{
        <<"function">> => <<"openai.types.chat.chat_completion_named_tool_choice_param:Function">>,
        <<"type">> => raw
    };
request_fields(<<"openai.types.chat.chat_completion_named_tool_choice_param:Function">>) ->
    #{<<"name">> => raw};
request_fields(
    <<"openai.types.chat.chat_completion_prediction_content_param:ChatCompletionPredictionContentParam">>
) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    <<"openai.types.chat.chat_completion_content_part_text_param:ChatCompletionContentPartTextParam">>}
            ]},
        <<"type">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_stream_options_param:ChatCompletionStreamOptionsParam">>
) ->
    #{
        <<"include_obfuscation">> => raw,
        <<"include_usage">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_system_message_param:ChatCompletionSystemMessageParam">>
) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    <<"openai.types.chat.chat_completion_content_part_text_param:ChatCompletionContentPartTextParam">>}
            ]},
        <<"role">> => raw,
        <<"name">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_tool_message_param:ChatCompletionToolMessageParam">>
) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    <<"openai.types.chat.chat_completion_content_part_text_param:ChatCompletionContentPartTextParam">>}
            ]},
        <<"role">> => raw,
        <<"tool_call_id">> => raw
    };
request_fields(
    <<"openai.types.chat.chat_completion_user_message_param:ChatCompletionUserMessageParam">>
) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.chat.chat_completion_content_part_text_param:ChatCompletionContentPartTextParam">>,
                        <<"openai.types.chat.chat_completion_content_part_image_param:ChatCompletionContentPartImageParam">>,
                        <<"openai.types.chat.chat_completion_content_part_input_audio_param:ChatCompletionContentPartInputAudioParam">>,
                        <<"openai.types.chat.chat_completion_content_part_param:File">>
                    ]}}
            ]},
        <<"role">> => raw,
        <<"name">> => raw
    };
request_fields(<<"openai.types.chat.completion_create_params:CompletionCreateParamsNonStreaming">>) ->
    #{
        <<"messages">> =>
            {list,
                {union, [
                    <<"openai.types.chat.chat_completion_developer_message_param:ChatCompletionDeveloperMessageParam">>,
                    <<"openai.types.chat.chat_completion_system_message_param:ChatCompletionSystemMessageParam">>,
                    <<"openai.types.chat.chat_completion_user_message_param:ChatCompletionUserMessageParam">>,
                    <<"openai.types.chat.chat_completion_assistant_message_param:ChatCompletionAssistantMessageParam">>,
                    <<"openai.types.chat.chat_completion_tool_message_param:ChatCompletionToolMessageParam">>,
                    <<"openai.types.chat.chat_completion_function_message_param:ChatCompletionFunctionMessageParam">>
                ]}},
        <<"model">> => raw,
        <<"audio">> => <<"openai.types.chat.chat_completion_audio_param:ChatCompletionAudioParam">>,
        <<"frequency_penalty">> => raw,
        <<"function_call">> =>
            {union, [
                raw,
                <<"openai.types.chat.chat_completion_function_call_option_param:ChatCompletionFunctionCallOptionParam">>
            ]},
        <<"functions">> => {list, <<"openai.types.chat.completion_create_params:Function">>},
        <<"logit_bias">> => raw,
        <<"logprobs">> => raw,
        <<"max_completion_tokens">> => raw,
        <<"max_tokens">> => raw,
        <<"metadata">> => raw,
        <<"modalities">> => {list, raw},
        <<"moderation">> => <<"openai.types.chat.completion_create_params:Moderation">>,
        <<"n">> => raw,
        <<"parallel_tool_calls">> => raw,
        <<"prediction">> =>
            <<"openai.types.chat.chat_completion_prediction_content_param:ChatCompletionPredictionContentParam">>,
        <<"presence_penalty">> => raw,
        <<"prompt_cache_key">> => raw,
        <<"prompt_cache_options">> =>
            <<"openai.types.chat.completion_create_params:PromptCacheOptions">>,
        <<"prompt_cache_retention">> => raw,
        <<"reasoning_effort">> => raw,
        <<"response_format">> =>
            {union, [
                <<"openai.types.shared_params.response_format_text:ResponseFormatText">>,
                <<"openai.types.shared_params.response_format_json_schema:ResponseFormatJSONSchema">>,
                <<"openai.types.shared_params.response_format_json_object:ResponseFormatJSONObject">>
            ]},
        <<"safety_identifier">> => raw,
        <<"seed">> => raw,
        <<"service_tier">> => raw,
        <<"stop">> => {union, [raw, {list, raw}]},
        <<"store">> => raw,
        <<"stream_options">> =>
            <<"openai.types.chat.chat_completion_stream_options_param:ChatCompletionStreamOptionsParam">>,
        <<"temperature">> => raw,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.chat.chat_completion_allowed_tool_choice_param:ChatCompletionAllowedToolChoiceParam">>,
                <<"openai.types.chat.chat_completion_named_tool_choice_param:ChatCompletionNamedToolChoiceParam">>,
                <<"openai.types.chat.chat_completion_named_tool_choice_custom_param:ChatCompletionNamedToolChoiceCustomParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.chat.chat_completion_function_tool_param:ChatCompletionFunctionToolParam">>,
                    <<"openai.types.chat.chat_completion_custom_tool_param:ChatCompletionCustomToolParam">>
                ]}},
        <<"top_logprobs">> => raw,
        <<"top_p">> => raw,
        <<"user">> => raw,
        <<"verbosity">> => raw,
        <<"web_search_options">> =>
            <<"openai.types.chat.completion_create_params:WebSearchOptions">>,
        <<"stream">> => raw
    };
request_fields(<<"openai.types.chat.completion_create_params:Function">>) ->
    #{
        <<"name">> => raw,
        <<"description">> => raw,
        <<"parameters">> => raw
    };
request_fields(<<"openai.types.chat.completion_create_params:Moderation">>) ->
    #{
        <<"model">> => raw,
        <<"policy">> => <<"openai.types.chat.completion_create_params:ModerationPolicy">>
    };
request_fields(<<"openai.types.chat.completion_create_params:ModerationPolicy">>) ->
    #{
        <<"input">> => <<"openai.types.chat.completion_create_params:ModerationPolicyInput">>,
        <<"output">> => <<"openai.types.chat.completion_create_params:ModerationPolicyOutput">>
    };
request_fields(<<"openai.types.chat.completion_create_params:ModerationPolicyInput">>) ->
    #{<<"mode">> => raw};
request_fields(<<"openai.types.chat.completion_create_params:ModerationPolicyOutput">>) ->
    #{<<"mode">> => raw};
request_fields(<<"openai.types.chat.completion_create_params:PromptCacheOptions">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
request_fields(<<"openai.types.chat.completion_create_params:WebSearchOptions">>) ->
    #{
        <<"search_context_size">> => raw,
        <<"user_location">> =>
            <<"openai.types.chat.completion_create_params:WebSearchOptionsUserLocation">>
    };
request_fields(<<"openai.types.chat.completion_create_params:WebSearchOptionsUserLocation">>) ->
    #{
        <<"approximate">> =>
            <<"openai.types.chat.completion_create_params:WebSearchOptionsUserLocationApproximate">>,
        <<"type">> => raw
    };
request_fields(
    <<"openai.types.chat.completion_create_params:WebSearchOptionsUserLocationApproximate">>
) ->
    #{
        <<"city">> => raw,
        <<"country">> => raw,
        <<"region">> => raw,
        <<"timezone">> => raw
    };
request_fields(<<"openai.types.shared_params.function_definition:FunctionDefinition">>) ->
    #{
        <<"name">> => raw,
        <<"description">> => raw,
        <<"parameters">> => raw,
        <<"strict">> => raw
    };
request_fields(
    <<"openai.types.shared_params.response_format_json_object:ResponseFormatJSONObject">>
) ->
    #{<<"type">> => raw};
request_fields(<<"openai.types.shared_params.response_format_json_schema:JSONSchema">>) ->
    #{
        <<"name">> => raw,
        <<"description">> => raw,
        <<"schema">> => raw,
        <<"strict">> => raw
    };
request_fields(
    <<"openai.types.shared_params.response_format_json_schema:ResponseFormatJSONSchema">>
) ->
    #{
        <<"json_schema">> =>
            <<"openai.types.shared_params.response_format_json_schema:JSONSchema">>,
        <<"type">> => raw
    };
request_fields(<<"openai.types.shared_params.response_format_text:ResponseFormatText">>) ->
    #{<<"type">> => raw}.

%% Classify unsupported options separately from malformed completion arguments.
-spec failure(invalid_argument | unsupported_option) ->
    {error, #{kind := invalid_argument | unsupported_option, message := <<_:248>>}}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Invalid Chat completion request">>}}.
