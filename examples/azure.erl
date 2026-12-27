%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(azure).

-moduledoc """
Compare model routing with a deployment-bound Azure client.

Set AZURE_OPENAI_ENDPOINT, OPENAI_API_VERSION, AZURE_OPENAI_API_KEY and AZURE_OPENAI_DEPLOYMENT_NAME.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/azure.erl").
3> azure:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/azure.erl").
azure:run().
```

The two requests use the same deployment. The second client binds it at creation, so the model placeholder does not select the route. Local llm-mock output (excerpts from both JSON responses):

````text
% ...
        "content": "Echo: How do I output all files in a directory using Python?",
% ...
  "model": "example-deploy",
% ...
        "content": "Echo: How do I output all files in a directory using Python?",
% ...
  "model": "<ignored>",
% ...
````
""".

-export([run/0]).

-doc "Compare model routing with a deployment-bound Azure client.".
-spec run() -> ok.
run() ->
    Deployment = list_to_binary(os:getenv("AZURE_OPENAI_DEPLOYMENT_NAME")),
    Options = #{},
    % Deployment binding is selected at client creation.
    ask(Options, Deployment),
    ask(Options#{azure_deployment => Deployment}, <<"<ignored>">>).

-doc "Send the same prompt using the selected routing mode and close its client.".
-spec ask(map(), binary()) -> ok.
ask(Options, Model) ->
    {ok, Client} = openai_azure:new(Options),
    try
        {ok, Response} = openai_chat_completions:create(Client, #{
            model => Model,
            messages => [
                #{
                    <<"role">> => <<"user">>,
                    <<"content">> => <<"How do I output all files in a directory using Python?">>
                }
            ]
        }),
        io:format("~ts~n", [openai_response:to_json(Response)])
    after
        ok = openai:close(Client)
    end.
