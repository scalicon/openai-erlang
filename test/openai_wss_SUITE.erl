%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_wss_SUITE).

-moduledoc "Public Gun API WSS spike; no SDK WSS ownership or fragmentation coverage.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_suite/1, end_per_suite/1]).
-export([
    tls_verification/1,
    upgrade_rejected/1,
    messages/1,
    control_frames/1,
    peer_close/1,
    local_close/1,
    abrupt_disconnect/1,
    owner_cleanup/1,
    no_http_reuse/1,
    realtime_route/1
]).

-type fixture() :: #{cacerts := [binary()], url := binary(), atom() => term()}.

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        tls_verification,
        upgrade_rejected,
        messages,
        control_frames,
        peer_close,
        local_close,
        abrupt_disconnect,
        owner_cleanup,
        no_http_reuse,
        realtime_route
    ].

init_per_suite(Config) ->
    {ok, _} = application:ensure_all_started(gun),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_suite(_) ->
    ok.

tls_verification(_) ->
    with_fixture(fun(F) ->
        with_gun(F, [], fun(P) ->
            {ok, http} = gun:await_up(P, 2000)
        end),
        with_gun(F, [{server_name_indication, "wrong.local"}], fun(P) ->
            ?assertMatch({error, {down, {shutdown, {tls_alert, _}}}}, gun:await_up(P, 2000))
        end),
        with_fixture(fun(Other) ->
            with_gun(F, [{cacerts, maps:get(cacerts, Other)}], fun(P) ->
                ?assertMatch({error, {down, {shutdown, {tls_alert, _}}}}, gun:await_up(P, 2000))
            end)
        end)
    end).

upgrade_rejected(_) ->
    with_fixture(fun(F) ->
        with_gun(F, [], fun(P) ->
            {ok, http} = gun:await_up(P, 2000),
            R = gun:ws_upgrade(P, <<"/v1/ws-reject">>),
            {response, nofin, 403, _} = gun:await(P, R, 2000),
            {ok, <<"Upgrade refused">>} = gun:await_body(P, R, 2000)
        end)
    end).

realtime_route(_) ->
    with_session(<<"/v1/realtime?model=fake-model">>, #{}, fun(P, R, H) ->
        Frame = {text, <<"{\"type\":\"fixture.echo\"}">>},
        ok = gun:ws_send(P, R, Frame),
        observed(H, Frame),
        ws(P, R, Frame)
    end).

messages(_) ->
    with_session(#{}, fun(P, R, H) ->
        lists:foreach(
            fun(Frame) ->
                ok = gun:ws_send(P, R, Frame),
                observed(H, Frame),
                ws(P, R, Frame)
            end,
            [{text, <<"hello">>}, {binary, <<0, 255, 1>>}]
        )
    end).

control_frames(_) ->
    with_session(#{}, fun(P, R, H) ->
        %% Default Gun silences ping/pong notifications but automatically replies.
        H ! {send, {ping, <<"server-ping">>}},
        observed(H, {pong, <<"server-ping">>}),
        ok = gun:ws_send(P, R, {text, <<"still-open">>}),
        ws(P, R, {text, <<"still-open">>})
    end),
    with_session(#{silence_pings => false}, fun(P, R, H) ->
        %% Opting into notifications makes Cowboy's automatic pong observable.
        ok = gun:ws_send(P, R, {ping, <<"client-ping">>}),
        observed(H, {ping, <<"client-ping">>}),
        ws(P, R, {pong, <<"client-ping">>})
    end).

peer_close(_) ->
    with_session(#{}, fun(P, R, H) ->
        M = monitor(process, H),
        H ! {send, {close, 1000, <<"finished">>}},
        ws(P, R, {close, 1000, <<"finished">>}),
        down(M, H)
    end).

local_close(_) ->
    with_session(#{}, fun(P, R, H) ->
        M = monitor(process, H),
        ok = gun:ws_send(P, R, {close, 1000, <<"caller-done">>}),
        ws(P, R, {close, 1000, <<>>}),
        down(M, H)
    end).

abrupt_disconnect(_) ->
    with_session(#{}, fun(P, R, H) ->
        M = monitor(process, H),
        H ! abort,
        receive
            {gun_down, P, ws, _, _} -> ok
        after 3000 -> error(no_transport_failure)
        end,
        down(M, H),
        %% A transport failure is not a peer close frame/code.
        receive
            {gun_ws, P, R, {close, _, _}} -> error(unexpected_close_frame)
        after 0 -> ok
        end
    end).

owner_cleanup(_) ->
    with_fixture(fun(F) ->
        Parent = self(),
        {Owner, OM} = spawn_monitor(fun() ->
            P = open(F, []),
            {ok, http} = gun:await_up(P, 2000),
            R = upgrade(P, #{}),
            Parent ! {owner_ready, self(), P, R},
            receive
                stop -> ok
            end
        end),
        try
            P =
                receive
                    {owner_ready, Owner, Gun, _} -> Gun
                after 3000 -> error(no_owner_ready)
                end,
            H = handler(),
            PM = monitor(process, P),
            HM = monitor(process, H),
            exit(Owner, kill),
            down(OM, Owner),
            down(PM, P),
            down(HM, H)
        after
            exit(Owner, kill)
        end
    end).

no_http_reuse(_) ->
    with_session(#{}, fun(P, R, H) ->
        %% This is Gun's HTTP/1 upgrade boundary, not an SDK pool guarantee.
        _ = gun:get(P, <<"/v1/models">>),
        receive
            {gun_error, P, {badstate, _}} -> ok
        after 2000 -> error(http_request_not_rejected)
        end,
        ok = gun:ws_send(P, R, {text, <<"websocket-only">>}),
        observed(H, {text, <<"websocket-only">>}),
        ws(P, R, {text, <<"websocket-only">>})
    end).

-spec with_fixture(fun((fixture()) -> term())) -> ok.
with_fixture(Fun) ->
    F = openai_https_fixture:start(#{observer => self()}),
    try
        _ = Fun(F),
        ok
    after
        ok = openai_https_fixture:stop(F)
    end.

-spec open(fixture(), [ssl:tls_client_option()]) -> pid().
open(F, Overrides) ->
    #{port := Port} = uri_string:parse(maps:get(url, F)),
    TLS = [
        {verify, verify_peer},
        {cacerts, maps:get(cacerts, F)},
        {server_name_indication, "localhost"}
    ],
    Effective = Overrides ++ [O || {Key, _} = O <- TLS, not lists:keymember(Key, 1, Overrides)],
    {ok, P} = gun:open("localhost", Port, #{
        transport => tls,
        protocols => [http],
        retry => 0,
        tls_opts => Effective
    }),
    P.

-spec with_gun(fixture(), [ssl:tls_client_option()], fun((pid()) -> term())) -> ok.
with_gun(F, TLS, Fun) ->
    P = open(F, TLS),
    try
        _ = Fun(P),
        ok
    after
        close_gun(P)
    end.

-spec with_session(gun:ws_opts(), fun((pid(), gun:stream_ref(), pid()) -> term())) -> ok.
with_session(Options, Fun) ->
    with_session(<<"/v1/ws">>, Options, Fun).

-spec with_session(binary(), gun:ws_opts(), fun((pid(), gun:stream_ref(), pid()) -> term())) -> ok.
with_session(Path, Options, Fun) ->
    with_fixture(fun(F) ->
        with_gun(F, [], fun(P) ->
            {ok, http} = gun:await_up(P, 2000),
            R = gun:ws_upgrade(P, Path, [], Options),
            R = await_upgrade(P, R),
            H = handler(),
            M = monitor(process, H),
            try
                _ = Fun(P, R, H),
                ok
            after
                close_gun(P),
                down(M, H)
            end
        end)
    end).

-spec close_gun(pid()) -> ok.
close_gun(P) ->
    M = monitor(process, P),
    _ = gun:close(P),
    down(M, P).

-spec upgrade(pid(), gun:ws_opts()) -> gun:stream_ref().
upgrade(P, Options) ->
    R = gun:ws_upgrade(P, <<"/v1/ws">>, [], Options),
    await_upgrade(P, R).

-spec await_upgrade(pid(), gun:stream_ref()) -> gun:stream_ref().
await_upgrade(P, R) ->
    receive
        {gun_upgrade, P, R, [<<"websocket">>], _} -> R
    after 2000 -> error(no_upgrade)
    end.

-spec handler() -> pid().
handler() ->
    receive
        {fixture_ws, H, ready} -> H
    after 2000 -> error(no_handler)
    end.

-spec observed(pid(), cow_ws:frame()) -> ok.
observed(H, Frame) ->
    receive
        {fixture_ws, H, Frame} -> ok
    after 2000 -> error(no_server_frame)
    end.

-spec ws(pid(), gun:stream_ref(), cow_ws:frame()) -> ok.
ws(P, R, Frame) ->
    receive
        {gun_ws, P, R, Frame} -> ok
    after 2000 -> error(no_client_frame)
    end.

-spec down(reference(), pid()) -> ok.
down(M, P) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 3000 -> error(process_alive)
    end.
