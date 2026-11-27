%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(structured_parse).

-moduledoc "Public buffered parsing against a controlled local endpoint; never executes tools.".

-export([run/2]).

-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, C} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        trust_env => false,
        tls => #{cacertfile => CAFile},
        max_retries => 0
    }),
    D = #{
        name => <<"flag">>,
        schema => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{<<"ok">> => #{<<"type">> => <<"boolean">>}},
            <<"required">> => [<<"ok">>],
            <<"additionalProperties">> => false
        },
        parse => fun(B) ->
            case json:decode(B) of
                #{<<"ok">> := true} = V -> {ok, V};
                _ -> {error, invalid}
            end
        end
    },
    Chat = #{
        model => <<"fixture">>,
        messages => [#{<<"role">> => <<"user">>, <<"content">> => <<"Return ok=true.">>}],
        response_format => {typed, D}
    },
    try
        {ok, R} = openai_chat_completions:parse(C, Chat),
        show(R),
        {ok, B} = openai_beta_chat_completions:parse(C, Chat, #{
            response_mode => {body, parsed_chat_completion}
        }),
        try
            {ok, R2} = openai_body:parse(B),
            {ok, R2} = openai_body:parse(B),
            show(R2)
        after
            ok = openai_body:release(B)
        end,
        Tool = #{
            <<"type">> => <<"function">>,
            <<"name">> => <<"capture_flag">>,
            <<"parameters">> => maps:get(schema, D),
            <<"strict">> => true
        },
        {ok, Raw} = openai_responses:parse(
            C,
            #{
                model => <<"fixture">>,
                input => <<"Call capture_flag with ok=true.">>,
                tools => [Tool]
            },
            #{response_mode => {raw, parsed_responses}}
        ),
        try
            {ok, Bytes} = openai_body:read(Raw),
            {ok, R3} = openai_body:parse(Raw),
            {ok, R3} = openai_body:parse(Raw),
            ok = openai:close(C),
            show(R3),
            io:format("Original bytes: ~p; metadata: ~p~n", [
                byte_size(Bytes), openai_body:metadata(Raw)
            ])
        after
            ok = openai_body:release(Raw)
        end,
        ok
    after
        ok = openai:close(C)
    end.

show(R) ->
    io:format("API data: ~p~nDerived values: ~p~n", [
        openai_response:to_map(R), openai_response:parsed(R)
    ]).
