# Structured outputs

Extract an event name from a sentence and return an Erlang map. A JSON schema describes the expected object, and a parser checks the value before your application uses it.

## Define the format and parse a reply

```erlang
event(Client) ->
    Format = #{
        name => <<"event">>,
        schema => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{<<"name">> => #{<<"type">> => <<"string">>}},
            <<"required">> => [<<"name">>],
            <<"additionalProperties">> => false
        },
        parse => fun(Bytes) ->
            case json:decode(Bytes) of
                #{<<"name">> := Name} = Value when is_binary(Name) -> {ok, Value};
                _ -> {error, invalid_event}
            end
        end
    },
    {ok, Response} = openai_responses:parse(Client, #{
        model => <<"gpt-5.4-mini">>,
        store => false,
        input => <<"Extract the event name: Alice and Bob will attend the science fair.">>,
        text_format => Format
    }),
    openai_response:output_parsed(Response).
```

## Handle missing data

On success, match `{ok, #{<<"name">> := Name}}`. Inspect the original output for a refusal or incomplete response before assuming a parsed value exists. Use a function tool instead when the purpose is to ask your application to perform work.

## Runnable examples

- [structured_outputs.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/structured_outputs.erl) — Parse a structured Responses result
- [parsing.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/parsing.erl) — Parse the same problem with Chat Completions

## Related guides

- [Function calling](../tools/function-calling.md)
- [Streaming responses](../responses/streaming.md)
- [API · Buffered structured parsing](../API.md#buffered-structured-parsing)
- [CONTRACTS · Structured parsing](../CONTRACTS.md#structured-parsing)
- [structured_parse.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/structured_parse.erl) — Local fixture

## Official documentation

- [Structured model outputs](https://developers.openai.com/api/docs/guides/structured-outputs)
