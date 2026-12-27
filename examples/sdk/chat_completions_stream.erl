%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(chat_completions_stream).

-moduledoc """
Public raw, typed and strict-tool Chat streams against a local fixture; no tool execution.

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
Raw chunk: #{<<"choices">> =>
                 [#{<<"delta">> =>
                        #{<<"content">> => <<>>,<<"refusal">> => null,
                          <<"role">> => <<"assistant">>},
                    <<"finish_reason">> => null,<<"index">> => 0,
                    <<"logprobs">> =>
                        #{<<"content">> => [],<<"refusal">> => null}}],
% ...
````
""".

-export([run/2]).

-doc "Public raw, typed and strict-tool Chat streams against a local fixture; no tool execution.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    % Compare raw chunks with the higher-level text and tool events on separate streams.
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
        CompletionParams = #{
            model => <<"gpt-6-luna">>,
            messages => [
                #{
                    <<"role">> => <<"user">>,
                    <<"content">> => <<"Reply briefly.">>
                }
            ],
            store => false,
            reasoning_effort => <<"none">>,
            max_completion_tokens => 64
        },
        raw(Client, CompletionParams),
        Schema = #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{<<"ok">> => #{<<"type">> => <<"boolean">>}},
            <<"required">> => [<<"ok">>],
            <<"additionalProperties">> => false
        },
        Validator = fun(ContentBytes) ->
            case json:decode(ContentBytes) of
                #{<<"ok">> := Flag} = Value when is_boolean(Flag), map_size(Value) =:= 1 ->
                    {ok, Value};
                _ ->
                    {error, invalid_answer}
            end
        end,
        high(Client, CompletionParams#{
            response_format => {typed, #{name => <<"Flag">>, schema => Schema, parse => Validator}}
        }),
        Tool = #{
            <<"type">> => <<"function">>,
            <<"function">> => #{
                <<"name">> => <<"flag">>,
                <<"strict">> => true,
                <<"parameters">> => Schema
            },
            parse => Validator
        },
        high(Client, CompletionParams#{
            tools => [Tool],
            tool_choice => #{
                <<"type">> => <<"function">>,
                <<"function">> => #{<<"name">> => <<"flag">>}
            },
            parallel_tool_calls => false
        })
    after
        ok = openai:close(Client)
    end.

-doc "Read raw events and close the stream.".
-spec raw(openai:client(), map()) -> ok.
raw(Client, CompletionParams) ->
    {ok, RawResponse} = openai_chat_completions:create(
        Client, CompletionParams#{stream => true}, #{
            response_mode => {raw, chat_completion}
        }
    ),
    {ok, Stream} = openai_response:parse(RawResponse),
    try
        {ok, Stream} = openai_response:parse(RawResponse),
        ok = openai_stream:consume(Stream, fun(Chunk) ->
            io:format("Raw chunk: ~p~n", [Chunk])
        end),
        {ok, Stream} = openai_response:parse(RawResponse)
    after
        ok = openai_stream:close(Stream)
    end.

-doc "Collect typed chat events and the final completion.".
-spec high(openai:client(), map()) -> ok.
high(Client, CompletionParams) ->
    {ok, Stream} = openai_chat_completions:stream(Client, CompletionParams),
    try
        show(Stream),
        case openai_chat_completions_stream:get_final_completion(Stream) of
            {ok, FinalCompletion} ->
                io:format("Final completion: ~p~n", [
                    openai_response:to_map(FinalCompletion, #{mode => native})
                ]);
            {error, Error} ->
                io:format("Final error: ~p~n", [maps:get(kind, Error)])
        end
    after
        ok = openai_stream:close(Stream)
    end.

-doc "Print the decoded result.".
-spec show(openai_stream:stream()) -> ok.
show(Stream) ->
    case openai_stream:next(Stream) of
        {ok, Event} ->
            show_event(Event),
            show(Stream);
        eos ->
            ok;
        {error, Error} ->
            io:format("Stream error: ~p~n", [maps:get(kind, Error)])
    end.

-doc "Print the relevant text or tool event.".
-spec show_event(map()) -> ok.
show_event(#{<<"type">> := <<"content.delta">>, <<"delta">> := Delta, <<"parsed">> := Parsed}) ->
    io:format("Content delta: ~ts~nPartial parsed content: ~p~n", [Delta, Parsed]);
show_event(#{<<"type">> := <<"content.done">>, <<"content">> := Content, <<"parsed">> := Parsed}) ->
    io:format("Content: ~ts~nValidated content: ~p~n", [Content, Parsed]);
show_event(#{<<"type">> := Type} = Event) when
    Type =:= <<"tool_calls.function.arguments.delta">>;
    Type =:= <<"tool_calls.function.arguments.done">>
->
    io:format("Tool arguments: ~p~n", [Event]);
show_event(#{<<"type">> := <<"refusal.delta">>, <<"delta">> := Delta}) ->
    io:format("Refusal: ~ts~n", [Delta]);
show_event(_) ->
    ok.
