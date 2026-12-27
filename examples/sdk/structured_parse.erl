%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(structured_parse).

-moduledoc """
Public buffered parsing against a controlled local endpoint; never executes tools.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/structured_parse.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/structured_parse.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    ReadFixture = fun(FixtureName) ->
        {ok, FixtureBytes} = file:read_file(
            filename:join("test/openai_parsing_SUITE_data", FixtureName)
        ),
        FixtureBytes
    end,
    MakeResponseStep = fun(ResponseBody) ->
        #{
            response => #{
                status => 200,
                headers => #{<<"content-type">> => <<"application/json">>},
                body => ResponseBody
            }
        }
    end,
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/chat/completions">> => [
                MakeResponseStep(ReadFixture("chat-text.json")),
                MakeResponseStep(ReadFixture("chat-text.json"))
            ],
            <<"/v1/responses">> => [MakeResponseStep(ReadFixture("responses-tool.json"))]
        }
    }),
    CAFile = <<"_checkout/tmp/structured-example-ca.pem">>,
    try
        ok = file:write_file(
            CAFile,
            public_key:pem_encode([
                {list_to_atom("Certificate"), Certificate, not_encrypted}
             || Certificate <- maps:get(cacerts, Fixture)
            ])
        ),
        ok = structured_parse:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        file:delete(CAFile)
    end
end)().
```

Example output:

````text
API data: #{<<"choices">> =>
                [#{<<"finish_reason">> => <<"stop">>,<<"index">> => 0,
                   <<"message">> =>
                       #{<<"annotations">> => [],
                         <<"content">> => <<"{\\"ok\\":true}">>,
                         <<"refusal">> => null,
                         <<"role">> => <<"assistant">>}}],
% ...
````
""".

-export([run/2]).

-doc "Public buffered parsing against a controlled local endpoint; never executes tools.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    % Inspect both the original API fields and the values derived by the parser.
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

-doc "Print the decoded result.".
-spec show(openai_response:response()) -> ok.
show(Response) ->
    io:format("API data: ~p~nDerived values: ~p~n", [
        openai_response:to_map(Response), openai_response:parsed(Response)
    ]).
