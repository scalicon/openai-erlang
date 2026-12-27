%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(offline_transport).

-moduledoc """
Supply deterministic HTTP replies to the offline scheduling examples.

Run retries with this adapter. No key or network access is needed.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/offline_transport.erl").
3> c("examples/retries.erl").
4> retries:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/retries.erl").
retries:run().
```

Example output:

````text
Retry 429
Retry 503
Attempts: 3
Models: 0
````
""".

-export([options/1]).

-doc "Build a borrowed adapter with a finite sequence shared across attempts.".
-spec options([{integer(), map()}] | fun((map(), binary(), pos_integer()) -> {integer(), map()})) ->
    map().
options(Sequence) ->
    % All attempts share one counter. Each request keeps its own unread response bytes.
    Index = atomics:new(1, []),
    Driver = #{
        start => fun(Request, _) ->
            Ref = make_ref(),
            put(Ref, {Request, []}),
            {ok, Ref}
        end,
        send => fun(Ref, Bytes, _, _) ->
            {Request, Parts} = get(Ref),
            put(Ref, {Request, [Parts, Bytes]}),
            ok
        end,
        response => fun(Ref, _) ->
            {Status, Body} = begin
                {Request, Parts} = erase(Ref),
                Attempt = atomics:add_get(Index, 1, 1),
                case is_function(Sequence, 3) of
                    true -> Sequence(Request, iolist_to_binary(Parts), Attempt);
                    false -> lists:nth(Attempt, Sequence)
                end
            end,
            put(Ref, iolist_to_binary(json:encode(Body))),
            Wait =
                case Status of
                    429 -> [{<<"retry-after-ms">>, <<"10">>}];
                    503 -> [{<<"retry-after">>, <<"0.02">>}];
                    _ -> []
                end,
            {ok, Status, [{<<"content-type">>, <<"application/json">>} | Wait]}
        end,
        next => fun(Ref, _) ->
            case erase(Ref) of
                undefined -> eof;
                Data -> {ok, Data}
            end
        end,
        cancel => fun(Ref) ->
            erase(Ref),
            ok
        end,
        await_closed => fun(Ref, _) ->
            erase(Ref),
            ok
        end,
        close => fun() -> ok end
    },
    #{
        api_key => <<"offline">>,
        base_url => <<"https://retry.test/v1">>,
        trust_env => false,
        max_retries => 0,
        http_client => #{driver => Driver, ownership => borrowed}
    }.
