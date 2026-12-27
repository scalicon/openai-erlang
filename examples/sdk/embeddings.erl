%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(embeddings).

-moduledoc """
Embed two short inputs and check the vector dimensions.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/embeddings.erl").
3> embeddings:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/embeddings.erl").
embeddings:run().
```

Example output (model responses vary):

````text
Dimensions: [1536,1536]
````
""".

-export([run/0]).

-doc "Embed two short inputs and check the vector dimensions.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Send both strings in one request and check each returned vector independently.
        {ok, Response} = openai_embeddings:create(Client, #{
            model => <<"text-embedding-3-small">>, input => [<<"cat">>, <<"kitten">>]
        }),
        #{<<"data">> := Rows} = openai_response:to_map(Response, #{mode => native}),
        [1536, 1536] =
            Sizes = [
                length(Vector)
             || #{<<"embedding">> := Vector} <- Rows, lists:all(fun is_number/1, Vector)
            ],
        io:format("Dimensions: ~w~n", [Sizes])
    after
        ok = openai:close(Client)
    end.
