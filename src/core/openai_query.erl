%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_query).

-moduledoc "Pure pinned query-string helpers; independent of resource-query defaults.".

-export([parse/1, stringify/1, stringify/2, stringify_items/1, stringify_items/2]).

-export_type([options/0, params/0]).

-doc "Encoding rules for arrays and nested query objects.".
-type options() :: #{
    array_format => repeat | comma | indices | brackets, nested_format => dots | brackets
}.
-doc "Binary query names with JSON values or omission markers.".
-type params() :: #{binary() => openai_request:json_value() | omit | undefined}.
-type failure() :: {error, openai:error()}.

-doc "Parse an encoded query while retaining repeated parameter names.".
-spec parse(binary()) -> {ok, #{binary() => [binary()]}} | failure().
parse(Bytes) when is_binary(Bytes) ->
    safely(fun() ->
        Pairs = uri_string:dissect_query(Bytes),
        lists:foldl(
            fun({Key, Value}, Acc) ->
                true = utf8(Key),
                case Value of
                    true ->
                        Acc;
                    <<>> ->
                        Acc;
                    _ ->
                        true = utf8(Value),
                        Acc#{Key => maps:get(Key, Acc, []) ++ [Value]}
                end
            end,
            #{},
            Pairs
        )
    end);
parse(_) ->
    invalid().

-doc "Equivalent to `stringify(Params, #{})`.".
-spec stringify(params()) -> {ok, binary()} | failure().
stringify(Params) ->
    stringify(Params, #{}).

-doc "Serialize parameters using the requested array convention.".
-spec stringify(params(), options()) -> {ok, binary()} | failure().
stringify(Params, Options) ->
    case stringify_items(Params, Options) of
        {ok, Pairs} ->
            case openai_request:encode_query(Pairs) of
                Bytes when is_binary(Bytes) -> {ok, Bytes};
                Error -> Error
            end;
        Error ->
            Error
    end.

-doc "Equivalent to `stringify_items(Params, #{})`.".
-spec stringify_items(params()) -> {ok, [{binary(), binary()}]} | failure().
stringify_items(Params) ->
    stringify_items(Params, #{}).

-doc "Encode entries into ordered query pairs.".
-spec stringify_items(params(), options()) -> {ok, [{binary(), binary()}]} | failure().
stringify_items(Params, Options) when is_map(Params), is_map(Options) ->
    safely(fun() ->
        true = lists:all(
            fun(Key) ->
                lists:member(Key, [array_format, nested_format])
            end,
            maps:keys(Options)
        ),
        Array = maps:get(array_format, Options, repeat),
        Nested = maps:get(nested_format, Options, brackets),
        true = lists:member(Array, [repeat, comma, indices, brackets]),
        true = lists:member(Nested, [dots, brackets]),
        flatten_map(Params, #{array_format => Array, nested_format => Nested})
    end);
stringify_items(_, _) ->
    invalid().

%% Expand nested map keys into bracketed query names.
-spec flatten_map(map(), options()) -> [{binary(), binary()}].
flatten_map(Params, Options) ->
    lists:append([
        begin
            true = utf8(Key),
            item(Key, Value, Options)
        end
     || {Key, Value} <- lists:sort(maps:to_list(Params))
    ]).

%% Apply field omission and collection handling before scalar conversion.
-spec item(binary(), term(), options()) -> [{binary(), binary()}].
item(_, Value, _) when Value =:= null; Value =:= omit; Value =:= undefined ->
    [];
item(Key, Map, #{nested_format := Format} = Options) when is_map(Map) ->
    lists:append([
        begin
            true = utf8(Subkey),
            Name =
                case Format of
                    dots -> <<Key/binary, ".", Subkey/binary>>;
                    brackets -> <<Key/binary, "[", Subkey/binary, "]">>
                end,
            item(Name, Value, Options)
        end
     || {Subkey, Value} <- lists:sort(maps:to_list(Map))
    ]);
item(Key, Values, #{array_format := comma}) when is_list(Values) ->
    Parts = [
        primitive(Value)
     || Value <- Values, Value =/= null, Value =/= omit, Value =/= undefined
    ],
    [{Key, iolist_to_binary(lists:join(<<",">>, Parts))}];
item(Key, Values, #{array_format := Format} = Options) when is_list(Values) ->
    lists:append([
        begin
            Name =
                case Format of
                    repeat -> Key;
                    brackets -> <<Key/binary, "[]">>;
                    indices -> <<Key/binary, "[", (integer_to_binary(Index))/binary, "]">>
                end,
            item(Name, Value, Options)
        end
     || {Index, Value} <- lists:enumerate(0, Values)
    ]);
item(Key, Value, _) ->
    [{Key, primitive(Value)}].

%% Convert one supported scalar to its URL representation.
-spec primitive(binary() | boolean() | integer() | float()) -> binary().
primitive(true) ->
    <<"true">>;
primitive(false) ->
    <<"false">>;
primitive(Value) when is_integer(Value) ->
    integer_to_binary(Value);
primitive(Value) when is_float(Value) ->
    openai_request:float_string(Value);
primitive(Value) when is_binary(Value) ->
    true = utf8(Value),
    Value.

%% Reject invalid UTF-8 before encoding query data.
-spec utf8(term()) -> boolean().
utf8(Value) when is_binary(Value) ->
    unicode:characters_to_binary(Value) =:= Value;
utf8(_) ->
    false.

%% Translate encoding exceptions into safe parameter errors.
-spec safely(fun(() -> T)) -> {ok, T} | failure().
safely(Fun) ->
    try
        {ok, Fun()}
    catch
        _:_ -> invalid()
    end.

%% Reject a query value without echoing it.
-spec invalid() -> failure().
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid query-string arguments">>}}.
