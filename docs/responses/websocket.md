# WebSocket mode

Use a persistent WebSocket for a sequence of turns. A lane associates events with a single in-flight response. The default lane is enough for a single conversation.

## Continue on the same socket

```erlang
conversation(Client) ->
    {ok, Socket} = openai_responses:connect(Client, #{}),
    Limits = #{
        max_lanes => 1,
        max_events_per_lane => 64,
        max_events => 64,
        max_bytes_per_lane => 1048576,
        max_bytes => 1048576
    },
    case openai_responses_ws_session:new(Socket, #{limits => Limits}) of
        {error, _} = Error ->
            ok = openai_responses_connection:close(Socket),
            Error;
        {ok, Session} ->
            try
                {ok, Lane} = openai_responses_ws_session:lane(Session),
                First = turn(Lane, #{<<"input">> => <<"Name a constellation.">>}),
                #{<<"id">> := Id} = openai_response:to_map(First),
                Next = turn(Lane, #{
                    <<"previous_response_id">> => Id,
                    <<"input">> => <<"Which stars are in it?">>
                }),
                openai_response:output_text(Next)
            after
                ok = openai_responses_ws_session:close(Session)
            end
    end.

turn(Lane, Params) ->
    ok = openai_responses_ws_lane:send(Lane, Params#{
        <<"type">> => <<"response.create">>,
        <<"store">> => false,
        <<"model">> => <<"gpt-5.4-mini">>
    }),
    {ok, Final} = openai_responses_ws_lane:get_final_response(Lane),
    Final.
```

## Steer an in-flight response

Steering requires a GPT-6 model. In `conversation/1`, replace the two turns after acquiring the default lane with `steer(Lane)`. Use a dedicated socket with one active request and no tools. Send the refinement only after receiving the original ID.

```erlang
steer(Lane) ->
    ok = openai_responses_ws_lane:send(Lane, #{
        <<"type">> => <<"response.create">>,
        <<"store">> => false,
        <<"model">> => <<"gpt-6-luna">>,
        <<"input">> => <<"Plan a project for a library website.">>
    }),
    {ok, Created} = openai_responses_ws_lane:recv(Lane, 10000),
    #{<<"type">> := <<"response.created">>, <<"response">> := #{<<"id">> := Id}} =
        openai_response:to_map(Created),
    ok = openai_responses_ws_lane:send(Lane, #{
        <<"type">> => <<"response.steer">>,
        <<"previous_response_id">> => Id,
        <<"input">> => <<"Limit it to two weeks for one developer.">>
    }),
    read_plan(Lane, Id, erlang:monotonic_time(millisecond) + 30000).

read_plan(Lane, Id, Deadline) ->
    Left = Deadline - erlang:monotonic_time(millisecond),
    case Left > 0 andalso openai_responses_ws_lane:recv(Lane, Left) of
        false ->
            {error, timeout};
        {error, _} = Error ->
            Error;
        {ok, Event} ->
            case openai_response:to_map(Event) of
                #{
                    <<"type">> := <<"response.completed">>, <<"response">> := #{<<"id">> := New} = R
                } when
                    New =/= Id
                ->
                    {ok, R};
                #{
                    <<"type">> := <<"response.incomplete">>,
                    <<"response">> :=
                        #{
                            <<"id">> := Id,
                            <<"incomplete_details">> := #{<<"reason">> := <<"steered">>}
                        }
                } ->
                    read_plan(Lane, Id, Deadline);
                #{<<"type">> := Type} when
                    Type =:= <<"response.steer.failed">>;
                    Type =:= <<"response.steer.pending">>;
                    Type =:= <<"response.failed">>;
                    Type =:= <<"response.incomplete">>;
                    Type =:= <<"error">>
                ->
                    {error, Type};
                _ ->
                    read_plan(Lane, Id, Deadline)
            end
    end.
```

`response.steer.accepted` only queues the change. The first response can finish normally or be interrupted. Read `output` from the completed successor map. Do not send a second create for the automatic continuation. Tool workflows may instead receive `response.steer.pending` and must inspect `required_input` before continuing.

## Recover deliberately

Finish one turn before sending the next on its lane. Supply all five positive buffer limits. After a successful claim the session owns the connection and closes it with its lanes. Keep enough history to reconstruct context if a previous ID becomes unavailable. Reconnect is opt-in and does not replay an attempted send. Do not repeat side effects when delivery is uncertain.

## Runnable examples

- [responses_websocket.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses_websocket.erl) — Continue a conversation on a response lane
- [websocket.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/websocket.erl) — Return inventory tool results over one socket
- [multi_agent_websocket.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/multi_agent_websocket.erl) — Read delegated messages and wait for the coordinator

## Related guides

- [Streaming responses](streaming.md)
- [Conversation state](../context-management/conversation-state.md)
- [Realtime sessions](../realtime/overview.md)
- [API · Responses WSS frames](../API.md#responses-wss-frames)
- [HELPERS · WebSocket workflows](../HELPERS.md#websocket-workflows)
- [Transport](../TRANSPORT.md)
- [websocket_workflows.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/websocket_workflows.erl) — Local fixture

## Official documentation

- [WebSocket Mode](https://developers.openai.com/api/docs/guides/websocket-mode)
- [Mid-turn steering](https://developers.openai.com/api/docs/guides/steering)
