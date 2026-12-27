# Retries and timeouts

Set a latency budget for a whole operation and shorter limits for individual phases. This matters when the SDK has to wait for capacity or retry a transient error.

## Bound a read

Derive a client for an interactive request. The phase timeout and total budget below are in milliseconds.

```erlang
lookup(Client, Model) ->
    {ok, Interactive} = openai:with_options(Client, #{
        max_retries => 1,
        timeout => 3000,
        total_timeout_ms => 5000
    }),
    openai_models:retrieve(Interactive, Model).
```

## Interpret the limits

One retry allows at most two attempts. The total deadline includes waiting and backoff, so the second attempt may never start. A scalar timeout sets pool, connect, write and read limits. `null` disables a limit and `undefined` inherits it. Use `max_retries => 0` when another layer owns the retry policy. Do not close the derived client independently because the original uses the same HTTP context.

## Retrying operations with side effects

The default client can retry a POST up to twice. A lost response can mean the server already completed the operation. Disable retries for a request when repeating it could create a duplicate resource, run work twice or invalidate a credential.

```erlang
submit_batch(Client, FileId) ->
    openai_batches:create(
        Client,
        #{
            input_file_id => FileId,
            endpoint => <<"/v1/responses">>,
            completion_window => <<"24h">>
        },
        #{max_retries => 0}
    ).
```

After an uncertain result, reconcile the job against existing batches using the saved input file ID and submission details before resubmitting. Where the service supports an idempotency key, persist one per logical operation and reuse it with the same payload within the documented window. See [environment creation](../agents/environments.md#prepare-a-sandbox-and-run-a-report) and [webhook rotation](../webhooks/subscriptions.md#rotate-without-losing-deliveries).

## Runnable examples

- [retries.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/retries.erl) — Observe two retries and a final summary offline
- [offline_transport.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/offline_transport.erl) — Inspect the adapter that supplies the retry responses

## Related guides

- [Error handling](errors.md)
- [Rate limits](rate-limits.md)
- [API · Error values](../API.md#error-values)
- [CONTRACTS · Timeouts and retries](../CONTRACTS.md#timeouts-and-retries)
- [Transport](../TRANSPORT.md)
- [public_requests.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/public_requests.erl) — Local concurrent requests with retries disabled

## Official documentation

- [Error codes](https://developers.openai.com/api/docs/guides/error-codes)
