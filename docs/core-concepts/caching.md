# Prompt caching

Place stable instructions, examples and reference material before the part that changes. OpenAI can reuse an identical prefix on eligible requests. Your application still sends the entire prompt.

## Measure prefix reuse

Use a long policy document as `Policy`. Ask two different questions with the same policy, model and cache key.

```erlang
ask_policy(Client, Policy, Question) ->
    {ok, Reply} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        instructions => Policy,
        input => Question,
        prompt_cache_key => <<"support-policy-v1">>,
        store => false
    }),
    #{<<"usage">> := Usage} = openai_response:to_map(Reply),
    Details = maps:get(<<"input_tokens_details">>, Usage, #{}),
    {openai_response:output_text(Reply), maps:get(<<"cached_tokens">>, Details, undefined)}.
```

## Interpret usage

Zero means no cached input was reported for this request. `undefined` means the count was absent. The key helps route similar requests but does not force a cache hit. Avoid timestamps in the shared prefix. Response storage and prompt caching are independent.

## Related guides

- [Prompt engineering](prompting.md)
- [Conversation state](../context-management/conversation-state.md)
- [API · Responses](../API.md#responses)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)

## Official documentation

- [Prompt caching](https://developers.openai.com/api/docs/guides/prompt-caching)
