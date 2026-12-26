%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_protocol_manager).

-moduledoc false.

-export([new/3, open/2, send/3, send_raw/3, on/4, off/4, once/4, close/2, unsent_frames/2]).

-export_type([manager/0]).

-doc "Deferred WebSocket connection with a bounded queue of unsent frames.".
-opaque manager() :: #{
    '$openai_protocol_manager' := openai_ws_event_schema:namespace(),
    connection := openai_ws:connection()
}.

-doc "Create a namespace-bound handle with deferred network entry.".
-spec new(openai:client(), openai_ws_request:options(), openai_ws_event_schema:namespace()) ->
    {ok, manager()} | {error, openai:error()}.
new(Client, Options, Namespace) ->
    case openai_ws:manager(Client, Options, Namespace) of
        {ok, Connection} ->
            {ok, #{'$openai_protocol_manager' => Namespace, connection => Connection}};
        Error ->
            Error
    end.

-doc "Open the manager’s transport and flush its queued frames in order.".
-spec open(manager(), openai_ws_event_schema:namespace()) ->
    {ok, openai_ws:connection()} | {error, openai:error()}.
open(#{'$openai_protocol_manager' := Namespace, connection := Connection}, Namespace) ->
    case openai_ws:protocol_call(Connection, Namespace, manager_open) of
        {ok, Connection} -> flush(Connection, Namespace);
        Error -> Error
    end;
open(_, _) ->
    invalid().

%% Send pending frames without replaying a previously attempted write.
-spec flush(openai_ws:connection(), openai_ws_event_schema:namespace()) ->
    ok | {error, openai:error()}.
flush(Connection, Namespace) ->
    case openai_ws:protocol_call(Connection, Namespace, manager_next) of
        done ->
            {ok, Connection};
        {ok, Frame} ->
            case openai_protocol_connection:send_raw(Connection, Namespace, Frame) of
                ok ->
                    case openai_ws:protocol_call(Connection, Namespace, manager_sent) of
                        ok -> flush(Connection, Namespace);
                        Error -> Error
                    end;
                {error, Error} ->
                    Remaining =
                        case openai_ws:protocol_call(Connection, Namespace, manager_pending) of
                            {ok, Frames} -> Frames;
                            _ -> []
                        end,
                    %% Attempted frame is unknown, never silently replayed.
                    {error, Error#{unsent_frames => Remaining, unknown_frames => [Frame]}}
            end;
        Error ->
            Error
    end.

-doc "Encode a protocol event before applying queue admission.".
-spec send(manager(), openai_ws_event_schema:namespace(), map() | openai_response:response()) ->
    ok | {error, openai:error()}.
send(Manager, Namespace, Event) ->
    case openai_protocol_connection:encode(Namespace, Event) of
        {ok, Bytes} -> send_raw(Manager, Namespace, {text, Bytes});
        Error -> Error
    end.

-doc "Preserve the supplied frame kind during deferred or immediate transmission.".
-spec send_raw(manager(), openai_ws_event_schema:namespace(), openai_ws:message()) ->
    ok | {error, openai:error()}.
send_raw(#{'$openai_protocol_manager' := Namespace, connection := Connection}, Namespace, Frame) ->
    openai_ws:protocol_call(Connection, Namespace, {manager_enqueue, Frame});
send_raw(_, _, _) ->
    invalid().

-doc "Register a persistent callback for matching events.".
-spec on(manager(), openai_ws_event_schema:namespace(), binary(), fun((term()) -> term())) ->
    ok | {error, openai:error()}.
on(Manager, Namespace, Event, Handler) -> registration(Manager, Namespace, Event, Handler, false).

-doc "Remove the callback before its first invocation.".
-spec once(manager(), openai_ws_event_schema:namespace(), binary(), fun((term()) -> term())) ->
    ok | {error, openai:error()}.
once(Manager, Namespace, Event, Handler) -> registration(Manager, Namespace, Event, Handler, true).

%% Check the namespace and callback before registering it with the driver.
-spec registration(
    manager(), openai_ws_event_schema:namespace(), binary(), fun((term()) -> term()), boolean()
) -> ok | {error, openai:error()}.
registration(
    #{'$openai_protocol_manager' := Namespace, connection := Connection},
    Namespace,
    Event,
    Handler,
    Once
) ->
    openai_ws:protocol_call(Connection, Namespace, {handler_add, Event, Handler, Once});
registration(_, _, _, _, _) ->
    invalid().

-doc "Remove one matching event handler from the active registration set.".
-spec off(manager(), openai_ws_event_schema:namespace(), binary(), fun((term()) -> term())) ->
    ok | {error, openai:error()}.
off(
    #{'$openai_protocol_manager' := Namespace, connection := Connection}, Namespace, Event, Handler
) ->
    openai_protocol_connection:off(Connection, Namespace, Event, Handler);
off(_, _, _, _) ->
    invalid().

-doc "Return only frames for which transmission was never attempted.".
-spec unsent_frames(manager(), openai_ws_event_schema:namespace()) ->
    {ok, [openai_ws:message()]} | {error, openai:error()}.
unsent_frames(#{'$openai_protocol_manager' := Namespace, connection := Connection}, Namespace) ->
    openai_ws:protocol_call(Connection, Namespace, manager_pending);
unsent_frames(_, _) ->
    invalid().

-doc "Stop the manager and wait for its transport cleanup.".
-spec close(manager(), openai_ws_event_schema:namespace()) -> ok | {error, openai:error()}.
close(#{'$openai_protocol_manager' := Namespace, connection := Connection}, Namespace) ->
    openai_protocol_connection:close(Connection, Namespace, #{});
close(_, _) ->
    invalid().

%% Reject invalid handles and namespace mismatches before dispatch.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:192>>}}.
invalid() -> {error, #{kind => invalid_argument, message => <<"Invalid protocol manager">>}}.
