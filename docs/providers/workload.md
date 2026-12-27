# Workload identity

Federation lets a workload exchange a short-lived identity assertion for OpenAI access. Configure the trust relationship and service account before making requests. The assertion must match the configured issuer and audience.

## Exchange an application-supplied JWT

Pass a zero-argument function that obtains a current subject token. The SDK exchanges it when needed. The caller owns both the auth handle and the client.

```erlang
models(ProviderId, AccountId, SubjectToken) ->
    {ok, Auth} = openai_auth:new(#{
        identity_provider_id => ProviderId,
        service_account_id => AccountId,
        provider => #{
            token_type => jwt,
            get_token => SubjectToken
        }
    }),
    try
        {ok, Client} = openai:new(#{workload_identity => Auth}),
        try
            {ok, Page} = openai_models:list(Client),
            openai_page:items(Page)
        after
            ok = openai:close(Client)
        end
    after
        ok = openai_auth:close(Auth)
    end.
```

## Share the exchange safely

In a long-running application reuse the client and its auth handle across requests. Close borrowing clients before closing Auth. Avoid simultaneous API-key configuration. Do not log the subject assertion, exchanged token or credential callback results.

## Runnable examples

- [x509_workload_identity.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/x509_workload_identity.erl) — Configure an enrolled X.509 identity

## Related guides

- [Authentication](../first-steps/credentials.md)
- [Organizations and projects](../administration/overview.md)
- [API · Subject workload authentication](../API.md#subject-workload-authentication)
- [CONTRACTS · Authentication](../CONTRACTS.md#authentication)
- [workload_identity.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/workload_identity.erl) — Local fixture

## Official documentation

- [Workload identity federation](https://developers.openai.com/api/docs/guides/workload-identity-federation)
