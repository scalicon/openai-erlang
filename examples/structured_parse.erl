%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(structured_parse).

-moduledoc "Public buffered parsing against a controlled local endpoint; never executes tools.".

-export([run/2]).

-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        trust_env => false,
        tls => #{cacertfile => CAFile},
        max_retries => 0
    }),
    TextFormat = #{
        name => <<"flag">>,
        schema => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{<<"ok">> => #{<<"type">> => <<"boolean">>}},
            <<"required">> => [<<"ok">>],
            <<"additionalProperties">> => false
        },
        parse => fun(ContentBytes) ->
            case json:decode(ContentBytes) of
                #{<<"ok">> := true} = ParsedValue -> {ok, ParsedValue};
                _ -> {error, invalid}
            end
        end
    },
    ChatParams = #{
        model => <<"fixture">>,
        messages => [#{<<"role">> => <<"user">>, <<"content">> => <<"Return ok=true.">>}],
        response_format => {typed, TextFormat}
    },
    try
        {ok, Completion} = openai_chat_completions:parse(Client, ChatParams),
        show(Completion),
        {ok, ParsedBody} = openai_beta_chat_completions:parse(Client, ChatParams, #{
            response_mode => {body, parsed_chat_completion}
        }),
        try
            {ok, BodyCompletion} = openai_body:parse(ParsedBody),
            {ok, BodyCompletion} = openai_body:parse(ParsedBody),
            show(BodyCompletion)
        after
            ok = openai_body:release(ParsedBody)
        end,
        FunctionTool = #{
            <<"type">> => <<"function">>,
            <<"name">> => <<"capture_flag">>,
            <<"parameters">> => maps:get(schema, TextFormat),
            <<"strict">> => true
        },
        {ok, ParsedRawBody} = openai_responses:parse(
            Client,
            #{
                model => <<"fixture">>,
                input => <<"Call capture_flag with ok=true.">>,
                tools => [FunctionTool]
            },
            #{response_mode => {raw, parsed_responses}}
        ),
        try
            {ok, Bytes} = openai_body:read(ParsedRawBody),
            {ok, ParsedResponse} = openai_body:parse(ParsedRawBody),
            {ok, ParsedResponse} = openai_body:parse(ParsedRawBody),
            ok = openai:close(Client),
            show(ParsedResponse),
            io:format("Original bytes: ~p; metadata: ~p~n", [
                byte_size(Bytes), openai_body:metadata(ParsedRawBody)
            ])
        after
            ok = openai_body:release(ParsedRawBody)
        end,
        ok
    after
        ok = openai:close(Client)
    end.

show(Response) ->
    io:format("API data: ~p~nDerived values: ~p~n", [
        openai_response:to_map(Response), openai_response:parsed(Response)
    ]).
