# Fine-tuning

> [!WARNING]
> The Fine-tuning operations in this SDK are deprecated. Existing callers can still inspect jobs where the provider allows access. Availability is controlled by the provider.

## Inspect an existing job

Use the ID of a job you are authorized to read. Fetch checkpoints only for a successful job. This example does not start training.

```erlang
inspect_job(Client, JobId) ->
    {ok, Job} = openai_fine_tuning_jobs:retrieve(Client, JobId),
    Info = openai_response:to_map(Job),
    case Info of
        #{<<"status">> := <<"succeeded">>} ->
            {ok, Page} = openai_fine_tuning_jobs_checkpoints:list(Client, JobId, #{}),
            {Info, openai_page:items(Page)};
        _ ->
            {Info, []}
    end.
```

## Retain the identifiers

An empty list in the second branch means the checkpoint query was skipped. Check the job status first. For completed jobs retain the model and checkpoint IDs separately. Inspect permissions before sharing a checkpoint. The SDK retains the older permissions alias for compatibility. Erlang can emit deprecation warnings for these calls.

## Related guides

- [Files and uploads](../files-and-retrieval/files.md)
- [Pagination](../sdk/pagination.md)
- [API · Deprecated APIs](../API.md#deprecated-apis)
- [CONTRACTS · Deprecated API policy](../CONTRACTS.md#deprecated-api-policy)

## Official documentation

- [Fine Tuning](https://developers.openai.com/api/reference/resources/fine_tuning)
