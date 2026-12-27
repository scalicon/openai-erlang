%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(audio_transcript).

-moduledoc """
Send the mono WAV from speech:run/0 to Live and group transcript events.

Requires OPENAI_API_KEY and access to the selected model or resource. Run speech first to create realtime.wav.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/live/audio_transcript.erl").
3> audio_transcript:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/live/audio_transcript.erl").
audio_transcript:run().
```

Example output (model responses vary):

````text
#{<<"end_ms">> => 2800,<<"id">> => <<"segment_1_0">>,
  <<"previous_id">> => null,<<"speaker">> => <<"user">>,
  <<"start_ms">> => 1200,<<"text">> => <<" Hello, from the Erlang SDK.">>}
#{<<"end_ms">> => 5000,<<"id">> => <<"segment_1_1">>,
  <<"previous_id">> => <<"segment_1_0">>,<<"speaker">> => <<"assistant">>,
  <<"start_ms">> => 2400,
  <<"text">> =>
      <<" Hi there! What would you like to do with the Erlang SDK?">>}
````
""".

-export([run/0]).

-doc "Send the mono WAV from speech:run/0 to Live and group transcript events.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Read the PCM payload from the WAV produced by speech before sending any audio.
        {ok,
            <<"RIFF", _:32, "WAVEfmt ", 16:32/little, 1:16/little, 1:16/little, 24000:32/little,
                _:48, 16:16/little, "data", Size:32/little, PCM:Size/binary>>} = file:read_file(
            "realtime.wav"
        ),
        {ok, Connection} = openai_live:connect(Client, #{max_retries => 0}),
        try
            {ok, Grouper} = openai_transcript_grouper:new(#{backchannel_max_duration_ms => 0}),
            try
                ok = openai_transcript_grouper:on(Grouper, 'segment.closed', fun(
                    #{<<"segment">> := Segment}
                ) ->
                    io:format("~p~n", [Segment])
                end),
                ok = openai_live_connection_session:start(Connection, #{
                    session => #{
                        model => <<"gpt-live-1.1">>,
                        audio => #{format => #{type => <<"audio/pcm">>, rate => 24000}},
                        instructions => <<"Respond briefly and naturally to the user.">>
                    }
                }),
                started(Connection),
                play(Connection, Grouper, <<PCM/binary, 0:720000/unit:8>>)
            after
                openai_transcript_grouper:close(Grouper)
            end
        after
            openai_live_connection:close(Connection)
        end
    after
        ok = openai:close(Client)
    end.

-doc "Wait for confirmation before sending audio.".
-spec started(openai_live_connection:connection()) -> ok.
started(Connection) ->
    {ok, Response} = openai_live_connection:recv(Connection, 30000),
    case maps:get(<<"type">>, openai_response:to_map(Response)) of
        <<"session.started">> -> ok;
        <<"error">> -> error(rejected);
        <<"session.closed">> -> error(early_close);
        _ -> started(Connection)
    end.

-doc "Pace 20 ms frames while draining available events.".
-spec play(openai_live_connection:connection(), openai_transcript_grouper:grouper(), binary()) ->
    ok.
play(Connection, Grouper, <<>>) ->
    ok = openai_live_connection_session:close(Connection, #{}),
    events(Connection, Grouper, 30000);
play(Connection, Grouper, Data) ->
    ChunkSize = min(960, byte_size(Data)),
    <<Chunk:ChunkSize/binary, Tail/binary>> = Data,
    ok = openai_live_connection_session_input_audio:append(Connection, #{
        audio => base64:encode(Chunk)
    }),
    timer:sleep(round(ChunkSize / 48)),
    events(Connection, Grouper, 0),
    play(Connection, Grouper, Tail).

-doc "Require the requested close and propagate stream errors.".
-spec events(
    openai_live_connection:connection(), openai_transcript_grouper:grouper(), non_neg_integer()
) -> ok.
events(Connection, Grouper, Timeout) ->
    case openai_live_connection:recv(Connection, Timeout) of
        {error, #{kind := timeout}} when Timeout =:= 0 -> ok;
        {ok, Response} ->
            Event = openai_response:to_map(Response),
            case Event of
                #{<<"type">> := <<"session.closed">>, <<"reason">> := <<"close_requested">>} when
                    Timeout > 0
                ->
                    ok;
                #{<<"type">> := Type} when Type =:= <<"error">>; Type =:= <<"session.closed">> ->
                    error(live_failed);
                _ ->
                    ok = openai_transcript_grouper:push(Grouper, Event),
                    events(Connection, Grouper, Timeout)
            end
    end.
