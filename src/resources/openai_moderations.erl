%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_moderations).

-moduledoc "Finite text/image moderation parameters over the common Client pipeline.".

-export([create/2, create/3]).

-export_type([params/0, options/0]).

-type input_part() ::
    #{type := binary(), text := binary()}
    | #{type := binary(), image_url := #{url := binary()}}
    | #{binary() => openai_request:json_value()}.
-type params() :: #{
    atom() | binary() => openai_request:json_value() | [input_part()] | omit | undefined
}.
-type options() :: openai_request:resource_options().

-spec create(openai:client(), params()) -> openai:result().
create(C, P) ->
    create(C, P, #{}).

-doc "Required input; optional model. Image URLs/data URIs are passed, never fetched by the SDK.".
-spec create(openai:client(), params(), options()) -> openai:result().
create(C, P, O) ->
    try
        {ok, #{<<"input">> := Input} = Params} = openai_request:resource_params(P, [input, model]),
        Body = Params#{<<"input">> := inputs(Input)},
        case openai_request:resource_options(Body, O, moderation_response) of
            {ok, Prepared} ->
                openai:post(C, <<"/moderations">>, Prepared#{security => #{bearer_auth => true}});
            Error ->
                Error
        end
    catch
        _:_ -> {error, #{kind => invalid_argument, message => <<"Invalid moderation parameters">>}}
    end.

inputs(Items) when is_list(Items) ->
    [input(I) || I <- Items];
inputs(Value) ->
    Value.

input(M) when is_map(M) ->
    maps:fold(
        fun(K, V, A) ->
            Name =
                case K of
                    Atom when is_atom(Atom) -> atom_to_binary(Atom);
                    Bin when is_binary(Bin) -> Bin
                end,
            false = maps:is_key(Name, A),
            case V of
                Absent when Absent =:= omit; Absent =:= undefined -> A;
                _ ->
                    A#{
                        Name =>
                            case {Name, V} of
                                {<<"image_url">>, Image} when is_map(Image) -> image(Image);
                                _ -> V
                            end
                    }
            end
        end,
        #{},
        M
    );
input(Value) ->
    Value.

image(M) ->
    maps:fold(
        fun(K, V, A) ->
            Name =
                case K of
                    Atom when is_atom(Atom) -> atom_to_binary(Atom);
                    Bin when is_binary(Bin) -> Bin
                end,
            false = maps:is_key(Name, A),
            case V of
                Absent when Absent =:= omit; Absent =:= undefined -> A;
                _ -> A#{Name => V}
            end
        end,
        #{},
        M
    ).
