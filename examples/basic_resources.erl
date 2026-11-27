%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(basic_resources).

-moduledoc "Run against the local Cowboy recipe in examples/README.md; fake credentials only.".

-export([run/3]).

-spec run(binary(), file:filename_all(), file:filename_all()) -> ok.
run(BaseURL, CAFile, Path) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, C} = openai:new(#{
        api_key => <<"fake-example">>,
        base_url => BaseURL,
        tls => #{cacertfile => CAFile},
        trust_env => false,
        max_retries => 0
    }),
    try
        {ok, Page} = openai_models:list(C),
        io:format("Models: ~p~n", [length(openai_page:items(Page))]),
        {ok, Raw} = openai_models:retrieve(C, <<"text-embedding-3-small">>, #{
            response_mode => {raw, model}
        }),
        {ok, Model} = openai_response:parse(Raw),
        {ok, Model} = openai_response:parse(Raw),
        io:format("Model: ~p~n", [
            openai_response:to_map(Model, #{mode => native, exclude_null => true})
        ]),
        {ok, Embedding} = openai_embeddings:create(C, #{
            model => <<"text-embedding-3-small">>, input => <<"SDK smoke">>, dimensions => 8
        }),
        case openai_response:to_map(Embedding, #{mode => native}) of
            #{<<"data">> := [#{<<"embedding">> := Vector}]} ->
                io:format("Embedding values: ~p~n", [Vector]);
            {error, _} ->
                io:format("Non-model embedding result: ~p~n", [Embedding])
        end,
        {ok, Moderation} = openai_moderations:create(C, #{
            model => <<"omni-moderation-latest">>, input => <<"SDK smoke.">>
        }),
        io:format("Moderation: ~p~n", [openai_response:to_map(Moderation, #{mode => native})]),
        owned_file(C, Path)
    after
        ok = openai:close(C)
    end.

owned_file(C, Path) ->
    {ok, Created} = openai_files:create(C, #{
        file => {<<"smoke.jsonl">>, {file, Path}, <<"application/jsonl">>}, purpose => <<"batch">>
    }),
    #{<<"id">> := ID} = openai_response:to_map(Created),
    try
        {ok, Retrieved} = openai_files:retrieve(C, ID),
        io:format("File bytes: ~p~n", [maps:get(<<"bytes">>, openai_response:to_map(Retrieved))]),
        {ok, Body} = openai_files:content(C, ID, #{response_mode => {body, binary}}),
        try
            Download = filename:join(filename:dirname(Path), "basic-download.bin"),
            ok = openai_body:stream_to_file(Body, Download, #{}),
            {ok, Expected} = file:read_file(Path),
            {ok, Expected} = file:read_file(Download)
        after
            ok = openai_body:release(Body)
        end
    after
        {ok, Deleted} = openai_files:delete(C, ID),
        #{<<"id">> := ID, <<"deleted">> := true} = openai_response:to_map(Deleted),
        {error, #{status := 404}} = openai_files:retrieve(C, ID)
    end,
    ok.
