# Conversation state

A conversation gives related requests a durable identifier. Save it under the authenticated user's account to continue on another device. For a short chain, a previous response ID may be enough.

## Reuse a conversation

Create one conversation and pass its ID on both turns. The service adds the input and output items, so the second request only needs the new question.

```erlang
start(Client) ->
    {ok, Conversation} = openai_conversations:create(Client, #{}),
    maps:get(<<"id">>, openai_response:to_map(Conversation)).

turn(Client, ConversationId, Question) ->
    {ok, Answer} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        store => false,
        conversation => ConversationId,
        input => Question
    }),
    openai_response:output_text(Answer).
```

## Choose where history lives

Ask for a joke with `turn/3`, then ask why it is funny using the same ID. Serialize dependent turns. Do not combine `conversation` and `previous_response_id` in one request. For application-managed history pass prior items explicitly instead.

Use `openai_conversations_items:list/3` to inspect stored items. Deleting a conversation does not itself delete its items. Apply your retention policy to both.

## Runnable examples

- [stateless_responses.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/stateless_responses.erl) — Carry output items into a second request with storage disabled

## Related guides

- [Token counting and compaction](compaction.md)
- [WebSocket mode](../responses/websocket.md)
- [API · Responses](../API.md#responses)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)
- [platform_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/platform_resources.erl) — Local fixture

## Official documentation

- [Conversation state](https://developers.openai.com/api/docs/guides/conversation-state)
