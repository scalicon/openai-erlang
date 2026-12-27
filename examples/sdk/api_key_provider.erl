%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(api_key_provider).

-moduledoc """
Client creation stores a user callback without evaluating it.

No cloud credentials are needed.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/api_key_provider.erl").
3> api_key_provider:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/api_key_provider.erl").
api_key_provider:run().
```

Example output:

````text
Client created; the credential callback has not been evaluated.
````
""".

-export([run/0]).

-doc "Client creation stores a user callback without evaluating it.".
-spec run() -> ok.
run() ->
    % A provider is evaluated when a request needs credentials, not when creating the
    % client.
    {ok, _} = application:ensure_all_started(openai),
    Provider = fun() ->
        <<"fake-example-provider-key">>
    end,
    {ok, Client} = openai:new(#{api_key => Provider}),
    try
        io:format("Client created; the credential callback has not been evaluated.~n")
    after
        ok = openai:close(Client)
    end.
