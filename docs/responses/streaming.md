# Streaming responses

Use server-sent events (SSE) to display the start of an answer while the model is still generating it. The process that opens the stream pulls events from the same HTTP response.

## Print text as it arrives

Pass an existing client to `print_answer/1`. The stream helper enables streaming for this request. Each call to `next/1` returns one event, an error or `eos`.

```erlang
print_answer(Client) ->
    {ok, Stream} = openai_responses:stream(Client, #{
        model => <<"gpt-5.4-mini">>,
        input => <<"Say 'double bubble bath' ten times fast.">>,
        store => false
    }),
    try
        print_events(Stream)
    after
        ok = openai_stream:close(Stream)
    end.

print_events(Stream) ->
    case openai_stream:next(Stream) of
        {ok, #{<<"type">> := <<"response.output_text.delta">>, <<"delta">> := Text}} ->
            io:put_chars(Text),
            print_events(Stream);
        {ok, _Event} ->
            print_events(Stream);
        eos ->
            io:nl(),
            openai_responses_stream:get_final_response(Stream);
        {error, _} = Error ->
            Error
    end.
```

## Check completion

A delta is a piece of text, possibly just whitespace. Printing only deltas avoids duplicating text from later events. End of input alone doesn't establish success. The final helper returns `{ok, Response}` for a completed response or an error if completion is missing, failed or incomplete.

The `after` block closes the cursor even if printing fails. If you stop reading early, close the stream from the owning process. The caller still owns the client. A completed response remains usable after the stream closes.

## Example output

```text
double bubble bath double bubble bath double bubble bath double bubble bath double bubble bath double bubble bath double bubble bath double bubble bath double bubble bath double bubble bath
```

## Runnable examples

- [responses_streaming.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/responses_streaming.erl) — Read a structured result after streaming
- [stream_outcomes.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/stream_outcomes.erl) — Distinguish terminal events, interruptions and cancellation
- [multi_agent_streaming.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/multi_agent_streaming.erl) — Separate agent messages on one SSE stream

## Related guides

- [Responses overview](overview.md)
- [Text generation](../core-concepts/text.md)
- [Responses SSE helpers](../HELPERS.md#responses-sse-streams)
- [Event stream contracts](../CONTRACTS.md#event-streams)
- [responses_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/responses_stream.erl) — Local fixture

## Official documentation

- [Streaming API responses](https://developers.openai.com/api/docs/guides/streaming-responses)
