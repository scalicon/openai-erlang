%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_partial_json).

-moduledoc "Internal JSON-prefix parsing for Chat snapshots; no validation or network operations.".

-export([decode/1, decode_prefix/1]).

-export_type([value/0]).

-doc "JSON value accepted by the incremental parser, including its nonfinite numeric markers.".
-type value() ::
    null
    | boolean()
    | integer()
    | float()
    | binary()
    | json_nan
    | json_positive_infinity
    | json_negative_infinity
    | [value()]
    | #{binary() => value()}.

-doc "Decode the available JSON prefix for a streaming snapshot.".
-spec decode(binary()) -> {ok, value()} | {error, openai:error()}.
decode(Bytes) ->
    parse(Bytes, false).

-doc "Retain the longest usable prefix of an unfinished JSON value.".
-spec decode_prefix(binary()) -> {ok, value()} | {error, openai:error()}.
decode_prefix(Bytes) ->
    parse(Bytes, true).

%% Parse one partial value with the current nesting context.
-spec parse(binary(), boolean()) -> {ok, value()} | {error, openai:error()}.
parse(Bytes, Partial) when is_binary(Bytes) ->
    try
        {Value, Rest} = value(space(Bytes), Partial),
        true = Partial orelse space(Rest) =:= <<>>,
        {ok, Value}
    catch
        _:_ -> {error, #{kind => invalid_response, message => <<"Invalid parsed JSON">>}}
    end;
parse(_, _) ->
    {error, #{kind => invalid_argument, message => <<"Expected JSON bytes">>}}.

%% Skip JSON whitespace before reading the next token.
-spec space(binary()) -> binary().
space(<<Byte, Rest/binary>>) when Byte =:= 32; Byte =:= 9; Byte =:= 10; Byte =:= 13 ->
    space(Rest);
space(Bytes) ->
    Bytes.

%% Dispatch parsing by the leading token.
-spec value(nonempty_binary(), boolean()) ->
    {
        null
        | boolean()
        | number()
        | binary()
        | json_nan
        | json_positive_infinity
        | json_negative_infinity
        | [value()]
        | #{binary() => value()},
        binary()
    }.
value(<<${, Bytes/binary>>, Partial) ->
    object(space(Bytes), #{}, Partial, false);
value(<<$[, Bytes/binary>>, Partial) ->
    array(space(Bytes), [], Partial, false);
value(<<$", _/binary>> = Bytes, _) ->
    string(Bytes);
value(<<"true", Rest/binary>>, _) ->
    {true, Rest};
value(<<"false", Rest/binary>>, _) ->
    {false, Rest};
value(<<"null", Rest/binary>>, _) ->
    {null, Rest};
value(<<"NaN", Rest/binary>>, _) ->
    {json_nan, Rest};
value(<<"Infinity", Rest/binary>>, _) ->
    {json_positive_infinity, Rest};
value(<<"-Infinity", Rest/binary>>, _) ->
    {json_negative_infinity, Rest};
value(<<"-I", _/binary>> = Bytes, _) ->
    case binary:longest_common_prefix([Bytes, <<"-Infinity">>]) =:= byte_size(Bytes) of
        true -> throw(incomplete);
        false -> error(invalid_json)
    end;
value(<<Byte, _/binary>> = Bytes, _) when Byte =:= $-; Byte >= $0, Byte =< $9 ->
    number(Bytes);
value(Bytes, _) ->
    case
        lists:any(
            fun(Parsed) ->
                binary:longest_common_prefix([Bytes, Parsed]) =:= byte_size(Bytes)
            end,
            [<<"true">>, <<"false">>, <<"null">>, <<"NaN">>, <<"Infinity">>]
        )
    of
        true -> throw(incomplete);
        false -> error(invalid_json)
    end.

%% Decode a string up to its last usable character.
-spec string(nonempty_binary()) -> {binary(), binary()}.
string(<<$", Bytes/binary>> = All) ->
    Length = string_end(Bytes, 1),
    <<Encoded:Length/binary, Rest/binary>> = All,
    Decoded = json:decode(Encoded),
    true = is_binary(Decoded),
    Decoded = unicode:characters_to_binary(Decoded, utf8, utf8),
    {Decoded, Rest}.

%% Scan for a closing quote while respecting escapes.
-spec string_end(nonempty_binary(), pos_integer()) -> pos_integer().
string_end(<<>>, _) ->
    throw(incomplete);
string_end(<<$", _/binary>>, Length) ->
    Length + 1;
string_end(<<$\\, _, Rest/binary>>, Length) ->
    string_end(Rest, Length + 2);
string_end(<<$\\>>, _) ->
    throw(incomplete);
string_end(<<Byte, _/binary>>, _) when Byte < 32 ->
    error(invalid_json);
string_end(<<_, Rest/binary>>, Length) ->
    string_end(Rest, Length + 1).

%% Accumulate object fields until the closing brace or incomplete input.
-spec object(binary(), #{binary() => value()}, boolean(), boolean()) ->
    {#{binary() => value()}, binary()}.
object(<<$}, Rest/binary>>, Acc, _, false) ->
    {Acc, Rest};
object(<<>>, Acc, true, _) ->
    {Acc, <<>>};
object(<<$", _/binary>> = Bytes, Acc, Partial, _) ->
    try string(Bytes) of
        {Key, Rest} -> object_value(space(Rest), Key, Acc, Partial)
    catch
        throw:incomplete when Partial -> {Acc, <<>>}
    end;
object(_, _, _, _) ->
    error(invalid_json).

%% Parse the value following an object key.
-spec object_value(binary(), binary(), #{binary() => value()}, boolean()) ->
    {#{binary() => value()}, binary()}.
object_value(<<$:, Bytes/binary>>, Key, Acc, Partial) ->
    try value(space(Bytes), Partial) of
        {Parsed, Rest} -> object_separator(space(Rest), Acc#{Key => Parsed}, Partial)
    catch
        throw:incomplete when Partial -> {Acc, <<>>}
    end;
object_value(<<>>, _, Acc, true) ->
    {Acc, <<>>};
object_value(_, _, _, _) ->
    error(invalid_json).

%% Accept a comma or finish the current object.
-spec object_separator(binary(), #{binary() => value()}, boolean()) ->
    {#{binary() => value()}, binary()}.
object_separator(<<$,, Rest/binary>>, Acc, Partial) ->
    object(space(Rest), Acc, Partial, true);
object_separator(<<$}, Rest/binary>>, Acc, _) ->
    {Acc, Rest};
object_separator(Rest, Acc, true) ->
    {Acc, Rest};
object_separator(_, _, _) ->
    error(invalid_json).

%% Accumulate complete array entries in source order.
-spec array(binary(), [value()], boolean(), boolean()) -> {[value()], binary()}.
array(<<$], Rest/binary>>, Acc, _, false) ->
    {lists:reverse(Acc), Rest};
array(<<>>, Acc, true, _) ->
    {lists:reverse(Acc), <<>>};
array(Bytes, Acc, Partial, _) ->
    try value(Bytes, Partial) of
        {Parsed, Rest} -> array_separator(space(Rest), [Parsed | Acc], Partial)
    catch
        throw:incomplete when Partial -> {lists:reverse(Acc), <<>>}
    end.

%% Accept a comma or finish the current array.
-spec array_separator(binary(), [value()], boolean()) -> {[value()], binary()}.
array_separator(<<$,, Rest/binary>>, Acc, Partial) ->
    array(space(Rest), Acc, Partial, true);
array_separator(<<$], Rest/binary>>, Acc, _) ->
    {lists:reverse(Acc), Rest};
array_separator(Rest, Acc, true) ->
    {lists:reverse(Acc), Rest};
array_separator(_, _, _) ->
    error(invalid_json).

%% Parse the usable numeric prefix.
-spec number(nonempty_binary()) ->
    {number() | json_negative_infinity | json_positive_infinity, binary()}.
number(Bytes) ->
    Number = number_end(Bytes, 0),
    <<Token:Number/binary, Rest/binary>> = Bytes,
    case
        re:run(Token, <<"^-?(0|[1-9][0-9]*)(\\.[0-9]+)?([eE][+-]?[0-9]+)?$">>, [{capture, none}])
    of
        match ->
            {numeric(Token), Rest};
        nomatch when Rest =:= <<>> ->
            case
                re:run(
                    Token,
                    <<"^(-|(-?(0|[1-9][0-9]*)(\\.[0-9]+)?[eE][+-]?)|(-?(0|[1-9][0-9]*)\\.))$">>,
                    [{capture, none}]
                )
            of
                match -> throw(incomplete);
                nomatch -> error(invalid_json)
            end;
        nomatch ->
            error(invalid_json)
    end.

%% Find the end of a numeric token.
-spec number_end(binary(), non_neg_integer()) -> non_neg_integer().
number_end(<<Byte, Rest/binary>>, Length) when
    Byte >= $0, Byte =< $9; Byte =:= $-; Byte =:= $+; Byte =:= $.; Byte =:= $e; Byte =:= $E
->
    number_end(Rest, Length + 1);
number_end(_, Length) ->
    Length.

%% Recognize characters permitted in JSON numbers.
-spec numeric(binary()) -> number() | json_negative_infinity | json_positive_infinity.
numeric(Token) ->
    case binary:match(Token, [<<".">>, <<"e">>, <<"E">>]) of
        nomatch ->
            binary_to_integer(Token);
        _ ->
            try
                json:decode(Token)
            catch
                error:_ ->
                    case Token of
                        <<$-, _/binary>> -> json_negative_infinity;
                        _ -> json_positive_infinity
                    end
            end
    end.
