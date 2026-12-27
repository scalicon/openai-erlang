# Chat Completions overview

Use Chat Completions when your application already maintains a list of messages. The model's reply appears inside a choice. For new workflows that need hosted tools, also consider Responses.

## Read the assistant's reply

```erlang
ask(Client, Question) ->
    {ok, Reply} = openai_chat_completions:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        messages => [
            #{
                <<"role">> => <<"developer">>,
                <<"content">> => <<"Answer concisely.">>
            },
            #{
                <<"role">> => <<"user">>,
                <<"content">> => Question
            }
        ],
        store => false
    }),
    #{<<"choices">> := [Choice | _]} = openai_response:to_map(Reply),
    #{<<"message">> := Message} = Choice,
    {maps:get(<<"finish_reason">>, Choice), Message}.
```

## Continue the exchange

For a normal answer, read `content` and include the assistant message before the next user message. If the message requests tools, validate the calls and supply their results with the correct tool call IDs. Inspect the finish reason for truncation. The separate Legacy Completions deprecation does not apply to Chat Completions.

## Runnable examples

- [demo.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/demo.erl) — Compare buffered and streamed Chat responses
- [module_client.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/module_client.erl) — Set a default header on a client
- [parsing.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/parsing.erl) — Parse a structured Chat completion

## Related guides

- [Streaming and parsing](streaming.md)
- [Responses overview](../responses/overview.md)
- [Bifrost](../integrations/bifrost.md)
- [API · Chat Completions](../API.md#chat-completions)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)
- [chat_completions.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/chat_completions.erl) — Local fixture

## Official documentation

- [Chat Completions Overview](https://developers.openai.com/api/reference/chat-completions/overview)
- [Migrate to the Responses API](https://developers.openai.com/api/docs/guides/migrate-to-responses)
