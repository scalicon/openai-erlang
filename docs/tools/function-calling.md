# Function calling

Give the model a description of a function it can request. Your Erlang application decides which calls to accept and runs the code. The model gets the result in a second request.

## Define a tool and answer its call

This example uses a local horoscope for Aquarius. The first request requires a tool call and disables parallel calls. With one tool available, the example can match exactly one call while retaining any other output items.

```erlang
horoscope(Client) ->
    %% Define the only tool available to the model.
    Tool = #{
        <<"type">> => <<"function">>,
        <<"name">> => <<"get_horoscope">>,
        <<"description">> => <<"Get today's horoscope for a zodiac sign.">>,
        <<"strict">> => true,
        <<"parameters">> => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{
                <<"sign">> => #{
                    <<"type">> => <<"string">>,
                    <<"enum">> => [<<"Aquarius">>]
                }
            },
            <<"required">> => [<<"sign">>],
            <<"additionalProperties">> => false
        }
    },
    Input = [
        #{
            <<"role">> => <<"user">>,
            <<"content">> => <<"What is my horoscope? I am an Aquarius.">>
        }
    ],
    Params = #{
        model => <<"gpt-5.4-mini">>,
        tools => [Tool],
        store => false,
        include => [<<"reasoning.encrypted_content">>]
    },

    %% Ask the model to call the tool.
    {ok, First} = openai_responses:create(Client, Params#{
        input => Input,
        tool_choice => <<"required">>,
        parallel_tool_calls => false
    }),

    %% Extract the function call and decode its arguments.
    #{<<"output">> := Items} = openai_response:to_map(First),
    [Call] = [Item || #{<<"type">> := <<"function_call">>} = Item <- Items],
    #{
        <<"name">> := <<"get_horoscope">>,
        <<"arguments">> := Arguments,
        <<"call_id">> := CallId
    } = Call,
    #{<<"sign">> := Sign} = json:decode(Arguments),

    %% Execute the Erlang function.
    Horoscope = get_horoscope(Sign),

    %% Send the result back using the original call ID.
    Result = #{
        <<"type">> => <<"function_call_output">>,
        <<"call_id">> => CallId,
        <<"output">> => Horoscope
    },
    {ok, Final} = openai_responses:create(Client, Params#{
        input => Input ++ Items ++ [Result],
        instructions => <<"Answer using only the horoscope returned by the tool.">>,
        tool_choice => <<"none">>
    }),
    openai_response:output_text(Final).

get_horoscope(<<"Aquarius">>) ->
    <<"Next Tuesday you will befriend a baby otter.">>.
```

## Follow the two requests

1. Call `horoscope(Client)` with a client from the [Quickstart](../first-steps/quickstart.md). The schema describes the only sign this demonstration can handle.
2. The model supplies JSON arguments. Match the allowed name, decode the arguments and dispatch to an explicit Erlang function. Treat arguments as untrusted input even with a strict schema.
3. Return the original `call_id` with the function output. The output item's own `id` identifies a different object.
4. Because storage is disabled, carry forward the original input and all returned items, including any encrypted reasoning. The second request disables further calls and returns the model's answer as text.

For more than one tool, handle every requested call and validate permissions before taking actions. The plain Responses client never executes a tool for you.

## Example output

```text
Next Tuesday you will befriend a baby otter.
```

## Runnable examples

- [tool_result.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/tool_result.erl) — Return a simulated weather reading to the model
- [parsing_tools.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/parsing_tools.erl) — Parse a Chat tool call without running SQL
- [structured_outputs_tools.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/structured_outputs_tools.erl) — Parse a Responses tool call
- [streaming_tools.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/streaming_tools.erl) — Collect a streamed tool call

## Related guides

- [Responses overview](../responses/overview.md)
- [Text generation](../core-concepts/text.md)
- [Application tool workflows](../HELPERS.md#application-tool-workflows)
- [Responses reference](../API.md#responses)

## Official documentation

- [Function calling](https://developers.openai.com/api/docs/guides/function-calling)
