%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(public_requests).

-moduledoc """
Sequential and concurrent public GETs to a caller-supplied HTTPS endpoint; local fixture uses fake keys.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/public_requests.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/public_requests.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Fixture = openai_https_fixture:start(),
    CAFile = <<"_checkout/tmp/public-example-ca.pem">>,
    try
        PEM = public_key:pem_encode([
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ]),
        ok = file:write_file(CAFile, PEM),
        ok = public_requests:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile)
    after
        ok = openai_https_fixture:stop(Fixture),
        ok = file:delete(CAFile)
    end
end)().
```

Example output:

````text
sequential: ok (98 models)
Raw status: 200
parsed: ok (98 models)
expected_error: error authentication_error (status 401)
concurrent: ok (98 models)
concurrent: ok (98 models)
````
""".

-export([run/2, run_admin/2]).

-type worker() :: {pid(), reference()}.

-doc "Use the local Cowboy models fixture URL and PEM CA file. Makes five local GETs; no default OpenAI endpoint.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    % Each worker uses the same client. A monitor lets the owner account for every worker
    % exit.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-test-key">>,
        base_url => BaseURL,
        trust_env => false,
        tls => #{cacertfile => CAFile},
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        print(sequential, openai:get(Client, <<"/models">>, #{response_mode => json})),
        Separator =
            case binary:last(BaseURL) of
                $/ -> <<>>;
                _ -> <<"/">>
            end,
        AbsoluteURL = <<BaseURL/binary, Separator/binary, "models">>,
        case
            openai:request(
                Client,
                #{method => get, path => AbsoluteURL},
                #{response_mode => {raw, json}}
            )
        of
            {ok, RawResponse} ->
                #{status := Status} = openai_response:metadata(RawResponse),
                io:format("Raw status: ~p~n", [Status]),
                print(parsed, openai_response:parse(RawResponse));
            {error, _} = Error ->
                print(raw, Error)
        end,
        {ok, InvalidKey} = openai:copy(Client, #{api_key => <<"fake-invalid-key">>}),
        print(expected_error, openai:get(InvalidKey, <<"/models">>, #{response_mode => json})),
        concurrent(Client)
    after
        %% concurrent/1 confirms every worker DOWN before returning or raising.
        ok = openai:close(Client)
    end.

-doc "Local fake-key generic admin GET with explicit security; this is not an admin resource/Page API.".
-spec run_admin(binary(), binary()) -> ok.
run_admin(BaseURL, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-regular-key">>,
        admin_api_key => <<"fake-admin-key">>,
        base_url => BaseURL,
        trust_env => false,
        tls => #{cacertfile => CAFile},
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    try
        {ok, _} =
            Result = openai:get(Client, <<"/organization/projects">>, #{
                security => #{admin_api_key_auth => true},
                response_mode => json,
                query => #{<<"limit">> => 1}
            }),
        print(admin, Result)
    after
        ok = openai:close(Client)
    end.

-doc "Collect monitored requests under a shared deadline.".
-spec concurrent(openai:client()) -> ok.
concurrent(Client) ->
    Parent = self(),
    Token = make_ref(),
    Workers = [
        spawn_monitor(fun() ->
            Result = openai:get(Client, <<"/models">>, #{response_mode => json}),
            Parent ! {Token, self(), Result}
        end)
     || _ <- [1, 2]
    ],
    try
        Deadline = erlang:monotonic_time(millisecond) + 10000,
        lists:foreach(
            fun(Worker) ->
                print(concurrent, await(Worker, Token, Deadline))
            end,
            Workers
        )
    after
        stop_workers(Workers),
        flush_results(Token)
    end.

-doc "Wait for a monitored worker within the shared deadline.".
-spec await(worker(), reference(), integer()) -> openai:result().
await({Pid, Monitor}, Token, Deadline) ->
    receive
        {Token, Pid, Result} ->
            receive
                {'DOWN', Monitor, process, Pid, normal} -> Result;
                {'DOWN', Monitor, process, Pid, _} -> error(example_worker_failed)
            after remaining(Deadline) -> error(example_worker_timeout)
            end;
        {'DOWN', Monitor, process, Pid, _} ->
            error(example_worker_failed)
    after remaining(Deadline) -> error(example_worker_timeout)
    end.

-doc "Calculate the remaining wait in milliseconds.".
-spec remaining(integer()) -> non_neg_integer().
remaining(Deadline) ->
    erlang:max(0, Deadline - erlang:monotonic_time(millisecond)).

-doc "Stop outstanding requests and drain monitor messages.".
-spec stop_workers([worker()]) -> ok.
stop_workers(Workers) ->
    lists:foreach(
        fun({Pid, OriginalMonitor}) ->
            %% A fresh monitor also works when await/3 already consumed the original DOWN.
            Monitor = monitor(process, Pid),
            exit(Pid, kill),
            receive
                {'DOWN', Monitor, process, Pid, _} -> ok
            after 2000 -> error(example_worker_cleanup_timeout)
            end,
            demonitor(OriginalMonitor, [flush])
        end,
        Workers
    ).

-doc "Discard late results for this batch.".
-spec flush_results(reference()) -> ok.
flush_results(Token) ->
    receive
        {Token, _, _} -> flush_results(Token)
    after 0 -> ok
    end.

-doc "Print a labelled result without dumping credentials.".
-spec print(atom(), openai:result()) -> ok.
print(Label, {ok, #{<<"data">> := Models}}) when is_list(Models) ->
    io:format("~p: ok (~p models)~n", [Label, length(Models)]);
print(Label, {ok, Text}) when is_binary(Text) ->
    io:format("~p: text (~p UTF-8 bytes)~n", [Label, byte_size(Text)]);
print(Label, {ok, _}) ->
    io:format("~p: ok~n", [Label]);
print(Label, {error, Error}) ->
    %% Error bodies/headers and credentials do not belong in routine diagnostics.
    io:format("~p: error ~p (status ~p)~n", [
        Label, maps:get(kind, Error), maps:get(status, Error, undefined)
    ]).
