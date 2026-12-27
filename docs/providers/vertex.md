# Google Cloud

Use the Google Cloud project that has access to the selected model. Let the application refresh Google access tokens and supply the current token to the SDK.

## Call the global endpoint

Pass the project ID as a binary and a zero-argument callback that returns the raw access token without the Bearer prefix.

```erlang
ask(Project, TokenProvider, Model, Prompt) ->
    {ok, Provider} = openai_providers:vertex(#{
        project => Project,
        location => <<"global">>,
        token_provider => TokenProvider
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

## Decide who refreshes credentials

The callback runs once per attempt. Cache tokens only within their validity period. As an alternative, the SDK can refresh supported Google credential descriptors. An explicitly shared Google Auth handle belongs to its creator and must outlive borrowing clients. A Google access token for Vertex and a subject token for OpenAI federation serve different audiences.

## Related guides

- [Workload identity](workload.md)
- [Amazon Bedrock](bedrock.md)
- [API · HTTP providers](../API.md#http-providers)
- [CONTRACTS · Authentication](../CONTRACTS.md#authentication)
- [providers.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/providers.erl)

## Official documentation

- [OpenAI on Google Cloud](https://developers.openai.com/api/docs/guides/google-cloud)
