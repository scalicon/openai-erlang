%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_admin_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    construction/1,
    security_vectors/1,
    resource_isolation/1,
    validation/1,
    undefined_inheritance/1,
    diagnostics/1,
    status_errors/1,
    concurrent_isolation/1,
    redirect_isolation/1
]).

suite() ->
    [{timetrap, {seconds, 60}}].

all() ->
    [
        construction,
        security_vectors,
        resource_isolation,
        validation,
        undefined_inheritance,
        diagnostics,
        status_errors,
        concurrent_isolation,
        redirect_isolation
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

construction(Config) ->
    with_env(fun() ->
        Cases = maps:get(<<"construction">>, reference(Config)),
        lists:foreach(
            fun(Case) ->
                unset("OPENAI_ADMIN_KEY"),
                put_env("OPENAI_ADMIN_KEY", maps:get(<<"env">>, Case, null)),
                API = maps:get(<<"api">>, Case),
                O = #{admin_api_key => maps:get(<<"admin">>, Case), trust_env => false},
                Options =
                    case API of
                        null -> O;
                        _ -> O#{api_key => API}
                    end,
                E = maps:get(<<"expected">>, Case),
                case openai:new(Options) of
                    {error, #{kind := missing_credentials}} ->
                        ?assertEqual(<<"missing_credentials">>, maps:get(<<"error">>, E));
                    {ok, C} ->
                        try
                            {ok, Cfg} = openai_client:config(C),
                            ?assert(maps:get(admin_api_key, Cfg) =:= maps:get(<<"admin">>, E)),
                            put_env(
                                "OPENAI_ADMIN_KEY",
                                maps:get(
                                    <<"later_env">>,
                                    Case,
                                    maps:get(<<"env">>, Case, null)
                                )
                            ),
                            case
                                maps:is_key(<<"copy">>, Case) orelse
                                    maps:get(<<"copy_absent">>, Case, false)
                            of
                                true ->
                                    Override =
                                        case maps:find(<<"copy">>, Case) of
                                            {ok, V} -> #{admin_api_key => V};
                                            error -> #{}
                                        end,
                                    {ok, D} = openai:copy(C, Override),
                                    {ok, DCfg} = openai_client:config(D),
                                    ?assert(
                                        maps:get(admin_api_key, DCfg) =:=
                                            maps:get(<<"copy_admin">>, E)
                                    ),
                                    {ok, Original} = openai_client:config(C),
                                    ?assert(
                                        maps:get(admin_api_key, Original) =:=
                                            maps:get(<<"admin">>, E)
                                    ),
                                    ok = openai:close(D),
                                    ?assert(openai:is_closed(C));
                                false ->
                                    ok
                            end
                        after
                            ok = openai:close(C)
                        end
                end
            end,
            Cases
        )
    end).

security_vectors(Config) ->
    with_env(fun() ->
        lists:foreach(
            fun(Case) ->
                try
                    security_case(Case)
                catch
                    _:_ -> error({admin_security_case, maps:get(<<"name">>, Case)})
                end
            end,
            maps:get(<<"cases">>, reference(Config))
        )
    end).

security_case(Case) ->
    Expected = maps:get(<<"expected">>, Case),
    Requests = maps:get(<<"requests">>, Expected),
    Steps =
        case maps:get(<<"retry">>, Case, false) of
            true -> [step(500), step(200)];
            false -> [step(200) || _ <- Requests]
        end,
    Parent = self(),
    Token = make_ref(),
    API = maps:get(<<"api">>, Case),
    Provider = fun() ->
        %% The worker is per attempt: the observer sends the next count explicitly.
        Parent ! {provider, Token, self()},
        receive
            {callback_number, Number} ->
                case API of
                    <<"provider_raise">> -> error(<<"fake-private-reason">>);
                    <<"provider_empty">> -> <<>>;
                    _ -> <<"callback-", (integer_to_binary(Number))/binary>>
                end
        after 2000 -> error(callback_test_sync)
        end
    end,
    %% Forward provider numbering without blocking the fixture or driver.
    %% Use a caller process only when a callback is actually expected.
    Key =
        case API of
            <<"provider", _/binary>> -> Provider;
            _ -> API
        end,
    Base = #{
        admin_api_key => maps:get(<<"admin">>, Case),
        default_headers => pairs(maps:get(<<"defaults">>, Case, []))
    },
    Options =
        case Key of
            null -> Base;
            _ -> Base#{api_key => Key}
        end,
    with_server(Steps, Options, fun(C) ->
        O0 =
            case maps:find(<<"security">>, Case) of
                error -> #{};
                {ok, S} -> #{security => security(S)}
            end,
        O = O0#{
            response_mode => json,
            headers => pairs(maps:get(<<"headers">>, Case, [])),
            max_retries =>
                case maps:get(<<"retry">>, Case, false) of
                    true -> 1;
                    false -> 0
                end
        },
        {Pid, M} = spawn_monitor(fun() ->
            Parent ! {request_result, Token, openai:get(C, <<"/probe">>, O)}
        end),
        {Result, Calls} = await_result(Token, 0),
        down(M, Pid),
        ?assertEqual(maps:get(<<"callback_calls">>, Expected), Calls),
        case maps:get(<<"error_class">>, Expected) of
            null ->
                ?assertMatch({ok, #{<<"ok">> := true}}, Result);
            <<"TypeError">> ->
                ?assertMatch({error, #{kind := missing_credentials}}, Result);
            <<"RuntimeError">> ->
                ?assertMatch({error, #{kind := credential_provider_failed}}, Result)
        end,
        lists:foreach(
            fun(E) ->
                I = observed(),
                A = maps:get(authorization, I, undefined),
                Wire =
                    case maps:get(<<"authorization">>, E) of
                        null -> undefined;
                        V -> string:trim(V)
                    end,
                %% Cowboy trims HTTP optional whitespace, including empty Bearer trailing SP.
                ?assert(A =:= Wire),
                ?assertEqual(<<"GET">>, maps:get(method, I))
            end,
            Requests
        ),
        no_request()
    end).

await_result(Token, Calls) ->
    receive
        {provider, Token, Worker} ->
            Worker ! {callback_number, Calls + 1},
            await_result(Token, Calls + 1);
        {request_result, Token, Result} ->
            {Result, Calls}
    after 10000 -> error(request_test_timeout)
    end.

resource_isolation(_) ->
    with_env(fun() ->
        Parent = self(),
        Provider = fun() ->
            Parent ! bearer_called,
            <<"regular">>
        end,
        with_server([], #{admin_api_key => <<"admin">>}, fun(C) ->
            Calls = [
                fun() ->
                    openai_responses:create(C, #{})
                end,
                fun() ->
                    openai_responses:retrieve(C, <<"id">>)
                end,
                fun() ->
                    openai_responses:delete(C, <<"id">>)
                end,
                fun() ->
                    openai_responses:cancel(C, <<"id">>)
                end,
                fun() ->
                    openai_responses:compact(C, #{model => <<"m">>})
                end,
                fun() ->
                    openai_responses_input_tokens:count(C, #{})
                end
            ],
            lists:foreach(
                fun(Call) ->
                    ?assertMatch({error, #{kind := missing_credentials}}, Call())
                end,
                Calls
            ),
            no_request()
        end),
        Body = <<"{\"id\":\"resp_fake\",\"output\":[]}">>,
        with_routes(
            #{
                <<"/v1/responses">> => [
                    #{response => #{status => 200, body => Body, headers => #{}}}
                ]
            },
            #{api_key => Provider, admin_api_key => <<"admin">>},
            fun(C) ->
                {ok, _} = openai_responses:create(C, #{}),
                receive
                    bearer_called -> ok
                after 1000 -> error(no_bearer_callback)
                end,
                ?assert(maps:get(authorization, observed()) =:= <<"Bearer regular">>)
            end
        )
    end).

validation(_) ->
    with_env(fun() ->
        {ok, C} = openai:new(#{
            api_key => <<"regular">>, admin_api_key => <<"admin">>, trust_env => false
        }),
        try
            lists:foreach(
                fun(V) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}}, openai:new(#{admin_api_key => V})
                    ),
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:with_options(C, #{admin_api_key => V})
                    )
                end,
                [
                    omit,
                    42,
                    fun() ->
                        <<"not-supported">>
                    end,
                    <<"fake\nprivate">>
                ]
            ),
            Invalid = json:decode(<<"[[],null,42,\"bad\",{\"other\":true},{\"bearer_auth\":1}]">>),
            lists:foreach(
                fun(V) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:get(C, <<"/probe">>, #{response_mode => json, security => V})
                    )
                end,
                Invalid
            )
        after
            ok = openai:close(C)
        end
    end).

undefined_inheritance(_) ->
    with_env(fun() ->
        put_env("OPENAI_ADMIN_KEY", <<"first">>),
        {ok, C} = openai:new(#{admin_api_key => undefined, trust_env => false}),
        try
            put_env("OPENAI_ADMIN_KEY", <<"later">>),
            {ok, D} = openai:with_options(C, #{admin_api_key => undefined}),
            {ok, N} = openai:new(#{admin_api_key => null, trust_env => false}),
            try
                {ok, DCfg} = openai_client:config(D),
                {ok, NCfg} = openai_client:config(N),
                ?assert(maps:get(admin_api_key, DCfg) =:= <<"first">>),
                ?assert(maps:get(admin_api_key, NCfg) =:= <<"later">>),
                put_env("OPENAI_ADMIN_KEY", <<"invalid\nprivate">>),
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai:new(#{api_key => <<"regular">>, trust_env => false})
                ),
                {ok, Inherited} = openai:with_options(C, #{}),
                {ok, ICfg} = openai_client:config(Inherited),
                ?assert(maps:get(admin_api_key, ICfg) =:= <<"first">>),
                {ok, Explicit} = openai:new(#{admin_api_key => <<"explicit">>, trust_env => false}),
                ok = openai:close(Explicit),
                put_env("OPENAI_API_KEY", <<>>),
                {ok, AdminOnly} = openai:new(#{admin_api_key => <<"explicit">>, trust_env => false}),
                try
                    {ok, ACfg} = openai_client:config(AdminOnly),
                    ?assertEqual(<<>>, maps:get(api_key, ACfg))
                after
                    ok = openai:close(AdminOnly)
                end
            after
                ok = openai:close(N)
            end
        after
            ok = openai:close(C)
        end
    end).

diagnostics(_) ->
    with_env(fun() ->
        Before = children(),
        {ok, C} = openai:new(#{
            api_key => <<"fake-regular-private">>,
            admin_api_key => <<"fake-admin-private">>,
            trust_env => false
        }),
        [Pid] = children() -- Before,
        try
            Status = term_to_binary(sys:get_status(Pid)),
            ?assertEqual(nomatch, binary:match(Status, <<"fake-admin-private">>)),
            ?assertEqual(nomatch, binary:match(Status, <<"fake-regular-private">>))
        after
            ok = openai:close(C)
        end
    end).

status_errors(_) ->
    with_env(fun() ->
        Err = <<"{\"error\":{\"message\":\"fake rejection\"}}">>,
        with_routes(
            #{<<"/v1/probe">> => [#{response => #{status => 401, body => Err, headers => #{}}}]},
            #{admin_api_key => <<"admin">>},
            fun(C) ->
                ?assertMatch(
                    {error, #{kind := authentication_error, raw_body := Err}},
                    openai:get(C, <<"/probe">>, #{
                        security => #{admin_api_key_auth => true}, response_mode => json
                    })
                ),
                _ = observed()
            end
        )
    end).

concurrent_isolation(_) ->
    with_env(fun() ->
        with_server(
            [step(200), step(200)], #{api_key => <<"regular">>, admin_api_key => <<"base">>}, fun(
                C
            ) ->
                {ok, D} = openai:with_options(C, #{admin_api_key => <<"derived">>}),
                Parent = self(),
                Workers = [
                    spawn_monitor(fun() ->
                        Parent !
                            {done, self(),
                                openai:get(Client, <<"/probe">>, #{
                                    security => #{admin_api_key_auth => true}, response_mode => json
                                })}
                    end)
                 || Client <- [C, D]
                ],
                lists:foreach(
                    fun({P, M}) ->
                        receive
                            {done, P, R} -> ?assertMatch({ok, _}, R)
                        after 5000 -> error(concurrent_timeout)
                        end,
                        down(M, P)
                    end,
                    Workers
                ),
                Auths = lists:sort([
                    maps:get(authorization, observed()), maps:get(authorization, observed())
                ]),
                ?assert(Auths =:= [<<"Bearer base">>, <<"Bearer derived">>]),
                ok = openai:close(D),
                ?assert(openai:is_closed(C))
            end
        )
    end).

redirect_isolation(_) ->
    with_env(fun() ->
        A = openai_https_fixture:start(#{observer => self(), routes => #{}}),
        try
            Back = <<(maps:get(url, A))/binary, "v1/back">>,
            BackStep = #{
                response => #{
                    status => 302,
                    body => <<>>,
                    headers => #{<<"location">> => Back}
                }
            },
            B = openai_https_fixture:start(#{
                observer => self(), routes => #{<<"/go">> => [BackStep]}
            }),
            try
                Go = <<(maps:get(url, B))/binary, "go">>,
                Routes = #{
                    <<"/v1/start">> => [
                        #{
                            response => #{
                                status => 302,
                                body => <<>>,
                                headers => #{<<"location">> => Go}
                            }
                        }
                    ],
                    <<"/v1/back">> => [step(200)]
                },
                _ = sys:replace_state(maps:get(scenario, A), fun(S) ->
                    S#{routes := Routes}
                end),
                Parent = self(),
                Provider = fun() ->
                    Parent ! unexpected_provider,
                    receive
                        fail -> error(fake_private);
                        {value, V} -> V
                    after 1000 -> error(fake_private)
                    end
                end,
                Before = children(),
                {ok, C} = openai:new(#{
                    api_key => Provider,
                    admin_api_key => <<"admin">>,
                    base_url => <<(maps:get(url, A))/binary, "v1">>,
                    trust_env => false,
                    tls => #{cacerts => maps:get(cacerts, A) ++ maps:get(cacerts, B)},
                    default_headers => [{<<"X-Account">>, <<"fake-account">>}],
                    max_retries => 0,
                    total_timeout_ms => 5000
                }),
                [Pid] = children() -- Before,
                M = monitor(process, Pid),
                try
                    {ok, _} = openai:get(C, <<"/start">>, #{
                        response_mode => json,
                        security => #{admin_api_key_auth => true}
                    }),
                    First = observed(),
                    Foreign = observed(),
                    Returned = observed(),
                    ?assert(maps:get(authorization, First) =:= <<"Bearer admin">>),
                    lists:foreach(
                        fun(I) ->
                            ?assertEqual(undefined, maps:get(authorization, I)),
                            ?assertNot(maps:is_key(<<"x-account">>, maps:get(headers, I)))
                        end,
                        [Foreign, Returned]
                    ),
                    receive
                        unexpected_provider -> error(admin_called_provider)
                    after 0 -> ok
                    end,
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:get(C, Go, #{
                            response_mode => json, security => #{admin_api_key_auth => true}
                        })
                    ),
                    no_request()
                after
                    ok = openai:close(C),
                    down(M, Pid)
                end,
                ok = openai_https_fixture:assert_complete(A),
                ok = openai_https_fixture:assert_complete(B)
            after
                ok = openai_https_fixture:stop(B)
            end
        after
            ok = openai_https_fixture:stop(A)
        end
    end).

reference(Config) ->
    {ok, B} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "reference.json")
    ),
    json:decode(B).

security(M) ->
    Names = #{<<"bearer_auth">> => bearer_auth, <<"admin_api_key_auth">> => admin_api_key_auth},
    maps:from_list([{maps:get(K, Names), V} || {K, V} <- maps:to_list(M)]).

pairs(L) ->
    [
        {K,
            case V of
                <<"__omit__">> -> omit;
                _ -> V
            end}
     || [K, V] <- L
    ].

step(Status) ->
    #{
        response => #{
            status => Status,
            body => <<"{\"ok\":true}">>,
            headers => #{
                <<"retry-after-ms">> => <<"1">>, <<"content-type">> => <<"application/json">>
            }
        }
    }.

observed() ->
    receive
        {fixture_request, _, I} -> I
    after 3000 -> error(no_request)
    end.

no_request() ->
    receive
        {fixture_request, _, _} -> error(unexpected_request)
    after 0 -> ok
    end.

children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].

down(M, P) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 5000 -> error(cleanup_unconfirmed)
    end.

with_server(Steps, Options, Fun) ->
    with_routes(#{<<"/v1/probe">> => Steps}, Options, Fun).

with_routes(Routes, Options, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    Before = children(),
    try
        {ok, C} = openai:new(
            maps:merge(
                #{
                    base_url => <<(maps:get(url, F))/binary, "v1">>,
                    tls => #{cacerts => maps:get(cacerts, F)},
                    trust_env => false,
                    max_retries => 0,
                    total_timeout_ms => 5000
                },
                Options
            )
        ),
        [Pid] = children() -- Before,
        M = monitor(process, Pid),
        try
            Fun(C)
        after
            ok = openai:close(C),
            down(M, Pid)
        end,
        case lists:append(maps:values(Routes)) of
            [] ->
                Metrics = maps:get(metrics, ranch:info(maps:get(listener, F))),
                ?assertEqual(
                    0, lists:sum([N || {{conns_sup, _, accept}, N} <- maps:to_list(Metrics)])
                );
            _ ->
                ok
        end,
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai_https_fixture:stop(F)
    end.

with_env(Fun) ->
    Names = ["OPENAI_API_KEY", "OPENAI_ADMIN_KEY", "OPENAI_CUSTOM_HEADERS"],
    Saved = [{N, os:getenv(N)} || N <- Names],
    try
        lists:foreach(fun unset/1, Names),
        Fun()
    after
        lists:foreach(
            fun({N, V}) ->
                case V of
                    false -> unset(N);
                    _ -> true = os:putenv(N, V)
                end
            end,
            Saved
        )
    end.

unset(Name) ->
    true = os:unsetenv(Name).

put_env(Name, null) ->
    unset(Name);
put_env(Name, V) ->
    true = os:putenv(Name, binary_to_list(V)).
