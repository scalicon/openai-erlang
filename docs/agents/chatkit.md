# ChatKit

A hosted ChatKit client needs a short-lived session secret. Create it on the server for the signed-in user. This flow requires a workflow already available to the project.

## Issue a client secret

```erlang
start_chat(Client, WorkflowId, UserId) ->
    {ok, Session} = openai_beta_chatkit_sessions:create(
        Client,
        #{
            user => UserId,
            workflow => #{id => WorkflowId}
        },
        #{max_retries => 0}
    ),
    #{<<"id">> := Id, <<"client_secret">> := Secret} = openai_response:to_map(Session),
    {Id, Secret}.
```

## End access

Derive the user ID from your authenticated application session. Keep the session ID server-side and deliver the secret only to that user's client over HTTPS. Never log it. Use `openai_beta_chatkit_sessions:cancel(Client, Id)` to cancel the session. Thread deletion is a separate operation. A custom ChatKit server does not provide a hosted workflow ID.

## Related guides

- [Sessions and events](sessions.md)
- [API · Agents, ChatKit and Beta Responses](../API.md#agents-chatkit-and-beta-responses)
- [CONTRACTS · Resource-specific behavior](../CONTRACTS.md#resource-specific-behavior)

## Official documentation

- [ChatKit](https://developers.openai.com/api/docs/guides/chatkit)
