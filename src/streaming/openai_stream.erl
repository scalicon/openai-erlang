%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_stream).

-moduledoc "Pull cursor owned by its creating process. No queue of parsed events or new transport process.".

-export([
    cursor/3,
    as_responses/1,
    as_chat/1,
    as_media/2,
    next/1,
    raw_next/1,
    send_next/1,
    close/1,
    fold/3,
    consume/2,
    metadata/1,
    state/1, state/2,
    fail/2
]).

-export_type([stream/0, result/0]).

-define(CLEANUP_MS, 2000).

-opaque stream() :: #{
    '$openai_stream' := true,
    pid := pid(),
    ref := reference(),
    kind :=
        raw
        | responses
        | chat
        | {media, completion | transcription_event | image_gen_event | image_edit_event},
    metadata := openai_response:metadata()
}.
-type result() ::
    {ok, openai_request:json_value() | openai_response:response()} | eos | {error, openai:error()}.

-doc false.
-spec cursor(pid(), reference(), openai_response:metadata()) -> stream().
cursor(Pid, Ref, Metadata) ->
    #{'$openai_stream' => true, pid => Pid, ref => Ref, metadata => Metadata, kind => raw}.

-doc false.
-spec as_responses(stream()) -> stream().
as_responses(Stream) ->
    Stream#{kind := responses}.

-doc false.
-spec as_chat(stream()) -> stream().
as_chat(Stream) ->
    Stream#{kind := chat}.

-doc false.
-spec as_media(stream(), completion | transcription_event | image_gen_event | image_edit_event) ->
    stream().
as_media(Stream, Mode) ->
    Stream#{kind := {media, Mode}}.

-doc "Read one JSON-native event. Only the creating process may consume the cursor.".
-spec next(stream()) -> result().
next(#{'$openai_stream' := true, kind := responses} = Stream) ->
    openai_responses_stream:next(Stream);
next(#{'$openai_stream' := true, kind := chat} = Stream) ->
    openai_chat_completions_stream:next(Stream);
next(#{kind := {media, Mode}} = Stream) ->
    case raw_next(Stream) of
        {ok, Data} when is_map(Data) ->
            openai_response:from_media_stream(Data, Mode, metadata(Stream));
        {ok, Value} ->
            {ok, Value};
        Other ->
            Other
    end;
next(Stream) ->
    raw_next(Stream).

-doc false.
-spec raw_next(stream()) -> result().
raw_next(Stream) ->
    call(Stream, next).

-doc false.
-spec send_next(stream()) -> gen_server:request_id().
send_next(#{'$openai_stream' := true, pid := Pid, ref := Ref}) ->
    gen_server:send_request(Pid, {sse, Ref, next}).

-doc "Close owned I/O and confirm bounded cleanup; may be called from another process.".
-spec close(stream()) -> ok | {error, openai:error()}.
close(#{'$openai_stream' := true, pid := Pid, ref := Ref}) when is_pid(Pid), node(Pid) =:= node() ->
    case is_process_alive(Pid) of
        false ->
            ok;
        true ->
            Monitor = monitor(process, Pid),
            Deadline = erlang:monotonic_time(millisecond) + ?CLEANUP_MS,
            try gen_server:call(Pid, {sse, Ref, close}, ?CLEANUP_MS) of
                ok ->
                    Remaining = erlang:max(0, Deadline - erlang:monotonic_time(millisecond)),
                    receive
                        {'DOWN', Monitor, process, Pid, normal} -> ok;
                        {'DOWN', Monitor, process, Pid, _} -> failure(cleanup_timeout)
                    after Remaining -> failure(cleanup_timeout)
                    end;
                Error ->
                    Error
            catch
                exit:_ -> failure(cleanup_timeout)
            after
                demonitor(Monitor, [flush])
            end
    end;
close(_) ->
    failure(invalid_argument).

-doc "Consume using Fun(Event, Acc); close in after, including callback exceptions.".
-spec fold(
    stream(),
    fun((openai_request:json_value() | openai_response:response(), term()) -> term()),
    term()
) ->
    {ok, term()} | {error, openai:error()}.
fold(Stream, Fun, Acc) when is_function(Fun, 2) ->
    try fold_loop(Stream, Fun, Acc) of
        Result ->
            case close(Stream) of
                ok -> Result;
                Error -> Error
            end
    catch
        Class:Reason:Stack ->
            _ = close(Stream),
            erlang:raise(Class, Reason, Stack)
    end;
fold(_, _, _) ->
    failure(invalid_argument).

fold_loop(Stream, Fun, Acc) ->
    case next(Stream) of
        {ok, Event} ->
            case Fun(Event, Acc) of
                {halt, Value} -> {ok, Value};
                Value -> fold_loop(Stream, Fun, Value)
            end;
        eos ->
            {ok, Acc};
        Error ->
            Error
    end.

-doc "Optional consume adapter; always closes, no second HTTP request.".
-spec consume(stream(), fun((openai_request:json_value() | openai_response:response()) -> term())) ->
    ok | {error, openai:error()}.
consume(Stream, Fun) when is_function(Fun, 1) ->
    case
        fold(
            Stream,
            fun(E, _) ->
                case Fun(E) of
                    stop -> {halt, ok};
                    _ -> ok
                end
            end,
            ok
        )
    of
        {ok, ok} -> ok;
        Error -> Error
    end;
consume(_, _) ->
    failure(invalid_argument).

-spec metadata(stream()) -> openai_response:metadata() | {error, openai:error()}.
metadata(Stream) ->
    call(Stream, metadata).

-doc false.
-spec state(stream()) -> {ok, map()} | {error, openai:error()}.
state(Stream) ->
    call(Stream, state).

-doc false.
-spec state(stream(), map()) -> ok | {error, openai:error()}.
state(Stream, State) ->
    call(Stream, {state, State}).

-doc false.
-spec fail(stream(), {error, openai:error()}) -> ok | {error, openai:error()}.
fail(Stream, Error) ->
    call(Stream, {fail, Error}).

call(#{'$openai_stream' := true, pid := Pid, ref := Ref}, Action) ->
    try
        gen_server:call(Pid, {sse, Ref, Action}, infinity)
    catch
        exit:_ -> failure(closed)
    end;
call(_, _) ->
    failure(invalid_argument).

failure(Kind) ->
    {error, #{kind => Kind, message => <<"Stream operation failed">>}}.
