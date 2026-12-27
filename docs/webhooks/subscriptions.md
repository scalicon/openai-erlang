# Subscriptions and rotation

Register a publicly reachable HTTPS receiver for selected event types. Keep the signing secret in a secret manager and configure the receiver before requesting a sample delivery.

## Register and test separately

Use a client with endpoint-management permissions. Check existing endpoints before repeating an unconfirmed registration to avoid duplicate deliveries. The `SaveSecret` callback must persist the secret securely and return `ok`.

```erlang
register_endpoint(Client, Url, SaveSecret) ->
    {ok, Created} = openai_webhooks:create(
        Client,
        #{
            name => <<"Completed responses">>,
            url => Url,
            event_types => [<<"response.completed">>]
        },
        #{max_retries => 0}
    ),
    #{<<"id">> := Id, <<"signing_secret">> := Secret} = openai_response:to_map(Created),
    ok = SaveSecret(Id, Secret),
    Id.

send_sample(Client, Id) ->
    {ok, Result} = openai_webhooks:test(Client, Id, #{
        event_type => <<"response.completed">>
    }),
    openai_response:to_map(Result).
```

## Rotate without losing deliveries

Verify that the receiver accepted the signed sample. Rotate once per endpoint. Have `Install` atomically add the new secret to the receiver's secure key store alongside the old one and return `ok`. Never print a secret or the raw response, including on failure.

```erlang
rotate(Client, Id, Install) ->
    Params = #{keep_old_secret_active_for_24_hours => true},
    Options = #{max_retries => 0},
    case openai_webhooks:rotate_secret(Client, Id, Params, Options) of
        {ok, Response} ->
            Secret = maps:get(<<"signing_secret">>, openai_response:to_map(Response)),
            Install(Id, Secret);
        {error, _} ->
            {error, rotation_unconfirmed}
    end.
```

The third argument holds the request parameters and the fourth holds request options. A lost reply can hide a successful rotation. Retrying the POST could rotate the secret again, so this request disables automatic retries. If the outcome is uncertain, check the endpoint and receiver before attempting another rotation. Allow verification with either secret during the 24-hour overlap, test the new key, then remove the old key when the overlap expires. If installation fails, alert the operator immediately and reconcile the rotation before retrying. Delete disposable endpoints when finished.

## Related guides

- [Verify and unwrap](verify-and-unwrap.md)
- [API · Webhooks](../API.md#webhooks)
- [CONTRACTS · Webhook verification](../CONTRACTS.md#webhook-verification)
- [webhook_signature.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/webhook_signature.erl) — Verify a synthetic delivery locally

## Official documentation

- [Webhooks events](https://developers.openai.com/api/reference/resources/webhooks)
