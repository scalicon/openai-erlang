%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(responses_create).

-moduledoc "Buffered public Responses create against a caller-supplied local HTTPS fixture.".

-export([run/2]).

-doc "Makes two local POSTs with a fake key: parsed and raw/parse; always closes the Client.".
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
        Params = #{
            model => <<"gpt-6-luna">>,
            input => <<"Reply with exactly OK.">>,
            max_output_tokens => 32,
            reasoning => #{<<"effort">> => <<"none">>},
            stream => false,
            background => false,
            store => false
        },
        show(openai_responses:create(Client, Params)),
        case openai_responses:create(Client, Params, #{response_mode => {raw, responses}}) of
            {ok, Raw} ->
                #{status := Status} = openai_response:metadata(Raw),
                io:format("Raw status: ~p~n", [Status]),
                show(openai_response:parse(Raw));
            {error, Error} ->
                io:format("Create error: ~p~n", [maps:get(kind, Error)])
        end
    after
        ok = openai:close(Client)
    end.

show({ok, Response}) ->
    case openai_response:output_text(Response) of
        Text when is_binary(Text) ->
            io:format("Output: ~ts~n", [Text]);
        {error, Error} ->
            io:format("Output error: ~p~n", [maps:get(kind, Error)])
    end;
show({error, Error}) ->
    io:format("Create error: ~p~n", [maps:get(kind, Error)]).
