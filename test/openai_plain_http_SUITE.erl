%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_plain_http_SUITE).

-moduledoc "Direct HTTP requests, isolated credentials and connection lifetime on loopback.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1]).
-export([configuration/1, requests/1, redirects/1, schemes/1, streaming/1, ipv6/1]).

all() -> [configuration, requests, redirects, schemes, streaming, ipv6].

init_per_suite(Config) ->
    {ok, _} = application:ensure_all_started(cowboy),
    {ok, _} = application:ensure_all_started(openai),
    Config.

end_per_suite(_) -> application:stop(openai).

-doc "Only explicit HTTP configuration can select plaintext. Copies cannot cross the boundary.".
configuration(_) ->
    URL = <<"http://example.test/v1">>,
    lists:foreach(
        fun(Override) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:new(maps:merge(#{base_url => URL, api_key => <<"local">>}, Override))
            )
        end,
        [
            #{api_key => null},
            #{admin_api_key => <<"admin">>},
            #{trust_env => true},
            #{api_key => fun() -> <<"provider">> end},
            #{proxy => <<"http://localhost">>},
            #{protocols => [http2, http]},
            #{tls => #{cacertfile => "unused"}},
            #{base_url => <<"http:///">>},
            #{base_url => <<"http://localhost:0">>},
            #{base_url => <<"http://localhost?param">>},
            #{base_url => <<"http://localhost#frag">>}
        ]
    ),
    {ok, Secure} = openai:new(#{api_key => <<"secure">>}),
    try
        ?assertMatch({error, #{kind := invalid_argument}}, openai:copy(Secure, #{base_url => URL}))
    after
        ok = openai:close(Secure)
    end,
    {ok, Local} = openai:new(#{api_key => <<"local">>, base_url => URL}),
    try
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai:copy(Local, #{admin_api_key => <<"admin">>})
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai:copy(Local, #{base_url => <<"http://other.test">>})
        ),
        ?assertMatch({error, _}, openai_realtime:connect(Local, #{}))
    after
        ok = openai:close(Local)
    end.

-doc "Observe the wire, including inherited headers, absolute paths, raw parsing and reuse.".
requests(_) ->
    Keys = [
        "OPENAI_API_KEY",
        "OPENAI_ADMIN_KEY",
        "OPENAI_CUSTOM_HEADERS",
        "OPENAI_BASE_URL",
        "OPENAI_PROJECT_ID",
        "OPENAI_ORG_ID",
        "HTTP_PROXY",
        "http_proxy",
        "ALL_PROXY",
        "all_proxy",
        "NO_PROXY",
        "no_proxy"
    ],
    Saved = [{K, os:getenv(K)} || K <- Keys],
    try
        lists:foreach(fun(K) -> true = os:putenv(K, "ambient") end, Keys),
        lists:foreach(
            fun(K) -> true = os:putenv(K, "http://127.0.0.1:1") end,
            ["HTTP_PROXY", "http_proxy", "ALL_PROXY", "all_proxy"]
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai:new(#{base_url => <<"http://localhost:11434/v1">>})
        ),
        true = os:putenv("OPENAI_CUSTOM_HEADERS", "X-Ambient: private"),
        true = os:putenv("OPENAI_BASE_URL", "http://localhost"),
        ?assertMatch({error, #{kind := invalid_argument}}, openai:new(#{})),
        with_peer(#{}, fun(C, URL) ->
            {ok, Copy} = openai:copy(C, #{max_retries => 0}),
            {ok, Derived} = openai:with_options(Copy, #{max_retries => 1}),
            lists:foreach(
                fun(View) ->
                    {ok, #{
                        admin_api_key := null,
                        trust_env := false,
                        transport := #{proxy := null} = Transport
                    }} = openai_client:config(View),
                    #{proxy := null} = openai_proxy_routes:select(URL, Transport),
                    {ok, _} = openai:get(View, <<"/echo">>, #{response_mode => json}),
                    #{headers := Sent, authorization := <<"Bearer local">>} = observed(),
                    ?assertEqual(
                        #{},
                        maps:with(
                            [
                                <<"x-ambient">>,
                                <<"openai-organization">>,
                                <<"openai-project">>,
                                <<"proxy-authorization">>
                            ],
                            Sent
                        )
                    )
                end,
                [C, Copy, Derived]
            ),
            {ok, _} = openai:post(Copy, <<"/echo?x=1">>, #{
                json => #{<<"hello">> => <<"world">>}, response_mode => json
            }),
            #{
                method := <<"POST">>,
                path := <<"/v1/echo">>,
                query := <<"x=1">>,
                body := Body,
                headers := Headers,
                authorization := <<"Bearer local">>,
                connection := Conn
            } = observed(),
            #{<<"hello">> := <<"world">>} = json:decode(Body),
            false = maps:is_key(<<"x-ambient">>, Headers),
            false = maps:is_key(<<"openai-project">>, Headers),
            {ok, Raw} = openai:get(C, <<URL/binary, "v1/echo">>, #{response_mode => {raw, json}}),
            {ok, Data} = openai_response:parse(Raw),
            {ok, Data} = openai_response:parse(Raw),
            #{connection := Conn} = observed(),
            {ok, Lazy} = openai:get(C, <<"/echo">>, #{response_mode => {body, binary}}),
            try
                {ok, Bytes} = openai_body:read(Lazy),
                ?assertEqual(<<"/v1/echo">>, maps:get(<<"path">>, json:decode(Bytes)))
            after
                ok = openai_body:close(Lazy)
            end,
            ?assertEqual(Conn, maps:get(connection, observed()))
        end)
    after
        lists:foreach(
            fun
                ({K, false}) -> os:unsetenv(K);
                ({K, V}) -> os:putenv(K, V)
            end,
            Saved
        )
    end.

-doc "Follow relative redirects but never send a second request across origins.".
redirects(_) ->
    Target = openai_https_fixture:start(#{plain_http => true, routes => #{}, observer => self()}),
    try
        Other = maps:get(wrong_host, Target),
        Redirect = fun(Location) ->
            #{response => #{status => 307, headers => #{<<"location">> => Location}, body => <<>>}}
        end,
        Routes = #{
            <<"/v1/start">> => [Redirect(<<"next">>), Redirect(Other)],
            <<"/v1/next">> => [#{response => #{status => 200, headers => #{}, body => <<"ok">>}}]
        },
        with_peer(#{routes => Routes}, fun(C, URL) ->
            #{port := Port} = uri_string:parse(URL),
            Host = <<"127.0.0.1:", (integer_to_binary(Port))/binary>>,
            {ok, Response} = openai:get(C, <<"/start">>, #{response_mode => binary}),
            <<"ok">> = openai_response:body(Response),
            #{path := <<"/v1/start">>, headers := #{<<"host">> := Host}} = observed(),
            #{path := <<"/v1/next">>, authorization := <<"Bearer local">>} = observed(),
            ?assertMatch(
                {error, #{kind := invalid_redirect}},
                openai:get(C, <<"/change-host">>, #{response_mode => binary})
            ),
            #{path := <<"/v1/change-host">>} = observed(),
            ?assertMatch(
                {error, #{kind := invalid_redirect}},
                openai:get(C, <<"/start">>, #{response_mode => binary})
            ),
            #{path := <<"/v1/start">>} = observed(),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai:get(C, Other, #{
                    response_mode => binary, headers => [{<<"Authorization">>, omit}]
                })
            ),
            ok = openai_https_fixture:assert_complete(Target),
            receive
                {fixture_request, _, _} -> error(unexpected_request)
            after 0 -> ok
            end
        end)
    after
        openai_https_fixture:stop(Target)
    end.

-doc "Neither redirects nor absolute requests can switch schemes, even without Authorization.".
schemes(_) ->
    lists:foreach(fun check_scheme/1, [true, false]).

%% Trust the HTTPS source and require the precise policy error in both directions.
check_scheme(Plain) ->
    Target = openai_https_fixture:start(#{
        plain_http => not Plain, routes => #{}, observer => self()
    }),
    try
        Location = maps:get(url, Target),
        Step = #{
            response => #{status => 307, headers => #{<<"location">> => Location}, body => <<>>}
        },
        Source = openai_https_fixture:start(#{
            plain_http => Plain,
            observer => self(),
            routes => #{<<"/start">> => [Step]}
        }),
        try
            TLS =
                case Plain of
                    true -> #{};
                    false -> #{tls => #{cacerts => maps:get(cacerts, Source)}}
                end,
            {ok, Client} = openai:new(TLS#{
                base_url => maps:get(url, Source),
                api_key => <<"local">>,
                trust_env => false,
                max_retries => 0
            }),
            try
                ?assertMatch(
                    {error, #{kind := invalid_redirect}},
                    openai:get(Client, <<"/start">>, #{response_mode => binary})
                ),
                #{path := <<"/start">>} = observed(),
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai:get(Client, Location, #{
                        response_mode => binary,
                        headers => [{<<"Authorization">>, omit}]
                    })
                )
            after
                ok = openai:close(Client)
            end,
            ok = openai_https_fixture:assert_complete(Source),
            ok = openai_https_fixture:assert_complete(Target),
            receive
                {fixture_request, _, _} -> error(unexpected_request)
            after 0 -> ok
            end
        after
            ok = openai_https_fixture:stop(Source)
        end
    after
        ok = openai_https_fixture:stop(Target)
    end.

-doc "Cancel an active SSE stream and reuse the only request slot after timeout and retry.".
streaming(_) ->
    with_peer(#{}, fun(C, _) ->
        {ok, S} = openai:get(C, <<"/sse">>, #{response_mode => responses, stream => true}),
        receive
            {fixture_stream, Handler} ->
                Handler ! {chunk, <<"data: {\"type\":\"response.created\"}\n\n">>}
        after 2000 -> error(no_stream)
        end,
        {ok, #{<<"type">> := <<"response.created">>}} = openai_stream:next(S),
        ok = openai_stream:close(S),
        ?assertMatch(
            {error, #{kind := timeout, phase := total}},
            openai:get(C, <<"/hold">>, #{response_mode => binary, total_timeout_ms => 0})
        ),
        {ok, #{}} = openai:get(C, <<"/body-retry">>, #{response_mode => json, max_retries => 1}),
        #{path := <<"/v1/sse">>} = observed(),
        #{headers := #{<<"x-stainless-retry-count">> := <<"0">>}} = observed(),
        #{headers := #{<<"x-stainless-retry-count">> := <<"1">>}} = observed(),
        ok
    end).

-doc "An IPv6 literal selects an IPv6 TCP socket and preserves the port.".
ipv6(_) ->
    {ok, L} = gen_tcp:listen(0, [
        inet6, {ip, {0, 0, 0, 0, 0, 0, 0, 1}}, binary, {active, false}, {packet, http_bin}
    ]),
    {ok, Port} = inet:port(L),
    URL = <<"http://[::1]:", (integer_to_binary(Port))/binary, "/v1">>,
    {ok, C} = openai:new(#{base_url => URL, api_key => <<"local">>, max_retries => 0}),
    try
        Parent = self(),
        spawn_link(fun() ->
            Parent ! {reply, openai:get(C, <<"/test">>, #{response_mode => binary})}
        end),
        {ok, Socket} = gen_tcp:accept(L, 3000),
        try
            {ok, {http_request, 'GET', {abs_path, <<"/v1/test">>}, _}} = gen_tcp:recv(
                Socket, 0, 2000
            ),
            ExpectedHost = <<"[::1]:", (integer_to_binary(Port))/binary>>,
            ExpectedHost = host_header(Socket),
            ok = gen_tcp:send(Socket, <<"HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok">>),
            receive
                {reply, {ok, Response}} -> ?assertEqual(<<"ok">>, openai_response:body(Response))
            after 3000 -> error(no_reply)
            end
        after
            gen_tcp:close(Socket)
        end
    after
        gen_tcp:close(L),
        openai:close(C)
    end.

%% Read the actual authority sent by Gun.
host_header(Socket) ->
    case gen_tcp:recv(Socket, 0, 2000) of
        {ok, {http_header, _, 'Host', _, Host}} -> Host;
        {ok, {http_header, _, _, _, _}} -> host_header(Socket)
    end.

%% Exercise both localhost and a numeric loopback address.
with_peer(Options, Fun) ->
    Peer = openai_https_fixture:start(Options#{plain_http => true, observer => self()}),
    try
        URL = maps:get(
            case maps:is_key(routes, Options) of
                true -> wrong_host;
                false -> url
            end,
            Peer
        ),
        {ok, C} = openai:new(#{
            base_url => <<URL/binary, "v1/">>,
            api_key => <<"local">>,
            transport_limits => #{max_requests => 1}
        }),
        try
            ok = Fun(C, URL),
            ok = openai_https_fixture:assert_complete(Peer)
        after
            ok = openai:close(C)
        end
    after
        ok = openai_https_fixture:stop(Peer)
    end.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 2000 -> error(no_request)
    end.
