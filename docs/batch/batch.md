# Batch jobs

Use a batch for independent requests that can finish later. Put one JSON request per line in a JSONL file. Each line needs a unique `custom_id`, a method, a URL matching the batch endpoint and a request body.

## Prepare requests.jsonl

Each object occupies one physical line. Keep the ID alongside the original record.

```jsonl
{"custom_id":"review-42","method":"POST","url":"/v1/responses","body":{"model":"gpt-5.4-mini","input":"Classify as positive or negative: Great service!"}}
```

## Submit and inspect a batch

Pass the path to a prepared Responses JSONL file. If submission is uncertain, check uploaded files and batches before trying again. `custom_id` matches results within a batch and does not deduplicate job creation. Persist both IDs before scheduling a later status check.

```erlang
submit(Client, Path) ->
    {ok, Uploaded} = openai_files:create(
        Client,
        #{
            file => {<<"requests.jsonl">>, {file, Path}, <<"application/jsonl">>},
            purpose => <<"batch">>
        },
        #{max_retries => 0}
    ),
    #{<<"id">> := FileId} = openai_response:to_map(Uploaded),
    {ok, Batch} = openai_batches:create(
        Client,
        #{
            input_file_id => FileId,
            endpoint => <<"/v1/responses">>,
            completion_window => <<"24h">>
        },
        #{max_retries => 0}
    ),
    {FileId, maps:get(<<"id">>, openai_response:to_map(Batch))}.

inspect_batch(Client, BatchId) ->
    {ok, Batch} = openai_batches:retrieve(Client, BatchId),
    Info = openai_response:to_map(Batch),
    Status = maps:get(<<"status">>, Info),
    case lists:member(Status, [<<"completed">>, <<"expired">>, <<"cancelled">>, <<"failed">>]) of
        false ->
            {pending, Status};
        true ->
            Files = [
                maps:get(Key, Info, null)
             || Key <- [<<"output_file_id">>, <<"error_file_id">>]
            ],
            Rows = lists:append([read_rows(Client, Id) || Id <- Files, is_binary(Id)]),
            {Status, maps:from_list(Rows), maps:get(<<"errors">>, Info, null)}
    end.

read_rows(Client, Id) ->
    {ok, Bytes} = openai_files:content(Client, Id),
    [
        decode_row(json:decode(Line))
     || Line <- binary:split(Bytes, <<"\n">>, [global]), Line /= <<>>
    ].

decode_row(#{<<"custom_id">> := Id, <<"error">> := Error}) when is_map(Error) ->
    {Id, {error, Error}};
decode_row(#{<<"custom_id">> := Id, <<"response">> := Response}) ->
    #{<<"status_code">> := Status, <<"body">> := Body} = Response,
    case Status >= 200 andalso Status < 300 of
        true -> {Id, {ok, Body}};
        false -> {Id, {error, Status, Body}}
    end.
```

For a terminal result `{Status, Rows, Errors}`, use `maps:get(<<"review-42">>, Rows, missing)`. Review missing IDs and batch validation errors before resubmitting anything. This example buffers small files. For larger files, use a streaming Body and retain unfinished lines across chunks.

## Reconcile results

For each line, use `json:decode/1` and match by `custom_id` rather than position. Inspect the error file even when the batch completed. Failed, expired and cancelled batches can have partial results. A cancellation request is not confirmation of cancellation. Remove owned input, output and error files only after reconciliation.

## Related guides

- [Files and uploads](../files-and-retrieval/files.md)
- [Error handling](../production/errors.md)
- [API · Batches and vector stores](../API.md#batches-and-vector-stores)
- [CONTRACTS · Resource-specific behavior](../CONTRACTS.md#resource-specific-behavior)
- [basic_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/basic_resources.erl) — Upload a batch input file to a local fixture

## Official documentation

- [Batch API](https://developers.openai.com/api/docs/guides/batch)
