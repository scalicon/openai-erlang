%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(image_understanding).

-moduledoc """
Describe the PNG produced by picture:run/0.

Requires OPENAI_API_KEY and access to the selected model or resource. Generate picture.png with picture first.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/image_understanding.erl").
3> image_understanding:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/image_understanding.erl").
image_understanding:run().
```

Example output (model responses vary):

````text
In this colorful pixel-art scene, an astronaut lounges by a palm-lined pool at the \\x{201C}Orbital Paradise\\x{201D} resort, holding a tropical drink as Earth fills the starry sky.
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Describe the PNG produced by picture:run/0.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Use the bytes from picture.png so the model can inspect a local image without a
        % public URL.
        {ok, Bytes} = file:read_file("picture.png"),
        {ok, Response} = openai_responses:create(Client, #{
            model => ?MODEL,
            store => false,
            input => [
                #{
                    <<"role">> => <<"user">>,
                    <<"content">> => [
                        #{
                            <<"type">> => <<"input_text">>,
                            <<"text">> => <<"Describe this image in one sentence.">>
                        },
                        #{
                            <<"type">> => <<"input_image">>,
                            <<"image_url">> =>
                                <<"data:image/png;base64,", (base64:encode(Bytes))/binary>>
                        }
                    ]
                }
            ]
        }),
        io:format("~ts~n", [openai_response:output_text(Response)])
    after
        ok = openai:close(Client)
    end.
