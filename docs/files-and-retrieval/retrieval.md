# Vector stores and file search

A vector store indexes files for semantic search. Start with a store you own and a file already uploaded for indexing. Keep the store ID and file ID separate.

## Attach the file and search after indexing

```erlang
index_and_search(Client, StoreId, FileId, Query) ->
    Ids = #{
        vector_store_id => StoreId,
        file_id => FileId
    },
    {ok, File} = openai_vector_stores_files:create_and_poll(
        Client, Ids, #{}, #{max_wait_ms => 60000}
    ),
    case openai_response:to_map(File) of
        #{<<"status">> := <<"completed">>} ->
            {ok, Results} = openai_vector_stores:search(Client, StoreId, #{query => Query}),
            openai_page:items(Results);
        Other ->
            {not_indexed, Other}
    end.
```

## Inspect the matches

Check the returned scores and content before presenting passages. To have the model compose a cited answer, use the same store ID with [file search](../tools/overview.md). A polling timeout does not undo attachment. Check the file status before trying to attach it again. Removing a store attachment and deleting the original File are separate decisions.

## Related guides

- [Files and uploads](files.md)
- [Embeddings](../core-concepts/embeddings.md)
- [API · Batches and vector stores](../API.md#batches-and-vector-stores)
- [HELPERS · Vector-store workflows](../HELPERS.md#vector-store-workflows)
- [vector_stores.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/vector_stores.erl)

## Official documentation

- [Retrieval](https://developers.openai.com/api/docs/guides/retrieval)
- [File search](https://developers.openai.com/api/docs/guides/tools-file-search)
