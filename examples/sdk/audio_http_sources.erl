%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(audio_http_sources).

-moduledoc """
Local TLS audio roundtrip with public SDK calls and synthetic drivers; requires checkout test fixtures, never opens a device or an external API.

No cloud credentials are needed.

From the project root:

```text
$ rebar3 as test shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/audio_http_sources.erl").
3> audio_http_sources:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/audio_http_sources.erl").
audio_http_sources:run().
```

Example output:

````text
#{playback_operations => 3,transcription => <<"Local audio fixture">>}
````
""".

-export([run/0]).

-doc "Local TLS audio roundtrip with public SDK calls and synthetic drivers; requires checkout test fixtures, never opens a device or an external API.".
-spec run() -> #{transcription := binary(), playback_operations := 3}.
run() ->
    % Compare playback from buffered and lazy sources using the same local audio bytes.
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Samples = <<-32768:16/little-signed, 32767:16/little-signed>>,
    Speech = #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/octet-stream">>},
            body => Samples
        }
    },
    Transcription = #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => <<"{\"text\":\"Local audio fixture\"}">>
        }
    },
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/audio/speech">> => lists:duplicate(3, Speech),
            <<"/v1/audio/transcriptions">> => [Transcription]
        }
    }),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-audio-example">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    InputDriver = #{
        open => fun(_, _) ->
            put(audio_example_recorded, false),
            {ok, make_ref()}
        end,
        read => fun(_, _, _) ->
            case get(audio_example_recorded) of
                false ->
                    put(audio_example_recorded, true),
                    {ok, Samples};
                true ->
                    eof
            end
        end,
        stop => fun(_) ->
            erase(audio_example_recorded),
            ok
        end,
        await_closed => fun(_, 2000) -> ok end
    },
    Counter = atomics:new(1, []),
    PlayerDriver = #{
        open => fun(_, _) -> {ok, make_ref()} end,
        write => fun(
            _, <<-1.000030517578125:32/little-float, 1.0:32/little-float, Padding/binary>>, _
        ) ->
            true = Padding =:= binary:copy(<<0>>, 1022 * 4),
            atomics:add(Counter, 1, 1),
            ok
        end,
        stop => fun(_) -> ok end,
        await_closed => fun(_, 2000) -> ok end
    },
    try
        {ok, Input} = openai_audio_input:new(Client, #{driver => InputDriver}),
        {ok, Player} = openai_audio_player:new(Client, #{driver => PlayerDriver}),
        try
            {ok, Upload} = openai_audio_input:record(Input, #{}),
            {ok, TextResponse} = openai_audio_transcriptions:create(
                Client,
                #{model => <<"whisper-1">>, file => Upload}
            ),
            #{<<"text">> := Text} = openai_response:to_map(TextResponse),
            lists:foreach(
                fun(Mode) ->
                    {ok, Source} = openai_audio_speech:create(
                        Client,
                        #{
                            model => <<"gpt-4o-mini-tts">>,
                            input => <<"Local audio fixture">>,
                            voice => <<"coral">>,
                            response_format => <<"pcm">>
                        },
                        #{response_mode => Mode}
                    ),
                    try
                        ok = openai_audio_player:play(Player, Source, #{timeout_ms => 2000})
                    after
                        case Mode of
                            {body, binary} -> ok = openai_body:release(Source);
                            _ -> ok
                        end
                    end
                end,
                [binary, {raw, binary}, {body, binary}]
            ),
            3 = atomics:get(Counter, 1),
            ok = openai_https_fixture:assert_complete(Fixture),
            #{transcription => Text, playback_operations => 3}
        after
            {ok, _} = openai_audio_input:close(Input),
            {ok, _} = openai_audio_player:close(Player)
        end
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.
