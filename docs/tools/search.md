# Web search

For a current question, ask the model to search the web and return the sources next to its answer.

## Return the text and citations

```erlang
news(Client) ->
    {ok, Reply} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        store => false,
        tools => [#{<<"type">> => <<"web_search">>}],
        input => <<"Find a positive news story from today and cite the source.">>
    }),
    #{<<"output">> := Items} = openai_response:to_map(Reply),
    Citations = [
        Citation
     || #{<<"type">> := <<"message">>, <<"content">> := Parts} <- Items,
        #{<<"annotations">> := Notes} <- Parts,
        #{<<"type">> := <<"url_citation">>} = Citation <- Notes
    ],
    {openai_response:output_text(Reply), Citations}.
```

## Display the sources

Use the title and URL to present visible, clickable links. Citation offsets refer to their original text part. Preserve those boundaries if rendering inline links. An empty citation list is not evidence that a search took place. Check for a `web_search_call` before labelling an answer as web-sourced.

## Related guides

- [Tools overview](overview.md)
- [Files and uploads](../files-and-retrieval/files.md)
- [API · Responses](../API.md#responses)
- [CONTRACTS · Values, presence and serialization](../CONTRACTS.md#values-presence-and-serialization)

## Official documentation

- [Web search](https://developers.openai.com/api/docs/guides/tools-web-search)
