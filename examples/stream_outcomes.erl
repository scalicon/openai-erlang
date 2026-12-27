%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(stream_outcomes).

-moduledoc """
Distinguish completion, timeout, disconnect, failure and user cancellation.

Requires OPENAI_API_KEY. To stop an idle reader, call consume(Ref) and send {stop, Ref} to the calling process from another process.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/stream_outcomes.erl").
3> stream_outcomes:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/stream_outcomes.erl").
stream_outcomes:run().
```

Example output (model responses vary):

````text
completed
````
""".

-export([run/0, consume/1]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Distinguish completion, timeout, disconnect, failure and user cancellation.".
-spec run() -> ok.
run() ->
    Ref = make_ref(),
    io:format("~p~n", [consume(Ref)]).

-doc "Send {stop, Ref} to the caller to interrupt even an idle stream.".
-spec consume(reference()) -> completed | failed | timeout | disconnect | user_stop.
consume(Ref) ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        receive
            {stop, Ref} -> user_stop
        after 0 ->
            {Worker, Monitor} = spawn_monitor(fun() -> exit({outcome, request(Client)}) end),
            receive
                {'DOWN', Monitor, process, Worker, {outcome, Kind}} ->
                    Kind;
                {'DOWN', Monitor, process, Worker, _} ->
                    failed;
                {stop, Ref} ->
                    % Owner death cancels blocked reads. Drain its monitor before closing the Client.
                    exit(Worker, kill),
                    receive
                        {'DOWN', Monitor, process, Worker, _} -> user_stop
                    end
            end
        end
    after
        ok = openai:close(Client)
    end.

-doc "Keep private stream errors out of the printed outcome.".
-spec request(openai:client()) -> atom().
request(Client) ->
    case
        openai_responses:create(Client, #{
            model => ?MODEL, input => <<"Say hello.">>, store => false, stream => true
        })
    of
        {ok, Stream} ->
            try
                read(Stream, undefined)
            after
                openai_stream:close(Stream)
            end;
        {error, Error} ->
            failure(Error)
    end.

-doc "Require a terminal event for the response that was created.".
-spec read(openai_stream:stream(), binary() | undefined) -> atom().
read(Stream, Known) ->
    case openai_stream:next(Stream) of
        eos ->
            disconnect;
        {error, Error} ->
            failure(Error);
        {ok, #{<<"type">> := <<"response.created">>, <<"response">> := #{<<"id">> := Id}}} when
            is_binary(Id), (Known =:= undefined orelse Known =:= Id)
        ->
            case string:trim(Id) of
                <<>> -> failed;
                _ -> read(Stream, Id)
            end;
        {ok, #{
            <<"type">> := <<"response.completed">>,
            <<"response">> := #{<<"id">> := Id, <<"output">> := Output} = Final
        }} when is_binary(Id), is_list(Output), (Known =:= undefined orelse Known =:= Id) ->
            case
                string:trim(Id) =/= <<>> andalso
                    lists:member(maps:get(<<"status">>, Final, null), [null, <<"completed">>]) andalso
                    maps:get(<<"error">>, Final, null) =:= null andalso
                    maps:get(<<"incomplete_details">>, Final, null) =:= null
            of
                true -> completed;
                false -> failed
            end;
        {ok, #{<<"type">> := Type}} when
            Type =:= <<"response.created">>;
            Type =:= <<"response.completed">>;
            Type =:= <<"response.failed">>;
            Type =:= <<"response.incomplete">>;
            Type =:= <<"error">>
        ->
            failed;
        {ok, _} ->
            read(Stream, Known)
    end.

-doc "Distinguish transport interruptions from API errors.".
-spec failure(map()) -> timeout | disconnect | failed.
failure(#{kind := timeout}) -> timeout;
failure(#{kind := connection_error}) -> disconnect;
failure(_) -> failed.
