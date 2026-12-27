# Response runners

Use a runner when your application can handle a tool request and continue the conversation automatically. Register a single read-only callback so that the model can look up a station code.

## Register the handler and run the conversation

```erlang
lookup(Client) ->
    Tool = #{
        <<"type">> => <<"function">>,
        <<"name">> => <<"station_code">>,
        <<"description">> => <<"Look up the station code for London Waterloo.">>,
        <<"parameters">> => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{},
            <<"additionalProperties">> => false
        }
    },
    {ok, Handler} = openai_responses_runner:registered_function(
        Tool, fun(#{}) -> <<"WAT">> end, #{}
    ),
    {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Handler]}),
    try
        {ok, Final} = openai_responses_runner:run(
            Runner,
            #{
                model => <<"gpt-5.4-mini">>,
                store => false,
                input => <<"Use station_code to find the code for London Waterloo.">>
            },
            #{}
        ),
        openai_response:output_text(Final)
    after
        {ok, _} = openai_responses_runner:close(Runner)
    end.
```

## Let an operator provide the result

Reuse the `Tool` definition above. Pass the station code supplied by an authorized operator. Allow an override explicitly and check the requested function before supplying its output.

```erlang
manual(Client, Tool, Code) ->
    {ok, Function} = openai_responses_runner:registered_function(
        Tool, fun(_) -> error(operator_required) end, #{allow_output_override => true}
    ),
    {ok, Runner} = openai_responses_runner:new(Client, #{functions => [Function]}),
    try
        {ok, Cursor} = openai_responses_runner:iterate(
            Runner,
            #{
                model => <<"gpt-5.4-mini">>,
                store => false,
                input => <<"Call station_code for Waterloo.">>
            },
            #{}
        ),
        {ok, Turn, Next} = openai_responses_runner:next(Cursor),
        continue(Turn, Next, Code)
    after
        {ok, _} = openai_responses_runner:close(Runner)
    end.

continue(Turn, Next, Code) ->
    try
        [#{<<"name">> := <<"station_code">>, <<"call_id">> := Id}] = maps:get(pending, Turn),
        ok = openai_responses_runner:supply_outputs(Turn, [
            #{
                <<"type">> => <<"function_call_output">>,
                <<"call_id">> => Id,
                <<"output">> => Code
            }
        ])
    catch
        Class:Reason:Stack ->
            ok = openai_responses_runner:close_cursor(Next),
            erlang:raise(Class, Reason, Stack)
    end,
    {ok, Last, End} = openai_responses_runner:next(Next),
    try
        #{final := true, response := Response} = Last,
        openai_response:output_text(Response)
    after
        ok = openai_responses_runner:close_cursor(End)
    end.
```

The owner advances each cursor once. The first `next/1` sends the request. Supplying output records it locally. Advancing again sends the result instead of running the callback. This example expects one call and a final answer. Close the latest cursor if you decline further work.

## Choose when work runs

A run can make several requests. Keep callbacks safe to invoke and validate any supplied arguments. Use `iterate/3` and the owner-bound cursor when you need to review pending work before advancing. Close the cursor in its owner. Closing the runner drains admitted work and leaves the borrowed client open.

See the [runner lifecycle](../HELPERS.md#foreground-responses-runner) for cancellation and partial results.

## Related guides

- [Function calling](../tools/function-calling.md)
- [Computer use and browser tools](../tools/computer.md)
- [API · Responses](../API.md#responses)
- [HELPERS · Application tool workflows](../HELPERS.md#application-tool-workflows)

## Official documentation

- [Function calling](https://developers.openai.com/api/docs/guides/function-calling)
