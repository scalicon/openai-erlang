%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_ws_lane).

-moduledoc "One routed Responses WebSocket consumer. Named lanes share one physical Connection; no command replay or automatic tools.".

-export([send/2, recv/1, recv/2, get_final_response/1, get_final_response/2, close/1]).

-export([value/4]).

-export_type([lane/0]).

-opaque lane() :: #{
    '$openai_responses_ws_lane' := reference(),
    connection := openai_ws:connection(),
    session := reference(),
    stream := null | binary()
}.

-doc false.
-spec value(openai_ws:connection(), reference(), reference(), null | binary()) -> lane().
value(Connection, Session, Token, Stream) ->
    #{
        '$openai_responses_ws_lane' => Token,
        connection => Connection,
        session => Session,
        stream => Stream
    }.

-doc "Pin the physical socket before serialization, enforce create stream_id agreement and one in-flight turn, then send without replay across recovery.".
-spec send(lane(), map() | openai_response:response()) -> ok | {error, openai:error()}.
send(#{'$openai_responses_ws_lane' := Token, stream := Stream} = Lane, Event) ->
    case call(Lane, epoch) of
        {ok, Epoch} ->
            case command(Event, Stream) of
                {ok, Data, Command} ->
                    case openai_protocol_connection:encode(responses, Data) of
                        {ok, Bytes} ->
                            call(Lane, {lane_send, Token, Command, Epoch, {text, Bytes}});
                        Error ->
                            Error
                    end;
                Error ->
                    Error
            end;
        Error ->
            Error
    end;
send(_, _) ->
    invalid().

command(Event, Stream) ->
    case openai_response:protocol_data(Event) of
        {ok, Data} ->
            Type = maps:get(type, Data, maps:get(<<"type">>, Data, null)),
            Command =
                case Type of
                    <<"response.create">> -> create;
                    <<"content_part_buffer.create">> -> buffer;
                    <<"content_part_buffer.append">> -> buffer;
                    <<"content_part_buffer.delete">> -> buffer;
                    _ -> steer
                end,
            Scoped = Command =/= steer,
            Named = maps:get(stream_id, Data, maps:get(<<"stream_id">>, Data, Stream)),
            case
                (maps:is_key(stream_id, Data) andalso maps:is_key(<<"stream_id">>, Data)) orelse
                    (Scoped andalso Named =/= Stream)
            of
                true ->
                    invalid();
                false ->
                    Wire =
                        case Scoped andalso Stream =/= null of
                            true -> (maps:remove(stream_id, Data))#{<<"stream_id">> => Stream};
                            false -> Data
                        end,
                    {ok, Wire, Command}
            end;
        Error ->
            Error
    end.

-doc "Pull one routed event with no hidden timeout; one active consumer per lane, independent consumers across lanes.".
-spec recv(lane()) -> {ok, openai_protocol_connection:event()} | {error, openai:error()}.
recv(Lane) -> recv(Lane, null).

-doc "Timeout is milliseconds, null unlimited, zero an immediate buffered attempt. Timeout/death removes the waiter without consuming a later event.".
-spec recv(lane(), openai:duration_ms()) ->
    {ok, openai_protocol_connection:event()} | {error, openai:error()}.
recv(#{'$openai_responses_ws_lane' := Token} = Lane, Timeout) ->
    call(Lane, {lane_recv, Token, Timeout});
recv(_, _) ->
    invalid().

-doc "Drain to the current terminal, including failed/incomplete; returns cached final only when no newer received generation is waiting.".
-spec get_final_response(lane()) -> {ok, openai_response:response()} | {error, openai:error()}.
get_final_response(Lane) -> get_final_response(Lane, null).

-doc "Use one total receive budget across all pulls; never restart it for individual events. No sends, retries or polling requests.".
-spec get_final_response(lane(), openai:duration_ms()) ->
    {ok, openai_response:response()} | {error, openai:error()}.
get_final_response(Lane, Timeout) ->
    case openai_timeout:valid_duration(Timeout) of
        true -> final(Lane, openai_timeout:deadline(erlang:monotonic_time(millisecond), Timeout));
        false -> invalid()
    end.

final(#{'$openai_responses_ws_lane' := Token} = Lane, Deadline) ->
    case call(Lane, {lane_final, Token}) of
        pending ->
            Timeout =
                case openai_timeout:remaining(Deadline) of
                    infinity -> null;
                    Remaining -> Remaining
                end,
            case recv(Lane, Timeout) of
                {ok, _} -> final(Lane, Deadline);
                Error -> Error
            end;
        Result ->
            Result
    end;
final(_, _) ->
    invalid().

-doc "Detach only this lane and release queued event bytes. Its stream ID/capacity remains reserved until recovery. Repeated close is harmless.".
-spec close(lane()) -> ok | {error, openai:error()}.
close(#{'$openai_responses_ws_lane' := Token} = Lane) -> call(Lane, {lane_close, Token});
close(_) -> invalid().

call(
    #{'$openai_responses_ws_lane' := Token, connection := Connection, session := Ref}, Request
) when
    is_reference(Token), is_reference(Ref)
->
    openai_ws:protocol_call(Connection, responses, {responses, Ref, Request});
call(_, _) ->
    invalid().

invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid Responses WebSocket lane">>}}.
