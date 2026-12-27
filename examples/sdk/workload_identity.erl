%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(workload_identity).

-moduledoc """
Local subject exchange, explicit shared Auth, invalidation and independent close.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file. The modules share one sequence of fixture responses, so run the entire block in order.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/providers.erl").
2> c("examples/sdk/workload_identity.erl").
3> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/providers.erl").
c("examples/sdk/workload_identity.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    ModelsStep = #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => <<"{\\"data\\":[]}">>
        }
    },
    TokenStep = #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => <<"{\\"access_token\\":\\"fake-openai-token\\",\\"expires_in\\":3600}">>
        }
    },
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/models">> => lists:duplicate(6, ModelsStep),
            <<"/oauth/token">> => lists:duplicate(2, TokenStep)
        }
    }),
    CAFile = <<"_checkout/tmp/client-examples/auth-example-ca.pem">>,
    try
        PEM = public_key:pem_encode([
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ]),
        ok = file:write_file(CAFile, PEM),
        BaseURL = <<(maps:get(url, Fixture))/binary, "v1">>,
        ExchangeURL = <<(maps:get(url, Fixture))/binary, "oauth/token">>,
        ok = providers:run(BaseURL, CAFile),
        ok = workload_identity:run(BaseURL, ExchangeURL, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        ok = file:delete(CAFile)
    end
end)().
```

Example output:

````text
Local exchange/cache/invalidation and borrowed Auth lifetime: ok
````
""".

-export([run/3, run_x509/3, metadata_descriptors/0]).

-doc "Use supplied local API/exchange URLs and CA; send three GETs and two synthetic exchanges.".
-spec run(binary(), binary(), binary()) -> ok.
run(BaseURL, ExchangeURL, CAFile) ->
    % Observe when the SDK asks for a subject token and when it can reuse cached
    % credentials.
    {ok, _} = application:ensure_all_started(openai),
    Parent = self(),
    Identity = #{
        identity_provider_id => <<"idp_fake">>,
        service_account_id => <<"sa_fake">>,
        provider => #{
            token_type => jwt,
            get_token => fun() ->
                Parent ! subject_called,
                <<"fake-subject">>
            end
        }
    },
    {ok, Auth} = openai_auth:new(Identity, #{
        token_exchange_url => ExchangeURL,
        tls => #{cacertfile => CAFile},
        trust_env => false
    }),
    try
        {ok, Client} = openai:new(#{
            workload_identity => Auth,
            base_url => BaseURL,
            admin_api_key => <<>>,
            organization => <<>>,
            project => <<>>,
            webhook_secret => <<>>,
            tls => #{cacertfile => CAFile},
            trust_env => false,
            max_retries => 0,
            total_timeout_ms => 5000
        }),
        try
            no_callback(),
            {ok, _} = openai:get(Client, <<"/models">>, #{response_mode => json}),
            called(),
            {ok, CopiedClient} = openai:copy(Client, #{}),
            {ok, _} = openai:get(CopiedClient, <<"/models">>, #{response_mode => json}),
            no_callback(),
            ok = openai_auth:invalidate_token(Auth),
            {ok, _} = openai:get(CopiedClient, <<"/models">>, #{response_mode => json}),
            called(),
            ok = openai:close(CopiedClient),
            true = openai:is_closed(Client),
            {ok, _} = openai_auth:get_token(Auth),
            no_callback(),
            io:format("Local exchange/cache/invalidation and borrowed Auth lifetime: ok~n")
        after
            ok = openai:close(Client)
        end
    after
        ok = openai_auth:close(Auth)
    end.

-doc "Require the subject callback to run.".
-spec called() -> ok.
called() ->
    receive
        subject_called -> ok
    after 2000 -> error(subject_not_evaluated)
    end.

-doc "One public local X.509 GET, with supplied fake certificate settings and controlled HTTPS proxy.".
-spec run_x509(binary(), openai_tls:settings(), openai_client:proxy()) -> ok.
run_x509(BaseURL, TLSOptions, ProxyOptions) ->
    {ok, Client} = openai:new(#{
        workload_identity => #{
            type => x509,
            identity_provider_id => <<"idp_fake">>,
            service_account_id => <<"sa_fake">>
        },
        base_url => BaseURL,
        tls => TLSOptions,
        proxy => ProxyOptions,
        trust_env => false,
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        {ok, #{}} = openai:get(Client, <<"/models">>, #{response_mode => json}),
        io:format("Local protected X.509 exchange/API: ok~n")
    after
        ok = openai:close(Client)
    end.

-doc "Create lazy metadata descriptors only; no request to instance metadata or OpenAI.".
-spec metadata_descriptors() -> ok.
metadata_descriptors() ->
    {ok, _GCPProvider} = openai_auth:gcp_id_token_provider(#{
        audience => <<"https://example.invalid/">>
    }),
    {ok, _Azure} = openai_auth:azure_managed_identity_token_provider(#{
        client_id => <<"fake-client">>
    }),
    io:format("Lazy metadata descriptors, no network: ok~n").

-doc "Check that the subject callback was not evaluated.".
-spec no_callback() -> ok.
no_callback() ->
    receive
        subject_called -> error(unexpected_subject_evaluation)
    after 0 -> ok
    end.
