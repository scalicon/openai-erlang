# Code interpreter and containers

Use Code Interpreter to calculate a result from a file you have already uploaded. Create an isolated container for the task and remove it once you have collected the answer.

## Analyze a CSV file

```erlang
total(Client, FileId) ->
    {ok, Created} = openai_containers:create(Client, #{
        name => <<"sales-analysis">>,
        file_ids => [FileId]
    }),
    #{<<"id">> := Id} = openai_response:to_map(Created),
    try
        {ok, Reply} = openai_responses:create(Client, #{
            model => <<"gpt-5.4-mini">>,
            store => false,
            tools => [
                #{
                    <<"type">> => <<"code_interpreter">>,
                    <<"container">> => Id
                }
            ],
            input => <<"Use Python to sum the amount column in the attached CSV.">>
        }),
        openai_response:output_text(Reply)
    after
        {ok, _} = openai_containers:delete(Client, Id)
    end.
```

## Keep the right files

If the task produces a chart, download it before deleting the container. The container ID and the file ID in a generated citation identify the download. The original uploaded file has its own lifecycle. Hosted execution does not run a shell on the Erlang node.

## Related guides

- [Files and uploads](../files-and-retrieval/files.md)
- [Skills](skills.md)
- [API · Platform resources](../API.md#platform-resources)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)
- [platform_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/platform_resources.erl)

## Official documentation

- [Code Interpreter](https://developers.openai.com/api/docs/guides/tools-code-interpreter)
- [Shell](https://developers.openai.com/api/docs/guides/tools-shell)
- [Apply Patch](https://developers.openai.com/api/docs/guides/tools-apply-patch)
