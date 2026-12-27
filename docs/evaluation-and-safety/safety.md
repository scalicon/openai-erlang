# Moderation and safety

Check text before routing it to a model or another user. Treat the moderation result as an input to your application policy.

## Route flagged text to review

```erlang
moderate(Client, Text) ->
    {ok, Response} = openai_moderations:create(Client, #{
        model => <<"omni-moderation-latest">>,
        input => Text
    }),
    #{<<"results">> := [Result]} = openai_response:to_map(Response),
    case Result of
        #{<<"flagged">> := true, <<"categories">> := Categories} ->
            {review, Categories};
        #{<<"flagged">> := false} ->
            allow
    end.
```

## Keep decisions separate

For a single input expect one result. Handle an API error separately from an unflagged result. Keep sensitive text out of logs. Safety alerts and cases require authorized access to existing records. Content provenance answers a different question about media origin and does not replace a moderation decision.

## Related guides

- [Session evaluation](evaluation.md)
- [Verify and unwrap](../webhooks/verify-and-unwrap.md)
- [API · Basic resources](../API.md#basic-resources)
- [CONTRACTS · Resource-specific behavior](../CONTRACTS.md#resource-specific-behavior)
- [basic_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/basic_resources.erl)

## Official documentation

- [Moderation](https://developers.openai.com/api/docs/guides/moderation)
- [Safety enforcement notifications](https://developers.openai.com/api/docs/guides/safety-enforcement)
- [Content provenance](https://developers.openai.com/api/docs/guides/content-provenance)
