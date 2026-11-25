%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_error).

-moduledoc """
Pure HTTP error classification above the raw transport. Diagnostics never append
response bodies or headers. body retains the selected API error payload;
raw_body retains the original bytes as an Erlang extension.
""".

-export([from_http/1, json_repr/1]).

-export_type([api_kind/0, http/0]).

-type api_kind() ::
    bad_request
    | authentication_error
    | permission_denied
    | not_found
    | conflict
    | unprocessable_entity
    | rate_limit
    | internal_server_error
    | api_status_error.
-type http() :: #{
    status := 200..599,
    headers := [{binary(), binary()}],
    body := binary(),
    trailers => [{binary(), binary()}],
    request_id => binary(),
    raw_response => binary(),
    stream_cursor => openai_stream:stream(),
    raw_body => binary()
}.

-doc """
Internal adapter, used by the response layer, not a network operation.
A raw 401 becomes an authentication_error value. The caller supplies a non-2xx
result; this internal function does not perform success decoding.
""".
-spec from_http(http()) -> openai:error().
from_http(#{status := Status, headers := Headers, body := Raw} = Http) ->
    Parsed = decode(Raw),
    Body =
        case Parsed of
            #{<<"error">> := Inner} -> Inner;
            _ -> Parsed
        end,
    Error = #{
        kind => status_kind(Status),
        message => <<"HTTP status ", (integer_to_binary(Status))/binary>>,
        status => Status,
        headers => Headers,
        body => Body,
        raw_body => maps:get(raw_body, Http, Raw)
    },
    WithId =
        case request_id(Headers) of
            undefined -> Error;
            Id -> Error#{request_id => Id}
        end,
    project_code(Raw, fields(Body, WithId)).

decode(Raw) ->
    Text = trim(Raw),
    try
        json:decode(Text)
    catch
        error:_ -> Text
    end.

trim(Raw) ->
    %% Python response.text.strip() precedes JSON parsing. Keep raw_body intact.
    try
        string:trim(
            Raw,
            both,
            [9, 10, 11, 12, 13, 28, 29, 30, 31, 32, 133, 160, 5760] ++
                lists:seq(8192, 8202) ++ [8232, 8233, 8239, 8287, 12288]
        )
    catch
        error:_ -> Raw
    end.

request_id(Headers) ->
    case [V || {K, V} <- Headers, string:lowercase(K) =:= <<"x-request-id">>] of
        [] -> undefined;
        Values -> iolist_to_binary(lists:join(<<", ">>, Values))
    end.

fields(Body, Error) when is_map(Body) ->
    lists:foldl(
        fun({Wire, Name}, Acc) ->
            case maps:find(Wire, Body) of
                error -> Acc;
                {ok, Value} when Name =:= code -> code(Value, Acc);
                {ok, Value} -> Acc#{Name => Value}
            end
        end,
        Error,
        [{<<"type">>, type}, {<<"param">>, param}, {<<"code">>, code}]
    );
fields(_, Error) ->
    Error.

code(Value, Error) when is_binary(Value); Value =:= null ->
    Error#{code => Value};
code(Value, Error) when is_integer(Value) ->
    Error#{code => integer_to_binary(Value)};
code(Value, Error) when is_float(Value) ->
    Error#{code => openai_request:float_string(Value)};
code(true, Error) ->
    Error#{code => <<"True">>};
code(false, Error) ->
    Error#{code => <<"False">>};
code(Value, Error) when is_list(Value) ->
    case contains_object(Value) of
        true -> Error;
        false -> Error#{code => iolist_to_binary(repr(Value))}
    end;
code(_, Error) ->
    %% Ordered projection below reads JSON object order from the original bytes.
    Error.

contains_object(Value) when is_map(Value) ->
    true;
contains_object(Value) when is_list(Value) ->
    lists:any(fun contains_object/1, Value);
contains_object(_) ->
    false.

project_code(_, #{code := _} = Error) ->
    Error;
project_code(Raw, #{body := ParsedBody} = Error) when
    is_map(ParsedBody), is_map_key(<<"code">>, ParsedBody)
->
    try
        {Data, _, _} = json:decode(trim(Raw), ok, #{object_finish => fun ordered/2}),
        Body =
            case Data of
                {object, Pairs} -> proplists:get_value(<<"error">>, Pairs, Data);
                _ -> Data
            end,
        case Body of
            {object, Fields} ->
                case lists:keyfind(<<"code">>, 1, Fields) of
                    false -> Error;
                    {_, null} -> Error#{code => null};
                    {_, Value} when is_binary(Value) -> Error#{code => Value};
                    {_, Value} -> Error#{code => iolist_to_binary(repr(Value))}
                end;
            _ ->
                Error
        end
    catch
        _:_ -> Error
    end;
project_code(_, Error) ->
    Error.

ordered(Reverse, Parent) ->
    Pairs = lists:foldl(
        fun({K, V}, Acc) ->
            lists:keystore(K, 1, Acc, {K, V})
        end,
        [],
        lists:reverse(Reverse)
    ),
    {{object, Pairs}, Parent}.

-doc false.
-spec json_repr(openai_request:json_value()) -> binary().
json_repr(Value) ->
    iolist_to_binary(repr(ordered_json(Value))).

ordered_json(Value) when is_map(Value) ->
    {object, [{K, ordered_json(V)} || {K, V} <- lists:sort(maps:to_list(Value))]};
ordered_json(Value) when is_list(Value) ->
    [ordered_json(V) || V <- Value];
ordered_json(Value) ->
    Value.

repr({object, Pairs}) ->
    [<<"{">>, lists:join(<<", ">>, [[repr(K), <<": ">>, repr(V)] || {K, V} <- Pairs]), <<"}">>];
repr(List) when is_list(List) ->
    [<<"[">>, lists:join(<<", ">>, [repr(V) || V <- List]), <<"]">>];
repr(true) ->
    <<"True">>;
repr(false) ->
    <<"False">>;
repr(null) ->
    <<"None">>;
repr(N) when is_integer(N) ->
    integer_to_binary(N);
repr(N) when is_float(N) ->
    openai_request:float_string(N);
repr(B) when is_binary(B) ->
    Quote =
        case {binary:match(B, <<"'">>), binary:match(B, <<"\"">>)} of
            {nomatch, _} -> $';
            {_, nomatch} -> $";
            _ -> $'
        end,
    [Quote, [repr_char(C, Quote) || <<C/utf8>> <= B], Quote].

repr_char(C, Q) when C =:= Q; C =:= $\\ ->
    [$\\, C];
repr_char(10, _) ->
    <<"\\n">>;
repr_char(13, _) ->
    <<"\\r">>;
repr_char(9, _) ->
    <<"\\t">>;
repr_char(32, _) ->
    <<" ">>;
repr_char(C, _) ->
    case re:run(<<C/utf8>>, <<"[\\p{C}\\p{Z}]">>, [unicode, {capture, none}]) of
        nomatch ->
            <<C/utf8>>;
        match ->
            {Prefix, Width} =
                case C of
                    _ when C =< 255 -> {<<"\\x">>, 2};
                    _ when C =< 65535 -> {<<"\\u">>, 4};
                    _ -> {<<"\\U">>, 8}
                end,
            Hex = string:lowercase(integer_to_binary(C, 16)),
            [Prefix, binary:copy(<<"0">>, Width - byte_size(Hex)), Hex]
    end.

status_kind(400) ->
    bad_request;
status_kind(401) ->
    authentication_error;
status_kind(403) ->
    permission_denied;
status_kind(404) ->
    not_found;
status_kind(409) ->
    conflict;
status_kind(422) ->
    unprocessable_entity;
status_kind(429) ->
    rate_limit;
status_kind(Status) when Status >= 500 ->
    internal_server_error;
status_kind(_) ->
    api_status_error.
