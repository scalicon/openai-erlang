%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(synthesize).

-moduledoc """
Create a short AI-generated WAV sample for transcription.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/synthesize.erl").
3> synthesize:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/synthesize.erl").
synthesize:run().
```

Example output (model responses vary):

````text
Saved speech.wav (153644 bytes)
````
""".

-export([run/0]).

-doc "Create a short AI-generated WAV sample for transcription.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Save the WAV payload as speech.wav for the speech_to_text example.
        {ok, Response} = openai_audio_speech:create(
            Client,
            #{
                model => <<"gpt-4o-mini-tts">>,
                input => <<"Hello from the Erlang SDK.">>,
                voice => <<"coral">>,
                response_format => <<"wav">>
            },
            #{response_mode => {raw, binary}}
        ),
        {ok, <<"RIFF", _/binary>> = Bytes} = openai_response:parse(Response),
        ok = file:write_file("speech.wav", Bytes, [exclusive]),
        io:format("Saved speech.wav (~p bytes)~n", [byte_size(Bytes)])
    after
        ok = openai:close(Client)
    end.
