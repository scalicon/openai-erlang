# Realtime sessions

Connect a server-side Erlang process to a Realtime session over WSS. Apply the session instructions before submitting any user audio.

## Configure a session

The following function waits for the server's configuration event, runs your session callback and then closes the socket.

```erlang
with_session(Client, Run) ->
    {ok, Connection} = openai_realtime:connect(Client, #{model => <<"gpt-realtime">>}),
    try
        {ok, Created} = openai_realtime_connection:recv(Connection, 10000),
        #{<<"type">> := <<"session.created">>} = openai_response:to_map(Created),
        ok = openai_realtime_connection_session:update(Connection, #{
            session => #{
                type => <<"realtime">>,
                instructions => <<"Speak briefly.">>
            }
        }),
        {ok, Updated} = openai_realtime_connection:recv(Connection, 10000),
        #{<<"type">> := <<"session.updated">>} = openai_response:to_map(Updated),
        Run(Connection)
    after
        ok = openai_realtime_connection:close(Connection)
    end.
```

## Process events in the owner

For a first check pass `fun openai_realtime_connection:recv/1` only if another event is expected. For interactive use, send input from the callback and process audio and transcript events there. A send confirms local admission. Handle error events and interleaved traffic explicitly in a busy session. Receive timeouts are milliseconds. Reconnect is opt-in and does not replay input. TLS or authentication failures require investigation.

## Runnable examples

- [realtime.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/realtime/realtime.erl) — Run an interactive text session
- [speech.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/realtime/speech.erl) — Save streamed audio as a WAV file

## Related guides

- [Calls and client secrets](calls.md)
- [Transcription and translation](translation.md)
- [Live sessions](../live/overview.md)
- [API · Realtime raw WSS](../API.md#realtime-raw-wss)
- [HELPERS · WebSocket workflows](../HELPERS.md#websocket-workflows)
- [Transport](../TRANSPORT.md)
- [realtime_raw.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/realtime_raw.erl) — Local fixture
- [websocket_workflows.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/websocket_workflows.erl) — Local fixture

## Official documentation

- [Realtime](https://developers.openai.com/api/reference/resources/realtime)
- [Getting started with the Realtime API](https://developers.openai.com/api/docs/guides/realtime)
- [WebSockets](https://developers.openai.com/api/docs/guides/voice-websockets)
- [Realtime conversations](https://developers.openai.com/api/docs/guides/realtime-conversations)
