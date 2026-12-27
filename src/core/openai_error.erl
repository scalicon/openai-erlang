%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_error).

-moduledoc """
Pure HTTP error classification above the raw transport. Diagnostics never append
response bodies or headers. body retains the selected API error payload;
raw_body retains the original bytes as an Erlang extension. code preserves JSON
values without string projection; a missing code field remains absent.
""".

-export([from_http/1, json_repr/1]).

-export_type([api_kind/0, http/0]).

-doc "Public failure category selected from the HTTP status.".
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
-doc "Error containing the service response and available request metadata.".
-type http() :: #{
    call_summary => map(),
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
    fields(Body, WithId).

%% Decode a service failure while retaining the original error context.
-spec decode(binary()) -> openai_request:json_value().
decode(Raw) ->
    Text = trim(Raw),
    try
        json:decode(Text)
    catch
        error:_ -> Text
    end.

%% Remove surrounding whitespace from the error text.
-spec trim(binary()) -> binary().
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

%% Find the request identifier in the response headers.
-spec request_id(openai_http:headers()) -> binary() | undefined.
request_id(Headers) ->
    case [Value || {Key, Value} <- Headers, string:lowercase(Key) =:= <<"x-request-id">>] of
        [] -> undefined;
        Values -> iolist_to_binary(lists:join(<<", ">>, Values))
    end.

%% Extract structured API error fields when present.
-spec fields(openai_request:json_value(), openai:error()) -> openai:error().
fields(Body, Error) when is_map(Body) ->
    lists:foldl(
        fun({Wire, Name}, Acc) ->
            case maps:find(Wire, Body) of
                error -> Acc;
                {ok, Value} -> Acc#{Name => Value}
            end
        end,
        Error,
        [{<<"type">>, type}, {<<"param">>, param}, {<<"code">>, code}]
    );
fields(_, Error) ->
    Error.

%% Render a JSON value for the error message.
-doc false.
-spec json_repr(openai_request:json_value()) -> binary().
json_repr(Value) ->
    iolist_to_binary(repr(ordered_json(Value))).

%% Preserve object field order when rendering an error.
-spec ordered_json(openai_request:json_value()) -> term().
ordered_json(Value) when is_map(Value) ->
    {object, [
        {Key, ordered_json(FieldValue)}
     || {Key, FieldValue} <- lists:sort(maps:to_list(Value))
    ]};
ordered_json(Value) when is_list(Value) ->
    [ordered_json(Element) || Element <- Value];
ordered_json(Value) ->
    Value.

%% Format a decoded value for inclusion in an API error.
-spec repr(openai_request:json_value() | {object, [{binary(), term()}]}) -> iodata().
repr({object, Pairs}) ->
    [
        <<"{">>,
        lists:join(<<", ">>, [[repr(Key), <<": ">>, repr(Value)] || {Key, Value} <- Pairs]),
        <<"}">>
    ];
repr(List) when is_list(List) ->
    [<<"[">>, lists:join(<<", ">>, [repr(Value) || Value <- List]), <<"]">>];
repr(true) ->
    <<"True">>;
repr(false) ->
    <<"False">>;
repr(null) ->
    <<"None">>;
repr(Number) when is_integer(Number) ->
    integer_to_binary(Number);
repr(Number) when is_float(Number) ->
    openai_request:float_string(Number);
repr(Bytes) when is_binary(Bytes) ->
    Quote =
        case {binary:match(Bytes, <<"'">>), binary:match(Bytes, <<"\"">>)} of
            {nomatch, _} -> $';
            {_, nomatch} -> $";
            _ -> $'
        end,
    [Quote, [repr_char(Codepoint, Quote) || <<Codepoint/utf8>> <= Bytes], Quote].

%% Escape one character in the selected quoting style.
-spec repr_char(integer(), 34 | 39) -> binary() | [binary() | 34 | 39 | 92, ...].
repr_char(Codepoint, Quote) when Codepoint =:= Quote; Codepoint =:= $\\ ->
    [$\\, Codepoint];
repr_char(10, _) ->
    <<"\\n">>;
repr_char(13, _) ->
    <<"\\r">>;
repr_char(9, _) ->
    <<"\\t">>;
repr_char(32, _) ->
    <<" ">>;
repr_char(Codepoint, _) ->
    case re:run(<<Codepoint/utf8>>, <<"[\\p{C}\\p{Z}]">>, [unicode, {capture, none}]) of
        nomatch ->
            <<Codepoint/utf8>>;
        match ->
            {Prefix, Width} =
                case Codepoint of
                    _ when Codepoint =< 255 -> {<<"\\x">>, 2};
                    _ when Codepoint =< 65535 -> {<<"\\u">>, 4};
                    _ -> {<<"\\U">>, 8}
                end,
            Hex = string:lowercase(integer_to_binary(Codepoint, 16)),
            [Prefix, binary:copy(<<"0">>, Width - byte_size(Hex)), Hex]
    end.

%% Map the HTTP status to the public error category.
-spec status_kind(pos_integer()) -> atom().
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
