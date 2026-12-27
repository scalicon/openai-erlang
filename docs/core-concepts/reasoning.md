# Reasoning

For a task with several constraints, describe the result you need and give the model a reasoning budget. You can inspect token usage without requesting the model's private reasoning.

## Compare effort levels

Call this function with `<<"low">>` and `<<"medium">>` on a model that accepts both. Keep the task unchanged.

```erlang
schedule(Client, Effort) ->
    {ok, Reply} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        reasoning => #{<<"effort">> => Effort},
        input => <<
            "A takes 3 minutes. B and C both follow A and take 4 and 2 "
            "minutes. Two workers are available. Give the earliest "
            "finish time and a schedule."
        >>,
        store => false
    }),
    #{<<"usage">> := Usage} = openai_response:to_map(Reply),
    {openai_response:output_text(Reply), Usage}.
```

## Evaluate the answer

Check that neither dependent task starts before A finishes and that the two workers can run B and C concurrently. Compare the schedule and the reasoning tokens under `output_tokens_details`. A higher effort can consume more time and tokens. If you set `max_output_tokens`, leave room for reasoning and visible output.

## Related guides

- [Prompt engineering](prompting.md)
- [Structured outputs](structured.md)
- [API · Responses](../API.md#responses)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)

## Official documentation

- [Reasoning models](https://developers.openai.com/api/docs/guides/reasoning)
