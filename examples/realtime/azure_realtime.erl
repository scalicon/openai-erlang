%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(azure_realtime).

-moduledoc """
Send text to Azure Realtime until you enter q.

Set AZURE_OPENAI_ENDPOINT, OPENAI_API_VERSION, AZURE_OPENAI_API_KEY and AZURE_OPENAI_DEPLOYMENT_NAME. Use a Realtime deployment. Type q to quit.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/realtime/azure_realtime.erl").
3> azure_realtime:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/realtime/azure_realtime.erl").
azure_realtime:run().
```

Local WSS fixture output after entering `Hello` and then `q` on separate lines:

````text
Hello from fixture
````
""".

-export([run/0]).

-doc "Send text to Azure Realtime until you enter q.".
-spec run() -> ok.
run() ->
    % Use the Azure deployment name for the handshake and keep the connection open across
    % prompts.
    {ok, Client} = openai_azure:new(#{}),
    try
        {ok, Connection} = openai_realtime:connect(Client, #{
            model => list_to_binary(os:getenv("AZURE_OPENAI_DEPLOYMENT_NAME"))
        }),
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
