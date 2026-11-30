%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(videos).

-export([run/2]).

-doc "Retired service: runnable only against controlled local fixtures; demonstrates pinned request/poll contract.".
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
        {ok, VideoResponse} = openai_videos:create_and_poll(Client, #{
            prompt => <<"A blue square">>, poll_interval_ms => 0
        }),
        #{<<"id">> := VideoID} = VideoData = openai_response:to_map(VideoResponse),
        try
            io:format("Video status ~p~n", [maps:get(<<"status">>, VideoData)]),
            {ok, VideoBody} = openai_videos:download_content(Client, VideoID, #{
                variant => <<"thumbnail">>, response_mode => {body, binary}
            }),
            try
                {ok, Bytes} = openai_body:parse(VideoBody),
                io:format("Thumbnail bytes ~p~n", [byte_size(Bytes)])
            after
                ok = openai_body:release(VideoBody)
            end
        after
            {ok, _} = openai_videos:delete(Client, VideoID)
        end
    after
        ok = openai:close(Client)
    end.
