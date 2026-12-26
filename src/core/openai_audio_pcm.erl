%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_pcm).

-moduledoc "Pure little-endian PCM/WAV conversions; never opens a file, device or native backend.".

-export([validate/1, wav/1, float32/1, frame_bytes/1]).

-export_type([pcm/0, format/0]).

-doc "PCM sample representation, channel count and sample rate.".
-type format() :: #{
    dtype := int8 | uint8 | int16 | int32 | float32,
    channels := pos_integer(),
    sample_rate := pos_integer()
}.

-doc "Interleaved sample bytes together with the format needed to interpret complete frames.".
-type pcm() :: #{
    data := binary(),
    dtype := int8 | uint8 | int16 | int32 | float32,
    channels := pos_integer(),
    sample_rate => pos_integer()
}.

-doc "Validate aligned samples and reject nonfinite floating-point values.".
-spec validate(term()) -> boolean().
validate(#{data := Bytes, dtype := DType, channels := Channels} = PCM) ->
    is_binary(Bytes) andalso lists:member(DType, [int8, uint8, int16, int32, float32]) andalso
        is_integer(Channels) andalso Channels > 0 andalso Channels =< 65535 andalso
        is_integer(maps:get(sample_rate, PCM, 24000)) andalso maps:get(sample_rate, PCM, 24000) > 0 andalso
        byte_size(Bytes) rem frame_bytes(PCM) =:= 0 andalso
        (DType =/= float32 orelse finite_float32(Bytes));
validate(_) ->
    false.

%% IEEE754 NaN and both infinities have an all-ones exponent. Inspect words
%% directly: no float/sample list or converted output is allocated.
-spec finite_float32(binary()) -> boolean().
finite_float32(<<>>) ->
    true;
finite_float32(<<Bits:32/little-unsigned, Rest/binary>>) ->
    Bits band 16#7f800000 =/= 16#7f800000 andalso finite_float32(Rest);
finite_float32(_) ->
    false.

-doc "Compute the byte width of one interleaved frame.".
-spec frame_bytes(map()) -> pos_integer().
frame_bytes(#{dtype := DType, channels := Channels}) ->
    Channels *
        case DType of
            int8 -> 1;
            uint8 -> 1;
            int16 -> 2;
            int32 -> 4;
            float32 -> 4
        end.

-doc "Encode PCM samples with a WAV container header.".
-spec wav(pcm()) -> {ok, {binary(), binary(), binary()}} | {error, openai:error()}.
wav(PCM) ->
    case validate(PCM) of
        false ->
            failure(invalid_argument);
        true ->
            try
                #{data := Bytes, dtype := DType, channels := Channels} = PCM,
                {Payload, Width} =
                    case DType of
                        float32 ->
                            {
                                iolist_to_binary([
                                    begin
                                        Clipped = max(-1.0, min(1.0, Sample)),
                                        <<Rounded:32/little-float>> = <<
                                            (Clipped * 32767.0):32/little-float
                                        >>,
                                        <<(trunc(Rounded)):16/little-signed>>
                                    end
                                 || <<Sample:32/little-float>> <= Bytes
                                ]),
                                2
                            };
                        int8 ->
                            {<<<<(Sample + 128)>> || <<Sample:8/signed>> <= Bytes>>, 1};
                        _ ->
                            {Bytes, frame_bytes(PCM) div Channels}
                    end,
                Rate = maps:get(sample_rate, PCM, 24000),
                Size = byte_size(Payload),
                Align = Channels * Width,
                ByteRate = Rate * Align,
                true =
                    Size + 36 =< 16#ffffffff andalso Rate =< 16#ffffffff andalso
                        ByteRate =< 16#ffffffff andalso Align =< 65535,
                Wav =
                    <<"RIFF", (Size + 36):32/little, "WAVEfmt ", 16:32/little, 1:16/little,
                        Channels:16/little, Rate:32/little, ByteRate:32/little, Align:16/little,
                        (Width * 8):16/little, "data", Size:32/little, Payload/binary>>,
                {ok, {<<"audio.wav">>, Wav, <<"audio/wav">>}}
            catch
                error:_ -> failure(invalid_argument)
            end
    end.

-doc "Check floating-point samples without allocating a list of the entire recording.".
-spec float32(pcm()) -> {ok, pcm()} | {error, openai:error()}.
float32(PCM) ->
    case validate(PCM) of
        false ->
            failure(invalid_argument);
        true ->
            case PCM of
                #{dtype := float32} ->
                    {ok, PCM};
                #{dtype := int16, data := Bytes} ->
                    %% Match pinned NumPy float32/32767, including -32768:
                    %% approximately -1.000030517578125; do not clip it to -1.
                    {ok, PCM#{
                        dtype := float32,
                        data := <<
                            <<(Sample / 32767.0):32/little-float>>
                         || <<Sample:16/little-signed>> <= Bytes
                        >>
                    }};
                _ ->
                    failure(invalid_argument)
            end
    end.

%% Reject malformed audio without returning sample data.
-spec failure(invalid_argument) -> {error, #{kind := invalid_argument, message := <<_:264>>}}.
failure(Kind) -> {error, #{kind => Kind, message => <<"Invalid or unsupported PCM format">>}}.
