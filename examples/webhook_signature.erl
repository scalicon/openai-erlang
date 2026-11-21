%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(webhook_signature).

-moduledoc "Synthetic local signing/verification; not an authentic OpenAI webhook delivery.".

-export([run/0]).

-spec run() -> ok.
run() ->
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
