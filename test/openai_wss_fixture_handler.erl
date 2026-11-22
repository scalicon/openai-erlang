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
    {ok, cowboy_req:req(), state()} | {cowboy_websocket, cowboy_req:req(), state(), map()}.
init(Req, Settings) ->
    State = #{observer => maps:get(observer, Settings)},
    notify(
        State,
        {request, #{
            path => cowboy_req:path(Req),
            query => cowboy_req:qs(Req),
            headers => cowboy_req:headers(Req)
        }}
    ),
    case {cowboy_req:path(Req), cowboy_req:qs(Req)} of
        {_, <<"reject=401">>} ->
            {ok,
                cowboy_req:reply(
                    401,
                    #{<<"x-request-id">> => <<"fixture-ws-rejected">>},
                    <<"{\"error\":{\"message\":\"synthetic denial\"}}">>,
                    Req
                ),
                State};
        {<<"/v1/ws-reject">>, _} ->
            {ok, cowboy_req:reply(403, #{}, <<"Upgrade refused">>, Req), State};
        _ ->
            %% Permit controlled SDK 1MiB/+1 boundary cases; the fixture limit
            %% must not reject them before the SDK's own admission/receive guard.
            {cowboy_websocket, Req, State, #{max_frame_size => 2097152}}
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

-spec websocket_info({send, cow_ws:frame()} | {send_many, [cow_ws:frame()]} | abort, state()) ->
    {[cow_ws:frame()], state()}.
websocket_info({send_many, Frames}, State) ->
    {Frames, State};
websocket_info({send, Frame}, State) ->
    {[Frame], State};
websocket_info(abort, _) ->
    exit(self(), kill).

-spec notify(state(), ready | cow_ws:frame() | {request, map()}) -> ok.
notify(#{observer := undefined}, _) ->
    ok;
notify(#{observer := Observer}, Event) ->
    Observer ! {fixture_ws, self(), Event},
    ok.
