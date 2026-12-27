# Connection management

Share one client between request handlers that use the same connection policy. Limit concurrent requests separately from the number of connection entries and the number retained while idle.

## Give a worker pool a bounded waiting queue

```erlang
with_pool(Run) ->
    {ok, Client} = openai:new(#{
        transport_limits => #{
            max_requests => 16,
            max_connections => 12,
            max_idle_connections => 4,
            keepalive_expiry_ms => 30000,
            pool_wait => true,
            max_waiters => 32
        },
        timeout => 5000
    }),
    try
        Run(Client)
    after
        ok = openai:close(Client)
    end.
```

## Release capacity predictably

Have `Run` wait for its workers and close streams and bodies before returning. By default a context admits eight ordinary requests and tracks eight connection entries without a queue. Immediate exhaustion returns `capacity_exceeded`. With waiting enabled, the pool and total deadlines still apply. Configure limits at creation. Copies share them and cannot replace them.

## Related guides

- [Secure transport](transport.md)
- [Lazy bodies and cleanup](../sdk/bodies.md)
- [API](../API.md#options)
- [CONTRACTS](../CONTRACTS.md#http-context-capacity)

## Official documentation

- [Production best practices](https://developers.openai.com/api/docs/guides/production-best-practices)
