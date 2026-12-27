%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(response_operations).

-moduledoc """
Public count/compact/background cancellation against a local HTTPS fixture.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/response_operations.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/response_operations.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    {ok, Count} = file:read_file("test/openai_response_operations_SUITE_data/count.body.json"),
    {ok, Compact} = file:read_file("test/openai_response_operations_SUITE_data/compact.body.json"),
    {ok, Cancel} = file:read_file("test/openai_response_operations_SUITE_data/cancel.body.json"),
    MakeResponseStep = fun(Body) ->
        #{
            response => #{
                status => 200,
                body => Body,
                headers => #{<<"content-type">> => <<"application/json">>}
            }
        }
    end,
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/responses/input_tokens">> => [MakeResponseStep(Count)],
            <<"/v1/responses/compact">> => [MakeResponseStep(Compact)],
            <<"/v1/responses">> => [MakeResponseStep(Cancel)],
            <<"/v1/responses/resp_fixture/cancel">> => [MakeResponseStep(Cancel)],
            <<"/v1/responses/resp_fixture">> => [MakeResponseStep(<<"ack">>)]
        }
    }),
    CAFile = <<"_checkout/tmp/operations-example-ca.pem">>,
    try
        PEM = public_key:pem_encode([
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ]),
        ok = file:write_file(CAFile, PEM),
        ok = response_operations:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        ok = file:delete(CAFile)
    end
end)().
```

Example output:

````text
Input tokens: 8
Compacted object: response.compaction
Server state after cancel: cancelled
Deletion acknowledged
````
""".

-export([run/2]).

-doc "Use fake credentials and a local CA; finally delete the created object and close Client.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    % Track the background response by ID so cancellation targets the job created by this
    % run.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        tls => #{cacertfile => CAFile},
        trust_env => false,
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        {ok, Count} = openai_responses_input_tokens:count(Client, #{
            model => <<"gpt-6-luna">>, input => <<"Hi.">>
        }),
        io:format("Input tokens: ~p~n", [
            maps:get(<<"input_tokens">>, object(Count))
        ]),
        {ok, RawResponse} = openai_responses:compact(
            Client,
            #{
                model => <<"gpt-6-luna">>,
                input => [#{<<"role">> => <<"user">>, <<"content">> => <<"Hi.">>}],
                service_tier => <<"default">>
            },
            #{response_mode => {raw, compaction}}
        ),
        {ok, Compacted} = openai_response:parse(RawResponse),
        {ok, Compacted} = openai_response:parse(RawResponse),
        io:format("Compacted object: ~s~n", [
            maps:get(<<"object">>, object(Compacted))
        ]),
        {ok, Created} = openai_responses:create(Client, #{
            model => <<"gpt-6-luna">>,
            input => <<"Reply with exactly OK.">>,
            background => true,
            store => true,
            max_output_tokens => 32,
            reasoning => #{<<"effort">> => <<"none">>}
        }),
        ID = maps:get(<<"id">>, object(Created)),
        try
            case openai_responses:cancel(Client, ID) of
                {ok, Cancelled} ->
                    io:format("Server state after cancel: ~s~n", [
                        maps:get(<<"status">>, object(Cancelled))
                    ]);
                {error, #{kind := Kind}} ->
                    io:format("Cancel failed: ~p; still attempting deletion~n", [Kind])
            end
        after
            %% `openai:close/1` only releases local resources, not the server object.
            case openai_responses:delete(Client, ID) of
                {ok, null} ->
                    io:format("Deletion acknowledged~n");
                {error, #{kind := DeleteKind}} ->
                    io:format("Deletion unconfirmed: ~p~n", [DeleteKind]),
                    error(example_cleanup_unconfirmed)
            end
        end
    after
        ok = openai:close(Client)
    end.

-doc "Require a decoded response object.".
-spec object(openai_response:response()) -> map().
object(Value) ->
    case openai_response:to_map(Value) of
        Map when is_map(Map) -> Map;
        _ -> error(example_expected_model)
    end.
