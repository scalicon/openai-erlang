%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(vector_stores).

-moduledoc "Local trusted Cowboy example; supplied IDs belong to the fixture, no cloud mutation.".

-export([run/2]).

-spec run(binary(), file:filename_all()) -> ok.
run(BaseURL, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, C} = openai:new(#{
        api_key => <<"fake-example">>,
        base_url => BaseURL,
        trust_env => false,
        tls => #{cacertfile => unicode:characters_to_binary(CAFile)},
        max_retries => 0
    }),
    try
        {ok, Page} = openai_vector_stores:list(C, #{limit => 1}),
        io:format("Stores: ~p~n", [openai_page:to_map(Page)]),
        {ok, Raw} = openai_vector_stores:retrieve(C, <<"vs-fixture">>, #{
            response_mode => {raw, vector_store}
        }),
        {ok, Store} = openai_response:parse(Raw),
        {ok, Store} = openai_response:parse(Raw),
        io:format("Store: ~p; metadata: ~p~n", [
            openai_response:to_map(Store), openai_response:metadata(Raw)
        ]),
        {ok, Body} = openai_vector_stores:search(
            C, <<"vs-fixture">>, #{query => <<"support code">>}, #{response_mode => {body, page}}
        ),
        try
            {ok, Results} = openai_body:parse(Body),
            {ok, Results} = openai_body:parse(Body),
            io:format("Search results: ~p~n", [openai_page:to_map(Results)]),
            ok = openai_body:close(Body),
            ok = openai:close(C),
            {ok, Results} = openai_body:parse(Body),
            ok
        after
            ok = openai_body:release(Body)
        end
    after
        ok = openai:close(C)
    end.
