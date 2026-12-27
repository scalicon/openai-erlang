# Tools overview

Give a model access to information it cannot infer from the prompt. A hosted tool such as file search runs on the service. A function tool asks your application to supply the result. A remote MCP server adds another trust boundary.

## Search a document collection

Pass the ID of an indexed vector store that the requesting user may access. Limit retrieval to three results.

```erlang
ask_manual(Client, StoreId) ->
    Search = #{
        <<"type">> => <<"file_search">>,
        <<"vector_store_ids">> => [StoreId],
        <<"max_num_results">> => 3
    },
    {ok, Answer} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        store => false,
        tools => [Search],
        input => <<"Search the manual for the reset procedure and cite the source.">>
    }),
    openai_response:to_map(Answer).
```

## Inspect the evidence

Look for a `file_search_call` item in `output` and inspect message annotations for file citations. Declaring a tool leaves the choice to the model by default. For an application operation such as reserving stock, use a function call and authorize it in your application.

## Related guides

- [Function calling](function-calling.md)
- [Web search](search.md)
- [Vector stores and file search](../files-and-retrieval/retrieval.md)
- [Computer use and browser tools](computer.md)
- [API · Responses](../API.md#responses)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)
- [vector_stores.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/vector_stores.erl)

## Official documentation

- [Using tools](https://developers.openai.com/api/docs/guides/tools)
- [Tool search](https://developers.openai.com/api/docs/guides/tools-tool-search)
- [File search](https://developers.openai.com/api/docs/guides/tools-file-search)
