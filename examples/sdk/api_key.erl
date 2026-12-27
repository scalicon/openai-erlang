%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(api_key).

-moduledoc """
Local Client lifecycle using only the public API and a fake key.

No cloud credentials are needed.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/api_key.erl").
3> api_key:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/api_key.erl").
api_key:run().
```

Example output:

````text
Derived Client closed the shared context; no network requests made.
````
""".

-export([run/0, run_tls/3]).

-doc "Local Client lifecycle using only the public API and a fake key.".
-spec run() -> ok.
run() ->
    % Copies share the same context. Closing a view ends the shared client lifetime.
    {ok, _} = application:ensure_all_started(openai),
    %% Explicit URLs take precedence over OPENAI_BASE_URL; no connection is opened.
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        admin_api_key => <<"fake-admin-key">>,
        base_url => <<"https://example.com/v1">>,
        organization => <<"org-example">>,
        project => <<"proj-example">>,
        timeout => #{connect => 5000, read => 30000, write => 30000, pool => 600000},
        total_timeout_ms => null,
        max_retries => 2,
        default_headers => [{<<"X-Example">>, <<"base">>}],
        default_query => #{<<"example">> => [<<"base">>, <<"second">>]}
    }),
    try
        {ok, Derived} = openai:with_options(Client, #{
            %% Disable phases independently from the optional total budget.
            timeout => null,
            total_timeout_ms => 30000,
            %% Disable retries for this handle; the original retains its budget.
            max_retries => 0,
            admin_api_key => <<"fake-derived-admin-key">>,
            base_url => <<"https://example.com/custom///">>,
            organization => <<"org-derived">>,
            project => <<"proj-derived">>,
            default_headers => [{<<"X-Example">>, <<"derived">>}],
            default_query => #{<<"example">> => [<<"derived">>]}
        }),
        %% Named HTTP routing only; selecting an endpoint does not open a connection.
        {ok, Regional} = openai:with_options(Derived, #{data_residency => <<"eu">>}),
        {ok, Replaced} = openai:with_options(Regional, #{
            base_url => <<"https://example.com/v1">>,
            set_default_headers => [],
            set_default_query => #{}
        }),
        %% Typed transport options replace backend injection. This opens no proxy connection.
        {ok, Transport} = openai:with_options(Replaced, #{
            follow_redirects => false,
            max_redirects => 3,
            trust_env => false,
            tls => #{},
            proxy => #{
                url => <<"https://localhost:8443">>,
                auth => {<<"fake-user">>, <<"fake-password">>}
            }
        }),
        ok = openai:close(Transport),
        io:format("Derived Client closed the shared context; no network requests made.~n")
    after
        ok = openai:close(Client)
    end.

-doc "Load existing local CA/client PEM files using public options; make no request.".
-spec run_tls(binary(), binary(), binary()) -> ok.
run_tls(CAFile, CertFile, KeyFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        trust_env => false,
        tls => #{cacertfile => CAFile, certfile => CertFile, keyfile => KeyFile}
    }),
    try
        io:format("TLS material loaded; no network requests made.~n")
    after
        ok = openai:close(Client)
    end.
