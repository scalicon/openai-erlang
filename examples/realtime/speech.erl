%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(speech).

-moduledoc """
Write a mono WAV from Realtime speech without an audio device.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/realtime/speech.erl").
3> speech:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/realtime/speech.erl").
speech:run().
```

Example output (model responses vary):

````text
Saved realtime.wav (100844 bytes)
````
""".

-export([run/0]).

-doc "Write a mono WAV from Realtime speech without an audio device.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Collect audio deltas as PCM and add a single WAV header after the response
        % completes.
        {ok, Connection} = openai_realtime:connect(Client, #{model => <<"gpt-realtime-2.1-mini">>}),
        try
            ok = openai_realtime_connection_session:update(Connection, #{
                session => #{
                    type => <<"realtime">>,
                    output_modalities => [<<"audio">>],
                    audio => #{
                        output => #{
                            voice => <<"marin">>,
                            format => #{type => <<"audio/pcm">>, rate => 24000}
                        }
                    }
                }
            }),
            send(Connection, <<"Read aloud exactly: Hello from the Erlang SDK.">>)
        after
            openai_realtime_connection:close(Connection)
        end
    after
        ok = openai:close(Client)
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
        #{<<"type">> := <<"response.output_audio.delta">>, <<"delta">> := Delta} ->
            collect(Connection, <<Data/binary, (base64:decode(Delta))/binary>>);
        #{
            <<"type">> := <<"response.done">>, <<"response">> := #{<<"status">> := <<"completed">>}
        } when byte_size(Data) > 0 ->
            {ok, {_, Wav, _}} = openai_audio_input:to_wav(#{
                data => Data, dtype => int16, channels => 1, sample_rate => 24000
            }),
            ok = file:write_file("realtime.wav", Wav, [exclusive]),
            io:format("Saved realtime.wav (~p bytes)~n", [byte_size(Wav)]);
        #{<<"type">> := <<"response.done">>} ->
            error(incomplete);
        #{<<"type">> := <<"error">>} ->
            error(rejected);
        _ ->
            collect(Connection, Data)
    end.
