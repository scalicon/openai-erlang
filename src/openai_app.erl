%% Copyright (c) 2026 SCALICON INC. <info@scalicon.com>
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_app).

-moduledoc """
OTP application callback for the OpenAI SDK.

Starts the root supervisor without opening network connections. Client contexts
and their resources will be created explicitly by the public client API.
Use application:ensure_all_started(openai) to start the application.
""".

-behaviour(application).

-export([start/2, stop/1]).

-doc "Starts the root supervisor. Called by the OTP application controller.".
-spec start(application:start_type(), term()) ->
    {ok, pid()} | {error, term()}.
start(_StartType, _StartArgs) ->
    openai_sup:start_link().

-doc "Completes application shutdown after OTP has stopped its supervision tree.".
-spec stop(term()) -> ok.
stop(_State) ->
    ok.
