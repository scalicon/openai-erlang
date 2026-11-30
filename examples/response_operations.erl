%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(response_operations).

-moduledoc "Public count/compact/background cancellation against a local HTTPS fixture.".

-export([run/2]).

-doc "Use fake credentials and a local CA; finally delete the created object and close Client.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        tls => #{cacertfile => CAFile},
        trust_env => false,
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        {ok, Count} = openai_responses_input_tokens:count(Client, #{
            model => <<"gpt-6-luna">>, input => <<"Hi.">>
        }),
        io:format("Input tokens: ~p~n", [
            maps:get(<<"input_tokens">>, object(Count))
        ]),
        {ok, RawResponse} = openai_responses:compact(
            Client,
            #{
                model => <<"gpt-6-luna">>,
                input => [#{<<"role">> => <<"user">>, <<"content">> => <<"Hi.">>}],
                service_tier => <<"default">>
            },
            #{response_mode => {raw, compaction}}
        ),
        {ok, Compacted} = openai_response:parse(RawResponse),
        {ok, Compacted} = openai_response:parse(RawResponse),
        io:format("Compacted object: ~s~n", [
            maps:get(<<"object">>, object(Compacted))
        ]),
        {ok, Created} = openai_responses:create(Client, #{
            model => <<"gpt-6-luna">>,
            input => <<"Reply with exactly OK.">>,
            background => true,
            store => true,
            max_output_tokens => 32,
            reasoning => #{<<"effort">> => <<"none">>}
        }),
        ID = maps:get(<<"id">>, object(Created)),
        try
            case openai_responses:cancel(Client, ID) of
                {ok, Cancelled} ->
                    io:format("Server state after cancel: ~s~n", [
                        maps:get(<<"status">>, object(Cancelled))
                    ]);
                {error, #{kind := Kind}} ->
                    io:format("Cancel failed: ~p; still attempting deletion~n", [Kind])
            end
        after
            %% `openai:close/1` only releases local resources, not the server object.
            case openai_responses:delete(Client, ID) of
                {ok, null} ->
                    io:format("Deletion acknowledged~n");
                {error, #{kind := DeleteKind}} ->
                    io:format("Deletion unconfirmed: ~p~n", [DeleteKind]),
                    error(example_cleanup_unconfirmed)
            end
        end
    after
        ok = openai:close(Client)
    end.

object(Value) ->
    case openai_response:to_map(Value) of
        Map when is_map(Map) -> Map;
        _ -> error(example_expected_model)
    end.
