%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(parsing_tools_stream).

-moduledoc """
Stream parallel weather calls and print their arguments.

Requires OPENAI_API_KEY and access to the selected model or resource. The model requires reasoning_effort set to none for this tool choice.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/parsing_tools_stream.erl").
3> parsing_tools_stream:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/parsing_tools_stream.erl").
parsing_tools_stream:run().
```

Example output (model responses vary):

````text
Argument delta:
Argument delta: {"ci
Argument delta: ty":
% ...
[#{<<"city">> => <<"San Francisco">>,<<"country">> => <<"USA">>},
 #{<<"city">> => <<"New York">>,<<"country">> => <<"USA">>}]
````
""".

-export([run/0]).

-doc "Stream parallel weather calls and print their arguments.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Tool arguments can span multiple deltas. Read the assembled call before using its
        % fields.
        Params = #{
            reasoning_effort => <<"none">>,
            model => <<"gpt-6-luna">>,
            tools => [weather_tool()],
            parallel_tool_calls => true,
            messages => [
                #{
                    <<"role">> => <<"user">>,
                    <<"content">> => <<"What's the weather like in SF and New York?">>
                }
            ]
        },
        {ok, Stream} = openai_chat_completions:stream(Client, Params),
        {ok, Answer} =
            try
                collect(Stream)
            after
                ok = openai_stream:close(Stream)
            end,
        #{<<"choices">> := [#{<<"message">> := #{<<"tool_calls">> := Calls}} | _]} = openai_response:to_map(
            Answer
        ),
        Functions = [Function || #{<<"function">> := Function} <- Calls],
        [_ | _] =
            Values = [
                Arguments
             || #{<<"name">> := <<"get_weather">>, <<"parsed_arguments">> := Arguments} <-
                    Functions,
                is_map(Arguments)
            ],
        io:format("~p~n", [Values])
    after
        ok = openai:close(Client)
    end.

-doc "Print argument updates and wait for the final result.".
-spec collect(openai_stream:stream()) -> {ok, openai_response:response()} | {error, openai:error()}.
collect(Stream) ->
    case openai_stream:next(Stream) of
        {error, Error} ->
            error(maps:get(kind, Error));
        eos ->
            openai_chat_completions_stream:get_final_completion(Stream);
        {ok, #{<<"type">> := Type} = Event} ->
            case Type of
                <<"tool_calls.function.arguments.delta">> ->
                    io:format("Argument delta: ~ts~n", [maps:get(<<"arguments_delta">>, Event)]);
                <<"tool_calls.function.arguments.done">> ->
                    io:format("Arguments: ~ts~n", [maps:get(<<"arguments">>, Event)]);
                _ ->
                    ok
            end,
            collect(Stream)
    end.

-doc "Describe the parameters accepted by the function.".
-spec weather_tool() -> map().
weather_tool() ->
    #{
        <<"type">> => <<"function">>,
        <<"function">> => #{
            <<"name">> => <<"get_weather">>,
            <<"parameters">> => #{
                <<"type">> => <<"object">>,
                <<"properties">> => #{
                    <<"city">> => #{<<"type">> => <<"string">>},
                    <<"country">> => #{<<"type">> => <<"string">>}
                },
                <<"required">> => [<<"city">>, <<"country">>],
                <<"additionalProperties">> => false
            },
            <<"strict">> => true
        }
    }.
