%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_translation).

-moduledoc "A finishing-state wrapper around one owned translation Connection. No automatic replay, audio devices or provider substitution.".

-export([new/1, send/2, recv/1, recv/2, close/1]).

-export_type([connection/0]).

-doc "WebSocket connection handle. Close it to release the transport.".
-opaque connection() :: #{'$openai_translation_connection' := openai_ws:connection()}.

-doc "Attach exactly once to an open translation Connection; retains its reader owner and owns its explicit close.".
-spec new(openai_realtime_translations_connection:connection()) ->
    {ok, connection()} | {error, openai:error()}.
new(Connection) ->
    case openai_ws:protocol_call(Connection, translations, translation_attach) of
        ok -> {ok, #{'$openai_translation_connection' => Connection}};
        Error -> Error
    end.

-doc "Send input while open. The first session.close enters finishing, duplicate finish is harmless, subsequent input fails. Failed/uncertain writes close without replay.".
-spec send(connection(), map() | openai_response:response()) -> ok | {error, openai:error()}.
send(#{'$openai_translation_connection' := Connection}, Event) ->
    case openai_protocol_connection:encode(translations, Event) of
        {ok, Bytes} ->
            Type = maps:get(<<"type">>, json:decode(Bytes), null),
            case
                openai_ws:protocol_call(
                    Connection,
                    translations,
                    {translation_send, {text, Bytes}, Type =:= <<"session.close">>}
                )
            of
                ok ->
                    ok;
                {error, #{kind := closed}} = Error ->
                    Error;
                {error, Error} ->
                    case openai_realtime_translations_connection:close(Connection) of
                        ok -> {error, Error};
                        {error, Cleanup} -> {error, Error#{cleanup_error => Cleanup}}
                    end
            end;
        Error ->
            Error
    end;
send(_, _) ->
    failure(invalid_argument).

-doc """
Receive a typed server event, retaining trailing output while finishing; no hidden deadline.
Equivalent to `recv(Connection, null)`.
""".
-spec recv(connection()) -> {ok, openai_protocol_connection:event()} | {error, openai:error()}.
recv(Connection) -> recv(Connection, null).

-doc "Use milliseconds, null unlimited or zero immediate. A valid session.closed event is returned only after confirmed network cleanup; malformed terminals do not finish the session.".
-spec recv(connection(), openai:duration_ms()) ->
    {ok, openai_protocol_connection:event()} | {error, openai:error()}.
recv(#{'$openai_translation_connection' := Connection} = Wrapper, Timeout) ->
    case openai_realtime_translations_connection:recv(Connection, Timeout) of
        {ok, Event} ->
            case openai_response:protocol_data(Event) of
                {ok, #{<<"type">> := <<"session.closed">>, <<"event_id">> := ID}} when
                    is_binary(ID)
                ->
                    case close(Wrapper) of
                        ok -> {ok, Event};
                        Error -> Error
                    end;
                {ok, #{<<"type">> := <<"session.closed">>}} ->
                    failure(invalid_response);
                _ ->
                    {ok, Event}
            end;
        Error ->
            Error
    end;
recv(_, _) ->
    failure(invalid_argument).

-doc "Close independently of a blocked sender and confirm cleanup. Idempotent; leaves the borrowed Client open.".
-spec close(connection()) -> ok | {error, openai:error()}.
close(#{'$openai_translation_connection' := Connection}) ->
    openai_realtime_translations_connection:close(Connection);
close(_) ->
    failure(invalid_argument).

%% Reject invalid translation connection settings.
-spec failure(invalid_argument | invalid_response) ->
    {error, #{kind := invalid_argument | invalid_response, message := <<_:224>>}}.
failure(Kind) -> {error, #{kind => Kind, message => <<"Translation operation failed">>}}.
