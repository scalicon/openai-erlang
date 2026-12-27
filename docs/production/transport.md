# Secure transport

For isolated local inference, see [Ollama](../integrations/ollama.md). Explicit HTTP sends all headers and content in cleartext. Keep the listener on loopback or an isolated network and use a dedicated client with a placeholder key. A Docker service name reaches a different container. `localhost` reaches the caller's own network namespace.

For an HTTPS endpoint signed by a private authority, trust its CA explicitly. Keep hostname verification enabled and use a credential intended for that destination.

## Connect directly to a trusted endpoint

Pass the full API prefix, a gateway credential and a path to the CA bundle. The endpoint must implement the Models API for this check.

```erlang
check_endpoint(BaseUrl, Key, CaFile) ->
    {ok, Client} = openai:new(#{
        base_url => BaseUrl,
        api_key => Key,
        tls => #{cacertfile => CaFile},
        trust_env => false,
        follow_redirects => false
    }),
    try
        {ok, Models} = openai_models:list(Client),
        openai_page:items(Models)
    after
        ok = openai:close(Client)
    end.
```

## Separate proxy and target trust

Use an HTTPS target even on a private network. `trust_env => false` disables environment discovery. Explicit `proxy => null` selects a direct route. When using HTTP CONNECT, a plaintext proxy leg exposes the destination and proxy credentials. Target headers and content travel inside the verified TLS tunnel. Configure proxy trust separately from target trust. SOCKS is unsupported. The Bifrost example disables model listing, so test that gateway with Chat instead.

## Related guides

- [Connection management](connections.md)
- [Error handling](errors.md)
- [API · TLS, proxy and redirects](../API.md#tls-proxy-and-redirects)
- [CONTRACTS · Requests, URLs and transport security](../CONTRACTS.md#requests-urls-and-transport-security)
- [Transport](../TRANSPORT.md)
- [public_requests.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/public_requests.erl)

## Official documentation

- [Mutual TLS](https://developers.openai.com/api/docs/guides/mutual-tls)
