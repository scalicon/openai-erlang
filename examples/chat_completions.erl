%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(chat_completions).

-moduledoc "Public Chat lifecycle against a local HTTPS fixture; fake key only.".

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
        CreateParams = #{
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
        case openai_chat_completions:create(Client, CreateParams) of
            {ok, Text} when is_binary(Text) ->
                io:format("Text fallback: ~ts~n", [Text]);
            {ok, Completion} ->
                #{<<"id">> := CompletionID} = openai_response:to_map(Completion),
                try
                    show(openai_chat_completions:retrieve(Client, CompletionID)),
                    show(
                        openai_chat_completions:update(Client, CompletionID, #{
                            metadata => #{<<"example">> => <<"local">>}
                        })
                    )
                after
                    show(openai_chat_completions:delete(Client, CompletionID))
                end;
            {error, Error} ->
                io:format("Create error: ~p~n", [maps:get(kind, Error)])
        end
    after
        ok = openai:close(Client)
    end.

show({ok, Text}) when is_binary(Text) ->
    io:format("Text fallback: ~ts~n", [Text]);
show({ok, Completion}) ->
    io:format("Object: ~ts~n", [maps:get(<<"object">>, openai_response:to_map(Completion))]);
show({error, Error}) ->
    io:format("Request error: ~p~n", [maps:get(kind, Error)]).
