# Speech and transcription

Convert a sentence to speech and transcribe the resulting clip. The first operation returns audio bytes. The second accepts a multipart file and returns a response containing text.

## Round-trip a short clip

```erlang
round_trip(Client) ->
    {ok, Wav} = openai_audio_speech:create(Client, #{
        model => <<"gpt-4o-mini-tts">>,
        voice => <<"coral">>,
        input => <<"Today is a wonderful day to build something.">>,
        response_format => <<"wav">>
    }),
    {ok, Transcript} = openai_audio_transcriptions:create(Client, #{
        model => <<"gpt-4o-transcribe">>,
        file => {<<"greeting.wav">>, Wav, <<"audio/wav">>}
    }),
    #{<<"text">> := Text} = openai_response:to_map(Transcript),
    {Wav, Text}.
```

## Use a recording instead

To transcribe an existing WAV file, replace the first call with a file read. Match the filename and media type to the recording. Transcription can change punctuation and capitalization. Disclose that the voice is AI-generated when playing synthetic speech to users.

## Runnable examples

- [synthesize.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/synthesize.erl) — Save speech.wav
- [speech_to_text.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/speech_to_text.erl) — Transcribe speech.wav or another recording

## Related guides

- [Custom voices](voices.md)
- [Audio callbacks](audio-callbacks.md)
- [Realtime sessions](../realtime/overview.md)
- [API · Media resources](../API.md#media-resources)
- [CONTRACTS · Multipart sources and replay](../CONTRACTS.md#multipart-sources-and-replay)
- [audio_media.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/audio_media.erl) — Local fixture

## Official documentation

- [Audio and voice](https://developers.openai.com/api/docs/guides/audio)
- [Text to speech](https://developers.openai.com/api/docs/guides/text-to-speech)
- [File transcription](https://developers.openai.com/api/docs/guides/speech-to-text)
- [Audio in Chat Completions](https://developers.openai.com/api/docs/guides/audio-chat-completions)
