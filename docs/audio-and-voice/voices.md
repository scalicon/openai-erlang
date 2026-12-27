# Custom voices

Creating a custom voice from a sample requires access to custom voices and permission from the speaker. Collect the prescribed consent recording and a separate voice sample. Check the official recording requirements before uploading either.

## Register consent, then create the voice

Use two WAV binaries. Keep the returned consent ID before starting the second operation so you can manage it even if voice creation fails.

```erlang
register_consent(Client, Recording) ->
    {ok, Consent} = openai_audio_voice_consents:create(Client, #{
        name => <<"Narrator authorization">>,
        language => <<"en">>,
        recording => {<<"consent.wav">>, Recording, <<"audio/wav">>}
    }),
    maps:get(<<"id">>, openai_response:to_map(Consent)).

create_voice(Client, ConsentId, Sample) ->
    {ok, Voice} = openai_audio_voices:create(Client, #{
        name => <<"Narrator">>,
        consent => ConsentId,
        audio_sample => {<<"sample.wav">>, Sample, <<"audio/wav">>}
    }),
    maps:get(<<"id">>, openai_response:to_map(Voice)).
```

## Manage the two resources

Use the voice ID when selecting the custom voice on a supported endpoint. Keep consent records separate from playback configuration. To retire a disposable voice, delete it with `openai_audio_voices:delete/2` and manage the consent through `openai_audio_voice_consents` according to your retention policy. Never log recordings.

## Related guides

- [Speech and transcription](speech.md)
- [API · Media resources](../API.md#media-resources)
- [CONTRACTS · Resource-specific behavior](../CONTRACTS.md#resource-specific-behavior)

## Official documentation

- [Custom voices](https://developers.openai.com/api/docs/guides/custom-voices)
