%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_text).

-moduledoc "Internal buffered text decoding with OTP codecs; no I/O or charset autodetection.".

-export([decode/2, incremental/1, feed/3, json_bytes/1, encoding/1, charset_encoding/1]).

%% Metadata labels are independent of the finite set of implemented decoders.
%% A recognised Python codec name here does not make that codec decodable by OTP.
-doc "Resolve the declared encoding for a response.".
-spec encoding([{binary(), binary()}]) -> binary().
encoding(Headers) ->
    case charset_encoding(Headers) of
        null ->
            <<"utf-8">>;
        Name ->
            Normalized = re:replace(Name, <<"[^a-z0-9.]+">>, <<"_">>, [global, {return, binary}]),
            case lists:member(string:trim(Normalized, both, [$_]), known_encoding_names()) of
                true -> Name;
                false -> <<"utf-8">>
            end
    end.

-doc "Map the charset label to a supported decoder with UTF-8 fallback.".
-spec charset_encoding([{binary(), binary()}]) -> binary() | null.
charset_encoding(Headers) ->
    case [Value || {Name, Value} <- Headers, string:lowercase(Name) =:= <<"content-type">>] of
        [] ->
            null;
        [Type | _] ->
            case
                re:run(
                    Type,
                    <<"(?:^|;)\\s*charset\\s*=\\s*(?:\"([^\"]*)\"|([^;\\s]*))">>,
                    [caseless, {capture, [1, 2], binary}]
                )
            of
                {match, [<<>>, Value]} -> string:lowercase(Value);
                {match, [Value, _]} -> string:lowercase(Value);
                nomatch -> null
            end
    end.

%% Remove a recognized Unicode byte order mark before JSON decoding.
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

%% Transcode JSON bytes using the detected Unicode encoding.
-spec json_utf(binary(), {utf16, big | little} | {utf32, big | little}) -> binary().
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

-type codec() :: utf8 | latin1 | ascii | cp1252 | {utf16 | utf32, little | big}.

-doc "Decode a response using the selected replacement policy.".
-spec decode(binary(), [{binary(), binary()}]) -> {ok, binary()} | {error, openai:error()}.
decode(Bytes, Headers) ->
    try
        {Codec, Data} = select_codec(charset(Headers), Bytes),
        {ok, replace(Data, Codec, [])}
    catch
        throw:Kind ->
            {error, #{kind => Kind, message => <<"Unsupported or invalid text encoding">>}}
    end.

%% Extract the charset parameter from the content type.
-spec charset(openai_http:headers()) -> unicode:chardata().
charset(Headers) ->
    Type =
        case [Value || {Key, Value} <- Headers, string:lowercase(Key) =:= <<"content-type">>] of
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
            {match, [<<>>, Value]} -> Value;
            {match, [Value, _]} -> Value;
            nomatch -> <<"utf-8">>
        end,
    Name =
        case
            lists:all(
                fun(Candidate) ->
                    Candidate < 128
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

%% Initialize decoder state for a chunked response.
-doc false.
-spec incremental([{binary(), binary()}]) ->
    #{name := unicode:chardata(), codec := undefined, tail := <<>>}.
incremental(Headers) ->
    #{name => charset(Headers), codec => undefined, tail => <<>>}.

%% Decode available bytes and carry an incomplete suffix to the next chunk.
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

%% Find the suffix that still needs input for this codec.
-spec codec_pending(codec(), binary(), boolean()) -> boolean().
codec_pending(_, _, true) ->
    false;
codec_pending(Name, Bytes, false) ->
    case maps:get(Name, aliases(), unsupported) of
        <<"utf16">> -> byte_size(Bytes) < 2;
        <<"utf32">> -> byte_size(Bytes) < 4;
        <<"utf8sig">> -> lists:member(Bytes, [<<>>, <<239>>, <<239, 187>>]);
        _ -> false
    end.

%% Decode complete characters and finish pending bytes at EOF.
-spec incremental_decode(binary(), decode_step(), map(), [binary()]) -> {ok, binary(), map()}.
incremental_decode(Bytes, #{codec := cp1252}, State, _) ->
    {ok, replace(Bytes, cp1252, []), State};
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

%% Choose the decoder once enough prefix bytes are available.
-spec select_codec(binary(), binary()) -> {codec(), binary()}.
select_codec(Name, Bytes) ->
    case maps:find(Name, aliases()) of
        {ok, _} when Bytes =:= <<>> ->
            {utf8, <<>>};
        {ok, Canonical} ->
            codec(Canonical, Bytes);
        error ->
            case lists:member(Name, known_encoding_names()) of
                false -> {utf8, Bytes};
                true -> throw(unsupported_option)
            end
    end.

%% Map accepted charset spellings to decoder names.
-spec aliases() -> #{<<_:16, _:_*8>> => <<_:32, _:_*8>>}.
aliases() ->
    #{
        <<"1252">> => <<"cp1252">>,
        <<"cp1252">> => <<"cp1252">>,
        <<"windows_1252">> => <<"cp1252">>,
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

%% Select an implementation for the normalized charset.
-spec codec(binary(), binary()) -> {codec(), binary()}.
codec(Name, Bytes) when Name =:= <<"utf8">>; Name =:= <<"u8">>; Name =:= <<"cp65001">> ->
    {utf8, Bytes};
codec(<<"cp1252">>, Bytes) ->
    {cp1252, Bytes};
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

%% Insert replacement characters and continue after malformed input.
-spec replace(binary(), codec(), [binary()]) -> binary().
replace(<<>>, _, Acc) ->
    iolist_to_binary(lists:reverse(Acc));
replace(<<Byte, Rest/binary>>, cp1252, Acc) ->
    Codepoint = cp1252(Byte),
    replace(Rest, cp1252, [<<Codepoint/utf8>> | Acc]);
replace(<<Byte, Rest/binary>>, ascii, Acc) ->
    Part =
        case Byte < 128 of
            true -> <<Byte>>;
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

%% The five undefined CP1252 bytes use the existing replacement policy.
-spec cp1252(byte()) -> char().
cp1252(Byte) when Byte >= 16#80, Byte =< 16#9f ->
    element(Byte - 16#80 + 1, {
        16#20ac,
        16#fffd,
        16#201a,
        16#0192,
        16#201e,
        16#2026,
        16#2020,
        16#2021,
        16#02c6,
        16#2030,
        16#0160,
        16#2039,
        16#0152,
        16#fffd,
        16#017d,
        16#fffd,
        16#fffd,
        16#2018,
        16#2019,
        16#201c,
        16#201d,
        16#2022,
        16#2013,
        16#2014,
        16#02dc,
        16#2122,
        16#0161,
        16#203a,
        16#0153,
        16#fffd,
        16#017e,
        16#0178
    });
cp1252(Byte) ->
    Byte.

%% Determine how many invalid bytes belong to one decoding error.
-spec bad_width(binary(), utf8 | {utf16, big | little} | {utf32, big | little}) ->
    non_neg_integer().
bad_width(Rest, {utf16, _}) ->
    min(2, byte_size(Rest));
bad_width(Rest, {utf32, _}) ->
    min(4, byte_size(Rest));
bad_width(<<Lead, Rest/binary>>, utf8) ->
    case Lead of
        LeadByte when LeadByte >= 16#c2, LeadByte =< 16#df ->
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
        LeadByte when LeadByte >= 16#e1, LeadByte =< 16#ef ->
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
        LeadByte when LeadByte >= 16#f1, LeadByte =< 16#f3 ->
            prefix(Rest, #{
                remaining_continuations => 3,
                minimum_byte => 16#80,
                maximum_byte => 16#bf,
                width_bytes => 1
            });
        _ ->
            1
    end.

%% Take up to the requested number of bytes for encoding detection.
-spec prefix(binary(), utf8_prefix()) -> pos_integer().
prefix(<<Byte, Rest/binary>>, #{
    remaining_continuations := ContinuationCount,
    minimum_byte := Min,
    maximum_byte := Max,
    width_bytes := Size
}) when ContinuationCount > 0, Byte >= Min, Byte =< Max ->
    prefix(Rest, #{
        remaining_continuations => ContinuationCount - 1,
        minimum_byte => 16#80,
        maximum_byte => 16#bf,
        width_bytes => Size + 1
    });
prefix(_, #{remaining_continuations := _, minimum_byte := _, maximum_byte := _, width_bytes := Size}) ->
    Size.

%% Pinned CPython3.12 metadata codec-name vocabulary; not decoder implementations.
-spec known_encoding_names() -> nonempty_list(<<_:16, _:_*8>>).
known_encoding_names() ->
    [
        <<"037">>,
        <<"1026">>,
        <<"1125">>,
        <<"1140">>,
        <<"1250">>,
        <<"1251">>,
        <<"1252">>,
        <<"1253">>,
        <<"1254">>,
        <<"1255">>,
        <<"1256">>,
        <<"1257">>,
        <<"1258">>,
        <<"273">>,
        <<"424">>,
        <<"437">>,
        <<"500">>,
        <<"646">>,
        <<"775">>,
        <<"850">>,
        <<"852">>,
        <<"855">>,
        <<"857">>,
        <<"858">>,
        <<"860">>,
        <<"861">>,
        <<"862">>,
        <<"863">>,
        <<"864">>,
        <<"865">>,
        <<"866">>,
        <<"869">>,
        <<"8859">>,
        <<"932">>,
        <<"936">>,
        <<"949">>,
        <<"950">>,
        <<"ansi_x3.4_1968">>,
        <<"ansi_x3.4_1986">>,
        <<"ansi_x3_4_1968">>,
        <<"arabic">>,
        <<"ascii">>,
        <<"asmo_708">>,
        <<"base64">>,
        <<"base64_codec">>,
        <<"base_64">>,
        <<"big5">>,
        <<"big5_hkscs">>,
        <<"big5_tw">>,
        <<"big5hkscs">>,
        <<"bz2">>,
        <<"bz2_codec">>,
        <<"chinese">>,
        <<"cp037">>,
        <<"cp1026">>,
        <<"cp1051">>,
        <<"cp1125">>,
        <<"cp1140">>,
        <<"cp1250">>,
        <<"cp1251">>,
        <<"cp1252">>,
        <<"cp1253">>,
        <<"cp1254">>,
        <<"cp1255">>,
        <<"cp1256">>,
        <<"cp1257">>,
        <<"cp1258">>,
        <<"cp1361">>,
        <<"cp154">>,
        <<"cp273">>,
        <<"cp367">>,
        <<"cp424">>,
        <<"cp437">>,
        <<"cp500">>,
        <<"cp65001">>,
        <<"cp775">>,
        <<"cp819">>,
        <<"cp850">>,
        <<"cp852">>,
        <<"cp855">>,
        <<"cp857">>,
        <<"cp858">>,
        <<"cp860">>,
        <<"cp861">>,
        <<"cp862">>,
        <<"cp863">>,
        <<"cp864">>,
        <<"cp865">>,
        <<"cp866">>,
        <<"cp866u">>,
        <<"cp869">>,
        <<"cp932">>,
        <<"cp936">>,
        <<"cp949">>,
        <<"cp950">>,
        <<"cp_gr">>,
        <<"cp_is">>,
        <<"csascii">>,
        <<"csbig5">>,
        <<"csibm037">>,
        <<"csibm1026">>,
        <<"csibm273">>,
        <<"csibm424">>,
        <<"csibm500">>,
        <<"csibm855">>,
        <<"csibm857">>,
        <<"csibm858">>,
        <<"csibm860">>,
        <<"csibm861">>,
        <<"csibm863">>,
        <<"csibm864">>,
        <<"csibm865">>,
        <<"csibm866">>,
        <<"csibm869">>,
        <<"csiso2022jp">>,
        <<"csiso2022kr">>,
        <<"csiso58gb231280">>,
        <<"csisolatin1">>,
        <<"csisolatin2">>,
        <<"csisolatin3">>,
        <<"csisolatin4">>,
        <<"csisolatin5">>,
        <<"csisolatin6">>,
        <<"csisolatinarabic">>,
        <<"csisolatincyrillic">>,
        <<"csisolatingreek">>,
        <<"csisolatinhebrew">>,
        <<"cskoi8r">>,
        <<"cspc775baltic">>,
        <<"cspc850multilingual">>,
        <<"cspc862latinhebrew">>,
        <<"cspc8codepage437">>,
        <<"cspcp852">>,
        <<"csptcp154">>,
        <<"csshiftjis">>,
        <<"cyrillic">>,
        <<"cyrillic_asian">>,
        <<"ebcdic_cp_be">>,
        <<"ebcdic_cp_ca">>,
        <<"ebcdic_cp_ch">>,
        <<"ebcdic_cp_he">>,
        <<"ebcdic_cp_nl">>,
        <<"ebcdic_cp_us">>,
        <<"ebcdic_cp_wt">>,
        <<"ecma_114">>,
        <<"ecma_118">>,
        <<"elot_928">>,
        <<"euc_cn">>,
        <<"euc_jis2004">>,
        <<"euc_jis_2004">>,
        <<"euc_jisx0213">>,
        <<"euc_jp">>,
        <<"euc_kr">>,
        <<"euccn">>,
        <<"eucgb2312_cn">>,
        <<"eucjis2004">>,
        <<"eucjisx0213">>,
        <<"eucjp">>,
        <<"euckr">>,
        <<"gb18030">>,
        <<"gb18030_2000">>,
        <<"gb2312">>,
        <<"gb2312_1980">>,
        <<"gb2312_80">>,
        <<"gbk">>,
        <<"greek">>,
        <<"greek8">>,
        <<"hebrew">>,
        <<"hex">>,
        <<"hex_codec">>,
        <<"hkscs">>,
        <<"hp_roman8">>,
        <<"hz">>,
        <<"hz_gb">>,
        <<"hz_gb_2312">>,
        <<"hzgb">>,
        <<"ibm037">>,
        <<"ibm039">>,
        <<"ibm1026">>,
        <<"ibm1051">>,
        <<"ibm1125">>,
        <<"ibm1140">>,
        <<"ibm273">>,
        <<"ibm367">>,
        <<"ibm424">>,
        <<"ibm437">>,
        <<"ibm500">>,
        <<"ibm775">>,
        <<"ibm819">>,
        <<"ibm850">>,
        <<"ibm852">>,
        <<"ibm855">>,
        <<"ibm857">>,
        <<"ibm858">>,
        <<"ibm860">>,
        <<"ibm861">>,
        <<"ibm862">>,
        <<"ibm863">>,
        <<"ibm864">>,
        <<"ibm865">>,
        <<"ibm866">>,
        <<"ibm869">>,
        <<"iso2022_jp">>,
        <<"iso2022_jp_1">>,
        <<"iso2022_jp_2">>,
        <<"iso2022_jp_2004">>,
        <<"iso2022_jp_3">>,
        <<"iso2022_jp_ext">>,
        <<"iso2022_kr">>,
        <<"iso2022jp">>,
        <<"iso2022jp_1">>,
        <<"iso2022jp_2">>,
        <<"iso2022jp_2004">>,
        <<"iso2022jp_3">>,
        <<"iso2022jp_ext">>,
        <<"iso2022kr">>,
        <<"iso646_us">>,
        <<"iso8859">>,
        <<"iso8859_1">>,
        <<"iso8859_10">>,
        <<"iso8859_11">>,
        <<"iso8859_13">>,
        <<"iso8859_14">>,
        <<"iso8859_15">>,
        <<"iso8859_16">>,
        <<"iso8859_2">>,
        <<"iso8859_3">>,
        <<"iso8859_4">>,
        <<"iso8859_5">>,
        <<"iso8859_6">>,
        <<"iso8859_7">>,
        <<"iso8859_8">>,
        <<"iso8859_9">>,
        <<"iso_2022_jp">>,
        <<"iso_2022_jp_1">>,
        <<"iso_2022_jp_2">>,
        <<"iso_2022_jp_2004">>,
        <<"iso_2022_jp_3">>,
        <<"iso_2022_jp_ext">>,
        <<"iso_2022_kr">>,
        <<"iso_646.irv_1991">>,
        <<"iso_8859_1">>,
        <<"iso_8859_10">>,
        <<"iso_8859_10_1992">>,
        <<"iso_8859_11">>,
        <<"iso_8859_11_2001">>,
        <<"iso_8859_13">>,
        <<"iso_8859_14">>,
        <<"iso_8859_14_1998">>,
        <<"iso_8859_15">>,
        <<"iso_8859_16">>,
        <<"iso_8859_16_2001">>,
        <<"iso_8859_1_1987">>,
        <<"iso_8859_2">>,
        <<"iso_8859_2_1987">>,
        <<"iso_8859_3">>,
        <<"iso_8859_3_1988">>,
        <<"iso_8859_4">>,
        <<"iso_8859_4_1988">>,
        <<"iso_8859_5">>,
        <<"iso_8859_5_1988">>,
        <<"iso_8859_6">>,
        <<"iso_8859_6_1987">>,
        <<"iso_8859_7">>,
        <<"iso_8859_7_1987">>,
        <<"iso_8859_8">>,
        <<"iso_8859_8_1988">>,
        <<"iso_8859_9">>,
        <<"iso_8859_9_1989">>,
        <<"iso_celtic">>,
        <<"iso_ir_100">>,
        <<"iso_ir_101">>,
        <<"iso_ir_109">>,
        <<"iso_ir_110">>,
        <<"iso_ir_126">>,
        <<"iso_ir_127">>,
        <<"iso_ir_138">>,
        <<"iso_ir_144">>,
        <<"iso_ir_148">>,
        <<"iso_ir_157">>,
        <<"iso_ir_166">>,
        <<"iso_ir_199">>,
        <<"iso_ir_226">>,
        <<"iso_ir_58">>,
        <<"iso_ir_6">>,
        <<"jisx0213">>,
        <<"johab">>,
        <<"koi8_r">>,
        <<"korean">>,
        <<"ks_c_5601">>,
        <<"ks_c_5601_1987">>,
        <<"ks_x_1001">>,
        <<"ksc5601">>,
        <<"ksx1001">>,
        <<"kz1048">>,
        <<"kz_1048">>,
        <<"l1">>,
        <<"l10">>,
        <<"l2">>,
        <<"l3">>,
        <<"l4">>,
        <<"l5">>,
        <<"l6">>,
        <<"l7">>,
        <<"l8">>,
        <<"l9">>,
        <<"latin">>,
        <<"latin1">>,
        <<"latin10">>,
        <<"latin2">>,
        <<"latin3">>,
        <<"latin4">>,
        <<"latin5">>,
        <<"latin6">>,
        <<"latin7">>,
        <<"latin8">>,
        <<"latin9">>,
        <<"latin_1">>,
        <<"mac_centeuro">>,
        <<"mac_cyrillic">>,
        <<"mac_greek">>,
        <<"mac_iceland">>,
        <<"mac_latin2">>,
        <<"mac_roman">>,
        <<"mac_turkish">>,
        <<"maccentraleurope">>,
        <<"maccyrillic">>,
        <<"macgreek">>,
        <<"maciceland">>,
        <<"macintosh">>,
        <<"maclatin2">>,
        <<"macroman">>,
        <<"macturkish">>,
        <<"ms1361">>,
        <<"ms932">>,
        <<"ms936">>,
        <<"ms949">>,
        <<"ms950">>,
        <<"ms_kanji">>,
        <<"mskanji">>,
        <<"pt154">>,
        <<"ptcp154">>,
        <<"quopri">>,
        <<"quopri_codec">>,
        <<"quoted_printable">>,
        <<"quotedprintable">>,
        <<"r8">>,
        <<"rk1048">>,
        <<"roman8">>,
        <<"rot13">>,
        <<"rot_13">>,
        <<"ruscii">>,
        <<"s_jis">>,
        <<"s_jis_2004">>,
        <<"s_jisx0213">>,
        <<"shift_jis">>,
        <<"shift_jis_2004">>,
        <<"shift_jisx0213">>,
        <<"shiftjis">>,
        <<"shiftjis2004">>,
        <<"shiftjisx0213">>,
        <<"sjis">>,
        <<"sjis_2004">>,
        <<"sjisx0213">>,
        <<"strk1048_2002">>,
        <<"thai">>,
        <<"tis620">>,
        <<"tis_620">>,
        <<"tis_620_0">>,
        <<"tis_620_2529_0">>,
        <<"tis_620_2529_1">>,
        <<"u16">>,
        <<"u32">>,
        <<"u7">>,
        <<"u8">>,
        <<"u_jis">>,
        <<"uhc">>,
        <<"ujis">>,
        <<"unicode_1_1_utf_7">>,
        <<"unicodebigunmarked">>,
        <<"unicodelittleunmarked">>,
        <<"us">>,
        <<"us_ascii">>,
        <<"utf">>,
        <<"utf16">>,
        <<"utf32">>,
        <<"utf7">>,
        <<"utf8">>,
        <<"utf8_ucs2">>,
        <<"utf8_ucs4">>,
        <<"utf_16">>,
        <<"utf_16_be">>,
        <<"utf_16_le">>,
        <<"utf_16be">>,
        <<"utf_16le">>,
        <<"utf_32">>,
        <<"utf_32_be">>,
        <<"utf_32_le">>,
        <<"utf_32be">>,
        <<"utf_32le">>,
        <<"utf_7">>,
        <<"utf_8">>,
        <<"utf_8_sig">>,
        <<"uu">>,
        <<"uu_codec">>,
        <<"windows_1250">>,
        <<"windows_1251">>,
        <<"windows_1252">>,
        <<"windows_1253">>,
        <<"windows_1254">>,
        <<"windows_1255">>,
        <<"windows_1256">>,
        <<"windows_1257">>,
        <<"windows_1258">>,
        <<"x_mac_japanese">>,
        <<"x_mac_korean">>,
        <<"x_mac_simp_chinese">>,
        <<"x_mac_trad_chinese">>,
        <<"zip">>,
        <<"zlib">>,
        <<"zlib_codec">>
    ].
