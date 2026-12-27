# Remote MCP servers

An MCP server exposes tools over a network boundary. Configure a server you trust and restrict which tools the model can discover. Review the arguments before releasing any data.

## Inspect an approval request

Use the HTTPS endpoint of a documentation server that exposes a tool named `search`.

```erlang
review_search(Client, ServerUrl) ->
    Server = #{
        <<"type">> => <<"mcp">>,
        <<"server_label">> => <<"manual">>,
        <<"server_url">> => ServerUrl,
        <<"allowed_tools">> => [<<"search">>],
        <<"require_approval">> => <<"always">>
    },
    {ok, Reply} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        tools => [Server],
        input => <<"Search the manual for setup instructions.">>,
        store => true
    }),
    #{<<"id">> := Id, <<"output">> := Items} = openai_response:to_map(Reply),
    {Id, Server, [A || #{<<"type">> := <<"mcp_approval_request">>} = A <- Items]}.

decide(Client, Id, Server, ApprovalId, Approved) when is_boolean(Approved) ->
    {ok, Reply} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        previous_response_id => Id,
        tools => [Server],
        input => [
            #{
                <<"type">> => <<"mcp_approval_response">>,
                <<"approval_request_id">> => ApprovalId,
                <<"approve">> => Approved
            }
        ]
    }),
    openai_response:to_map(Reply).
```

## Bind the decision to the request

Show the server label, tool name and arguments to the user. Pass the chosen item's `id` to `decide/5` only after checking that it belongs to that user's pending response. Inspect subsequent output for additional approvals or tool errors. A server may require separate authorization. The SDK neither hosts an MCP server nor installs local adapters.

## Related guides

- [Tools overview](overview.md)
- [Function calling](function-calling.md)
- [API · Responses](../API.md#responses)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)

## Official documentation

- [MCP servers](https://developers.openai.com/api/docs/guides/tools-connectors-mcp)
