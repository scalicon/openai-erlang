%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(providers).

-moduledoc """
Public provider requests to a supplied local HTTPS fixture, with fake credentials.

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
Local provider GET: ok
Local provider GET: ok
Local provider GET: ok
````
""".

-export([run/2, run_google/3, run_shared_google/3, run_native_aws/3, run_clients/2]).

-doc "One public local signed GET using a deliberately configured fake AWS profile.".
-spec run_native_aws(binary(), binary(), binary()) -> ok.
run_native_aws(BaseURL, CAFile, Profile) ->
    % Keep the provider credentials separate from the certificate used to trust the local
    % peer.
    {ok, Provider} = openai_providers:bedrock(#{
        base_url => BaseURL,
        region => <<"us-east-1">>,
        api_key => null,
        profile => Profile
    }),
    {ok, Client} = openai:new(#{
        provider => Provider,
        tls => #{cacertfile => CAFile},
        trust_env => false,
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        {ok, #{}} = openai:get(Client, <<"/models">>, #{response_mode => json}),
        io:format("Local native AWS profile signed GET: ok~n")
    after
        ok = openai:close(Client)
    end.

-doc "Send three local GETs using Vertex bearer, Bedrock bearer and Bedrock SigV4.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Vertex} = openai_providers:vertex(#{
        base_url => BaseURL,
        token_provider => fun() ->
            <<"fake-vertex-token">>
        end
    }),
    {ok, Bedrock} = openai_providers:bedrock(#{
        base_url => BaseURL, api_key => <<"fake-bedrock-token">>
    }),
    {ok, Signed} = openai_providers:bedrock(#{
        base_url => BaseURL,
        region => <<"us-east-1">>,
        access_key_id => <<"FAKEACCESS">>,
        secret_access_key => <<"fake-secret">>
    }),
    lists:foreach(
        fun(Provider) ->
            {ok, Client} = openai:new(#{
                provider => Provider,
                webhook_secret => <<>>,
                tls => #{cacertfile => CAFile},
                trust_env => false,
                max_retries => 0,
                total_timeout_ms => 5000
            }),
            try
                {ok, #{<<"data">> := []}} = openai:get(Client, <<"/models">>, #{
                    response_mode => json
                }),
                io:format("Local provider GET: ok~n")
            after
                ok = openai:close(Client)
            end
        end,
        [Vertex, Bedrock, Signed]
    ).

-doc "One public local Vertex GET after a synthetic service-account HTTPS exchange.".
-spec run_google(binary(), binary(), map()) -> ok.
run_google(BaseURL, CAFile, Info) ->
    {ok, Provider} = openai_providers:vertex(#{
        base_url => BaseURL,
        credentials => #{info => Info, tls => #{cacertfile => CAFile}, trust_env => false}
    }),
    {ok, Client} = openai:new(#{
        provider => Provider,
        tls => #{cacertfile => CAFile},
        trust_env => false,
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        {ok, #{}} = openai:get(Client, <<"/models">>, #{response_mode => json}),
        io:format("Local Google service-account exchange/API: ok~n")
    after
        ok = openai:close(Client)
    end.

-doc "Reuse an explicitly owned Google Auth across two independently closed HTTP Clients.".
-spec run_shared_google(binary(), binary(), map()) -> ok.
run_shared_google(BaseURL, CAFile, Info) ->
    {ok, Auth} = openai_auth:new(#{
        google_credentials => #{
            info => Info,
            tls => #{cacertfile => CAFile},
            trust_env => false
        }
    }),
    try
        {ok, Provider} = openai_providers:vertex(#{base_url => BaseURL, credentials => Auth}),
        lists:foreach(
            fun(_) ->
                {ok, Client} = openai:new(#{
                    provider => Provider,
                    tls => #{cacertfile => CAFile},
                    trust_env => false,
                    max_retries => 0,
                    total_timeout_ms => 5000
                }),
                try
                    {ok, #{}} = openai:get(Client, <<"/models">>, #{response_mode => json})
                after
                    ok = openai:close(Client)
                end
            end,
            [1, 2]
        ),
        io:format("Explicit Google Auth shared across independent HTTP lifetimes: ok~n")
    after
        ok = openai_auth:close(Auth)
    end.

-doc "Two Responses requests through development Azure/legacy Bedrock adapters to a supplied local fixture.".
-spec run_clients(binary(), binary()) -> ok.
run_clients(BaseURL, CAFile) ->
    lists:foreach(
        fun(Adapter) ->
            Options = #{
                base_url => BaseURL,
                api_key => <<"fake-local-only">>,
                tls => #{cacertfile => CAFile},
                trust_env => false,
                max_retries => 0,
                total_timeout_ms => 5000
            },
            ProviderOptions =
                case Adapter of
                    openai_azure -> Options#{api_version => <<"fixture-version">>};
                    openai_bedrock -> Options
                end,
            {ok, Client} = Adapter:new(ProviderOptions),
            try
                {ok, Response} = openai_responses:create(Client, #{
                    model => <<"fixture-model">>,
                    input => <<"Say exactly OK.">>,
                    max_output_tokens => 64,
                    store => false
                }),
                #{<<"id">> := <<"fixture-response">>} = openai_response:to_map(Response),
                io:format("~p local Responses: ok~n", [Adapter])
            after
                ok = openai:close(Client)
            end
        end,
        [openai_azure, openai_bedrock]
    ).
