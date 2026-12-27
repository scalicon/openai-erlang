# Text generation

A single `input` string is enough for a question. Use `instructions` to set a tone or a rule independently of the user's words. This lets you reuse the same instructions for different questions.

## Give the model instructions

Pass a client from the [Quickstart](../first-steps/quickstart.md) to this function in your application.

```erlang
answer(Client) ->
    {ok, Response} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        instructions => <<"Talk like a pirate.">>,
        input => <<"Are semicolons optional in JavaScript?">>,
        store => false
    }),
    openai_response:output_text(Response).
```

The question sets the subject and the instructions set the voice. Instructions apply to this request. Supply them again if you continue a conversation with `previous_response_id`.

## Read the answer

The output list can include reasoning items and tool calls before a message. Use `openai_response:output_text/1` for the combined text. If your application needs individual items, inspect `openai_response:to_map/1` and match on each item's binary `<<"type">>` key.

## Example output

The answer opens in the requested voice. The rest is omitted.

```text
Aye, **mostly yes** — in JavaScript, semicolons are **optional** in many cases because of **Automatic Semicolon Insertion (ASI)**.
```

## Runnable examples

- [check_job_access.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/check_job_access.erl) — Verify a classification and its token usage before submitting more reviews

## Related guides

- [Responses overview](../responses/overview.md)
- [Streaming responses](../responses/streaming.md)
- [Function calling](../tools/function-calling.md)
- [responses_create.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/responses_create.erl) — Local fixture

## Official documentation

- [Text generation](https://developers.openai.com/api/docs/guides/text)
