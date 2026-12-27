# Pagination

List a small number of files and fetch another page only when the user asks for it. Keep the page value alongside the displayed items so the SDK can construct the continuation request.

## Move forward one page

```erlang
first(Client) ->
    {ok, Page} = openai_files:list(Client, #{limit => 10}),
    {openai_page:items(Page), Page}.

more(Page) ->
    case openai_page:has_next_page(Page) of
        true ->
            {ok, Next} = openai_page:get_next_page(Page),
            {openai_page:items(Next), Next};
        false ->
            done;
        {error, _} = Error ->
            Error
    end.
```

## Preserve the original query

Reading the current page is local. Fetching the next page uses the original client, so keep it open. Do not infer exhaustion from a short or empty page. Token-based endpoints can supply a valid continuation even without items. Inspect [pagination contracts](../CONTRACTS.md#pagination) before writing a loop.

## Related guides

- [Requests and response values](requests-and-values.md)
- [Files and uploads](../files-and-retrieval/files.md)
- [API · Pagination and list resources](../API.md#pagination-and-list-resources)
- [CONTRACTS · Pagination](../CONTRACTS.md#pagination)
- [pagination.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/pagination.erl)

## Official documentation

- [API Overview](https://developers.openai.com/api/reference/overview)
