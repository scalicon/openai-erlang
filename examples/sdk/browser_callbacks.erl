%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(browser_callbacks).

-moduledoc """
A local Browser toolset with a read-only synthetic callback. No browser, network, files, script or device is opened; replace callbacks explicitly to integrate an application-owned driver.

No cloud credentials are needed.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/browser_callbacks.erl").
3> browser_callbacks:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/browser_callbacks.erl").
browser_callbacks:run().
```

Example output:

````text
#{<<"call_id">> => <<"local-call">>,
  <<"output">> =>
      [#{<<"text">> =>
             <<"{\\"ok\\":true,\\"result\\":null,\\"state\\":{\\"tabs\\":[{\\"active\\":true,\\"id\\":\\"local-tab\\",\\"title\\":\\"Local fixture\\",\\"url\\":\\"about:blank\\"}]}}">>,
         <<"type">> => <<"input_text">>}],
  <<"type">> => <<"function_call_output">>}
````
""".

-export([run/0]).

-doc "A local Browser toolset with a read-only synthetic callback. No browser, network, files, script or device is opened; replace callbacks explicitly to integrate an application-owned driver.".
-spec run() -> map().
run() ->
    % The application decides how to handle browser actions. This driver uses synthetic
    % state.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    Driver = #{
        state => fun() ->
            #{
                <<"tabs">> => [
                    #{
                        <<"id">> => <<"local-tab">>,
                        <<"title">> => <<"Local fixture">>,
                        <<"url">> => <<"about:blank">>,
                        <<"active">> => true
                    }
                ]
            }
        end
    },
    try
        {ok, Browser} = openai_browser_tools:new(Client, #{
            driver => Driver, members => [<<"list_tabs">>]
        }),
        try
            {ok, Output} = openai_browser_tools:execute(
                Browser,
                #{
                    <<"type">> => <<"function_call">>,
                    <<"call_id">> => <<"local-call">>,
                    <<"name">> => <<"browser_list_tabs">>,
                    <<"arguments">> => <<"{}">>
                },
                #{}
            ),
            Output
        after
            {ok, #{status := closed}} = openai_browser_tools:close(Browser)
        end
    after
        ok = openai:close(Client)
    end.
