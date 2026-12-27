%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(mtls_httpx).

-moduledoc """
List the number of files on one page over mutual TLS.

Set OPENAI_API_KEY, OPENAI_MTLS_CERTIFICATE_CHAIN and OPENAI_MTLS_PRIVATE_KEY for an mTLS-enabled account.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/mtls_httpx.erl").
3> mtls_httpx:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/mtls_httpx.erl").
mtls_httpx:run().
```

No recorded output. This requires a configured external account or session.
""".

-export([run/0]).

-doc "List the number of files on one page over mutual TLS.".
-spec run() -> ok.
run() ->
    % The certificate authenticates the TLS client. The API key still identifies the
    % OpenAI project.
    TLS = #{
        certfile => list_to_binary(os:getenv("OPENAI_MTLS_CERTIFICATE_CHAIN")),
        keyfile => list_to_binary(os:getenv("OPENAI_MTLS_PRIVATE_KEY"))
    },
    {ok, Client} = openai:new(#{
        tls => TLS,
        base_url => <<"https://mtls.api.openai.com/v1">>,
        follow_redirects => false
    }),
    try
        {ok, Page} = openai_files:list(Client, #{}),
        io:format("Files on page: ~p~n", [length(openai_page:items(Page))])
    after
        ok = openai:close(Client)
    end.
