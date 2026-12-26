%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_ws_session).

-moduledoc "Opt-in routed Responses WebSocket session inside the existing Connection owner; explicit application budgets, no extra reader process or socket.".

-export([new/2, lane/1, lane/2, close/1]).

-export_type([session/0, options/0]).

-doc "Owner of shared Responses lanes and their transport lifecycle.".
-opaque session() :: #{
    '$openai_responses_ws_session' := reference(),
    connection := openai_ws:connection(),
    default := reference()
}.

-doc "Session routing and event buffering controls.".
-type options() :: #{
    limits := openai_responses_ws_router:limits(), isolate_lane_overflow => boolean()
}.

-doc "Claim an open stable Responses Connection exactly once. Requires all five positive buffer limits; max_response_bytes defaults null, isolate_lane_overflow false. Owns connection close.".
-spec new(openai_responses_connection:connection(), options()) ->
    {ok, session()} | {error, openai:error()}.
new(Connection, Options) ->
    case openai_ws:protocol_call(Connection, responses, {responses_claim, Options}) of
        {ok, Ref, Default} ->
            {ok, #{
                '$openai_responses_ws_session' => Ref, connection => Connection, default => Default
            }};
        Error ->
            Error
    end.

-doc "Return the already registered default lane, without another reservation or request.".
-spec lane(session()) -> {ok, openai_responses_ws_lane:lane()} | {error, openai:error()}.
lane(#{'$openai_responses_ws_session' := Ref, connection := Connection, default := Token}) ->
    {ok, openai_responses_ws_lane:value(Connection, Ref, Token, null)};
lane(_) ->
    invalid().

-doc "Reserve a unique stream ID and its capacity until recovery. IDs are null or 1–256 ASCII letters/digits/_.-; the initial default null ID is already registered.".
-spec lane(session(), null | binary()) ->
    {ok, openai_responses_ws_lane:lane()} | {error, openai:error()}.
lane(#{'$openai_responses_ws_session' := Ref, connection := Connection}, Stream) ->
    case openai_ws:protocol_call(Connection, responses, {responses, Ref, {lane, Stream}}) of
        {ok, Token} -> {ok, openai_responses_ws_lane:value(Connection, Ref, Token, Stream)};
        Error -> Error
    end;
lane(_, _) ->
    invalid().

-doc "Close the claimed physical Connection and confirm I/O cleanup; lane close only detaches. Returned Response values remain immutable and usable.".
-spec close(session()) -> ok | {error, openai:error()}.
close(#{'$openai_responses_ws_session' := Ref, connection := Connection}) when is_reference(Ref) ->
    openai_ws:close_session(Connection, Ref);
close(_) ->
    invalid().

%% Reject an invalid session handle or operation.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:280>>}}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid Responses WebSocket session">>}}.
