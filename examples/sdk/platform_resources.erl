%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(platform_resources).

-moduledoc """
Local platform resource example. Fixture IDs only; no implicit cloud mutations or polling.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/platform-example
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/platform_resources.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/platform_resources.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    MakeResponseStep = fun(ResponseBody) ->
        #{
            response => #{
                status => 200,
                headers => #{
                    <<"content-type">> => <<"application/json">>,
                    <<"x-request-id">> => <<"req_example">>
                },
                body => ResponseBody
            }
        }
    end,
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/conversations/conv-local">> => [
                MakeResponseStep(<<"{\\"id\\":\\"conv-local\\",\\"metadata\\":{}}">>)
            ],
            <<"/v1/conversations/conv-local/items">> => [
                MakeResponseStep(<<"{\\"data\\":[],\\"has_more\\":false}">>)
            ],
            <<"/v1/containers/cntr-local/files/file-local/content">> => [
                MakeResponseStep(<<"downloaded bytes">>)
            ]
        }
    }),
    CAFile = "_checkout/tmp/platform-example/ca.pem",
    ok = file:write_file(
        CAFile,
        public_key:pem_encode([
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ])
    ),
    try
        ok = platform_resources:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end
end)().
```

Example output:

````text
Conversation: #{<<"id">> => <<"conv-local">>,<<"metadata">> => #{}}; metadata: #{status =>
                                                                                     200,
                                                                                 headers =>
                                                                                     [{<<"content-length">>,
                                                                                       <<"33">>},
                                                                                      {<<"content-type">>,
                                                                                       <<"application/json">>},
% ...
````
""".

-export([run/2]).

-doc "Local platform resource example. Fixture IDs only; no implicit cloud mutations or polling.".
-spec run(binary(), file:filename_all()) -> ok.
run(BaseURL, CAFile) ->
    % Use the fixture IDs to exercise the resource routes without creating cloud objects.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example">>,
        base_url => BaseURL,
        tls => #{cacertfile => unicode:characters_to_binary(CAFile)},
        trust_env => false,
        max_retries => 0,
        follow_redirects => false
    }),
    try
        {ok, RawResponse} = openai_conversations:retrieve(
            Client,
            <<"conv-local">>,
            #{response_mode => {raw, conversation}}
        ),
        {ok, Conversation} = openai_response:parse(RawResponse),
        {ok, Conversation} = openai_response:parse(RawResponse),
        io:format("Conversation: ~p; metadata: ~p~n", [
            openai_response:to_map(Conversation), openai_response:metadata(RawResponse)
        ]),
        {ok, Items} = openai_conversations_items:list(Client, <<"conv-local">>, #{limit => 1}),
        io:format("Items: ~p; continuation: ~p~n", [
            openai_page:to_map(Items), openai_page:next_page_info(Items)
        ]),
        {ok, Body} = openai_containers_files_content:retrieve(
            Client,
            #{container_id => <<"cntr-local">>, file_id => <<"file-local">>},
            #{response_mode => {body, binary}}
        ),
        try
            {ok, Bytes} = openai_body:parse(Body),
            {ok, Bytes} = openai_body:parse(Body),
            io:format("Downloaded bytes: ~p; metadata: ~p~n", [Bytes, openai_body:metadata(Body)]),
            ok = openai_body:close(Body),
            ok = openai:close(Client),
            {ok, Bytes} = openai_body:parse(Body),
            io:format("Retained conversation: ~p~n", [openai_response:to_map(Conversation)]),
            ok
        after
            ok = openai_body:release(Body)
        end
    after
        ok = openai:close(Client)
    end.
