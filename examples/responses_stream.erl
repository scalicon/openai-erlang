%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(responses_stream).

-moduledoc "Public pull-based Responses example for a caller-supplied local HTTPS fixture; fake key only.".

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
        Params = #{model => <<"gpt-6-luna">>, input => <<"Reply briefly.">>, store => false},
        case openai_responses:stream(Client, Params) of
            {ok, Stream} ->
                try
                    show_events(Stream),
                    case openai_responses_stream:get_final_response(Stream) of
                        {ok, Final} ->
                            io:format("Final text: ~ts~n", [openai_response:output_text(Final)]);
                        {error, Error} ->
                            io:format("Final error: ~p~n", [maps:get(kind, Error)])
                    end
                after
                    ok = openai_stream:close(Stream)
                end;
            {error, Error} ->
                io:format("Open error: ~p~n", [maps:get(kind, Error)])
        end,
        raw(Client, Params),
        typed(Client, Params),
        retrieve(Client)
    after
        ok = openai:close(Client)
    end.

raw(Client, Params) ->
    {ok, RawResponse} = openai_responses:create(Client, Params#{stream => true}, #{
        response_mode => {raw, responses}
    }),
    {ok, Stream} = openai_response:parse(RawResponse),
    try
        {ok, Stream} = openai_response:parse(RawResponse),
        io:format("Raw status: ~p; parse shares cursor~n", [
            maps:get(status, openai_response:metadata(RawResponse))
        ]),
        show_events(Stream),
        {ok, Stream} = openai_response:parse(RawResponse),
        eos = openai_stream:next(Stream)
    after
        ok = openai_stream:close(Stream)
    end.

typed(Client, Params) ->
    Format = #{
        name => <<"Answer">>,
        schema => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{<<"value">> => #{<<"type">> => <<"string">>}},
            <<"required">> => [<<"value">>],
            <<"additionalProperties">> => false
        },
        parse => fun(Bytes) ->
            case json:decode(Bytes) of
                #{<<"value">> := Value} = Data when map_size(Data) =:= 1, is_binary(Value) ->
                    {ok, Data};
                _ ->
                    {error, invalid_answer}
            end
        end
    },
    {ok, Stream} = openai_responses:stream(Client, Params#{text_format => Format}),
    try
        case openai_responses_stream:get_final_response(Stream) of
            {ok, Final} ->
                [#{<<"content">> := [#{<<"parsed">> := Parsed} | _]} | _] =
                    maps:get(<<"output">>, openai_response:to_map(Final)),
                io:format("Typed answer: ~p~n", [Parsed]);
            {error, Error} ->
                io:format("Typed error: ~p~n", [maps:get(kind, Error)])
        end
    after
        ok = openai_stream:close(Stream)
    end.

retrieve(Client) ->
    %% The local fixture supplies this pre-existing stored response. No real
    %% resource is created, retained or deleted by this example.
    {ok, Stream} = openai_responses:stream(Client, #{
        response_id => <<"fixture-response">>, starting_after => 5
    }),
    try
        show_events(Stream),
        case openai_responses_stream:get_final_response(Stream) of
            {ok, Final} ->
                io:format("Retrieved text: ~ts~n", [openai_response:output_text(Final)]);
            {error, Error} ->
                io:format("Retrieve error: ~p~n", [maps:get(kind, Error)])
        end
    after
        ok = openai_stream:close(Stream)
    end.

show_events(Stream) ->
    case openai_stream:next(Stream) of
        {ok, Event} ->
            io:format("Event ~p: ~ts~n", [
                maps:get(<<"sequence_number">>, Event), maps:get(<<"type">>, Event)
            ]),
            show_events(Stream);
        eos ->
            ok;
        {error, Error} ->
            io:format("Stream error: ~p~n", [maps:get(kind, Error)])
    end.
