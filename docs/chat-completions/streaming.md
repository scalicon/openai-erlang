# Streaming and parsing

Use a Chat stream to receive incremental events while the SDK accumulates a complete Chat Completion. If you only need the final value, the final helper can drain the stream for you.

## Extract a structured answer

Here a strict schema limits the answer to a single boolean. The local parser verifies its type.

```erlang
is_even(Client) ->
    Format = #{
        name => <<"parity">>,
        schema => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{<<"even">> => #{<<"type">> => <<"boolean">>}},
            <<"required">> => [<<"even">>],
            <<"additionalProperties">> => false
        },
        parse => fun(Bytes) ->
            case json:decode(Bytes) of
                #{<<"even">> := Flag} when is_boolean(Flag) -> {ok, Flag};
                _ -> {error, invalid_parity}
            end
        end
    },
    {ok, Stream} = openai_chat_completions:stream(Client, #{
        model => <<"gpt-5.4-mini">>,
        messages => [
            #{
                <<"role">> => <<"user">>,
                <<"content">> => <<"Is 42 even?">>
            }
        ],
        response_format => {typed, Format}
    }),
    try
        {ok, Final} = openai_chat_completions_stream:get_final_completion(Stream),
        #{<<"choices">> := [#{<<"message">> := Message}]} = openai_response:to_map(Final),
        maps:get(<<"parsed">>, Message)
    after
        ok = openai_stream:close(Stream)
    end.
```

The parsed value is on the final assistant message. For this schema the callback returns the boolean itself.

## Read events before completion

Use `openai_stream:next/1` in the owning process to display incremental content before calling the final helper. Parse the complete value rather than assuming each delta is valid JSON. Check for refusals or missing parsed values. For a buffered request use `openai_chat_completions:parse/2` with the same format.

## Runnable examples

- [streaming.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/streaming.erl) — Inspect the first event before reading the remaining text
- [async_demo.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/async_demo.erl) — Consume a stream in the calling process
- [parsing_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/parsing_stream.erl) — Collect a structured Chat answer
- [parsing_tools_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/parsing_tools_stream.erl) — Read arguments for parallel weather calls

## Related guides

- [Chat Completions overview](overview.md)
- [Structured outputs](../core-concepts/structured.md)
- [API · Chat Completions](../API.md#chat-completions)
- [HELPERS · Chat streaming helpers](../HELPERS.md#chat-streaming-helpers)
- [chat_completions_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/chat_completions_stream.erl) — Stream Chat events from a local fixture
- [structured_parse.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/structured_parse.erl) — Buffered parsing with a local fixture

## Official documentation

- [Chat Completions — Create](https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create)
