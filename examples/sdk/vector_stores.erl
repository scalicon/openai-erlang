%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(vector_stores).

-moduledoc """
Local trusted Cowboy example; supplied IDs belong to the fixture, no cloud mutation.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/vector-example
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/vector_stores.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/vector_stores.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    MakeResponseStep = fun(ResponseBody) ->
        #{
            response => #{
                status => 200,
                headers => #{<<"content-type">> => <<"application/json">>},
                body => ResponseBody
            }
        }
    end,
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/vector_stores">> => [MakeResponseStep(<<"{\\"data\\":[],\\"has_more\\":false}">>)],
            <<"/v1/vector_stores/vs-fixture">> => [MakeResponseStep(<<"{\\"id\\":\\"vs-fixture\\"}">>)],
            <<"/v1/vector_stores/vs-fixture/search">> => [
                MakeResponseStep(
                    <<"{\\"data\\":[{\\"file_id\\":\\"file-fixture\\",\\"score\\":1.0,\\"content\\":[{\\"type\\":\\"text\\",\\"text\\":\\"violet-17\\"}]}]}">>
                )
            ]
        }
    }),
    CAFile = "_checkout/tmp/vector-example/ca.pem",
    ok = file:write_file(
        CAFile,
        public_key:pem_encode([
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ])
    ),
    try
        ok = vector_stores:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end
end)().
```

Example output:

````text
Stores: #{<<"data">> => [],<<"has_more">> => false}
Store: #{<<"id">> => <<"vs-fixture">>}; metadata: #{status => 200,
                                                    headers =>
                                                        [{<<"content-length">>,
                                                          <<"19">>},
                                                         {<<"content-type">>,
                                                          <<"application/json">>},
% ...
````
""".

-export([run/2]).

-doc "Local trusted Cowboy example; supplied IDs belong to the fixture, no cloud mutation.".
-spec run(binary(), file:filename_all()) -> ok.
run(BaseURL, CAFile) ->
    % Use the returned store ID for the remaining operations on this store.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example">>,
        base_url => BaseURL,
        trust_env => false,
        tls => #{cacertfile => unicode:characters_to_binary(CAFile)},
        max_retries => 0
    }),
    try
        {ok, Page} = openai_vector_stores:list(Client, #{limit => 1}),
        io:format("Stores: ~p~n", [openai_page:to_map(Page)]),
        {ok, RawResponse} = openai_vector_stores:retrieve(Client, <<"vs-fixture">>, #{
            response_mode => {raw, vector_store}
        }),
        {ok, Store} = openai_response:parse(RawResponse),
        {ok, Store} = openai_response:parse(RawResponse),
        io:format("Store: ~p; metadata: ~p~n", [
            openai_response:to_map(Store), openai_response:metadata(RawResponse)
        ]),
        {ok, Body} = openai_vector_stores:search(
            Client, <<"vs-fixture">>, #{query => <<"support code">>}, #{
                response_mode => {body, page}
            }
        ),
        try
            {ok, Results} = openai_body:parse(Body),
            {ok, Results} = openai_body:parse(Body),
            io:format("Search results: ~p~n", [openai_page:to_map(Results)]),
            ok = openai_body:close(Body),
            ok = openai:close(Client),
            {ok, Results} = openai_body:parse(Body),
            ok
        after
            ok = openai_body:release(Body)
        end
    after
        ok = openai:close(Client)
    end.
