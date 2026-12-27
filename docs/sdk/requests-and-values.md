# Requests and response values

Use a resource function when you want an SDK response and a direct HTTP helper when you need a JSON value. The same model lookup illustrates the difference.

## Keep metadata or extract JSON

```erlang
inspect_model(Client, ModelId) ->
    {ok, Reply} = openai_models:retrieve(Client, ModelId),
    #{<<"id">> := Id} = openai_response:to_map(Reply),
    {Id, openai_response:request_id(Reply)}.

list_json(Client) ->
    {ok, #{<<"data">> := Models}} = openai:get(Client, <<"/models">>, #{
        response_mode => json,
        security => #{bearer_auth => true}
    }),
    Models.
```

## Choose the representation

The buffered response is immutable and needs no close. Use binary keys for decoded JSON. A missing key differs from a key whose value is `null`. For options such as default query parameters, `undefined` inherits the earlier value and `omit` removes it. Use the documented field contract before sending a JSON null.

## Related guides

- [Lazy bodies and cleanup](bodies.md)
- [Pagination](pagination.md)
- [API · Response values](../API.md#response-values)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)
- [basic_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/basic_resources.erl)
- [public_requests.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/public_requests.erl)

## Official documentation

- [API Overview](https://developers.openai.com/api/reference/overview)
