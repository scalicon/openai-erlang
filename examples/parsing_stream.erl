%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(parsing_stream).

-moduledoc """
Solve a linear equation with streamed structured Chat output.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/parsing_stream.erl").
3> parsing_stream:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/parsing_stream.erl").
parsing_stream:run().
```

Example output (model responses vary):

````text
{
  "final_answer": "x = -29/8",
  "steps": [
    {
      "explanation": "Subtract 31 from both sides.",
      "output": "8x = 2 - 31 = -29"
    },
    {
      "explanation": "Divide both sides by 8 to isolate x.",
      "output": "x = -29/8"
    }
  ]
}
[#{<<"explanation">> => <<"Subtract 31 from both sides.">>,
   <<"output">> => <<"8x = 2 - 31 = -29">>},
 #{<<"explanation">> => <<"Divide both sides by 8 to isolate x.">>,
   <<"output">> => <<"x = -29/8">>}]
Answer: x = -29/8
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Solve a linear equation with streamed structured Chat output.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Wait for the complete structured answer before reading the individual steps.
        Params = #{
            model => ?MODEL,
            messages => [
                #{<<"role">> => <<"system">>, <<"content">> => <<"You are a helpful math tutor.">>},
                #{<<"role">> => <<"user">>, <<"content">> => <<"solve 8x + 31 = 2">>}
            ],
            response_format => {typed, math_response_format()}
        },
        {ok, Stream} = openai_chat_completions:stream(Client, Params),
        {ok, Answer} =
            try
                collect(Stream)
            after
                ok = openai_stream:close(Stream)
            end,
        #{<<"choices">> := [#{<<"message">> := #{<<"parsed">> := Solution}} | _]} = openai_response:to_map(
            Answer
        ),
        #{<<"steps">> := [_ | _] = Steps, <<"final_answer">> := Final} = Solution,
        io:format("~p~nAnswer: ~ts~n", [Steps, Final])
    after
        ok = openai:close(Client)
    end.

-doc "Print text as it arrives and wait for the final result.".
-spec collect(openai_stream:stream()) -> {ok, openai_response:response()} | {error, openai:error()}.
collect(Stream) ->
    case openai_stream:next(Stream) of
        {error, Error} ->
            error(maps:get(kind, Error));
        eos ->
            openai_chat_completions_stream:get_final_completion(Stream);
        {ok, #{<<"type">> := Type} = Event} ->
            case Type of
                <<"content.delta">> -> io:put_chars(maps:get(<<"delta">>, Event));
                <<"content.done">> -> io:nl();
                <<"refusal.delta">> -> io:put_chars(maps:get(<<"delta">>, Event));
                <<"refusal.done">> -> io:nl();
                _ -> ok
            end,
            collect(Stream)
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
