%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_auth_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    standalone/1,
    borrowed_replay/1,
    copy_isolation/1,
    admission_singleflight/1,
    cancelled_refresh/1,
    safe_oauth_error/1,
    empty_key_transition/1,
    close_disabled_timers/1,
    cancel_disabled_timers/1,
    application_shutdown/1,
    shared_waiter_death/1,
    file_rotation/1,
    exchange_cleanup/1,
    borrowed_auth_close/1,
    header_bypass/1,
    zero_total/1,
    stale_401/1,
    stale_job_event/1,
    expired_refresh/1,
    exhausted_401/1
]).

%% One blocked exchange's asynchronous resources; the Client/coordinator are
%% separate from job/worker/monitor identity and no cleanup assertion is removed.
-type blocked_exchange() :: #{
    auth_job_pid := pid(), request_worker_pid := pid(), request_monitor := reference()
}.

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        standalone,
        borrowed_replay,
        copy_isolation,
        admission_singleflight,
        cancelled_refresh,
        safe_oauth_error,
        empty_key_transition,
        close_disabled_timers,
        cancel_disabled_timers,
        application_shutdown,
        shared_waiter_death,
        file_rotation,
        exchange_cleanup,
        borrowed_auth_close,
        header_bypass,
        zero_total,
        stale_401,
        stale_job_event,
        expired_refresh,
        exhausted_401
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

expired_refresh(_) ->
    lists:foreach(
        fun(Mode) ->
            Responses = [token_expiry(0), token_expiry(-1), token(<<"fresh">>)],
            with_fixture(Responses, [api(200)], fun(F) ->
                Identity = identity(fun() ->
                    <<"fake-subject">>
                end),
                {ok, Auth} = openai_auth:new(Identity, exchange_options(F)),
                try
                    Value =
                        case Mode of
                            owned -> Identity;
                            borrowed -> Auth
                        end,
                    with_client(F, Value, fun(C, Pid) ->
                        case Mode of
                            owned -> local_exchange(Pid, F);
                            borrowed -> ok
                        end,
                        lists:foreach(
                            fun(_) ->
                                ?assertMatch(
                                    {error, #{kind := credential_provider_failed}}, probe(C)
                                ),
                                verify_exchange(observed()),
                                no_request()
                            end,
                            [zero, negative]
                        ),
                        ?assertMatch({ok, #{}}, probe(C)),
                        verify_exchange(observed()),
                        ?assertEqual(<<"Bearer fresh">>, maps:get(authorization, observed()))
                    end)
                after
                    ok = openai_auth:close(Auth)
                end
            end)
        end,
        [owned, borrowed]
    ),
    with_fixture([token_expiry(0), token_expiry(-1)], [], fun(F) ->
        {ok, Auth} = openai_auth:new(
            identity(fun() ->
                <<"fake-subject">>
            end),
            exchange_options(F)
        ),
        try
            lists:foreach(
                fun(_) ->
                    ?assertMatch(
                        {error, #{kind := credential_provider_failed}}, openai_auth:get_token(Auth)
                    ),
                    verify_exchange(observed()),
                    no_request()
                end,
                [zero, negative]
            )
        after
            ok = openai_auth:close(Auth)
        end
    end).

token_expiry(Expiry) ->
    #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => iolist_to_binary(
                json:encode(#{<<"access_token">> => <<"expired">>, <<"expires_in">> => Expiry})
            )
        }
    }.

exhausted_401(_) ->
    lists:foreach(
        fun(Mode) ->
            with_fixture(
                [token(<<"one">>), token(<<"two">>), token(<<"three">>)],
                [api(401), api(401), api(200)],
                fun(F) ->
                    Identity = identity(fun() ->
                        <<"fake-subject">>
                    end),
                    {ok, Auth} = openai_auth:new(Identity, exchange_options(F)),
                    try
                        Value =
                            case Mode of
                                owned -> Identity;
                                borrowed -> Auth
                            end,
                        with_client(F, Value, fun(C, Pid) ->
                            case Mode of
                                owned -> local_exchange(Pid, F);
                                borrowed -> ok
                            end,
                            ?assertMatch({error, #{kind := authentication_error}}, probe(C)),
                            verify_exchange(observed()),
                            ?assertEqual(<<"Bearer one">>, maps:get(authorization, observed())),
                            verify_exchange(observed()),
                            ?assertEqual(<<"Bearer two">>, maps:get(authorization, observed())),
                            no_request(),
                            ?assertMatch({ok, #{}}, probe(C)),
                            verify_exchange(observed()),
                            ?assertEqual(<<"Bearer three">>, maps:get(authorization, observed())),
                            no_request()
                        end)
                    after
                        ok = openai_auth:close(Auth)
                    end
                end
            )
        end,
        [owned, borrowed]
    ).

no_request() ->
    receive
        {fixture_request, _, _} -> error(unexpected_request)
    after 0 -> ok
    end.

stale_401(_) ->
    AuthFixture = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/oauth/token">> =>
                [token(<<"auth-old">>), token(<<"auth-new">>)]
        }
    }),
    try
        API = openai_https_fixture:start(#{observer => self()}),
        try
            {ok, A} = openai_auth:new(
                identity(fun() ->
                    <<"fake-subject">>
                end),
                exchange_options(AuthFixture)
            ),
            try
                _ = with_client(API, A, fun(C, _) ->
                    Parent = self(),
                    {Caller, M} = spawn_monitor(fun() ->
                        Parent !
                            {done, self(),
                                openai:get(C, <<"/auth-replay">>, #{response_mode => json})}
                    end),
                    Handler =
                        receive
                            {fixture_stream, H} -> H
                        after 3000 -> error(no_old_response)
                        end,
                    try
                        ok = openai_auth:invalidate_token(A, <<"auth-old">>),
                        ?assertMatch({ok, <<"auth-new">>}, openai_auth:get_token(A)),
                        Handler ! {finish, <<"{}">>},
                        receive
                            {done, Caller, Result} -> ?assertMatch({ok, #{}}, Result)
                        after 5000 -> error(no_replayed_response)
                        end,
                        down(Caller, M),
                        Requests = [observed() || _ <- lists:seq(1, 4)],
                        ?assertEqual(
                            2, length([R || #{path := <<"/oauth/token">>} = R <- Requests])
                        ),
                        Auths = [
                            maps:get(authorization, R)
                         || #{path := <<"/v1/auth-replay">>} = R <- Requests
                        ],
                        ?assert(Auths =:= [<<"Bearer auth-old">>, <<"Bearer auth-new">>]),
                        ?assertMatch({ok, <<"auth-new">>}, openai_auth:get_token(A))
                    after
                        Handler ! abort
                    end
                end),
                ok = openai_https_fixture:assert_complete(AuthFixture)
            after
                ok = openai_auth:close(A)
            end
        after
            ok = openai_https_fixture:stop(API)
        end
    after
        ok = openai_https_fixture:stop(AuthFixture)
    end.

stale_job_event(_) ->
    with_fixture([], [], fun(F) ->
        Parent = self(),
        with_client(
            F,
            identity(fun() ->
                Parent ! {refresh_job, self()},
                receive
                    die -> exit(self(), kill);
                    continue -> <<"unused">>
                end
            end),
            fun(C, Pid) ->
                {Caller, M} = spawn_monitor(fun() ->
                    Parent ! {done, self(), probe(C)}
                end),
                Job =
                    receive
                        {refresh_job, J} -> J
                    after 3000 -> error(no_job)
                    end,
                JM = monitor(process, Job),
                #{auth := #{views := Views}} = sys:get_state(Pid),
                [{View, _}] = maps:to_list(Views),
                Pid !
                    {auth_result, View, Job, make_ref(),
                        {ok, #{
                            token => <<"forged">>,
                            expires => erlang:monotonic_time(millisecond) + 60000,
                            refresh => infinity
                        }}},
                %% A coordinator call is a message barrier after the forged result.
                false = openai:is_closed(C),
                Job ! die,
                receive
                    {done, Caller, Result} ->
                        ?assertMatch({error, #{kind := credential_provider_failed}}, Result)
                after 3000 -> error(no_failure_result)
                end,
                down(Caller, M),
                down(Job, JM),
                ?assertNot(openai:is_closed(C))
            end
        )
    end).

exchange_cleanup(_) ->
    F = openai_https_fixture:start(#{observer => self()}),
    try
        Before = children(),
        Options = (exchange_options(F))#{
            token_exchange_url => <<(maps:get(url, F))/binary, "v1/chunks">>
        },
        {ok, A} = openai_auth:new(
            identity(fun() ->
                <<"fake-subject">>
            end),
            Options
        ),
        [Pid] = children() -- Before,
        try
            Parent = self(),
            {Caller, CM} = spawn_monitor(fun() ->
                Parent ! {done, self(), openai_auth:get_token(A)}
            end),
            Handler =
                receive
                    {fixture_stream, H} -> H
                after 3000 -> error(no_exchange_stream)
                end,
            _ = observed(),
            #{connections := Connections, requests := Requests} = sys:get_state(Pid),
            [#{worker := W, gun := G}] = maps:values(Connections),
            [#{pid := Driver}] = maps:values(Requests),
            Resources = [{P, monitor(process, P)} || P <- [W, G, Driver]],
            ok = openai_auth:close(A),
            lists:foreach(
                fun({P, M}) ->
                    ?assertNot(is_process_alive(P)),
                    down(P, M)
                end,
                Resources
            ),
            receive
                {done, Caller, Result} -> ?assertMatch({error, #{kind := closed}}, Result)
            after 3000 -> error(no_closed_result)
            end,
            down(Caller, CM),
            %% Only after proving SDK resource termination, end the controlled
            %% server handler. It has never been permitted to send a body chunk.
            Handler ! abort
        after
            ok = openai_auth:close(A)
        end
    after
        ok = openai_https_fixture:stop(F)
    end.

borrowed_auth_close(_) ->
    with_fixture([], [], fun(F) ->
        {ok, A} = openai_auth:new(
            identity(fun() ->
                <<"unused">>
            end),
            exchange_options(F)
        ),
        try
            with_client(F, A, fun(C, _) ->
                ok = openai_auth:close(A),
                ?assertNot(openai:is_closed(C)),
                ?assertMatch({error, #{kind := closed}}, probe(C)),
                ?assertNot(openai:is_closed(C))
            end)
        after
            ok = openai_auth:close(A)
        end
    end).

header_bypass(_) ->
    with_fixture([], [api(200), api(401), api(200)], fun(F) ->
        Parent = self(),
        with_client(
            F,
            identity(fun() ->
                Parent ! subject_called,
                <<"unused">>
            end),
            fun(C, _) ->
                ?assertMatch(
                    {ok, #{}},
                    openai:get(C, <<"/probe">>, #{
                        response_mode => json,
                        headers => [{<<"AUTHORIZATION">>, <<"Bearer override">>}]
                    })
                ),
                ?assert(maps:get(authorization, observed()) =:= <<"Bearer override">>),
                ?assertMatch(
                    {error, #{kind := authentication_error}},
                    openai:get(
                        C,
                        <<"/probe">>,
                        #{response_mode => json, headers => [{<<"Authorization">>, omit}]}
                    )
                ),
                ?assertEqual(undefined, maps:get(authorization, observed())),
                {ok, Omitted} = openai:with_options(C, #{
                    default_headers => [{<<"Authorization">>, omit}]
                }),
                ?assertMatch({error, #{kind := missing_credentials}}, probe(Omitted)),
                {ok, Admin} = openai:with_options(C, #{admin_api_key => <<"fake-admin">>}),
                ?assertMatch(
                    {ok, #{}},
                    openai:get(Admin, <<"/probe">>, #{
                        response_mode => json,
                        security => #{admin_api_key_auth => true}
                    })
                ),
                ?assert(maps:get(authorization, observed()) =:= <<"Bearer fake-admin">>),
                no_callback()
            end
        )
    end).

zero_total(_) ->
    with_fixture([], [], fun(F) ->
        Parent = self(),
        with_client(
            F,
            identity(fun() ->
                Parent ! subject_called,
                <<"unused">>
            end),
            fun(C, Pid) ->
                ?assertMatch(
                    {error, #{kind := timeout}},
                    openai:get(
                        C,
                        <<"/probe">>,
                        #{response_mode => json, total_timeout_ms => 0}
                    )
                ),
                no_callback(),
                #{auth := Cache} = sys:get_state(Pid),
                ?assertEqual(0, map_size(maps:get(views, Cache)))
            end
        )
    end).

file_rotation(_) ->
    Dir = filename:absname(
        filename:join(
            "_checkout/tmp",
            "subject-file-" ++
                integer_to_list(erlang:unique_integer([positive, monotonic]))
        )
    ),
    Path = filename:join(Dir, "token"),
    ok = filelib:ensure_dir(Path),
    try
        ok = file:write_file(Path, <<"  first-subject\n">>),
        {ok, Provider} = openai_auth:k8s_service_account_token_provider(
            unicode:characters_to_binary(Path)
        ),
        Identity = #{
            identity_provider_id => <<"idp_fake">>,
            service_account_id => <<"sa_fake">>,
            provider => Provider
        },
        with_fixture([token(<<"one">>), token(<<"two">>)], [], fun(F) ->
            {ok, A} = openai_auth:new(Identity, exchange_options(F)),
            try
                ?assertMatch({ok, <<"one">>}, openai_auth:get_token(A)),
                First = json:decode(maps:get(body, observed())),
                ?assert(maps:get(<<"subject_token">>, First) =:= <<"first-subject">>),
                ok = file:write_file(Path, <<"second-subject\n">>),
                ?assertMatch({ok, <<"one">>}, openai_auth:get_token(A)),
                ok = openai_auth:invalidate_token(A),
                ?assertMatch({ok, <<"two">>}, openai_auth:get_token(A)),
                Second = json:decode(maps:get(body, observed())),
                ?assert(maps:get(<<"subject_token">>, Second) =:= <<"second-subject">>)
            after
                ok = openai_auth:close(A)
            end
        end)
    after
        ok = file:del_dir_r(Dir)
    end.

close_disabled_timers(_) ->
    blocking(fun(
        C, Pid, #{auth_job_pid := Job, request_worker_pid := Worker, request_monitor := M}
    ) ->
        #{requests := Requests} = sys:get_state(Pid),
        [Driver] = [P || #{pid := P} <- maps:values(Requests)],
        DM = monitor(process, Driver),
        JM = monitor(process, Job),
        ok = openai:close(C),
        ?assertNot(is_process_alive(Job)),
        ?assertNot(is_process_alive(Driver)),
        down(Job, JM),
        down(Driver, DM),
        receive
            {done, Worker, Result} -> ?assertMatch({error, #{kind := closed}}, Result)
        after 3000 -> error(no_closed_result)
        end,
        down(Worker, M)
    end).

cancel_disabled_timers(_) ->
    blocking(fun(
        C, Pid, #{auth_job_pid := Job, request_worker_pid := Worker, request_monitor := M}
    ) ->
        JM = monitor(process, Job),
        %% The public buffered API owns its ref; this targets the registered
        %% transport operation using its known test coordinator state.
        #{requests := Requests} = sys:get_state(Pid),
        [Ref] = maps:keys(Requests),
        ok = openai_http:cancel(C, Ref),
        down(Job, JM),
        receive
            {done, Worker, Result} -> ?assertMatch({error, #{kind := cancelled}}, Result)
        after 3000 -> error(no_cancelled_result)
        end,
        down(Worker, M)
    end).

application_shutdown(_) ->
    blocking(fun(
        _, Pid, #{auth_job_pid := Job, request_worker_pid := Worker, request_monitor := M}
    ) ->
        PM = monitor(process, Pid),
        JM = monitor(process, Job),
        ok = application:stop(openai),
        down(Pid, PM),
        down(Job, JM),
        receive
            {done, Worker, Result} -> ?assertMatch({error, #{kind := closed}}, Result)
        after 3000 -> error(no_closed_result)
        end,
        down(Worker, M),
        {ok, _} = application:ensure_all_started(openai)
    end).

-spec blocking(fun((openai:client(), pid(), blocked_exchange()) -> any())) -> any().
blocking(Fun) ->
    with_fixture([], [], fun(F) ->
        Parent = self(),
        with_client(
            F,
            identity(fun() ->
                Parent ! {refresh_job, self()},
                receive
                    continue -> <<"unused">>
                end
            end),
            fun(C, Pid) ->
                {ok, D} = openai:with_options(C, #{timeout => null, total_timeout_ms => null}),
                {W, M} = spawn_monitor(fun() ->
                    Parent ! {done, self(), probe(D)}
                end),
                J =
                    receive
                        {refresh_job, Job} -> Job
                    after 3000 -> error(no_refresh)
                    end,
                try
                    Fun(D, Pid, #{auth_job_pid => J, request_worker_pid => W, request_monitor => M})
                after
                    case is_process_alive(W) of
                        true -> exit(W, kill);
                        false -> ok
                    end
                end
            end
        )
    end).

shared_waiter_death(_) ->
    with_fixture([token(<<"neighbor-token">>)], [api(200)], fun(F) ->
        Parent = self(),
        with_client(
            F,
            identity(fun() ->
                Parent ! {refresh_job, self()},
                receive
                    continue -> <<"fake-subject">>
                end
            end),
            fun(C, Pid) ->
                ?assertMatch(
                    {error, #{kind := unsupported_option}},
                    boundary_ws_call(openai_realtime, connect, [
                        C,
                        #{
                            model => <<"fake-model">>,
                            websocket_connection_options => #{unsupported => true}
                        }
                    ])
                ),
                local_exchange(Pid, F),
                {Dead, DeadM} = spawn_monitor(fun() ->
                    _ = probe(C)
                end),
                J =
                    receive
                        {refresh_job, Job} -> Job
                    after 3000 -> error(no_refresh)
                    end,
                JM = monitor(process, J),
                {Neighbor, NM} = spawn_monitor(fun() ->
                    Parent ! {done, self(), probe(C)}
                end),
                waiter_count(Pid, 2, erlang:monotonic_time(millisecond) + 3000),
                exit(Dead, kill),
                down(Dead, DeadM),
                waiter_count(Pid, 1, erlang:monotonic_time(millisecond) + 3000),
                ?assert(is_process_alive(J)),
                J ! continue,
                receive
                    {done, Neighbor, Result} -> ?assertMatch({ok, #{}}, Result)
                after 5000 -> error(no_neighbor_result)
                end,
                down(Neighbor, NM),
                down(J, JM),
                verify_exchange(observed()),
                ?assert(maps:get(authorization, observed()) =:= <<"Bearer neighbor-token">>)
            end
        )
    end).

waiter_count(Pid, Count, Deadline) ->
    #{auth := Cache} = sys:get_state(Pid),
    Total = lists:sum([map_size(maps:get(waiters, E)) || E <- maps:values(maps:get(views, Cache))]),
    case Total of
        Count ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            waiter_count(Pid, Count, Deadline)
    end.

empty_key_transition(_) ->
    with_fixture([token(<<"original-token">>)], [api(200), api(200)], fun(F) ->
        Parent = self(),
        with_client(
            F,
            identity(fun() ->
                Parent ! subject_called,
                <<"fake-subject">>
            end),
            fun(C, Pid) ->
                local_exchange(Pid, F),
                {ok, D} = openai:copy(C, #{api_key => <<>>}),
                {ok, Config} = openai_client:config(D),
                ?assertEqual(null, maps:get(workload_identity, Config)),
                ?assertMatch({ok, #{}}, probe(D)),
                no_callback(),
                ?assert(
                    maps:get(authorization, observed()) =:= <<"Bearer workload-identity-auth">>
                ),
                ?assertMatch({ok, #{}}, probe(C)),
                called(),
                verify_exchange(observed()),
                ?assert(maps:get(authorization, observed()) =:= <<"Bearer original-token">>)
            end
        )
    end).

standalone(_) ->
    with_fixture([token(<<"one">>), token(<<"two">>)], [], fun(F) ->
        Parent = self(),
        Identity = identity(fun() ->
            Parent ! subject_called,
            <<"fake-subject">>
        end),
        {ok, Auth} = openai_auth:new(Identity, exchange_options(F)),
        try
            no_callback(),
            ?assertMatch({ok, <<"one">>}, openai_auth:get_token(Auth)),
            called(),
            Exchange = observed(),
            verify_exchange(Exchange),
            ?assertMatch({ok, <<"one">>}, openai_auth:get_token(Auth)),
            ok = openai_auth:invalidate_token(Auth, <<"stale">>),
            ?assertMatch({ok, <<"one">>}, openai_auth:get_token(Auth)),
            no_callback(),
            ok = openai_auth:invalidate_token(Auth, <<"one">>),
            ?assertMatch({ok, <<"two">>}, openai_auth:get_token(Auth)),
            called(),
            verify_exchange(observed())
        after
            ok = openai_auth:close(Auth)
        end,
        ?assertMatch({error, #{kind := closed}}, openai_auth:get_token(Auth)),
        ok = openai_auth:close(Auth)
    end).

borrowed_replay(_) ->
    with_fixture([token(<<"one">>), token(<<"two">>)], [api(401), api(200), api(200)], fun(F) ->
        {ok, Auth} = openai_auth:new(
            identity(fun() ->
                <<"fake-subject">>
            end),
            exchange_options(F)
        ),
        try
            _ = with_client(F, Auth, fun(C, _) ->
                ?assertMatch({ok, #{}}, probe(C)),
                [FirstExchange, FirstAPI, SecondExchange, SecondAPI] = [
                    observed()
                 || _ <- lists:seq(1, 4)
                ],
                verify_exchange(FirstExchange),
                verify_exchange(SecondExchange),
                ?assert(maps:get(authorization, FirstAPI) =:= <<"Bearer one">>),
                ?assert(maps:get(authorization, SecondAPI) =:= <<"Bearer two">>),
                {ok, Copy} = openai:copy(C, #{}),
                ?assertMatch({ok, #{}}, probe(Copy)),
                ?assert(maps:get(authorization, observed()) =:= <<"Bearer two">>)
            end),
            %% Closing a borrowing HTTP context does not close the explicit Auth.
            ?assertMatch({ok, <<"two">>}, openai_auth:get_token(Auth))
        after
            ok = openai_auth:close(Auth)
        end
    end).

copy_isolation(_) ->
    with_fixture(
        [token(<<"first-view">>), token(<<"second-view">>)],
        [api(200), api(200), api(200)],
        fun(F) ->
            with_client(
                F,
                identity(fun() ->
                    <<"fake-subject">>
                end),
                fun(C, Pid) ->
                    local_exchange(Pid, F),
                    Before = children(),
                    {ok, D} = openai:with_options(C, #{}),
                    ?assertEqual(Before, children()),
                    ?assertMatch({ok, #{}}, probe(C)),
                    verify_exchange(observed()),
                    ?assert(maps:get(authorization, observed()) =:= <<"Bearer first-view">>),
                    ?assertMatch({ok, #{}}, probe(D)),
                    verify_exchange(observed()),
                    ?assert(maps:get(authorization, observed()) =:= <<"Bearer second-view">>),
                    ?assertMatch({ok, #{}}, probe(C)),
                    ?assert(maps:get(authorization, observed()) =:= <<"Bearer first-view">>)
                end
            )
        end
    ).

admission_singleflight(_) ->
    with_fixture([token(<<"shared-view">>)], lists:duplicate(8, api(200)), fun(F) ->
        Parent = self(),
        with_client(
            F,
            identity(fun() ->
                Parent ! {refresh_job, self()},
                receive
                    continue -> <<"fake-subject">>
                end
            end),
            fun(C, Pid) ->
                local_exchange(Pid, F),
                Workers = [
                    spawn_monitor(fun() ->
                        Parent ! {done, self(), probe(C)}
                    end)
                 || _ <- lists:seq(1, 8)
                ],
                Job =
                    receive
                        {refresh_job, J} -> J
                    after 3000 -> error(no_refresh)
                    end,
                admitted(Pid, 8, erlang:monotonic_time(millisecond) + 3000),
                ?assertMatch({error, #{kind := capacity_exceeded}}, probe(C)),
                Job ! continue,
                lists:foreach(
                    fun({W, M}) ->
                        receive
                            {done, W, Result} -> ?assertMatch({ok, #{}}, Result)
                        after 5000 -> error(request_timeout)
                        end,
                        down(W, M)
                    end,
                    Workers
                ),
                Requests = [observed() || _ <- lists:seq(1, 9)],
                ?assertEqual(1, length([R || #{path := <<"/oauth/token">>} = R <- Requests])),
                ?assertEqual(8, length([R || #{path := <<"/v1/probe">>} = R <- Requests])),
                receive
                    {refresh_job, _} -> error(duplicate_refresh)
                after 0 -> ok
                end
            end
        )
    end).

cancelled_refresh(_) ->
    with_fixture([], [], fun(F) ->
        Parent = self(),
        with_client(
            F,
            identity(fun() ->
                Parent ! {refresh_job, self()},
                receive
                    continue -> <<"fake-subject">>
                end
            end),
            fun(C, _) ->
                {W, M} = spawn_monitor(fun() ->
                    _ = probe(C)
                end),
                Job =
                    receive
                        {refresh_job, J} -> J
                    after 3000 -> error(no_refresh)
                    end,
                JM = monitor(process, Job),
                exit(W, kill),
                down(W, M),
                down(Job, JM),
                receive
                    {fixture_request, _, _} -> error(unexpected_network)
                after 0 -> ok
                end
            end
        )
    end).

safe_oauth_error(_) ->
    with_fixture(
        [
            #{
                response => #{
                    status => 400,
                    headers => #{},
                    body =>
                        <<"{\"error\":\"invalid_grant\",\"error_description\":\"fake-private\"}">>
                }
            }
        ],
        [],
        fun(F) ->
            {ok, A} = openai_auth:new(
                identity(fun() ->
                    <<"fake-subject">>
                end),
                exchange_options(F)
            ),
            try
                {error, Error} = openai_auth:get_token(A),
                ?assertMatch(
                    #{
                        kind := oauth_error,
                        status := 400,
                        oauth_error := <<"invalid_grant">>,
                        body := #{<<"error_description">> := _},
                        raw_body := _
                    },
                    Error
                ),
                ?assert(binary:match(maps:get(message, Error), <<"fake-private">>) =:= nomatch),
                verify_exchange(observed())
            after
                ok = openai_auth:close(A)
            end
        end
    ).

identity(Fun) ->
    #{
        identity_provider_id => <<"idp_fake">>,
        service_account_id => <<"sa_fake">>,
        provider => #{token_type => jwt, get_token => Fun}
    }.

exchange_options(F) ->
    #{
        token_exchange_url => <<(maps:get(url, F))/binary, "oauth/token">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        trust_env => false
    }.

local_exchange(Pid, F) ->
    %% Narrow test routing seam on the known test PID, never opaque Client data.
    _ = sys:replace_state(Pid, fun(#{config := Config} = State) ->
        {ok, Source} = openai_auth:source(maps:get(workload_identity, Config), exchange_options(F)),
        State#{config := Config#{auth_source := Source}}
    end),
    ok.

verify_exchange(#{path := <<"/oauth/token">>, headers := Headers, body := Bytes}) ->
    ?assertNot(maps:is_key(<<"authorization">>, Headers)),
    ?assertNot(maps:is_key(<<"openai-organization">>, Headers)),
    ?assertNot(maps:is_key(<<"x-stainless-retry-count">>, Headers)),
    ?assertMatch(
        #{
            <<"grant_type">> := <<"urn:ietf:params:oauth:grant-type:token-exchange">>,
            <<"subject_token">> := <<"fake-subject">>,
            <<"identity_provider_id">> := <<"idp_fake">>
        },
        json:decode(Bytes)
    ).

with_fixture(Auth, API, Fun) ->
    F = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/oauth/token">> => Auth, <<"/v1/probe">> => API
        }
    }),
    Names = [
        "OPENAI_API_KEY",
        "OPENAI_ADMIN_KEY",
        "OPENAI_ORG_ID",
        "OPENAI_PROJECT_ID",
        "OPENAI_WEBHOOK_SECRET",
        "OPENAI_CUSTOM_HEADERS",
        "OPENAI_BASE_URL"
    ],
    Previous = [{N, os:getenv(N)} || N <- Names],
    try
        lists:foreach(
            fun(N) ->
                true = os:unsetenv(N)
            end,
            Names
        ),
        _ = Fun(F),
        ok = openai_https_fixture:assert_complete(F)
    after
        lists:foreach(
            fun
                ({N, false}) ->
                    true = os:unsetenv(N);
                ({N, V}) ->
                    true = os:putenv(N, V)
            end,
            Previous
        ),
        ok = openai_https_fixture:stop(F)
    end.

with_client(F, Identity, Fun) ->
    Before = children(),
    {ok, C} = openai:new(#{
        workload_identity => Identity,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        trust_env => false,
        max_retries => 0,
        total_timeout_ms => 5000
    }),
    [Pid] = children() -- Before,
    M = monitor(process, Pid),
    try
        Fun(C, Pid)
    after
        ok = openai:close(C),
        down(Pid, M)
    end.

token(Value) ->
    #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => iolist_to_binary(
                json:encode(#{<<"access_token">> => Value, <<"expires_in">> => 3600})
            )
        }
    }.

api(Status) ->
    #{
        response => #{
            status => Status,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => <<"{}">>
        }
    }.

probe(C) ->
    openai:get(C, <<"/probe">>, #{response_mode => json}).

children() ->
    lists:sort([P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)]).

down(Pid, M) ->
    receive
        {'DOWN', M, process, Pid, _} -> ok
    after 3000 -> error(resource_down_timeout)
    end.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 3000 -> error(no_request)
    end.

called() ->
    receive
        subject_called -> ok
    after 3000 -> error(no_callback)
    end.

no_callback() ->
    receive
        subject_called -> error(unexpected_callback)
    after 0 -> ok
    end.

admitted(Pid, Count, Deadline) ->
    #{requests := Requests} = sys:get_state(Pid),
    case map_size(Requests) of
        Count ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            admitted(Pid, Count, Deadline)
    end.

%% Intentionally unsupported native WebSocket options must fail before auth/I/O.
boundary_ws_call(Module, Function, Arguments) -> apply(Module, Function, Arguments).
