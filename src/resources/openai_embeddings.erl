%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_embeddings).

-moduledoc "Embeddings over the Client pipeline, with finite float32 post-parsing.".

-export([create/2, create/3, decode_response/1]).

-export_type([params/0, options/0, result/0]).

-type params() :: #{atom() | binary() => openai_request:json_value() | omit | undefined}.
-type options() :: openai_request:resource_options().
-type result() :: openai:result().

-doc "Create an embedding. Required input/model; optional dimensions/encoding_format/user.".
-spec create(openai:client(), params()) -> result().
create(C, P) ->
    create(C, P, #{}).

-doc "Default encoding requests base64 and decodes float32; explicit formats, including null, bypass decoding.".
-spec create(openai:client(), params(), options()) -> result().
create(C, Params, Options) ->
    case
        openai_request:resource_params(Params, [input, model, dimensions, encoding_format, user])
    of
        {ok, #{<<"input">> := _, <<"model">> := _} = P} ->
            Format = maps:get(<<"encoding_format">>, P, undefined),
            Auto = Format =:= undefined orelse Format =:= omit,
            Body =
                case Auto of
                    true -> P#{<<"encoding_format">> => <<"base64">>};
                    false -> P
                end,
            case openai_request:resource_options(Body, Options, embedding_response) of
                {ok, O} ->
                    Mode =
                        case Auto of
                            true -> embedding_response;
                            false -> embedding_response_explicit
                        end,
                    Public = maps:get(response_mode, O),
                    Effective =
                        case Public of
                            {K, _} -> {K, Mode};
                            _ -> Mode
                        end,
                    openai:post(C, <<"/embeddings">>, O#{
                        response_mode := Effective, security => #{bearer_auth => true}
                    });
                Error ->
                    Error
            end;
        _ ->
            invalid()
    end.

-doc false.
-spec decode_response(map()) -> map().
decode_response(#{<<"data">> := [_ | _] = Data} = Root) ->
    try
        Root#{<<"data">> := [decode_item(I) || I <- Data]}
    catch
        _:_ -> throw(invalid_response)
    end;
decode_response(_) ->
    throw(invalid_response).

decode_item(#{<<"embedding">> := Encoded} = Item) when is_binary(Encoded) ->
    true = lists:all(
        fun(C) ->
            C < 128
        end,
        binary_to_list(Encoded)
    ),
    Bytes = base64:decode(base64_prefix(Encoded, 0, 0, [])),
    true = byte_size(Bytes) rem 4 =:= 0,
    Item#{<<"embedding">> := floats(Bytes)};
decode_item(#{<<"embedding">> := _} = Item) ->
    Item;
decode_item(_) ->
    throw(invalid_response).

%% Ignore non-alphabet ASCII bytes, but require complete final padding. Once
%% padding completes a quartet, trailing input is not part of the vector.
base64_prefix(<<>>, 0, _, Acc) ->
    list_to_binary(lists:reverse(Acc));
base64_prefix(<<>>, _, _, _) ->
    error(badarg);
base64_prefix(<<$=, Rest/binary>>, Position, Pads, Acc) ->
    case Position >= 2 andalso Position + Pads + 1 >= 4 of
        true -> list_to_binary(lists:reverse(lists:duplicate(4 - Position, $=) ++ Acc));
        false -> base64_prefix(Rest, Position, Pads + 1, Acc)
    end;
base64_prefix(<<Byte, Rest/binary>>, Position, _, Acc) when
    (Byte >= $A andalso Byte =< $Z) orelse (Byte >= $a andalso Byte =< $z) orelse
        (Byte >= $0 andalso Byte =< $9) orelse Byte =:= $+ orelse Byte =:= $/
->
    base64_prefix(Rest, (Position + 1) rem 4, 0, [Byte | Acc]);
base64_prefix(<<_, Rest/binary>>, Position, Pads, Acc) ->
    base64_prefix(Rest, Position, Pads, Acc).

floats(<<>>) ->
    [];
floats(<<Bits:32/native-unsigned, Rest/binary>>) ->
    Value =
        case {Bits band 16#7f800000, Bits band 16#007fffff, Bits band 16#80000000} of
            {16#7f800000, 0, 0} ->
                json_positive_infinity;
            {16#7f800000, 0, _} ->
                json_negative_infinity;
            {16#7f800000, _, _} ->
                json_nan;
            _ ->
                <<F:32/native-float>> = <<Bits:32/native-unsigned>>,
                F
        end,
    [Value | floats(Rest)].

invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid embedding parameters">>}}.
