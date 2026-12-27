%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_client_SUITE).

-moduledoc "Local client lifecycle tests; no OpenAI or other network requests.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    independent_contexts/1,
    no_connections/1,
    immutable_overrides/1,
    cross_process_use/1,
    creator_death/1,
    concurrent_close/1,
    coordinator_crash/1,
    coordinator_crash_isolation/1,
    root_supervisor_crash/1,
    application_shutdown/1,
    startup_shutdown_race/1,
    application_required/1,
    startup_waits_for_supervisor/1,
    unconfirmed_close/1,
    confirmed_close_timeout/1,
    close_caller_death/1,
    unexpected_call_exit/1,
    unexpected_close_exit/1,
    repeated_credentials/1,
    distinct_credentials/1,
    validation/1,
    nullable_options/1,
    environment/1,
    base_url_environment/1,
    data_residency/1,
    data_residency_environment/1,
    private_diagnostics/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

%% Sequential cases, including environment cases; no parallel groups.
all() ->
    [
        independent_contexts,
        no_connections,
        immutable_overrides,
        cross_process_use,
        creator_death,
        concurrent_close,
        coordinator_crash,
        coordinator_crash_isolation,
        root_supervisor_crash,
        application_shutdown,
        startup_shutdown_race,
        application_required,
        startup_waits_for_supervisor,
        unconfirmed_close,
        confirmed_close_timeout,
        close_caller_death,
        unexpected_call_exit,
        unexpected_close_exit,
        repeated_credentials,
        distinct_credentials,
        validation,
        nullable_options,
        environment,
        base_url_environment,
        data_residency,
        data_residency_environment,
        private_diagnostics
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    ?assertEqual([], children()),
    Config.

end_per_testcase(_, _) ->
    _ = application:stop(openai),
    ok.

independent_contexts(_) ->
    {A, PidA} = new(options()),
    {B, PidB} = new(options()),
    ?assertNotEqual(PidA, PidB),
    M = monitor(process, PidA),
    ok = openai:close(A),
    down(M, PidA),
    ?assertMatch({ok, _}, openai_client:config(B)),
    await_children([PidB]),
    ?assertMatch(P when is_pid(P), whereis(gun_sup)),
    ok = openai:close(B).

no_connections(_) ->
    Conns = supervisor:which_children(gun_conns_sup),
    Pools = supervisor:which_children(gun_pools_sup),
    Supervisors = [whereis(gun_conns_sup), whereis(gun_pools_sup)],
    lists:foreach(
        fun(P) ->
            1 = erlang:trace(P, true, [procs, {tracer, self()}])
        end,
        Supervisors
    ),
    try
        {Client, _} = new((options())#{base_url => <<"https://127.0.0.1:1/v1">>}),
        ?assertEqual(Conns, supervisor:which_children(gun_conns_sup)),
        ?assertEqual(Pools, supervisor:which_children(gun_pools_sup)),
        lists:foreach(
            fun(P) ->
                Ref = erlang:trace_delivered(P),
                receive
                    {trace_delivered, P, Ref} -> ok
                after 5000 -> error(trace_barrier_timeout)
                end,
                receive
                    {trace, P, _, _} -> error(unexpected_gun_lifecycle_activity);
                    {trace, P, _, _, _} -> error(unexpected_gun_lifecycle_activity)
                after 0 -> ok
                end
            end,
            Supervisors
        ),
        ok = openai:close(Client)
    after
        lists:foreach(
            fun(P) ->
                erlang:trace(P, false, [procs])
            end,
            Supervisors
        )
    end.

immutable_overrides(_) ->
    {Client, Pid} = new(options()),
    {ok, Derived} = openai:with_options(Client, #{
        api_key => <<"derived-fixture-key">>,
        base_url => <<"https://example.test/custom">>
    }),
    {ok, Chained} = openai:with_options(Derived, #{
        api_key => undefined,
        base_url => <<"https://example.test/second">>
    }),
    ?assertEqual(
        {ok, (options())#{base_url => <<"https://api.openai.com/v1">>}},
        key_and_url(Client)
    ),
    ?assertEqual(
        {ok, #{
            api_key => <<"derived-fixture-key">>,
            base_url => <<"https://example.test/custom">>
        }},
        key_and_url(Derived)
    ),
    ?assertEqual(
        {ok, #{
            api_key => <<"derived-fixture-key">>,
            base_url => <<"https://example.test/second">>
        }},
        key_and_url(Chained)
    ),
    ?assertEqual([Pid], children()),
    ok = openai:close(Chained),
    ?assertMatch({error, #{kind := closed}}, openai:with_options(Client, #{})),
    ?assertMatch({error, #{kind := closed}}, openai_client:config(Derived)),
    ok = openai:close(Client).

cross_process_use(_) ->
    {Client, Pid} = new(options()),
    Parent = self(),
    Ref = make_ref(),
    Workers = [
        spawn_monitor(fun() ->
            receive
                go -> ok
            end,
            {ok, Derived} = openai:with_options(Client, #{base_url => <<"https://other.test/v1">>}),
            Parent ! {Ref, key_and_url(Derived)}
        end)
     || _ <- lists:seq(1, 8)
    ],
    lists:foreach(
        fun({P, _}) ->
            P ! go
        end,
        Workers
    ),
    lists:foreach(
        fun(_) ->
            ?assertEqual({ok, (options())#{base_url => <<"https://other.test/v1">>}}, result(Ref))
        end,
        Workers
    ),
    lists:foreach(
        fun({P, M}) ->
            down(M, P)
        end,
        Workers
    ),
    ?assertEqual([Pid], children()),
    ok = openai:close(Client).

key_and_url(Client) ->
    {ok, Config} = openai_client:config(Client),
    {ok, maps:with([api_key, base_url], Config)}.

creator_death(_) ->
    Parent = self(),
    Ref = make_ref(),
    {Creator, M} = spawn_monitor(fun() ->
        {ok, Client} = openai:new(options()),
        Parent ! {Ref, Client},
        receive
            leave -> ok
        end
    end),
    Client = result(Ref),
    [Coordinator] = children(),
    Creator ! leave,
    down(M, Creator),
    ?assertMatch({ok, _}, openai_client:config(Client)),
    ?assertEqual([Coordinator], children()),
    ok = openai:close(Client).

concurrent_close(_) ->
    {Client, Pid} = new(options()),
    {ok, Derived} = openai:with_options(Client, #{}),
    Parent = self(),
    Ref = make_ref(),
    M = monitor(process, Pid),
    Workers = [
        spawn_monitor(fun() ->
            receive
                go -> ok
            end,
            Parent ! {Ref, openai:close(Handle)}
        end)
     || Handle <- [Client, Derived, Client, Derived]
    ],
    lists:foreach(
        fun({P, _}) ->
            P ! go
        end,
        Workers
    ),
    lists:foreach(
        fun(_) ->
            ?assertEqual(ok, result(Ref))
        end,
        Workers
    ),
    lists:foreach(
        fun({P, Mon}) ->
            down(Mon, P)
        end,
        Workers
    ),
    down(M, Pid),
    await_children([]),
    ok = openai:close(Client),
    ?assertMatch({error, #{kind := closed}}, openai:with_options(Derived, #{})).

coordinator_crash(_) ->
    {Client, Pid} = new(options()),
    M = monitor(process, Pid),
    exit(Pid, kill),
    down(M, Pid),
    ?assertMatch({error, #{kind := closed}}, openai_client:config(Client)),
    ?assertMatch({error, #{kind := closed}}, openai:with_options(Client, #{})),
    await_children([]),
    {Other, NewPid} = new(options()),
    ?assertNotEqual(Pid, NewPid),
    ok = openai:close(Client),
    ?assertEqual([NewPid], children()),
    ok = openai:close(Other).

coordinator_crash_isolation(_) ->
    {A, PidA} = new(options()),
    {B, PidB} = new(options()),
    Parent = self(),
    Ref = make_ref(),
    {User, UserM} = spawn_monitor(fun() ->
        ?assertMatch({ok, _}, openai_client:config(A)),
        Parent ! {Ref, ready},
        receive
            inspect -> ok
        end,
        Parent ! {Ref, {openai_client:config(A), openai_client:config(B)}},
        receive
            finish -> ok
        end
    end),
    try
        ?assertEqual(ready, result(Ref)),
        M = monitor(process, PidA),
        exit(PidA, kill),
        down(M, PidA),
        User ! inspect,
        ?assertMatch({{error, #{kind := closed}}, {ok, _}}, result(Ref)),
        await_children([PidB]),
        User ! finish,
        receive
            {'DOWN', UserM, process, User, Reason} -> ?assertEqual(normal, Reason)
        after 5000 -> error(client_user_did_not_finish)
        end,
        ok = openai:close(B)
    after
        exit(User, kill),
        demonitor(UserM, [flush])
    end.

root_supervisor_crash(_) ->
    Supervisor = whereis(openai_sup),
    {A, PidA} = new(options()),
    {B, PidB} = new(options()),
    Monitors = [{monitor(process, P), P} || P <- [Supervisor, PidA, PidB]],
    try
        exit(Supervisor, kill),
        lists:foreach(
            fun({M, P}) ->
                down(M, P)
            end,
            Monitors
        )
    after
        %% stop synchronizes with application teardown before restarting it,
        %% including when an assertion fails during crash observation.
        _ = application:stop(openai),
        {ok, _} = application:ensure_all_started(openai)
    end,
    ?assertNotEqual(Supervisor, whereis(openai_sup)),
    ?assertEqual([], children()),
    lists:foreach(
        fun(Client) ->
            ?assertMatch({error, #{kind := closed}}, openai_client:config(Client)),
            ?assertMatch({error, #{kind := closed}}, openai:with_options(Client, #{}))
        end,
        [A, B]
    ),
    {Fresh, FreshPid} = new(options()),
    lists:foreach(
        fun(Client) ->
            ok = openai:close(Client)
        end,
        [A, B]
    ),
    ?assertMatch({ok, _}, openai_client:config(Fresh)),
    ?assertEqual([FreshPid], children()),
    ok = openai:close(Fresh).

application_shutdown(_) ->
    {Client, P1} = new(options()),
    {_, P2} = new(options()),
    Monitors = [{monitor(process, P), P} || P <- [P1, P2]],
    ok = application:stop(openai),
    lists:foreach(
        fun({M, P}) ->
            down(M, P)
        end,
        Monitors
    ),
    ?assertEqual(undefined, whereis(openai_sup)),
    ?assertMatch({error, #{kind := application_not_started}}, openai:new(options())),
    {ok, _} = application:ensure_all_started(openai),
    await_children([]),
    ?assertMatch({error, #{kind := closed}}, openai:with_options(Client, #{})),
    ok = openai:close(Client),
    ?assertMatch(P when is_pid(P), whereis(gun_sup)).

application_required(_) ->
    ok = application:stop(openai),
    ?assertMatch({error, #{kind := application_not_started}}, openai:new(options())),
    ?assertEqual(undefined, whereis(openai_sup)).

startup_shutdown_race(_) ->
    Supervisor = whereis(openai_sup),
    ok = sys:suspend(Supervisor),
    {Creator, CreatorM, NewRef} = async_call(fun() ->
        openai:new(options())
    end),
    try
        await_call(Creator, Supervisor),
        ok = application:stop(openai)
    after
        resume(Supervisor)
    end,
    ?assertMatch({error, #{kind := application_not_started}}, result(NewRef)),
    down(CreatorM, Creator),
    {ok, _} = application:ensure_all_started(openai),
    ?assertEqual([], children()).

startup_waits_for_supervisor(_) ->
    Supervisor = whereis(openai_sup),
    ok = sys:suspend(Supervisor),
    {Creator, CreatorM, Ref} = async_call(fun() ->
        openai:new(options())
    end),
    try
        await_call(Creator, Supervisor),
        %% This is intentionally longer than the init timeout: queue waiting
        %% is not an initialization phase and has no overall new deadline.
        receive
            {Ref, _} -> error(unexpected_startup_reply)
        after 1100 -> ok
        end
    after
        ok = sys:resume(Supervisor)
    end,
    {ok, Client} = result(Ref),
    down(CreatorM, Creator),
    ?assertMatch({ok, _}, openai_client:config(Client)),
    ok = openai:close(Client).

unconfirmed_close(_) ->
    {Client, Pid} = new(options()),
    M = monitor(process, Pid),
    ok = sys:suspend(Pid),
    Parent = self(),
    Ref = make_ref(),
    Caller = spawn(fun() ->
        Parent ! {Ref, openai:close(Client)},
        receive
            inspect -> Parent ! {Ref, element(2, process_info(self(), messages))}
        end
    end),
    try
        ?assertMatch(
            {error, #{
                kind := timeout,
                phase := acceptance,
                close_state := unconfirmed
            }},
            result(Ref)
        )
    after
        ok = sys:resume(Pid)
    end,
    down(M, Pid),
    Caller ! inspect,
    ?assertEqual([], result(Ref)),
    ok = openai:close(Client).

confirmed_close_timeout(_) ->
    {Client, Pid} = new(options()),
    M = monitor(process, Pid),
    Gate = block_close(Pid),
    Parent = self(),
    Ref = make_ref(),
    DeriveRef = make_ref(),
    spawn(fun() ->
        Parent ! {Ref, openai:close(Client)}
    end),
    await_gate(Gate, Pid),
    try
        ?assertMatch(
            {error, #{
                kind := timeout,
                phase := termination,
                close_state := closing
            }},
            result(Ref)
        ),
        spawn(fun() ->
            Parent ! {DeriveRef, openai:with_options(Client, #{})}
        end)
    after
        Pid ! {release, Gate}
    end,
    down(M, Pid),
    ?assertMatch({error, #{kind := closed}}, result(DeriveRef)),
    ?assertMatch({error, #{kind := closed}}, openai:with_options(Client, #{})),
    ok = openai:close(Client).

close_caller_death(_) ->
    {Client, Pid} = new(options()),
    M = monitor(process, Pid),
    Gate = block_close(Pid),
    {Caller, CallerM} = spawn_monitor(fun() ->
        openai:close(Client)
    end),
    await_gate(Gate, Pid),
    try
        exit(Caller, kill),
        down(CallerM, Caller)
    after
        Pid ! {release, Gate}
    end,
    down(M, Pid),
    await_children([]),
    ok = openai:close(Client).

unexpected_call_exit(_) ->
    {Client, Pid} = new(options()),
    ok = sys:suspend(Pid),
    {Caller, CallerM, Ref} = async_call(fun() ->
        openai_client:config(Client)
    end),
    try
        await_call(Caller, Pid),
        ok = sys:terminate(Pid, {badmatch, <<"private-diagnostic-detail">>})
    after
        try
            sys:resume(Pid)
        catch
            _:_ -> ok
        end
    end,
    Error = result(Ref),
    ?assertMatch({error, #{kind := internal_error, cause := #{tag := badmatch}}}, Error),
    ?assertEqual(nomatch, binary:match(formatted(Error), <<"private-diagnostic-detail">>)),
    down(CallerM, Caller),
    ok = openai:close(Client).

unexpected_close_exit(_) ->
    {Client, Pid} = new(options()),
    Gate = block_close(Pid),
    Parent = self(),
    Ref = make_ref(),
    spawn(fun() ->
        Parent ! {Ref, openai:close(Client)}
    end),
    await_gate(Gate, Pid),
    exit(Pid, kill),
    ?assertMatch({error, #{kind := internal_error, cause := #{tag := killed}}}, result(Ref)),
    ok = openai:close(Client).

repeated_credentials(_) ->
    credential_retention(repeated).

distinct_credentials(_) ->
    credential_retention(distinct).

credential_retention(Mode) ->
    {Client, Pid} = new(options()),
    Parent = self(),
    Ref = make_ref(),
    {Producer, ProducerM} = spawn_monitor(fun() ->
        Shared = large_key(0),
        {ok, Saved} = openai:with_options(Client, #{api_key => Shared}),
        lists:foreach(
            fun(Index) ->
                Key = override_key(Mode, Index, Shared),
                {ok, Derived} = openai:with_options(Client, #{api_key => Key}),
                ?assertMatch({ok, #{api_key := Key}}, openai_client:config(Derived))
            end,
            lists:seq(1, 10000)
        ),
        Parent ! {Ref, Saved}
    end),
    Saved = result(Ref),
    down(ProducerM, Producer),
    ?assertMatch({ok, #{api_key := <<"fixture-secret-do-not-log">>}}, openai_client:config(Client)),
    {ok, SavedConfig} = openai_client:config(Saved),
    ?assertEqual(large_key(0), maps:get(api_key, SavedConfig)),
    %% Overwrite any transient last request/reply, then collect the coordinator.
    %% The saved derived handle stays live in this test, not in the coordinator.
    {ok, _} = openai_client:config(Client),
    true = erlang:garbage_collect(Pid),
    {binary, Binaries} = process_info(Pid, binary),
    ?assertEqual([], [{Id, Size} || {Id, Size, _} <- Binaries, Size >= 8192]),
    ok = openai:close(Saved).

large_key(Index) ->
    <<(binary:copy(<<"k">>, 8192))/binary, (integer_to_binary(Index))/binary>>.

override_key(repeated, _, Shared) ->
    Shared;
override_key(distinct, Index, _) ->
    large_key(Index).

nullable_options(_) ->
    Names = ["OPENAI_API_KEY", "OPENAI_ADMIN_KEY", "OPENAI_BASE_URL", "OPENAI_CUSTOM_HEADERS"],
    Saved = [{N, os:getenv(N)} || N <- Names],
    try
        true = os:putenv("OPENAI_API_KEY", "fake-env-key"),
        true = os:unsetenv("OPENAI_ADMIN_KEY"),
        true = os:putenv("OPENAI_BASE_URL", "https://env.test/v1"),
        true = os:putenv("OPENAI_CUSTOM_HEADERS", "X-Env: present"),
        {ok, C} = openai:new(#{
            api_key => null,
            base_url => null,
            default_headers => null,
            default_query => null
        }),
        try
            ?assertMatch(
                {ok, #{api_key := <<"fake-env-key">>, base_url := <<"https://env.test/v1">>}},
                openai_client:config(C)
            ),
            {ok, D} = openai:copy(C, #{
                default_headers => [{<<"X-Base">>, <<"kept">>}],
                default_query => #{<<"base">> => 1}
            }),
            true = os:putenv("OPENAI_API_KEY", "invalid\nkey"),
            true = os:putenv("OPENAI_BASE_URL", "invalid"),
            lists:foreach(
                fun(O) ->
                    {ok, E} = openai:copy(D, O),
                    {ok, Config} = openai_client:config(E),
                    ?assertEqual(<<"fake-env-key">>, maps:get(api_key, Config)),
                    ?assertEqual(<<"https://env.test/v1">>, maps:get(base_url, Config)),
                    ?assertEqual(#{<<"base">> => 1}, maps:get(default_query, Config)),
                    ?assertEqual(
                        <<"kept">>,
                        proplists:get_value(<<"X-Base">>, maps:get(default_headers, Config))
                    )
                end,
                [
                    #{
                        api_key => null,
                        base_url => null,
                        default_headers => null,
                        default_query => null
                    },
                    #{
                        api_key => <<>>,
                        base_url => <<>>,
                        set_default_headers => null,
                        set_default_query => null
                    }
                ]
            ),
            {ok, Empty} = openai:copy(D, #{
                default_headers => null,
                set_default_headers => [],
                default_query => null,
                set_default_query => #{}
            }),
            {ok, EmptyConfig} = openai_client:config(Empty),
            ?assertEqual(#{}, maps:get(default_query, EmptyConfig)),
            ?assertNot(lists:keymember(<<"X-Base">>, 1, maps:get(default_headers, EmptyConfig))),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:copy(D, #{
                    data_residency => <<"global">>, base_url => null
                })
            )
        after
            ok = openai:close(C)
        end,
        true = os:putenv("OPENAI_API_KEY", "fake-env-key"),
        true = os:putenv("OPENAI_BASE_URL", "https://env.test/v1"),
        ?assertMatch({error, #{kind := missing_credentials}}, openai:new(#{api_key => <<>>})),
        {ok, Admin} = openai:new(#{api_key => <<>>, admin_api_key => <<"fake-admin">>}),
        try
            ?assertMatch({ok, #{api_key := <<>>}}, openai_client:config(Admin))
        after
            ok = openai:close(Admin)
        end,
        Parent = self(),
        Provider = fun() ->
            Parent ! unexpected_provider,
            <<"fake">>
        end,
        {ok, P} = openai:new(#{api_key => Provider}),
        try
            {ok, Copy} = openai:copy(P, #{api_key => null}),
            ?assertMatch({ok, #{api_key := Provider}}, openai_client:config(Copy)),
            receive
                unexpected_provider -> error(provider_evaluated)
            after 0 -> ok
            end
        after
            ok = openai:close(P)
        end
    after
        lists:foreach(
            fun({N, V}) ->
                case V of
                    false -> true = os:unsetenv(N);
                    _ -> true = os:putenv(N, V)
                end
            end,
            Saved
        )
    end.

validation(_) ->
    Invalid = [omit, <<255>>, <<"bad\nkey">>, "not-a-binary"],
    lists:foreach(
        fun(Key) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                boundary_call(openai, new, [#{api_key => Key}])
            )
        end,
        Invalid
    ),
    URLs = [
        <<"http://user:password@example.test/v1">>,
        <<"wss://example.test/v1">>,
        <<"/v1">>,
        <<"https://user:password@example.test/v1">>,
        <<"https://example.test/v1?x=1">>,
        <<"https://example.test/v1#fragment">>,
        <<"https://example.test:0/v1">>,
        <<"https:///">>
    ],
    lists:foreach(
        fun(URL) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:new((options())#{base_url => URL})
            )
        end,
        URLs
    ),
    ?assertMatch({error, #{kind := invalid_argument}}, boundary_call(openai, new, [[]])),
    ?assertMatch(
        {error, #{kind := unsupported_option}},
        boundary_call(openai, new, [(options())#{unknown_option => 1000}])
    ),
    ?assertMatch(
        {error, #{kind := unsupported_option}},
        boundary_call(openai, new, [(options())#{<<"arbitrary_key">> => <<"value">>}])
    ),
    lists:foreach(
        fun(Key) ->
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                boundary_call(openai, new, [(options())#{Key => undefined}])
            )
        end,
        [<<"api_key">>, <<"base_url">>]
    ),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        boundary_call(openai, close, [not_a_handle])
    ),
    ?assertEqual([], children()),
    lists:foreach(
        fun(Value) ->
            {ok, TransportClient} = boundary_call(openai, new, [(options())#{http_client => Value}]),
            ok = openai:close(TransportClient)
        end,
        [undefined, null]
    ),
    lists:foreach(
        fun(Value) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                boundary_call(openai, new, [(options())#{http_client => Value}])
            )
        end,
        [#{}, self()]
    ),
    {ok, Client} = openai:new(options()),
    ?assertMatch({ok, _}, openai:with_options(Client, #{base_url => null})),
    ?assertMatch(
        {error, #{kind := unsupported_option}},
        boundary_call(openai, with_options, [Client, #{unknown_option => 0}])
    ),
    ?assertMatch(
        {ok, _}, boundary_call(openai, with_options, [Client, #{http_client => undefined}])
    ),
    lists:foreach(
        fun(Value) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                boundary_call(openai, with_options, [Client, #{http_client => Value}])
            )
        end,
        [null, #{}, self()]
    ),
    ?assertMatch({ok, _}, openai_client:config(Client)),
    ok = openai:close(Client).

base_url_environment(_) ->
    Original = os:getenv("OPENAI_BASE_URL"),
    try
        true = os:unsetenv("OPENAI_BASE_URL"),
        check_base_url(#{}, <<"https://api.openai.com/v1">>),
        true = os:putenv("OPENAI_BASE_URL", "https://environment.test/custom///"),
        URL = <<"https://environment.test/custom///">>,
        check_base_url(#{}, URL),
        check_base_url(#{base_url => undefined}, URL),
        {Client, _} = new(options()),
        try
            true = os:putenv("OPENAI_BASE_URL", "invalid"),
            lists:foreach(
                fun(Overrides) ->
                    {ok, Derived} = openai:with_options(Client, Overrides),
                    ?assertMatch({ok, #{base_url := URL}}, openai_client:config(Derived))
                end,
                [#{}, #{base_url => undefined}]
            ),
            check_base_url(
                #{base_url => <<"https://explicit.test/v1">>}, <<"https://explicit.test/v1">>
            ),
            ?assertMatch({error, #{kind := invalid_argument}}, openai:new(options())),
            true = os:putenv("OPENAI_BASE_URL", "https://valid.test/v1"),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:new((options())#{base_url => <<"invalid">>})
            ),
            true = os:putenv("OPENAI_BASE_URL", ""),
            ?assertMatch({error, #{kind := invalid_argument}}, openai:new(options()))
        after
            ok = openai:close(Client)
        end
    after
        case Original of
            false -> true = os:unsetenv("OPENAI_BASE_URL");
            Value -> true = os:putenv("OPENAI_BASE_URL", Value)
        end
    end.

data_residency(_) ->
    OriginalURL = <<"https://original.example/v1">>,
    {Client, _} = new((options())#{base_url => OriginalURL}),
    try
        lists:foreach(
            fun({Region, URL}) ->
                check_base_url(#{data_residency => Region}, URL),
                check_base_url(#{data_residency => Region, base_url => undefined}, URL),
                {ok, Regional} = openai:with_options(Client, #{data_residency => Region}),
                lists:foreach(
                    fun(Overrides) ->
                        {ok, Copy} = openai:with_options(Regional, Overrides),
                        ?assertMatch({ok, #{base_url := URL}}, openai_client:config(Copy))
                    end,
                    [
                        #{},
                        #{data_residency => null},
                        #{data_residency => undefined},
                        #{base_url => undefined},
                        #{data_residency => null, base_url => undefined}
                    ]
                ),
                {ok, WithUndefined} = openai:with_options(
                    Client,
                    #{data_residency => Region, base_url => undefined}
                ),
                ?assertMatch({ok, #{base_url := URL}}, openai_client:config(WithUndefined)),
                lists:foreach(
                    fun({NextRegion, NextURL}) ->
                        {ok, Next} = openai:with_options(Regional, #{data_residency => NextRegion}),
                        ?assertMatch({ok, #{base_url := NextURL}}, openai_client:config(Next)),
                        ?assertMatch({ok, #{base_url := URL}}, openai_client:config(Regional))
                    end,
                    residency_urls()
                ),
                {ok, Explicit} = openai:with_options(Regional, #{base_url => OriginalURL}),
                ?assertMatch({ok, #{base_url := OriginalURL}}, openai_client:config(Explicit)),
                lists:foreach(
                    fun(Base) ->
                        Conflict = #{data_residency => Region, base_url => Base},
                        Expected =
                            {error, #{
                                kind => invalid_argument,
                                message => <<"data_residency and base_url are mutually exclusive">>
                            }},
                        ?assertEqual(Expected, openai:new(maps:merge(options(), Conflict))),
                        ?assertEqual(Expected, openai:with_options(Client, Conflict))
                    end,
                    [null, OriginalURL]
                ),
                ?assertMatch({ok, #{base_url := OriginalURL}}, openai_client:config(Client))
            end,
            residency_urls()
        ),
        lists:foreach(
            fun(Invalid) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    boundary_call(openai, new, [(options())#{data_residency => Invalid}])
                ),
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    boundary_call(openai, with_options, [Client, #{data_residency => Invalid}])
                )
            end,
            [<<>>, <<"EU">>, <<"unknown">>, eu, omit, 42, []]
        ),
        ?assertMatch(
            {ok, _},
            boundary_call(openai, with_options, [
                Client, #{data_residency => null, base_url => null}
            ])
        )
    after
        ok = openai:close(Client)
    end.

data_residency_environment(_) ->
    Saved = os:getenv("OPENAI_BASE_URL"),
    try
        EnvURL = <<"https://environment.example/v1">>,
        true = os:putenv("OPENAI_BASE_URL", binary_to_list(EnvURL)),
        lists:foreach(
            fun(Absent) ->
                check_base_url(Absent, EnvURL)
            end,
            [#{}, #{data_residency => null}, #{data_residency => undefined}]
        ),
        {Client, _} = new(options()),
        try
            true = os:putenv("OPENAI_BASE_URL", "invalid"),
            lists:foreach(
                fun({Region, URL}) ->
                    check_base_url(#{data_residency => Region}, URL),
                    {ok, Regional} = openai:with_options(Client, #{data_residency => Region}),
                    ?assertMatch({ok, #{base_url := URL}}, openai_client:config(Regional))
                end,
                residency_urls()
            ),
            {ok, Inherited} = openai:with_options(Client, #{data_residency => null}),
            ?assertMatch({ok, #{base_url := EnvURL}}, openai_client:config(Inherited))
        after
            ok = openai:close(Client)
        end
    after
        case Saved of
            false -> true = os:unsetenv("OPENAI_BASE_URL");
            Value -> true = os:putenv("OPENAI_BASE_URL", Value)
        end
    end.

residency_urls() ->
    [
        {<<"global">>, <<"https://api.openai.com/v1">>},
        {<<"us">>, <<"https://us.api.openai.com/v1">>},
        {<<"eu">>, <<"https://eu.api.openai.com/v1">>},
        {<<"ae">>, <<"https://ae.api.openai.com/v1">>},
        {<<"au">>, <<"https://au.api.openai.com/v1">>},
        {<<"in">>, <<"https://in.api.openai.com/v1">>},
        {<<"jp">>, <<"https://jp.api.openai.com/v1">>}
    ].

check_base_url(Overrides, URL) ->
    {Client, _} = new(maps:merge(options(), Overrides)),
    try
        ?assertMatch({ok, #{base_url := URL}}, openai_client:config(Client))
    after
        ok = openai:close(Client)
    end.

environment(_) ->
    Original = os:getenv("OPENAI_API_KEY"),
    try
        true = os:putenv("OPENAI_API_KEY", "environment-fixture-key"),
        {Client, _} = new(#{}),
        ?assertMatch(
            {ok, #{api_key := <<"environment-fixture-key">>}},
            openai_client:config(Client)
        ),
        true = os:putenv("OPENAI_API_KEY", "changed-environment-key"),
        {ok, Derived} = openai:with_options(Client, #{api_key => undefined}),
        ?assertMatch(
            {ok, #{api_key := <<"environment-fixture-key">>}},
            openai_client:config(Derived)
        ),
        {ok, FromNull} = openai:new(#{api_key => null}),
        try
            ?assertMatch(
                {ok, #{api_key := <<"changed-environment-key">>}}, openai_client:config(FromNull)
            )
        after
            ok = openai:close(FromNull)
        end,
        {Explicit, _} = new(options()),
        ?assertMatch(
            {ok, #{api_key := <<"fixture-secret-do-not-log">>}},
            openai_client:config(Explicit)
        ),
        true = os:unsetenv("OPENAI_API_KEY"),
        ?assertMatch({error, #{kind := missing_credentials}}, openai:new(#{})),
        true = os:putenv("OPENAI_API_KEY", ""),
        ?assertMatch({error, #{kind := missing_credentials}}, openai:new(#{}))
    after
        case Original of
            false -> true = os:unsetenv("OPENAI_API_KEY");
            Value -> true = os:putenv("OPENAI_API_KEY", Value)
        end
    end.

private_diagnostics(_) ->
    {Client, Pid} = new(options()),
    {ok, Derived} = openai:with_options(Client, #{api_key => <<"derived-secret-do-not-log">>}),
    ?assertMatch({ok, _}, openai_client:config(Derived)),
    Diagnostic = formatted(sys:get_status(Pid)),
    ?assertEqual(nomatch, binary:match(Diagnostic, key())),
    ?assertEqual(nomatch, binary:match(Diagnostic, <<"derived-secret-do-not-log">>)),
    Redacted = openai_client:format_status(#{
        state => #{
            context => make_ref(),
            status => running,
            config => options()
        },
        message => Derived,
        log => [Derived],
        reason => {badmatch, key()}
    }),
    ?assertEqual(nomatch, binary:match(formatted(Redacted), key())),
    ?assertEqual(nomatch, binary:match(formatted(Redacted), <<"derived-secret-do-not-log">>)),
    Error = openai:with_options(Client, #{api_key => <<"derived-secret-do-not-log\n">>}),
    ?assertEqual(nomatch, binary:match(formatted(Error), <<"derived-secret">>)),
    ok = openai:close(Client).

options() ->
    #{api_key => key()}.

key() ->
    <<"fixture-secret-do-not-log">>.

%% Deliberately invalid inputs cannot be expressed by options().
%% Other tests use the statically checked facade directly.
boundary_call(Module, Function, Arguments) ->
    apply(Module, Function, Arguments).

children() ->
    lists:sort([P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)]).

%% DOWN confirms death; supervisor bookkeeping can finish later. Observe the
%% expected tree with bounded RPC barriers rather than assuming signal order.
await_children(Expected) ->
    await_children(Expected, erlang:monotonic_time(millisecond) + 1000).

await_children(Expected, Deadline) ->
    case children() of
        Expected ->
            ok;
        _ ->
            case erlang:monotonic_time(millisecond) < Deadline of
                true ->
                    erlang:yield(),
                    await_children(Expected, Deadline);
                false ->
                    error(unexpected_client_children)
            end
    end.

new(Options) ->
    Before = children(),
    {ok, Client} = openai:new(Options),
    [Pid] = children() -- Before,
    {Client, Pid}.

result(Ref) ->
    receive
        {Ref, Value} -> Value
    after 5000 -> error(result_not_received)
    end.

down(Monitor, Pid) ->
    receive
        {'DOWN', Monitor, process, Pid, _} -> ok
    after 5000 -> error(process_did_not_terminate)
    end.

%% OTP debug callbacks provide a deterministic barrier, not a production hook.
block_close(Pid) ->
    Parent = self(),
    Gate = make_ref(),
    Fun = fun(State, Event, _) ->
        Matches =
            case Event of
                {out, closing, _, _} -> true;
                _ -> false
            end,
        case Matches of
            true ->
                Parent ! {Gate, Pid},
                receive
                    {release, Gate} -> State
                after 10000 -> exit(test_barrier_timeout)
                end;
            false ->
                State
        end
    end,
    ok = sys:install(Pid, {Fun, ok}),
    Gate.

await_gate(Gate, Pid) ->
    receive
        {Gate, Pid} -> ok
    after 5000 -> error(barrier_not_reached)
    end.

%% Trace only the test caller's standard OTP request envelope, not the private
%% coordinator protocol. This barrier works even when the target is suspended.
async_call(Fun) ->
    Parent = self(),
    Ref = make_ref(),
    {Pid, Monitor} = spawn_monitor(fun() ->
        receive
            go -> Parent ! {Ref, Fun()}
        end
    end),
    1 = erlang:trace(Pid, true, [send, {tracer, self()}]),
    Pid ! go,
    {Pid, Monitor, Ref}.

await_call(Caller, Target) ->
    receive
        {trace, Caller, send, {'$gen_call', _, _}, Target} ->
            1 = erlang:trace(Caller, false, [send]),
            ok
    after 5000 -> error(call_not_sent)
    end.

resume(Pid) ->
    try
        sys:resume(Pid)
    catch
        exit:{noproc, _} -> ok
    end.

formatted(Value) ->
    iolist_to_binary(io_lib:format("~tp", [Value])).
