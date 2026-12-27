# Token counting and compaction

Estimate the input size of your current history before reserving room for the next answer. For a long conversation, replace the history with a compacted window.

## Count before compacting

Pass a list of input and output items, a compatible model and your application's token threshold.

```erlang
fit_history(Client, Model, History, Threshold) ->
    Params = #{
        model => Model,
        input => History
    },
    {ok, Count} = openai_responses_input_tokens:count(Client, Params),
    #{<<"input_tokens">> := Tokens} = openai_response:to_map(Count),
    case Tokens > Threshold of
        false ->
            History;
        true ->
            {ok, Compact} = openai_responses:compact(Client, Params),
            maps:get(<<"output">>, openai_response:to_map(Compact))
    end.
```

## Continue with the returned items

Append the next user message to the returned list and pass it as `input` to Responses. Keep encrypted items intact and preserve order. A compaction result represents context, so don't extract it as a text answer. Token counting makes one HTTP request and compaction makes an additional request only above the threshold. Include matching tool definitions when budgeting a tool workflow.

## Related guides

- [Conversation state](conversation-state.md)
- [Prompt engineering](../core-concepts/prompting.md)
- [API · Responses](../API.md#responses)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)
- [response_operations.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/response_operations.erl)

## Official documentation

- [Counting tokens](https://developers.openai.com/api/docs/guides/token-counting)
- [Compaction](https://developers.openai.com/api/docs/guides/compaction)
