%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_tool_diagnostics).

-moduledoc false.

-export([emit/3]).

-export_type([event/0, observer/0, usage/0]).

-doc "Token counts available to a diagnostic observer.".
-type usage() ::
    null
    | #{
        input_tokens := non_neg_integer(),
        output_tokens := non_neg_integer(),
        total_tokens := non_neg_integer()
    }.
-doc "Diagnostic notification without private callback state.".
-type event() :: #{
    api := browser | computer | decisions | responses,
    stage := arguments | approval | action | output | request | selection | verification | run,
    reason :=
        completed
        | refused
        | cancelled
        | driver_failed
        | policy_failed
        | invalid_input
        | invalid_output
        | api_failed
        | step_limit,
    call_id := binary() | null,
    member :=
        binary()
        | click
        | double_click
        | drag
        | keypress
        | move
        | scroll
        | type
        | wait
        | screenshot
        | null,
    usage := usage(),
    duration_ms := float()
}.
-doc "Application function receiving diagnostic events.".
-type observer() :: fun((event()) -> term()).

-doc "Deliver a sanitized event to the optional application listener.".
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
    Safe = (maps:merge(Base, maps:with([api, stage, reason, call_id, member], Event)))#{
        usage := usage(maps:get(usage, Event, null))
    },
    try
        _ = Observer(Safe),
        ok
    catch
        _:_ -> ok
    end.

%% Extract reportable token usage from the response.
-spec usage(term()) ->
    null
    | #{
        input_tokens := non_neg_integer(),
        output_tokens := non_neg_integer(),
        total_tokens := non_neg_integer()
    }.
usage(Value) when is_map(Value) ->
    Keys = [input_tokens, output_tokens, total_tokens],
    Numbers = [maps:get(Key, Value, maps:get(atom_to_binary(Key), Value, null)) || Key <- Keys],
    case
        lists:all(
            fun(Number) ->
                is_integer(Number) andalso Number >= 0
            end,
            Numbers
        )
    of
        true -> maps:from_list(lists:zip(Keys, Numbers));
        false -> null
    end;
usage(_) ->
    null.
