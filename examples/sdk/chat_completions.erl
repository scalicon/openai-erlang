%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(chat_completions).

-moduledoc """
Public Chat lifecycle against a local HTTPS fixture; fake key only.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file. The modules share one sequence of fixture responses, so run the entire block in order.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/chat_completions.erl").
2> c("examples/sdk/chat_completions_stream.erl").
3> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/chat_completions.erl").
c("examples/sdk/chat_completions_stream.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    ReadFixture = fun(Name) ->
        {ok, Bytes} = file:read_file(filename:join("test/openai_chat_SUITE_data", Name)),
        Bytes
    end,
    BufferedResponseBytes = ReadFixture("buffered.json"),
    CompletionID = maps:get(<<"id">>, json:decode(BufferedResponseBytes)),
    MakeJSONStep = fun(Body) ->
        #{
            response => #{
                status => 200,
                body => iolist_to_binary(Body),
                headers => #{<<"content-type">> => <<"application/json">>}
            }
        }
    end,
    MakeSSEStep = fun(Body) ->
        #{
            response => #{
                status => 200,
                body => Body,
                headers => #{<<"content-type">> => <<"text/event-stream">>}
            }
        }
    end,
    DeletedResponseBytes = json:encode(#{
        <<"id">> => CompletionID, <<"object">> => <<"chat.completion.deleted">>, <<"deleted">> => true
    }),
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/chat/completions">> => [
                MakeJSONStep(BufferedResponseBytes),
                MakeSSEStep(ReadFixture("text.sse")),
                MakeSSEStep(ReadFixture("structured.sse")),
                MakeSSEStep(ReadFixture("function.sse"))
            ],
            <<"/v1/chat/completions/", CompletionID/binary>> => [
                MakeJSONStep(BufferedResponseBytes),
                MakeJSONStep(BufferedResponseBytes),
                MakeJSONStep(DeletedResponseBytes)
            ]
        }
    }),
    CAFile = <<"_checkout/tmp/chat-example-ca.pem">>,
    try
        ok = file:write_file(
            CAFile,
            public_key:pem_encode([
                {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
             || Certificate <- maps:get(cacerts, Fixture)
            ])
        ),
        BaseURL = <<(maps:get(url, Fixture))/binary, "v1">>,
        ok = chat_completions:run(BaseURL, CAFile),
        ok = chat_completions_stream:run(BaseURL, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        ok = file:delete(CAFile)
    end
end)().
```

Example output:

````text
Object: chat.completion
Object: chat.completion
Object: chat.completion.deleted
Raw chunk: #{<<"choices">> =>
                 [#{<<"delta">> =>
                        #{<<"content">> => <<>>,<<"refusal">> => null,
                          <<"role">> => <<"assistant">>},
% ...
````
""".

-export([run/2]).

-doc "Public Chat lifecycle against a local HTTPS fixture; fake key only.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    % Read the assistant message from the first choice of the buffered completion.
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

-doc "Print the decoded result.".
-spec show(openai:result()) -> ok.
show({ok, Text}) when is_binary(Text) ->
    io:format("Text fallback: ~ts~n", [Text]);
show({ok, Completion}) ->
    io:format("Object: ~ts~n", [maps:get(<<"object">>, openai_response:to_map(Completion))]);
show({error, Error}) ->
    io:format("Request error: ~p~n", [maps:get(kind, Error)]).
