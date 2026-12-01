%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(http_body).

-moduledoc "Public lazy HTTP body examples against a local HTTPS fixture, fake key only.".

-export([run/3]).

-spec run(binary(), binary(), file:name_all()) -> ok.
run(BaseURL, CAFile, Destination) ->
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
