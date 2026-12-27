# Legacy Completions

> [!WARNING]
> Legacy Completions is deprecated. Keep it for existing prompt-based applications or compatible providers. For new OpenAI applications use Responses. Chat Completions is a separate API.

## Read the continuation of a prompt

Supply a model ID that your provider still supports for this endpoint.

```erlang
continue_prompt(Client, Model) ->
    {ok, Reply} = openai_completions:create(Client, #{
        model => Model,
        prompt => <<"Once upon a time">>,
        max_tokens => 32
    }),
    #{<<"choices">> := [#{<<"text">> := Text} | _]} = openai_response:to_map(Reply),
    Text.
```

## Migrate the caller

The legacy endpoint returns choice text. When moving to Responses, pass the prompt as input and extract output text with the Responses helper. Test stop conditions and output limits separately. The SDK does not redirect calls. The compiler may flag use of this deprecated function.

## Related guides

- [Chat Completions overview](../chat-completions/overview.md)
- [Responses overview](../responses/overview.md)
- [API · Deprecated APIs](../API.md#deprecated-apis)
- [CONTRACTS · Deprecated API policy](../CONTRACTS.md#deprecated-api-policy)

## Official documentation

- [Completions](https://developers.openai.com/api/reference/resources/completions)
