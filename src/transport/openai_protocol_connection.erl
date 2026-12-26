%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_protocol_connection).

-moduledoc false.

-export([
    send/3,
    send_raw/3,
    recv/3,
    recv_bytes/3,
    parse/2,
    close/3,
    on/4,
    off/4,
    once/4,
    dispatch_events/2
]).

-export([encode/2]).

-export_type([event/0]).

-doc "Incoming protocol value, including the fallback for unrecognized event shapes.".
-type event() :: openai_response:response() | openai_partial_json:value() | [event()].

-doc "Decode one event within the selected protocol namespace.".
-spec parse(openai_ws_event_schema:namespace(), binary()) ->
    {ok, event()} | {error, openai:error()}.
parse(Namespace, Bytes) when is_binary(Bytes) ->
    case lists:member(Namespace, openai_ws_event_schema:namespaces()) of
        false ->
            failure(invalid_argument);
        true ->
            try json:decode(openai_text:json_bytes(Bytes)) of
                Data when is_map(Data) ->
                    openai_response:from_protocol(Data, {websocket_event, Namespace}, Bytes);
                Values when is_list(Values) -> {ok, [fallback(Namespace, Item) || Item <- Values]};
                Native ->
                    {ok, Native}
            catch
                error:_ -> failure(invalid_response)
            end
    end;
parse(_, _) ->
    failure(invalid_argument).

%% Construct a typed event when possible and retain JSON-native fallback values.
-spec fallback(openai_ws_event_schema:namespace(), openai_request:json_value()) -> event().
fallback(Namespace, Map) when is_map(Map) ->
    {ok, Event} = openai_response:from_protocol(
        Map, {websocket_fallback, Namespace}, iolist_to_binary(json:encode(Map))
    ),
    Event;
fallback(_, Native) ->
    Native.

-doc "Serialize an outbound event before sending the frame.".
-spec send(
    openai_ws:connection(), openai_ws_event_schema:namespace(), map() | openai_response:response()
) -> ok | {error, openai:error()}.
send(Connection, Namespace, Event) ->
    case encode(Namespace, Event) of
        {ok, Bytes} -> send_raw(Connection, Namespace, {text, Bytes});
        Error -> Error
    end.

-doc "Use the protocol descriptor to construct wire JSON.".
-spec encode(openai_ws_event_schema:namespace(), map() | openai_response:response()) ->
    {ok, binary()} | {error, openai:error()}.
encode(Namespace, Event) ->
    case openai_response:protocol_data(Event) of
        {ok, Map} ->
            Type = maps:get(type, Map, maps:get(<<"type">>, Map, <<>>)),
            Shape =
                case openai_ws_event_schema:client(Namespace, Type) of
                    raw -> <<"openai.protocol.Event">>;
                    Known -> Known
                end,
            case openai_request:typed_json(Map, Shape) of
                {ok, JSON} -> {ok, iolist_to_binary(json:encode(JSON))};
                Error -> Error
            end;
        Error ->
            Error
    end.

-doc "Equivalent to `openai_ws:protocol_call(Connection, Namespace, {send, Message})`.".
-spec send_raw(openai_ws:connection(), openai_ws_event_schema:namespace(), openai_ws:message()) ->
    ok | {error, openai:error()}.
send_raw(Connection, Namespace, Message) ->
    openai_ws:protocol_call(Connection, Namespace, {send, Message}).

-doc "Equivalent to `openai_ws:protocol_call(Connection, Namespace, {recv, Timeout})`.".
-spec recv_bytes(openai_ws:connection(), openai_ws_event_schema:namespace(), openai:duration_ms()) ->
    {ok, binary()} | {error, openai:error()}.
recv_bytes(Connection, Namespace, Timeout) ->
    openai_ws:protocol_call(Connection, Namespace, {recv, Timeout}).

-doc "Read and parse a complete event within the caller’s timeout.".
-spec recv(openai_ws:connection(), openai_ws_event_schema:namespace(), openai:duration_ms()) ->
    {ok, event()} | {error, openai:error()}.
recv(Connection, Namespace, Timeout) ->
    case recv_bytes(Connection, Namespace, Timeout) of
        {ok, Bytes} -> parse(Namespace, Bytes);
        Error -> Error
    end.

-doc "Equivalent to `openai_ws:close(Connection, Namespace, Options)`.".
-spec close(openai_ws:connection(), openai_ws_event_schema:namespace(), map()) ->
    ok | {error, openai:error()}.
close(Connection, Namespace, Options) -> openai_ws:close(Connection, Namespace, Options).

-doc """
Equivalent to `openai_ws:protocol_call(Connection, Namespace, {handler_add, Type, Handler,
false})`.
""".
-spec on(openai_ws:connection(), openai_ws_event_schema:namespace(), binary(), fun(
    (event()) -> term()
)) -> ok | {error, openai:error()}.
on(Connection, Namespace, Type, Handler) ->
    openai_ws:protocol_call(Connection, Namespace, {handler_add, Type, Handler, false}).

-doc """
Equivalent to `openai_ws:protocol_call(Connection, Namespace, {handler_add, Type, Handler,
true})`.
""".
-spec once(openai_ws:connection(), openai_ws_event_schema:namespace(), binary(), fun(
    (event()) -> term()
)) -> ok | {error, openai:error()}.
once(Connection, Namespace, Type, Handler) ->
    openai_ws:protocol_call(Connection, Namespace, {handler_add, Type, Handler, true}).

-doc """
Equivalent to `openai_ws:protocol_call(Connection, Namespace, {handler_remove, Type,
Handler})`.
""".
-spec off(openai_ws:connection(), openai_ws_event_schema:namespace(), binary(), fun(
    (event()) -> term()
)) -> ok | {error, openai:error()}.
off(Connection, Namespace, Type, Handler) ->
    openai_ws:protocol_call(Connection, Namespace, {handler_remove, Type, Handler}).

-doc "Consume and dispatch events until closure or failure.".
-spec dispatch_events(openai_ws:connection(), openai_ws_event_schema:namespace()) ->
    ok | {error, openai:error()}.
dispatch_events(Connection, Namespace) ->
    case recv(Connection, Namespace, null) of
        {ok, Event} ->
            case openai_response:protocol_data(Event) of
                {ok, #{<<"type">> := Type}} when is_binary(Type) ->
                    dispatch(Connection, Namespace, Type, Event);
                _ ->
                    failure(invalid_response)
            end;
        {error, #{kind := closed}} ->
            ok;
        Error ->
            Error
    end.

%% Obtain the matching callback snapshot before invoking user code.
-spec dispatch(openai_ws:connection(), openai_ws_event_schema:namespace(), binary(), event()) ->
    ok | {error, openai:error()}.
dispatch(Connection, Namespace, Type, Event) ->
    case openai_ws:protocol_call(Connection, Namespace, {handler_snapshot, Type}) of
        {ok, []} when Type =:= <<"error">> -> failure(api_error);
        {ok, Handlers} ->
            case callbacks(Handlers, Event) of
                ok -> dispatch_events(Connection, Namespace);
                Error -> Error
            end;
        Error ->
            Error
    end.

%% Run handlers in order and stop on the first callback failure.
-spec callbacks([fun((event()) -> term())], event()) -> ok | {error, openai:error()}.
callbacks([], _) ->
    ok;
callbacks([Handler | Rest], Event) ->
    try Handler(Event) of
        _ -> callbacks(Rest, Event)
    catch
        _:_ -> failure(callback_failed)
    end.

%% Return a safe protocol error without exposing callback data.
-spec failure(api_error | callback_failed | invalid_argument | invalid_response) ->
    {error, #{
        kind := api_error | callback_failed | invalid_argument | invalid_response,
        message := <<_:256>>
    }}.
failure(Kind) -> {error, #{kind => Kind, message => <<"WebSocket event operation failed">>}}.
