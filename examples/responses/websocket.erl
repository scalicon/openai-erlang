%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(websocket).

-moduledoc """
Run three linked inventory questions using local tool results on one socket.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/responses/websocket.erl").
3> websocket:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/websocket.erl").
websocket:run().
```

Example output (model responses vary):

````text
get_sku_inventory: Pond West has 84 deluxe lily pads on hand, but 26 are reserved, leaving 58 available—2 below the reorder point and 18 above safety stock.
get_supplier_eta: The first restock is expected on February 24, 2026, with 180 deluxe lily pads at low shipment risk; a second shipment of 220 is expected on March 3, 2026, at medium risk.
get_quality_alerts: Two quality concerns remain unresolved for the deluxe lily pads: a high-severity report of coating chipping in lot LP-42 is still open, and a medium-severity issue with pond-crate scuffing above the acceptable threshold is being addressed.
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Run three linked inventory questions using local tool results on one socket.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Reuse one connection and return each inventory lookup result with the corresponding
        % call ID.
        {ok, Connection} = openai_responses:connect(Client, #{}),
        try
            Tools = inventory_tools(),
            [Inventory, Supply, Quality] = inventory_data(),
            First = turn(
                Connection,
                Tools,
                undefined,
                <<"get_sku_inventory">>,
                <<"Use get_sku_inventory for sku='sku-froge-lily-pad-deluxe' and summarize current pond stock health in one sentence.">>,
                Inventory
            ),
            Second = turn(
                Connection,
                Tools,
                First,
                <<"get_supplier_eta">>,
                <<"Now use get_supplier_eta for the same SKU and summarize restock ETA and tadpole shipment risk.">>,
                Supply
            ),
            _Last = turn(
                Connection,
                Tools,
                Second,
                <<"get_quality_alerts">>,
                <<"Finally use get_quality_alerts for the same SKU and summarize unresolved froge quality concerns in one short paragraph.">>,
                Quality
            ),
            ok
        after
            openai_responses_connection:close(Connection)
        end
    after
        ok = openai:close(Client)
    end.

-doc "Check the requested SKU and send its matching simulated observation.".
-spec turn(
    openai_responses_connection:connection(),
    list(),
    undefined | binary(),
    binary(),
    binary(),
    map()
) -> binary().
turn(Connection, Tools, Previous, Name, Prompt, Data) ->
    Params = #{model => ?MODEL, tools => Tools, store => false, parallel_tool_calls => false},
    Request = Params#{
        input => Prompt, tool_choice => #{<<"type">> => <<"function">>, <<"name">> => Name}
    },
    ok = openai_responses_connection:create(
        Connection,
        case Previous of
            undefined -> Request;
            _ -> Request#{previous_response_id => Previous}
        end
    ),
    #{<<"id">> := Id, <<"output">> := Items} = receive_response(Connection),
    [#{<<"name">> := Name, <<"arguments">> := Args, <<"call_id">> := Call}] = [
        Item
     || #{<<"type">> := <<"function_call">>} = Item <- Items
    ],
    #{<<"sku">> := <<"sku-froge-lily-pad-deluxe">>} = json:decode(Args),
    Result = #{
        <<"type">> => <<"function_call_output">>,
        <<"call_id">> => Call,
        <<"output">> => iolist_to_binary(json:encode(Data))
    },
    ok = openai_responses_connection:create(Connection, Params#{
        input => [Result], previous_response_id => Id, tool_choice => <<"none">>
    }),
    #{<<"id">> := Next, <<"output">> := Output} = receive_response(Connection),
    [_ | _] =
        Text = [
            PartText
         || #{<<"content">> := Parts} <- Output, #{<<"text">> := PartText} <- Parts
        ],
    io:format("~ts: ~ts~n", [Name, Text]),
    Next.

-doc "Stop on the terminal event rather than an intermediate delta.".
-spec receive_response(openai_responses_connection:connection()) -> map().
receive_response(Connection) ->
    {ok, Event} = openai_responses_connection:recv(Connection, 60000),
    case openai_response:to_map(Event) of
        #{
            <<"type">> := <<"response.completed">>,
            <<"response">> := #{<<"status">> := <<"completed">>} = Response
        } ->
            Response;
        #{<<"type">> := EventType} when
            EventType =:= <<"error">>;
            EventType =:= <<"response.failed">>;
            EventType =:= <<"response.incomplete">>
        ->
            error(incomplete);
        _ ->
            receive_response(Connection)
    end.

-doc "Declare the three inventory tools for this socket.".
-spec inventory_tools() -> [map()].
inventory_tools() ->
    [
        #{
            <<"type">> => <<"function">>,
            <<"name">> => <<"get_sku_inventory">>,
            <<"description">> => <<"Return froge pond inventory details for a SKU.">>,
            <<"strict">> => true,
            <<"parameters">> => #{
                <<"type">> => <<"object">>,
                <<"properties">> => #{
                    <<"sku">> => #{
                        <<"type">> => <<"string">>,
                        <<"description">> =>
                            <<"Stock-keeping unit identifier, such as sku-froge-lily-pad-deluxe.">>
                    }
                },
                <<"required">> => [<<"sku">>],
                <<"additionalProperties">> => false
            }
        },
        #{
            <<"type">> => <<"function">>,
            <<"name">> => <<"get_supplier_eta">>,
            <<"description">> => <<"Return tadpole supplier restock ETA data for a SKU.">>,
            <<"strict">> => true,
            <<"parameters">> => #{
                <<"type">> => <<"object">>,
                <<"properties">> => #{
                    <<"sku">> => #{
                        <<"type">> => <<"string">>,
                        <<"description">> =>
                            <<"Stock-keeping unit identifier, such as sku-froge-lily-pad-deluxe.">>
                    }
                },
                <<"required">> => [<<"sku">>],
                <<"additionalProperties">> => false
            }
        },
        #{
            <<"type">> => <<"function">>,
            <<"name">> => <<"get_quality_alerts">>,
            <<"description">> => <<"Return recent froge quality alerts for a SKU.">>,
            <<"strict">> => true,
            <<"parameters">> => #{
                <<"type">> => <<"object">>,
                <<"properties">> => #{
                    <<"sku">> => #{
                        <<"type">> => <<"string">>,
                        <<"description">> =>
                            <<"Stock-keeping unit identifier, such as sku-froge-lily-pad-deluxe.">>
                    }
                },
                <<"required">> => [<<"sku">>],
                <<"additionalProperties">> => false
            }
        }
    ].

-doc "Supply the sample records without contacting an inventory system.".
-spec inventory_data() -> [map()].
inventory_data() ->
    json:decode(
        <<"[{\"sku\":\"sku-froge-lily-pad-deluxe\",\"warehouse\":\"pond-west-1\",\"on_hand_units\":84,\"reserved_units\":26,\"reorder_point\":60,\"safety_stock\":40},{\"sku\":\"sku-froge-lily-pad-deluxe\",\"supplier_shipments\":[{\"shipment_id\":\"frog_ship_2201\",\"eta_date\":\"2026-02-24\",\"quantity\":180,\"risk\":\"low\"},{\"shipment_id\":\"frog_ship_2205\",\"eta_date\":\"2026-03-03\",\"quantity\":220,\"risk\":\"medium\"}]},{\"sku\":\"sku-froge-lily-pad-deluxe\",\"alerts\":[{\"alert_id\":\"frog_qa_781\",\"status\":\"open\",\"severity\":\"high\",\"summary\":\"Lily-pad coating chipping in lot LP-42\"},{\"alert_id\":\"frog_qa_795\",\"status\":\"in_progress\",\"severity\":\"medium\",\"summary\":\"Pond-crate scuff rate above threshold\"},{\"alert_id\":\"frog_qa_802\",\"status\":\"resolved\",\"severity\":\"low\",\"summary\":\"Froge label alignment issue corrected\"}]}]">>
    ).
