%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_player).

-moduledoc "Pull-based application playback driver; no device discovery, native backend or implicit speech request.".

-export([new/2, play/2, play_stream/2, cancel/1, close/1]).

-export_type([player/0]).

-opaque player() :: openai_tool_lifecycle:handle().

-spec new(openai:client(), openai_audio_driver:definition()) ->
    {ok, player()} | {error, openai:error()}.
new(Client, Definition) -> openai_audio_driver:new(Client, audio_player, Definition).

-spec play(player(), openai_audio_pcm:pcm() | binary()) -> ok | {error, openai:error()}.
play(Player, Source) -> openai_audio_driver:run(Player, audio_player, {play, Source}, #{}).

-spec play_stream(player(), fun(() -> term())) -> ok | {error, openai:error()}.
play_stream(Player, Source) -> openai_audio_driver:run(Player, audio_player, {stream, Source}, #{}).

-spec cancel(player()) -> ok | {error, openai:error()}.
cancel(Player) -> openai_audio_driver:cancel(Player, audio_player).

-spec close(player()) -> {ok, #{status := closed | draining}} | {error, openai:error()}.
close(Player) -> openai_audio_driver:close(Player, audio_player).
