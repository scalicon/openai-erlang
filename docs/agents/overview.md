# Agents API overview

Use the hosted Agents API when the service should manage a session across turns. For a loop controlled by your Erlang application, use a Responses runner. The separate OpenAI Agents SDK has its own orchestration runtime.

## Start a session with initial input

Use a project with Agents access and an enabled agent model. This example supplies the customer record in the prompt, so it needs neither a sandbox nor a customer database.

```erlang
customer_plan(Client, Model) ->
    {ok, Stream} = openai_beta_agents_sessions:create(
        Client,
        #{
            agent => #{
                model => Model,
                instructions => <<"Answer in one sentence.">>
            },
            environment => #{<<"type">> => <<"none">>},
            input => <<
                "Use this fictional record only: plan Pro, eight seats. "
                "Reply with the plan name."
            >>,
            stream => true
        },
        #{max_retries => 0}
    ),
    try
        {ok, Result} = openai_agent_stream:get_final_result(Stream),
        maps:with([turn, output_text], Result)
    after
        ok = openai_stream:close(Stream)
    end.
```

## Keep track of the session

Retrying session creation can create another session and repeat the initial input. The idempotency key for messages in an existing session does not protect creation. Check for an existing session before resubmitting an uncertain request.

Retain the session identifier from the turn or session events with the authenticated user. The Erlang helper returns turn data and collected text. Closing the local stream does not delete the hosted session. When a disposable session is no longer needed, call `openai_beta_agents_sessions:delete(Client, SessionId)`. Use an authorized tool handler for real customer data.

## Related guides

- [Sessions and events](sessions.md)
- [Tools overview](../tools/overview.md)
- [API · Agents, ChatKit and Beta Responses](../API.md#agents-chatkit-and-beta-responses)
- [CONTRACTS · Resource-specific behavior](../CONTRACTS.md#resource-specific-behavior)
- [agents.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/agents.erl)

## Official documentation

- [Agents](https://developers.openai.com/api/docs/guides/agents)
- [Agents API](https://developers.openai.com/api/docs/guides/agents-api/overview)
