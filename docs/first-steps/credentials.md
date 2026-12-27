# Authentication

Use a project API key for requests from a trusted application server. Create it in the [OpenAI dashboard](https://platform.openai.com/api-keys) and give it only the permissions your application needs. Keep keys out of source control, client-side code and logs.

## Read a key from the environment

Set `OPENAI_API_KEY` before starting your application, as shown in the [Quickstart](quickstart.md#setup). When you omit `api_key`, the client reads that variable.

```erlang
{ok, Client} = openai:new(#{}).
```

Reuse the client for requests to the same project. When the application no longer needs it, call `openai:close(Client)`. Changing the environment does not rotate a key already read by a client.

## Pass an API key explicitly

If your application loads its own configuration, pass the key as a binary. Here the application reads the same environment variable itself. You can substitute a value from your secret store.

```erlang
ApiKey = list_to_binary(os:getenv("OPENAI_API_KEY")),
{ok, Client} = openai:new(#{api_key => ApiKey}).
```

An explicit key takes precedence over environment discovery. Both approaches use a fixed value for the lifetime of this client.

## Supply the key at request time

If your application rotates credentials, pass a zero-argument function that returns the current key as a binary. For example, this provider reads the node's environment on each invocation.

```erlang
KeyProvider = fun() -> list_to_binary(os:getenv("OPENAI_API_KEY")) end,
{ok, Client} = openai:new(#{api_key => KeyProvider}).
```

Choose one of these approaches. Creating the client does not invoke the callback or verify that the service accepts the key. Ensure the variable is set before using this provider. In a service, the function can read from your secret store instead.

## Runnable examples

- [mtls_httpx.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/mtls_httpx.erl) — List files with a client certificate and API key
- [x509_workload_identity.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/x509_workload_identity.erl) — Choose between key and certificate-based authentication

## Related guides

- [Responses overview](../responses/overview.md)
- [Client options](../API.md#openainew1)
- [Authentication contracts](../CONTRACTS.md#authentication)
- [api_key.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/api_key.erl) and [api_key_provider.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/api_key_provider.erl) — Local client setup without network requests

## Official documentation

- [API keys and service accounts](https://developers.openai.com/api/docs/guides/api-keys)
