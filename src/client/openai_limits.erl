%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_limits).

-moduledoc false.

-export([normalize/1, value/2]).

-export_type([options/0, settings/0]).

%% Request and connection capacities share this module-local default.
-define(DEFAULT_CAPACITY, 8).
%% Idle retention is independent, bounded by configured connection capacity.
-define(DEFAULT_MAX_IDLE_CONNECTIONS, 8).

-doc "Shared context limits selected at client creation.".
-type options() :: #{
    max_requests => pos_integer(),
    max_connections => pos_integer(),
    max_idle_connections => non_neg_integer(),
    keepalive_expiry_ms => openai:duration_ms(),
    pool_wait => boolean(),
    max_waiters => non_neg_integer()
}.
-doc "Request and connection capacity, idle retention and optional bounded wait policy.".
-type settings() :: #{
    max_requests := pos_integer(),
    max_connections := pos_integer(),
    max_idle_connections := non_neg_integer(),
    keepalive_expiry_ms := openai:duration_ms(),
    pool_wait := boolean(),
    max_waiters := non_neg_integer()
}.

-doc "Validate shared pool capacities and clamp default idle retention to the connection limit.".
-spec normalize(term()) -> {ok, settings()} | {error, openai:error()}.
normalize(Options) when is_map(Options) ->
    try
        Defaults = #{
            max_requests => ?DEFAULT_CAPACITY,
            max_connections => ?DEFAULT_CAPACITY,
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
            max_idle_connections => maps:get(
                max_idle_connections, Options, min(?DEFAULT_MAX_IDLE_CONNECTIONS, Connections)
            )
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

-doc "Read a context limit with the SDK default for legacy configurations.".
-spec value(map(), atom()) -> term().
value(#{transport_limits := Limits}, Key) ->
    maps:get(Key, Limits);
value(_, max_requests) ->
    ?DEFAULT_CAPACITY;
value(_, max_connections) ->
    ?DEFAULT_CAPACITY;
value(_, max_idle_connections) ->
    ?DEFAULT_MAX_IDLE_CONNECTIONS;
value(_, keepalive_expiry_ms) ->
    null;
value(_, pool_wait) ->
    false;
value(_, max_waiters) ->
    0.

%% Reject inconsistent pool limits before allocating a context.
-spec invalid() -> {error, openai:error()}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid context transport limits">>}}.
