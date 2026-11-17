%% Copyright (c) 2026 SCALICON INC. <info@scalicon.com>
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_sup).

-moduledoc """
Root supervisor for the OpenAI SDK.

The initial supervision tree is empty. Client-context supervision will be added
when client lifecycle is implemented. Network I/O and response processing do not
belong in this supervisor.

Independent children use one_for_one supervision. Restarting a supervisor child
must not silently replay an API request or resume a lost stateful session.
""".

-behaviour(supervisor).

-export([start_link/0, init/1]).

-doc "Starts and locally registers the root supervisor, linked to its caller.".
-spec start_link() ->
    {ok, pid()} | {error, {already_started, pid()}} | {error, term()}.
start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

-doc "Initializes the empty supervision tree without opening connections.".
-spec init([]) -> {ok, {supervisor:sup_flags(), [supervisor:child_spec()]}}.
init([]) ->
    Flags = #{
        strategy => one_for_one,
        intensity => 3,
        period => 5
    },
    {ok, {Flags, []}}.
