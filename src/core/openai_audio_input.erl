%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_input).

-moduledoc "Explicit application capture driver and pure WAV mapping; no native microphone integration.".

-export([new/2, record/2, to_wav/1, cancel/1, close/1]).

-export_type([input/0]).

-doc "Client-bound recording handle for a borrowed audio driver.".
-opaque input() :: openai_tool_lifecycle:handle().

-doc """
Create a recording handle from the supplied callbacks and PCM format. The caller retains
ownership of the driver.
""".
-spec new(openai:client(), openai_audio_driver:definition()) ->
    {ok, input()} | {error, openai:error()}.
new(Client, Definition) -> openai_audio_driver:new(Client, audio_input, Definition).

-doc """
Record through the registered driver and return PCM or a WAV file tuple according to the
requested format.
""".
-spec record(input(), openai_audio_driver:options()) ->
    {ok, openai_audio_pcm:pcm() | {binary(), binary(), binary()}}
    | {error, openai_audio_driver:error()}.
record(Input, Options) -> openai_audio_driver:run(Input, audio_input, record, Options).

-doc "Equivalent to `openai_audio_pcm:wav(PCM)`.".
-spec to_wav(openai_audio_pcm:pcm()) ->
    {ok, {binary(), binary(), binary()}} | {error, openai:error()}.
to_wav(PCM) -> openai_audio_pcm:wav(PCM).

-doc "Request cancellation of the active recording operation without closing the handle.".
-spec cancel(input()) -> ok | {error, openai:error()}.
cancel(Input) -> openai_audio_driver:cancel(Input, audio_input).

-doc """
Reject new work and report draining while an operation is active. The client remains
caller-owned.
""".
-spec close(input()) -> {ok, #{status := closed | draining}} | {error, openai:error()}.
close(Input) -> openai_audio_driver:close(Input, audio_input).
