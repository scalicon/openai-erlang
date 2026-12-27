%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(stateless_responses).

-moduledoc """
Validate both stateless turns and replay the first output in order.

Requires OPENAI_API_KEY. Optionally set OPENAI_MODEL. Preserve encrypted reasoning and commentary, remove only created_by and stop if history cannot be replayed.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/stateless_responses.erl").
3> stateless_responses:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/stateless_responses.erl").
stateless_responses:run().
```

Example output (model responses vary):

````text
Second turn completed.
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Validate both stateless turns and replay the first output in order.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        History = [#{<<"role">> => <<"user">>, <<"content">> => <<"Remember the number 17.">>}],
        First = turn(Client, History),
        Items = completed_output(First),
        true = lists:all(fun replayable/1, Items),
        Question = #{
            <<"role">> => <<"user">>, <<"content">> => <<"What number did I ask you to remember?">>
        },
        Second = turn(
            Client, History ++ [maps:remove(<<"created_by">>, Item) || Item <- Items] ++ [Question]
        ),
        _ = completed_output(Second),
        case maps:get(<<"input_transformations">>, Second, null) of
            Changes when is_list(Changes) ->
                [
                    io:format("Reasoning item removed.~n")
                 || #{<<"type">> := <<"reasoning">>, <<"action">> := <<"removed">>} <- Changes
                ];
            _ ->
                ok
        end,
        io:format("Second turn completed.~n")
    after
        ok = openai:close(Client)
    end.

-doc "Use the original JSON before any response model coercion.".
-spec turn(openai:client(), [map()]) -> map().
turn(Client, Input) ->
    Model = list_to_binary(os:getenv("OPENAI_MODEL", binary_to_list(?MODEL))),
    Params = #{
        model => Model,
        input => Input,
        store => false,
        include => [<<"reasoning.encrypted_content">>]
    },
    case openai_responses:create(Client, Params, #{response_mode => {raw, responses}}) of
        {ok, Raw} ->
            case openai_response:json(Raw) of
                {ok, Data} when is_map(Data) -> Data;
                _ -> error(invalid_response)
            end;
        {error, #{kind := Kind}} ->
            error({check_outcome_before_retry, Kind})
    end.

-doc "Reject partial turns and commentary without an answer.".
-spec completed_output(map()) -> [map()].
completed_output(Response) ->
    Output = maps:get(<<"output">>, Response, null),
    Valid =
        maps:get(<<"status">>, Response, null) =:= <<"completed">> andalso
            maps:get(<<"error">>, Response, null) =:= null andalso
            maps:get(<<"incomplete_details">>, Response, null) =:= null andalso
            is_list(Output) andalso lists:all(fun completed_item/1, Output) andalso
            lists:any(
                fun(Item) ->
                    maps:get(<<"type">>, Item) =:= <<"message">> andalso
                        lists:member(maps:get(<<"phase">>, Item, null), [null, <<"final_answer">>])
                end,
                Output
            ),
    case Valid of
        true -> Output;
        false -> error(unusable_turn)
    end.

-doc "Only replay known message phases and encrypted reasoning.".
-spec replayable(map()) -> boolean().
replayable(#{<<"type">> := <<"message">>} = Item) ->
    lists:member(maps:get(<<"phase">>, Item, null), [null, <<"commentary">>, <<"final_answer">>]);
replayable(#{<<"encrypted_content">> := Bytes}) ->
    is_binary(Bytes) andalso byte_size(Bytes) > 0;
replayable(_) ->
    false.

-doc "Check the entire item before adding anything to history.".
-spec completed_item(term()) -> boolean().
completed_item(
    #{<<"type">> := <<"reasoning">>, <<"id">> := Id, <<"summary">> := Summary} = Item
) when is_binary(Id), is_list(Summary) ->
    Content = maps:get(<<"content">>, Item, []),
    maps:get(<<"status">>, Item, <<"completed">>) =:= <<"completed">> andalso
        lists:all(
            fun
                (#{<<"type">> := <<"summary_text">>, <<"text">> := Text}) -> is_binary(Text);
                (_) -> false
            end,
            Summary
        ) andalso
        is_list(Content) andalso
        lists:all(
            fun
                (#{<<"type">> := <<"reasoning_text">>} = Part) ->
                    is_binary(maps:get(<<"text">>, Part, null));
                (#{<<"type">> := Type}) when is_binary(Type) -> string:trim(Type) =/= <<>>;
                (_) ->
                    false
            end,
            Content
        );
completed_item(#{
    <<"type">> := <<"message">>,
    <<"role">> := <<"assistant">>,
    <<"status">> := <<"completed">>,
    <<"id">> := Id,
    <<"content">> := Content
}) when is_binary(Id), is_list(Content), Content =/= [] ->
    lists:all(
        fun
            (#{<<"type">> := <<"refusal">>, <<"refusal">> := Text}) ->
                is_binary(Text);
            (#{<<"type">> := <<"output_text">>, <<"text">> := Text, <<"annotations">> := Notes}) ->
                is_binary(Text) andalso is_list(Notes) andalso lists:all(fun annotation/1, Notes);
            (_) ->
                false
        end,
        Content
    );
completed_item(_) ->
    false.

-doc "Validate known citations while preserving future annotation types.".
-spec annotation(term()) -> boolean().
annotation(#{<<"type">> := Kind} = Note) when is_binary(Kind) ->
    String = fun(Key) -> is_binary(maps:get(Key, Note, null)) end,
    Index = fun(Key) ->
        Value = maps:get(Key, Note, null),
        is_integer(Value) andalso Value >= -2147483648 andalso Value < 2147483648
    end,
    case Kind of
        <<"file_path">> ->
            String(<<"file_id">>) andalso is_integer(maps:get(<<"index">>, Note, null));
        <<"file_citation">> ->
            String(<<"file_id">>) andalso String(<<"filename">>) andalso Index(<<"index">>);
        <<"url_citation">> ->
            String(<<"url">>) andalso String(<<"title">>) andalso Index(<<"start_index">>) andalso
                Index(<<"end_index">>);
        <<"container_file_citation">> ->
            lists:all(String, [<<"container_id">>, <<"file_id">>, <<"filename">>]) andalso
                Index(<<"start_index">>) andalso Index(<<"end_index">>);
        _ ->
            string:trim(Kind) =/= <<>>
    end;
annotation(_) ->
    false.
