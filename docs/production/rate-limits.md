# Rate limits

Use a shared retry allowance when several requests need to finish within the same job. A 429 can consume that allowance even if the next request has its own timeout.

## Bound rate-limit waits

```erlang
lookup(Client, Model) ->
    {ok, Limited} = openai:rate_limit_retry_budget(Client, 2000, #{}),
    case openai_models:retrieve(Limited, Model) of
        {ok, Reply} ->
            #{headers := Headers} = openai_response:metadata(Reply),
            Remaining = proplists:get_value(<<"x-ratelimit-remaining-requests">>, Headers),
            {ok, openai_response:to_map(Reply), Remaining};
        {error, #{kind := rate_limit}} ->
            {error, defer_work};
        {error, _} = Error ->
            Error
    end.
```

## Apply the budget to a job

Derive the client once at the start of the job and reuse it. The monotonic budget starts at derivation. A zero budget still permits the first request. This setting does not increase retry counts or replace a total deadline. The header value can be absent and represents a server observation, not reserved capacity. Reduce concurrency rather than continuously resubmitting rejected work.

## Related guides

- [Retries and timeouts](retries.md)
- [Connection management](connections.md)
- [API · Error values](../API.md#error-values)
- [CONTRACTS · Timeouts and retries](../CONTRACTS.md#timeouts-and-retries)
- [Transport](../TRANSPORT.md)

## Official documentation

- [Rate limits](https://developers.openai.com/api/docs/guides/rate-limits)
