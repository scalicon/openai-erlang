%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(audio_media).

-export([run/2]).

-doc "Local fixture example; uses a fake key and never creates a custom voice.".
-spec run(binary(), file:filename_all()) -> ok.
run(Base, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-capture-key">>,
        base_url => Base,
        tls => #{cacertfile => unicode:characters_to_binary(CAFile)},
        trust_env => false,
        max_retries => 0
    }),
    try
        {ok, RawResponse} = openai_audio_speech:create(
            Client, #{model => <<"fixture">>, input => <<"Hello">>, voice => <<"coral">>}, #{
                response_mode => {raw, binary}
            }
        ),
        {ok, AudioBytes} = openai_response:parse(RawResponse),
        {ok, AudioBytes} = openai_response:parse(RawResponse),
        io:format("Speech bytes ~p; metadata ~p~n", [
            byte_size(AudioBytes), openai_response:metadata(RawResponse)
        ]),
        {ok, TranscriptionBody} = openai_audio_transcriptions:create(
            Client,
            #{file => {<<"hello.wav">>, AudioBytes, <<"audio/wav">>}, model => <<"fixture">>},
            #{
                response_mode => {body, transcription}
            }
        ),
        try
            {ok, TranscriptionResponse} = openai_body:parse(TranscriptionBody),
            io:format("Transcript ~p~n", [openai_response:to_map(TranscriptionResponse)])
        after
            ok = openai_body:release(TranscriptionBody)
        end
    after
        ok = openai:close(Client)
    end.
