%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_timeout).

-moduledoc "Internal timeout values and monotonic deadlines; no timers or processes.".

-export([valid/1, valid_duration/1, default/0, phases/1, deadline/2, remaining/1, wait/1, minimum/2]).

-export_type([duration/0, request_timeout/0, phases/0, deadline/0]).

-doc "Timeout duration in milliseconds or null for an unbounded phase.".
-type duration() :: non_neg_integer() | null.
-doc "Independent phase budgets used within the total deadline.".
-type phases() :: #{
    connect := duration(), read := duration(), write := duration(), pool := duration()
}.
-doc "Request timeout override for the individual transport phases.".
-type request_timeout() :: duration() | phases().
-doc "Absolute monotonic time in milliseconds or infinity.".
-type deadline() :: integer() | infinity.

-doc "Check scalar and per-phase timeout options.".
-spec valid(term()) -> boolean().
valid(#{connect := Connect, read := Read, write := Write, pool := Pool} = Map) ->
    map_size(Map) =:= 4 andalso lists:all(fun valid_duration/1, [Connect, Read, Write, Pool]);
valid(Value) ->
    valid_duration(Value).

-doc "Recognize disabled or nonnegative millisecond budgets.".
-spec valid_duration(term()) -> boolean().
valid_duration(null) ->
    true;
valid_duration(Value) ->
    is_integer(Value) andalso Value >= 0.

-doc "Expand the timeout setting into individual transport phase budgets.".
-spec phases(request_timeout()) -> phases().
phases(#{connect := _} = Map) ->
    Map;
phases(Value) ->
    #{connect => Value, read => Value, write => Value, pool => Value}.

-doc "Return the default phase budgets in milliseconds.".
-spec default() -> #{connect := 5000, read := 600000, write := 600000, pool := 600000}.
default() ->
    #{connect => 5000, read => 600000, write => 600000, pool => 600000}.

-doc "Convert a duration to an absolute monotonic deadline.".
-spec deadline(integer(), duration()) -> deadline().
deadline(_, null) ->
    infinity;
deadline(Start, Duration) ->
    Start + Duration.

-doc "Clamp elapsed deadlines to zero while preserving infinity.".
-spec remaining(deadline()) -> non_neg_integer() | infinity.
remaining(infinity) ->
    infinity;
remaining(Deadline) ->
    erlang:max(0, Deadline - erlang:monotonic_time(millisecond)).

-doc "Limit a receive interval to the largest supported VM timeout.".
-spec wait(deadline()) -> non_neg_integer() | infinity.
wait(infinity) ->
    infinity;
wait(Deadline) ->
    erlang:min(16#ffffffff, remaining(Deadline)).

-doc "Choose the earlier of two absolute deadlines.".
-spec minimum(deadline(), deadline()) -> deadline().
minimum(First, Second) ->
    erlang:min(First, Second).
