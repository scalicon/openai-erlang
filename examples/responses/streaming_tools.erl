%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(streaming_tools).

-moduledoc """
Parse a strict order query from streamed Responses output without running SQL.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/responses/streaming_tools.erl").
3> streaming_tools:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/streaming_tools.erl").
streaming_tools:run().
```

Example output (model responses vary):

````text
response.created
response.in_progress
response.output_item.added
% ...
              #{<<"column_name">> => <<"expected_delivery_date">>}}],
   <<"order_by">> => <<"asc">>,<<"table_name">> => <<"orders">>}]
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Parse a strict order query from streamed Responses output without running SQL.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Read the finished arguments from the stream before inspecting the proposed query.
        Params = #{
            model => ?MODEL,
            tools => [query_tool()],
            tool_choice => #{<<"type">> => <<"function">>, <<"name">> => <<"Query">>},
            store => false,
            input =>
                <<"look up all my orders in november of last year that were fulfilled but not delivered on time">>
        },
        {ok, Stream} = openai_responses:stream(Client, Params),
        {ok, Answer} =
            try
                collect(Stream)
            after
                ok = openai_stream:close(Stream)
            end,
        #{<<"output">> := Functions} = Answer,
        [_ | _] =
            Values = [
                Arguments
             || #{<<"name">> := <<"Query">>, <<"parsed_arguments">> := Arguments} <- Functions,
                is_map(Arguments)
            ],
        io:format("~p~n", [Values])
    after
        ok = openai:close(Client)
    end.

-doc "Print argument updates and wait for the final result.".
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
            io:format("~ts ~ts~n", [Type, maps:get(<<"delta">>, Event, <<>>)]),
            collect(Stream)
    end.

-doc "Describe the parameters accepted by the function.".
-spec query_tool() -> map().
query_tool() ->
    #{
        <<"type">> => <<"function">>,
        <<"name">> => <<"Query">>,
        <<"parameters">> => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{
                <<"table_name">> => #{
                    <<"type">> => <<"string">>,
                    <<"enum">> => [<<"orders">>, <<"customers">>, <<"products">>]
                },
                <<"columns">> => #{
                    <<"type">> => <<"array">>,
                    <<"items">> => #{
                        <<"type">> => <<"string">>,
                        <<"enum">> => [
                            <<"id">>,
                            <<"status">>,
                            <<"expected_delivery_date">>,
                            <<"delivered_at">>,
                            <<"shipped_at">>,
                            <<"ordered_at">>,
                            <<"canceled_at">>
                        ]
                    }
                },
                <<"conditions">> => #{
                    <<"type">> => <<"array">>,
                    <<"items">> => #{
                        <<"type">> => <<"object">>,
                        <<"properties">> => #{
                            <<"column">> => #{<<"type">> => <<"string">>},
                            <<"operator">> => #{
                                <<"type">> => <<"string">>,
                                <<"enum">> => [
                                    <<"=">>, <<">">>, <<"<">>, <<"<=">>, <<">=">>, <<"!=">>
                                ]
                            },
                            <<"value">> => #{
                                <<"anyOf">> => [
                                    #{<<"type">> => <<"string">>},
                                    #{<<"type">> => <<"integer">>},
                                    #{
                                        <<"type">> => <<"object">>,
                                        <<"properties">> => #{
                                            <<"column_name">> => #{<<"type">> => <<"string">>}
                                        },
                                        <<"required">> => [<<"column_name">>],
                                        <<"additionalProperties">> => false
                                    }
                                ]
                            }
                        },
                        <<"required">> => [<<"column">>, <<"operator">>, <<"value">>],
                        <<"additionalProperties">> => false
                    }
                },
                <<"order_by">> => #{
                    <<"type">> => <<"string">>, <<"enum">> => [<<"asc">>, <<"desc">>]
                }
            },
            <<"required">> => [
                <<"table_name">>, <<"columns">>, <<"conditions">>, <<"order_by">>
            ],
            <<"additionalProperties">> => false
        },
        <<"strict">> => true
    }.
