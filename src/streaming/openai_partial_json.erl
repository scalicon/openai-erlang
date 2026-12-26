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
space(<<C, Rest/binary>>) when C =:= 32; C =:= 9; C =:= 10; C =:= 13 ->
    space(Rest);
space(B) ->
    B.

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
value(<<${, B/binary>>, P) ->
    object(space(B), #{}, P, false);
value(<<$[, B/binary>>, P) ->
    array(space(B), [], P, false);
value(<<$", _/binary>> = B, _) ->
    string(B);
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
value(<<"-I", _/binary>> = B, _) ->
    case binary:longest_common_prefix([B, <<"-Infinity">>]) =:= byte_size(B) of
        true -> throw(incomplete);
        false -> error(invalid_json)
    end;
value(<<C, _/binary>> = B, _) when C =:= $-; C >= $0, C =< $9 ->
    number(B);
value(B, _) ->
    case
        lists:any(
            fun(V) ->
                binary:longest_common_prefix([B, V]) =:= byte_size(B)
            end,
            [<<"true">>, <<"false">>, <<"null">>, <<"NaN">>, <<"Infinity">>]
        )
    of
        true -> throw(incomplete);
        false -> error(invalid_json)
    end.

%% Decode a string up to its last usable character.
-spec string(nonempty_binary()) -> {binary(), binary()}.
string(<<$", B/binary>> = All) ->
    Length = string_end(B, 1),
    <<Encoded:Length/binary, Rest/binary>> = All,
    Decoded = json:decode(Encoded),
    true = is_binary(Decoded),
    Decoded = unicode:characters_to_binary(Decoded, utf8, utf8),
    {Decoded, Rest}.

%% Scan for a closing quote while respecting escapes.
-spec string_end(nonempty_binary(), pos_integer()) -> pos_integer().
string_end(<<>>, _) ->
    throw(incomplete);
string_end(<<$", _/binary>>, N) ->
    N + 1;
string_end(<<$\\, _, Rest/binary>>, N) ->
    string_end(Rest, N + 2);
string_end(<<$\\>>, _) ->
    throw(incomplete);
string_end(<<C, _/binary>>, _) when C < 32 ->
    error(invalid_json);
string_end(<<_, Rest/binary>>, N) ->
    string_end(Rest, N + 1).

%% Accumulate object fields until the closing brace or incomplete input.
-spec object(binary(), #{binary() => value()}, boolean(), boolean()) ->
    {#{binary() => value()}, binary()}.
object(<<$}, Rest/binary>>, Acc, _, false) ->
    {Acc, Rest};
object(<<>>, Acc, true, _) ->
    {Acc, <<>>};
object(<<$", _/binary>> = B, Acc, P, _) ->
    try string(B) of
        {Key, Rest} -> object_value(space(Rest), Key, Acc, P)
    catch
        throw:incomplete when P -> {Acc, <<>>}
    end;
object(_, _, _, _) ->
    error(invalid_json).

%% Parse the value following an object key.
-spec object_value(binary(), binary(), #{binary() => value()}, boolean()) ->
    {#{binary() => value()}, binary()}.
object_value(<<$:, B/binary>>, Key, Acc, P) ->
    try value(space(B), P) of
        {V, Rest} -> object_separator(space(Rest), Acc#{Key => V}, P)
    catch
        throw:incomplete when P -> {Acc, <<>>}
    end;
object_value(<<>>, _, Acc, true) ->
    {Acc, <<>>};
object_value(_, _, _, _) ->
    error(invalid_json).

%% Accept a comma or finish the current object.
-spec object_separator(binary(), #{binary() => value()}, boolean()) ->
    {#{binary() => value()}, binary()}.
object_separator(<<$,, Rest/binary>>, Acc, P) ->
    object(space(Rest), Acc, P, true);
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
array(B, Acc, P, _) ->
    try value(B, P) of
        {V, Rest} -> array_separator(space(Rest), [V | Acc], P)
    catch
        throw:incomplete when P -> {lists:reverse(Acc), <<>>}
    end.

%% Accept a comma or finish the current array.
-spec array_separator(binary(), [value()], boolean()) -> {[value()], binary()}.
array_separator(<<$,, Rest/binary>>, Acc, P) ->
    array(space(Rest), Acc, P, true);
array_separator(<<$], Rest/binary>>, Acc, _) ->
    {lists:reverse(Acc), Rest};
array_separator(Rest, Acc, true) ->
    {lists:reverse(Acc), Rest};
array_separator(_, _, _) ->
    error(invalid_json).

%% Parse the usable numeric prefix.
-spec number(nonempty_binary()) ->
    {number() | json_negative_infinity | json_positive_infinity, binary()}.
number(B) ->
    N = number_end(B, 0),
    <<Token:N/binary, Rest/binary>> = B,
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
number_end(<<C, Rest/binary>>, N) when
    C >= $0, C =< $9; C =:= $-; C =:= $+; C =:= $.; C =:= $e; C =:= $E
->
    number_end(Rest, N + 1);
number_end(_, N) ->
    N.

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
