%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_responses).

-moduledoc """
Buffered Responses create bindings over the public Client request pipeline.
All named parameters from the pinned create signature are accepted as JSON-native
values. Known text-input/config TypedDict positions support omission; other
input/tool/output unions pass through as JSON without model-specific coercion.
No streaming, tool execution, file conversion or structured-output parsing.
""".

-export([create/2, create/3]).

-export_type([create_params/0, create_options/0, result/0]).

-type optional(T) :: T | omit | undefined.
-type json_object() :: #{binary() => openai_request:json_value()}.
-type typed_object() :: #{binary() => openai_request:json_value() | omit | undefined}.
-type input_item() :: #{
    binary() => openai_request:json_value() | omit | undefined | [typed_object()]
}.
-type text_config() :: #{
    binary() => openai_request:json_value() | omit | undefined | typed_object()
}.
-type create_params() :: #{
    access_programs => optional(typed_object()),
    background => optional(boolean() | null),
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
    stream => optional(false | null),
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
-type create_options() :: #{
    response_mode => responses | {raw, responses},
    extra_headers => openai_request:headers() | null | undefined,
    extra_query => openai_request:query() | null | undefined,
    extra_body => typed_object() | null | undefined,
    timeout => openai:request_timeout() | undefined,
    total_timeout_ms => openai:duration_ms() | undefined,
    max_retries => non_neg_integer() | undefined,
    follow_redirects => boolean()
}.
-type result() :: {ok, openai_response:response()} | {error, openai:error()}.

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
JSON dictionaries/arrays. stream=true is unsupported, including in extra_body.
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

-spec prepare(create_params(), create_options()) ->
    {ok, openai:verb_options()} | {error, openai:error()}.
prepare(Params, Options) when is_map(Params), is_map(Options) ->
    try
        check_keys(Options, [
            response_mode,
            extra_headers,
            extra_query,
            extra_body,
            timeout,
            total_timeout_ms,
            max_retries,
            follow_redirects
        ]),
        Mode = maps:get(response_mode, Options, responses),
        case Mode =:= responses orelse Mode =:= {raw, responses} of
            true -> ok;
            false -> throw(unsupported_option)
        end,
        Body = maps:fold(fun parameter/3, #{}, Params),
        Extra = absent(maps:get(extra_body, Options, undefined), #{}),
        true = is_map(Extra),
        Combined = maps:fold(fun extra/3, Body, Extra),
        case maps:get(<<"stream">>, Combined, false) of
            false -> ok;
            null -> ok;
            true -> throw(unsupported_option);
            _ -> throw(invalid_argument)
        end,
        Base = maps:with([timeout, total_timeout_ms, max_retries, follow_redirects], Options),
        {ok, Base#{
            response_mode => Mode,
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
prepare(_, _) ->
    failure(invalid_argument).

parameter(Key, Value, Acc) when is_atom(Key) ->
    case lists:member(Key, names()) of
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

extra(Key, Value, Acc) when is_binary(Key) ->
    case Value of
        omit -> maps:remove(Key, Acc);
        undefined -> Acc;
        _ -> Acc#{Key => Value}
    end;
extra(_, _, _) ->
    throw(invalid_argument).

parameter_value(stream, true) ->
    throw(unsupported_option);
parameter_value(input, Items) when is_list(Items) ->
    [input_item(Item) || Item <- Items];
parameter_value(text, Value) ->
    typed(Value, #{<<"format">> => format});
parameter_value(Key, Value) when
    Key =:= reasoning;
    Key =:= access_programs;
    Key =:= prompt;
    Key =:= prompt_cache_options;
    Key =:= stream_options
->
    typed(Value, #{});
parameter_value(_, Value) ->
    Value.

input_item(#{<<"type">> := <<"message">>} = Item) ->
    typed(Item, #{<<"content">> => content});
input_item(#{<<"role">> := _, <<"content">> := _} = Item) ->
    typed(Item, #{<<"content">> => content});
input_item(Item) ->
    Item.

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

absent(null, Default) ->
    Default;
absent(undefined, Default) ->
    Default;
absent(Value, _) ->
    Value.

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

names() ->
    [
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

failure(Kind) ->
    {error, #{kind => Kind, message => <<"Invalid or unsupported Responses create argument">>}}.
