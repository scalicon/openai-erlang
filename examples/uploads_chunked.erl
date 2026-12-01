%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(uploads_chunked).

-export([run/2]).

-doc "Local fixture only. Explicit IDs allow finally cleanup; the convenience helper never automatically cancels remote uploads.".
-spec run(binary(), file:filename_all()) -> ok.
run(Base, CAFile) ->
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
