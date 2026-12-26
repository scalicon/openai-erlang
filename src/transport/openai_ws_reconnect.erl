%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_ws_reconnect).

-moduledoc false.

-export([options/1, recoverable/1, start/2, overrides/2]).

-export_type([policy/0]).

-doc "Opt-in reconnect decisions and per-attempt overrides without frame replay.".
-type policy() :: #{
    callback := null | fun((map()) -> map() | null),
    max_attempts := non_neg_integer(),
    initial_delay_ms := non_neg_integer(),
    max_delay_ms := non_neg_integer()
}.

-doc "Extract callback and retry settings for opt-in connection recovery.".
-spec options(map()) -> policy().
options(Options) ->
    Policy = #{
        callback => maps:get(on_reconnecting, Options, null),
        max_attempts => maps:get(max_retries, Options, 5),
        initial_delay_ms => maps:get(initial_delay_ms, Options, 500),
        max_delay_ms => maps:get(max_delay_ms, Options, 8000)
    },
    Callback = maps:get(callback, Policy),
    true = Callback =:= null orelse is_function(Callback, 1),
    true = lists:all(
        fun(Key) ->
            Value = maps:get(Key, Policy),
            is_integer(Value) andalso Value >= 0
        end,
        [max_attempts, initial_delay_ms, max_delay_ms]
    ),
    Policy.

-doc "Recognize the peer close codes eligible for retry after security checks.".
-spec recoverable(integer()) -> boolean().
recoverable(Code) -> lists:member(Code, [1001, 1005, 1006, 1011, 1012, 1013, 1015]).

-doc "Invoke the reconnect callback under the current attempt budget.".
-spec start(policy(), map()) -> {pid(), reference(), reference(), non_neg_integer()}.
start(Policy, Snapshot) ->
    Attempt = maps:get(attempt, Snapshot),
    Base = min(
        maps:get(initial_delay_ms, Policy) bsl min(Attempt - 1, 64), maps:get(max_delay_ms, Policy)
    ),
    Delay = Base * (750000 + rand:uniform(250000)) div 1000000,
    Parent = self(),
    Ref = make_ref(),
    Callback = maps:get(callback, Policy),
    {Worker, Monitor} = spawn_monitor(fun() ->
        Result =
            try
                Callback(Snapshot#{delay_ms => Delay})
            catch
                _:_ -> failed
            end,
        Parent ! {reconnect_result, self(), Ref, Result}
    end),
    {Worker, Monitor, Ref, Delay}.

-doc "Validate callback overrides and replace explicitly supplied header and query sets.".
-spec overrides(term(), map()) -> {ok, map()} | abort | error.
overrides(null, Options) ->
    {ok, Options};
overrides(Overrides, Options) when is_map(Overrides) ->
    try
        true = maps:keys(Overrides) -- [extra_query, extra_headers, abort] =:= [],
        true = is_boolean(maps:get(abort, Overrides, false)),
        case maps:get(abort, Overrides, false) of
            true ->
                abort;
            false ->
                Next = maps:merge(Options, maps:with([extra_query, extra_headers], Overrides)),
                ok = openai_request:validate_headers(maps:get(extra_headers, Next, [])),
                ok = openai_request:validate_query(maps:get(extra_query, Next, #{})),
                {ok, Next}
        end
    catch
        _:_ -> error
    end;
overrides(_, _) ->
    error.
