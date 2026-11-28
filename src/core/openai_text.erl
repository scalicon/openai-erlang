%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_text).

-moduledoc "Internal buffered text decoding with OTP codecs; no I/O or charset autodetection.".

-export([decode/2, incremental/1, feed/3, json_bytes/1]).

-doc false.
-spec json_bytes(binary()) -> binary().
json_bytes(<<239, 187, 191, Rest/binary>>) ->
    Rest;
json_bytes(<<255, 254, 0, 0, Rest/binary>>) ->
    json_utf(Rest, {utf32, little});
json_bytes(<<0, 0, 254, 255, Rest/binary>>) ->
    json_utf(Rest, {utf32, big});
json_bytes(<<255, 254, Rest/binary>>) ->
    json_utf(Rest, {utf16, little});
json_bytes(<<254, 255, Rest/binary>>) ->
    json_utf(Rest, {utf16, big});
json_bytes(<<0, 0, 0, _, _/binary>> = Bytes) ->
    json_utf(Bytes, {utf32, big});
json_bytes(<<_, 0, 0, 0, _/binary>> = Bytes) ->
    json_utf(Bytes, {utf32, little});
json_bytes(<<0, _, 0, _, _/binary>> = Bytes) ->
    json_utf(Bytes, {utf16, big});
json_bytes(<<_, 0, _, 0, _/binary>> = Bytes) ->
    json_utf(Bytes, {utf16, little});
json_bytes(Bytes) ->
    Bytes.

json_utf(Bytes, Codec) ->
    case unicode:characters_to_binary(Bytes, Codec, utf8) of
        Result when is_binary(Result) -> Result;
        _ -> error(invalid_json_encoding)
    end.

%% One incremental decode step; final controls replacement of an incomplete
%% trailing sequence only. No extra reads, buffering cap or codec registry.
-type decode_step() :: #{final := boolean(), codec := codec()}.
-type utf8_prefix() :: #{
    remaining_continuations := 0..3,
    minimum_byte := 16#80 | 16#90 | 16#a0,
    maximum_byte := 16#8f | 16#9f | 16#bf,
    width_bytes := pos_integer()
}.

-type codec() :: utf8 | latin1 | ascii | {utf16 | utf32, little | big}.

-spec decode(binary(), [{binary(), binary()}]) -> {ok, binary()} | {error, openai:error()}.
decode(Bytes, Headers) ->
    try
        {Codec, Data} = select_codec(charset(Headers), Bytes),
        {ok, replace(Data, Codec, [])}
    catch
        throw:Kind ->
            {error, #{kind => Kind, message => <<"Unsupported or invalid text encoding">>}}
    end.

charset(Headers) ->
    Type =
        case [V || {K, V} <- Headers, string:lowercase(K) =:= <<"content-type">>] of
            [TypeValue | _] -> TypeValue;
            [] -> <<>>
        end,
    Charset =
        case
            re:run(
                Type,
                <<"(?:^|;)\\s*charset\\s*=\\s*(?:\"([^\"]*)\"|([^;\\s]*))">>,
                [caseless, {capture, [1, 2], binary}]
            )
        of
            {match, [<<>>, V]} -> V;
            {match, [V, _]} -> V;
            nomatch -> <<"utf-8">>
        end,
    Name =
        case
            lists:all(
                fun(C) ->
                    C < 128
                end,
                binary_to_list(Charset)
            )
        of
            false ->
                <<>>;
            true ->
                string:trim(
                    re:replace(
                        string:lowercase(Charset),
                        <<"[^a-z0-9.]+">>,
                        <<"_">>,
                        [global, {return, binary}]
                    ),
                    both,
                    [$_]
                )
        end,
    Name.

-doc false.
-spec incremental([{binary(), binary()}]) -> map().
incremental(Headers) ->
    #{name => charset(Headers), codec => undefined, tail => <<>>}.

-doc false.
-spec feed(binary(), boolean(), map()) -> {ok, binary(), map()} | {error, openai:error()}.
feed(Bytes, Final, #{tail := Tail} = State) ->
    Input = <<Tail/binary, Bytes/binary>>,
    try
        case maps:get(codec, State) of
            undefined ->
                case codec_pending(maps:get(name, State), Input, Final) of
                    true ->
                        {ok, <<>>, State#{tail := Input}};
                    false ->
                        {Codec, Data} = select_codec(maps:get(name, State), Input),
                        incremental_decode(
                            Data,
                            #{final => Final, codec => Codec},
                            State#{codec := Codec, tail := <<>>},
                            []
                        )
                end;
            Codec ->
                incremental_decode(
                    Input, #{final => Final, codec => Codec}, State#{tail := <<>>}, []
                )
        end
    catch
        throw:Kind ->
            {error, #{kind => Kind, message => <<"Unsupported or invalid text encoding">>}}
    end.

codec_pending(_, _, true) ->
    false;
codec_pending(Name, Bytes, false) ->
    case maps:get(Name, aliases(), unsupported) of
        <<"utf16">> -> byte_size(Bytes) < 2;
        <<"utf32">> -> byte_size(Bytes) < 4;
        <<"utf8sig">> -> lists:member(Bytes, [<<>>, <<239>>, <<239, 187>>]);
        _ -> false
    end.

-spec incremental_decode(binary(), decode_step(), map(), [binary()]) -> {ok, binary(), map()}.
incremental_decode(Bytes, #{final := _, codec := ascii}, State, _) ->
    {ok, replace(Bytes, ascii, []), State};
incremental_decode(Bytes, #{final := Final, codec := Codec}, State, Acc) ->
    case unicode:characters_to_binary(Bytes, Codec, utf8) of
        Good when is_binary(Good) -> {ok, iolist_to_binary(lists:reverse([Good | Acc])), State};
        {incomplete, Good, Rest} when not Final ->
            {ok, iolist_to_binary(lists:reverse([Good | Acc])), State#{tail := Rest}};
        {incomplete, Good, _} ->
            {ok, iolist_to_binary(lists:reverse([<<16#fffd/utf8>>, Good | Acc])), State};
        {error, Good, Rest} ->
            Width = bad_width(Rest, Codec),
            <<_:Width/binary, Next/binary>> = Rest,
            incremental_decode(Next, #{final => Final, codec => Codec}, State, [
                <<16#fffd/utf8>>, Good | Acc
            ])
    end.

select_codec(Name, Bytes) ->
    case maps:find(Name, aliases()) of
        {ok, _} when Bytes =:= <<>> ->
            {utf8, <<>>};
        {ok, Canonical} ->
            codec(Canonical, Bytes);
        error ->
            throw(unsupported_option)
    end.

aliases() ->
    #{
        <<"646">> => <<"ascii">>,
        <<"8859">> => <<"latin1">>,
        <<"ansi_x3_4_1968">> => <<"ascii">>,
        <<"iso_ir_6">> => <<"ascii">>,
        <<"utf16">> => <<"utf16">>,
        <<"iso8859_1">> => <<"latin1">>,
        <<"utf8_ucs2">> => <<"utf8">>,
        <<"latin1">> => <<"latin1">>,
        <<"ascii">> => <<"ascii">>,
        <<"u16">> => <<"utf16">>,
        <<"ansi_x3.4_1968">> => <<"ascii">>,
        <<"ibm367">> => <<"ascii">>,
        <<"csascii">> => <<"ascii">>,
        <<"utf_16">> => <<"utf16">>,
        <<"iso_ir_100">> => <<"latin1">>,
        <<"unicodelittleunmarked">> => <<"utf16le">>,
        <<"utf_32be">> => <<"utf32be">>,
        <<"latin">> => <<"latin1">>,
        <<"utf_16_be">> => <<"utf16be">>,
        <<"cp819">> => <<"latin1">>,
        <<"utf32">> => <<"utf32">>,
        <<"utf_32_be">> => <<"utf32be">>,
        <<"utf_8">> => <<"utf8">>,
        <<"utf_16_le">> => <<"utf16le">>,
        <<"utf8_ucs4">> => <<"utf8">>,
        <<"us">> => <<"ascii">>,
        <<"utf_32">> => <<"utf32">>,
        <<"cp65001">> => <<"utf8">>,
        <<"iso_646.irv_1991">> => <<"ascii">>,
        <<"utf_8_sig">> => <<"utf8sig">>,
        <<"u32">> => <<"utf32">>,
        <<"unicodebigunmarked">> => <<"utf16be">>,
        <<"cp367">> => <<"ascii">>,
        <<"iso8859">> => <<"latin1">>,
        <<"us_ascii">> => <<"ascii">>,
        <<"l1">> => <<"latin1">>,
        <<"utf_32_le">> => <<"utf32le">>,
        <<"ibm819">> => <<"latin1">>,
        <<"iso646_us">> => <<"ascii">>,
        <<"latin_1">> => <<"latin1">>,
        <<"utf_32le">> => <<"utf32le">>,
        <<"ansi_x3.4_1986">> => <<"ascii">>,
        <<"utf_16le">> => <<"utf16le">>,
        <<"utf">> => <<"utf8">>,
        <<"utf8">> => <<"utf8">>,
        <<"csisolatin1">> => <<"latin1">>,
        <<"iso_8859_1">> => <<"latin1">>,
        <<"utf_16be">> => <<"utf16be">>,
        <<"u8">> => <<"utf8">>,
        <<"iso_8859_1_1987">> => <<"latin1">>
    }.

codec(Name, Bytes) when Name =:= <<"utf8">>; Name =:= <<"u8">>; Name =:= <<"cp65001">> ->
    {utf8, Bytes};
codec(<<"utf8sig">>, <<239, 187, 191, Rest/binary>>) ->
    {utf8, Rest};
codec(<<"utf8sig">>, Bytes) ->
    {utf8, Bytes};
codec(Name, Bytes) when
    Name =:= <<"latin1">>;
    Name =:= <<"latin">>;
    Name =:= <<"l1">>;
    Name =:= <<"iso88591">>;
    Name =:= <<"iso885911987">>;
    Name =:= <<"isoir100">>;
    Name =:= <<"cp819">>;
    Name =:= <<"ibm819">>;
    Name =:= <<"csisolatin1">>
->
    {latin1, Bytes};
codec(Name, Bytes) when
    Name =:= <<"ascii">>;
    Name =:= <<"usascii">>;
    Name =:= <<"646">>;
    Name =:= <<"ansix341968">>;
    Name =:= <<"ansix341986">>;
    Name =:= <<"iso646us">>;
    Name =:= <<"ibm367">>;
    Name =:= <<"cp367">>;
    Name =:= <<"csascii">>
->
    {ascii, Bytes};
codec(<<"utf16">>, <<255, 254, Rest/binary>>) ->
    {{utf16, little}, Rest};
codec(<<"utf16">>, <<254, 255, Rest/binary>>) ->
    {{utf16, big}, Rest};
codec(<<"utf32">>, <<255, 254, 0, 0, Rest/binary>>) ->
    {{utf32, little}, Rest};
codec(<<"utf32">>, <<0, 0, 254, 255, Rest/binary>>) ->
    {{utf32, big}, Rest};
codec(Name, _) when Name =:= <<"utf16">>; Name =:= <<"utf32">> ->
    throw(invalid_response);
codec(<<"utf16le">>, Bytes) ->
    {{utf16, little}, Bytes};
codec(<<"utf16be">>, Bytes) ->
    {{utf16, big}, Bytes};
codec(<<"utf32le">>, Bytes) ->
    {{utf32, little}, Bytes};
codec(<<"utf32be">>, Bytes) ->
    {{utf32, big}, Bytes}.

-spec replace(binary(), codec(), [binary()]) -> binary().
replace(<<>>, _, Acc) ->
    iolist_to_binary(lists:reverse(Acc));
replace(<<C, Rest/binary>>, ascii, Acc) ->
    Part =
        case C < 128 of
            true -> <<C>>;
            false -> <<16#fffd/utf8>>
        end,
    replace(Rest, ascii, [Part | Acc]);
replace(Bytes, Codec, Acc) ->
    case unicode:characters_to_binary(Bytes, Codec, utf8) of
        Good when is_binary(Good) -> iolist_to_binary(lists:reverse([Good | Acc]));
        {incomplete, Good, _} ->
            iolist_to_binary(lists:reverse([<<16#fffd/utf8>>, Good | Acc]));
        {error, Good, Rest} ->
            Width = bad_width(Rest, Codec),
            <<_:Width/binary, Tail/binary>> = Rest,
            replace(Tail, Codec, [<<16#fffd/utf8>>, Good | Acc])
    end.

bad_width(Rest, {utf16, _}) ->
    min(2, byte_size(Rest));
bad_width(Rest, {utf32, _}) ->
    min(4, byte_size(Rest));
bad_width(<<Lead, Rest/binary>>, utf8) ->
    case Lead of
        L when L >= 16#c2, L =< 16#df ->
            prefix(Rest, #{
                remaining_continuations => 1,
                minimum_byte => 16#80,
                maximum_byte => 16#bf,
                width_bytes => 1
            });
        16#e0 ->
            prefix(Rest, #{
                remaining_continuations => 2,
                minimum_byte => 16#a0,
                maximum_byte => 16#bf,
                width_bytes => 1
            });
        16#ed ->
            prefix(Rest, #{
                remaining_continuations => 2,
                minimum_byte => 16#80,
                maximum_byte => 16#9f,
                width_bytes => 1
            });
        L when L >= 16#e1, L =< 16#ef ->
            prefix(Rest, #{
                remaining_continuations => 2,
                minimum_byte => 16#80,
                maximum_byte => 16#bf,
                width_bytes => 1
            });
        16#f0 ->
            prefix(Rest, #{
                remaining_continuations => 3,
                minimum_byte => 16#90,
                maximum_byte => 16#bf,
                width_bytes => 1
            });
        16#f4 ->
            prefix(Rest, #{
                remaining_continuations => 3,
                minimum_byte => 16#80,
                maximum_byte => 16#8f,
                width_bytes => 1
            });
        L when L >= 16#f1, L =< 16#f3 ->
            prefix(Rest, #{
                remaining_continuations => 3,
                minimum_byte => 16#80,
                maximum_byte => 16#bf,
                width_bytes => 1
            });
        _ ->
            1
    end.

-spec prefix(binary(), utf8_prefix()) -> pos_integer().
prefix(<<C, Rest/binary>>, #{
    remaining_continuations := N, minimum_byte := Min, maximum_byte := Max, width_bytes := Size
}) when N > 0, C >= Min, C =< Max ->
    prefix(Rest, #{
        remaining_continuations => N - 1,
        minimum_byte => 16#80,
        maximum_byte => 16#bf,
        width_bytes => Size + 1
    });
prefix(_, #{remaining_continuations := _, minimum_byte := _, maximum_byte := _, width_bytes := Size}) ->
    Size.
