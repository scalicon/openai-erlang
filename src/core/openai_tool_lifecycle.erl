%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_tool_lifecycle).

-moduledoc false.

-export([new/3, enter/2, finish/3, close/2, dispatch/3, down/2, request_options/3, new_records/0]).

-export_type([handle/0, records/0]).

-opaque handle() :: #{client := openai:client(), ref := reference(), kind := atom()}.
-type entry() :: #{
    data := map(),
    kind := atom(),
    closed := boolean(),
    active := undefined | #{token := reference(), owner := pid(), monitor := reference()}
}.
-type records() :: #{
    entries := #{reference() => entry()}, monitors := #{reference() => reference()}
}.
-type failure() :: {error, openai:error()}.

-spec new_records() -> #{entries := #{}, monitors := #{}}.
new_records() ->
    #{entries => #{}, monitors => #{}}.

-spec new(openai:client(), atom(), map()) -> {ok, handle()} | failure().
new(Client, Kind, Data) when is_atom(Kind), is_map(Data) ->
    case call(Client, {new, Kind, Data}) of
        {ok, Ref} -> {ok, #{client => Client, ref => Ref, kind => Kind}};
        Error -> Error
    end;
new(_, _, _) ->
    failure(invalid_argument).

-spec enter(handle(), atom()) -> {ok, reference(), map()} | failure().
enter(#{client := Client, ref := Ref, kind := Kind}, Kind) when is_reference(Ref), is_atom(Kind) ->
    call(Client, {enter, Ref, Kind});
enter(_, _) ->
    failure(invalid_argument).

-spec finish(handle(), reference(), map()) -> ok | failure().
finish(#{client := Client, ref := Ref}, Token, Data) when is_reference(Ref), is_reference(Token) ->
    call(Client, {finish, Ref, Token, Data});
finish(_, _, _) ->
    failure(invalid_argument).

-spec close(handle(), atom()) -> {ok, #{status := closed | draining}} | failure().
close(#{client := Client, ref := Ref, kind := Kind}, Kind) when is_reference(Ref), is_atom(Kind) ->
    call(Client, {close, Ref, Kind});
close(_, _) ->
    failure(invalid_argument).

-spec call(openai:client(), term()) -> term().
call(Client, Request) ->
    case openai_client:http_target(Client) of
        {ok, Coordinator, Context, _} ->
            try
                gen_server:call(Coordinator, {tool_lifecycle, Context, Request}, infinity)
            catch
                exit:_ -> failure(closed)
            end;
        Error ->
            Error
    end.

%% Closed entries are removed. A well-shaped absent handle is stale/closed;
%% retaining a tombstone is unnecessary because it can never admit work.
-spec dispatch(term(), pid(), records()) -> {term(), records()}.
dispatch({new, Kind, Data}, _, #{entries := Entries} = Records) when is_atom(Kind), is_map(Data) ->
    Ref = make_ref(),
    {{ok, Ref}, Records#{
        entries := Entries#{
            Ref => #{data => Data, kind => Kind, closed => false, active => undefined}
        }
    }};
dispatch({enter, Ref, Kind}, Owner, #{entries := Entries, monitors := Monitors} = Records) ->
    case maps:find(Ref, Entries) of
        error ->
            {failure(closed), Records};
        {ok, #{kind := Kind, closed := true}} ->
            {failure(closed), Records};
        {ok, #{kind := Kind, active := Active}} when Active =/= undefined ->
            {failure(busy), Records};
        {ok, #{kind := Kind, data := Data} = Entry} ->
            Token = make_ref(),
            Monitor = monitor(process, Owner),
            Active = #{token => Token, owner => Owner, monitor => Monitor},
            {{ok, Token, Data}, Records#{
                entries := Entries#{Ref := Entry#{active := Active}},
                monitors := Monitors#{Monitor => Ref}
            }};
        _ ->
            {failure(invalid_argument), Records}
    end;
dispatch(
    {finish, Ref, Token, Data}, Owner, #{entries := Entries, monitors := Monitors} = Records
) when is_map(Data) ->
    case maps:find(Ref, Entries) of
        {ok, #{active := #{token := Token, owner := Owner, monitor := Monitor}} = Entry} ->
            demonitor(Monitor, [flush]),
            Kept =
                case maps:get(closed, Entry) of
                    true -> maps:remove(Ref, Entries);
                    false -> Entries#{Ref := Entry#{active := undefined, data := Data}}
                end,
            {ok, Records#{entries := Kept, monitors := maps:remove(Monitor, Monitors)}};
        _ ->
            {failure(invalid_argument), Records}
    end;
dispatch({close, Ref, Kind}, _, #{entries := Entries} = Records) ->
    case maps:find(Ref, Entries) of
        error ->
            {{ok, #{status => closed}}, Records};
        {ok, #{kind := Kind, active := undefined}} ->
            {{ok, #{status => closed}}, Records#{entries := maps:remove(Ref, Entries)}};
        {ok, #{kind := Kind} = Entry} ->
            {{ok, #{status => draining}}, Records#{
                entries := Entries#{Ref := Entry#{closed := true}}
            }};
        _ ->
            {failure(invalid_argument), Records}
    end;
dispatch(_, _, Records) ->
    {failure(invalid_argument), Records}.

-spec down(reference(), records()) -> records().
down(Monitor, #{entries := Entries, monitors := Monitors} = Records) ->
    case maps:take(Monitor, Monitors) of
        error -> Records;
        {Ref, Remaining} -> Records#{entries := maps:remove(Ref, Entries), monitors := Remaining}
    end.

-spec failure(invalid_argument | busy | closed) -> failure().
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Tool handle is unavailable for this operation">>}}.

%% Rotate only between logical steps, never between HTTP retries. Existing
%% ordered header merging decides whether an effective key exists at all.
-spec request_options(openai:client(), openai_request:resource_options(), non_neg_integer()) ->
    {ok, openai_request:resource_options()} | failure().
request_options(_, Options, 0) ->
    {ok, Options};
request_options(Client, Options, _) ->
    case openai_client:config(Client) of
        {ok, Config} ->
            Extra =
                case maps:get(extra_headers, Options, null) of
                    null -> [];
                    undefined -> [];
                    Values -> Values
                end,
            case openai_request:merge_headers([maps:get(default_headers, Config, []), Extra]) of
                {ok, Headers} ->
                    case proplists:is_defined(<<"idempotency-key">>, Headers) of
                        false ->
                            {ok, Options};
                        true ->
                            Key =
                                <<"stainless-erlang-retry-",
                                    (binary:encode_hex(crypto:strong_rand_bytes(16), lowercase))/binary>>,
                            Clean = [
                                {Name, Value}
                             || {Name, Value} <- Extra,
                                string:lowercase(Name) =/= <<"idempotency-key">>
                            ],
                            {ok, Options#{extra_headers => Clean ++ [{<<"Idempotency-Key">>, Key}]}}
                    end;
                _ ->
                    failure(invalid_argument)
            end;
        Error ->
            Error
    end.
