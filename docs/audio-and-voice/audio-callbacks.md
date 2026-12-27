# Audio callbacks

Send speech to a playback driver owned by your application. The SDK handles audio input formats and driver lifecycle. It does not open a native speaker or microphone on its own.

## Play a borrowed HTTP body

Pass a driver with `open`, `write`, `stop` and `await_closed` callbacks. Request PCM explicitly so the driver receives the expected format.

```erlang
speak(Client, Driver) ->
    {ok, Player} = openai_audio_player:new(Client, #{driver => Driver}),
    try
        {ok, Body} = openai_audio_speech:create(
            Client,
            #{
                model => <<"gpt-4o-mini-tts">>,
                input => <<"Ready to begin.">>,
                voice => <<"coral">>,
                response_format => <<"pcm">>
            },
            #{response_mode => {body, binary}}
        ),
        try
            openai_audio_player:play(Player, Body)
        after
            ok = openai_body:release(Body)
        end
    after
        {ok, _} = openai_audio_player:close(Player)
    end.
```

## Respect backpressure

Playback materializes this body. For a sequence of PCM chunks use `play_stream/3` with a bounded source. A driver should acknowledge writes only when it can accept the next chunk. Cancel active playback explicitly before closing if it should stop immediately. The owner still releases the borrowed Body, including after cancellation.

## Related guides

- [Speech and transcription](speech.md)
- [Lazy bodies and cleanup](../sdk/bodies.md)
- [API · Audio application drivers](../API.md#audio-application-drivers)
- [CONTRACTS · Bytes, decoding and limits](../CONTRACTS.md#bytes-decoding-and-limits)
- [audio_callbacks.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/audio_callbacks.erl)
- [audio_http_sources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/audio_http_sources.erl)

## Official documentation

- [Audio and voice](https://developers.openai.com/api/docs/guides/audio)
