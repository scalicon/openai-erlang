%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_tool_diagnostics).

-moduledoc false.

-export([emit/3]).

-spec emit(undefined | fun((map()) -> term()), map(), integer()) -> ok.
emit(undefined, _, _) ->
    ok;
emit(Observer, Event, Started) ->
    Base = #{
        call_id => null,
        member => null,
        usage => null,
        duration_ms => max(0, erlang:monotonic_time(microsecond) - Started) / 1000
    },
    Safe = maps:merge(Base, maps:with([api, stage, reason, call_id, member], Event)),
    try
        _ = Observer(Safe),
        ok
    catch
        _:_ -> ok
    end.
