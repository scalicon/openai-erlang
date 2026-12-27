%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(structured_outputs).

-moduledoc """
Solve a linear equation with buffered structured Responses output.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/responses/structured_outputs.erl").
3> structured_outputs:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/structured_outputs.erl").
structured_outputs:run().
```

Example output (model responses vary):

````text
[#{<<"explanation">> => <<"Subtract 31 from both sides.">>,
   <<"output">> => <<"8x = -29">>},
 #{<<"explanation">> => <<"Divide both sides by 8.">>,
   <<"output">> => <<"x = -29/8">>}]
Answer: x = -29/8
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Solve a linear equation with buffered structured Responses output.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Require both the intermediate steps and the final answer in the response schema.
        Params = #{
            model => ?MODEL,
            input => <<"solve 8x + 31 = 2">>,
            text_format => math_response_format(),
            store => false
        },
        {ok, Answer} = openai_responses:parse(Client, Params),
        {ok, #{values := [{_, #{<<"steps">> := [_ | _] = Steps, <<"final_answer">> := Final}} | _]}} = openai_response:parsed(
            Answer
        ),
        io:format("~p~nAnswer: ~ts~n", [Steps, Final])
    after
        ok = openai:close(Client)
    end.

-doc "Require each solution step to include an explanation and an equation.".
-spec math_response_format() -> map().
math_response_format() ->
    #{
        name => <<"MathResponse">>,
        schema => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{
                <<"steps">> => #{
                    <<"type">> => <<"array">>,
                    <<"items">> => #{
                        <<"type">> => <<"object">>,
                        <<"properties">> => #{
                            <<"explanation">> => #{<<"type">> => <<"string">>},
                            <<"output">> => #{<<"type">> => <<"string">>}
                        },
                        <<"required">> => [<<"explanation">>, <<"output">>],
                        <<"additionalProperties">> => false
                    }
                },
                <<"final_answer">> => #{<<"type">> => <<"string">>}
            },
            <<"required">> => [<<"steps">>, <<"final_answer">>],
            <<"additionalProperties">> => false
        },
        parse => fun(Bytes) -> {ok, json:decode(Bytes)} end
    }.
