%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai).

-moduledoc """
Public entry point for the unofficial OpenAI SDK for Erlang/OTP.

Creates independent client contexts, derives immutable option overrides and
explicitly closes shared contexts. The openai application must be started first.
Client creation and application startup do not open network connections.
Client options include api_key, base_url, data_residency, organization, project,
default_headers, default_query, follow_redirects, max_redirects, tls, trust_env, proxy,
timeout, max_retries and the separate optional total_timeout_ms;
with_options also accepts set_default_headers and set_default_query. Internal HTTPS
transport is implemented; public resource methods are not available yet.
See docs/CONTRACTS.md.
""".

-export([new/1, with_options/2, close/1]).

-export_type([client/0, options/0, error/0, request_timeout/0, duration_ms/0]).

-type client() :: openai_client:client().
-type options() :: openai_client:options().
-type error() :: openai_client:error().
-type request_timeout() :: openai_timeout:request_timeout().
-type duration_ms() :: openai_timeout:duration().

-doc "Creates a local client context without network I/O. Requires a running openai application.".
-spec new(options()) -> {ok, client()} | {error, error()}.
new(Options) ->
    openai_client:new(Options).

-doc "Derives immutable overrides sharing the original client context and close lifecycle.".
-spec with_options(client(), options()) -> {ok, client()} | {error, error()}.
with_options(Client, Options) ->
    openai_client:with_options(Client, Options).

-doc "Closes the shared context. ok confirms coordinator termination; repeated close is safe.".
-spec close(client()) -> ok | {error, error()}.
close(Client) ->
    openai_client:close(Client).
