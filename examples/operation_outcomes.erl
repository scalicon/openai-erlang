%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(operation_outcomes).

-moduledoc """
Count operations, SDK calls and HTTP attempts separately.

Offline. Block one job locally, retry a retrieval and leave an uncertain submission unresolved.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/offline_transport.erl").
3> c("examples/operation_outcomes.erl").
4> operation_outcomes:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/operation_outcomes.erl").
operation_outcomes:run().
```

Example output:

````text
blocked, completed, unknown. 3 calls, 4 attempts, 1 receipt.
````
""".

-export([run/0]).

-doc "Count operations, SDK calls and HTTP attempts separately.".
-spec run() -> ok.
run() ->
    Options = offline_transport:options([
        {200, #{id => <<"resp_demo">>, status => <<"queued">>}},
        {429, #{}},
        {200, #{id => <<"resp_demo">>, status => <<"completed">>}},
        {200, #{status => <<"queued">>}}
    ]),
    Count = atomics:new(2, []),
    Observe = fun(#{attempts_sent := Attempts}) ->
        atomics:add(Count, 1, 1),
        atomics:add(Count, 2, Attempts)
    end,
    {ok, Client} = openai:new(Options#{on_call_finished => Observe}),
    try
        blocked = operation(Client, false),
        0 = atomics:get(Count, 1),
        {completed, <<"resp_demo">>} = operation(Client, true),
        2 = atomics:get(Count, 1),
        3 = atomics:get(Count, 2),
        unknown = operation(Client, true),
        3 = atomics:get(Count, 1),
        4 = atomics:get(Count, 2),
        io:format("blocked, completed, unknown. 3 calls, 4 attempts, 1 receipt.~n")
    after
        ok = openai:close(Client)
    end.

-doc "An ambiguous create cannot be replayed. Only retrieval gets a retry.".
-spec operation(openai:client(), boolean()) -> blocked | unknown | {completed, binary()}.
operation(_, false) ->
    blocked;
operation(Client, true) ->
    Params = #{model => <<"synthetic">>, input => <<"Example">>, background => true},
    case openai_responses:create(Client, Params) of
        {ok, Response} ->
            case openai_response:to_map(Response) of
                #{<<"id">> := Id, <<"status">> := <<"queued">>} when
                    is_binary(Id), byte_size(Id) > 0
                ->
                    {ok, Final} = openai_responses:retrieve(Client, Id, #{}, #{max_retries => 1}),
                    #{<<"id">> := Id, <<"status">> := <<"completed">>} = openai_response:to_map(
                        Final
                    ),
                    {completed, Id};
                _ ->
                    unknown
            end;
        {error, _} ->
            unknown
    end.
