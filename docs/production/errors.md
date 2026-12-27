# Error handling

Separate failures your application can handle locally from failures that require a service response. Keep the request ID when one is available so you can correlate failures without recording headers or prompts.

## Look up a model

```erlang
lookup(Client, Model) ->
    case openai_models:retrieve(Client, Model) of
        {ok, Response} ->
            {ok, openai_response:to_map(Response)};
        {error, #{kind := invalid_argument}} ->
            {error, check_input};
        {error, #{kind := rate_limit} = Error} ->
            {defer, maps:get(request_id, Error, undefined)};
        {error, #{kind := Kind} = Error} ->
            {error, Kind, maps:get(status, Error, undefined),
                maps:get(request_id, Error, undefined)}
    end.
```

## Choose a recovery action

Fix malformed inputs before sending again. Check credentials and project permissions for authentication or authorization failures. For rate limiting defer work within a bounded policy. A local transport failure may have no HTTP status or request ID. After an ambiguous failure of a write, check the remote outcome before submitting again.

## Runnable examples

- [operation_outcomes.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/operation_outcomes.erl) — Distinguish fresh calls from retry attempts offline
- [stream_outcomes.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/stream_outcomes.erl) — Check whether a stream completed

## Related guides

- [Retries and timeouts](retries.md)
- [Authentication](../first-steps/credentials.md)
- [API · Error values](../API.md#error-values)
- [CONTRACTS · Timeouts and retries](../CONTRACTS.md#timeouts-and-retries)
- [Transport](../TRANSPORT.md)
- [public_requests.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/public_requests.erl) — Local fixture

## Official documentation

- [Error codes](https://developers.openai.com/api/docs/guides/error-codes)
