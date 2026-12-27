%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(responses_websocket).

-moduledoc """
Complete two linked turns on one Responses WebSocket lane.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/responses_websocket.erl").
3> responses_websocket:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses_websocket.erl").
responses_websocket:run().
```

Example output (model responses vary):

````text
Hello!
Goodbye!
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Complete two linked turns on one Responses WebSocket lane.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Use the first response ID to continue the conversation on the same lane.
        {ok, Connection} = openai_responses:connect(Client, #{}),
        try
            session(Connection)
        after
            openai_responses_connection:close(Connection)
        end
    after
        ok = openai:close(Client)
    end.

-doc "Bound pending events across all lanes and within each lane.".
-spec session(openai_responses_connection:connection()) -> ok.
session(Connection) ->
    Limits = #{
        max_lanes => 8,
        max_events_per_lane => 128,
        max_events => 512,
        max_bytes_per_lane => 16777216,
        max_bytes => 33554432
    },
    {ok, Session} = openai_responses_ws_session:new(Connection, #{limits => Limits}),
    try
        conversation(Session)
    after
        openai_responses_ws_session:close(Session)
    end.

-doc "Reuse the response ID only after the first turn completes.".
-spec conversation(openai_responses_ws_session:session()) -> ok.
conversation(Session) ->
    {ok, Lane} = openai_responses_ws_session:lane(Session, <<"example">>),
    try
        ResponseId = turn(Lane, #{input => <<"Say hello.">>}),
        _ = turn(Lane, #{input => <<"Now say goodbye.">>, previous_response_id => ResponseId}),
        ok
    after
        openai_responses_ws_lane:close(Lane)
    end.

-doc "Send a turn once and require the final response.".
-spec turn(openai_responses_ws_lane:lane(), map()) -> binary().
turn(Lane, Params) ->
    ok = openai_responses_ws_lane:send(Lane, Params#{
        type => <<"response.create">>, model => ?MODEL, store => false
    }),
    {ok, Response} = openai_responses_ws_lane:get_final_response(Lane, 60000),
    #{<<"status">> := <<"completed">>, <<"id">> := Id} = openai_response:to_map(Response),
    io:format("~ts~n", [openai_response:output_text(Response)]),
    Id.
