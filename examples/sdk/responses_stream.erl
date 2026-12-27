%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(responses_stream).

-moduledoc """
Public pull-based Responses example for a caller-supplied local HTTPS fixture; fake key only.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/responses_stream.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/responses_stream.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    {ok, TextSSEBytes} = file:read_file("test/openai_sse_SUITE_data/text.sse"),
    {ok, TypedSSEBytes} = file:read_file("test/openai_sse_SUITE_data/structured.sse"),
    {ok, KeepaliveSSEBytes} = file:read_file("test/openai_sse_SUITE_data/keepalive.sse"),
    MakeResponseStep = fun(Body) ->
        #{
            expect => #{method => <<"POST">>},
            response => #{
                status => 200,
                body => Body,
                headers => #{<<"content-type">> => <<"text/event-stream">>}
            }
        }
    end,
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/responses">> => [
                MakeResponseStep(TextSSEBytes),
                MakeResponseStep(TextSSEBytes),
                MakeResponseStep(TypedSSEBytes)
            ],
            <<"/v1/responses/fixture-response">> => [
                #{
                    expect => #{method => <<"GET">>, query => <<"stream=true">>},
                    response => #{
                        status => 200,
                        body => <<KeepaliveSSEBytes/binary, TextSSEBytes/binary>>,
                        headers => #{<<"content-type">> => <<"text/event-stream">>}
                    }
                }
            ]
        }
    }),
    CAFile = <<"_checkout/tmp/sse-example-ca.pem">>,
    try
        ok = file:write_file(
            CAFile,
            public_key:pem_encode([
                {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
             || Certificate <- maps:get(cacerts, Fixture)
            ])
        ),
        ok = responses_stream:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        ok = file:delete(CAFile)
    end
end)().
```

Example output:

````text
Event 0: response.created
Event 1: response.in_progress
Event 2: response.output_item.added
Event 3: response.content_part.added
Event 4: response.output_text.delta
Event 5: response.output_text.done
Event 6: response.content_part.done
Event 7: response.output_item.done
Event 8: response.completed
Final text: OK
Raw status: 200; parse shares cursor
Event 0: response.created
Event 1: response.in_progress
Event 2: response.output_item.added
Event 3: response.content_part.added
Event 4: response.output_text.delta
Event 5: response.output_text.done
Event 6: response.content_part.done
Event 7: response.output_item.done
Event 8: response.completed
Typed answer: #{<<"value">> => <<"OK">>}
Event 6: response.content_part.done
Event 7: response.output_item.done
Event 8: response.completed
Retrieved text: OK
````
""".

-export([run/2]).

-doc "Public pull-based Responses example for a caller-supplied local HTTPS fixture; fake key only.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    % Compare raw event consumption with the typed stream and a separate retrieval.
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

-doc "Read raw events and close the stream.".
-spec raw(openai:client(), map()) -> ok.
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

-doc "Read the typed response stream.".
-spec typed(openai:client(), map()) -> ok.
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

-doc "Retrieve an existing response as a stream.".
-spec retrieve(openai:client()) -> ok.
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

-doc "Print successive server events.".
-spec show_events(openai_stream:stream()) -> ok.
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
