%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(videos).

-export([run/2]).

-doc "Retired service: runnable only against controlled local fixtures; demonstrates pinned request/poll contract.".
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
        {ok, R} = openai_videos:create_and_poll(C, #{
            prompt => <<"A blue square">>, poll_interval_ms => 0
        }),
        #{<<"id">> := ID} = Data = openai_response:to_map(R),
        try
            io:format("Video status ~p~n", [maps:get(<<"status">>, Data)]),
            {ok, B} = openai_videos:download_content(C, ID, #{
                variant => <<"thumbnail">>, response_mode => {body, binary}
            }),
            try
                {ok, Bytes} = openai_body:parse(B),
                io:format("Thumbnail bytes ~p~n", [byte_size(Bytes)])
            after
                ok = openai_body:release(B)
            end
        after
            {ok, _} = openai_videos:delete(C, ID)
        end
    after
        ok = openai:close(C)
    end.
