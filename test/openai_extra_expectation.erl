%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_extra_expectation).

-moduledoc false.

-export([api/3]).

%% Keep pinned fixtures unchanged. The only expected Erlang delta is adding a
%% literal incoming alias-name extra. Existing fields, types and named-view
%% expectations must not be rewritten. This finite list comes from the audited
%% descriptor alias pairs, not from the serializer under test.
-spec api(openai_request:json_value(), openai_request:json_value(), openai_response:options()) ->
    openai_request:json_value().
api(Input, Pinned, Options) ->
    case maps:get(use_api_names, Options, true) of
        false -> Pinned;
        true -> restore(Input, Pinned, maps:get(exclude_null, Options, false))
    end.

restore(Input, Pinned, ExcludeNull) when is_map(Input), is_map(Pinned) ->
    Nested = maps:map(
        fun(K, V) ->
            restore(maps:get(K, Input, null), V, ExcludeNull)
        end,
        Pinned
    ),
    lists:foldl(
        fun(K, Acc) ->
            case {maps:is_key(K, Acc), maps:find(K, Input)} of
                {false, {ok, V}} when not (ExcludeNull andalso V =:= null) -> Acc#{K => V};
                _ -> Acc
            end
        end,
        Nested,
        [
            <<"async_">>,
            <<"schema_">>,
            <<"harassment_threatening">>,
            <<"hate_threatening">>,
            <<"illicit_violent">>,
            <<"self_harm">>,
            <<"self_harm_instructions">>,
            <<"self_harm_intent">>,
            <<"sexual_minors">>,
            <<"violence_graphic">>
        ]
    );
restore(Input, Pinned, ExcludeNull) when
    is_list(Input), is_list(Pinned), length(Input) =:= length(Pinned)
->
    [restore(A, B, ExcludeNull) || {A, B} <- lists:zip(Input, Pinned)];
restore(_, Pinned, _) ->
    Pinned.
