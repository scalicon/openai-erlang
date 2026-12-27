%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(retries).

-moduledoc """
Observe two server-directed waits and the final attempt count.

Offline with no credentials.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/offline_transport.erl").
3> c("examples/retries.erl").
4> retries:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/retries.erl").
retries:run().
```

Example output:

````text
Retry 429
Retry 503
Attempts: 3
Models: 0
````
""".

-export([run/0]).

-doc "Observe two server-directed waits and the final attempt count.".
-spec run() -> ok.
run() ->
    % The adapter returns 429, then 503, then success. Observe both waits and one final
    % summary.
    Options = offline_transport:options([
        {429, #{}}, {503, #{}}, {200, #{object => <<"list">>, data => []}}
    ]),
    {ok, Client} = openai:new(Options#{
        max_retries => 2,
        on_retry => fun(#{status_code := Status}) -> io:format("Retry ~p~n", [Status]) end,
        on_call_finished => fun(#{attempts_sent := Attempts}) ->
            io:format("Attempts: ~p~n", [Attempts])
        end
    }),
    try
        {ok, Page} = openai_models:list(Client),
        io:format("Models: ~p~n", [length(openai_page:items(Page))])
    after
        ok = openai:close(Client)
    end.
