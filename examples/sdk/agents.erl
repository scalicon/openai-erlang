%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(agents).

-moduledoc """
Agents turn collection through the public SDK. run_local/0 uses only the repository HTTPS fixture and fake credentials.

No cloud credentials are needed.

From the project root:

```text
$ rebar3 as test shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/agents.erl").
3> agents:run_local().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/agents.erl").
agents:run_local().
```

Example output:

````text
Answer: {"value":false}; parsed: [{[<<"output_parsed">>],
                                   #{<<"value">> => false}}]; metadata: #{status =>
                                                                              200,
                                                                          headers =>
                                                                              [{<<"content-length">>,
                                                                                <<"881">>},
                                                                               {<<"content-type">>,
% ...
````
""".

-export([run/2, run_local/0]).

%% The caller owns the existing idle session and all remote outputs. This helper
%% neither creates/deletes a session nor cancels its hosted turn on local close.

-doc "Agents turn collection through the public SDK. run_local/0 uses only the repository HTTPS fixture and fake credentials.".
-spec run(openai:client(), binary()) ->
    {ok, openai_agent_stream:result()} | {error, openai:error()}.
run(Client, SessionID) ->
    % Use the supplied session for one turn. Closing the stream leaves the caller's
    % client available.
    Format = #{
        name => <<"answer">>,
        schema => #{
            <<"type">> => <<"object">>,
            <<"properties">> => #{<<"value">> => #{<<"type">> => <<"boolean">>}}
        },
        parse => fun(Bytes) ->
            {ok, json:decode(Bytes)}
        end
    },
    {ok, Stream} = openai_beta_agents_sessions:stream(Client, SessionID, #{
        input => <<"Return JSON with value=false.">>, text_format => Format
    }),
    try
        {ok, Result} = openai_agent_stream:get_final_result(Stream),
        {ok, Result} = openai_agent_stream:get_final_result(Stream),
        io:format("Answer: ~s; parsed: ~p; metadata: ~p~n", [
            maps:get(output_text, Result), maps:get(parsed, Result), openai_stream:metadata(Stream)
        ]),
        {ok, Result}
    after
        ok = openai_stream:close(Stream)
    end.

-doc "Run the example with a temporary local fixture.".
-spec run_local() -> ok.
run_local() ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    {ok, Bytes} = file:read_file("test/openai_agents_resources_SUITE_data/workflow-reference.json"),
    #{<<"events">> := Events} = json:decode(Bytes),
    EventBytes = iolist_to_binary([
        [<<"data: ">>, json:encode(Event), <<"\n\n">>]
     || Event <- Events
    ]),
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/agents/sessions/session-test">> => [
                #{
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"application/json">>},
                        body => <<"{\"id\":\"session-test\",\"status\":\"idle\"}">>
                    }
                }
            ],
            <<"/v1/agents/sessions/session-test/events">> => [
                #{
                    response => #{
                        status => 200,
                        headers => #{
                            <<"content-type">> => <<"text/event-stream">>,
                            <<"x-request-id">> => <<"req_local_agents">>
                        },
                        body => EventBytes
                    }
                },
                #{response => #{status => 202, headers => #{}, body => <<>>}}
            ]
        }
    }),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example">>,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        trust_env => false,
        max_retries => 0,
        follow_redirects => false
    }),
    try
        {ok, #{parsed := [{[<<"output_parsed">>], #{<<"value">> := false}}]}} = run(
            Client, <<"session-test">>
        ),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.
