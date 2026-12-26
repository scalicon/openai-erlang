%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_player).

-moduledoc "Pull-based application playback driver; no device discovery, native backend or implicit speech request.".

-export([new/2, play/2, play/3, play_stream/2, play_stream/3, cancel/1, close/1]).

-export_type([player/0, options/0]).

-doc "Client-bound playback handle. The application retains ownership of the audio driver.".
-opaque player() :: openai_tool_lifecycle:handle().

-doc "Playback controls passed to the application driver.".
-type options() :: #{timeout_ms => openai:duration_ms(), cancelled => fun(() -> boolean())}.

-doc """
Create a playback handle from the supplied callbacks and PCM format. The caller retains
ownership of the driver.
""".
-spec new(openai:client(), openai_audio_driver:definition()) ->
    {ok, player()} | {error, openai:error()}.
new(Client, Definition) -> openai_audio_driver:new(Client, audio_player, Definition).

-doc "Equivalent to `play(Player, Source, #{})`.".
-spec play(
    player(), openai_audio_pcm:pcm() | binary() | openai_response:response() | openai_body:body()
) ->
    ok | {error, openai_audio_driver:error()}.
play(Player, Source) -> play(Player, Source, #{}).

-doc """
Play a PCM map or read mono 24 kHz signed 16-bit PCM from bytes, Response or Body. For a
borrowed Body, call from its owner and close it separately after use.
""".
-spec play(
    player(),
    openai_audio_pcm:pcm() | binary() | openai_response:response() | openai_body:body(),
    options()
) -> ok | {error, openai_audio_driver:error()}.
play(Player, Source, Options) ->
    openai_audio_driver:run(Player, audio_player, {play, Source}, Options).

-doc "Equivalent to `play_stream(Player, Source, #{})`.".
-spec play_stream(player(), fun(() -> term())) -> ok | {error, openai_audio_driver:error()}.
play_stream(Player, Source) -> play_stream(Player, Source, #{}).

-doc """
Pull eof or {ok, PCM, Next} one chunk at a time. Each chunk may contain up to 51,200 frames.
Complete blocks must be acknowledged before the next pull.
""".
-spec play_stream(player(), fun(() -> term()), options()) ->
    ok | {error, openai_audio_driver:error()}.
play_stream(Player, Source, Options) ->
    openai_audio_driver:run(Player, audio_player, {stream, Source}, Options).

-doc "Request cancellation of the active playback operation without closing the handle.".
-spec cancel(player()) -> ok | {error, openai:error()}.
cancel(Player) -> openai_audio_driver:cancel(Player, audio_player).

-doc """
Reject new work and report draining while an operation is active. The client remains
caller-owned.
""".
-spec close(player()) -> {ok, #{status := closed | draining}} | {error, openai:error()}.
close(Player) -> openai_audio_driver:close(Player, audio_player).
