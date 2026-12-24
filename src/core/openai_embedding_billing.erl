%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_embedding_billing).

-moduledoc """
Owner-local billing pauses for one embedding model. The application verifies routing
aliases, confirms uncertain denials and requeues jobs. No balance queries or retries.
Closing the pool never closes a borrowed Client.
""".

-export([new/1, bind/3, snapshot/1, create/2, confirm_issue/2, confirm_change/2, close/1]).

-ifdef(TEST).
-export([bind/4]).
-endif.

-export_type([pool/0, worker/0]).

-opaque pool() :: {billing, ets:tid(), reference()}.

-opaque worker() ::
    {billing_worker, pool(), tuple(), reference(), fun(() -> {openai:client(), binary()})}.

-spec new(binary()) -> {ok, pool()} | {error, map()}.
new(Model) when is_binary(Model), Model =/= <<>> ->
    Table = ets:new(?MODULE, [private]),
    Key = make_ref(),
    true = ets:insert(Table, {Key, Model}),
    {ok, {billing, Table, Key}};
new(_) ->
    invalid().

-spec close(pool()) -> ok | {error, map()}.
close(Pool) ->
    with_pool(Pool, fun(Table, _) ->
        true = ets:delete(Table),
        ok
    end).

with_pool({billing, Table, Key}, Fun) when is_reference(Key) ->
    case ets:info(Table, owner) of
        Owner when Owner =:= self() ->
            case ets:lookup(Table, Key) of
                [{Key, Model}] when is_binary(Model) -> Fun(Table, Model);
                _ -> invalid()
            end;
        _ ->
            invalid()
    end;
with_pool(_, _) ->
    invalid().

-spec bind(pool(), openai:client(), map()) -> {ok, worker()} | {error, map()}.
bind(Pool, Client, Options) ->
    bind(Pool, Client, Options, [<<"https://api.openai.com/v1">>, <<"https://api.openai.com/v1/">>]).

bind(Pool, Client, #{key_alias := Alias} = Options, Endpoints) ->
    with_pool(Pool, fun(Table, _) ->
        case openai_client:config(Client) of
            {ok,
                #{
                    api_key := Key,
                    organization := Org,
                    project := Project,
                    follow_redirects := false,
                    base_url := URL
                } = Config} when is_binary(Key), Key =/= <<>> ->
                Funding = maps:get(verified_funding_source, Options, undefined),
                Name = maps:get(verified_organization_name, Options, undefined),
                Valid =
                    lists:member(URL, Endpoints) andalso
                        maps:keys(Options) --
                            [key_alias, verified_funding_source, verified_organization_name] =:= [] andalso
                        lists:all(fun(Value) -> valid_alias(Value, Key) end, [Org, Project, Alias]) andalso
                        lists:all(
                            fun(Value) -> Value =:= undefined orelse valid_alias(Value, Key) end, [
                                Funding, Name
                            ]
                        ) andalso
                        lists:all(fun(K) -> maps:get(K, Config, null) =:= null end, [
                            provider, workload_identity, http_client
                        ]) andalso
                        maps:get(default_headers, Config, []) =:= [] andalso
                        maps:get(event_hooks, Config, #{}) =:= #{},
                case Valid of
                    false ->
                        invalid();
                    true ->
                        Paths = #{
                            key => {key, Org, Project, Alias},
                            project => {project, Org, Project},
                            organization => {organization, Org}
                        },
                        All =
                            case Funding of
                                undefined -> Paths;
                                _ -> Paths#{funding => {funding, Org, Funding}}
                            end,
                        register_binding(Pool, Table, Client, Key, All, Name)
                end;
            _ ->
                invalid()
        end
    end);
bind(_, _, _, _) ->
    invalid().

valid_alias(Value, Key) when is_binary(Value), Value =/= <<>>, Value =/= Key ->
    case unicode:characters_to_list(Value) of
        List when is_list(List) ->
            string:trim(List) =:= List andalso io_lib:printable_unicode_list(List) andalso
                lists:all(fun(C) -> C >= 32 andalso C =/= 127 end, List);
        _ ->
            false
    end;
valid_alias(_, _) ->
    false.

register_binding(Pool, Table, Client, Key, #{key := Path} = Paths, Name) ->
    Fingerprint = crypto:hash(sha256, Key),
    case ets:lookup(Table, {binding, Path}) of
        [{_, Other, _, _, _}] when Other =/= Fingerprint -> invalid();
        Previous ->
            Binding =
                case Previous of
                    [{_, _, Current, Paths, Name}] ->
                        Current;
                    _ ->
                        make_ref()
                end,
            %% Keep the borrowed Client (including private overrides) out of ETS
            %% and out of the printed handle. Each worker owns its confirmation key.
            Secret = crypto:strong_rand_bytes(32),
            Borrow = fun() -> {Client, Secret} end,
            true = ets:insert(Table, {{binding, Path}, Fingerprint, Binding, Paths, Name}),
            maps:foreach(
                fun(Kind, P) ->
                    _ = ets:insert_new(
                        Table,
                        {P, #{kind => Kind, token => make_ref(), code => null, probed => false}}
                    ),
                    ok
                end,
                Paths
            ),
            {ok, {billing_worker, Pool, Path, Binding, Borrow}}
    end.

with_worker({billing_worker, Pool, Path, Binding, Borrow}, Fun) when is_function(Borrow, 0) ->
    with_pool(Pool, fun(Table, Model) ->
        case ets:lookup(Table, {binding, Path}) of
            [{_, _, Binding, Paths, Name}] ->
                {Client, _} = Borrow(),
                States = maps:map(fun(_, P) -> ets:lookup_element(Table, P, 2) end, Paths),
                Fun(Table, Model, Client, Paths, Name, States);
            _ ->
                invalid()
        end
    end);
with_worker(_, _) ->
    invalid().

-spec snapshot(worker()) -> {ok, map()} | {error, map()}.
snapshot(Worker) ->
    with_worker(Worker, fun(_, _, _, _, _, States) -> {ok, States} end).

-spec confirm_issue(worker(), map()) -> {ok, map()} | {error, map()}.
confirm_issue(
    Worker,
    #{confirmation := Token, state := #{kind := Kind} = State, code := Code} = Issue
) when is_binary(Code), is_binary(Token) ->
    with_worker(Worker, fun(Table, _, _, Paths, _, States) ->
        case
            maps:get(Kind, States, undefined) =:= State andalso
                maps:keys(Issue) -- [confirmation, state, code, error] =:= [] andalso
                scope(Code) =:= Kind andalso confirmation(Worker, State, Code) =:= Token
        of
            true ->
                change(Table, Paths, State, Code);
            _ ->
                invalid()
        end
    end);
confirm_issue(_, _) ->
    invalid().

-spec confirm_change(worker(), map()) -> {ok, map()} | {error, map()}.
confirm_change(Worker, Before) ->
    with_worker(Worker, fun(Table, _, _, Paths, _, _) -> change(Table, Paths, Before, null) end).

change(Table, Paths, #{kind := Kind, code := Previous} = Before, Code) when
    is_map_key(Kind, Paths)
->
    Path = maps:get(Kind, Paths),
    case ets:lookup(Table, Path) of
        [{_, Before}] ->
            Next = Before#{
                token := make_ref(), code := Code, probed := Code =/= null andalso Previous =/= null
            },
            true = ets:insert(Table, {Path, Next}),
            {ok, Next};
        _ ->
            invalid()
    end;
change(_, _, _, _) ->
    invalid().

-spec create(worker(), map()) -> openai:result() | {paused, map()}.
create(Worker, #{input := Input, timeout_ms := Timeout} = Params) when
    is_integer(Timeout),
    Timeout > 0,
    ((is_binary(Input) andalso Input =/= <<>>) orelse (is_list(Input) andalso Input =/= []))
->
    with_worker(Worker, fun(Table, Model, Client, Paths, Name, States) ->
        Probe = maps:get(probe, Params, null),
        Paused = [S || #{code := Code} = S <- maps:values(States), Code =/= null],
        case
            maps:keys(Params) -- [input, timeout_ms, probe, user, dimensions] =:= [] andalso
                (Probe =:= null orelse lists:member(Probe, Paused))
        of
            false ->
                invalid();
            true ->
                case [S || S <- Paused, S =/= Probe orelse maps:get(probed, S)] of
                    [S | _] ->
                        {paused, #{state => S, code => maps:get(code, S), error => null}};
                    [] ->
                        Dispatch =
                            case Probe of
                                null ->
                                    States;
                                #{kind := Kind} ->
                                    {ok, Claim} = change(
                                        Table, Paths, Probe, maps:get(code, Probe)
                                    ),
                                    States#{Kind := Claim}
                            end,
                        Body = (maps:with([input, user, dimensions], Params))#{
                            model => Model, encoding_format => <<"float">>
                        },
                        Result = openai_embeddings:create(Client, Body, #{
                            max_retries => 0, total_timeout_ms => Timeout
                        }),
                        settle(Result, Worker, Table, Paths, Name, Dispatch, Probe, Body)
                end
        end
    end);
create(_, _) ->
    invalid().

settle({ok, R} = Result, _, Table, Paths, Name, States, #{kind := Kind}, Body) ->
    Data = openai_response:source_data(R),
    Count =
        case maps:get(input, Body) of
            [First | _] = Inputs when not is_integer(First) -> length(Inputs);
            _ -> 1
        end,
    case complete(Data, Count, maps:get(dimensions, Body, undefined)) of
        false ->
            {error, #{kind => invalid_response, message => <<"Incomplete embedding probe">>}};
        true ->
            #{headers := Headers} = openai_response:metadata(R),
            _ =
                case
                    matches(Headers, Paths, Name) andalso maps:get(<<"error">>, Data, null) =:= null
                of
                    true -> _ = change(Table, Paths, maps:get(Kind, States), null);
                    false -> ok
                end,
            Result
    end;
settle(
    {error, #{status := 429, headers := Headers, raw_body := Bytes} = Error} = Result,
    Worker,
    Table,
    Paths,
    Name,
    States,
    Probe,
    _
) ->
    Payload =
        try
            json:decode(Bytes)
        catch
            error:_ -> null
        end,
    case Payload of
        #{<<"error">> := #{<<"code">> := Code} = Detail} ->
            Kind = scope(Code),
            Expected =
                case Code of
                    <<"billing_not_active">> -> Code;
                    _ -> <<"insufficient_quota">>
                end,
            Valid =
                maps:is_key(Kind, States) andalso matches(Headers, Paths, Name) andalso
                    lists:member(maps:get(<<"type">>, Detail, null), [null, Expected]) andalso
                    maps:get(<<"data">>, Payload, null) =:= null andalso
                    maps:get(<<"usage">>, Payload, null) =:= null andalso
                    values(<<"retry-after">>, Headers) =:= [] andalso
                    values(<<"retry-after-ms">>, Headers) =:= [],
            case {Valid, values(<<"x-should-retry">>, Headers), Probe} of
                {true, [<<"false">>], _} ->
                    case change(Table, Paths, maps:get(Kind, States), Code) of
                        {ok, Next} -> {paused, #{state => Next, code => Code, error => Error}};
                        _ -> Result
                    end;
                {true, [], #{kind := Kind}} ->
                    Result;
                {true, [], _} ->
                    State = maps:get(Kind, States),
                    {paused, #{
                        confirmation => confirmation(Worker, State, Code),
                        state => State,
                        code => Code,
                        error => Error
                    }};
                _ ->
                    Result
            end;
        _ ->
            Result
    end;
settle(Result, _, _, _, _, _, _, _) ->
    Result.

%% A proof is valid only for the issuing worker and the current scope
%% generation. Neither discarded issues nor workers need a pool entry.
confirmation({billing_worker, _, _, _, Borrow}, #{token := Generation}, Code) ->
    {_, Secret} = Borrow(),
    crypto:mac(hmac, sha256, Secret, term_to_binary({Generation, Code})).

scope(<<"credit_balance_exhausted">>) -> funding;
scope(<<"billing_not_active">>) -> funding;
scope(<<"organization_spend_limit_exceeded">>) -> organization;
scope(<<"project_spend_limit_exceeded">>) -> project;
scope(<<"api_key_spend_limit_exceeded">>) -> key;
scope(_) -> unknown.

values(Key, Headers) -> [V || {K, V} <- Headers, string:lowercase(K) =:= Key].

matches(Headers, #{project := {project, Org, Project}}, Name) ->
    Projects = values(<<"openai-project">>, Headers),
    Organizations = values(<<"openai-organization">>, Headers),
    lists:member(Projects, [[], [Project]]) andalso
        (lists:member(Organizations, [[], [Org]]) orelse
            (Projects =:= [Project] andalso Organizations =:= [Name])).

complete(#{<<"data">> := [#{<<"embedding">> := First} | _] = Rows}, Count, Dimensions) when
    is_list(First), First =/= [], length(Rows) =:= Count
->
    Width =
        case Dimensions of
            undefined -> length(First);
            _ -> Dimensions
        end,
    Indices = [
        I
     || #{<<"index">> := I, <<"embedding">> := Vector} <- Rows,
        is_integer(I),
        is_list(Vector),
        length(Vector) =:= Width,
        lists:all(fun is_number/1, Vector)
    ],
    lists:sort(Indices) =:= lists:seq(0, Count - 1);
complete(_, _, _) ->
    false.

invalid() -> {error, #{kind => invalid_argument, message => <<"Invalid embedding billing scope">>}}.
