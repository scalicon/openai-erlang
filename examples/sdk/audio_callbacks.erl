%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(audio_callbacks).

-moduledoc """
Synthetic application audio callbacks: pure PCM/WAV, no microphone, speaker, HTTP or native backend.

No cloud credentials are needed.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/audio_callbacks.erl").
3> audio_callbacks:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/audio_callbacks.erl").
audio_callbacks:run().
```

Example output:

````text
#{playback_frames => 1024,wav_bytes => 48}
````
""".

-export([run/0]).

-doc "Synthetic application audio callbacks: pure PCM/WAV, no microphone, speaker, HTTP or native backend.".
-spec run() -> #{wav_bytes := pos_integer(), playback_frames := pos_integer()}.
run() ->
    % Feed synthetic samples to the application driver without opening a speaker or
    % microphone.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{api_key => <<"fake-local-audio">>, trust_env => false}),
    Parent = self(),
    PlaybackTag = make_ref(),
    InputDriver = #{
        open => fun(_, _) ->
            Reference = make_ref(),
            put(Reference, fresh),
            {ok, Reference}
        end,
        read => fun(Reference, _, _) ->
            case get(Reference) of
                fresh ->
                    put(Reference, consumed),
                    {ok, <<-32768:16/little-signed, 32767:16/little-signed>>};
                consumed ->
                    eof
            end
        end,
        stop => fun(Reference) ->
            erase(Reference),
            ok
        end,
        await_closed => fun(_, 2000) -> ok end
    },
    PlayerDriver = #{
        open => fun(_, _) -> {ok, make_ref()} end,
        write => fun(_, Samples, _) ->
            Parent ! {PlaybackTag, byte_size(Samples) div 4},
            ok
        end,
        stop => fun(_) -> ok end,
        await_closed => fun(_, 2000) -> ok end
    },
    try
        {ok, Input} = openai_audio_input:new(Client, #{driver => InputDriver}),
        {ok, Player} = openai_audio_player:new(Client, #{driver => PlayerDriver}),
        try
            {ok, PCM} = openai_audio_input:record(Input, #{return_pcm => true}),
            {ok, {<<"audio.wav">>, WavBytes, <<"audio/wav">>}} = openai_audio_input:to_wav(PCM),
            ok = openai_audio_player:play(Player, PCM),
            receive
                {PlaybackTag, Frames} ->
                    #{wav_bytes => byte_size(WavBytes), playback_frames => Frames}
            end
        after
            {ok, #{status := closed}} = openai_audio_input:close(Input),
            {ok, #{status := closed}} = openai_audio_player:close(Player)
        end
    after
        ok = openai:close(Client)
    end.
