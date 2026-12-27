%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(http_body).

-moduledoc """
Public lazy HTTP body examples against a local HTTPS fixture, fake key only.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/http_body.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/http_body.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    MakeResponseStep = fun(Bytes) ->
        #{
            response => #{
                status => 200,
                headers => #{<<"content-type">> => <<"application/json">>},
                body => Bytes
            }
        }
    end,
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/models">> => [
                MakeResponseStep(<<"{\\"data\\":[]}">>), MakeResponseStep(<<"{\\"data\\":[]}">>)
            ],
            <<"/v1/chat/completions">> => [MakeResponseStep(<<"{\\"data\\":[],\\"has_more\\":false}">>)]
        }
    }),
    CAFile = "_checkout/tmp/client-examples/body-ca.pem",
    ok = file:write_file(
        CAFile,
        public_key:pem_encode(
            [
                {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
             || Certificate <- maps:get(cacerts, Fixture)
            ]
        )
    ),
    try
        ok = http_body:run(
            <<(maps:get(url, Fixture))/binary, "v1">>,
            list_to_binary(CAFile),
            "_checkout/tmp/client-examples/body-output.json"
        ),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        ok = file:delete(CAFile)
    end
end)().
```

Example output:

````text
HTTP metadata: #{status => 200,
                 headers =>
                     [{<<"content-length">>,<<"11">>},
                      {<<"content-type">>,<<"application/json">>},
                      {<<"date">>,<<"Sun, 27 Dec 2026 19:56:01 GMT">>},
                      {<<"server">>,<<"Cowboy">>}],
                 request_id => undefined,
                 call_summary =>
                     #{elapsed => 0.086,request_id => undefined,
                       attempts_sent => 1,stop_reason => success,
                       call_id => #Ref<0.923599829.2679635970.79316>,
                       status_code => 200,outcome => success,
                       retries_sent => 0,total_wait => 0.0}}
Decoded bytes: 11; JSON: {ok,#{<<"data">> => []}}
Line: {"data":[]}
Page after Body release: #{<<"data">> => [],<<"has_more">> => false}
Early byte chunk: <<"{\\"da">>
````
""".

-export([run/3]).

-doc "Public lazy HTTP body examples against a local HTTPS fixture, fake key only.".
-spec run(binary(), binary(), file:name_all()) -> ok.
run(BaseURL, CAFile, Destination) ->
    % Consume the lazy body inside its lifetime. Release the handle even when reading
    % fails.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        tls => #{cacertfile => CAFile},
        trust_env => false,
        max_retries => 0
    }),
    try
        {ok, Body} = openai:get(Client, <<"/models">>, #{
            response_mode => {body, json},
            security => #{bearer_auth => true}
        }),
        try
            io:format("HTTP metadata: ~p~n", [openai_body:metadata(Body)]),
            {ok, Bytes} = openai_body:read(Body),
            io:format("Decoded bytes: ~p; JSON: ~p~n", [byte_size(Bytes), openai_body:json(Body)]),
            ok = openai_body:close(Body),
            {ok, Value} = openai_body:parse(Body),
            {ok, Value} = openai_body:parse(Body),
            {ok, Lines} = openai_body:iter_lines(Body),
            show_lines(Lines),
            ok = openai_body:write_to_file(Body, Destination)
        after
            ok = openai_body:release(Body)
        end,
        {ok, PageBody} = openai_chat_completions:list(Client, #{limit => 1}, #{
            response_mode => {body, page}
        }),
        Page =
            try
                {ok, ParsedPage} = openai_body:parse(PageBody),
                ParsedPage
            after
                ok = openai_body:release(PageBody)
            end,
        io:format("Page after Body release: ~p~n", [openai_page:to_map(Page)]),
        {ok, PartialBody} = openai:get(Client, <<"/models">>, #{
            response_mode => {body, json},
            security => #{bearer_auth => true}
        }),
        try
            {ok, Reader} = openai_body:iter_bytes(PartialBody, #{chunk_size => 4}),
            {ok, _} = openai_body:fold(
                Reader,
                fun(Chunk, _) ->
                    io:format("Early byte chunk: ~p~n", [Chunk]),
                    {halt, ok}
                end,
                start
            )
        after
            ok = openai_body:release(PartialBody)
        end,
        ok
    after
        ok = openai:close(Client)
    end.

-doc "Consume lines until the body ends.".
-spec show_lines(openai_body:reader()) -> ok.
show_lines(Reader) ->
    case openai_body:next(Reader) of
        {ok, Line, NextReader} ->
            io:format("Line: ~ts~n", [Line]),
            show_lines(NextReader);
        eos ->
            ok;
        {error, Error} ->
            io:format("Line error: ~p~n", [maps:get(kind, Error)])
    end.
