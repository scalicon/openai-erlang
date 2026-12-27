# Calls and client secrets

Use your backend to exchange a WebRTC offer for an answer. Keep the project key on the backend. The application that created the offer manages the peer connection and audio tracks.

## Exchange SDP

Pass the browser's SDP offer as a binary. Forward the returned SDP bytes to the same peer for its remote description.

```erlang
answer_offer(Client, Offer) ->
    {ok, Answer} = openai_realtime_calls:create(Client, #{
        sdp => Offer,
        session => #{
            type => <<"realtime">>,
            model => <<"gpt-realtime">>
        }
    }),
    Answer.
```

## Choose the authentication flow

For a direct connection, authenticate the browser user and check their session entitlement first. Run this function only inside the authorized backend handler. Bind `Reply` to that user's HTTPS response with `Cache-Control: no-store` and disable response logging.

```erlang
issue_credential(Client, Reply) ->
    {ok, Created} = openai_realtime_client_secrets:create(Client, #{
        expires_after => #{
            anchor => <<"created_at">>,
            seconds => 60
        },
        session => #{
            type => <<"realtime">>,
            model => <<"gpt-realtime">>
        }
    }),
    Credential = openai_response:to_map(Created),
    Reply(maps:with([<<"value">>, <<"expires_at">>], Credential)).
```

```text
Browser  -- authenticated request --> Erlang backend -- project key --> OpenAI
Browser  <-- short-lived credential -- Erlang backend <-- client secret -- OpenAI
Browser  <---------------- SDP offer / answer over HTTPS ----------------> OpenAI
Browser  <----------------------- WebRTC media --------------------------> OpenAI
```

Use the returned value as a bearer token for the browser's SDP exchange before it expires. The expiry limits new connections. Do not also submit that offer through `answer_offer/2`. The browser handles WebRTC and audio devices. This SDK provides the server API without a WebRTC stack or native audio driver. For inbound SIP calls, verify the incoming webhook before accepting or rejecting a call.

## Related guides

- [Realtime sessions](overview.md)
- [Verify and unwrap](../webhooks/verify-and-unwrap.md)
- [API · Typed WebSocket protocols](../API.md#typed-websocket-protocols)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)

## Official documentation

- [WebRTC](https://developers.openai.com/api/docs/guides/voice-webrtc)
- [Telephony and SIP](https://developers.openai.com/api/docs/guides/voice-sip)
- [Server-side controls](https://developers.openai.com/api/docs/guides/voice-server-controls)
