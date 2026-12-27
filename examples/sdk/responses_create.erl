%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(responses_create).

-moduledoc """
Public stored Response lifecycle against a caller-supplied local HTTPS fixture.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/responses_create.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/responses_create.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    {ok, Body} = file:read_file("test/openai_responses_SUITE_data/retrieve.body.json"),
    {ok, Ack} = file:read_file("test/openai_responses_SUITE_data/delete.body.json"),
    MakeResponseStep = #{
        response => #{
            status => 200,
            body => Body,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"local-example-id">>
            }
        }
    },
    Deleted = #{
        response => #{
            status => 200,
            body => Ack,
            headers => #{<<"content-type">> => <<"application/json">>}
        }
    },
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/responses">> => [MakeResponseStep],
            <<"/v1/responses/resp_fixture">> => [MakeResponseStep, MakeResponseStep, Deleted]
        }
    }),
    CAFile = <<"_checkout/tmp/responses-example-ca.pem">>,
    try
        PEM = public_key:pem_encode([
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ]),
        ok = file:write_file(CAFile, PEM),
        ok = responses_create:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture),
        ok = file:delete(CAFile)
    end
end)().
```

Example output:

````text
Output: OK
Output: OK
Output: OK
Delete status: 200; parsed null
````
""".

-export([run/2]).

-doc "Local fake-key create/retrieve/delete; server cleanup precedes Client close even on retrieval failure.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    % Inspect the deletion response separately to confirm the SDK sent just one attempt.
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
        Params = #{
            model => <<"gpt-6-luna">>,
            input => <<"Reply with exactly OK.">>,
            max_output_tokens => 32,
            reasoning => #{<<"effort">> => <<"none">>},
            stream => false,
            background => false,
            store => true
        },
        case openai_responses:create(Client, Params) of
            {ok, Text} when is_binary(Text) ->
                %% No usable stored ID: do not invent a retrieve/delete target.
                show({ok, Text});
            {ok, Created} ->
                ID =
                    case openai_response:to_map(Created) of
                        #{<<"id">> := ResponseID} -> ResponseID;
                        _ -> error(example_create_outcome_unknown)
                    end,
                try
                    show({ok, Created}),
                    show(openai_responses:retrieve(Client, ID)),
                    {ok, RawResponse} = openai_responses:retrieve(Client, ID, #{}, #{
                        response_mode => {raw, responses}
                    }),
                    show(openai_response:parse(RawResponse))
                after
                    %% Closing HTTP resources does not delete a stored server object.
                    cleanup(Client, ID)
                end;
            {error, Error} ->
                io:format("Create error: ~p~n", [maps:get(kind, Error)])
        end
    after
        ok = openai:close(Client)
    end.

-doc "Delete the resource created by this run.".
-spec cleanup(openai:client(), binary()) -> ok.
cleanup(Client, ID) ->
    case openai_responses:delete(Client, ID, #{response_mode => {raw, none}}) of
        {ok, RawResponse} ->
            #{status := Status, call_summary := #{attempts_sent := 1}} =
                openai_response:metadata(RawResponse),
            {ok, null} = openai_response:parse(RawResponse),
            io:format("Delete status: ~p; parsed null~n", [Status]);
        {error, Error} ->
            io:format("Delete error: ~p; server cleanup unconfirmed~n", [maps:get(kind, Error)]),
            error(example_cleanup_unconfirmed)
    end.

-doc "Print the decoded result.".
-spec show(openai:result()) -> ok.
show({ok, Text}) when is_binary(Text) ->
    io:format("Non-JSON success: ~p text bytes; no model or stored ID confirmed~n", [
        byte_size(Text)
    ]);
show({ok, Response}) ->
    case openai_response:output_text(Response) of
        Text when is_binary(Text) ->
            io:format("Output: ~ts~n", [Text]);
        {error, Error} ->
            io:format("Output error: ~p~n", [maps:get(kind, Error)])
    end;
show({error, Error}) ->
    io:format("Create error: ~p~n", [maps:get(kind, Error)]).
