%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(speech_to_text).

-moduledoc """
Transcribe a recording from disk using its filename and media type.

Requires OPENAI_API_KEY. Run synthesize:run/0 to create speech.wav or set OPENAI_AUDIO_FILE to a WAV, MP3, FLAC, M4A or WebM recording. This example does not record from a microphone.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/speech_to_text.erl").
3> speech_to_text:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/speech_to_text.erl").
speech_to_text:run().
```

Example output (model responses vary):

````text
Hello from the Erlang SDK.
````
""".

-export([run/0]).

-doc "Transcribe a recording from disk using its filename and media type.".
-spec run() -> ok.
run() ->
    Path = os:getenv("OPENAI_AUDIO_FILE", "speech.wav"),
    Filename = unicode:characters_to_binary(filename:basename(Path)),
    Mime = audio_type(string:lowercase(filename:extension(Path))),
    {ok, Client} = openai:new(#{}),
    try
        {ok, Response} = openai_audio_transcriptions:create(Client, #{
            model => <<"gpt-transcribe">>, file => {Filename, {file, Path}, Mime}
        }),
        #{<<"text">> := Text} = openai_response:to_map(Response),
        true = byte_size(string:trim(Text)) > 0,
        io:format("~ts~n", [Text])
    after
        ok = openai:close(Client)
    end.

-doc "Choose the multipart content type from the supplied recording's extension.".
-spec audio_type(string()) -> binary().
audio_type(".wav") -> <<"audio/wav">>;
audio_type(".mp3") -> <<"audio/mpeg">>;
audio_type(".flac") -> <<"audio/flac">>;
audio_type(".m4a") -> <<"audio/mp4">>;
audio_type(".webm") -> <<"audio/webm">>;
audio_type(_) -> error(unsupported_audio_extension).
