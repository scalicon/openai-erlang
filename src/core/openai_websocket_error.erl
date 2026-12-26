%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_websocket_error).

-moduledoc "Explicit recovery accessors for safe WebSocket errors. Payloads are application data; do not include them in diagnostics or ordinary logs.".

-export([unsent_frames/1, unsent_messages/1]).

-export([with_recovery/3]).

-doc "Return immutable known never-attempted frames in FIFO order, preserving text/binary kind; unknown attempted frames are a separate error key, never replay instructions.".
-spec unsent_frames(openai:error()) -> {ok, [openai_ws:message()]} | {error, openai:error()}.
unsent_frames(Error) when is_map(Error) ->
    Frames = maps:get(unsent_frames, Error, []),
    case is_list(Frames) andalso lists:all(fun valid_frame/1, Frames) of
        true -> {ok, Frames};
        false -> invalid()
    end;
unsent_frames(_) ->
    invalid().

-doc "Compatibility text projection: retain text and valid UTF-8 binary frames; opaque non-UTF-8 binary stays available only through unsent_frames/1.".
-spec unsent_messages(openai:error()) -> {ok, [binary()]} | {error, openai:error()}.
unsent_messages(Error) ->
    case unsent_frames(Error) of
        {ok, Frames} ->
            {ok, [Bytes || {_, Bytes} <- Frames, unicode:characters_to_binary(Bytes) =:= Bytes]};
        Failure ->
            Failure
    end.

%% Attach the recovery classification to a WebSocket failure.
-doc false.
-spec with_recovery({error, openai:error()}, [openai_ws:message()], [openai_ws:message()]) ->
    {error, openai:error()}.
with_recovery({error, Error}, [], []) ->
    {error, Error};
with_recovery({error, Error}, Unsent, Unknown) ->
    {error, Error#{unsent_frames => Unsent, unknown_frames => Unknown}}.

%% Recognize supported outgoing frame shapes.
-spec valid_frame(openai_ws:message()) -> boolean().
valid_frame({Kind, Bytes}) -> (Kind =:= text orelse Kind =:= binary) andalso is_binary(Bytes);
valid_frame(_) -> false.
%% Return an argument error without including the rejected frame.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:248>>}}.
invalid() -> {error, #{kind => invalid_argument, message => <<"Invalid WebSocket recovery data">>}}.
