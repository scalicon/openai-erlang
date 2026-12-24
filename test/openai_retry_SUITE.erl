%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_retry_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    policy/1,
    observers/1,
    rate_limit_budget/1,
    delays/1,
    options/1,
    attempts/1,
    headers/1,
    callback_refresh/1,
    callback_cleanup/1,
    replay/1,
    redirect_retry/1,
    redirect_isolation/1,
    redirect_exhaustion/1,
    transport_retry/1,
    phase_and_total/1,
    interruptions/1,
    terminal_failures/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        policy,
        observers,
        rate_limit_budget,
        delays,
        options,
        attempts,
        headers,
        callback_refresh,
        callback_cleanup,
        replay,
        redirect_retry,
        redirect_isolation,
        redirect_exhaustion,
        transport_retry,
        phase_and_total,
        interruptions,
        terminal_failures
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    case application:stop(openai) of
        ok -> ok;
        {error, {not_started, openai}} -> ok
    end.

-doc "A nested zero budget refuses the 429 wait without disabling ordinary 500 retries.".
rate_limit_budget(_) ->
    with_server(routes([step(429), step(500), step(200)]), #{}, fun(Client, _) ->
        {ok, Short} = openai:rate_limit_retry_budget(Client, 0, #{}),
        {ok, Nested} = openai:rate_limit_retry_budget(Short, 60000, #{max_saved_error_bytes => 0}),
        ?assertMatch(
            {ok, #{
                status := 429,
                body := <<"429">>,
                call_summary := #{stop_reason := retry_delay_exceeded, attempts_sent := 1}
            }},
            call(Nested, <<"/run">>, #{})
        ),
        ?assertMatch(
            {ok, #{status := 200, call_summary := #{attempts_sent := 2}}},
            call(Nested, <<"/run">>, #{})
        ),
        [observed() || _ <- lists:seq(1, 3)]
    end).

-doc "A retry observer may fail without changing replay. The final event matches the immutable HTTP summary.".
observers(_) ->
    Owner = self(),
    Notify = fun(Event) ->
        Owner ! {observed_call, Event},
        case maps:is_key(next_attempt, Event) of
            true -> error(observer_failed);
            false -> ok
        end
    end,
    with_server(
        routes([step(429), step(200)]), #{on_retry => Notify, on_call_finished => Notify}, fun(
            Client, _
        ) ->
            {ok, Copy} = openai:copy(Client, #{}),
            {ok, #{call_summary := Summary}} = call(Copy, <<"/run">>, #{}),
            #{call_id := ID, outcome := success, attempts_sent := 2, retries_sent := 1} = Summary,
            receive
                {observed_call, #{
                    call_id := ID,
                    attempt := 1,
                    next_attempt := 2,
                    status_code := 429,
                    delay_source := <<"retry-after-ms">>
                }} ->
                    ok
            after 1000 -> error(no_retry_event)
            end,
            receive
                {observed_call, Summary} -> ok
            after 1000 -> error(no_finish_event)
            end,
            _ = observed(),
            _ = observed()
        end
    ).

policy(_) ->
    lists:foreach(
        fun(S) ->
            ?assertEqual(
                lists:member(S, [408, 409, 429]) orelse S >= 500,
                eligible(S, [])
            ),
            ?assertEqual(S >= 300, eligible(S, [{<<"x-should-retry">>, <<"true">>}])),
            ?assertNot(eligible(S, [{<<"x-should-retry">>, <<"false">>}]))
        end,
        [200, 302, 400, 401, 403, 404, 408, 409, 422, 429, 500, 503, 599]
    ),
    ?assertNot(eligible(401, [{<<"x-should-retry">>, <<"True">>}])),
    ?assert(eligible(500, [{<<"X-Should-Retry">>, <<"False">>}])),
    lists:foreach(
        fun(Kind) ->
            ?assertNot(openai_retry:eligible({error, #{kind => Kind, message => <<>>}}, 0))
        end,
        [
            cancelled,
            closed,
            invalid_argument,
            invalid_redirect,
            capacity_exceeded,
            body_too_large,
            cleanup_timeout,
            internal_error,
            credential_provider_failed
        ]
    ),
    ?assertNot(
        openai_retry:eligible({error, #{kind => timeout, phase => total, message => <<>>}}, 0)
    ),
    lists:foreach(
        fun(P) ->
            ?assert(
                openai_retry:eligible({error, #{kind => timeout, phase => P, message => <<>>}}, 0)
            )
        end,
        [connect, read, write]
    ),
    ?assert(openai_retry:eligible({error, #{kind => too_many_redirects, message => <<>>}}, 0)).

delays(_) ->
    lists:foreach(
        fun({Value, Expected, Retry}) ->
            H = [{<<"retry-after">>, Value}, {<<"x-should-retry">>, <<"true">>}],
            ?assertEqual(Expected, delay(H)),
            ?assertEqual(Retry, eligible(500, H))
        end,
        [
            {<<"0.0001">>, 1, true},
            {<<"120">>, 120000, true},
            {<<"120.0001">>, 500, false},
            {<<"0">>, 500, true},
            {<<"-1">>, 500, true},
            {<<"nan">>, 500, true},
            {<<"inf">>, 500, true},
            {<<"-inf">>, 500, true},
            {<<"1e999">>, 500, false},
            {<<"-1e999">>, 500, true},
            {<<"invalid">>, 500, true},
            {<<"1_0.5">>, 10500, true}
        ]
    ),
    ?assertEqual(1, delay([{<<"retry-after-ms">>, <<"0.1">>}, {<<"retry-after">>, <<"120">>}])),
    ?assertEqual(2000, delay([{<<"retry-after-ms">>, <<"bad">>}, {<<"retry-after">>, <<"2">>}])),
    lists:foreach(
        fun(V) ->
            ?assertEqual(500, delay([{<<"retry-after-ms">>, V}, {<<"retry-after">>, <<"120">>}]))
        end,
        [<<"0">>, <<"-1">>, <<"nan">>, <<"inf">>]
    ),
    ?assertEqual(120000, delay([{<<"retry-after-ms">>, <<"120000">>}])),
    ?assertNot(eligible(500, [{<<"retry-after-ms">>, <<"120000.1">>}])),
    ?assertEqual(
        [500, 1000, 2000, 4000, 8000, 8000, 8000],
        [openai_retry:delay_ms(N, [], 0, 0.0) || N <- [0, 1, 2, 3, 4, 5, 100000]]
    ),
    ?assertEqual(375, openai_retry:delay_ms(0, [], 0, 1.0)),
    ?assertEqual(438, openai_retry:delay_ms(0, [], 0, 0.5)),
    Now = 1445412480000,
    lists:foreach(
        fun(Date) ->
            ?assertEqual(60000, openai_retry:delay_ms(0, [{<<"retry-after">>, Date}], Now, 0.0))
        end,
        [
            <<"Wed, 21 Oct 2015 07:29:00 GMT">>,
            <<"Wednesday, 21-Oct-15 07:29:00 GMT">>,
            <<"Wed Oct 21 07:29:00 2015">>,
            <<"21 Oct 2015 09:29:00 +0200">>
        ]
    ).

options(_) ->
    with_server(#{}, #{}, fun(C, _) ->
        {ok, Config} = openai_client:config(C),
        ?assertEqual(2, maps:get(max_retries, Config)),
        {ok, D} = openai:with_options(C, #{max_retries => 0}),
        {ok, E} = openai:with_options(D, #{max_retries => undefined}),
        {ok, EC} = openai_client:config(E),
        ?assertEqual(0, maps:get(max_retries, EC)),
        {ok, Original} = openai_client:config(C),
        ?assertEqual(2, maps:get(max_retries, Original)),
        lists:foreach(
            fun(V) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai:new(#{api_key => <<"fake">>, max_retries => V})
                ),
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai:with_options(C, #{max_retries => V})
                ),
                ?assertMatch(
                    {error, #{kind := invalid_argument}}, call(C, <<"/echo">>, #{max_retries => V})
                )
            end,
            [true, false, null, -1, 1.5, <<"2">>, []]
        ),
        no_request()
    end).

attempts(_) ->
    with_server(routes([step(500), step(500), step(503)]), #{}, fun(C, _) ->
        ?assertMatch({ok, #{status := 503}}, call(C, <<"/run">>, #{})),
        ?assertEqual([<<"0">>, <<"1">>, <<"2">>], [count(observed()) || _ <- lists:seq(1, 3)]),
        no_request()
    end),
    with_server(routes([step(500), step(503), step(200)]), #{}, fun(C, _) ->
        ?assertMatch({ok, #{status := 200, body := <<"200">>}}, call(C, <<"/run">>, #{})),
        ?assertEqual([<<"0">>, <<"1">>, <<"2">>], [count(observed()) || _ <- lists:seq(1, 3)]),
        no_request()
    end),
    with_server(routes([step(500), step(503)]), #{max_retries => 1}, fun(C, _) ->
        ?assertMatch({ok, #{status := 503, body := <<"503">>}}, call(C, <<"/run">>, #{})),
        _ = observed(),
        _ = observed(),
        no_request()
    end),
    with_server(routes([step(500)]), #{}, fun(C, _) ->
        ?assertMatch({ok, #{status := 500}}, call(C, <<"/run">>, #{max_retries => 0})),
        _ = observed(),
        no_request()
    end),
    with_server(routes([step(500), step(200)]), #{max_retries => 0}, fun(C, _) ->
        ?assertMatch({ok, #{status := 200}}, call(C, <<"/run">>, #{max_retries => 1})),
        _ = observed(),
        _ = observed()
    end),
    with_server(routes([step(500), step(500), step(200)]), #{}, fun(C, _) ->
        {ok, D} = openai:with_options(C, #{max_retries => 0}),
        ?assertMatch({ok, #{status := 500}}, call(D, <<"/run">>, #{})),
        ?assertMatch({ok, #{status := 200}}, call(C, <<"/run">>, #{})),
        ?assertEqual([<<"0">>, <<"0">>, <<"1">>], [count(observed()) || _ <- lists:seq(1, 3)])
    end),
    with_server(routes([step(200)]), #{max_retries => 0}, fun(C, _) ->
        ?assertMatch({ok, #{status := 200}}, call(C, <<"/run">>, #{max_retries => undefined})),
        _ = observed()
    end).

headers(_) ->
    lists:foreach(
        fun({Client, Request, Expected}) ->
            with_server(routes([step(500), step(200)]), #{default_headers => Client}, fun(C, _) ->
                ?assertMatch({ok, #{status := 200}}, request(C, #{headers => Request}, #{})),
                ?assertEqual(Expected, [count(observed()), count(observed())])
            end)
        end,
        [
            {[{<<"X-Stainless-Retry-Count">>, <<"client">>}], [], [<<"0">>, <<"1">>]},
            {[], [{<<"X-Stainless-Retry-Count">>, <<"custom">>}], [<<"custom">>, <<"custom">>]},
            {[], [{<<"x-stainless-retry-count">>, omit}], [undefined, undefined]},
            {[], [{<<"x-stainless-retry-count">>, undefined}], [<<"0">>, <<"1">>]}
        ]
    ),
    Permit = #{
        response => #{
            status => 400,
            headers => #{
                <<"x-should-retry">> => <<"true">>,
                <<"retry-after-ms">> => <<"1">>
            },
            body => <<>>
        }
    },
    with_server(routes([Permit, step(200)]), #{}, fun(C, _) ->
        %% x-should-retry true on a non-default status permits a retry.
        ?assertMatch({ok, #{status := 200}}, call(C, <<"/run">>, #{})),
        _ = observed(),
        _ = observed()
    end),
    Stop = #{
        response => #{
            status => 500, headers => #{<<"x-should-retry">> => <<"false">>}, body => <<>>
        }
    },
    with_server(routes([Stop]), #{}, fun(C, _) ->
        ?assertMatch({ok, #{status := 500}}, call(C, <<"/run">>, #{})),
        _ = observed(),
        no_request()
    end).

callback_refresh(_) ->
    Parent = self(),
    Provider = fun() ->
        Parent ! {provider, self()},
        receive
            {key, Key} -> Key
        end
    end,
    lists:foreach(
        fun(Fail) ->
            Steps =
                case Fail of
                    true -> [step(500)];
                    false -> [step(500), step(200)]
                end,
            with_server(routes(Steps), #{api_key => Provider}, fun(C, _) ->
                no_provider(),
                H = async(C, #{headers => [{<<"Idempotency-Key">>, <<"fake-id">>}]}, #{}),
                P1 = provider(),
                M1 = monitor(process, P1),
                P1 ! {key, <<"fake-first">>},
                down(M1, P1),
                ?assertEqual(<<"Bearer fake-first">>, authorization(observed())),
                P2 = provider(),
                M2 = monitor(process, P2),
                _ =
                    case Fail of
                        true -> exit(P2, kill);
                        false -> P2 ! {key, <<"fake-second">>}
                    end,
                down(M2, P2),
                case Fail of
                    true ->
                        ?assertMatch({error, #{kind := credential_provider_failed}}, result(H));
                    false ->
                        ?assertMatch({ok, #{status := 200}}, result(H)),
                        ?assertEqual(<<"Bearer fake-second">>, authorization(observed()))
                end,
                no_provider(),
                no_request()
            end)
        end,
        [false, true]
    ).

replay(_) ->
    lists:foreach(
        fun(Body) ->
            with_server(routes([step(500), step(200)]), #{}, fun(C, _) ->
                ?assertMatch(
                    {ok, #{status := 200}},
                    request(
                        C,
                        Body#{
                            method => post,
                            headers => [{<<"Idempotency-Key">>, <<"fake-id">>}]
                        },
                        #{}
                    )
                ),
                A = observed(),
                B = observed(),
                ?assertEqual(maps:get(body, A), maps:get(body, B)),
                ?assertEqual(<<"fake-id">>, maps:get(<<"idempotency-key">>, maps:get(headers, A))),
                ?assertEqual(<<"fake-id">>, maps:get(<<"idempotency-key">>, maps:get(headers, B)))
            end)
        end,
        [
            #{body => <<0, 1, 255, "replay">>},
            #{json => #{<<"text">> => <<"東京"/utf8>>, <<"nil">> => null}}
        ]
    ),
    with_server(routes([step(500), step(200)]), #{}, fun(C, _) ->
        ?assertMatch({ok, _}, request(C, #{method => post, body => <<"repeatable">>}, #{})),
        lists:foreach(
            fun(_) ->
                ?assertNot(maps:is_key(<<"idempotency-key">>, maps:get(headers, observed())))
            end,
            [1, 2]
        )
    end).

callback_cleanup(_) ->
    lists:foreach(
        fun(Action) ->
            Parent = self(),
            Provider = fun() ->
                Parent ! {provider, self()},
                receive
                    {key, Key} -> Key
                end
            end,
            Total =
                case Action of
                    total -> 1000;
                    _ -> null
                end,
            with_server(
                routes([step(500)]),
                #{
                    api_key => Provider,
                    timeout => null,
                    total_timeout_ms => Total
                },
                fun(C, Co) ->
                    H = {Owner, _, Ref} = async(C, #{}, #{}),
                    provider() ! {key, <<"fake-first">>},
                    _ = observed(),
                    P = provider(),
                    PM = monitor(process, P),
                    [#{pid := Driver}] = maps:values(maps:get(requests, sys:get_state(Co))),
                    DM = monitor(process, Driver),
                    Resources = shutdown_monitors(Action, Co),
                    case Action of
                        cancel -> ok = openai_http:cancel(C, Ref);
                        owner -> exit(Owner, kill);
                        client -> ok = openai:close(C);
                        driver -> exit(Driver, kill);
                        application -> ok = application:stop(openai);
                        total -> ok
                    end,
                    down(PM, P),
                    down(DM, Driver),
                    downs(Resources),
                    case Action of
                        owner ->
                            owner_down(H);
                        driver ->
                            ?assertMatch({error, _}, result(H));
                        total ->
                            ?assertMatch({error, #{kind := timeout, phase := total}}, result(H));
                        cancel ->
                            ?assertMatch({error, #{kind := cancelled}}, result(H));
                        _ ->
                            ?assertMatch({error, #{kind := closed}}, result(H))
                    end,
                    no_provider(),
                    no_request()
                end
            )
        end,
        [cancel, owner, client, driver, application, total]
    ).

redirect_isolation(_) ->
    Target = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/v1/end">> => [step(500), step(200)]
        }
    }),
    try
        Destination = <<(maps:get(url, Target))/binary, "v1/end">>,
        Redirect = #{
            response => #{status => 307, headers => #{<<"location">> => Destination}, body => <<>>}
        },
        Parent = self(),
        Provider = fun() ->
            Parent ! {provider, self()},
            receive
                {key, Key} -> Key
            end
        end,
        with_server(
            routes([Redirect, Redirect]),
            #{
                api_key => Provider,
                default_headers => [{<<"X-Account">>, <<"fake-account">>}],
                organization => <<"fake-org">>,
                project => <<"fake-project">>
            },
            fun(C, _) ->
                {ok, Base} = openai_client:config(C),
                #{transport := #{tls := TLS}} = Base,
                {ok, D} = openai:with_options(C, #{
                    tls => #{
                        cacerts =>
                            proplists:get_value(cacerts, TLS) ++ maps:get(cacerts, Target)
                    }
                }),
                H = async(D, #{}, #{}),
                lists:foreach(
                    fun(Key) ->
                        provider() ! {key, Key},
                        A = observed(),
                        B = observed(),
                        ?assertEqual(<<"Bearer ", Key/binary>>, authorization(A)),
                        ?assertEqual(undefined, authorization(B)),
                        ?assertEqual(
                            <<"fake-account">>, maps:get(<<"x-account">>, maps:get(headers, A))
                        ),
                        lists:foreach(
                            fun(Name) ->
                                ?assertNot(maps:is_key(Name, maps:get(headers, B)))
                            end,
                            [<<"x-account">>, <<"openai-organization">>, <<"openai-project">>]
                        )
                    end,
                    [<<"fake-first">>, <<"fake-second">>]
                ),
                ?assertMatch({ok, #{status := 200}}, result(H)),
                no_provider(),
                no_request()
            end
        ),
        ok = openai_https_fixture:assert_complete(Target)
    after
        ok = openai_https_fixture:stop(Target)
    end.

redirect_retry(_) ->
    Redirect = #{
        response => #{status => 307, headers => #{<<"location">> => <<"/v1/end">>}, body => <<>>}
    },
    with_server(
        #{
            routes => #{
                <<"/v1/run">> => [Redirect, Redirect],
                <<"/v1/end">> => [step(500), step(200)]
            }
        },
        #{},
        fun(C, _) ->
            ?assertMatch({ok, #{status := 200}}, call(C, <<"/run">>, #{})),
            Infos = [observed() || _ <- lists:seq(1, 4)],
            ?assertEqual(
                [<<"/v1/run">>, <<"/v1/end">>, <<"/v1/run">>, <<"/v1/end">>],
                [maps:get(path, I) || I <- Infos]
            ),
            ?assertEqual([<<"0">>, <<"0">>, <<"1">>, <<"1">>], [count(I) || I <- Infos])
        end
    ).

redirect_exhaustion(_) ->
    Redirect = #{
        response => #{status => 302, headers => #{<<"location">> => <<"/v1/run">>}, body => <<>>}
    },
    with_server(routes([Redirect, Redirect]), #{max_redirects => 0, max_retries => 1}, fun(C, _) ->
        ?assertMatch({error, #{kind := too_many_redirects}}, call(C, <<"/run">>, #{})),
        ?assertEqual([<<"0">>, <<"1">>], [count(observed()), count(observed())])
    end).

transport_retry(_) ->
    with_server(#{}, #{max_retries => 1}, fun(C, Co) ->
        H = async(C, #{path => <<"/hold">>}, #{}),
        First = observed(),
        FirstGun = leased_gun(Co),
        M = monitor(process, FirstGun),
        exit(maps:get(connection, First), kill),
        down(M, FirstGun),
        {Handler, Second} = observation(),
        ?assertEqual(<<"1">>, count(Second)),
        ?assertNotEqual(maps:get(connection, First), maps:get(connection, Second)),
        Handler ! release,
        ?assertMatch({ok, #{body := <<"released">>}}, result(H))
    end).

phase_and_total(_) ->
    with_server(
        #{},
        #{
            max_retries => 1,
            timeout => #{connect => null, read => 100, write => null, pool => null}
        },
        fun(C, Co) ->
            H = async(C, #{path => <<"/hold">>}, #{}),
            _ = observed(),
            Gun = leased_gun(Co),
            M = monitor(process, Gun),
            down(M, Gun),
            {Handler, _} = observation(),
            Handler ! release,
            ?assertMatch({ok, #{status := 200}}, result(H))
        end
    ),
    Long = #{
        response => #{status => 500, headers => #{<<"retry-after">> => <<"120">>}, body => <<>>}
    },
    with_server(routes([Long]), #{timeout => null}, fun(C, _) ->
        ?assertMatch(
            {error, #{kind := timeout, phase := total}},
            call(C, <<"/run">>, #{total_timeout_ms => 150})
        ),
        _ = observed(),
        no_request()
    end),
    with_server(#{}, #{timeout => 0, max_retries => 1}, fun(C, _) ->
        ?assertMatch({error, #{kind := timeout, phase := connect}}, call(C, <<"/echo">>, #{})),
        no_request()
    end).

interruptions(_) ->
    lists:foreach(
        fun(Action) ->
            Long = #{
                response => #{
                    status => 500, headers => #{<<"retry-after">> => <<"120">>}, body => <<>>
                }
            },
            Extra =
                case Action of
                    cancel -> #{<<"/v1/neighbor">> => [step(200)]};
                    owner -> #{<<"/v1/neighbor">> => [step(200)]};
                    _ -> #{}
                end,
            with_server(#{routes => Extra#{<<"/v1/run">> => [Long]}}, #{timeout => null}, fun(
                C, Co
            ) ->
                %% Trace only the transition, with no argument capture or credential output.
                1 = erlang:trace_pattern(
                    {openai_http, backoff, 1}, [{'_', [], [{message, backoff}]}], [local]
                ),
                try
                    H = {Owner, _, Ref} = async_traced(C),
                    _ = observed(),
                    Driver =
                        receive
                            {trace, P, call, {openai_http, backoff, _}, backoff} -> P
                        after 3000 -> error(no_backoff)
                        end,
                    DM = monitor(process, Driver),
                    Resources = shutdown_monitors(Action, Co),
                    case Action of
                        cancel -> ok = openai_http:cancel(C, Ref);
                        owner -> exit(Owner, kill);
                        client -> ok = openai:close(C);
                        application -> ok = application:stop(openai)
                    end,
                    case Action of
                        owner ->
                            owner_down(H);
                        _ ->
                            Kind =
                                case Action of
                                    cancel -> cancelled;
                                    _ -> closed
                                end,
                            ?assertMatch({error, #{kind := Kind}}, result(H))
                    end,
                    down(DM, Driver),
                    downs(Resources),
                    case Action of
                        cancel -> neighbor(C, Co);
                        owner -> neighbor(C, Co);
                        _ -> ok
                    end,
                    no_request()
                after
                    _ = erlang:trace_pattern({openai_http, backoff, 1}, false, [local])
                end
            end)
        end,
        [cancel, owner, client, application]
    ).

terminal_failures(_) ->
    with_server(#{}, #{max_retries => 2}, fun(C, _) ->
        Parent = self(),
        {ok, D} = openai:with_options(C, #{
            api_key => fun() ->
                Parent ! {provider, self()},
                receive
                    fail -> error(private);
                    {key, Key} -> Key
                end
            end
        }),
        H = async(D, #{path => <<"/echo">>}, #{}),
        provider() ! fail,
        ?assertMatch({error, #{kind := credential_provider_failed}}, result(H)),
        no_provider(),
        ?assertMatch({error, #{kind := invalid_argument}}, call(C, <<"/%xx">>, #{})),
        ?assertMatch(
            {error, #{kind := timeout, phase := total}},
            call(C, <<"/echo">>, #{total_timeout_ms => 0})
        ),
        no_request()
    end),
    Oversized = #{
        response => #{
            status => 500,
            headers => #{},
            body => binary:copy(<<"x">>, 1048577)
        }
    },
    with_server(routes([Oversized]), #{}, fun(C, _) ->
        ?assertMatch({error, #{kind := body_too_large}}, call(C, <<"/run">>, #{})),
        _ = observed(),
        no_request()
    end).

eligible(Status, Headers) ->
    openai_retry:eligible(
        {ok, #{status => Status, headers => Headers, body => <<>>, trailers => []}}, 0
    ).

delay(Headers) ->
    openai_retry:delay_ms(0, Headers, 0, 0.0).

step(Status) ->
    #{
        response => #{
            status => Status,
            headers => #{
                <<"retry-after-ms">> => <<"1">>
            },
            body => integer_to_binary(Status)
        }
    }.

routes(Steps) ->
    #{routes => #{<<"/v1/run">> => Steps}}.

with_server(Settings, Options, Fun) ->
    {ok, _} = application:ensure_all_started(openai),
    F = openai_https_fixture:start(Settings#{observer => self()}),
    Before = children(),
    try
        {ok, C} = openai:new(
            maps:merge(
                #{
                    api_key => <<"fake-key">>,
                    trust_env => false,
                    base_url => <<(maps:get(url, F))/binary, "v1">>,
                    tls => #{cacerts => maps:get(cacerts, F)}
                },
                Options
            )
        ),
        [Co] = children() -- Before,
        CM = monitor(process, Co),
        try
            Fun(C, Co)
        after
            close_confirmed(C, Co)
        end,
        down(CM, Co),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai_https_fixture:stop(F)
    end.

children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].

close_confirmed(C, Co) ->
    Resources = resource_monitors(Co),
    ok = openai:close(C),
    downs(Resources).

shutdown_monitors(Action, Co) when Action =:= client; Action =:= application ->
    resource_monitors(Co);
shutdown_monitors(_, _) ->
    [].

resource_monitors(Co) ->
    try sys:get_state(Co) of
        #{connections := Entries, requests := Requests} ->
            Pids =
                [
                    P
                 || E <- maps:values(Entries),
                    K <- [worker, gun],
                    P <- [maps:get(K, E)],
                    is_pid(P)
                ] ++
                    [P || #{pid := P} <- maps:values(Requests)],
            [{P, monitor(process, P)} || P <- lists:usort(Pids)]
    catch
        exit:{noproc, _} -> []
    end.

downs(Resources) ->
    lists:foreach(
        fun({P, M}) ->
            down(M, P)
        end,
        Resources
    ).

call(C, Path, Options) ->
    request(C, #{path => Path}, Options).

request(C, Extra, Options) ->
    openai_http:request(
        C, maps:merge(#{ref => make_ref(), method => get, path => <<"/run">>}, Extra), Options
    ).

async(C, Extra, Options) ->
    Parent = self(),
    Ref = make_ref(),
    {P, M} = spawn_monitor(fun() ->
        R = request(C, Extra#{ref => Ref}, Options),
        Parent ! {result, self(), R},
        receive
            finish -> ok
        end
    end),
    {P, M, Ref}.

async_traced(C) ->
    Parent = self(),
    Ref = make_ref(),
    {P, M} = spawn_monitor(fun() ->
        receive
            go -> ok
        end,
        R = request(C, #{ref => Ref}, #{}),
        Parent ! {result, self(), R},
        receive
            finish -> ok
        end
    end),
    _ = erlang:trace(P, true, [call, arity, set_on_spawn, {tracer, self()}]),
    P ! go,
    {P, M, Ref}.

result({P, M, _}) ->
    receive
        {result, P, R} ->
            ?assertEqual({messages, []}, process_info(P, messages)),
            P ! finish,
            down(M, P),
            R
    after 10000 -> error(no_result)
    end.

owner_down({P, M, _}) ->
    down(M, P).

observation() ->
    receive
        {fixture_request, Handler, Info} -> {Handler, Info}
    after 3000 -> error(no_request)
    end.

observed() ->
    {_, Info} = observation(),
    Info.

count(Info) ->
    maps:get(<<"x-stainless-retry-count">>, maps:get(headers, Info), undefined).

authorization(Info) ->
    maps:get(<<"authorization">>, maps:get(headers, Info), undefined).

provider() ->
    receive
        {provider, P} -> P
    after 3000 -> error(no_provider)
    end.

no_provider() ->
    receive
        {provider, _} -> error(unexpected_provider)
    after 0 -> ok
    end.

no_request() ->
    receive
        {fixture_request, _, _} -> error(unexpected_request)
    after 0 -> ok
    end.

down(M, P) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 5000 -> error(missing_cleanup)
    end.

leased_gun(Co) ->
    #{connections := Entries} = sys:get_state(Co),
    [Gun] = [G || #{gun := G} <- maps:values(Entries)],
    Gun.

neighbor(C, Co) ->
    ?assert(is_process_alive(Co)),
    ?assertMatch({ok, #{status := 200}}, call(C, <<"/neighbor">>, #{})),
    ?assertEqual(<<"0">>, count(observed())).
