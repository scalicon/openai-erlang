%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_tools).

-moduledoc "Explicit schema/application-validator tool builders; no reflection or tool execution.".

-export([
    chat_function/1, chat_function/2,
    response_function/1, response_function/2,
    agent_function/2, agent_function/3,
    text_format/1
]).

-export_type([descriptor/0, options/0, response_options/0, agent_options/0, handler/0, agent_tool/0]).

-doc "Named function schema for constructing a tool declaration.".
-type descriptor() :: openai_parsing:descriptor().
-doc "Description and strictness settings for a function declaration.".
-type options() :: #{description => binary(), strict => boolean()}.
-doc "Settings for a Responses function declaration.".
-type response_options() :: #{
    description => binary(), strict => boolean(), defer_loading => boolean()
}.
-doc "Local session tool options and wire declaration settings.".
-type agent_options() :: #{description => binary(), defer_loading => boolean()}.
-doc "Application callback that receives decoded arguments and returns a JSON value.".
-type handler() :: fun((openai_request:json_value()) -> openai_request:json_value()).
-doc "Session tool declaration with its explicit application handler.".
-type agent_tool() :: #{name := binary(), definition := map(), handler := fun((map()) -> term())}.
-type failure() :: {error, openai:error()}.

-doc "Equivalent to `chat_function(Descriptor, #{})`.".
-spec chat_function(descriptor()) -> {ok, map()} | failure().
chat_function(Descriptor) ->
    chat_function(Descriptor, #{}).

-doc "Build a Chat Completions function declaration from the supplied schema and options.".
-spec chat_function(descriptor(), options()) -> {ok, map()} | failure().
chat_function(Descriptor, Options) ->
    case definition(Descriptor, Options) of
        {ok, Fields} -> {ok, #{<<"type">> => <<"function">>, <<"function">> => Fields}};
        Error -> Error
    end.

-doc "Equivalent to `response_function(Descriptor, #{})`.".
-spec response_function(descriptor()) -> {ok, map()} | failure().
response_function(Descriptor) ->
    response_function(Descriptor, #{}).

-doc "Build a Responses function declaration from the supplied schema and options.".
-spec response_function(descriptor(), response_options()) -> {ok, map()} | failure().
response_function(Descriptor, Options) ->
    try
        case definition(Descriptor, maps:remove(defer_loading, Options)) of
            {ok, Fields} ->
                Tool = Fields#{<<"type">> => <<"function">>},
                case maps:get(defer_loading, Options, undefined) of
                    undefined -> {ok, Tool};
                    Flag when is_boolean(Flag) -> {ok, Tool#{<<"defer_loading">> => Flag}};
                    _ -> invalid()
                end;
            Error ->
                Error
        end
    catch
        _:_ -> invalid()
    end.

-doc "Equivalent to `agent_function(Descriptor, Handler, #{})`.".
-spec agent_function(descriptor(), handler()) -> {ok, agent_tool()} | failure().
agent_function(Descriptor, Handler) ->
    agent_function(Descriptor, Handler, #{}).

-doc "Build a session tool registration with the supplied application handler.".
-spec agent_function(descriptor(), handler(), agent_options()) -> {ok, agent_tool()} | failure().
agent_function(#{name := Name, parse := Parser} = Descriptor, Handler, Options) when
    is_function(Handler, 1), is_map(Options), not is_map_key(strict, Options)
->
    case definition(Descriptor, maps:remove(defer_loading, Options)) of
        {ok, Fields} ->
            Schema = maps:get(<<"parameters">>, Fields),
            case object_root(Schema, Schema, []) of
                true ->
                    Definition = maps:remove(<<"strict">>, Fields#{
                        <<"type">> => <<"function">>,
                        <<"description">> => maps:get(<<"description">>, Fields, <<>>)
                    }),
                    case maps:get(defer_loading, Options, undefined) of
                        Flag when is_boolean(Flag); Flag =:= undefined ->
                            Wire =
                                case Flag of
                                    undefined -> Definition;
                                    _ -> Definition#{<<"defer_loading">> => Flag}
                                end,
                            Callback = fun(Arguments) ->
                                {ok, Parsed} = Parser(iolist_to_binary(json:encode(Arguments))),
                                true = openai_parsing:validate_json_value(Parsed),
                                Handler(Parsed)
                            end,
                            {ok, #{name => Name, definition => Wire, handler => Callback}};
                        _ ->
                            invalid()
                    end;
                false ->
                    invalid()
            end;
        Error ->
            Error
    end;
agent_function(_, _, _) ->
    invalid().

%% Check the schema root and resolve supported object references.
-spec object_root(map(), map(), [binary()]) -> boolean().
object_root(#{<<"$ref">> := <<"#/", Path/binary>> = Ref}, Schema, Seen) ->
    case lists:member(Ref, Seen) of
        true ->
            false;
        false ->
            try
                Resolved = lists:foldl(
                    fun maps:get/2,
                    Schema,
                    [pointer_segment(Segment) || Segment <- binary:split(Path, <<"/">>, [global])]
                ),
                true = is_map(Resolved),
                object_root(Resolved, Schema, [Ref | Seen])
            catch
                _:_ -> false
            end
    end;
object_root(#{<<"type">> := <<"object">>}, _, _) ->
    true;
object_root(_, _, _) ->
    false.

%% Equivalent to `pointer_segment(Segment, <<>>)`.
-spec pointer_segment(binary()) -> binary().
pointer_segment(Segment) ->
    pointer_segment(Segment, <<>>).

%% Decode a JSON Pointer component while resolving a schema.
-spec pointer_segment(binary(), binary()) -> binary().
pointer_segment(<<>>, Acc) ->
    Acc;
pointer_segment(<<"~1", Rest/binary>>, Acc) ->
    pointer_segment(Rest, <<Acc/binary, "/">>);
pointer_segment(<<"~0", Rest/binary>>, Acc) ->
    pointer_segment(Rest, <<Acc/binary, "~">>);
pointer_segment(<<"~", _/binary>>, _) ->
    error(invalid_json_pointer);
pointer_segment(<<Byte, Rest/binary>>, Acc) ->
    pointer_segment(Rest, <<Acc/binary, Byte>>).

-doc "Create a structured output text format from the supplied definition.".
-spec text_format(descriptor()) -> {ok, descriptor()} | failure().
text_format(Descriptor) ->
    case definition(Descriptor, #{}) of
        {ok, _} -> {ok, Descriptor};
        Error -> Error
    end.

%% Check the function metadata and apply declaration defaults.
-spec definition(descriptor(), options()) -> {ok, map()} | failure().
definition(#{name := Name, schema := Schema, parse := Parser} = Descriptor, Options) when
    is_map(Options)
->
    try
        true = lists:sort(maps:keys(Descriptor)) =:= lists:sort([name, schema, parse]),
        true = is_binary(Name) andalso byte_size(Name) > 0,
        true = unicode:characters_to_binary(Name) =:= Name,
        true = is_map(Schema) andalso openai_parsing:validate_json_value(Schema),
        true = is_function(Parser, 1),
        true = lists:all(
            fun(Key) ->
                lists:member(Key, [strict, description])
            end,
            maps:keys(Options)
        ),
        Strict = maps:get(strict, Options, true),
        true = is_boolean(Strict),
        Base = #{<<"name">> => Name, <<"parameters">> => Schema, <<"strict">> => Strict},
        Result =
            case maps:find(description, Options) of
                error ->
                    Base;
                {ok, Text} ->
                    true = is_binary(Text) andalso unicode:characters_to_binary(Text) =:= Text,
                    Base#{<<"description">> => Text}
            end,
        {ok, Result}
    catch
        _:_ -> invalid()
    end;
definition(_, _) ->
    invalid().

%% Return an argument error for an invalid tool schema.
-spec invalid() -> failure().
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid explicit tool descriptor">>}}.
