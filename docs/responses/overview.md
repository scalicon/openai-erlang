# Responses API

Start with a prompt and get a response containing one or more output items. Use the same API to supply images, request structured data or let a model ask your application to perform an action.

## Choose how to receive the result

| Task | Erlang API | Result on success |
| --- | --- | --- |
| Read a complete answer | `openai_responses:create/2` with a text prompt and streaming off | A buffered Response |
| Print text as it arrives | `openai_responses:stream/2` | A pull stream of server-sent events |
| Validate structured output | `openai_responses:parse/2` | A Response with parsed output |
| Continue over a persistent connection | `openai_responses:connect/2` | A WebSocket connection |

Follow the [Quickstart](../first-steps/quickstart.md) for a complete first request. For plain text, use `openai_response:output_text/1`. For a tool call, inspect the output items and return the result with its call ID.

## Continue a conversation

Save the first answer on the service and pass its response ID with the follow-up. Read the top-level `id`, not an ID from an output item.

```erlang
follow_up(Client) ->
    {ok, First} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        input => <<"Tell me a joke about a robot.">>,
        store => true
    }),
    #{<<"id">> := ResponseId} = openai_response:to_map(First),
    Result = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        input => <<"Explain why that is funny.">>,
        previous_response_id => ResponseId,
        store => false
    }),
    {ok, _} = openai_responses:delete(Client, ResponseId),
    {ok, Second} = Result,
    openai_response:output_text(Second).
```

The example deletes the stored response after the follow-up. To keep history yourself, use `store => false` from the start and send the earlier input and output items with the new message. See [Function calling](../tools/function-calling.md) for the complete exchange.

## Runnable examples

- [structured_outputs.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/structured_outputs.erl) — Read a structured answer
- [responses_queue.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses_queue.erl) — Process independent prompts offline

## Related guides

- [Quickstart](../first-steps/quickstart.md)
- [Text inputs and outputs](../core-concepts/text.md)
- [Image inputs](../images-and-video/vision.md)
- [Structured outputs](../core-concepts/structured.md)
- [Function calling](../tools/function-calling.md)
- [Conversation state](../context-management/conversation-state.md)
- [WebSocket mode](websocket.md)
- [Extend the model with tools](../tools/overview.md)
- [Streaming responses](streaming.md)
- [response_operations.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/response_operations.erl) — Local fixture

## Official documentation

- [Responses overview](https://developers.openai.com/api/reference/responses/overview)
- [Conversation state](https://developers.openai.com/api/docs/guides/conversation-state)
