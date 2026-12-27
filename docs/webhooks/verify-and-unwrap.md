# Verify and unwrap

Use the exact request body delivered by the webhook sender. Parsing and re-encoding JSON can change whitespace or key order and invalidate the signature.

## Authenticate before dispatch

Create the client with the endpoint's `webhook_secret`. Pass the original bytes and request headers, including the webhook ID, timestamp and signature.

```erlang
receive_event(Client, Bytes, Headers) ->
    case openai_webhooks:unwrap(Client, Bytes, Headers) of
        {ok, Response} ->
            Event = openai_response:to_map(Response),
            case Event of
                #{<<"type">> := <<"response.completed">>, <<"data">> := Data} ->
                    {completed, Data};
                _ ->
                    {other, Event}
            end;
        {error, _} = Error ->
            Error
    end.
```

## Acknowledge safely

Reject invalid signatures. A signed but malformed payload can still fail decoding. Deduplicate authenticated deliveries by webhook ID, durably enqueue accepted work and return a successful HTTP status promptly. Acknowledge duplicates without repeating side effects. Use `verify_signature/3` if your application handles decoding itself.

## Related guides

- [Subscriptions and rotation](subscriptions.md)
- [Error handling](../production/errors.md)
- [API · Webhooks](../API.md#webhooks)
- [HELPERS · Webhook unwrap](../HELPERS.md#webhook-unwrap)
- [webhook_signature.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/webhook_signature.erl)

## Official documentation

- [Webhooks](https://developers.openai.com/api/docs/guides/webhooks)
