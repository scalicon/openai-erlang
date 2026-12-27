# Image and video inputs

Ask a question about an image by placing the question and the image in the same user message. A data URL lets you send a small JPEG without hosting it.

## Describe a photograph

Read the image as bytes with `file:read_file/1` and pass the binary to this function.

```erlang
describe(Client, Jpeg) ->
    Encoded = base64:encode(Jpeg),
    Parts = [
        #{
            <<"type">> => <<"input_text">>,
            <<"text">> => <<"What is in this image?">>
        },
        #{
            <<"type">> => <<"input_image">>,
            <<"image_url">> => <<"data:image/jpeg;base64,", Encoded/binary>>
        }
    ],
    {ok, Reply} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        input => [
            #{
                <<"role">> => <<"user">>,
                <<"content">> => Parts
            }
        ],
        store => false
    }),
    openai_response:output_text(Reply).
```

## Work with video frames

For a short clip, extract representative frames in your application and add each as its own image part in chronological order. Include the timestamps as text if timing matters. Sampling can miss events between frames and excludes audio. This approach requires neither video generation nor a media decoder in the SDK.

## Runnable examples

- [image_understanding.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/image_understanding.erl) — Ask about the image saved by picture.erl

## Related guides

- [Files and uploads](../files-and-retrieval/files.md)
- [Responses overview](../responses/overview.md)
- [API · Responses](../API.md#responses)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)

## Official documentation

- [Images and vision](https://developers.openai.com/api/docs/guides/images-vision)
- [Video understanding](https://developers.openai.com/api/docs/guides/tools-video-understanding)
