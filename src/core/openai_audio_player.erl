%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_player).

-moduledoc "Pull-based application playback driver; no device discovery, native backend or implicit speech request.".

-export([new/2, play/2, play/3, play_stream/2, play_stream/3, cancel/1, close/1]).

-export_type([player/0, options/0]).

-opaque player() :: openai_tool_lifecycle:handle().

-type options() :: #{timeout_ms => openai:duration_ms(), cancelled => fun(() -> boolean())}.

-spec new(openai:client(), openai_audio_driver:definition()) ->
    {ok, player()} | {error, openai:error()}.
new(Client, Definition) -> openai_audio_driver:new(Client, audio_player, Definition).

-spec play(
    player(), openai_audio_pcm:pcm() | binary() | openai_response:response() | openai_body:body()
) ->
    ok | {error, openai_audio_driver:error()}.
play(Player, Source) -> play(Player, Source, #{}).

-spec play(
    player(),
    openai_audio_pcm:pcm() | binary() | openai_response:response() | openai_body:body(),
    options()
) -> ok | {error, openai_audio_driver:error()}.
play(Player, Source, Options) ->
    openai_audio_driver:run(Player, audio_player, {play, Source}, Options).

-spec play_stream(player(), fun(() -> term())) -> ok | {error, openai_audio_driver:error()}.
play_stream(Player, Source) -> play_stream(Player, Source, #{}).

-spec play_stream(player(), fun(() -> term()), options()) ->
    ok | {error, openai_audio_driver:error()}.
play_stream(Player, Source, Options) ->
    openai_audio_driver:run(Player, audio_player, {stream, Source}, Options).

-spec cancel(player()) -> ok | {error, openai:error()}.
cancel(Player) -> openai_audio_driver:cancel(Player, audio_player).

-spec close(player()) -> {ok, #{status := closed | draining}} | {error, openai:error()}.
close(Player) -> openai_audio_driver:close(Player, audio_player).
