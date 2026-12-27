# Live sessions

Use a Live session for a spoken conversation that can continue while a backend handles delegated work. Live has its own protocol and session startup sequence, distinct from Realtime.

## Send the first audio chunk

Pass an enabled Live model and raw 24 kHz mono PCM16 bytes. Start the session on the socket before appending audio.

```erlang
start_voice(Client, Model, Pcm, Listen) ->
    {ok, Socket} = openai_live:connect(Client, #{}),
    try
        ok = openai_live_connection_session:start(Socket, #{
            session => #{
                model => Model,
                audio => #{
                    format => #{
                        type => <<"audio/pcm">>,
                        rate => 24000
                    }
                },
                instructions => <<"Respond briefly and naturally.">>
            }
        }),
        {ok, Started} = openai_live_connection:recv(Socket, 10000),
        #{<<"type">> := <<"session.started">>} = openai_response:to_map(Started),
        ok = openai_live_connection_session_input_audio:append(
            Socket, #{audio => base64:encode(Pcm)}
        ),
        Listen(Socket)
    after
        ok = openai_live_connection:close(Socket)
    end.
```

## Keep listening while speaking

Pass a callback such as `fun(Socket) -> openai_live_connection:recv(Socket, 10000) end` to inspect one event. For duplex use, handle transcript, output audio and delegation events while continuing to supply input. Treat a server error or session closure as a distinct outcome. Use the session close event for graceful protocol shutdown before releasing the connection.

## Runnable examples

- [audio_transcript.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/live/audio_transcript.erl) — Transcribe realtime.wav and group spoken segments
- [speech.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/realtime/speech.erl) — Generate the input recording with Realtime

## Related guides

- [Delegation and sideband](delegation.md)
- [Realtime sessions](../realtime/overview.md)
- [API · Typed WebSocket protocols](../API.md#typed-websocket-protocols)
- [HELPERS · WebSocket workflows](../HELPERS.md#websocket-workflows)
- [websocket_workflows.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/websocket_workflows.erl) — Local fixture

## Official documentation

- [Getting started with GPT-Live](https://developers.openai.com/api/docs/guides/live)
- [Managing GPT-Live sessions](https://developers.openai.com/api/docs/guides/live-conversations)
- [Prompting GPT-Live](https://developers.openai.com/api/docs/guides/live-prompting)
