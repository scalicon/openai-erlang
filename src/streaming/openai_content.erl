%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_content).

-moduledoc "Incremental HTTP content decoding. Unknown labels follow pinned HTTPX ignore semantics.".

-export([new/1, new/2, push/2, next/1, close/1, decode/2, decode_unbounded/2, decode_unbounded/3]).

-export_type([state/0]).

-doc "Decoder chain for an encoded response. Release it after the last chunk or an error.".
-opaque state() :: #{stages := [map()], input := binary()}.

-type decoder() :: #{
    z := zlib:zstream(), name := binary(), first := boolean(), active := boolean()
}.

-doc "Equivalent to `new(Headers, bounded)`.".
-spec new([{binary(), binary()}]) -> {ok, state()} | {error, openai:error()}.
new(Headers) ->
    new(Headers, bounded).

%% Initialize the decoder chain for the content encodings and byte limits.
-doc false.
-spec new([{binary(), binary()}], bounded | unbounded) -> {ok, state()} | {error, openai:error()}.
new(Headers, Mode) ->
    Names = [
        string:trim(string:lowercase(HeaderValue))
     || {Key, Value} <- Headers,
        string:lowercase(Key) =:= <<"content-encoding">>,
        HeaderValue <- binary:split(Value, <<",">>, [global])
    ],
    Supported = [
        Encoding
     || Encoding <- Names, lists:member(Encoding, [<<"gzip">>, <<"deflate">>])
    ],
    case Mode =:= bounded andalso length(Supported) > 5 of
        true ->
            failure();
        false ->
            {ok, #{
                stages => [
                    stage(Encoding)
                 || Encoding <- lists:reverse(Supported), Encoding =/= <<"identity">>
                ],
                input => <<>>
            }}
    end.

%% Create the state for a single decoding step.
-spec stage(binary()) -> decoder().
stage(Name) ->
    Inflater = zlib:open(),
    ok = zlib:inflateInit(
        Inflater,
        case Name of
            <<"gzip">> -> 31;
            _ -> 15
        end
    ),
    #{z => Inflater, name => Name, first => true, active => false}.

-doc "Supply another block of encoded bytes to the decoder.".
-spec push(binary(), state()) -> state().
push(Bytes, #{input := <<>>} = State) ->
    State#{input := Bytes}.

-doc "Take available decoded bytes before asking for more input.".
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

%% Pull data through the remaining decoding stages.
-spec pull([decoder()], binary()) -> {binary(), [decoder()], binary()}.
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

%% Determine whether an upstream stage can still supply bytes.
-spec upstream_active([decoder()]) -> boolean().
upstream_active(Stages) ->
    lists:any(
        fun(Stage) ->
            maps:get(active, Stage)
        end,
        Stages
    ).

%% Advance decompression within the output budget.
-spec inflate(iodata(), decoder()) -> {binary(), decoder()}.
inflate(Bytes, #{z := Inflater} = Stage) ->
    Result =
        try
            zlib:safeInflate(Inflater, Bytes)
        catch
            error:data_error when map_get(first, Stage), map_get(name, Stage) =:= <<"deflate">> ->
                %% OTP releases the failed inflate context before reporting
                %% data_error; reinitialize the same owned handle in raw mode.
                try
                    zlib:inflateEnd(Inflater)
                catch
                    error:data_error -> ok
                end,
                ok = zlib:inflateInit(Inflater, -15),
                zlib:safeInflate(Inflater, Bytes)
        end,
    case Result of
        {continue, Out} -> {iolist_to_binary(Out), Stage#{active := true, first := false}};
        {finished, Out} -> {iolist_to_binary(Out), Stage#{active := false, first := false}}
    end.

-doc "Release the inflater even if reading stopped before EOF.".
-spec close(state()) -> ok.
close(#{stages := Stages}) ->
    lists:foreach(
        fun(#{z := Inflater}) ->
            try
                zlib:close(Inflater)
            catch
                error:_ -> ok
            end
        end,
        Stages
    ).

%% Report malformed or unsupported compressed content.
-spec failure() -> {error, #{kind := invalid_response, message := <<_:224>>}}.
failure() ->
    {error, #{kind => invalid_response, message => <<"HTTP content decoding failed">>}}.

%% Equivalent to `decode_unbounded(Bytes, Headers, null)`.
-doc false.
-spec decode_unbounded(binary(), [{binary(), binary()}]) ->
    {ok, binary()} | {error, openai:error()}.
decode_unbounded(Bytes, Headers) ->
    decode_unbounded(Bytes, Headers, null).

%% Decode without applying the buffered response limit.
-doc false.
-spec decode_unbounded(binary(), [{binary(), binary()}], non_neg_integer() | null | undefined) ->
    {ok, binary()} | {error, openai:error()}.
decode_unbounded(Bytes, Headers, Limit) ->
    case new(Headers, unbounded) of
        {ok, State} ->
            try
                collect_unbounded(push(Bytes, State), [], 0, Limit)
            after
                close(State)
            end;
        Error ->
            Error
    end.

%% Collect the unbounded decoder's chunks until EOF.
-spec collect_unbounded(state(), [binary()], non_neg_integer(), non_neg_integer() | null) ->
    {ok, binary()} | {error, openai:error()}.
collect_unbounded(State, Acc, Count, Limit) ->
    case next(State) of
        {data, Bytes, New} ->
            Size = Count + byte_size(Bytes),
            case is_integer(Limit) andalso Size > Limit of
                true ->
                    {error, #{kind => body_too_large, message => <<"HTTP body limit exceeded">>}};
                false ->
                    collect_unbounded(New, [Bytes | Acc], Size, Limit)
            end;
        {more, _} ->
            {ok, iolist_to_binary(lists:reverse(Acc))};
        Error ->
            Error
    end.

%% Decode content using the supplied encoding.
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

%% Collect output while propagating decoder failures.
-spec collect(state(), [binary()], non_neg_integer()) -> {ok, binary()} | {error, openai:error()}.
collect(State, Acc, TotalBytes) ->
    case next(State) of
        {data, Chunk, New} when TotalBytes + byte_size(Chunk) =< 1048576 ->
            collect(New, [Chunk | Acc], TotalBytes + byte_size(Chunk));
        {data, _, _} ->
            {error, #{
                kind => body_too_large, message => <<"Decoded response exceeds buffered limit">>
            }};
        {more, _} ->
            {ok, iolist_to_binary(lists:reverse(Acc))};
        Error ->
            Error
    end.
