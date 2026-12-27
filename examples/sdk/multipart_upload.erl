%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(multipart_upload).

-moduledoc """
Local HTTPS multipart example; fake key, generic Client API, explicit remote cleanup.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/multipart_upload.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/multipart_upload.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    MakeResponseStep = fun(Status, Body) ->
        #{
            response => #{
                status => Status,
                headers => #{
                    <<"content-type">> => <<"application/json">>,
                    <<"x-request-id">> => <<"req_example">>
                },
                body => Body
            }
        }
    end,
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/files">> => [MakeResponseStep(200, <<"{\\"id\\":\\"file_fixture\\",\\"bytes\\":20}">>)],
            <<"/v1/files/file_fixture">> => [
                MakeResponseStep(200, <<"{\\"id\\":\\"file_fixture\\",\\"deleted\\":true}">>),
                MakeResponseStep(404, <<"{\\"error\\":{\\"message\\":\\"missing\\"}}">>)
            ]
        }
    }),
    CAFile = <<"_checkout/tmp/multipart-example-ca.pem">>,
    InputPath = <<"_checkout/tmp/multipart-example.txt">>,
    try
        ok = file:write_file(
            CAFile,
            public_key:pem_encode([
                {list_to_atom("Certificate"), Certificate, not_encrypted}
             || Certificate <- maps:get(cacerts, Fixture)
            ])
        ),
        ok = file:write_file(InputPath, <<"SDK multipart smoke\\n">>),
        ok = multipart_upload:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile, InputPath),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        file:delete(CAFile),
        file:delete(InputPath)
    end
end)().
```

Example output:

````text
Upload status: 200; bytes: 20; request ID: <<"req_example">>
````
""".

-export([run/3, producer/1]).

-doc "Local HTTPS multipart example; fake key, generic Client API, explicit remote cleanup.".
-spec run(binary(), binary(), file:filename_all()) -> ok | {error, openai:error()}.
run(BaseURL, CAFile, Path) ->
    % Use a local file source so the SDK can stream the multipart payload from disk.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        tls => #{cacertfile => CAFile},
        trust_env => false,
        max_retries => 0
    }),
    try
        case
            openai:post(Client, <<"/files">>, #{
                response_mode => {raw, json},
                headers => [{<<"Content-Type">>, <<"multipart/form-data">>}],
                json => #{<<"purpose">> => <<"user_data">>},
                files => [{<<"file">>, {<<"smoke.txt">>, {file, Path}, <<"text/plain">>}}]
            })
        of
            {ok, RawResponse} ->
                {ok, #{<<"id">> := FileID} = File} = openai_response:parse(RawResponse),
                try
                    {ok, File} = openai_response:parse(RawResponse),
                    #{status := Status, request_id := RequestID} = openai_response:metadata(
                        RawResponse
                    ),
                    io:format(
                        "Upload status: ~p; bytes: ~p; request ID: ~p~n",
                        [Status, maps:get(<<"bytes">>, File), RequestID]
                    ),
                    ok
                after
                    cleanup(Client, FileID)
                end;
            {error, Error} ->
                io:format("Upload failed: ~p~n", [maps:get(kind, Error)]),
                {error, Error}
        end
    after
        ok = openai:close(Client)
    end.

-doc "Delete the resource created by this run.".
-spec cleanup(openai:client(), binary()) -> ok.
cleanup(Client, FileID) ->
    Path = <<"/files/", (uri_string:quote(FileID))/binary>>,
    case openai:delete(Client, Path, #{response_mode => json}) of
        {ok, #{<<"id">> := FileID, <<"deleted">> := true}} ->
            case openai:get(Client, Path, #{response_mode => json}) of
                {error, #{status := 404}} -> ok;
                _ -> error(cleanup_unconfirmed)
            end;
        _ ->
            error(cleanup_unconfirmed)
    end.

-doc "Optional producer equivalent: lazy binary file, explicit reset/close, unknown length.".
-spec producer(file:filename_all()) -> openai_upload:producer().
producer(Path) ->
    #{
        open => fun() ->
            file:open(Path, [read, binary, raw])
        end,
        next => fun(FileDevice, MaxBytes) ->
            case file:read(FileDevice, MaxBytes) of
                {ok, ChunkBytes} -> {ok, ChunkBytes, FileDevice};
                eof -> {eof, FileDevice};
                {error, FileErrorReason} -> {error, FileErrorReason, FileDevice}
            end
        end,
        reset => fun(FileDevice) ->
            case file:position(FileDevice, bof) of
                {ok, 0} -> {ok, FileDevice};
                {error, FileErrorReason} -> {error, FileErrorReason, FileDevice}
            end
        end,
        close => fun file:close/1
    }.
