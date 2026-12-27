# Image generation and editing

Generate a PNG from a description, then use that image as the input to a targeted edit. Ask for one result so the application can match one image in each reply.

## Make a picture and change the background

```erlang
illustrate(Client) ->
    {ok, Original} = openai_images:generate(Client, #{
        model => <<"gpt-image-2.6-flare">>,
        n => 1,
        prompt => <<"A watercolor fox reading a book in a meadow">>
    }),
    Png = image_bytes(Original),
    {ok, Edited} = openai_images:edit(Client, #{
        model => <<"gpt-image-2.6-flare">>,
        n => 1,
        image => {<<"fox.png">>, Png, <<"image/png">>},
        prompt => <<"Keep the fox and book. Replace the meadow with a library.">>
    }),
    image_bytes(Edited).

image_bytes(Reply) ->
    #{<<"data">> := [#{<<"b64_json">> := Encoded}]} = openai_response:to_map(Reply),
    base64:decode(Encoded).
```

## Save the edited image

Write the returned bytes to a destination you control. The SDK leaves base64 fields encoded. The tuple in the edit request selects a multipart upload. For a model returning URLs, handle those explicitly instead. To preview partial images, see the streaming example and close its stream when finished.

## Runnable examples

- [picture.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/picture.erl) — Generate picture.png
- [image_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/image_stream.erl) — Save previews and the final image separately

## Related guides

- [Image and video inputs](vision.md)
- [Streaming responses](../responses/streaming.md)
- [API · Media resources](../API.md#media-resources)
- [CONTRACTS · Multipart sources and replay](../CONTRACTS.md#multipart-sources-and-replay)
- [images_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/images_stream.erl) — Local fixture

## Official documentation

- [Image generation](https://developers.openai.com/api/docs/guides/image-generation)
- [Image generation](https://developers.openai.com/api/docs/guides/tools-image-generation)
