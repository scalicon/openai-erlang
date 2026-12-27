# Sessions and events

Continue an idle session using its identifier. The service can use earlier turns to resolve a question such as which plan the customer chose.

## Collect a follow-up turn

```erlang
seats(Client, SessionId) ->
    {ok, Stream} = openai_beta_agents_sessions:stream(Client, SessionId, #{
        input => <<"How many seats does that include?">>
    }),
    try
        case openai_agent_stream:get_final_result(Stream) of
            {ok, #{output_text := Text}} -> {ok, Text};
            {error, _} = Error -> Error
        end
    after
        ok = openai_stream:close(Stream)
    end.
```

## Combine events and final results

If you also consume events with `openai_stream:next/1`, enable result collection before reading the first event. A collected final result is cached until close and its immutable value survives close. Inspect partial data on a failed turn. An idle boundary alone does not establish success.

Do not approve a pending tool call based on its name alone. Check arguments and the user's authority. Closing a local cursor is different from cancelling hosted work.

## Runnable examples

- [agents_budget_warnings.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/agents_budget_warnings.erl) — Watch budget events during a turn in an existing session

## Related guides

- [Environments and artifacts](environments.md)
- [Memory and automation](memory-and-automation.md)
- [Verify and unwrap](../webhooks/verify-and-unwrap.md)
- [API · Agents, ChatKit and Beta Responses](../API.md#agents-chatkit-and-beta-responses)
- [CONTRACTS · Resource-specific behavior](../CONTRACTS.md#resource-specific-behavior)
- [agents.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/agents.erl) — Local fixture

## Official documentation

- [Agents API quickstart](https://developers.openai.com/api/docs/guides/agents-api/quickstart)
- [Events and items](https://developers.openai.com/api/docs/guides/agents-api/sessions/events)
- [Automatic review](https://developers.openai.com/api/docs/guides/agents-api/sessions/approvals)
- [Multi-agent](https://developers.openai.com/api/docs/guides/agents-api/multi-agent)
