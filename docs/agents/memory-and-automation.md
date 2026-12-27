# Memory and automation

History stores hold session history. Memory stores hold reusable notes. An automation can initiate work independently of an interactive turn.

## Reuse context and schedule a follow-up

Use history to find past interactions and memory for durable facts such as a preferred report format. Pick existing stores scoped to this user. To provision a new pair, call `openai_beta_agents_history_stores:create(Client, #{})` and `openai_beta_agents_memory_stores:create(Client, #{})` separately and persist each returned `<<"id">>` immediately. The memory store has no public delete operation, so provision it only for lasting use.

```erlang
start_briefing(Client, Model, HistoryId, MemoryId) ->
    Tools = [
        #{
            type => <<"history">>,
            store_id => HistoryId
        },
        #{
            type => <<"memory">>,
            store_id => MemoryId
        }
    ],
    {ok, Session} = openai_beta_agents_sessions:create(
        Client,
        #{
            agent => #{
                model => Model,
                tools => Tools
            },
            environment => #{type => <<"none">>},
            input => <<"Remember that I prefer a three-bullet project summary.">>
        },
        #{max_retries => 0}
    ),
    maps:get(<<"id">>, openai_response:to_map(Session)).

schedule_briefing(Client, SessionId, RunAt) ->
    {ok, Job} = openai_beta_agents_automations:create(
        Client,
        #{
            type => <<"once">>,
            name => <<"Project briefing">>,
            run_at => RunAt,
            target => #{
                type => <<"existing_session">>,
                session_id => SessionId,
                instructions => <<"Summarize our project history in my preferred format.">>
            }
        },
        #{max_retries => 0}
    ),
    maps:get(<<"id">>, openai_response:to_map(Job)).
```

If scheduling returns no confirmation, list automations for this session and compare their targets and run times before scheduling again. Duplicate jobs can both run.

Wait for the initial turn to finish, then pass a future Unix timestamp in seconds before session expiry. Save the job ID. Check the resulting session events after the scheduled time. To stop future work, call `openai_beta_agents_automations:delete(Client, JobId)`. Check for active invocations before deleting a disposable session with `openai_beta_agents_sessions:delete/2`. Delete only an unshared history store you own with `openai_beta_agents_history_stores:delete/2`.

## Inspect a deployment before changing it

List the available stores and find automations associated with a particular session.

```erlang
resources(Client, SessionId) ->
    {ok, History} = openai_beta_agents_history_stores:list(Client, #{}),
    {ok, Memory} = openai_beta_agents_memory_stores:list(Client, #{}),
    {ok, Jobs} = openai_beta_agents_automations:list(Client, #{session_id => SessionId}),
    #{
        history => openai_page:items(History),
        memory => openai_page:items(Memory),
        automations => openai_page:items(Jobs)
    }.
```

## Match resources by ID

Only the automation query here filters by session. Compare store IDs against the session configuration before using their contents. These are first pages, so follow pagination before concluding that a resource is missing. Keep credentials in a vault rather than in notes or automation metadata. An automation definition and an individual invocation have separate lifecycles.

## Related guides

- [Sessions and events](sessions.md)
- [Session evaluation](../evaluation-and-safety/evaluation.md)
- [API · Agents, ChatKit and Beta Responses](../API.md#agents-chatkit-and-beta-responses)
- [CONTRACTS · Resource-specific behavior](../CONTRACTS.md#resource-specific-behavior)

- [agents.erl · collect a session turn](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/agents.erl)

## Official documentation

- [Reuse memory and history across sessions](https://developers.openai.com/api/docs/guides/agents-api/sessions/memory-and-history)
- [Scheduled automations](https://developers.openai.com/api/docs/guides/agents-api/sessions/automations)
- [Vaults](https://developers.openai.com/api/docs/guides/agents-api/tools/vaults)
