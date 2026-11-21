%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_timeout).

-moduledoc "Internal timeout values and monotonic deadlines; no timers or processes.".

-export([valid/1, valid_duration/1, default/0, phases/1, deadline/2, remaining/1, wait/1, minimum/2]).

-export_type([duration/0, request_timeout/0, phases/0, deadline/0]).

-type duration() :: non_neg_integer() | null.
-type phases() :: #{
    connect := duration(), read := duration(), write := duration(), pool := duration()
}.
-type request_timeout() :: duration() | phases().
-type deadline() :: integer() | infinity.

-spec valid(term()) -> boolean().
valid(#{connect := C, read := R, write := W, pool := P} = Map) ->
    map_size(Map) =:= 4 andalso lists:all(fun valid_duration/1, [C, R, W, P]);
valid(Value) ->
    valid_duration(Value).

-spec valid_duration(term()) -> boolean().
valid_duration(null) ->
    true;
valid_duration(Value) ->
    is_integer(Value) andalso Value >= 0.

-spec phases(request_timeout()) -> phases().
phases(#{connect := _} = Map) ->
    Map;
phases(Value) ->
    #{connect => Value, read => Value, write => Value, pool => Value}.

-spec default() -> #{connect := 5000, read := 600000, write := 600000, pool := 600000}.
default() ->
    #{connect => 5000, read => 600000, write => 600000, pool => 600000}.

-spec deadline(integer(), duration()) -> deadline().
deadline(_, null) ->
    infinity;
deadline(Start, Duration) ->
    Start + Duration.

-spec remaining(deadline()) -> non_neg_integer() | infinity.
remaining(infinity) ->
    infinity;
remaining(Deadline) ->
    erlang:max(0, Deadline - erlang:monotonic_time(millisecond)).

-spec wait(deadline()) -> non_neg_integer() | infinity.
wait(infinity) ->
    infinity;
wait(Deadline) ->
    erlang:min(16#ffffffff, remaining(Deadline)).

-spec minimum(deadline(), deadline()) -> deadline().
minimum(A, B) ->
    erlang:min(A, B).
