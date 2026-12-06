%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_limits).

-moduledoc false.

-export([normalize/1, value/2]).

-export_type([options/0, settings/0]).

-type options() :: #{
    max_requests => pos_integer(),
    max_connections => pos_integer(),
    max_idle_connections => non_neg_integer(),
    keepalive_expiry_ms => openai:duration_ms(),
    pool_wait => boolean(),
    max_waiters => non_neg_integer()
}.
-type settings() :: #{
    max_requests := pos_integer(),
    max_connections := pos_integer(),
    max_idle_connections := non_neg_integer(),
    keepalive_expiry_ms := openai:duration_ms(),
    pool_wait := boolean(),
    max_waiters := non_neg_integer()
}.

-spec normalize(term()) -> {ok, settings()} | {error, openai:error()}.
normalize(Options) when is_map(Options) ->
    try
        Defaults = #{
            max_requests => 8,
            max_connections => 8,
            keepalive_expiry_ms => null,
            pool_wait => false,
            max_waiters => 0
        },
        true = lists:all(
            fun(Key) ->
                lists:member(Key, [max_idle_connections | maps:keys(Defaults)])
            end,
            maps:keys(Options)
        ),
        Settings0 = maps:merge(Defaults, Options),
        Connections = maps:get(max_connections, Settings0),
        true = is_integer(Connections) andalso Connections > 0,
        Settings = Settings0#{
            max_idle_connections => maps:get(max_idle_connections, Options, min(8, Connections))
        },
        Requests = maps:get(max_requests, Settings),
        Idle = maps:get(max_idle_connections, Settings),
        Wait = maps:get(pool_wait, Settings),
        Waiters = maps:get(max_waiters, Settings),
        true = is_integer(Requests) andalso Requests > 0,
        true = is_integer(Idle) andalso Idle >= 0 andalso Idle =< Connections,
        true = is_boolean(Wait),
        true = is_integer(Waiters) andalso Waiters >= 0,
        true = not Wait orelse maps:is_key(max_waiters, Options),
        true = openai_timeout:valid_duration(maps:get(keepalive_expiry_ms, Settings)),
        {ok, Settings}
    catch
        _:_ -> invalid()
    end;
normalize(_) ->
    invalid().

-spec value(map(), atom()) -> term().
value(#{transport_limits := Limits}, Key) ->
    maps:get(Key, Limits);
value(_, max_requests) ->
    8;
value(_, max_connections) ->
    8;
value(_, max_idle_connections) ->
    8;
value(_, keepalive_expiry_ms) ->
    null;
value(_, pool_wait) ->
    false;
value(_, max_waiters) ->
    0.

-spec invalid() -> {error, openai:error()}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid context transport limits">>}}.
