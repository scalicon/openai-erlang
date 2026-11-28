%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(audio_media).

-export([run/2]).

-doc "Local fixture example; uses a fake key and never creates a custom voice.".
-spec run(binary(), file:filename_all()) -> ok.
run(Base, CA) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, C} = openai:new(#{
        api_key => <<"fake-capture-key">>,
        base_url => Base,
        tls => #{cacertfile => unicode:characters_to_binary(CA)},
        trust_env => false,
        max_retries => 0
    }),
    try
        {ok, Raw} = openai_audio_speech:create(
            C, #{model => <<"fixture">>, input => <<"Hello">>, voice => <<"coral">>}, #{
                response_mode => {raw, binary}
            }
        ),
        {ok, Audio} = openai_response:parse(Raw),
        {ok, Audio} = openai_response:parse(Raw),
        io:format("Speech bytes ~p; metadata ~p~n", [
            byte_size(Audio), openai_response:metadata(Raw)
        ]),
        {ok, B} = openai_audio_transcriptions:create(
            C, #{file => {<<"hello.wav">>, Audio, <<"audio/wav">>}, model => <<"fixture">>}, #{
                response_mode => {body, transcription}
            }
        ),
        try
            {ok, R} = openai_body:parse(B),
            io:format("Transcript ~p~n", [openai_response:to_map(R)])
        after
            ok = openai_body:release(B)
        end
    after
        ok = openai:close(C)
    end.
