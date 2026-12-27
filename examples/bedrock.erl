%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(bedrock).

-moduledoc """
Send a Responses request to Amazon Bedrock.

Configure AWS credentials, AWS_REGION and BEDROCK_RESPONSES_MODEL for Mantle.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/bedrock.erl").
3> bedrock:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/bedrock.erl").
bedrock:run().
```

Local HTTPS fixture output for the prompt `Say hello!`:

````text
Local Mantle reply
````
""".

-export([run/0]).

-doc "Send a Responses request to Amazon Bedrock.".
-spec run() -> ok.
run() ->
    % Select the Mantle endpoint for Responses. Use a model identifier available in this
    % region.
    {ok, Provider} = openai_providers:bedrock(#{
        region => list_to_binary(os:getenv("AWS_REGION", "us-west-2")), endpoint => mantle
    }),
    {ok, Client} = openai:new(#{provider => Provider}),
    try
        {ok, Response} = openai_responses:create(Client, #{
            model => list_to_binary(os:getenv("BEDROCK_RESPONSES_MODEL")), input => <<"Say hello!">>
        }),
        io:format("~ts~n", [openai_response:output_text(Response)])
    after
        ok = openai:close(Client)
    end.
