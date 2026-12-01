%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(chat_completions_stream).

-moduledoc "Public raw, typed and strict-tool Chat streams against a local fixture; no tool execution.".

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
