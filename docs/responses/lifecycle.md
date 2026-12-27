# Response lifecycle

Run a longer task in the background when the application needs to do other work before reading the answer. Keep the response ID with your job record.

## Submit and resume

Call `start_report/1` once. Schedule `check_report/2` separately, passing the saved ID.

```erlang
start_report(Client) ->
    {ok, Started} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        input => <<"Compare three ways to store time series data.">>,
        background => true,
        store => true
    }),
    #{<<"id">> := Id} = openai_response:to_map(Started),
    Id.

check_report(Client, Id) ->
    {ok, Reply} = openai_responses:retrieve(Client, Id),
    case openai_response:to_map(Reply) of
        #{<<"status">> := <<"completed">>} -> {ready, openai_response:output_text(Reply)};
        #{<<"status">> := Status} -> {status, Status}
    end.
```

## Stop work or remove a result

Schedule another check only for queued or in-progress work, with a finite deadline. Inspect failures and incomplete results rather than continuing to poll. Use `openai_responses:cancel(Client, Id)` for an active background job and `openai_responses:delete(Client, Id)` to remove a stored response you own. A job may finish before cancellation reaches it.

## Runnable examples

The raw example sends `starting_after` on retrieval. The structured helper requests a stream and filters earlier events locally. Both close the initial stream before one resume attempt and delete the stored response once they know its ID. A successful HTTP status can precede an SSE error.

- [background.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/background.erl) — Resume a background stream by sequence number
- [background_streaming.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/background_streaming.erl) — Resume a structured background stream
- [background_discounted.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/background_discounted.erl) — Practise job ID recovery offline

## Related guides

- [Conversation state](../context-management/conversation-state.md)
- [Streaming responses](streaming.md)
- [API · Responses](../API.md#responses)
- [CONTRACTS · Resource-specific behavior](../CONTRACTS.md#resource-specific-behavior)
- [response_operations.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/response_operations.erl) — Local fixture

## Official documentation

- [Background mode](https://developers.openai.com/api/docs/guides/background)
