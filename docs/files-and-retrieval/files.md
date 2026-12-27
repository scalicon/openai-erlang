# Files and uploads

To ask about a PDF, upload it once and reference its file ID in the input. Use this pattern when the model needs the document itself. Use a vector store when you need to search across many documents.

## Read a local PDF and ask a question

Pass the path to a file you control. This one-shot example owns the upload and deletes it after the response arrives.

```erlang
summarize(Client, Path) ->
    {ok, File} = openai_files:create(Client, #{
        purpose => <<"user_data">>,
        file => {<<"report.pdf">>, {file, Path}, <<"application/pdf">>}
    }),
    #{<<"id">> := Id} = openai_response:to_map(File),
    try
        Content = [
            #{
                <<"type">> => <<"input_file">>,
                <<"file_id">> => Id
            },
            #{
                <<"type">> => <<"input_text">>,
                <<"text">> => <<"Summarize the findings.">>
            }
        ],
        {ok, Answer} = openai_responses:create(Client, #{
            model => <<"gpt-5.4-mini">>,
            input => [
                #{
                    <<"role">> => <<"user">>,
                    <<"content">> => Content
                }
            ],
            store => false
        }),
        openai_response:output_text(Answer)
    after
        {ok, _} = openai_files:delete(Client, Id)
    end.
```

## Choose an upload method

A file tuple supplies the filename, source and media type. For larger inputs, [chunked uploads](../HELPERS.md#chunked-uploads) create an upload, send ordered parts and complete it. Use the resulting File ID, not the temporary Upload ID. Keep the file available until all consumers finish.

## Runnable examples

- [uploads.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/uploads.erl) — Upload a small file, verify its size and delete it

## Related guides

- [Lazy bodies and cleanup](../sdk/bodies.md)
- [Vector stores and file search](retrieval.md)
- [API · Media resources](../API.md#media-resources)
- [CONTRACTS · Multipart sources and replay](../CONTRACTS.md#multipart-sources-and-replay)
- [multipart_upload.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/multipart_upload.erl) — Local fixture
- [uploads_chunked.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/uploads_chunked.erl) — Local fixture

## Official documentation

- [File inputs](https://developers.openai.com/api/docs/guides/file-inputs)
- [Uploads](https://developers.openai.com/api/reference/resources/uploads)
