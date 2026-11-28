%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(uploads_chunked).

-export([run/2]).

-doc "Local fixture only. Explicit IDs allow finally cleanup; the convenience helper never automatically cancels remote uploads.".
-spec run(binary(), file:filename_all()) -> ok.
run(Base, CA) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, C} = openai:new(#{
        api_key => <<"fake-capture-key">>,
        base_url => Base,
        tls => #{cacertfile => unicode:characters_to_binary(CA)},
        trust_env => false,
        max_retries => 0
    }),
    try
        {ok, Created} = openai_uploads:create(C, #{
            bytes => 3,
            filename => <<"example.txt">>,
            mime_type => <<"text/plain">>,
            purpose => <<"batch">>
        }),
        #{<<"id">> := ID} = openai_response:to_map(Created),
        try
            {ok, Part} = openai_uploads_parts:create(C, ID, #{data => <<"abc">>}),
            #{<<"id">> := PartID} = openai_response:to_map(Part),
            {ok, Complete} = openai_uploads:complete(C, ID, #{part_ids => [PartID]}),
            #{<<"file">> := #{<<"id">> := FileID}} = openai_response:to_map(Complete),
            try
                io:format("Upload completed~n", [])
            after
                {ok, _} = openai_files:delete(C, FileID)
            end
        catch
            Class:Reason:Stack ->
                _ = openai_uploads:cancel(C, ID),
                erlang:raise(Class, Reason, Stack)
        end
    after
        ok = openai:close(C)
    end.
