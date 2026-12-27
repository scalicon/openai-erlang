%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(realtime).

-moduledoc """
Send text to Realtime until you enter q.

Requires OPENAI_API_KEY and access to the selected model or resource. Enter a line and wait for the reply. Example input on separate lines was Say hello. and q.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/realtime/realtime.erl").
3> realtime:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/realtime/realtime.erl").
realtime:run().
```

Example output (model responses vary):

````text
You: Hello! Lovely to meet you\\x{2014}hope your day\\x{2019}s going smoothly.
You:
````
""".

-export([run/0]).

-doc "Send text to Realtime until you enter q.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Request text output once for the session. Each user message then starts a new
        % response.
        {ok, Connection} = openai_realtime:connect(Client, #{model => <<"gpt-realtime-2.1">>}),
        try
            ok = openai_realtime_connection_session:update(Connection, #{
                session => #{type => <<"realtime">>, output_modalities => [<<"text">>]}
            }),
            prompt(Connection)
        after
            openai_realtime_connection:close(Connection)
        end
    after
        ok = openai:close(Client)
    end.

-doc "Read the next user message.".
-spec prompt(openai_realtime_connection:connection()) -> ok.
prompt(Connection) ->
    case io:get_line("You: ") of
        eof ->
            ok;
        "q\n" ->
            ok;
        Line ->
            ok = send(Connection, unicode:characters_to_binary(string:trim(Line))),
            prompt(Connection)
    end.

-doc "Create a user item and request one reply.".
-spec send(openai_realtime_connection:connection(), binary()) -> ok.
send(Connection, Text) ->
    ok = openai_realtime_connection:send(Connection, #{
        type => <<"conversation.item.create">>,
        item => #{
            type => <<"message">>,
            role => <<"user">>,
            content => [#{type => <<"input_text">>, text => Text}]
        }
    }),
    ok = openai_realtime_connection_response:create(Connection, #{}),
    collect(Connection, <<>>).

-doc "Accumulate deltas through response.done.".
-spec collect(openai_realtime_connection:connection(), binary()) -> ok.
collect(Connection, Data) ->
    {ok, Event} = openai_realtime_connection:recv(Connection, 60000),
    case openai_response:to_map(Event) of
        #{<<"type">> := <<"response.output_text.delta">>, <<"delta">> := Delta} ->
            collect(Connection, <<Data/binary, (Delta)/binary>>);
        #{
            <<"type">> := <<"response.done">>, <<"response">> := #{<<"status">> := <<"completed">>}
        } when byte_size(Data) > 0 ->
            io:format("~ts~n", [Data]);
        #{<<"type">> := <<"response.done">>} ->
            error(incomplete);
        #{<<"type">> := <<"error">>} ->
            error(rejected);
        _ ->
            collect(Connection, Data)
    end.
