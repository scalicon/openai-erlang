%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(basic_resources).

-moduledoc """
Run against the local Cowboy recipe in examples/README.md; fake credentials only.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/basic_resources.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/basic_resources.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    ReadFixture = fun(Name) ->
        {ok, FixtureBytes} = file:read_file(
            filename:join("test/openai_basic_resources_SUITE_data", Name)
        ),
        FixtureBytes
    end,
    MakeResponseStep = fun(Status, Body) ->
        #{
            response => #{
                status => Status,
                headers => #{
                    <<"content-type">> => <<"application/json">>,
                    <<"x-request-id">> => <<"req_example">>
                },
                body => iolist_to_binary(Body)
            }
        }
    end,
    FileID = <<"file_fixture">>,
    Input =
        <<"{\\"custom_id\\":\\"sdk-smoke\\",\\"method\\":\\"POST\\",\\"url\\":\\"/v1/embeddings\\",\\"body\\":{\\"model\\":\\"text-embedding-3-small\\",\\"input\\":\\"SDK smoke\\"}}\\n">>,
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/models">> => [MakeResponseStep(200, ReadFixture("models.json"))],
            <<"/v1/models/text-embedding-3-small">> => [
                MakeResponseStep(200, ReadFixture("model.json"))
            ],
            <<"/v1/embeddings">> => [MakeResponseStep(200, ReadFixture("embedding.json"))],
            <<"/v1/moderations">> => [MakeResponseStep(200, ReadFixture("moderation.json"))],
            <<"/v1/files">> => [MakeResponseStep(200, ReadFixture("file.json"))],
            <<"/v1/files/", FileID/binary>> => [
                MakeResponseStep(200, ReadFixture("file.json")),
                MakeResponseStep(
                    200, json:encode(#{id => FileID, object => <<"file">>, deleted => true})
                ),
                MakeResponseStep(404, <<"{\\"error\\":{\\"message\\":\\"missing\\"}}">>)
            ],
            <<"/v1/files/", FileID/binary, "/content">> => [MakeResponseStep(200, Input)]
        }
    }),
    CAFile = <<"_checkout/tmp/basic-example-ca.pem">>,
    UploadPath = <<"_checkout/tmp/basic-example.jsonl">>,
    try
        ok = file:write_file(
            CAFile,
            public_key:pem_encode([
                {list_to_atom("Certificate"), Certificate, not_encrypted}
             || Certificate <- maps:get(cacerts, Fixture)
            ])
        ),
        ok = file:write_file(UploadPath, Input),
        ok = basic_resources:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile, UploadPath),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        file:delete(CAFile),
        file:delete(UploadPath),
        file:delete("_checkout/tmp/basic-download.bin")
    end
end)().
```

Example output:

````text
Models: 103
Model: #{<<"created">> => 1705948997,<<"id">> => <<"text-embedding-3-small">>,
         <<"object">> => <<"model">>,<<"owned_by">> => <<"system">>}
Embedding values: [-0.10302734375,0.3955078125,0.008270263671875,
                   -0.426025390625,-0.250732421875,-0.0562744140625,
                   -0.4169921875,-0.6416015625]
Moderation: #{<<"id">> => <<"modr-2331">>,
% ...
````
""".

-export([run/3]).

-doc "Run against the local Cowboy recipe in examples/README.md; fake credentials only.".
-spec run(binary(), file:filename_all(), file:filename_all()) -> ok.
run(BaseURL, CAFile, UploadPath) ->
    % The local file belongs to the caller. Only the remote file created here is deleted.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example">>,
        base_url => BaseURL,
        tls => #{cacertfile => CAFile},
        trust_env => false,
        max_retries => 0
    }),
    try
        {ok, Page} = openai_models:list(Client),
        io:format("Models: ~p~n", [length(openai_page:items(Page))]),
        {ok, RawResponse} = openai_models:retrieve(Client, <<"text-embedding-3-small">>, #{
            response_mode => {raw, model}
        }),
        {ok, Model} = openai_response:parse(RawResponse),
        {ok, Model} = openai_response:parse(RawResponse),
        io:format("Model: ~p~n", [
            openai_response:to_map(Model, #{mode => native, exclude_null => true})
        ]),
        {ok, Embedding} = openai_embeddings:create(Client, #{
            model => <<"text-embedding-3-small">>, input => <<"SDK smoke">>, dimensions => 8
        }),
        case openai_response:to_map(Embedding, #{mode => native}) of
            #{<<"data">> := [#{<<"embedding">> := Vector}]} ->
                io:format("Embedding values: ~p~n", [Vector]);
            {error, _} ->
                io:format("Non-model embedding result: ~p~n", [Embedding])
        end,
        {ok, Moderation} = openai_moderations:create(Client, #{
            model => <<"omni-moderation-latest">>, input => <<"SDK smoke.">>
        }),
        io:format("Moderation: ~p~n", [openai_response:to_map(Moderation, #{mode => native})]),
        owned_file(Client, UploadPath)
    after
        ok = openai:close(Client)
    end.

-doc "Upload an application-owned file and remove the remote copy.".
-spec owned_file(openai:client(), file:filename_all()) -> ok.
owned_file(Client, UploadPath) ->
    {ok, Created} = openai_files:create(Client, #{
        file => {<<"smoke.jsonl">>, {file, UploadPath}, <<"application/jsonl">>},
        purpose => <<"batch">>
    }),
    #{<<"id">> := FileID} = openai_response:to_map(Created),
    try
        {ok, Retrieved} = openai_files:retrieve(Client, FileID),
        io:format("File bytes: ~p~n", [maps:get(<<"bytes">>, openai_response:to_map(Retrieved))]),
        {ok, Body} = openai_files:content(Client, FileID, #{response_mode => {body, binary}}),
        try
            Download = filename:join(filename:dirname(UploadPath), "basic-download.bin"),
            ok = openai_body:stream_to_file(Body, Download, #{}),
            {ok, Expected} = file:read_file(UploadPath),
            {ok, Expected} = file:read_file(Download)
        after
            ok = openai_body:release(Body)
        end
    after
        {ok, Deleted} = openai_files:delete(Client, FileID),
        #{<<"id">> := FileID, <<"deleted">> := true} = openai_response:to_map(Deleted),
        {error, #{status := 404}} = openai_files:retrieve(Client, FileID)
    end,
    ok.
