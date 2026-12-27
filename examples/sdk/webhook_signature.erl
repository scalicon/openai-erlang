%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(webhook_signature).

-moduledoc """
Synthetic local signing/verification; not an authentic OpenAI webhook delivery.

No cloud credentials are needed.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/webhook_signature.erl").
3> webhook_signature:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/webhook_signature.erl").
webhook_signature:run().
```

Example output:

````text
Synthetic signature accepted, tampering rejected; no network requests.
````
""".

-export([run/0]).

-doc "Synthetic local signing/verification; not an authentic OpenAI webhook delivery.".
-spec run() -> ok.
run() ->
    % Verify the original bytes before testing how a modified payload fails verification.
    {ok, _} = application:ensure_all_started(openai),
    Secret = <<"synthetic-example-secret">>,
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        webhook_secret => Secret,
        trust_env => false
    }),
    try
        %% In an HTTP receiver, preserve the original body and signature headers.
        Body = <<"{ \"message\": \"hello\" }">>,
        ID = <<"evt_synthetic">>,
        Timestamp = integer_to_binary(erlang:system_time(second)),
        Signature = base64:encode(
            crypto:mac(
                hmac,
                sha256,
                Secret,
                [ID, <<".">>, Timestamp, <<".">>, Body]
            )
        ),
        Headers = [
            {<<"webhook-id">>, ID},
            {<<"webhook-timestamp">>, Timestamp},
            {<<"webhook-signature">>, <<"v1,", Signature/binary>>}
        ],
        ok = openai_webhooks:verify_signature(Client, Body, Headers),
        %% Development unwrap is local too; these are synthetic bytes, not a
        %% live delivery. The immutable Response has no close/release operation.
        {ok, Event} = openai_webhooks:unwrap(Client, Body, Headers),
        #{<<"message">> := <<"hello">>} = openai_response:to_map(Event),
        Body = openai_response:body(Event),
        {ok, Derived} = openai:copy(Client, #{webhook_secret => <<"other-synthetic-secret">>}),
        ok = openai_webhooks:verify_signature(Derived, Body, Headers, #{secret => Secret}),
        {error, #{kind := invalid_webhook_signature}} =
            openai_webhooks:verify_signature(Client, <<Body/binary, " ">>, Headers),
        ok = openai:close(Client),
        ok = openai_webhooks:verify_signature(Client, Body, Headers),
        io:format("Synthetic signature accepted, tampering rejected; no network requests.~n")
    after
        ok = openai:close(Client)
    end.
