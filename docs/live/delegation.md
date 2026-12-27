# Delegation and sideband

With client delegation, the voice session can ask your backend for information while the caller continues speaking. Attach a sideband socket to an existing Live session configured for client delegation.

## Report a lookup result

Keep the session ID and the delegation ID separate. Obtain the latter from `delegation.id` in the corresponding `session.delegation.created` event. Pass only an authorized, user-safe result as `Summary`.

```erlang
report_lookup(Client, SessionId, DelegationId, Summary) ->
    {ok, Socket} = openai_live_sideband:connect(Client, #{session_id => SessionId}),
    try
        EventId = binary:encode_hex(crypto:strong_rand_bytes(12)),
        ok = openai_live_sideband_connection_session_commentary:append(Socket, #{
            event_id => EventId,
            delegation_id => DelegationId,
            content => Summary
        }),
        await_commentary(Socket, EventId, erlang:monotonic_time(millisecond) + 10000)
    after
        ok = openai_live_sideband_connection:close(Socket)
    end.

await_commentary(Socket, Id, Deadline) ->
    Left = Deadline - erlang:monotonic_time(millisecond),
    case Left > 0 andalso openai_live_sideband_connection:recv(Socket, Left) of
        false ->
            {error, timeout};
        {error, _} = Error ->
            Error;
        {ok, Event} ->
            case openai_response:to_map(Event) of
                #{<<"type">> := <<"session.commentary.appended">>, <<"client_event_id">> := Id} ->
                    ok;
                #{<<"type">> := <<"error">>} ->
                    {error, rejected};
                #{<<"type">> := <<"session.closed">>} ->
                    {error, closed};
                _ ->
                    await_commentary(Socket, Id, Deadline)
            end
    end.
```

## Correlate the acknowledgement

`delegation_id` identifies the work. The acknowledgement echoes the command's `event_id` in `client_event_id`. Acceptance into the timeline does not guarantee particular words or completed playback. This single-command listener ignores unrelated updates. In a shared handler, dispatch those updates to their owners. A timeout leaves acceptance unknown. Do not resend automatically.

## Related guides

- [Live sessions](overview.md)
- [Decisions](../agents/decisions.md)
- [API · Typed WebSocket protocols](../API.md#typed-websocket-protocols)
- [HELPERS · WebSocket workflows](../HELPERS.md#websocket-workflows)

## Official documentation

- [Delegation and tools in GPT-Live](https://developers.openai.com/api/docs/guides/live-delegation)
