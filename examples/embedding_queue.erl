%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(embedding_queue).

-moduledoc """
Share a billing pause across two workers without splitting token arrays.

Offline. Start `rebar3 as test shell` to load the local HTTPS fixture. Two clients share one billing pool. The example simulates an operator confirming a billing change.

From the project root:

```text
$ rebar3 as test shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/embedding_queue.erl").
3> embedding_queue:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/embedding_queue.erl").
embedding_queue:run().
```

Example output:

````text
2 completed, 2 deferred. Shared billing pause cleared after confirmation.
````
""".

-export([run/0]).

-doc "Share a billing pause across two workers without splitting token arrays.".
-spec run() -> ok.
run() ->
    {ok, _} = application:ensure_all_started(cowboy),
    Fixture = openai_https_fixture:start(#{routes => #{<<"/v1/embeddings">> => replies()}}),
    try
        URL = <<(maps:get(url, Fixture))/binary, "v1">>,
        Options = #{
            base_url => URL,
            tls => #{cacerts => maps:get(cacerts, Fixture)},
            api_key => <<"offline">>,
            organization => <<"org">>,
            project => <<"project">>,
            trust_env => false,
            follow_redirects => false,
            max_retries => 0
        },
        {ok, Pool} = openai_embedding_billing:new(<<"fixture">>),
        try
            with_worker(Pool, Options, fun(First) ->
                with_worker(Pool, Options, fun(Second) -> process_jobs(First, Second) end)
            end)
        after
            ok = openai_embedding_billing:close(Pool)
        end
    after
        openai_https_fixture:stop(Fixture)
    end.

-doc "Bind independent borrowed clients to one billing pool.".
-spec with_worker(openai_embedding_billing:pool(), map(), fun(
    (openai_embedding_billing:worker()) -> ok
)) -> ok.
with_worker(Pool, Options, Run) ->
    {ok, Client} = openai:new(Options),
    try
        {ok, Worker} = openai_embedding_billing:bind(Pool, Client, #{key_alias => <<"demo">>}, [
            maps:get(base_url, Options)
        ]),
        Run(Worker)
    after
        ok = openai:close(Client)
    end.

-doc "After a confirmed change, submit only the denied job. Never replay the completed job.".
-spec process_jobs(openai_embedding_billing:worker(), openai_embedding_billing:worker()) -> ok.
process_jobs(First, Second) ->
    Jobs = [[42, 11], [17], [7, 9], [42]],
    {Ready, [[7, 9], [42]]} = lists:split(2, Jobs),
    3 = lists:sum([length(Tokens) || Tokens <- Ready]),
    [Done, Pending] = [#{input => Tokens, timeout_ms => 5000} || Tokens <- Ready],
    {ok, _} = openai_embedding_billing:create(First, Done),
    {paused, #{state := Pause}} = openai_embedding_billing:create(Second, Pending),
    {paused, #{state := Pause, error := null}} = openai_embedding_billing:create(First, Pending),
    % The fixture represents an operator who has corrected the billing issue.
    {ok, _} = openai_embedding_billing:confirm_change(First, Pause),
    {ok, _} = openai_embedding_billing:create(Second, Pending),
    {ok, #{project := #{code := null}}} = openai_embedding_billing:snapshot(First),
    io:format("2 completed, 2 deferred. Shared billing pause cleared after confirmation.~n").

-doc "Serve a definite project denial between two successful local embedding calls.".
-spec replies() -> [map()].
replies() ->
    Reply = fun(Status, Body) ->
        #{
            response => #{
                status => Status,
                headers => #{
                    <<"content-type">> => <<"application/json">>,
                    <<"x-should-retry">> => <<"false">>
                },
                body => iolist_to_binary(json:encode(Body))
            }
        }
    end,
    Success = Reply(200, #{
        object => <<"list">>,
        model => <<"fixture">>,
        data => [#{object => <<"embedding">>, index => 0, embedding => [0.5]}],
        usage => #{prompt_tokens => 1, total_tokens => 1}
    }),
    [Success, Reply(429, #{error => #{code => <<"project_spend_limit_exceeded">>}}), Success].
