%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([responses_frames/1]).
-export([
    pending_send_termination/1,
    pending_send_close/1,
    message_boundaries/1,
    pinned_vectors/1,
    constructor_env/1,
    handshake_errors/1,
    slow_consumer/1,
    send_deadline/1,
    driver_crash/1,
    diagnostics/1,
    opening_shutdown/1,
    raw_exchange/1,
    routes/1,
    copy_residency/1,
    headers_credentials/1,
    lifecycle/1,
    owner_cleanup/1,
    provider_cleanup/1,
    validation/1,
    receive_timeout/1,
    peer_failures/1,
    send_capacity/1,
    receive_overflow/1,
    application_shutdown/1
]).

%% Resources of an already opened connection; fixture and Client remain
%% separate arguments so independent lifetimes stay explicit in cleanup assertions.
-type connected_resource() :: #{
    connection := openai_realtime_connection:connection(),
    peer_handler_pid := pid(),
    driver_pid := pid()
}.

suite() ->
    [{timetrap, {seconds, 60}}].

all() ->
    [
        responses_frames,
        pending_send_termination,
        pending_send_close,
        message_boundaries,
        pinned_vectors,
        constructor_env,
        handshake_errors,
        slow_consumer,
        send_deadline,
        driver_crash,
        diagnostics,
        opening_shutdown,
        raw_exchange,
        routes,
        copy_residency,
        headers_credentials,
        lifecycle,
        owner_cleanup,
        provider_cleanup,
        validation,
        receive_timeout,
        peer_failures,
        send_capacity,
        receive_overflow,
        application_shutdown
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    _ = application:stop(openai),
    ok.

pinned_vectors(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "reference.json")
    ),
    Cases = maps:get(<<"cases">>, json:decode(Bytes)),
    Names = ["OPENAI_API_KEY", "OPENAI_ADMIN_KEY", "OPENAI_CUSTOM_HEADERS"],
    Saved = [{N, os:getenv(N)} || N <- Names],
    try
        lists:foreach(
            fun(N) ->
                true = os:unsetenv(N)
            end,
            Names
        ),
        lists:foreach(
            fun(Case) ->
                try
                    pinned_case(Case)
                catch
                    _:_ -> error({pinned_ws_case, maps:get(<<"name">>, Case)})
                end
            end,
            Cases
        )
    after
        lists:foreach(
            fun
                ({N, false}) ->
                    true = os:unsetenv(N);
                ({N, V}) ->
                    true = os:putenv(N, V)
            end,
            Saved
        )
    end.

pinned_case(Case) ->
    with_fixture(fun(F) ->
        Parent = self(),
        Mode = maps:get(<<"api">>, Case, <<"fake-api">>),
        Key =
            case Mode of
                V when V =:= <<"callback">>; V =:= <<"empty">>; V =:= <<"raises">> ->
                    fun() ->
                        Parent ! vector_callback,
                        vector_provider(Mode)
                    end;
                V ->
                    V
            end,
        Base = #{
            base_url => <<"https://http.test/v1">>,
            trust_env => false,
            tls => #{cacerts => maps:get(cacerts, F)},
            organization => <<"org-fake">>,
            project => <<"proj-fake">>,
            default_headers => vector_headers(maps:get(<<"default_headers">>, Case, #{})),
            default_query => maps:get(<<"default_query">>, Case, #{}),
            admin_api_key => maps:get(<<"admin">>, Case, null)
        },
        O =
            case Key of
                null -> Base;
                _ -> Base#{api_key => Key}
            end,
        O2 =
            case maps:find(<<"ws">>, Case) of
                {ok, W} -> O#{websocket_base_url => W};
                error -> O
            end,
        {ok, C} = openai:new(O2),
        try
            {ok, Effective} = openai:copy(C, vector_copy(maps:get(<<"copy">>, Case, #{}))),
            {ok, EC} = openai_client:config(Effective),
            Options = vector_options(Case),
            Expected = maps:get(<<"sync">>, Case),
            Async = maps:get(<<"async">>, Case),
            ?assertEqual(maps:get(<<"result">>, Expected), maps:get(<<"result">>, Async)),
            case maps:find(<<"url">>, Expected) of
                {ok, ReferenceURL} ->
                    {ok, P} = openai_ws_request:prepare(EC, Options),
                    RefURI = uri_string:parse(ReferenceURL),
                    Actual = uri_string:parse(<<
                        (maps:get(url, P))/binary,
                        (string:trim(maps:get(target, P), leading, "/"))/binary
                    >>),
                    ?assertEqual(maps:get(host, RefURI), maps:get(host, Actual)),
                    ?assertEqual(maps:get(path, RefURI), maps:get(path, Actual)),
                    ?assertEqual(
                        query_groups(maps:get(query, RefURI, <<>>)),
                        query_groups(maps:get(query, Actual, <<>>))
                    );
                error ->
                    ok
            end,
            {ok, Local} = openai:copy(Effective, #{
                base_url => local_url(maps:get(base_url, EC), F),
                websocket_base_url => local_url(maps:get(websocket_base_url, EC, null), F)
            }),
            case openai_realtime:connect(Local, Options) of
                {error, #{kind := credential_provider_failed}} ->
                    ?assertEqual(<<"RuntimeError">>, maps:get(<<"result">>, Expected));
                {ok, Conn} ->
                    try
                        {H, Req} = handshake(),
                        Headers = maps:get(headers, Req),
                        ?assert(
                            vector_auth(
                                maps:get(<<"auth">>, Expected),
                                maps:get(<<"authorization">>, Headers, undefined)
                            )
                        ),
                        ?assertEqual(<<"erlang">>, maps:get(<<"x-stainless-lang">>, Headers)),
                        lists:foreach(
                            fun(Name) ->
                                case maps:find(Name, maps:get(<<"headers">>, Expected)) of
                                    {ok, V0} -> ?assertEqual(V0, maps:get(Name, Headers));
                                    error -> ok
                                end
                            end,
                            [<<"x-order">>, <<"openai-organization">>, <<"openai-project">>]
                        ),
                        ok = openai:close(C),
                        lists:foreach(
                            fun([Type, B64]) ->
                                B = base64:decode(B64),
                                Frame = {
                                    case Type of
                                        <<"text">> -> text;
                                        <<"binary">> -> binary
                                    end,
                                    B
                                },
                                ok = openai_realtime_connection:send_raw(Conn, Frame),
                                observed(H, Frame),
                                ?assertEqual(
                                    {ok, B}, openai_realtime_connection:recv_bytes(Conn, 2000)
                                )
                            end,
                            maps:get(<<"sent">>, Expected)
                        ),
                        Received = maps:get(<<"received">>, Expected),
                        H ! {send_many, [{binary, base64:decode(B64)} || B64 <- Received]},
                        lists:foreach(
                            fun(B64) ->
                                ?assertEqual(
                                    {ok, base64:decode(B64)},
                                    openai_realtime_connection:recv_bytes(Conn, 2000)
                                )
                            end,
                            Received
                        )
                    after
                        ok = openai_realtime_connection:close(Conn)
                    end
            end,
            Count = maps:get(<<"callback_calls">>, Expected),
            lists:foreach(
                fun(_) ->
                    receive
                        vector_callback -> ok
                    after 1000 -> error(no_vector_callback)
                    end
                end,
                lists:seq(1, Count)
            ),
            receive
                vector_callback -> error(extra_vector_callback)
            after 0 -> ok
            end
        after
            ok = openai:close(C)
        end
    end).

vector_provider(<<"raises">>) ->
    error(<<"private-vector-reason">>);
vector_provider(<<"empty">>) ->
    <<>>;
vector_provider(_) ->
    <<"fake-callback">>.

vector_auth(Label, Value) ->
    Expected =
        case Label of
            <<"absent">> -> undefined;
            <<"api">> -> <<"Bearer fake-api">>;
            <<"callback">> -> <<"Bearer fake-callback">>;
            <<"client">> -> <<"Bearer fake-client">>;
            <<"extra">> -> <<"Bearer fake-extra">>
        end,
    Expected =:= Value.

vector_headers(List) when is_list(List) ->
    [
        {K,
            case V of
                <<"__omit__">> -> omit;
                _ -> V
            end}
     || [K, V] <- List
    ];
vector_headers(Map) ->
    [
        {K,
            case V of
                <<"__omit__">> -> omit;
                _ -> V
            end}
     || {K, V} <- lists:sort(maps:to_list(Map))
    ].

vector_copy(Map) ->
    maps:from_list([
        {
            case K of
                <<"data_residency">> -> data_residency;
                <<"websocket_base_url">> -> websocket_base_url
            end,
            V
        }
     || {K, V} <- maps:to_list(Map)
    ]).

vector_options(Case) ->
    maps:from_list([
        {Atom,
            case Atom of
                extra_headers -> vector_headers(V);
                _ -> V
            end}
     || {Name, Atom} <- [
            {<<"model">>, model},
            {<<"call_id">>, call_id},
            {<<"extra_query">>, extra_query},
            {<<"extra_headers">>, extra_headers}
        ],
        {ok, V} <- [maps:find(Name, Case)]
    ]).

local_url(null, _) ->
    null;
local_url(<<>>, _) ->
    <<>>;
local_url(URL, F) ->
    U = uri_string:parse(URL),
    L = uri_string:parse(maps:get(url, F)),
    uri_string:recompose(U#{host := maps:get(host, L), port => maps:get(port, L)}).

query_groups(<<>>) ->
    #{};
query_groups(Q) ->
    lists:foldl(
        fun({K, V}, A) ->
            A#{K => maps:get(K, A, []) ++ [V]}
        end,
        #{},
        uri_string:dissect_query(Q)
    ).

pending_send_termination(_) ->
    lists:foreach(
        fun(Mode) ->
            with_fixture(fun(F) ->
                {ok, C} = openai:new(options(F)),
                Parent = self(),
                Before = children(),
                Owner = spawn(fun() ->
                    {ok, Conn} = openai_realtime:connect(C, #{}),
                    Parent ! {termination_connection, self(), Conn},
                    receive
                        finish -> ok
                    end
                end),
                try
                    Conn =
                        receive
                            {termination_connection, Owner, V} -> V
                        after 3000 -> error(no_connection)
                        end,
                    {H, _} = handshake(),
                    [D] = children() -- Before,
                    Resources = resource_monitors(D),
                    #{gun := {G, _}} = sys:get_state(D),
                    #{socket := Socket} = gun:info(G),
                    ok = sys:suspend(G),
                    try
                        Sender = spawn(fun() ->
                            Parent !
                                {terminated_send, self(),
                                    openai_realtime_connection:send_raw(
                                        Conn, {text, <<"pending">>}
                                    )}
                        end),
                        await(fun() ->
                            maps:is_key(active, sys:get_state(D))
                        end),
                        Expected =
                            case Mode of
                                owner ->
                                    exit(Owner, kill),
                                    cancelled;
                                shutdown ->
                                    ok = application:stop(openai),
                                    closed;
                                peer ->
                                    HM = monitor(process, H),
                                    H ! abort,
                                    downs([{H, HM}]),
                                    await(fun() ->
                                        case ssl:connection_information(Socket) of
                                            {error, closed} -> true;
                                            _ -> false
                                        end
                                    end),
                                    ok = sys:resume(G),
                                    connection_error
                            end,
                        receive
                            {terminated_send, Sender, R} ->
                                ?assertMatch({error, #{kind := Expected}}, R)
                        after 3000 -> error(no_send_failure)
                        end,
                        ok = openai_realtime_connection:close(Conn),
                        downs(Resources),
                        case Mode of
                            shutdown -> {ok, _} = application:ensure_all_started(openai);
                            _ -> ok
                        end
                    after
                        _ =
                            try
                                sys:resume(G)
                            catch
                                exit:_ -> ok
                            end
                    end
                after
                    exit(Owner, kill),
                    {ok, _} = application:ensure_all_started(openai),
                    ok = openai:close(C)
                end
            end)
        end,
        [owner, shutdown, peer]
    ).

pending_send_close(_) ->
    with_connection(fun(_F, _C, #{connection := Conn, peer_handler_pid := H, driver_pid := D}) ->
        #{gun := {G, _}} = sys:get_state(D),
        Resources = resource_monitors(D),
        ok = sys:suspend(G),
        Parent = self(),
        try
            spawn(fun() ->
                Parent !
                    {pending_send,
                        openai_realtime_connection:send_raw(Conn, {text, <<"pending-close">>})}
            end),
            await(fun() ->
                maps:is_key(active, sys:get_state(D))
            end),
            spawn(fun() ->
                Parent ! {pending_close, openai_realtime_connection:close(Conn)}
            end),
            receive
                {pending_send, R} -> ?assertMatch({error, #{kind := closed}}, R)
            after 2000 -> error(send_not_interrupted)
            end,
            %% Unwind artificial Gun suspension after proving interruption;
            %% autonomous dispatch cleanup is separately checked by send_deadline.
            ok = sys:resume(G),
            receive
                {pending_close, ok} -> ok
            after 3000 -> error(close_not_confirmed)
            end,
            downs(Resources),
            ?assert(is_pid(H))
        after
            _ =
                try
                    sys:resume(G)
                catch
                    exit:_ -> ok
                end
        end
    end).

message_boundaries(_) ->
    _ = with_connection(fun(
        _F, _C, #{connection := Conn, peer_handler_pid := _H, driver_pid := _D}
    ) ->
        ?assertMatch(
            {error, #{kind := body_too_large}},
            openai_realtime_connection:send_raw(Conn, {binary, binary:copy(<<0>>, 1048577)})
        ),
        B = binary:copy(<<0>>, 1048576),
        ok = openai_realtime_connection:send_raw(Conn, {binary, B}),
        {ok, R} = openai_realtime_connection:recv_bytes(Conn, 3000),
        ?assert(byte_size(R) =:= 1048576 andalso crypto:hash(sha256, R) =:= crypto:hash(sha256, B))
    end),
    with_connection(fun(_F, _C, #{connection := Conn, peer_handler_pid := H, driver_pid := D}) ->
        H ! {send_many, [{binary, binary:copy(<<0>>, 1048576)}, {binary, <<1>>}]},
        await(fun() ->
            maps:get(stage, sys:get_state(D)) =:= terminal
        end),
        {ok, B} = openai_realtime_connection:recv_bytes(Conn, 0),
        ?assertEqual(1048576, byte_size(B)),
        ?assertMatch(
            {error, #{kind := capacity_exceeded}}, openai_realtime_connection:recv_bytes(Conn, 0)
        )
    end).

constructor_env(_) ->
    Name = "OPENAI_BASE_URL",
    Saved = os:getenv(Name),
    try
        true = os:putenv(Name, "https://environment.test/custom"),
        {ok, C} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
        try
            {ok, Config} = openai_client:config(C),
            {ok, P} = openai_ws_request:prepare(Config, #{}),
            ?assertEqual(<<"https://environment.test/">>, maps:get(url, P)),
            ?assertEqual(<<"/custom/realtime">>, maps:get(target, P)),
            {ok, D} = openai:copy(C, #{
                websocket_base_url => <<"wss://explicit.test/own///?x=1&x=2">>
            }),
            true = os:putenv(Name, "https://changed.test/path"),
            {ok, E} = openai:copy(D, #{websocket_base_url => undefined}),
            {ok, EC} = openai_client:config(E),
            {ok, EP} = openai_ws_request:prepare(EC, #{}),
            ?assertEqual(<<"/own/realtime?x=1&x=2">>, maps:get(target, EP)),
            {ok, Empty} = openai:new(#{
                api_key => <<"fake">>, trust_env => false, websocket_base_url => <<>>
            }),
            try
                {ok, CC} = openai_client:config(Empty),
                {ok, PP} = openai_ws_request:prepare(CC, #{}),
                ?assertEqual(<<"/path/realtime">>, maps:get(target, PP))
            after
                ok = openai:close(Empty)
            end
        after
            ok = openai:close(C)
        end
    after
        case Saved of
            false -> true = os:unsetenv(Name);
            V -> true = os:putenv(Name, V)
        end
    end.

handshake_errors(_) ->
    with_fixture(fun(F) ->
        URL = maps:get(url, F),
        {ok, C} = openai:new((options(F))#{websocket_base_url => <<URL/binary, "v1?reject=401">>}),
        try
            R = openai_realtime:connect(C, #{}),
            ?assertMatch(
                {error, #{
                    kind := authentication_error,
                    status := 401,
                    request_id := <<"fixture-ws-rejected">>,
                    body := #{<<"message">> := _},
                    raw_body := _
                }},
                R
            ),
            _ = with_fixture(fun(Other) ->
                {ok, Wrong} = openai:copy(C, #{
                    tls => #{cacerts => maps:get(cacerts, Other)}, websocket_base_url => URL
                }),
                ?assertMatch(
                    {error, #{kind := connection_error}}, openai_realtime:connect(Wrong, #{})
                )
            end),
            {ok, WrongHost} = openai:copy(C, #{websocket_base_url => maps:get(wrong_host, F)}),
            ?assertMatch(
                {error, #{kind := connection_error}}, openai_realtime:connect(WrongHost, #{})
            )
        after
            ok = openai:close(C)
        end
    end).

slow_consumer(_) ->
    with_connection(fun(_F, _C, #{connection := Conn, peer_handler_pid := H, driver_pid := D}) ->
        #{gun := {G, _}} = sys:get_state(D),
        #{socket := Socket} = gun:info(G),
        H ! {send, {text, <<"one">>}},
        await(fun() ->
            length(maps:get(queue, sys:get_state(D))) =:= 1
        end),
        {ok, Stats} = ssl:getstat(Socket, [recv_oct]),
        Before = proplists:get_value(recv_oct, Stats),
        %% Server may now send; wait for received transport bytes, not merely
        %% permission or absence of receive. Gun credit is still exhausted.
        H ! {send, {text, <<"two">>}},
        await(fun() ->
            {ok, S} = ssl:getstat(Socket, [recv_oct]),
            proplists:get_value(recv_oct, S) > Before
        end),
        ?assertEqual([<<"one">>], maps:get(queue, sys:get_state(D))),
        ?assertEqual({ok, <<"one">>}, openai_realtime_connection:recv_bytes(Conn, 2000)),
        ?assertEqual({ok, <<"two">>}, openai_realtime_connection:recv_bytes(Conn, 2000))
    end).

send_deadline(_) ->
    with_connection(fun(_F, _C, #{connection := Conn, peer_handler_pid := H, driver_pid := D}) ->
        Resources = resource_monitors(D),
        HM = monitor(process, H),
        #{gun := {G, _}} = sys:get_state(D),
        ok = sys:suspend(G),
        Parent = self(),
        try
            spawn(fun() ->
                Parent !
                    {send_timeout, openai_realtime_connection:send_raw(Conn, {text, <<"pending">>})}
            end),
            receive
                {send_timeout, R} -> ?assertMatch({error, #{kind := timeout, phase := write}}, R)
            after 12000 -> error(no_send_deadline)
            end,
            %% No resume before result or DOWN: this blocks Gun dispatch, not a
            %% real TCP write or an artificially suspended TLS sender.
            downs([{H, HM} | Resources])
        after
            _ =
                try
                    sys:resume(G)
                catch
                    exit:_ -> ok
                end
        end
    end).

driver_crash(_) ->
    with_connection(fun(_F, C, #{connection := _Conn, peer_handler_pid := H, driver_pid := D}) ->
        Resources = resource_monitors(D),
        HM = monitor(process, H),
        spawn(fun() ->
            await(fun() ->
                maps:is_key(receiver, sys:get_state(D))
            end),
            exit(D, kill)
        end),
        ?assertMatch(
            {error, #{kind := internal_error}}, openai_realtime_connection:recv_bytes(_Conn)
        ),
        downs([{H, HM} | Resources]),
        false = openai:is_closed(C)
    end).

diagnostics(_) ->
    with_connection(fun(_F, _C, #{connection := _Conn, peer_handler_pid := _H, driver_pid := D}) ->
        B = iolist_to_binary(io_lib:format("~p", [sys:get_status(D)])),
        ?assertEqual(nomatch, binary:match(B, <<"fake-test-key">>)),
        ?assertEqual(nomatch, binary:match(B, <<"Bearer">>))
    end).

opening_shutdown(_) ->
    with_fixture(fun(F) ->
        Parent = self(),
        Before = children(),
        {ok, C} = openai:new((options(F))#{
            api_key => fun() ->
                Parent ! {stopping_provider, self()},
                receive
                    never -> <<"fake">>
                end
            end
        }),
        Owner = spawn(fun() ->
            Parent ! {opening_stopped, openai_realtime:connect(C, #{total_timeout_ms => null})}
        end),
        try
            P =
                receive
                    {stopping_provider, Pid} -> Pid
                after 2000 -> error(no_provider)
                end,
            PM = monitor(process, P),
            New = children() -- Before,
            Ms = [{N, monitor(process, N)} || N <- New],
            ok = application:stop(openai),
            receive
                {opening_stopped, R} -> ?assertMatch({error, #{kind := closed}}, R)
            after 2000 -> error(no_opening_result)
            end,
            downs([{P, PM} | Ms]),
            {ok, _} = application:ensure_all_started(openai)
        after
            exit(Owner, kill),
            {ok, _} = application:ensure_all_started(openai),
            ok = openai:close(C)
        end
    end).

raw_exchange(_) ->
    with_connection(fun(
        _F, _C, #{connection := Connection, peer_handler_pid := H, driver_pid := D}
    ) ->
        lists:foreach(
            fun(Frame = {_, Bytes}) ->
                ok = openai_realtime_connection:send_raw(Connection, Frame),
                observed(H, Frame),
                ?assertEqual({ok, Bytes}, openai_realtime_connection:recv_bytes(Connection, 2000))
            end,
            [
                {text, <<" {\"type\":\"error\",\"text\":\"東京🙂\"} \n"/utf8>>},
                {binary, <<0, 255>>},
                {binary, <<>>}
            ]
        ),
        Parent = self(),
        spawn(fun() ->
            Parent ! {non_owner, openai_realtime_connection:recv_bytes(Connection, 0)}
        end),
        receive
            {non_owner, R} -> ?assertMatch({error, #{kind := not_owner}}, R)
        after 2000 -> error(no_result)
        end,
        Resources = resource_monitors(D),
        ok = openai_realtime_connection:close(Connection),
        downs(Resources),
        ok = openai_realtime_connection:close(Connection)
    end).

routes(_) ->
    with_fixture(fun(F) ->
        URL = maps:get(url, F),
        {ok, C} = openai:new((options(F))#{
            base_url => <<"https://example.invalid/rest">>,
            websocket_base_url => <<URL/binary, "customer/a%20b///?route=x&route=y&priority=url">>,
            default_query => #{
                <<"tag">> => [<<"a">>, <<"b">>],
                <<"priority">> => <<"default">>,
                <<"filter">> => #{<<"old">> => 1}
            }
        }),
        try
            {ok, Conn} = openai_realtime:connect(C, #{
                model => <<"first">>,
                call_id => <<"last">>,
                extra_query => [
                    {<<"model">>, <<"override">>},
                    {<<"priority">>, null},
                    {<<"filter">>, #{<<"new">> => 2}},
                    {<<"n">>, [<<"one">>, <<"two">>]},
                    {<<"repeat">>, <<"x">>},
                    {<<"repeat">>, <<"y">>}
                ]
            }),
            try
                {H, Req} = handshake(),
                ?assertEqual(<<"/customer/a%20b/realtime">>, maps:get(path, Req)),
                Q = uri_string:dissect_query(maps:get(query, Req)),
                ?assertEqual([<<"x">>, <<"y">>], [V || {<<"route">>, V} <- Q]),
                ?assertEqual([<<"one">>, <<"two">>], [V || {<<"n">>, V} <- Q]),
                ?assertEqual([<<"a">>, <<"b">>], [V || {<<"tag[]">>, V} <- Q]),
                ?assertEqual(<<>>, proplists:get_value(<<"priority">>, Q)),
                ?assertEqual(undefined, proplists:get_value(<<"filter[old]">>, Q)),
                ?assertEqual(<<"2">>, proplists:get_value(<<"filter[new]">>, Q)),
                ?assertEqual(<<"override">>, proplists:get_value(<<"model">>, Q)),
                ?assertEqual(<<"last">>, proplists:get_value(<<"call_id">>, Q)),
                H ! {send, {text, <<"route-ok">>}},
                ?assertEqual(
                    {ok, <<"route-ok">>}, openai_realtime_connection:recv_bytes(Conn, 2000)
                )
            after
                ok = openai_realtime_connection:close(Conn)
            end
        after
            ok = openai:close(C)
        end
    end).

copy_residency(_) ->
    with_fixture(fun(F) ->
        {ok, C} = openai:new((options(F))#{websocket_base_url => <<"wss://custom.test/customer">>}),
        try
            lists:foreach(
                fun(Region) ->
                    {ok, D} = openai:copy(C, #{data_residency => Region}),
                    {ok, DC} = openai_client:config(D),
                    ?assertEqual(null, maps:get(websocket_base_url, DC)),
                    {ok, P} = openai_ws_request:prepare(DC, #{}),
                    ?assertEqual(<<"/v1/realtime">>, maps:get(target, P))
                end,
                [<<"global">>, <<"us">>, <<"eu">>, <<"ae">>, <<"au">>, <<"in">>, <<"jp">>]
            ),
            lists:foreach(
                fun(Value) ->
                    {ok, D} = openai:copy(C, #{websocket_base_url => Value}),
                    {ok, DC} = openai_client:config(D),
                    ?assertEqual(<<"wss://custom.test/customer">>, maps:get(websocket_base_url, DC))
                end,
                [null, undefined, <<>>]
            ),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:copy(C, #{data_residency => <<"eu">>, websocket_base_url => <<>>})
            ),
            {ok, Original} = openai_client:config(C),
            ?assertEqual(<<"wss://custom.test/customer">>, maps:get(websocket_base_url, Original))
        after
            ok = openai:close(C)
        end
    end).

headers_credentials(_) ->
    with_api_env_absent(fun headers_credentials/0).

headers_credentials() ->
    with_fixture(fun(F) ->
        Parent = self(),
        {ok, C} = openai:new((options(F))#{
            api_key => fun() ->
                Parent ! callback,
                <<"fake-provider">>
            end,
            admin_api_key => <<"never-admin">>,
            organization => <<"org-fake">>,
            project => <<"proj-fake">>,
            default_headers => [{<<"X-Client">>, <<"client">>}, {<<"X-Order">>, <<"default">>}]
        }),
        try
            lists:foreach(
                fun({Header, Expected}) ->
                    Extra =
                        case Header of
                            none -> [];
                            _ -> [{<<"aUtHoRiZaTiOn">>, Header}]
                        end,
                    {ok, Conn} = openai_realtime:connect(C, #{
                        extra_headers => Extra ++ [{<<"x-order">>, <<"request">>}]
                    }),
                    try
                        {_, Req} = handshake(),
                        H = maps:get(headers, Req),
                        ?assert(Expected =:= maps:get(<<"authorization">>, H, absent)),
                        ?assertEqual(<<"client">>, maps:get(<<"x-client">>, H)),
                        ?assertEqual(<<"request">>, maps:get(<<"x-order">>, H)),
                        ?assertEqual(<<"org-fake">>, maps:get(<<"openai-organization">>, H)),
                        receive
                            callback -> ok
                        after 1000 -> error(no_callback)
                        end
                    after
                        ok = openai_realtime_connection:close(Conn)
                    end
                end,
                [
                    {none, <<"Bearer fake-provider">>},
                    {<<"Bearer fake-override">>, <<"Bearer fake-override">>},
                    {omit, absent}
                ]
            ),
            {ok, Admin} = openai:new((maps:remove(api_key, options(F)))#{
                admin_api_key => <<"fake-admin">>
            }),
            try
                {ok, Anonymous} = openai_realtime:connect(Admin, #{}),
                try
                    {_, Req0} = handshake(),
                    ?assertNot(maps:is_key(<<"authorization">>, maps:get(headers, Req0)))
                after
                    ok = openai_realtime_connection:close(Anonymous)
                end
            after
                ok = openai:close(Admin)
            end
        after
            ok = openai:close(C)
        end
    end).

lifecycle(_) ->
    with_fixture(fun(F) ->
        {ok, C} = openai:new(options(F)),
        {ok, D} = openai:copy(C, #{}),
        {ok, A} = openai_realtime:connect(C, #{}),
        {HA, _} = handshake(),
        {ok, B} = openai_realtime:connect(D, #{}),
        {HB, _} = handshake(),
        try
            ok = openai_realtime_connection:close(B),
            false = openai:is_closed(C),
            {ok, _} = openai:get(C, <<"/models">>, #{response_mode => json}),
            ok = openai:close(D),
            ?assertMatch({error, #{kind := closed}}, openai_realtime:connect(C, #{})),
            HA ! {send, {text, <<"after-http-close">>}},
            ?assertEqual(
                {ok, <<"after-http-close">>}, openai_realtime_connection:recv_bytes(A, 2000)
            ),
            ok = openai_realtime_connection:send_raw(A, {text, <<"still-usable">>}),
            observed(HA, {text, <<"still-usable">>}),
            ?assertEqual({ok, <<"still-usable">>}, openai_realtime_connection:recv_bytes(A, 2000)),
            ?assert(is_pid(HB))
        after
            ok = openai_realtime_connection:close(A),
            ok = openai_realtime_connection:close(B),
            ok = openai:close(C)
        end
    end).

owner_cleanup(_) ->
    with_fixture(fun(F) ->
        {ok, C} = openai:new(options(F)),
        Parent = self(),
        Before = children(),
        Owner = spawn(fun() ->
            {ok, Conn} = openai_realtime:connect(C, #{}),
            Parent ! {owned, self(), Conn},
            receive
                stop -> ok
            end
        end),
        try
            receive
                {owned, Owner, _} -> ok
            after 3000 -> error(no_connection)
            end,
            {H, _} = handshake(),
            HM = monitor(process, H),
            [D] = children() -- Before,
            Resources = resource_monitors(D),
            exit(Owner, kill),
            downs([{H, HM} | Resources]),
            false = openai:is_closed(C)
        after
            exit(Owner, kill),
            ok = openai:close(C)
        end
    end).

provider_cleanup(_) ->
    with_fixture(fun(F) ->
        Parent = self(),
        {ok, C} = openai:new((options(F))#{
            api_key => fun() ->
                Parent ! {provider, self()},
                receive
                    finish -> <<"fake">>
                end
            end
        }),
        try
            ?assertMatch(
                {error, #{kind := timeout, phase := total}},
                openai_realtime:connect(C, #{total_timeout_ms => 0})
            ),
            receive
                {provider, _} -> error(callback_after_zero_total)
            after 0 -> ok
            end,
            Before = children(),
            Owner = spawn(fun() ->
                Parent ! {result, openai_realtime:connect(C, #{total_timeout_ms => null})}
            end),
            P =
                receive
                    {provider, Pid} -> Pid
                after 2000 -> error(no_provider)
                end,
            [D] = children() -- Before,
            PM = monitor(process, P),
            DM = monitor(process, D),
            exit(Owner, kill),
            downs([{P, PM}, {D, DM}]),
            Self = self(),
            spawn(fun() ->
                Self ! {timed, openai_realtime:connect(C, #{total_timeout_ms => 30})}
            end),
            P2 =
                receive
                    {provider, Pid2} -> Pid2
                after 2000 -> error(no_provider)
                end,
            M2 = monitor(process, P2),
            receive
                {timed, R} -> ?assertMatch({error, #{kind := timeout, phase := total}}, R)
            after 3000 -> error(no_timeout)
            end,
            downs([{P2, M2}]),
            {ok, Bad} = openai:copy(C, #{
                api_key => fun provider_failure/0
            }),
            R2 = openai_realtime:connect(Bad, #{extra_headers => [{<<"Authorization">>, omit}]}),
            ?assertMatch({error, #{kind := credential_provider_failed}}, R2),
            ?assertEqual(
                nomatch,
                binary:match(
                    iolist_to_binary(io_lib:format("~p", [R2])), <<"private-provider-reason">>
                )
            ),
            {ok, ExitProvider} = openai:copy(C, #{api_key => fun provider_exit/0}),
            ?assertMatch(
                {error, #{kind := credential_provider_failed}},
                openai_realtime:connect(ExitProvider, #{})
            )
        after
            ok = openai:close(C)
        end
    end).

validation(_) ->
    with_connection(fun(F, C, #{connection := Conn, peer_handler_pid := _H, driver_pid := _D}) ->
        lists:foreach(
            fun(O) ->
                ?assertMatch({error, _}, openai_realtime:connect(C, O))
            end,
            [
                #{websocket_connection_options => #{max_size => null}},
                #{on_reconnecting => true},
                #{max_retries => 1},
                #{model => null}
            ]
        ),
        {ok, P} = openai:copy(C, #{proxy => <<"https://localhost:443">>}),
        ?assertMatch({error, #{kind := unsupported_option}}, openai_realtime:connect(P, #{})),
        Parent = self(),
        {ok, PB} = openai:copy(P, #{
            api_key => fun() ->
                Parent ! forbidden_callback,
                <<"fake">>
            end
        }),
        ?assertMatch({error, #{kind := unsupported_option}}, openai_realtime:connect(PB, #{})),
        receive
            forbidden_callback -> error(callback_before_validation)
        after 0 -> ok
        end,
        {ok, CC} = openai_client:config(C),
        Transport = maps:get(transport, CC),
        ?assertMatch(
            {error, #{kind := unsupported_option}},
            openai_ws_request:prepare(
                CC#{transport := Transport#{tls := [{certs_keys, []} | maps:get(tls, Transport)]}},
                #{}
            )
        ),
        lists:foreach(
            fun(URL) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai:new((options(F))#{websocket_base_url => URL})
                )
            end,
            [
                <<"ws://localhost">>,
                <<"http://localhost">>,
                <<"wss://a/x/%2E%2e/y">>,
                <<"wss://a/x%xy">>
            ]
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_realtime_connection:close(Conn, #{code => 1006})
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_realtime_connection:send_raw(Conn, {text, <<255>>})
        )
    end).

receive_timeout(_) ->
    with_connection(fun(_F, _C, #{connection := Conn, peer_handler_pid := H, driver_pid := D}) ->
        ?assertMatch({error, #{kind := timeout}}, openai_realtime_connection:recv_bytes(Conn, 0)),
        ?assertMatch({error, #{kind := timeout}}, openai_realtime_connection:recv_bytes(Conn, 10)),
        ?assertNot(maps:is_key(receiver, sys:get_state(D))),
        H ! {send, {text, <<"after-timeout">>}},
        ?assertEqual({ok, <<"after-timeout">>}, openai_realtime_connection:recv_bytes(Conn, 2000)),
        Parent = self(),
        spawn(fun() ->
            Parent ! {closed, openai_realtime_connection:close(Conn)}
        end),
        ?assertMatch({error, #{kind := closed}}, openai_realtime_connection:recv_bytes(Conn)),
        receive
            {closed, ok} -> ok
        after 3000 -> error(no_close)
        end
    end).

peer_failures(_) ->
    lists:foreach(
        fun({Frame, Kind}) ->
            with_connection(fun(
                _F, _C, #{connection := Conn, peer_handler_pid := H, driver_pid := _D}
            ) ->
                H ! {send, Frame},
                ?assertMatch(
                    {error, #{kind := Kind, ws_close := #{code := _, reason := <<"peer">>}}},
                    openai_realtime_connection:recv_bytes(Conn, 2000)
                )
            end)
        end,
        [{{close, 1000, <<"peer">>}, closed}, {{close, 1011, <<"peer">>}, connection_error}]
    ),
    with_connection(fun(_F, _C, #{connection := Conn, peer_handler_pid := H, driver_pid := _D}) ->
        H ! abort,
        ?assertMatch(
            {error, #{kind := connection_error}}, openai_realtime_connection:recv_bytes(Conn, 2000)
        )
    end).

send_capacity(_) ->
    with_connection(fun(_F, _C, #{connection := Conn, peer_handler_pid := H, driver_pid := D}) ->
        #{gun := {G, _}} = sys:get_state(D),
        ok = sys:suspend(G),
        Parent = self(),
        try
            lists:foreach(
                fun(N) ->
                    spawn(fun() ->
                        Parent !
                            {sent, N, openai_realtime_connection:send_raw(Conn, {binary, <<N>>})}
                    end)
                end,
                lists:seq(1, 8)
            ),
            await(fun() ->
                S = sys:get_state(D),
                length(maps:get(sends, S)) +
                    case maps:is_key(active, S) of
                        true -> 1;
                        false -> 0
                    end =:= 8
            end),
            ?assertMatch(
                {error, #{kind := capacity_exceeded}},
                openai_realtime_connection:send_raw(Conn, {text, <<"rejected">>})
            ),
            ok = sys:resume(G),
            lists:foreach(
                fun(N) ->
                    receive
                        {sent, N, ok} -> ok
                    after 3000 -> error(no_send_ack)
                    end
                end,
                lists:seq(1, 8)
            ),
            lists:foreach(
                fun(_) ->
                    ?assertMatch({ok, <<_>>}, openai_realtime_connection:recv_bytes(Conn, 2000))
                end,
                lists:seq(1, 8)
            ),
            ok = openai_realtime_connection:send_raw(Conn, {text, <<"recovered">>}),
            observed(H, {text, <<"recovered">>})
        after
            _ =
                try
                    sys:resume(G)
                catch
                    exit:_ -> ok
                end
        end
    end).

-spec provider_failure() -> no_return().
provider_failure() ->
    error(<<"private-provider-reason">>).

-spec provider_exit() -> no_return().
provider_exit() ->
    exit(<<"private-provider-exit">>).

receive_overflow(_) ->
    _ = with_connection(fun(_F, _C, #{connection := Conn, peer_handler_pid := H, driver_pid := D}) ->
        Resources = resource_monitors(D),
        H ! {send_many, [{text, <<N>>} || N <- lists:seq(1, 17)]},
        await(fun() ->
            maps:get(stage, sys:get_state(D)) =:= terminal
        end),
        downs([R || R = {P, _} <- Resources, P =/= D]),
        lists:foreach(
            fun(_) ->
                ?assertMatch({ok, _}, openai_realtime_connection:recv_bytes(Conn, 0))
            end,
            lists:seq(1, 16)
        ),
        ?assertMatch(
            {error, #{kind := capacity_exceeded}}, openai_realtime_connection:recv_bytes(Conn, 0)
        )
    end),
    with_connection(fun(_F, _C, #{connection := Conn, peer_handler_pid := H, driver_pid := _D}) ->
        H ! {send, {binary, binary:copy(<<0>>, 1048577)}},
        ?assertMatch(
            {error, #{kind := body_too_large}}, openai_realtime_connection:recv_bytes(Conn, 3000)
        )
    end).

application_shutdown(_) ->
    with_connection(fun(_F, C, #{connection := Conn, peer_handler_pid := H, driver_pid := D}) ->
        Resources = resource_monitors(D),
        HM = monitor(process, H),
        ok = openai:close(C),
        Parent = self(),
        spawn(fun() ->
            Parent ! {stopped, application:stop(openai)}
        end),
        ?assertMatch({error, #{kind := closed}}, openai_realtime_connection:recv_bytes(Conn)),
        receive
            {stopped, ok} -> ok
        after 5000 -> error(no_shutdown)
        end,
        downs([{H, HM} | Resources]),
        {ok, _} = application:ensure_all_started(openai)
    end).

-spec with_connection(fun((map(), openai:client(), connected_resource()) -> any())) -> any().
with_connection(Fun) ->
    with_fixture(fun(F) ->
        {ok, C} = openai:new(options(F)),
        Before = children(),
        try
            {ok, Conn} = openai_realtime:connect(C, #{}),
            [D] = children() -- Before,
            {H, _} = handshake(),
            try
                Fun(F, C, #{connection => Conn, peer_handler_pid => H, driver_pid => D})
            after
                ok = openai_realtime_connection:close(Conn)
            end
        after
            ok = openai:close(C)
        end
    end).

with_fixture(Fun) ->
    F = openai_https_fixture:start(#{observer => self()}),
    try
        Fun(F)
    after
        ok = openai_https_fixture:stop(F)
    end.

with_api_env_absent(Fun) ->
    Saved = os:getenv("OPENAI_API_KEY"),
    try
        true = os:unsetenv("OPENAI_API_KEY"),
        Fun()
    after
        case Saved of
            false -> true = os:unsetenv("OPENAI_API_KEY");
            V -> true = os:putenv("OPENAI_API_KEY", V)
        end
    end.

options(F) ->
    #{
        api_key => <<"fake-test-key">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        trust_env => false
    }.

handshake() ->
    receive
        {fixture_ws, _, {request, Req}} ->
            receive
                {fixture_ws, H, ready} -> {H, Req}
            after 2000 -> error(no_ready)
            end
    after 3000 -> error(no_handshake)
    end.

observed(H, Frame) ->
    receive
        {fixture_ws, H, Frame} -> ok
    after 2000 -> error(no_observed_frame)
    end.

children() ->
    lists:sort([P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)]).

resource_monitors(D) ->
    S = sys:get_state(D),
    [{P, monitor(process, P)} || P <- [D | [P || K <- [worker, gun], {P, _} <- [maps:get(K, S)]]]].

downs(Resources) ->
    lists:foreach(
        fun({P, M}) ->
            receive
                {'DOWN', M, process, P, _} -> ok
            after 5000 -> error(resource_not_down)
            end
        end,
        Resources
    ).

await(Fun) ->
    await(Fun, erlang:monotonic_time(millisecond) + 3000).

await(Fun, Deadline) ->
    case Fun() of
        true ->
            ok;
        false ->
            case erlang:monotonic_time(millisecond) < Deadline of
                true -> await(Fun, Deadline);
                false -> error(no_state_transition)
            end
    end.

-doc "Public stable/Beta Responses WSS frames match pinned offline bytes; raw receive/timeout/neighbor behavior and correlated driver DOWN cleanup use a local TLS peer only.".
responses_frames(Config) ->
    {ok, Vectors} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "ws-reference.json")
    ),
    #{<<"rows">> := Rows} = json:decode(Vectors),
    Fixture = openai_https_fixture:start(#{observer => self()}),
    {ok, Client} = responses_fixture_client(Fixture),
    try
        lists:foreach(
            fun(Row) ->
                Module =
                    case maps:get(<<"namespace">>, Row) of
                        <<"stable">> -> openai_responses_connection;
                        <<"beta">> -> openai_beta_responses_connection
                    end,
                BeforeDrivers = children(),
                {ok, Connection} = responses_frame_connection(Module, Client),
                [Driver] = children() -- BeforeDrivers,
                Monitor = monitor(process, Driver),
                receive
                    {fixture_ws, _, {request, #{path := <<"/v1/responses">>, headers := Headers}}} ->
                        ?assertEqual(<<"Bearer fake">>, maps:get(<<"authorization">>, Headers))
                after 2000 -> error(no_responses_upgrade)
                end,
                Handler =
                    receive
                        {fixture_ws, Peer, ready} -> Peer
                    after 2000 -> error(no_responses_ready)
                    end,
                try
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        Module:create(Connection, #{unknown => false})
                    ),
                    Method = maps:get(<<"method">>, Row),
                    Params = maps:get(<<"params">>, Row),
                    ok =
                        case Method of
                            <<"create">> -> Module:create(Connection, Params);
                            <<"steer">> -> Module:steer(Connection, Params);
                            <<"inject">> -> Module:inject(Connection, Params)
                        end,
                    {ok, Bytes} = Module:recv_bytes(Connection, 2000),
                    ?assertEqual(maps:get(<<"expected">>, Row), json:decode(Bytes)),
                    receive
                        {fixture_ws, Handler, {text, Observed}} -> ?assertEqual(Observed, Bytes)
                    after 2000 -> error(no_observed_frame)
                    end,
                    ?assertMatch({error, #{kind := timeout}}, Module:recv_bytes(Connection, 0)),
                    Neighbor = <<"{\"type\":\"fixture.neighbor\"}">>,
                    ok = openai_realtime_connection:send_raw(Connection, {text, Neighbor}),
                    ?assertEqual({ok, Neighbor}, Module:recv_bytes(Connection, 2000))
                after
                    ok = Module:close(Connection)
                end,
                receive
                    {'DOWN', Monitor, process, Driver, _} -> ok
                after 2000 -> error(no_wss_down)
                end,
                ?assertEqual(ok, Module:close(Connection))
            end,
            Rows
        )
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-spec responses_frame_connection(
    openai_responses_connection | openai_beta_responses_connection, openai:client()
) ->
    {ok, openai_realtime_connection:connection()} | {error, openai:error()}.
responses_frame_connection(openai_responses_connection, Client) ->
    openai_responses_connection:connect(Client, #{});
responses_frame_connection(openai_beta_responses_connection, Client) ->
    openai_beta_responses_connection:connect(Client, #{}).

responses_fixture_client(Fixture) ->
    openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }).
