%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(chat_completions).

-moduledoc "Public Chat lifecycle against a local HTTPS fixture; fake key only.".

-export([run/2]).

-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, C} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        trust_env => false,
        tls => #{cacertfile => CAFile},
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        P = #{
            model => <<"gpt-6-luna">>,
            messages => [
                #{
                    <<"role">> => <<"user">>,
                    <<"content">> => <<"Reply OK.">>
                }
            ],
            store => true,
            reasoning_effort => <<"none">>,
            max_completion_tokens => 64
        },
        case openai_chat_completions:create(C, P) of
            {ok, B} when is_binary(B) ->
                io:format("Text fallback: ~ts~n", [B]);
            {ok, V} ->
                #{<<"id">> := ID} = openai_response:to_map(V),
                try
                    show(openai_chat_completions:retrieve(C, ID)),
                    show(
                        openai_chat_completions:update(C, ID, #{
                            metadata => #{<<"example">> => <<"local">>}
                        })
                    )
                after
                    show(openai_chat_completions:delete(C, ID))
                end;
            {error, E} ->
                io:format("Create error: ~p~n", [maps:get(kind, E)])
        end
    after
        ok = openai:close(C)
    end.

show({ok, B}) when is_binary(B) ->
    io:format("Text fallback: ~ts~n", [B]);
show({ok, V}) ->
    io:format("Object: ~ts~n", [maps:get(<<"object">>, openai_response:to_map(V))]);
show({error, E}) ->
    io:format("Request error: ~p~n", [maps:get(kind, E)]).
