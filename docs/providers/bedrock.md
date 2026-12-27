# Amazon Bedrock

Choose an AWS region and a model available through the endpoint you intend to use. The provider handles authentication while the resource call keeps the Responses request shape.

## Use a Bedrock bearer token

Pass a Bedrock API key as a binary and the model ID accepted by Mantle in your region.

```erlang
ask(Region, Key, Model, Prompt) ->
    {ok, Provider} = openai_providers:bedrock(#{
        endpoint => mantle,
        region => Region,
        api_key => Key
    }),
    {ok, Client} = openai:new(#{provider => Provider}),
    try
        {ok, Reply} = openai_responses:create(Client, #{
            model => Model,
            input => Prompt
        }),
        openai_response:output_text(Reply)
    after
        ok = openai:close(Client)
    end.
```

## Use signed requests instead

For SigV4 supply the region and a credential provider returning `access_key_id`, `secret_access_key` and, for temporary credentials, `session_token`. Keep bearer credentials out of this configuration. The legacy `openai_bedrock` client uses a different option set. Executable credentials are unsupported. Verify endpoint-specific model and tool availability before switching between Mantle and Runtime.

## Runnable examples

- [bedrock.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/bedrock.erl) — Send a Responses request through Mantle
- [bedrock_runtime.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/bedrock_runtime.erl) — Use Chat Completions through Bedrock Runtime

## Related guides

- [Workload identity](workload.md)
- [Google Cloud](vertex.md)
- [API · HTTP providers](../API.md#http-providers)
- [CONTRACTS · Authentication](../CONTRACTS.md#authentication)
- [providers.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/providers.erl) — Local fixture

## Official documentation

- [OpenAI on Amazon Bedrock](https://developers.openai.com/api/docs/guides/amazon-bedrock)
