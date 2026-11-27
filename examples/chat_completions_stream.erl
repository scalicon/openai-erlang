%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(chat_completions_stream).

-moduledoc "Public raw, typed and strict-tool Chat streams against a local fixture; no tool execution.".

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
                    <<"content">> => <<"Reply briefly.">>
                }
            ],
            store => false,
            reasoning_effort => <<"none">>,
            max_completion_tokens => 64
        },
        raw(C, P),
        Schema = #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{<<"ok">> => #{<<"type">> => <<"boolean">>}},
            <<"required">> => [<<"ok">>],
            <<"additionalProperties">> => false
        },
        Validator = fun(B) ->
            case json:decode(B) of
                #{<<"ok">> := V} = Value when is_boolean(V), map_size(Value) =:= 1 ->
                    {ok, Value};
                _ ->
                    {error, invalid_answer}
            end
        end,
        high(C, P#{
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
        high(C, P#{
            tools => [Tool],
            tool_choice => #{
                <<"type">> => <<"function">>,
                <<"function">> => #{<<"name">> => <<"flag">>}
            },
            parallel_tool_calls => false
        })
    after
        ok = openai:close(C)
    end.

raw(C, P) ->
    {ok, Raw} = openai_chat_completions:create(C, P#{stream => true}, #{
        response_mode => {raw, chat_completion}
    }),
    {ok, S} = openai_response:parse(Raw),
    try
        {ok, S} = openai_response:parse(Raw),
        ok = openai_stream:consume(S, fun(E) ->
            io:format("Raw chunk: ~p~n", [E])
        end),
        {ok, S} = openai_response:parse(Raw)
    after
        ok = openai_stream:close(S)
    end.

high(C, P) ->
    {ok, S} = openai_chat_completions:stream(C, P),
    try
        show(S),
        case openai_chat_completions_stream:get_final_completion(S) of
            {ok, V} ->
                io:format("Final completion: ~p~n", [openai_response:to_map(V, #{mode => native})]);
            {error, E} ->
                io:format("Final error: ~p~n", [maps:get(kind, E)])
        end
    after
        ok = openai_stream:close(S)
    end.

show(S) ->
    case openai_stream:next(S) of
        {ok, E} ->
            show_event(E),
            show(S);
        eos ->
            ok;
        {error, E} ->
            io:format("Stream error: ~p~n", [maps:get(kind, E)])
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
