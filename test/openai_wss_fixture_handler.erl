%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_wss_fixture_handler).

-moduledoc "Controlled WebSocket messages on the existing HTTPS fixture listener.".

-behaviour(cowboy_websocket).

-export([init/2, websocket_init/1, websocket_handle/2, websocket_info/2]).

-type state() :: #{observer := pid() | undefined}.

-spec init(cowboy_req:req(), map()) ->
    {ok | cowboy_websocket, cowboy_req:req(), state()}.
init(Req, Settings) ->
    State = #{observer => maps:get(observer, Settings)},
    case cowboy_req:path(Req) of
        <<"/v1/ws-reject">> ->
            {ok, cowboy_req:reply(403, #{}, <<"Upgrade refused">>, Req), State};
        Path when Path =:= <<"/v1/ws">>; Path =:= <<"/v1/realtime">> ->
            {cowboy_websocket, Req, State}
    end.

-spec websocket_init(state()) -> {[], state()}.
websocket_init(State) ->
    notify(State, ready),
    {[], State}.

-spec websocket_handle(ping | pong | {text | binary | ping | pong, binary()}, state()) ->
    {[cow_ws:frame()], state()}.
websocket_handle({Type, _} = Frame, State) when Type =:= text; Type =:= binary ->
    notify(State, Frame),
    {[Frame], State};
websocket_handle(Frame, State) ->
    %% Cowboy automatically answers ping. Only report the observed control frame.
    notify(State, Frame),
    {[], State}.

-spec websocket_info({send, cow_ws:frame()} | abort, state()) -> {[cow_ws:frame()], state()}.
websocket_info({send, Frame}, State) ->
    {[Frame], State};
websocket_info(abort, _) ->
    exit(self(), kill).

-spec notify(state(), ready | cow_ws:frame()) -> ok.
notify(#{observer := undefined}, _) ->
    ok;
notify(#{observer := Observer}, Event) ->
    Observer ! {fixture_ws, self(), Event},
    ok.
