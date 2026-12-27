%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(responses_queue).

-moduledoc """
Run two workers within a request and token budget.

Offline. Reserve output tokens, block an oversized job and retry only the rate-limited job in the next window.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/offline_transport.erl").
3> c("examples/responses_queue.erl").
4> responses_queue:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/responses_queue.erl").
responses_queue:run().
```

Example output:

````text
3 jobs, 3 sends, 2 text results, 1 blocked
````
""".

-export([run/0]).

-doc "Run two workers within a request and token budget.".
-spec run() -> ok.
run() ->
    Attempts = atomics:new(2, []),
    Reply = fun(#{method := <<"POST">>}, Bytes, _) ->
        #{<<"input">> := Job} = json:decode(Bytes),
        Slot =
            case Job of
                <<"wait">> -> 1;
                <<"ready">> -> 2
            end,
        case {Slot, atomics:add_get(Attempts, Slot, 1)} of
            {1, 1} -> {429, #{error => #{code => <<"rate_limit_exceeded">>}}};
            {1, 2} -> success(Job);
            {2, 1} -> success(Job)
        end
    end,
    {ok, Client} = openai:new(offline_transport:options(Reply)),
    try
        % Reserve input plus 16 output tokens. Never split a job or retry a completed one.
        Jobs = [{<<"wait">>, 4}, {<<"ready">>, 4}, {<<"too big">>, 40}],
        {Admitted, [{<<"too big">>, 40}]} = lists:partition(
            fun({_, Tokens}) -> Tokens + 16 =< 40 end, Jobs
        ),
        Deadline = erlang:monotonic_time(millisecond) + 5000,
        [] = windows(Client, Admitted, Deadline, 2),
        2 = atomics:get(Attempts, 1),
        1 = atomics:get(Attempts, 2),
        io:format("3 jobs, 3 sends, 2 text results, 1 blocked~n")
    after
        ok = openai:close(Client)
    end.

-doc "Use at most two workers per window and carry only deferred or denied jobs forward.".
-spec windows(openai:client(), [{binary(), integer()}], integer(), integer()) ->
    [{binary(), integer()}].
windows(_, Jobs, _, 0) ->
    Jobs;
windows(Client, Jobs, Deadline, Left) ->
    {Batch, Deferred} = reserve(Jobs, 2, 40),
    Workers = [
        {Job, spawn_monitor(fun() -> exit({result, send(Client, Text, Deadline)}) end)}
     || {Text, _} = Job <- Batch
    ],
    Results = [
        receive
            {'DOWN', Ref, process, Pid, {result, Result}} -> {Job, Result};
            {'DOWN', Ref, process, Pid, _} -> {Job, failed}
        end
     || {Job, {Pid, Ref}} <- Workers
    ],
    [] = [Job || {Job, failed} <- Results],
    case Deferred ++ [Job || {Job, retry} <- Results] of
        [] ->
            [];
        Pending when Left > 1 ->
            % The 50 ms window also covers the fixture's 10 ms retry delay.
            receive
            after 50 -> windows(Client, Pending, Deadline, Left - 1)
            end;
        Pending ->
            Pending
    end.

-doc "Reserve a request slot and both input and output tokens before dispatch.".
-spec reserve([Job], integer(), integer()) -> {[Job], [Job]} when Job :: {binary(), integer()}.
reserve([{_, Input} = Job | Rest], Slots, Tokens) when Slots > 0, Input + 16 =< Tokens ->
    {Batch, Deferred} = reserve(Rest, Slots - 1, Tokens - Input - 16),
    {[Job | Batch], Deferred};
reserve(Jobs, _, _) ->
    {[], Jobs}.

-doc "Only an explicit rate denial is eligible for another window.".
-spec send(openai:client(), binary(), integer()) -> completed | retry.
send(Client, Job, Deadline) ->
    Remaining = Deadline - erlang:monotonic_time(millisecond),
    true = Remaining > 0,
    Params = #{model => <<"synthetic">>, input => Job, store => false, max_output_tokens => 16},
    case openai_responses:create(Client, Params, #{total_timeout_ms => Remaining}) of
        {error, #{status := 429}} ->
            retry;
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
