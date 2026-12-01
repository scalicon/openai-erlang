%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(pagination).

-moduledoc "Explicit and lazy public pagination against a local HTTPS fixture; fake key only.".

-export([run/2]).

-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        trust_env => false,
        tls => #{cacertfile => CAFile},
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        {ok, RawResponse} = openai_chat_completions:list(Client, #{limit => 1}, #{
            response_mode => {raw, page}
        }),
        {ok, First} = openai_response:parse(RawResponse),
        {ok, First} = openai_response:parse(RawResponse),
        show(First),
        case openai_page:has_next_page(First) of
            true ->
                case openai_page:get_next_page(First) of
                    {ok, Next} -> show(Next);
                    {error, Error} -> io:format("Next page error: ~p~n", [maps:get(kind, Error)])
                end;
            false ->
                ok;
            {error, Error} ->
                io:format("Continuation error: ~p~n", [maps:get(kind, Error)])
        end,
        %% The immutable first page can be traversed again; this halt never fetches.
        {ok, Count} = openai_page:fold(
            First,
            fun(Item, ItemCount) ->
                io:format("First item: ~p~n", [openai_response:to_map(Item)]),
                {halt, ItemCount + 1}
            end,
            0
        ),
        io:format("Early fold count: ~p; metadata: ~p~n", [Count, openai_page:metadata(First)]),
        ok
    after
        ok = openai:close(Client)
    end.

show(Page) ->
    io:format("Page data: ~p~n", [openai_page:to_map(Page, #{mode => native})]).
