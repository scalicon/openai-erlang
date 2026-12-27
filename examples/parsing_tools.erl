%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(parsing_tools).

-moduledoc """
Parse a strict order query from buffered Chat output without running SQL.

Requires OPENAI_API_KEY and access to the selected model or resource. The model requires reasoning_effort set to none for this tool choice.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/parsing_tools.erl").
3> parsing_tools:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/parsing_tools.erl").
parsing_tools:run().
```

Example output (model responses vary):

````text
#{<<"columns">> =>
      [<<"id">>,<<"status">>,<<"expected_delivery_date">>,<<"delivered_at">>,
       <<"shipped_at">>,<<"ordered_at">>,<<"canceled_at">>],
  <<"conditions">> =>
      [#{<<"column">> => <<"ordered_at">>,<<"operator">> => <<">=">>,
         <<"value">> => <<"2025-11-01">>},
       #{<<"column">> => <<"ordered_at">>,<<"operator">> => <<"<">>,
         <<"value">> => <<"2025-12-01">>},
       #{<<"column">> => <<"status">>,<<"operator">> => <<"=">>,
         <<"value">> => <<"fulfilled">>},
       #{<<"column">> => <<"delivered_at">>,<<"operator">> => <<">">>,
         <<"value">> => #{<<"column_name">> => <<"expected_delivery_date">>}}],
  <<"order_by">> => <<"asc">>,<<"table_name">> => <<"orders">>}
Table name: orders
````
""".

-export([run/0]).

-doc "Parse a strict order query from buffered Chat output without running SQL.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Request a typed query. Parsing the arguments does not execute the database
        % operation.
        Params = #{
            reasoning_effort => <<"none">>,
            model => <<"gpt-6-luna">>,
            tools => [query_tool()],
            tool_choice => #{
                <<"type">> => <<"function">>, <<"function">> => #{<<"name">> => <<"Query">>}
            },
            messages => [
                #{
                    <<"role">> => <<"system">>,
                    <<"content">> =>
                        <<"You are a helpful assistant. The current date is August 6, 2024. You help users query for the data they are looking for by calling the query function.">>
                },
                #{
                    <<"role">> => <<"user">>,
                    <<"content">> =>
                        <<"look up all my orders in november of last year that were fulfilled but not delivered on time">>
                }
            ]
        },
        {ok, Answer} = openai_chat_completions:parse(Client, Params),
        {ok, #{values := Parsed}} = openai_response:parsed(Answer),
        % The first parsed field is message content. Select the tool arguments by path.
        [Query] = [
            Value
         || {
                [
                    <<"choices">>,
                    0,
                    <<"message">>,
                    <<"tool_calls">>,
                    0,
                    <<"function">>,
                    <<"arguments">>
                ],
                Value
            } <- Parsed
        ],
        #{<<"table_name">> := Table} = Query,
        io:format("~p~nTable name: ~ts~n", [Query, Table])
    after
        ok = openai:close(Client)
    end.

-doc "Describe the parameters accepted by the function.".
-spec query_tool() -> map().
query_tool() ->
    #{
        <<"type">> => <<"function">>,
        <<"function">> => #{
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
                                                <<"column_name">> => #{
                                                    <<"type">> => <<"string">>
                                                }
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
        }
    }.
