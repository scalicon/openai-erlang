%% Copyright (c) 2026 SCALICON INC. <info@scalicon.com>
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai).

-moduledoc """
Public entry point for the unofficial OpenAI SDK for Erlang/OTP.

This module currently provides the public API namespace only; it exports no
functions. Client construction, immutable option overrides and explicit closing
will be introduced with their implementation, tests and documentation.

Starting the OTP application does not open a network connection.
""".

-export([]).
