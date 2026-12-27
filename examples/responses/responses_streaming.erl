%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(responses_streaming).

-moduledoc """
Print output text deltas as they arrive, then inspect the completed solution.

Requires OPENAI_API_KEY and access to the selected model.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/responses/responses_streaming.erl").
3> responses_streaming:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/responses_streaming.erl").
responses_streaming:run().
```

Example output (model responses vary):

````text
{
  "final_answer": "x = -29/8",
  "steps": [
    {
      "explanation": "Subtract 31 from both sides.",
      "output": "8x = -29"
    },
    {
      "explanation": "Divide both sides by 8.",
      "output": "x = -29/8"
    }
  ]
}
response.output_text.done

response.completed
[#{<<"explanation">> => <<"Subtract 31 from both sides.">>,
   <<"output">> => <<"8x = -29">>},
 #{<<"explanation">> => <<"Divide both sides by 8.">>,
   <<"output">> => <<"x = -29/8">>}]
Answer: x = -29/8
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Print output text deltas as they arrive, then inspect the completed solution.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Use the terminal response to extract the parsed object after all deltas have
        % arrived.
        Params = #{
            model => ?MODEL,
            input => <<"solve 8x + 31 = 2">>,
            text_format => math_response_format(),
            store => false
        },
        {ok, Stream} = openai_responses:stream(Client, Params),
        {ok, Answer} =
            try
                collect(Stream)
            after
                ok = openai_stream:close(Stream)
            end,
        #{<<"status">> := <<"completed">>, <<"output">> := Items} = Answer,
        [Solution] = [
            Parsed
         || #{<<"content">> := Parts} <- Items, #{<<"parsed">> := Parsed} <- Parts
        ],
        #{<<"steps">> := [_ | _] = Steps, <<"final_answer">> := Final} = Solution,
        io:format("~p~nAnswer: ~ts~n", [Steps, Final])
    after
        ok = openai:close(Client)
    end.

-doc "Print text as it arrives and wait for the final result.".
-spec collect(openai_stream:stream()) -> {ok, map()} | {error, openai:error()}.
collect(Stream) ->
    case openai_stream:next(Stream) of
        {error, Error} ->
            error(maps:get(kind, Error));
        eos ->
            error(missing_completion);
        {ok, #{<<"type">> := <<"response.completed">>, <<"response">> := Final}} ->
            true = lists:member(maps:get(<<"status">>, Final, null), [null, <<"completed">>]),
            null = maps:get(<<"error">>, Final, null),
            null = maps:get(<<"incomplete_details">>, Final, null),
            io:format("~nresponse.completed~n"),
            {ok, Final};
        {ok, #{<<"type">> := Type}} when
            Type =:= <<"response.failed">>; Type =:= <<"response.incomplete">>; Type =:= <<"error">>
        ->
            error(Type);
        {ok, #{<<"type">> := Type} = Event} ->
            case Type of
                <<"response.output_text.delta">> -> io:put_chars(maps:get(<<"delta">>, Event));
                <<"response.output_text.done">> -> io:format("~n~ts~n", [Type]);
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
