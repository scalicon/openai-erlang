%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses).

-moduledoc """
Buffered Responses create/retrieve/delete/cancel/compact over the public Client request pipeline.
All named parameters from the pinned create signature are accepted as JSON-native
values. Known text-input/config TypedDict positions support omission; other
input/tool/output unions pass through as JSON without model-specific coercion.
Responses SSE uses the same Client driver; the high-level stream supports an
explicit schema/application-validator mapping. No tool execution or file conversion.
""".

-export([connect/2]).
-export([
    create/2, create/3,
    parse/2, parse/3,
    stream/2, stream/3,
    retrieve/2, retrieve/3, retrieve/4,
    delete/2, delete/3,
    cancel/2, cancel/3,
    compact/2, compact/3
]).

%% Internal preparation shared with the input_tokens resource, not a transport API.
-export([prepare_body/3]).

-export_type([
    create_params/0,
    create_options/0,
    compact_params/0,
    compact_options/0,
    model_options/1,
    retrieve_params/0,
    delete_options/0,
    result/0,
    delete_result/0,
    parse_params/0,
    parse_options/0
]).

-doc "Request fields for the parse operation, separate from transport settings.".
-type parse_params() :: #{
    atom() | binary() =>
        openai_request:json_value()
        | omit
        | undefined
        | openai_parsing:descriptor()
        | openai_parsing:validator()
        | [map()]
}.
-doc "Response mode and per-request options for structured output parsing.".
-type parse_options() :: #{
    response_mode => parsed_responses | {raw, parsed_responses},
    extra_headers => openai_request:headers() | null | undefined,
    extra_query => openai_request:query() | null | undefined,
    extra_body => map() | null | undefined,
    timeout => openai:request_timeout() | undefined,
    total_timeout_ms => openai:duration_ms() | undefined,
    max_retries => non_neg_integer() | undefined,
    follow_redirects => boolean(),
    body_limits => openai_body:limits()
}.

-doc """
Buffered structured parsing: text_format supplies schema/validator; output_parser overrides
only local parsing. Equivalent to `parse(Client, Params, #{})`.
""".
-spec parse(openai:client(), parse_params()) -> openai_parsing:result().
parse(Client, Params) ->
    parse(Client, Params, #{}).

-doc "Derived values use openai_response:parsed/1. New parsed raw returns Body; no lazy `openai_responses:parse/2,3` wrapper.".
-spec parse(openai:client(), parse_params(), parse_options()) -> openai_parsing:result().
parse(Client, Params, Options) ->
    openai_parsing:request(Client, responses, Params, Options).

-type optional(T) :: T | omit | undefined.
-type json_object() :: #{binary() => openai_request:json_value()}.
-type typed_object() :: #{binary() => openai_request:json_value() | omit | undefined}.
-type input_item() :: #{
    binary() => openai_request:json_value() | omit | undefined | [typed_object()]
}.
-type text_config() :: #{
    binary() => openai_request:json_value() | omit | undefined | typed_object()
}.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `access_programs`, `background`, `background_options`, `storage_routing`.
""".
-type create_params() :: #{
    access_programs => optional(typed_object()),
    background => optional(boolean() | null),
    background_options => optional(typed_object()),
    storage_routing => optional(typed_object() | null),
    context_management => optional([json_object()] | null),
    conversation => optional(binary() | json_object() | null),
    image => optional(json_object()),
    include => optional([binary()] | null),
    input => optional(binary() | [input_item()]),
    instructions => optional(binary() | null),
    max_output_tokens => optional(integer() | null),
    max_tool_calls => optional(integer() | null),
    metadata => optional(json_object() | null),
    model => optional(binary()),
    moderation => optional(json_object() | null),
    parallel_tool_calls => optional(boolean() | null),
    previous_response_id => optional(binary() | null),
    prompt => optional(typed_object() | null),
    prompt_cache_key => optional(binary()),
    prompt_cache_options => optional(typed_object()),
    prompt_cache_retention => optional(binary() | null),
    reasoning => optional(typed_object() | null),
    safety_identifier => optional(binary()),
    service_tier => optional(binary() | null),
    store => optional(boolean() | null),
    stream => optional(boolean() | null),
    stream_options => optional(typed_object() | null),
    temperature => optional(number() | null),
    text => optional(text_config()),
    tool_choice => optional(binary() | json_object()),
    tools => optional([json_object()]),
    top_logprobs => optional(integer() | null),
    top_p => optional(number() | null),
    truncation => optional(binary() | null),
    user => optional(binary())
}.
-doc "Per-call settings for the create operation.".
-type create_options() :: model_options(responses).
-doc "Per-call settings for the compact operation.".
-type compact_options() :: model_options(compaction).
-doc "Per-call settings for the model operation.".
-type model_options(Mode) :: #{
    stream_limits => openai_sse:limits(),
    response_mode => Mode | {raw, Mode} | {body, Mode},
    body_limits => openai_body:limits(),
    extra_headers => openai_request:headers() | null | undefined,
    extra_query => openai_request:query() | null | undefined,
    extra_body => typed_object() | null | undefined,
    timeout => openai:request_timeout() | undefined,
    total_timeout_ms => openai:duration_ms() | undefined,
    max_retries => non_neg_integer() | undefined,
    follow_redirects => boolean()
}.
-doc "Successful responses operation in the requested response mode or a public error.".
-type result() ::
    {ok,
        openai_body:body()
        | openai_response:response()
        | openai_stream:stream()
        | openai_request:json_value()}
    | {error, openai:error()}.
-doc """
Request fields for the retrieve operation, separate from transport settings. Supported keys
include `include`, `include_obfuscation`, `starting_after`, `stream`.
""".
-type retrieve_params() :: #{
    include => optional([binary()] | null),
    include_obfuscation => optional(boolean() | null),
    starting_after => optional(integer() | null),
    stream => optional(boolean() | null)
}.
-doc """
Request fields for the compact operation, separate from transport settings. Required keys
include `model`.
""".
-type compact_params() :: #{
    reasoning => optional(typed_object() | null),
    safety_identifier => optional(binary() | null),
    tools => optional([typed_object()]),
    model := binary() | null,
    image => optional(typed_object()),
    input => optional(binary() | [input_item()] | null),
    instructions => optional(binary() | null),
    previous_response_id => optional(binary() | null),
    prompt_cache_key => optional(binary() | null),
    prompt_cache_options => optional(typed_object() | null),
    prompt_cache_retention => optional(binary() | null),
    service_tier => optional(binary() | null)
}.
-doc """
Per-call settings for the delete operation. Supported keys include `response_mode`,
`body_limits`, `extra_headers`, `extra_query`.
""".
-type delete_options() :: #{
    response_mode => none | {raw, none} | {body, none},
    body_limits => openai_body:limits(),
    extra_headers => openai_request:headers() | null | undefined,
    extra_query => openai_request:query() | null | undefined,
    extra_body => typed_object() | null | undefined,
    timeout => openai:request_timeout() | undefined,
    total_timeout_ms => openai:duration_ms() | undefined,
    max_retries => non_neg_integer() | undefined,
    follow_redirects => boolean()
}.
-doc "Outcome of deleting a stored response using the requested response mode.".
-type delete_result() ::
    {ok, null | openai_response:response() | openai_body:body()} | {error, openai:error()}.

-doc """
Creates a buffered Response, equivalent to create(Client, Params, #{}).
Params has known atom keys, for example #{model => <<"model-id">>, input => <<"Hi">>}.
Neither model nor input is locally required; server defaults are not inserted.
""".
-spec create(openai:client(), create_params()) -> result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
POST /responses using existing Client authentication, retry, timeout and lifecycle.
response_mode defaults to responses; {raw, responses} returns a buffered value:
metadata/body are available immediately, parse/1 is repeatable and makes no HTTP
request. Non-2xx results are errors in either mode. Values survive Client close.

extra_body shallowly overrides named fields, retaining null and removing top-level
omit; extra_headers/query use the existing Client precedence rules. undefined is
the Erlang absent-argument adaptation. Sentinels are not pruned from arbitrary
JSON dictionaries/arrays. stream=true returns the same pull cursor in raw parse.
Unsupported options and invalid representations fail safely before networking.
""".
-spec create(openai:client(), create_params(), create_options()) -> result().
create(Client, Params, Options) ->
    case prepare(Params, Options) of
        {ok, RequestOptions} ->
            openai:post(Client, <<"/responses">>, RequestOptions);
        {error, _} = Error ->
            Error
    end.

-doc """
High-level Responses stream; typed text_format schema and validator are application supplied.
Equivalent to `stream(Client, Params, #{})`.
""".
-spec stream(openai:client(), map()) -> {ok, openai_stream:stream()} | {error, openai:error()}.
stream(Client, Params) ->
    stream(Client, Params, #{}).

-doc "Create a new stream or retrieve response_id. starting_after on this helper filters locally after accumulation.".
-spec stream(openai:client(), map(), map()) ->
    {ok, openai_stream:stream()} | {error, openai:error()}.
stream(Client, Params, Options) ->
    openai_responses_stream:open(Client, Params, Options).

-doc """
Retrieve a buffered stored Response; shorthand for retrieve(Client, ID, #{}, #{}). Equivalent
to `retrieve(Client, ID, #{}, #{})`.
""".
-spec retrieve(openai:client(), binary()) -> result().
retrieve(Client, ID) ->
    retrieve(Client, ID, #{}, #{}).

-doc """
Retrieve with named query Params and inherited request options. Equivalent to `retrieve(Client,
ID, Params, #{})`.
""".
-spec retrieve(openai:client(), binary(), retrieve_params()) -> result().
retrieve(Client, ID, Params) ->
    retrieve(Client, ID, Params, #{}).

-doc """
GET a stored Response by a nonempty raw UTF-8 ID, escaped once as a path segment.
Params: include, include_obfuscation, starting_after and buffered stream=false/null.
Named query is overridden by extra_query before the existing Client merge/encoding.
Query null removes an inherited value; undefined inherits. Extra JSON body is
validated but not sent on GET, as in the pinned Python transport. responses and
{raw,responses} share the same metadata/error/parse contract as create.
stream=true returns a pull cursor; lazy-body wrappers remain unsupported.
""".
-spec retrieve(openai:client(), binary(), retrieve_params(), create_options()) -> result().
retrieve(Client, ID, Params, Options) ->
    case prepare_existing(ID, Params, Options, retrieve) of
        {ok, {Path, RequestOptions}} ->
            openai:get(Client, Path, RequestOptions);
        {error, _} = Error ->
            Error
    end.

-doc """
Delete a stored Response; successful Python NoneType maps to {ok,null}. Equivalent to
`delete(Client, ID, #{})`.
""".
-spec delete(openai:client(), binary()) -> delete_result().
delete(Client, ID) ->
    delete(Client, ID, #{}).

-doc """
DELETE the raw Response ID. none (default) ignores a successful HTTP body and
returns {ok,null}, following Python cast_to=NoneType rather than server ack shape.
{raw,none} preserves original bytes/metadata; repeated parse returns {ok,null}
without HTTP. Errors are classified before casting. Client close does not
invalidate buffered values. Generated Accept=*/* precedes explicit extra_headers
using case-sensitive dictionary positions before the final wire merge.
""".
-spec delete(openai:client(), binary(), delete_options()) -> delete_result().
delete(Client, ID, Options) ->
    case prepare_existing(ID, #{}, Options, delete) of
        {ok, {Path, RequestOptions}} ->
            openai:delete(Client, Path, RequestOptions);
        {error, _} = Error ->
            Error
    end.

-doc """
Cancel a server-side background Response; shorthand for cancel(Client, ID, #{}). Equivalent to
`cancel(Client, ID, #{})`.
""".
-spec cancel(openai:client(), binary()) -> result().
cancel(Client, ID) ->
    cancel(Client, ID, #{}).

-doc """
POST /responses/{escaped ID}/cancel, returning Response or {raw,responses}.
This is a server resource operation, not cancellation of the local HTTP request.
Eligibility and races with completion are server outcomes, not inferred from ID.
extra_body supplies the optional JSON body without inventing an empty object.
Errors, timeouts, retries and buffered metadata use the existing Client pipeline.
""".
-spec cancel(openai:client(), binary(), create_options()) -> result().
cancel(Client, ID, Options) ->
    case prepare_existing(ID, #{}, Options, cancel) of
        {ok, {Path, RequestOptions}} ->
            openai:post(Client, <<Path/binary, "/cancel">>, RequestOptions);
        {error, _} = Error ->
            Error
    end.

-doc """
Compact a context using required model (binary or null) and optional named fields. Equivalent
to `compact(Client, Params, #{})`.
""".
-spec compact(openai:client(), compact_params()) -> result().
compact(Client, Params) ->
    compact(Client, Params, #{}).

-doc """
POST /responses/compact; default mode compaction or {raw,compaction}.
CompactedResponse is distinct from ordinary Response: output_text is unsupported.
model must be supplied, including explicit null; no input/default model is added.
Extra body overrides shallowly. Known typed input/config positions support omission;
other unions remain JSON-native, without model-specific coercion. No store/output-cap
option, automatic follow-up generation, streaming or lazy-body wrapper is added.
""".
-spec compact(openai:client(), compact_params(), compact_options()) -> result().
compact(Client, Params, Options) ->
    case prepare_body(Params, Options, compaction) of
        {ok, RequestOptions} ->
            openai:post(Client, <<"/responses/compact">>, RequestOptions);
        {error, _} = Error ->
            Error
    end.

%% Validate the response ID and separate query fields from transport options.
-spec prepare_existing(
    binary(), retrieve_params(), create_options() | delete_options(), retrieve | delete | cancel
) ->
    {ok, {binary(), openai:verb_options()}} | {error, openai:error()}.
prepare_existing(ID, Params, Options, Method) when
    is_binary(ID),
    byte_size(ID) > 0,
    is_map(Params),
    is_map(Options)
->
    try
        {ok, Segment} = openai_request:escape_path_segment(ID),
        Named = maps:fold(fun query_parameter/3, #{}, Params),
        %% Reuse the same bounded option/body representation; select only the
        %% endpoint cast here, not a second HTTP or response adapter.
        {Allowed, Default} =
            case Method of
                retrieve -> {[responses, {raw, responses}, {body, responses}], responses};
                cancel -> {[responses, {raw, responses}, {body, responses}], responses};
                delete -> {[none, {raw, none}, {body, none}], none}
            end,
        Mode = maps:get(response_mode, Options, Default),
        case lists:member(Mode, Allowed) of
            true -> ok;
            false -> throw(unsupported_option)
        end,
        {ok, Prepared} = prepare(#{}, (maps:remove(extra_body, Options))#{
            response_mode => responses
        }),
        Extra = absent(maps:get(extra_query, Options, undefined), #{}),
        {ok, Query} = openai_request:merge_query(Named, Extra),
        QueryPairs =
            case is_map(Query) of
                true -> maps:to_list(Query);
                false -> Query
            end,
        case Method of
            _ when Method =:= delete; Method =:= cancel ->
                ok;
            retrieve ->
                lists:foreach(
                    fun
                        ({<<"stream">>, true}) ->
                            ok;
                        ({<<"stream">>, Value}) when
                            Value =:= false; Value =:= null; Value =:= omit; Value =:= undefined
                        ->
                            ok;
                        ({<<"stream">>, _}) ->
                            throw(invalid_argument);
                        (_) ->
                            ok
                    end,
                    QueryPairs
                )
        end,
        Headers =
            case Method of
                _ when Method =:= retrieve; Method =:= cancel ->
                    maps:get(headers, Prepared);
                delete ->
                    openai_headers:merge_defaults(
                        [{<<"Accept">>, <<"*/*">>}], maps:get(headers, Prepared)
                    )
            end,
        %% No synthetic {} DELETE body when Python has no extra_body argument.
        BodyOptions =
            case absent(maps:get(extra_body, Options, undefined), undefined) of
                undefined -> maps:remove(json, Prepared);
                Body when is_map(Body) -> Prepared#{json => Body};
                _ -> throw(invalid_argument)
            end,
        %% Python selects the return mode from the named argument, independently
        %% of a later extra_query override of the wire parameter.
        Streaming = Method =:= retrieve andalso maps:get(stream, Params, false) =:= true,
        {ok,
            {<<"/responses/", Segment/binary>>, BodyOptions#{
                stream => Streaming,
                response_mode => Mode,
                security => #{bearer_auth => true},
                query => Query,
                headers => Headers
            }}}
    catch
        throw:Kind when Kind =:= invalid_argument; Kind =:= unsupported_option -> failure(Kind);
        error:{badmatch, {error, _} = Error} -> Error
    end;
prepare_existing(_, _, _, _) ->
    failure(invalid_argument).

%% Restrict named retrieval filters and encode supplied query values.
-spec query_parameter(atom(), term(), map()) -> map().
query_parameter(Key, Value, Acc) when is_atom(Key) ->
    check_keys(#{Key => Value}, [include, include_obfuscation, starting_after, stream]),
    case {Key, Value} of
        {_, omit} -> Acc;
        {_, undefined} -> Acc;
        {stream, true} -> Acc#{<<"stream">> => true};
        _ -> Acc#{atom_to_binary(Key) => Value}
    end;
query_parameter(_, _, _) ->
    throw(invalid_argument).

%% Build a Responses request using the standard creation fields.
-spec prepare(create_params(), create_options()) ->
    {ok, openai:verb_options()} | {error, openai:error()}.
prepare(Params, Options) ->
    prepare_body(Params, Options, responses).

-doc "Internal named-body preparation shared only by the buffered Responses resources.".
-spec prepare_body(
    map(),
    model_options(responses | compaction | input_token_count),
    responses | compaction | input_token_count
) ->
    {ok, openai:verb_options()} | {error, openai:error()}.
prepare_body(Params, Options, Model) when is_map(Params), is_map(Options) ->
    try
        check_keys(Options, [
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
        ]),
        Mode = maps:get(response_mode, Options, Model),
        case Mode =:= Model orelse Mode =:= {raw, Model} orelse Mode =:= {body, Model} of
            true -> ok;
            false -> throw(unsupported_option)
        end,
        case Model of
            compaction ->
                case maps:find(model, Params) of
                    {ok, Value} when is_binary(Value); Value =:= null -> ok;
                    _ -> throw(invalid_argument)
                end;
            _ ->
                ok
        end,
        Allowed = body_names(Model),
        Body = maps:fold(
            fun(Key, Value, Acc) ->
                case is_atom(Key) andalso lists:member(Key, Allowed) of
                    true when
                        Model =:= compaction, Key =:= image, Value =/= omit, Value =/= undefined
                    ->
                        Acc#{<<"image">> => typed(Value, #{})};
                    true ->
                        parameter(Key, Value, Acc);
                    false when is_atom(Key) -> throw(unsupported_option);
                    false ->
                        throw(invalid_argument)
                end
            end,
            #{},
            Params
        ),
        Extra = absent(maps:get(extra_body, Options, undefined), #{}),
        true = is_map(Extra),
        Combined = maps:fold(fun extra/3, Body, Extra),
        case {Model, maps:get(<<"stream">>, Combined, false)} of
            {responses, false} -> ok;
            {responses, null} -> ok;
            {responses, true} -> ok;
            {responses, _} -> throw(invalid_argument);
            _ -> ok
        end,
        Base = maps:with(
            [timeout, total_timeout_ms, max_retries, follow_redirects, stream_limits, body_limits],
            Options
        ),
        {ok, Base#{
            stream => Model =:= responses andalso maps:get(stream, Params, false) =:= true,
            response_mode => Mode,
            security => #{bearer_auth => true},
            json => Combined,
            headers => absent(maps:get(extra_headers, Options, undefined), []),
            query => absent(maps:get(extra_query, Options, undefined), [])
        }}
    catch
        throw:Kind when Kind =:= invalid_argument; Kind =:= unsupported_option ->
            failure(Kind);
        error:{badmatch, false} ->
            failure(invalid_argument)
    end;
prepare_body(_, _, _) ->
    failure(invalid_argument).

%% Reject unknown named fields before encoding values or applying omission.
-spec parameter(atom(), term(), map()) -> map().
parameter(Key, Value, Acc) when is_atom(Key) ->
    case lists:member(Key, names() ++ [personality]) of
        true ->
            case Value of
                omit -> Acc;
                undefined -> Acc;
                _ -> Acc#{atom_to_binary(Key) => parameter_value(Key, Value)}
            end;
        false ->
            throw(unsupported_option)
    end;
parameter(_, _, _) ->
    throw(invalid_argument).

%% Apply a binary extension key, removing it when its value is omit.
-spec extra(binary(), term(), map()) -> map().
extra(Key, Value, Acc) when is_binary(Key) ->
    case Value of
        omit -> maps:remove(Key, Acc);
        undefined -> Acc;
        _ -> Acc#{Key => Value}
    end;
extra(_, _, _) ->
    throw(invalid_argument).

%% Normalize input items and other typed fields according to the parameter name.
-spec parameter_value(atom(), term()) -> term().
parameter_value(stream, true) ->
    true;
parameter_value(input, Items) when is_list(Items) ->
    [input_item(Item) || Item <- Items];
parameter_value(text, Value) ->
    typed(Value, #{<<"format">> => format});
parameter_value(tools, Value) ->
    Shape = maps:get(
        <<"tools">>,
        openai_resource_schema:fields(
            <<"openai.types.responses.response_input_item_param:AdditionalTools">>
        )
    ),
    case openai_request:typed_json(Value, Shape) of
        {ok, Transformed} -> Transformed;
        {error, _} -> throw(invalid_argument)
    end;
parameter_value(reasoning, Value) ->
    typed(Value, #{<<"experimental">> => reasoning_experimental});
parameter_value(Key, Value) when
    Key =:= access_programs;
    Key =:= prompt;
    Key =:= prompt_cache_options;
    Key =:= stream_options;
    Key =:= background_options;
    Key =:= storage_routing
->
    typed(Value, #{});
parameter_value(_, Value) ->
    Value.

%% Transform recognized message entries and retain unrecognized item shapes.
-spec input_item(openai_request:json_value()) -> openai_request:json_value().
input_item(#{<<"type">> := <<"message">>} = Item) ->
    typed(Item, #{<<"content">> => content});
input_item(#{<<"type">> := Type} = Item) when
    Type =:= <<"configuration_update">>; Type =:= <<"web_search_call">>
->
    Schema =
        case Type of
            <<"configuration_update">> ->
                <<"openai.types.responses.response_configuration_update_item_param_param:ResponseConfigurationUpdateItemParamParam">>;
            <<"web_search_call">> ->
                <<"openai.types.responses.response_function_web_search_param:ResponseFunctionWebSearchParam">>
        end,
    case openai_request:typed_json(Item, Schema) of
        {ok, Transformed} -> Transformed;
        {error, _} -> throw(invalid_argument)
    end;
input_item(#{<<"role">> := _, <<"content">> := _} = Item) ->
    typed(Item, #{<<"content">> => content});
input_item(Item) ->
    Item.

%% Walk a typed object using the supplied child descriptors.
-spec typed(openai_request:named_value(), #{
    binary() => content | format | reasoning_experimental | reasoning_persistent
}) -> term().
typed(Value, Children) when is_map(Value) ->
    maps:fold(
        fun
            (Key, Child, Acc) when is_binary(Key) ->
                case Child of
                    omit -> Acc;
                    undefined -> Acc;
                    _ -> Acc#{Key => nested(Child, maps:get(Key, Children, raw))}
                end;
            (_, _, _) ->
                throw(invalid_argument)
        end,
        #{},
        Value
    );
typed(Value, _) ->
    Value.

%% Select the transformation for a nested content or reasoning field.
-spec nested(term(), atom()) -> term().
nested(Value, reasoning_experimental) ->
    typed(Value, #{<<"persistent">> => reasoning_persistent});
nested(Value, reasoning_persistent) ->
    typed(Value, #{});
nested(Items, content) when is_list(Items) ->
    [
        case Item of
            #{<<"type">> := <<"input_text">>} -> typed(Item, #{});
            _ -> Item
        end
     || Item <- Items
    ];
nested(Value, format) ->
    typed(Value, #{});
nested(Value, _) ->
    Value.

%% Fall back only for null and undefined values.
-spec absent(Value, undefined | [] | #{}) -> Value | undefined | [] | #{}.
absent(null, Default) ->
    Default;
absent(undefined, Default) ->
    Default;
absent(Value, _) ->
    Value.

%% Reject any option outside the operation’s allowlist.
-spec check_keys(map(), nonempty_list(atom())) -> ok.
check_keys(Options, Allowed) ->
    case
        lists:all(
            fun(Key) ->
                lists:member(Key, Allowed)
            end,
            maps:keys(Options)
        )
    of
        true -> ok;
        false -> throw(unsupported_option)
    end.

%% Select accepted request fields for creation, compaction or token counting.
-spec body_names(compaction | input_token_count | responses) -> [atom(), ...].
body_names(responses) ->
    names();
body_names(compaction) ->
    [
        reasoning,
        safety_identifier,
        tools,
        model,
        image,
        input,
        instructions,
        previous_response_id,
        prompt_cache_key,
        prompt_cache_options,
        prompt_cache_retention,
        service_tier
    ];
body_names(input_token_count) ->
    [
        conversation,
        input,
        instructions,
        model,
        parallel_tool_calls,
        personality,
        previous_response_id,
        reasoning,
        text,
        tool_choice,
        tools,
        truncation
    ].

%% Enumerate the named parameters accepted by response creation.
-spec names() -> [atom(), ...].
names() ->
    [
        background_options,
        storage_routing,
        access_programs,
        background,
        context_management,
        conversation,
        image,
        include,
        input,
        instructions,
        max_output_tokens,
        max_tool_calls,
        metadata,
        model,
        moderation,
        parallel_tool_calls,
        previous_response_id,
        prompt,
        prompt_cache_key,
        prompt_cache_options,
        prompt_cache_retention,
        reasoning,
        safety_identifier,
        service_tier,
        store,
        stream,
        stream_options,
        temperature,
        text,
        tool_choice,
        tools,
        top_logprobs,
        top_p,
        truncation,
        user
    ].

%% Distinguish invalid arguments from unsupported Responses options.
-spec failure(invalid_argument | unsupported_option) ->
    {error, #{kind := invalid_argument | unsupported_option, message := <<_:328>>}}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Invalid or unsupported Responses argument">>}}.

-doc "Open verified WSS and return after upgrade; caller owns reads and explicit close.".
-spec connect(openai:client(), openai_ws_request:options()) ->
    {ok, openai_responses_connection:connection()} | {error, openai:error()}.
connect(Client, Options) -> openai_responses_connection:connect(Client, Options).
