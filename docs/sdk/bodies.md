# Lazy bodies and cleanup

A lazy Body lets you inspect metadata before deciding to consume the payload. The process that opens it is responsible for releasing it even when parsing fails.

## Read one model listing

```erlang
read_models(Client) ->
    {ok, Body} = openai:get(Client, <<"/models">>, #{
        response_mode => {body, json},
        security => #{bearer_auth => true}
    }),
    try
        Metadata = openai_body:metadata(Body),
        {ok, #{<<"data">> := Models}} = openai_body:parse(Body),
        {Metadata, Models}
    after
        ok = openai_body:release(Body)
    end.
```

## Close or release

Parsing materializes the result. Once cached, repeated parsing does not send another HTTP request. Closing ends transport use while retaining a completed cache. Release also discards the handle's retained data. Keep only the values you need. For large files prefer a bounded byte consumer to building a full JSON value.

## Related guides

- [Files and uploads](../files-and-retrieval/files.md)
- [Streaming responses](../responses/streaming.md)
- [API · Lazy HTTP bodies](../API.md#lazy-http-bodies)
- [CONTRACTS · Bytes, decoding and limits](../CONTRACTS.md#bytes-decoding-and-limits)
- [http_body.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/http_body.erl)

## Official documentation

- [Files](https://developers.openai.com/api/reference/resources/files)
