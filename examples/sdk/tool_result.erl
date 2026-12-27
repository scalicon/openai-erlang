%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(tool_result).

-moduledoc """
Return a simulated weather observation for the exact requested call ID.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/tool_result.erl").
3> tool_result:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/tool_result.erl").
tool_result:run().
```

Example output (model responses vary):

````text
Weather request: Paris, France
It\\x{2019}s currently 17°C (63°F) in Paris, France.
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Return a simulated weather observation for the exact requested call ID.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Return the observation with the model's call ID so the next turn can use it.
        Tool = #{
            <<"type">> => <<"function">>,
            <<"name">> => <<"weather">>,
            <<"parameters">> => #{
                <<"type">> => <<"object">>,
                <<"properties">> => #{<<"city">> => #{<<"type">> => <<"string">>}},
                <<"required">> => [<<"city">>],
                <<"additionalProperties">> => false
            },
            <<"strict">> => true
        },
        Input = [
            #{
                <<"role">> => <<"user">>,
                <<"content">> => <<"Check the weather in Paris and tell me the temperature.">>
            }
        ],
        Params = #{
            model => ?MODEL,
            store => false,
            tools => [Tool],
            include => [<<"reasoning.encrypted_content">>]
        },
        {ok, First} = openai_responses:create(Client, Params#{
            input => Input, tool_choice => <<"required">>, parallel_tool_calls => false
        }),
        #{<<"output">> := Items} = openai_response:to_map(First),
        [{Call, Args}] = [
            {Id, Arguments}
         || #{<<"name">> := <<"weather">>, <<"call_id">> := Id, <<"arguments">> := Arguments} <-
                Items
        ],
        #{<<"city">> := City} = json:decode(Args),
        <<"Paris", _/binary>> = City,
        io:format("Weather request: ~ts~n", [City]),
        Result = #{
            <<"type">> => <<"function_call_output">>,
            <<"call_id">> => Call,
            <<"output">> => <<"17 C">>
        },
        {ok, Final} = openai_responses:create(Client, Params#{input => Input ++ Items ++ [Result]}),
        io:format("~ts~n", [openai_response:output_text(Final)])
    after
        ok = openai:close(Client)
    end.
