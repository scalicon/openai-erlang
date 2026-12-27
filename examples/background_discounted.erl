%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(background_discounted).

-moduledoc """
Save the job ID before retrieving the result.

Offline. A two-hour window requires explicit consent. The local checkpoint records an unknown submission before sending and is removed after completion. No billing discount is measured.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/offline_transport.erl").
3> c("examples/background_discounted.erl").
4> background_discounted:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/background_discounted.erl").
background_discounted:run().
```

Example output:

````text
Queued once, resumed twice, completed resp_demo
````
""".

-export([run/0]).

-doc "Save the job ID before retrieving the result.".
-spec run() -> ok.
run() ->
    Reply = fun
        (#{method := <<"POST">>}, Bytes, 1) ->
            #{
                <<"background_options">> := #{<<"completion_window">> := <<"2h">>},
                <<"background">> := true
            } = json:decode(Bytes),
            {200, #{id => <<"resp_demo">>, status => <<"queued">>}};
        (#{method := <<"GET">>, url := URL}, _, Attempt) when Attempt =< 3 ->
            {_, _} = binary:match(URL, <<"/responses/resp_demo">>),
            Status =
                case Attempt of
                    2 -> <<"in_progress">>;
                    3 -> <<"completed">>
                end,
            {200, #{id => <<"resp_demo">>, status => Status}}
    end,
    {ok, Client} = openai:new(offline_transport:options(Reply)),
    try
        {error, no_consent} = submit(Client, false, "unused"),
        Path = "discount-" ++ integer_to_list(erlang:system_time(nanosecond)) ++ ".json",
        ok = submit(Client, true, Path),
        <<"in_progress">> = resume(Client, Path),
        <<"completed">> = resume(Client, Path),
        ok = file:delete(Path),
        io:format("Queued once, resumed twice, completed resp_demo~n")
    after
        ok = openai:close(Client)
    end.

-doc "Create the checkpoint exclusively before dispatch. Leave it unknown on a lost reply.".
-spec submit(openai:client(), boolean(), string()) -> ok | {error, no_consent}.
submit(_, false, _) ->
    {error, no_consent};
submit(Client, true, Path) ->
    ok = file:write_file(Path, json:encode(#{status => <<"submission_unknown">>}), [exclusive]),
    Params = #{
        model => <<"synthetic">>,
        input => <<"Example">>,
        background => true,
        stream => false,
        store => false,
        service_tier => <<"default">>,
        background_options => #{<<"completion_window">> => <<"2h">>}
    },
    {ok, Response} = openai_responses:create(Client, Params),
    #{<<"id">> := Id, <<"status">> := <<"queued">>} = openai_response:to_map(Response),
    ok = file:write_file(Path, json:encode(#{response_id => Id})).

-doc "Retrieve only a known ID. An unknown submission needs reconciliation.".
-spec resume(openai:client(), string()) -> binary().
resume(Client, Path) ->
    {ok, Bytes} = file:read_file(Path),
    #{<<"response_id">> := Id} = json:decode(Bytes),
    {ok, Response} = openai_responses:retrieve(Client, Id, #{}),
    #{<<"id">> := Id, <<"status">> := Status} = openai_response:to_map(Response),
    Status.
