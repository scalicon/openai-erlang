%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(websocket_workflows).

-moduledoc """
Public typed WSS, Responses lanes and display grouping against the repository's controlled local TLS fixture. Fake credentials, no cloud, devices or inference.

No cloud credentials are needed.

From the project root:

```text
$ rebar3 as test shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/websocket_workflows.erl").
3> websocket_workflows:run_local().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/websocket_workflows.erl").
websocket_workflows:run_local().
```

Example output:

````text
Typed event, Responses lane and transcript cleanup: ok
````
""".

-export([run_local/0]).

-doc "Run from a test-profile checkout; closes every Connection, session, grouper, Client and fixture created here.".
-spec run_local() -> ok.
run_local() ->
    % Run each workflow against the local TLS peer and release its connection before
    % returning.
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Fixture = openai_https_fixture:start(#{observer => self()}),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-local-protocol-example">>,
        trust_env => false,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    try
        ok = typed_event(Client),
        ok = response_lane(Client),
        ok = transcript(),
        io:format("Typed event, Responses lane and transcript cleanup: ok~n")
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "Read a typed Realtime event.".
-spec typed_event(openai:client()) -> ok.
typed_event(Client) ->
    {ok, Connection} = openai_realtime:connect(Client, #{model => <<"fixture-model">>}),
    _ = peer(),
    try
        ok = openai_realtime_connection_session:update(Connection, #{
            session => #{type => <<"realtime">>, instructions => <<"Local fixture only.">>}
        }),
        {ok, Echo} = openai_realtime_connection:recv(Connection, 2000),
        #{<<"type">> := <<"session.update">>} = openai_response:to_map(Echo),
        ok
    after
        ok = openai_realtime_connection:close(Connection)
    end.

-doc "Collect a response on a WebSocket lane.".
-spec response_lane(openai:client()) -> ok.
response_lane(Client) ->
    {ok, Connection} = openai_responses:connect(Client, #{}),
    Peer = peer(),
    try
        {ok, Session} = openai_responses_ws_session:new(Connection, #{
            limits => #{
                max_lanes => 2,
                max_events_per_lane => 8,
                max_events => 16,
                max_bytes_per_lane => 16384,
                max_bytes => 32768
            }
        }),
        try
            {ok, Lane} = openai_responses_ws_session:lane(Session, <<"answer">>),
            %% This is a synthetic server response, not a model generation.
            Response = #{
                <<"id">> => <<"resp_fixture">>, <<"status">> => <<"completed">>, <<"output">> => []
            },
            Created = #{
                <<"type">> => <<"response.created">>,
                <<"stream_id">> => <<"answer">>,
                <<"response">> => Response
            },
            Completed = Created#{<<"type">> := <<"response.completed">>},
            Peer !
                {send_many, [
                    {text, iolist_to_binary(json:encode(Event))}
                 || Event <- [Created, Completed]
                ]},
            {ok, Final} = openai_responses_ws_lane:get_final_response(Lane, 2000),
            ok = openai_responses_ws_session:close(Session),
            #{<<"id">> := <<"resp_fixture">>} = openai_response:to_map(Final),
            ok
        after
            ok = openai_responses_ws_session:close(Session)
        end
    after
        ok = openai_responses_connection:close(Connection)
    end.

-doc "Group transcript deltas for display.".
-spec transcript() -> ok.
transcript() ->
    {ok, Grouper} = openai_transcript_grouper:new(),
    Owner = self(),
    try
        ok = openai_transcript_grouper:on(Grouper, 'segment.closed', fun(Snapshot) ->
            Owner ! {display_segment, Snapshot}
        end),
        ok = openai_transcript_grouper:push(Grouper, #{
            <<"type">> => <<"session.input_transcript.delta">>,
            <<"event_id">> => <<"evt_fixture">>,
            <<"delta">> => <<"Hello.">>,
            <<"start_ms">> => 0,
            <<"end_ms">> => 100
        }),
        ok = openai_transcript_grouper:close(Grouper),
        receive
            {display_segment, #{<<"segment">> := #{<<"text">> := <<"Hello.">>}}} -> ok
        after 2000 -> error(no_display_segment)
        end
    after
        ok = openai_transcript_grouper:close(Grouper)
    end.

-doc "Wait for the local WebSocket peer.".
-spec peer() -> pid().
peer() ->
    receive
        {fixture_ws, _, {request, _}} -> ok
    after 2000 -> error(no_local_handshake)
    end,
    receive
        {fixture_ws, Handler, ready} -> Handler
    after 2000 -> error(no_local_peer)
    end.
