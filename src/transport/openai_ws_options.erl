%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_ws_options).

-moduledoc false.

-export([normalize/1]).

-export_type([options/0, normalized/0]).

-type options() :: #{
    max_size => pos_integer(),
    max_queue => pos_integer(),
    open_timeout => number() | null,
    close_timeout => number() | null,
    ping_interval => number() | null
}.

-type normalized() :: #{
    max_size := pos_integer(),
    max_queue := pos_integer(),
    receive_bytes := pos_integer(),
    open_ms := openai:duration_ms(),
    close_ms := openai:duration_ms(),
    ping_ms := pos_integer() | null
}.

-spec normalize(term()) -> {ok, normalized()} | {error, openai:error()}.
normalize(Options) when is_map(Options) ->
    case maps:keys(Options) -- [max_size, max_queue, open_timeout, close_timeout, ping_interval] of
        [] -> values(Options);
        _ -> failure(unsupported_option)
    end;
normalize(_) ->
    failure(invalid_argument).

values(Options) ->
    Size = maps:get(max_size, Options, 1048576),
    Queue = maps:get(max_queue, Options, 16),
    Open = duration(maps:get(open_timeout, Options, 10)),
    Close = duration(maps:get(close_timeout, Options, 10)),
    Ping = duration(maps:get(ping_interval, Options, 20)),
    case
        is_integer(Size) andalso Size > 0 andalso is_integer(Queue) andalso Queue > 0 andalso
            Open =/= invalid andalso Close =/= invalid andalso Ping =/= invalid andalso Ping =/= 0
    of
        true ->
            Bytes =
                case maps:is_key(max_size, Options) orelse maps:is_key(max_queue, Options) of
                    true -> Size * Queue;
                    false -> 1048576
                end,
            {ok, #{
                max_size => Size,
                max_queue => Queue,
                receive_bytes => Bytes,
                open_ms => Open,
                close_ms => Close,
                ping_ms => Ping
            }};
        false ->
            failure(invalid_argument)
    end.

%% Native option seconds are rounded up once; Gun timers use bounded integer ms.
duration(null) ->
    null;
duration(Seconds) when is_number(Seconds), Seconds >= 0, Seconds =< 4294967.295 ->
    ceil(Seconds * 1000);
duration(_) ->
    invalid.

failure(Kind) -> {error, #{kind => Kind, message => <<"Invalid or unsupported WebSocket option">>}}.
