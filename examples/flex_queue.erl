%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(flex_queue).

-moduledoc """
Retry only the busy Flex job without changing tiers.

Offline. The ready job runs while the first job waits for its retry window. Both jobs share one deadline.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/offline_transport.erl").
3> c("examples/flex_queue.erl").
4> flex_queue:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/flex_queue.erl").
flex_queue:run().
```

Example output:

````text
wait: 2 attempts, ready: 1 attempt
````
""".

-export([run/0]).

-doc "Retry only the busy Flex job without changing tiers.".
-spec run() -> ok.
run() ->
    Attempts = atomics:new(2, []),
    Reply = fun(#{method := <<"POST">>}, Bytes, _) ->
        #{<<"input">> := Job, <<"service_tier">> := <<"flex">>} = json:decode(Bytes),
        Slot =
            case Job of
                <<"wait">> -> 1;
                <<"ready">> -> 2
            end,
        case {Slot, atomics:add_get(Attempts, Slot, 1)} of
            {1, 1} -> {429, #{error => #{code => <<"flex_unavailable">>}}};
            {1, 2} -> success(Job);
            {2, 1} -> success(Job)
        end
    end,
    {ok, Client} = openai:new(offline_transport:options(Reply)),
    try
        Deadline = erlang:monotonic_time(millisecond) + 5000,
        % Let the ready job proceed while the declined job waits.
        RetryAt = attempt(Client, <<"wait">>, Deadline),
        completed = attempt(Client, <<"ready">>, Deadline),
        Delay = max(0, RetryAt - erlang:monotonic_time(millisecond)),
        receive
        after Delay -> completed = attempt(Client, <<"wait">>, Deadline)
        end,
        2 = atomics:get(Attempts, 1),
        1 = atomics:get(Attempts, 2),
        io:format("wait: 2 attempts, ready: 1 attempt~n")
    after
        ok = openai:close(Client)
    end.

-doc "Requeue only an explicit Flex capacity denial, never a lost reply.".
-spec attempt(openai:client(), binary(), integer()) -> completed | integer().
attempt(Client, Job, Deadline) ->
    Params = #{model => <<"synthetic">>, input => Job, service_tier => <<"flex">>, store => false},
    Remaining = Deadline - erlang:monotonic_time(millisecond),
    true = Remaining > 0,
    case openai_responses:create(Client, Params, #{total_timeout_ms => Remaining}) of
        {error, #{status := 429, code := <<"flex_unavailable">>, headers := Headers}} ->
            Delay = binary_to_integer(proplists:get_value(<<"retry-after-ms">>, Headers)),
            erlang:monotonic_time(millisecond) + Delay;
        {ok, Response} ->
            Job = openai_response:output_text(Response),
            completed
    end.

-doc "Echo each complete job through the SDK response parser.".
-spec success(binary()) -> {200, map()}.
success(Job) ->
    Text = #{type => <<"output_text">>, text => Job, annotations => []},
    Message = #{
        type => <<"message">>, role => <<"assistant">>, status => <<"completed">>, content => [Text]
    },
    {200, #{id => <<"resp_", Job/binary>>, status => <<"completed">>, output => [Message]}}.
