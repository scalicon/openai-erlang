%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(httpx2_client).

-moduledoc """
Use the default Erlang HTTP transport for a Responses request.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/httpx2_client.erl").
3> httpx2_client:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/httpx2_client.erl").
httpx2_client:run().
```

Example output (model responses vary):

````text
This is a test.
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Use the default Erlang HTTP transport for a Responses request.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % The Erlang client owns its HTTP transport. Close the client after reading the
        % response.
        {ok, Response} = openai_responses:create(Client, #{
            model => ?MODEL, input => <<"Say this is a test">>, store => false
        }),
        io:format("~ts~n", [openai_response:output_text(Response)])
    after
        ok = openai:close(Client)
    end.
