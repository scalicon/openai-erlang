%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(uploads_chunked).

-moduledoc """
Complete a multipart upload and release its temporary files.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file. The modules share one sequence of fixture responses, so run the entire block in order.

From the project root:

```text
$ mkdir -p _checkout/tmp/media-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/audio_media.erl").
2> c("examples/sdk/images_stream.erl").
3> c("examples/sdk/uploads_chunked.erl").
4> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/audio_media.erl").
c("examples/sdk/images_stream.erl").
c("examples/sdk/uploads_chunked.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    ReadFixture = fun(FixtureName) ->
        {ok, FixtureBytes} = file:read_file(filename:join("test/openai_media_SUITE_data", FixtureName)),
        FixtureBytes
    end,
    EncodeJSON = fun(JSONValue) -> iolist_to_binary(json:encode(JSONValue)) end,
    MakeResponseStep = fun(Method, ResponseBody, Type) ->
        #{
            expect => #{method => Method},
            response => #{status => 200, headers => #{<<"content-type">> => Type}, body => ResponseBody}
        }
    end,
    MakeJSONStep = fun(Method, JSONValue) ->
        MakeResponseStep(Method, EncodeJSON(JSONValue), <<"application/json">>)
    end,
    Events = json:decode(ReadFixture("07-image-sse.json")),
    SSEBytes = iolist_to_binary([[<<"data: ">>, EncodeJSON(Event), <<"\\n\\n">>] || Event <- Events]),
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/audio/speech">> => [
                MakeResponseStep(<<"POST">>, ReadFixture("speech.wav"), <<"audio/wav">>)
            ],
            <<"/v1/audio/transcriptions">> => [
                MakeResponseStep(
                    <<"POST">>, ReadFixture("03-transcription.json"), <<"application/json">>
                )
            ],
            <<"/v1/images/generations">> => [
                MakeResponseStep(<<"POST">>, SSEBytes, <<"text/event-stream">>)
            ],
            <<"/v1/uploads">> => [MakeJSONStep(<<"POST">>, #{id => <<"upload_local">>})],
            <<"/v1/uploads/upload_local/parts">> => [
                MakeJSONStep(<<"POST">>, #{id => <<"part_local">>})
            ],
            <<"/v1/uploads/upload_local/complete">> => [
                MakeJSONStep(<<"POST">>, #{id => <<"upload_local">>, file => #{id => <<"file_local">>}})
            ],
            <<"/v1/files/file_local">> => [
                MakeJSONStep(<<"DELETE">>, #{id => <<"file_local">>, deleted => true})
            ]
        }
    }),
    CAFile = "_checkout/tmp/media-examples/fixture-ca.pem",
    try
        ok = file:write_file(
            CAFile,
            public_key:pem_encode([
                {list_to_atom("Certificate"), Certificate, not_encrypted}
             || Certificate <- maps:get(cacerts, Fixture)
            ])
        ),
        BaseURL = <<(maps:get(url, Fixture))/binary, "v1">>,
        ok = audio_media:run(BaseURL, CAFile),
        ok = images_stream:run(BaseURL, CAFile),
        ok = uploads_chunked:run(BaseURL, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        file:delete(CAFile)
    end
end)().
```

Example output:

````text
Upload completed
````
""".

-export([run/2]).

-doc "Local fixture only. Explicit IDs allow finally cleanup; the convenience helper never automatically cancels remote uploads.".
-spec run(binary(), file:filename_all()) -> ok.
run(Base, CAFile) ->
    % Keep the upload ID until completion so an interrupted transfer can be cancelled.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-capture-key">>,
        base_url => Base,
        tls => #{cacertfile => unicode:characters_to_binary(CAFile)},
        trust_env => false,
        max_retries => 0
    }),
    try
        {ok, UploadResponse} = openai_uploads:create(Client, #{
            bytes => 3,
            filename => <<"example.txt">>,
            mime_type => <<"text/plain">>,
            purpose => <<"batch">>
        }),
        #{<<"id">> := UploadID} = openai_response:to_map(UploadResponse),
        try
            {ok, UploadPart} = openai_uploads_parts:create(Client, UploadID, #{data => <<"abc">>}),
            #{<<"id">> := PartID} = openai_response:to_map(UploadPart),
            {ok, CompletedUpload} = openai_uploads:complete(Client, UploadID, #{
                part_ids => [PartID]
            }),
            #{<<"file">> := #{<<"id">> := FileID}} = openai_response:to_map(CompletedUpload),
            try
                io:format("Upload completed~n", [])
            after
                {ok, _} = openai_files:delete(Client, FileID)
            end
        catch
            Class:Reason:Stack ->
                _ = openai_uploads:cancel(Client, UploadID),
                erlang:raise(Class, Reason, Stack)
        end
    after
        ok = openai:close(Client)
    end.
