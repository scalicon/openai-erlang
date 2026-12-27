# Environments and artifacts

A session can write files in a hosted environment. Use its artifact collection to select an output instead of treating a sandbox path as a local filename.

## Prepare a sandbox and run a report

Provision a fresh hosted environment with outbound network access disabled. Persist a unique binary `Key` for this provisioning request. The SDK sends it as `Idempotency-Key`. Automatic retries can reuse the same key and body. Save the environment ID. If provisioning is pending, check `openai_beta_agents_environments:retrieve(Client, Id)` later and proceed only when the status is `ready`.

```erlang
prepare(Client, Key) ->
    {ok, Environment} = openai_beta_agents_environments:create(Client, #{
        idempotency_key => Key,
        environment => #{
            type => <<"openai_hosted">>,
            network => #{access => <<"disabled">>}
        }
    }),
    maps:with([<<"id">>, <<"status">>], openai_response:to_map(Environment)).

report(Client, Model, Id) ->
    {ok, Stream} = openai_beta_agents_sessions:create(
        Client,
        #{
            agent => #{model => Model},
            environment => #{
                type => <<"openai_hosted">>,
                environment_id => Id
            },
            expires_after => #{
                anchor => <<"last_active_at">>,
                minutes => 60
            },
            input => <<"Write the sum of 17 and 25 to /workspace/outputs/sum.txt and report it.">>,
            stream => true
        },
        #{max_retries => 0}
    ),
    try
        {ok, #{turn := Turn, output_text := Text}} = openai_agent_stream:get_final_result(Stream),
        {maps:get(<<"session_id">>, Turn), Text}
    after
        ok = openai_stream:close(Stream)
    end.
```

Download the result before the session expires after an hour of inactivity. Check the file independently of the reply. Remove disposable artifacts and call `openai_beta_agents_sessions:delete(Client, SessionId)` when finished. The SDK exposes no Environment DELETE. Unattached environments expire separately and checkpoints can persist for up to seven days.

The service retains the key for 24 hours. Reconcile a `409` before taking further action. After the window, reusing the key can create another environment. Session creation has no equivalent guarantee, so `report/3` disables retries for that step.

## Locate and download an artifact

```erlang
outputs(Client, SessionId) ->
    {ok, Page} = openai_beta_agents_sessions_artifacts:list(Client, SessionId, #{}),
    openai_page:items(Page).

download(Client, SessionId, ArtifactId) ->
    Ids = #{
        session_id => SessionId,
        artifact_id => ArtifactId
    },
    {ok, Bytes} = openai_beta_agents_sessions_artifacts:content(Client, Ids),
    {byte_size(Bytes), Bytes}.
```

## Check ownership and retention

Select the artifact from the same session. Verify size and expected content before writing it to a destination you control. Use `openai_beta_agents_sessions_artifacts:delete/2` with the same ID map only for disposable outputs. Removing an artifact does not remove an environment or its checkpoints. Inspect the environment's expiry separately.

## Related guides

- [Sessions and events](sessions.md)
- [Files and uploads](../files-and-retrieval/files.md)
- [API · Agents, ChatKit and Beta Responses](../API.md#agents-chatkit-and-beta-responses)
- [CONTRACTS · Resource-specific behavior](../CONTRACTS.md#resource-specific-behavior)

- [agents.erl · collect a session turn](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/agents.erl)

## Official documentation

- [Files and artifacts](https://developers.openai.com/api/docs/guides/agents-api/environments/files)
- [Sandbox lifecycle](https://developers.openai.com/api/docs/guides/agents-api/environments/lifecycle)
