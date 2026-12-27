# Transcription and translation

A transcription represents speech in the input language. For translated speech, open the translation WebSocket and set the desired output language.

## Start a Spanish translation

Pass mono 24 kHz PCM16 speech and a supported input transcription model. The callback accepts decoded PCM bytes and must return `ok` promptly. This sample captures the first useful fragments of both transcripts and one or more audio chunks.

```erlang
translate(Client, Pcm, Transcriber, Play) ->
    {ok, Socket} = openai_realtime_translations:connect(Client, #{
        model => <<"gpt-realtime-translate">>
    }),
    try
        ok = translation_event(Socket, <<"session.created">>),
        Audio = #{
            input => #{transcription => #{model => Transcriber}},
            output => #{language => <<"es">>}
        },
        ok = openai_translations_connection_session:update(Socket, #{
            session => #{audio => Audio}
        }),
        ok = translation_event(Socket, <<"session.updated">>),
        ok = openai_translations_connection_session_input_audio_buffer:append(
            Socket, #{audio => base64:encode(Pcm)}
        ),
        collect(Socket, Play, erlang:monotonic_time(millisecond) + 10000, <<>>, <<>>, false)
    after
        ok = openai_realtime_translations_connection:close(Socket)
    end.

translation_event(Socket, Type) ->
    {ok, Event} = openai_realtime_translations_connection:recv(Socket, 10000),
    #{<<"type">> := Type} = openai_response:to_map(Event),
    ok.

collect(_, _, _, Source, Spanish, true) when Source /= <<>>, Spanish /= <<>> ->
    {ok, Source, Spanish};
collect(Socket, Play, Deadline, Source, Spanish, Played) ->
    Left = Deadline - erlang:monotonic_time(millisecond),
    case Left > 0 andalso openai_realtime_translations_connection:recv(Socket, Left) of
        false ->
            {error, timeout};
        {error, _} = Error ->
            Error;
        {ok, Event} ->
            case openai_response:to_map(Event) of
                #{<<"type">> := <<"session.input_transcript.delta">>, <<"delta">> := Text} ->
                    collect(
                        Socket, Play, Deadline, <<Source/binary, Text/binary>>, Spanish, Played
                    );
                #{<<"type">> := <<"session.output_transcript.delta">>, <<"delta">> := Text} ->
                    collect(
                        Socket, Play, Deadline, Source, <<Spanish/binary, Text/binary>>, Played
                    );
                #{<<"type">> := <<"session.output_audio.delta">>, <<"delta">> := Audio} ->
                    ok = Play(base64:decode(Audio)),
                    collect(Socket, Play, Deadline, Source, Spanish, true);
                #{<<"type">> := <<"error">>} ->
                    {error, translation_failed};
                #{<<"type">> := <<"session.closed">>} ->
                    {error, closed};
                _ ->
                    collect(Socket, Play, Deadline, Source, Spanish, Played)
            end
    end.
```

## Separate input and output

The setup waits are individually bounded. After sending speech, all receives share ten seconds. A short clip can time out without producing all three outputs. For continuous use feed audio at capture speed and process deltas in order. There is no output-audio-done event here. Transcript fragments are independent of audio playback.

## Related guides

- [Speech and transcription](../audio-and-voice/speech.md)
- [Realtime sessions](overview.md)
- [API · Typed WebSocket protocols](../API.md#typed-websocket-protocols)
- [HELPERS · WebSocket workflows](../HELPERS.md#websocket-workflows)

## Official documentation

- [Realtime transcription](https://developers.openai.com/api/docs/guides/realtime-transcription)
- [Realtime translation](https://developers.openai.com/api/docs/guides/realtime-translation)
