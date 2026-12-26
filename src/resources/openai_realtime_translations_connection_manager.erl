%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_translations_connection_manager).

-moduledoc "Deferred realtime translations WSS entry, bounded pre-open sends and event registrations over the existing owner-bound transport actor. No implicit HTTP or device work.".

-export([new/2, open/1, send/2, send_raw/2, on/3, off/3, once/3, unsent_frames/1, close/1]).

-export_type([manager/0]).

-doc "Deferred WebSocket connection with a bounded queue of unsent frames.".
-opaque manager() :: openai_protocol_manager:manager().

-doc "Validate and snapshot Client/options; opening/authentication is deferred until open/1. The creator owns reads and entry.".
-spec new(openai:client(), openai_ws_request:options()) ->
    {ok, manager()} | {error, openai:error()}.
new(Client, Options) -> openai_protocol_manager:new(Client, Options, translations).

-doc "Open verified WSS and flush known never-attempted frames FIFO. Attempted failures are unknown, never replayed; close remains explicit.".
-spec open(manager()) ->
    {ok, openai_realtime_translations_connection:connection()} | {error, openai:error()}.
open(Manager) -> openai_protocol_manager:open(Manager, translations).

-doc "Serialize and admit an event to the pre-open queue, or send on the established Connection. Local acknowledgement is not server acceptance.".
-spec send(manager(), map() | openai_response:response()) -> ok | {error, openai:error()}.
send(Manager, Event) -> openai_protocol_manager:send(Manager, translations, Event).

-doc "Preserve a complete text/binary frame and enforce the configured byte budget; never replay an attempted frame.".
-spec send_raw(manager(), openai_ws:message()) -> ok | {error, openai:error()}.
send_raw(Manager, Frame) -> openai_protocol_manager:send_raw(Manager, translations, Frame).

-doc "Append a callback before or after entry; explicit function form returns ok, without Python decorators.".
-spec on(manager(), binary(), fun((term()) -> term())) -> ok | {error, openai:error()}.
on(Manager, Event, Handler) -> openai_protocol_manager:on(Manager, translations, Event, Handler).

-doc "Remove the first matching registration.".
-spec off(manager(), binary(), fun((term()) -> term())) -> ok | {error, openai:error()}.
off(Manager, Event, Handler) -> openai_protocol_manager:off(Manager, translations, Event, Handler).

-doc "Register one callback removed before its first dispatch, including reentrant calls.".
-spec once(manager(), binary(), fun((term()) -> term())) -> ok | {error, openai:error()}.
once(Manager, Event, Handler) ->
    openai_protocol_manager:once(Manager, translations, Event, Handler).

-doc "Return immutable known never-attempted frames, preserving frame kind; no I/O or queue mutation.".
-spec unsent_frames(manager()) -> {ok, [openai_ws:message()]} | {error, openai:error()}.
unsent_frames(Manager) -> openai_protocol_manager:unsent_frames(Manager, translations).

-doc "Close the owned connection/opening actor and confirm cleanup. Repeated close is harmless; borrowed Client remains open.".
-spec close(manager()) -> ok | {error, openai:error()}.
close(Manager) -> openai_protocol_manager:close(Manager, translations).
