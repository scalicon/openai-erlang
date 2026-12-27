%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(picture).

-moduledoc """
Generate a pixel art image and save it as picture.png.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/picture.erl").
3> picture:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/picture.erl").
picture:run().
```

Example output (model responses vary):

````text
Saved picture.png (1540898 bytes)
````
""".

-export([run/0]).

-doc "Generate a pixel art image and save it as picture.png.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Decode the returned image data and write a new file without overwriting an existing
        % image.
        {ok, Response} = openai_images:generate(Client, #{
            model => <<"gpt-image-2.6-flare">>,
            prompt => <<"An astronaut lounging in a tropical resort in space, pixel art">>,
            size => <<"1024x1024">>,
            output_format => <<"png">>
        }),
        #{<<"data">> := [#{<<"b64_json">> := Image} | _]} = openai_response:to_map(Response),
        <<137, "PNG", _/binary>> = Bytes = base64:decode(Image),
        ok = file:write_file("picture.png", Bytes, [exclusive]),
        io:format("Saved picture.png (~p bytes)~n", [byte_size(Bytes)])
    after
        ok = openai:close(Client)
    end.
