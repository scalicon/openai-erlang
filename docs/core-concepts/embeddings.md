# Embeddings

An embedding represents text as a vector. To rank two short documents against a query, embed all three inputs with the same model and compare their dot products. The model returns normalized vectors.

## Rank two passages

```erlang
rank(Client, Query, Left, Right) ->
    {ok, Response} = openai_embeddings:create(Client, #{
        model => <<"text-embedding-3-small">>,
        input => [Query, Left, Right],
        encoding_format => <<"float">>
    }),
    #{<<"data">> := Data} = openai_response:to_map(Response, #{mode => native}),
    Vectors = maps:from_list([{I, V} || #{<<"index">> := I, <<"embedding">> := V} <- Data]),
    #{0 := Q, 1 := A, 2 := B} = Vectors,
    lists:reverse(lists:sort([{dot(Q, A), Left}, {dot(Q, B), Right}])).

dot(A, B) ->
    lists:sum(lists:zipwith(fun(X, Y) -> X * Y end, A, B)).
```

## Reuse vectors

The first pair has the larger score. For a larger collection, compute document vectors once and embed only the query at search time. Keep the model and dimensions with the index so a new query uses the same vector space.

## Runnable examples

- [embeddings.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/embeddings.erl) — Embed two texts and compare vector dimensions
- [embedding_queue.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/embedding_queue.erl) — Apply a token budget to pre-tokenized jobs offline

## Related guides

- [Vector stores and file search](../files-and-retrieval/retrieval.md)
- [Batch jobs](../batch/batch.md)
- [API · Basic resources](../API.md#basic-resources)
- [HELPERS · Embedding billing](../HELPERS.md#embedding-billing)
- [basic_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/basic_resources.erl) — Local fixture

## Official documentation

- [Vector embeddings](https://developers.openai.com/api/docs/guides/embeddings)
