%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(platform_resources).

-moduledoc "Local platform resource example. Fixture IDs only; no implicit cloud mutations or polling.".

-export([run/2]).

-spec run(binary(), file:filename_all()) -> ok.
run(BaseURL, CAFile) ->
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
