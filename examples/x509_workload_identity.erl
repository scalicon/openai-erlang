%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(x509_workload_identity).

-moduledoc """
Choose workload identity or the default environment key.

Requires OPENAI_API_KEY and access to the selected model or resource. Output uses key authentication. For OPENAI_AUTH_MODE=x509, unset OPENAI_API_KEY and set OPENAI_MTLS_CERTIFICATE_CHAIN, OPENAI_MTLS_PRIVATE_KEY, OPENAI_IDENTITY_PROVIDER_ID and OPENAI_SERVICE_ACCOUNT_ID. The certificate flow requires separate access.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/x509_workload_identity.erl").
3> x509_workload_identity:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/x509_workload_identity.erl").
x509_workload_identity:run().
```

Example output (model responses vary):

````text
Hi! How can I help?
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Choose workload identity or the default environment key.".
-spec run() -> ok.
run() ->
    % Choose a single credential source before constructing the client.
    Options =
        case os:getenv("OPENAI_AUTH_MODE", "api_key") of
            "api_key" ->
                #{};
            "x509" ->
                TLS = #{
                    certfile => list_to_binary(os:getenv("OPENAI_MTLS_CERTIFICATE_CHAIN")),
                    keyfile => list_to_binary(os:getenv("OPENAI_MTLS_PRIVATE_KEY"))
                },
                #{
                    tls => TLS,
                    workload_identity => #{
                        type => x509,
                        identity_provider_id => list_to_binary(
                            os:getenv("OPENAI_IDENTITY_PROVIDER_ID")
                        ),
                        service_account_id => list_to_binary(os:getenv("OPENAI_SERVICE_ACCOUNT_ID"))
                    }
                }
        end,
    {ok, Client} = openai:new(Options#{}),
    try
        {ok, Response} = openai_responses:create(Client, #{
            input => <<"Hello!">>, model => ?MODEL, store => false
        }),
        io:format("~ts~n", [openai_response:output_text(Response)])
    after
        ok = openai:close(Client)
    end.
