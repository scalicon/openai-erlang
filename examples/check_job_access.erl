%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(check_job_access).

-moduledoc """
Verify a sample label and its usage before starting the review queue.

Requires OPENAI_API_KEY. Optionally set OPENAI_MODEL to an exact model ID. Check the sample usage and type `run` to authorize two more requests. Any other input stops the example.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/check_job_access.erl").
3> check_job_access:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/check_job_access.erl").
check_job_access:run().
```

Example output with run supplied on standard input (usage varies):

````text
Sample returned positive. Used 26 input and 5 output tokens.
Check the cost. Type run to process the queue: positive
negative
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Verify a sample label and its usage before starting the review queue.".
-spec run() -> ok.
run() ->
    Model = list_to_binary(os:getenv("OPENAI_MODEL", binary_to_list(?MODEL))),
    true = string:trim(Model) =/= <<>>,
    Timeout = #{connect => 30000, read => 30000, write => 30000, pool => 30000},
    {ok, Client} = openai:new(#{max_retries => 0, timeout => Timeout}),
    try
        {<<"positive">>, Input, Output} = classify(Client, Model, <<"I loved it.">>),
        io:format("Sample returned positive. Used ~p input and ~p output tokens.~n", [Input, Output]),
        case io:get_line("Check the cost. Type run to process the queue: ") of
            "run\n" ->
                lists:foreach(
                    fun(Review) ->
                        {Label, _, _} = classify(Client, Model, Review),
                        io:format("~ts~n", [Label])
                    end,
                    [<<"Great service.">>, <<"Very disappointing.">>]
                );
            _ ->
                io:format("Stopped before reading the queue.~n")
        end
    after
        ok = openai:close(Client)
    end.

-doc "Require one complete label for the requested model and consistent usage counters.".
-spec classify(openai:client(), binary(), binary()) -> {binary(), pos_integer(), pos_integer()}.
classify(Client, Model, Review) ->
    {ok, Response} = openai_responses:create(Client, #{
        model => Model,
        store => false,
        max_output_tokens => 256,
        instructions => <<"Classify the review. Reply with only positive or negative.">>,
        input => Review
    }),
    #{
        <<"status">> := <<"completed">>,
        <<"model">> := Model,
        <<"output">> := Items,
        <<"usage">> := #{
            <<"input_tokens">> := Input, <<"output_tokens">> := Output, <<"total_tokens">> := Total
        }
    } = Result = openai_response:to_map(Response),
    null = maps:get(<<"error">>, Result, null),
    null = maps:get(<<"incomplete_details">>, Result, null),
    true =
        is_integer(Input) andalso Input > 0 andalso is_integer(Output) andalso Output > 0 andalso
            Output =< 256 andalso Input + Output =:= Total,
    [Label] = lists:flatmap(fun labels/1, Items),
    true = lists:member(Label, [<<"positive">>, <<"negative">>]),
    {Label, Input, Output}.

-doc "Ignore completed reasoning and commentary, rejecting anything except a single text part.".
-spec labels(map()) -> [binary()].
labels(#{<<"type">> := <<"reasoning">>} = Item) ->
    true = lists:member(maps:get(<<"status">>, Item, null), [null, <<"completed">>]),
    [];
labels(
    #{
        <<"type">> := <<"message">>,
        <<"role">> := <<"assistant">>,
        <<"status">> := <<"completed">>,
        <<"content">> := [#{<<"type">> := <<"output_text">>, <<"text">> := Text}]
    } = Item
) ->
    case maps:get(<<"phase">>, Item, null) of
        <<"commentary">> -> [];
        Phase when Phase =:= null; Phase =:= <<"final_answer">> -> [string:trim(Text)]
    end;
labels(_) ->
    error(unexpected_output).
