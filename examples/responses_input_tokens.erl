%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(responses_input_tokens).

-moduledoc """
Count input tokens including the strict weather tool.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/responses_input_tokens.erl").
3> responses_input_tokens:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses_input_tokens.erl").
responses_input_tokens:run().
```

Example output (model responses vary):

````text
Input tokens: 102
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Count input tokens including the strict weather tool.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Include the tool schema in the count to account for more than the user message.
        {ok, Response} = openai_responses_input_tokens:count(Client, #{
            model => ?MODEL,
            instructions => <<"You are a concise assistant.">>,
            input => [
                #{
                    <<"type">> => <<"message">>,
                    <<"role">> => <<"user">>,
                    <<"content">> => [
                        #{
                            <<"type">> => <<"input_text">>,
                            <<"text">> => <<"What's the weather in San Francisco today?">>
                        }
                    ]
                }
            ],
            tools => [weather_tool()],
            tool_choice => #{<<"type">> => <<"function">>, <<"name">> => <<"get_current_weather">>}
        }),
        #{<<"input_tokens">> := TokenCount} = openai_response:to_map(Response),
        true = TokenCount > 0,
        io:format("Input tokens: ~p~n", [TokenCount])
    after
        ok = openai:close(Client)
    end.

-doc "Describe the parameters accepted by the function.".
-spec weather_tool() -> map().
weather_tool() ->
    #{
        <<"type">> => <<"function">>,
        <<"name">> => <<"get_current_weather">>,
        <<"description">> => <<"Get current weather in a given location">>,
        <<"parameters">> => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{
                <<"location">> => #{
                    <<"type">> => <<"string">>,
                    <<"description">> => <<"City and state, e.g. San Francisco, CA">>
                },
                <<"unit">> => #{
                    <<"type">> => <<"string">>,
                    <<"enum">> => [<<"c">>, <<"f">>],
                    <<"description">> => <<"Temperature unit to use">>
                }
            },
            <<"required">> => [<<"location">>, <<"unit">>],
            <<"additionalProperties">> => false
        },
        <<"strict">> => true
    }.
