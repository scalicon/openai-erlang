%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_protocol_event).

-moduledoc false.

-export([send/6]).

-spec send(
    openai_ws:connection(),
    openai_ws_event_schema:namespace(),
    binary(),
    map(),
    [atom()],
    [atom()]
) -> ok | {error, openai:error()}.
send(Connection, Namespace, Type, Params, Names, Required) ->
    case openai_request:resource_params(Params, Names) of
        {ok, Canonical} ->
            case
                lists:all(
                    fun(Name) ->
                        case maps:find(atom_to_binary(Name), Canonical) of
                            error -> false;
                            {ok, Value} -> Value =/= omit andalso Value =/= undefined
                        end
                    end,
                    Required
                )
            of
                true ->
                    openai_protocol_connection:send(Connection, Namespace, Canonical#{
                        <<"type">> => Type
                    });
                false ->
                    invalid()
            end;
        Error ->
            Error
    end.

invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid protocol event arguments">>}}.
