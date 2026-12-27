%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(pagination).

-moduledoc """
Explicit and lazy public pagination against a local HTTPS fixture; fake key only.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/pagination.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/pagination.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    MakePageStep = fun(CompletionID, HasMore) ->
        #{
            response => #{
                status => 200,
                headers => #{<<"content-type">> => <<"application/json">>},
                body => iolist_to_binary(
                    json:encode(#{
                        <<"object">> => <<"list">>,
                        <<"data">> => [#{<<"id">> => CompletionID}],
                        <<"has_more">> => HasMore
                    })
                )
            }
        }
    end,
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/chat/completions">> => [
                MakePageStep(<<"first">>, true), MakePageStep(<<"last">>, false)
            ]
        }
    }),
    CAFile = <<"_checkout/tmp/page-example-ca.pem">>,
    try
        ok = file:write_file(
            CAFile,
            public_key:pem_encode([
                {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
             || Certificate <- maps:get(cacerts, Fixture)
            ])
        ),
        ok = pagination:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        ok = file:delete(CAFile)
    end
end)().
```

Example output:

````text
Page data: #{<<"data">> => [#{<<"id">> => <<"first">>}],
             <<"has_more">> => true,<<"object">> => <<"list">>}
Page data: #{<<"data">> => [#{<<"id">> => <<"last">>}],
             <<"has_more">> => false,<<"object">> => <<"list">>}
First item: #{<<"id">> => <<"first">>}
Early fold count: 1; metadata: #{status => 200,
                                 headers =>
% ...
````
""".

-export([run/2]).

-doc "Explicit and lazy public pagination against a local HTTPS fixture; fake key only.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    % Parsing the same raw response twice reuses the first page. Advancing fetches
    % another page.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        trust_env => false,
        tls => #{cacertfile => CAFile},
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        {ok, RawResponse} = openai_chat_completions:list(Client, #{limit => 1}, #{
            response_mode => {raw, page}
        }),
        {ok, First} = openai_response:parse(RawResponse),
        {ok, First} = openai_response:parse(RawResponse),
        show(First),
        case openai_page:has_next_page(First) of
            true ->
                case openai_page:get_next_page(First) of
                    {ok, Next} -> show(Next);
                    {error, Error} -> io:format("Next page error: ~p~n", [maps:get(kind, Error)])
                end;
            false ->
                ok;
            {error, Error} ->
                io:format("Continuation error: ~p~n", [maps:get(kind, Error)])
        end,
        %% The immutable first page can be traversed again; this halt never fetches.
        {ok, Count} = openai_page:fold(
            First,
            fun(Item, ItemCount) ->
                io:format("First item: ~p~n", [openai_response:to_map(Item)]),
                {halt, ItemCount + 1}
            end,
            0
        ),
        io:format("Early fold count: ~p; metadata: ~p~n", [Count, openai_page:metadata(First)]),
        ok
    after
        ok = openai:close(Client)
    end.

-doc "Print the decoded result.".
-spec show(openai_page:page()) -> ok.
show(Page) ->
    io:format("Page data: ~p~n", [openai_page:to_map(Page, #{mode => native})]).
