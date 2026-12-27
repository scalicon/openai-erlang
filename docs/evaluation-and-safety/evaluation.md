# Session evaluation

For an agent session with a configured outcome, inspect the evaluations attached to that outcome. Read the session trace separately to understand how a turn reached its result.

## Check a generated file

Choose an agent model and an evaluator available to your project. The evaluator checks the file itself. Two iterations allow one revision.

```erlang
evaluate(Client, Model, Judge) ->
    Outcome = #{
        model => Judge,
        max_iterations => 2,
        input => <<"Check that /workspace/outputs/sum.txt contains only 42.">>
    },
    {ok, Session} = openai_beta_agents_sessions:create(
        Client,
        #{
            agent => #{model => Model},
            environment => #{type => <<"openai_hosted">>},
            input => <<"Write 17 + 25 as a single number to /workspace/outputs/sum.txt.">>,
            events => [
                #{
                    type => <<"agent.session.input.set_outcome">>,
                    outcome => Outcome
                }
            ]
        },
        #{max_retries => 0}
    ),
    maps:get(<<"id">>, openai_response:to_map(Session)).

interpret(Evaluation) ->
    case openai_response:to_map(Evaluation) of
        #{<<"status">> := <<"completed">>, <<"verdict">> := <<"pass">>} ->
            pass;
        #{<<"status">> := <<"completed">>, <<"verdict">> := <<"needs_revision">>} = Data ->
            {revise, maps:get(<<"feedback">>, Data, null)};
        Data ->
            maps:with([<<"status">>, <<"error">>], Data)
    end.
```

Save the outcome ID from the `agent.session.outcome.set` event. Pass each evaluation from `review/3` to `interpret/1`. Compare iteration numbers before accepting the latest verdict. A revision request on the last attempt means the goal remains unmet. Delete your disposable session after collecting the evidence.

## Collect evidence for one outcome

```erlang
review(Client, SessionId, OutcomeId) ->
    Ids = #{
        session_id => SessionId,
        outcome_id => OutcomeId
    },
    {ok, Evaluations} = openai_beta_agents_sessions_outcome_evaluations:list(
        Client, Ids, #{}
    ),
    {ok, Traces} = openai_beta_agents_sessions_traces:list(Client, SessionId, #{}),
    #{
        evaluations => openai_page:items(Evaluations),
        traces => openai_page:items(Traces)
    }.
```

## Interpret the scope

The trace query covers the session. Match the relevant turn before attributing a trace to an evaluation. Follow pagination independently for both collections. An empty page alone does not establish that the agent achieved the outcome. These operations inspect existing results, not standalone Evals jobs.

## Related guides

- [Sessions and events](../agents/sessions.md)
- [Moderation and safety](safety.md)
- [API · Agents, ChatKit and Beta Responses](../API.md#agents-chatkit-and-beta-responses)
- [CONTRACTS · Resource-specific behavior](../CONTRACTS.md#resource-specific-behavior)

- [agents.erl · collect a session turn](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/agents.erl)

## Official documentation

- [Check an agent's work with outcomes](https://developers.openai.com/api/docs/guides/agents-api/sessions/outcomes)
- [Tracing](https://developers.openai.com/api/docs/guides/agents-api/tracing)
