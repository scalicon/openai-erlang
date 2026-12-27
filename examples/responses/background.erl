%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(background).

-moduledoc """
Resume a raw background stream once and delete the stored response.

Requires OPENAI_API_KEY. Stop at sequence 10 unless completion comes first. Resume with starting_after. An HTTP 200 can still contain an SSE error.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/responses/background.erl").
3> background:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/background.erl").
background:run().
```

Example output:

````text
Resuming the background response.
% ...
Subtract 31 from both sides:
\\[
8x = 2 - 31 = -29.
\\]
Divide by 8:
\\[
\\boxed{x = -\\frac{29}{8}}.
\\]
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-type outcome() :: {resume, integer()} | {complete, map()} | {error, atom()}.

-doc "Interrupt the first stream once, unless the answer arrives first.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        Params = #{
            model => ?MODEL, input => <<"solve 8x + 31 = 2">>, background => true, stream => true
        },
        {ok, Stream} = openai_responses:create(Client, Params),
        % Close the first stream before retrieving the same response.
        handle_initial(Client, Stream)
    after
        ok = openai:close(Client)
    end.

-doc "Keep the first ID for cleanup even if the resume or output check fails.".
-spec handle_initial(openai:client(), openai_stream:stream()) -> ok.
handle_initial(Client, Stream) ->
    {ResponseId, Outcome} = consume(Stream, undefined, -1),
    try
        finish(Client, ResponseId, Outcome)
    after
        delete_owned(Client, ResponseId)
    end.

-doc "Delete only the ID obtained from the initial create stream.".
-spec delete_owned(openai:client(), binary() | undefined) -> ok.
delete_owned(_, undefined) ->
    ok;
delete_owned(Client, ResponseId) ->
    {ok, _} = openai_responses:delete(Client, ResponseId),
    ok.

-doc "Read one stream and retain its last verified cursor on early EOF.".
-spec consume(openai_stream:stream(), binary() | undefined, integer()) ->
    {binary() | undefined, outcome()}.
consume(Stream, ResponseId, SequenceNumber) ->
    try
        read(Stream, ResponseId, SequenceNumber, SequenceNumber =:= -1)
    after
        ok = openai_stream:close(Stream)
    end.

-doc "Stop on terminal events before considering the simulated disconnect.".
-spec read(openai_stream:stream(), binary() | undefined, integer(), boolean()) ->
    {binary() | undefined, outcome()}.
read(Stream, ResponseId, Previous, Initial) ->
    case openai_stream:next(Stream) of
        eos ->
            on_eof(ResponseId, Previous, Initial);
        {error, #{kind := Kind}} ->
            {ResponseId, {error, Kind}};
        {ok, Event} ->
            case step(Event, ResponseId, Previous, Initial) of
                {NextId, {continue, SequenceNumber}} ->
                    read(Stream, NextId, SequenceNumber, Initial);
                Result ->
                    Result
            end
    end.

-doc "A clean EOF can only resume once and only with an owned ID and cursor.".
-spec on_eof(binary() | undefined, integer(), boolean()) -> {binary() | undefined, outcome()}.
on_eof(Id, Previous, true) when Id =/= undefined, Previous >= 0 -> {Id, {resume, Previous}};
on_eof(Id, _, _) -> {Id, {error, premature_eof}}.

-doc "Check the lifecycle ID even when the same event carries a broken cursor.".
-spec step(map(), binary() | undefined, integer(), boolean()) ->
    {binary() | undefined, outcome() | {continue, integer()}}.
step(#{<<"type">> := Type} = Event, ResponseId, Previous, Initial) ->
    case identity(Type, maps:get(<<"response">>, Event, undefined), ResponseId) of
        invalid ->
            {ResponseId, {error, invalid_response_id}};
        CurrentId when Type =:= <<"error">> -> {CurrentId, {error, api_error}};
        CurrentId when Type =:= <<"response.failed">> -> {CurrentId, {error, failed}};
        CurrentId when Type =:= <<"response.incomplete">> -> {CurrentId, {error, incomplete}};
        CurrentId ->
            case maps:get(<<"sequence_number">>, Event, undefined) of
                Cursor when not is_integer(Cursor); Cursor =< Previous ->
                    {CurrentId, {error, invalid_cursor}};
                _ when Type =:= <<"response.completed">> ->
                    {CurrentId, {complete, object(maps:get(<<"response">>, Event))}};
                10 when Initial, CurrentId =/= undefined -> {CurrentId, {resume, 10}};
                10 when Initial -> {undefined, {error, missing_response_id}};
                Cursor ->
                    {CurrentId, {continue, Cursor}}
            end
    end;
step(_, ResponseId, _, _) ->
    {ResponseId, {error, invalid_event}}.

-doc "Accept a nonempty ID from creation and require the same ID thereafter.".
-spec identity(binary(), term(), binary() | undefined) -> binary() | undefined | invalid.
identity(Type, Response, Known) when
    Type =:= <<"response.created">>;
    Type =:= <<"response.queued">>;
    Type =:= <<"response.in_progress">>;
    Type =:= <<"response.completed">>;
    Type =:= <<"response.failed">>;
    Type =:= <<"response.incomplete">>
->
    case object(Response) of
        #{<<"id">> := Id} when is_binary(Id), (Known =:= undefined orelse Known =:= Id) ->
            case string:trim(Id) of
                <<>> -> invalid;
                _ -> Id
            end;
        _ ->
            invalid
    end;
identity(_, _, Known) ->
    Known.

-doc "Read the response object carried by a lifecycle event.".
-spec object(term()) -> map().
object(Response) when is_map(Response) -> Response;
object(_) -> #{}.

-doc "Resume at most once. A second EOF without completion is an error.".
-spec finish(openai:client(), binary() | undefined, outcome()) -> ok.
finish(Client, ResponseId, {resume, SequenceNumber}) ->
    io:format("Resuming the background response.~n"),
    {ok, Stream} = openai_responses:retrieve(Client, ResponseId, #{
        stream => true, starting_after => SequenceNumber
    }),
    {ResponseId, Result} = consume(Stream, ResponseId, SequenceNumber),
    finish(Client, ResponseId, Result);
finish(_, _, {error, Reason}) ->
    error(Reason);
finish(_, _, {complete, Response}) ->
    print_answer(Response).

-doc "Require a successful response with useful text and no refusal.".
-spec print_answer(map()) -> ok.
print_answer(Response) ->
    true = lists:member(maps:get(<<"status">>, Response, null), [null, <<"completed">>]),
    null = maps:get(<<"error">>, Response, null),
    null = maps:get(<<"incomplete_details">>, Response, null),
    Parts = [
        Part
     || #{<<"type">> := <<"message">>, <<"content">> := Content} <- maps:get(
            <<"output">>, Response
        ),
        Part <- Content
    ],
    [] = [refused || #{<<"type">> := <<"refusal">>} <- Parts],
    Answer = iolist_to_binary([
        Text
     || #{<<"type">> := <<"output_text">>, <<"text">> := Text} <- Parts
    ]),
    true = is_binary(Answer) andalso byte_size(string:trim(Answer)) > 0,
    io:format("~ts~n", [Answer]).
