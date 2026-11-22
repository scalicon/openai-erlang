%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(openai_content).

-moduledoc "Incremental HTTP content decoding. Unknown labels follow pinned HTTPX ignore semantics.".

-export([new/1, push/2, next/1, close/1, decode/2]).

-export_type([state/0]).

-opaque state() :: #{stages := [map()], input := binary()}.

-spec new([{binary(), binary()}]) -> {ok, state()} | {error, openai:error()}.
new(Headers) ->
    Names = [
        string:trim(string:lowercase(V))
     || {K, Value} <- Headers,
        string:lowercase(K) =:= <<"content-encoding">>,
        V <- binary:split(Value, <<",">>, [global])
    ],
    Supported = [N || N <- Names, lists:member(N, [<<"gzip">>, <<"deflate">>])],
    case length(Supported) > 5 of
        true ->
            failure();
        false ->
            {ok, #{
                stages => [stage(N) || N <- lists:reverse(Supported), N =/= <<"identity">>],
                input => <<>>
            }}
    end.

stage(Name) ->
    Z = zlib:open(),
    ok = zlib:inflateInit(
        Z,
        case Name of
            <<"gzip">> -> 31;
            _ -> 15
        end
    ),
    #{z => Z, name => Name, first => true, active => false}.

-spec push(binary(), state()) -> state().
push(Bytes, #{input := <<>>} = State) ->
    State#{input := Bytes}.

-spec next(state()) -> {data, binary(), state()} | {more, state()} | {error, openai:error()}.
next(#{stages := Stages, input := Input} = State) ->
    try pull(Stages, Input) of
        {Out, Updated, Rest} ->
            New = State#{stages := Updated, input := Rest},
            case Out of
                <<>> -> {more, New};
                _ -> {data, Out, New}
            end
    catch
        _:_ -> failure()
    end.

pull([], Input) ->
    {Input, [], <<>>};
pull(Stages, Input) ->
    %% Drain the downstream stage before requesting more upstream output.
    Last = lists:last(Stages),
    Prefix = lists:sublist(Stages, length(Stages) - 1),
    case maps:get(active, Last) of
        true ->
            {Out, New} = inflate(<<>>, Last),
            {Out, Prefix ++ [New], Input};
        false ->
            {Bytes, Upstream, Rest} = pull(Prefix, Input),
            case Bytes of
                <<>> ->
                    {<<>>, Upstream ++ [Last], Rest};
                _ ->
                    {Out, New} = inflate(Bytes, Last),
                    case
                        Out =:= <<>> andalso
                            (maps:get(active, New) orelse upstream_active(Upstream))
                    of
                        true -> pull(Upstream ++ [New], Rest);
                        false -> {Out, Upstream ++ [New], Rest}
                    end
            end
    end.

upstream_active(Stages) ->
    lists:any(
        fun(S) ->
            maps:get(active, S)
        end,
        Stages
    ).

inflate(Bytes, #{z := Z} = Stage) ->
    Result =
        try
            zlib:safeInflate(Z, Bytes)
        catch
            error:data_error when map_get(first, Stage), map_get(name, Stage) =:= <<"deflate">> ->
                %% OTP releases the failed inflate context before reporting
                %% data_error; reinitialize the same owned handle in raw mode.
                try
                    zlib:inflateEnd(Z)
                catch
                    error:data_error -> ok
                end,
                ok = zlib:inflateInit(Z, -15),
                zlib:safeInflate(Z, Bytes)
        end,
    case Result of
        {continue, Out} -> {iolist_to_binary(Out), Stage#{active := true, first := false}};
        {finished, Out} -> {iolist_to_binary(Out), Stage#{active := false, first := false}}
    end.

-spec close(state()) -> ok.
close(#{stages := Stages}) ->
    lists:foreach(
        fun(#{z := Z}) ->
            try
                zlib:close(Z)
            catch
                error:_ -> ok
            end
        end,
        Stages
    ).

failure() ->
    {error, #{kind => invalid_response, message => <<"HTTP content decoding failed">>}}.

-doc false.
-spec decode(binary(), [{binary(), binary()}]) -> {ok, binary()} | {error, openai:error()}.
decode(Bytes, Headers) ->
    case new(Headers) of
        {ok, State} ->
            try
                collect(push(Bytes, State), [], 0)
            after
                ok = close(State)
            end;
        Error ->
            Error
    end.

collect(State, Acc, N) ->
    case next(State) of
        {data, B, New} when N + byte_size(B) =< 1048576 ->
            collect(New, [B | Acc], N + byte_size(B));
        {data, _, _} ->
            {error, #{
                kind => body_too_large, message => <<"Decoded response exceeds buffered limit">>
            }};
        {more, _} ->
            {ok, iolist_to_binary(lists:reverse(Acc))};
        Error ->
            Error
    end.
