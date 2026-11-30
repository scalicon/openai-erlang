%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(responses_create).

-moduledoc "Public stored Response lifecycle against a caller-supplied local HTTPS fixture.".

-export([run/2]).

-doc "Local fake-key create/retrieve/delete; server cleanup precedes Client close even on retrieval failure.".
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
            store => true
        },
        case openai_responses:create(Client, Params) of
            {ok, Text} when is_binary(Text) ->
                %% No usable stored ID: do not invent a retrieve/delete target.
                show({ok, Text});
            {ok, Created} ->
                ID =
                    case openai_response:to_map(Created) of
                        #{<<"id">> := ResponseID} -> ResponseID;
                        _ -> error(example_create_outcome_unknown)
                    end,
                try
                    show({ok, Created}),
                    show(openai_responses:retrieve(Client, ID)),
                    {ok, RawResponse} = openai_responses:retrieve(Client, ID, #{}, #{
                        response_mode => {raw, responses}
                    }),
                    show(openai_response:parse(RawResponse))
                after
                    %% Closing HTTP resources does not delete a stored server object.
                    cleanup(Client, ID)
                end;
            {error, Error} ->
                io:format("Create error: ~p~n", [maps:get(kind, Error)])
        end
    after
        ok = openai:close(Client)
    end.

cleanup(Client, ID) ->
    case openai_responses:delete(Client, ID, #{response_mode => {raw, none}}) of
        {ok, RawResponse} ->
            #{status := Status} = openai_response:metadata(RawResponse),
            {ok, null} = openai_response:parse(RawResponse),
            io:format("Delete status: ~p; parsed null~n", [Status]);
        {error, Error} ->
            io:format("Delete error: ~p; server cleanup unconfirmed~n", [maps:get(kind, Error)]),
            error(example_cleanup_unconfirmed)
    end.

show({ok, Text}) when is_binary(Text) ->
    io:format("Non-JSON success: ~p text bytes; no model or stored ID confirmed~n", [
        byte_size(Text)
    ]);
show({ok, Response}) ->
    case openai_response:output_text(Response) of
        Text when is_binary(Text) ->
            io:format("Output: ~ts~n", [Text]);
        {error, Error} ->
            io:format("Output error: ~p~n", [maps:get(kind, Error)])
    end;
show({error, Error}) ->
    io:format("Create error: ~p~n", [maps:get(kind, Error)]).
