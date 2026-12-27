# Computer use and browser tools

Computer tools operate on screenshots and actions. Browser tools can instead expose named operations on tabs and page elements. Your application supplies the driver in both cases.

## Expose just the tab list

Pass a zero-argument function that returns the current browser state. This toolset can list tabs but cannot click or navigate.

```erlang
list_tabs(Client, ReadState, CallId) ->
    {ok, Browser} = openai_browser_tools:new(Client, #{
        driver => #{state => ReadState},
        members => [<<"list_tabs">>]
    }),
    try
        openai_browser_tools:execute(
            Browser,
            #{
                <<"type">> => <<"function_call">>,
                <<"name">> => <<"browser_list_tabs">>,
                <<"call_id">> => CallId,
                <<"arguments">> => <<"{}">>
            },
            #{}
        )
    after
        {ok, _} = openai_browser_tools:close(Browser)
    end.
```

## Connect a driver

For a local trial, use the synthetic state in the linked example. Each tab supplies an ID, title, URL and active flag. In a conversation preserve the incoming call ID when returning the output.

For coordinate actions use `openai_computer_tools:new/2` with application callbacks and a screenshot provider. Isolate the environment, check destinations, refresh stale references and require confirmation for sensitive actions. Closing the toolset leaves the borrowed driver under application control. See [browser permissions and freshness](../HELPERS.md#browser-callback-toolsets).

## Runnable examples

- [read_only.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/browser/read_only.erl) — Let the model navigate in-memory pages through read-only callbacks

## Related guides

- [Response runners](../responses/runners.md)
- [Decisions](../agents/decisions.md)
- [API · Responses](../API.md#responses)
- [HELPERS · Application tool workflows](../HELPERS.md#application-tool-workflows)
- [browser_callbacks.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/browser_callbacks.erl) — Local fixture

## Official documentation

- [Computer use](https://developers.openai.com/api/docs/guides/tools-computer-use)
- [Browser and desktop drivers](https://developers.openai.com/api/docs/guides/tools-computer-use-sdk-drivers)
