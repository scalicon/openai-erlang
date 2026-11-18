%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_sup).

-moduledoc """
Root supervisor for the OpenAI SDK.

Client coordinators are dynamic temporary children under one_for_one supervision.
A failed context is not restarted with lost state. Application shutdown stops
all contexts. Network I/O and response processing do not belong here.
""".

-behaviour(supervisor).

-export([start_link/0, start_client/3, init/1]).

-doc "Starts and locally registers the root supervisor, linked to its caller.".
-spec start_link() ->
    {ok, pid()} | {error, {already_started, pid()}} | {error, term()}.
start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

-doc """
Internal synchronous child startup. Supervisor is the PID of the supervisor
asked to create the child. Context is a reference created by make_ref(), used
as the child ID and to match requests to this client context. Config contains
validated client settings. Context is separate from user configuration because
it identifies a runtime context, not a configurable client option.

The child receives Context and Config in start_link/2, which passes
{Context, Config} to init/1. State stores context, base config, status=running
and an empty connection registry, without opening connections.
""".
-spec start_client(pid(), reference(), openai_client:config()) ->
    supervisor:startchild_ret().
start_client(Supervisor, Context, Config) ->
    supervisor:start_child(Supervisor, #{
        id => Context,
        start => {openai_client, start_link, [Context, Config]},
        restart => temporary,
        shutdown => 5000,
        type => worker,
        modules => [openai_client]
    }).

-doc "Initializes the dynamic supervision tree without opening connections.".
-spec init([]) -> {ok, {supervisor:sup_flags(), [supervisor:child_spec()]}}.
init([]) ->
    Flags = #{
        strategy => one_for_one,
        intensity => 3,
        period => 5
    },
    {ok, {Flags, []}}.
