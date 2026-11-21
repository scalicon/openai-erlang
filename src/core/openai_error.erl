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

-export([from_http/1]).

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
    request_id => binary()
}.

-doc """
Internal adapter, used by the response layer, not a network operation.
A raw 401 becomes an authentication_error value. The caller supplies a non-2xx
result; this internal function does not perform success decoding.
""".
-spec from_http(http()) -> openai:error().
from_http(#{status := Status, headers := Headers, body := Raw}) ->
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
        raw_body => Raw
    },
    WithId =
        case request_id(Headers) of
            undefined -> Error;
            Id -> Error#{request_id => Id}
        end,
    fields(Body, WithId).

decode(Raw) ->
    %% Python response.text.strip() precedes JSON parsing. Keep raw_body intact.
    Text =
        try
            string:trim(
                Raw,
                both,
                [9, 10, 11, 12, 13, 28, 29, 30, 31, 32, 133, 160, 5760] ++
                    lists:seq(8192, 8202) ++ [8232, 8233, 8239, 8287, 12288]
            )
        catch
            error:_ -> Raw
        end,
    try
        json:decode(Text)
    catch
        error:_ -> Text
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
code(true, Error) ->
    Error#{code => <<"True">>};
code(false, Error) ->
    Error#{code => <<"False">>};
code(_, Error) ->
    %% Arbitrary Python str(object) coercion is outside this typed subset.
    Error#{kind := invalid_response, message := <<"Unsupported API error code value">>}.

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
