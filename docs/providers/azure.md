# Azure OpenAI

For an Azure deployment, configure the resource endpoint and API version once. Pass the deployment name in the request's `model` field. Use the name assigned by your Azure administrator, which can differ from the model family.

## Send a chat request

Supply the HTTPS resource endpoint without a deployment suffix and an API key obtained from your secret store.

```erlang
ask(Endpoint, Version, Key, Deployment, Question) ->
    {ok, Client} = openai_azure:new(#{
        azure_endpoint => Endpoint,
        api_version => Version,
        api_key => Key
    }),
    try
        {ok, Reply} = openai_chat_completions:create(Client, #{
            model => Deployment,
            messages => [
                #{
                    <<"role">> => <<"user">>,
                    <<"content">> => Question
                }
            ]
        }),
        #{<<"choices">> := [Choice | _]} = openai_response:to_map(Reply),
        maps:get(<<"message">>, Choice)
    after
        ok = openai:close(Client)
    end.
```

## Choose the credential and route

For deployment-specific operations the Azure client builds the deployment path and supplies `api-version`. To target one deployment consistently, configure `azure_deployment` at construction. Do not add a second deployment segment to the URL. For Microsoft Entra access use an Azure AD token or token provider instead of the key. The Azure client rejects non-null `workload_identity`. See [provider options](../API.md#azure-and-legacy-bedrock-clients).

## Runnable examples

- [azure.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/azure.erl) — Compare model and deployment routing
- [azure_ad.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/azure_ad.erl) — Supply an Azure AD token
- [azure_realtime.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/realtime/azure_realtime.erl) — Open a Realtime deployment

## Related guides

- [Workload identity](workload.md)
- [Authentication](../first-steps/credentials.md)
- [API · HTTP providers](../API.md#http-providers)
- [CONTRACTS · Authentication](../CONTRACTS.md#authentication)

- [providers.erl · configure provider clients](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/providers.erl)

## Official documentation

- [API Overview](https://developers.openai.com/api/reference/overview)
- [Azure client in the OpenAI Python SDK](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/src/openai/lib/azure.py)
