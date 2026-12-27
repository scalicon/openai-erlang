%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_https_fixture).

-moduledoc "Cowboy HTTPS fixture with complete sanitized captures and controlled HTTP cases.".

-behaviour(gen_server).

-include_lib("public_key/include/public_key.hrl").

-export([start/0, start/1, stop/1, assert_complete/1, init/2]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2, format_status/1]).

-type headers() :: #{binary() => binary()}.
-type response() :: #{status := 200..599, headers := headers(), body := binary()}.
-type expectation() :: #{
    method => binary(), query => binary(), headers => headers(), body => binary()
}.
-type step() :: #{expect => expectation(), response := response()}.
-type routes() :: #{binary() => [step()]}.
-type options() :: #{
    data_dir => file:filename_all(),
    observer => pid(),
    routes => routes(),
    proxy => map(),
    dns_names => [string()],
    uri_names => [string()],
    plain_http => boolean(),
    plain_proxy => boolean(),
    http1_only => boolean(),
    client_auth => boolean(),
    controlled_chat => boolean(),
    controlled_responses => boolean(),
    controlled_media => boolean(),
    controlled_vector_upload => boolean()
}.
-type fixture() :: #{
    listener := reference(),
    cacerts := [binary()],
    url := <<_:64, _:_*8>>,
    wrong_host := <<_:64, _:_*8>>,
    scenario => pid(),
    tls := nonempty_list(
        {cacerts, nonempty_list(term())} | {cert, binary()} | {key, {term(), term()}}
    )
}.
-type request_info() :: #{
    method := binary(),
    path := binary(),
    query := binary(),
    headers := headers(),
    authorization := binary() | undefined,
    body := binary(),
    connection := pid(),
    client_certificate := boolean(),
    version => cowboy:http_version()
}.
-type diagnostic() :: #{
    kind := unknown_route | exhausted_route | request_mismatch,
    route => binary(),
    fields => [method | query | body | {headers, binary()}]
}.
-type scenario_state() :: #{
    routes := routes(), errors := [diagnostic()], listener_monitor := reference() | undefined
}.
-type settings() :: #{
    plain_proxy => boolean(),
    http1_only => boolean(),
    data_dir := file:filename_all(),
    observer := pid() | undefined,
    scenario => pid(),
    proxy => map(),
    client_auth => boolean(),
    controlled_chat => boolean(),
    controlled_responses => boolean(),
    controlled_media => boolean(),
    controlled_vector_upload => boolean()
}.

-spec start() -> fixture().
start() ->
    start(#{}).

-doc """
Without routes, serves the built-in controlled cases. With routes, serves only
the supplied paths, consuming each path's response steps in order. Optional
expect fields match exactly; expected headers are a subset with lowercase names.
Mismatches do not consume a step. assert_complete/1 reports mismatches and unused
steps without printing request values. Use only fake credentials with this fixture.
Observer events contain raw request data for test assertions; do not log them.
The returned cacerts can be PEM-encoded for curl from a test-profile shell.
""".
-spec start(options()) -> fixture().
start(Options) ->
    ok = validate_options(Options),
    SAN = #'Extension'{
        extnID = ?'id-ce-subjectAltName',
        extnValue =
            [{dNSName, Name} || Name <- maps:get(dns_names, Options, ["localhost"])] ++
                [{uniformResourceIdentifier, Name} || Name <- maps:get(uri_names, Options, [])],
        critical = false
    },
    Key = {namedCurve, ?secp256r1},
    TLS = public_key:pkix_test_data(#{
        root => [{key, Key}, {digest, sha256}],
        peer => [{key, Key}, {digest, sha256}, {extensions, [SAN]}]
    }),
    Name = make_ref(),
    DataDir = filename:join(filename:dirname(code:which(?MODULE)), "openai_http_SUITE_data"),
    Settings0 = maps:merge(
        #{data_dir => DataDir, observer => undefined}, maps:remove(routes, Options)
    ),
    Scenario = start_scenario(Options),
    Settings = maps:merge(Settings0, Scenario),
    try
        start_listener(Name, TLS, Settings, Scenario)
    catch
        Class:Reason:Stack ->
            _ = cowboy:stop_listener(Name),
            stop_scenario(Scenario),
            erlang:raise(Class, Reason, Stack)
    end.

-spec start_listener(reference(), list(), settings(), #{scenario => pid()}) -> fixture().
start_listener(Name, TLS, Settings, Scenario) ->
    Routes =
        case {maps:get(controlled_responses, Settings, false), Scenario} of
            {true, _} ->
                [];
            {_, #{scenario := _}} ->
                [];
            {false, #{}} ->
                [
                    {"/v1/ws", openai_wss_fixture_handler, Settings},
                    {"/v1/realtime", openai_wss_fixture_handler, Settings},
                    {"/v1/realtime/translations", openai_wss_fixture_handler, Settings},
                    {"/v1/responses", openai_wss_fixture_handler, Settings},
                    {"/v1/live/sessions", openai_wss_fixture_handler, Settings},
                    {"/v1/live/sessions/[...]", openai_wss_fixture_handler, Settings},
                    {"/customer/[...]", openai_wss_fixture_handler, Settings},
                    {"/own/[...]", openai_wss_fixture_handler, Settings},
                    {"/v1/ws-reject", openai_wss_fixture_handler, Settings}
                ]
        end,
    Dispatch = cowboy_router:compile([{'_', Routes ++ [{"/[...]", ?MODULE, Settings}]}]),
    SocketOpts = [{ip, {127, 0, 0, 1}}, {port, 0} | TLS],
    {ok, Listener} =
        case Settings of
            #{plain_http := true} ->
                cowboy:start_clear(
                    Name,
                    #{socket_opts => [{ip, {127, 0, 0, 1}}, {port, 0}]},
                    #{env => #{dispatch => Dispatch}}
                );
            #{proxy := _} ->
                {ProxyTransport, ProxySocketOptions} =
                    case maps:get(plain_proxy, Settings, false) of
                        true -> {ranch_tcp, [{ip, {127, 0, 0, 1}}, {port, 0}]};
                        false -> {ranch_ssl, SocketOpts}
                    end,
                ProxyProtocol =
                    case maps:get(protocol, maps:get(proxy, Settings), connect) of
                        socks5 -> openai_socks_fixture;
                        connect -> openai_connect_fixture
                    end,
                ranch:start_listener(
                    Name,
                    ProxyTransport,
                    #{socket_opts => ProxySocketOptions},
                    ProxyProtocol,
                    Settings
                );
            _ ->
                Auth =
                    case maps:get(client_auth, Settings, false) of
                        true -> [{verify, verify_peer}, {fail_if_no_peer_cert, true}];
                        false -> []
                    end,
                start_origin_listener(Name, Auth ++ SocketOpts, Dispatch, Settings)
        end,
    case Scenario of
        #{scenario := Pid} -> ok = gen_server:call(Pid, {listener, Listener});
        #{} -> ok
    end,
    Port = integer_to_binary(ranch:get_port(Name)),
    Scheme =
        case maps:get(plain_http, Settings, false) orelse maps:get(plain_proxy, Settings, false) of
            true -> <<"http">>;
            false -> <<"https">>
        end,
    maps:merge(Scenario, #{
        listener => Name,
        cacerts => proplists:get_value(cacerts, TLS),
        tls => TLS,
        url => <<Scheme/binary, "://localhost:", Port/binary, "/">>,
        wrong_host => <<Scheme/binary, "://127.0.0.1:", Port/binary, "/">>
    }).

start_origin_listener(Name, SocketOptions, Dispatch, Settings) ->
    case maps:get(http1_only, Settings, false) of
        false ->
            cowboy:start_tls(Name, #{socket_opts => SocketOptions}, #{
                env => #{dispatch => Dispatch}
            });
        true ->
            ranch:start_listener(
                Name,
                ranch_ssl,
                #{
                    connection_type => supervisor,
                    socket_opts => [{alpn_preferred_protocols, [<<"http/1.1">>]} | SocketOptions]
                },
                cowboy_tls,
                #{
                    connection_type => supervisor,
                    dynamic_buffer => false,
                    env => #{dispatch => Dispatch}
                }
            )
    end.

-spec stop(fixture()) -> ok.
stop(#{listener := Name} = Fixture) ->
    try
        case cowboy:stop_listener(Name) of
            ok -> ok;
            {error, not_found} -> ok
        end
    after
        stop_scenario(Fixture)
    end.

-doc "Fails for scenario errors or unused response steps; never prints request/header values.".
-spec assert_complete(fixture()) -> ok.
assert_complete(#{scenario := Pid}) ->
    case gen_server:call(Pid, complete) of
        ok -> ok;
        {error, Diagnostic} -> error({fixture_scenario, Diagnostic})
    end;
assert_complete(_) ->
    ok.

-spec init(cowboy_req:req(), settings()) -> {ok, cowboy_req:req(), settings()}.
init(Req0, Settings) ->
    {Body, Req} = read_body(Req0, []),
    Info = #{
        method => cowboy_req:method(Req),
        path => cowboy_req:path(Req),
        query => cowboy_req:qs(Req),
        headers => cowboy_req:headers(Req),
        authorization => cowboy_req:header(<<"authorization">>, Req),
        body => Body,
        connection => maps:get(pid, Req),
        client_certificate => maps:get(cert, Req, undefined) =/= undefined,
        version => cowboy_req:version(Req)
    },
    notify(Settings, {fixture_request, self(), Info}),
    Path = cowboy_req:path(Req),
    Response = respond(Path, Req, Info, Settings),
    {ok, Response, Settings}.

respond(<<"/v1/files">>, Req, _, #{controlled_vector_upload := true} = Settings) ->
    notify(Settings, {fixture_upload, self()}),
    receive
        {upload_reply, Status, Bytes} ->
            cowboy_req:reply(
                Status,
                #{<<"content-type">> => <<"application/json">>},
                Bytes,
                Req
            )
    after 10000 -> cowboy_req:reply(504, Req)
    end;
respond(<<"/v1/chat/completions">>, Req, _Body, #{controlled_chat := true} = Settings) ->
    Stream = cowboy_req:stream_reply(200, #{<<"content-type">> => <<"text/event-stream">>}, Req),
    notify(Settings, {fixture_stream, self()}),
    chunks(Stream, Settings);
respond(<<"/v1/responses">>, Req, _, #{controlled_responses := true} = Settings) ->
    Stream = cowboy_req:stream_reply(200, #{<<"content-type">> => <<"text/event-stream">>}, Req),
    notify(Settings, {fixture_stream, self()}),
    chunks(Stream, Settings);
%% Change only the spelling of the loopback host, keeping the listener port.
respond(<<"/v1/change-host">>, Req, _, #{plain_http := true}) ->
    Port = integer_to_binary(cowboy_req:port(Req)),
    Location = <<"http://localhost:", Port/binary, "/forbidden">>,
    cowboy_req:reply(307, #{<<"location">> => Location}, <<>>, Req);
respond(_, Req, Info, #{scenario := Pid}) ->
    case gen_server:call(Pid, {request, Info}) of
        {ok, #{status := Status, headers := Headers, body := Body}} ->
            fixture_reply(Status, Headers, Body, Req);
        {error, Diagnostic} ->
            Body = iolist_to_binary(io_lib:format("Fixture scenario: ~p", [Diagnostic])),
            cowboy_req:reply(500, #{<<"content-type">> => <<"text/plain">>}, Body, Req)
    end;
respond(<<"/v1/models">>, Req, Info, #{data_dir := Dir}) ->
    case {maps:get(method, Info), maps:get(authorization, Info)} of
        {<<"GET">>, <<"Bearer fake-test-key">>} -> captured("success", 200, Req, Dir);
        {<<"GET">>, <<"Bearer fake-invalid-key">>} -> captured("invalid-key", 401, Req, Dir);
        _ -> cowboy_req:reply(400, #{}, <<"Unsupported fixture input">>, Req)
    end;
respond(<<"/v1/echo">>, Req, Info, _) ->
    Echo = maps:remove(connection, Info),
    cowboy_req:reply(200, #{<<"content-type">> => <<"application/json">>}, json:encode(Echo), Req);
respond(<<"/v1/auth-replay">>, Req, Info, Settings) ->
    case maps:get(authorization, Info) of
        <<"Bearer auth-old">> ->
            Stream = cowboy_req:stream_reply(
                401, #{<<"content-type">> => <<"application/json">>}, Req
            ),
            notify(Settings, {fixture_stream, self()}),
            chunks(Stream, Settings);
        <<"Bearer auth-new">> ->
            cowboy_req:reply(200, #{<<"content-type">> => <<"application/json">>}, <<"{}">>, Req);
        _ ->
            cowboy_req:reply(400, #{}, <<"Unsupported auth replay input">>, Req)
    end;
respond(<<"/v1/hold">>, Req, _, Settings) ->
    receive
        release -> cowboy_req:reply(200, #{}, <<"released">>, Req)
    after 10000 ->
        notify(Settings, {fixture_expired, self()}),
        cowboy_req:reply(504, Req)
    end;
respond(<<"/v1/chunks">>, Req, _, Settings) ->
    Stream = cowboy_req:stream_reply(200, #{}, Req),
    notify(Settings, {fixture_stream, self()}),
    chunks(Stream, Settings);
respond(<<"/v1/body-retry">>, Req, _, Settings) ->
    case cowboy_req:header(<<"x-stainless-retry-count">>, Req) of
        <<"0">> ->
            Stream = cowboy_req:stream_reply(503, #{<<"retry-after-ms">> => <<"1">>}, Req),
            notify(Settings, {fixture_stream, self()}),
            chunks(Stream, Settings);
        <<"1">> ->
            cowboy_req:reply(200, #{<<"content-type">> => <<"application/json">>}, <<"{}">>, Req)
    end;
respond(<<"/v1/sse">>, Req, _, Settings) ->
    Stream = cowboy_req:stream_reply(200, #{<<"content-type">> => <<"text/event-stream">>}, Req),
    notify(Settings, {fixture_stream, self()}),
    chunks(Stream, Settings);
respond(<<"/v1/audio/speech">>, Req, _, #{controlled_media := true} = Settings) ->
    Stream = cowboy_req:stream_reply(200, #{<<"content-type">> => <<"audio/wav">>}, Req),
    notify(Settings, {fixture_stream, self()}),
    chunks(Stream, Settings);
respond(<<"/v1/trailers">>, Req, _, _) ->
    Stream = cowboy_req:stream_reply(200, #{<<"trailer">> => <<"x-check">>}, Req),
    ok = cowboy_req:stream_body(<<"abc">>, nofin, Stream),
    ok = cowboy_req:stream_trailers(#{<<"x-check">> => <<"done">>}, Stream),
    Stream;
respond(<<"/v1/disconnect">>, Req, _, _) ->
    Stream = cowboy_req:stream_reply(200, #{}, Req),
    ok = cowboy_req:stream_body(<<"partial">>, nofin, Stream),
    exit(maps:get(pid, Req), kill),
    Stream;
respond(<<"/v1/close">>, Req, _, _) ->
    cowboy_req:reply(200, #{<<"connection">> => <<"close">>}, <<"closed">>, Req);
respond(Path, Req, _, _) when Path =:= <<"/v1/oversize">>; Path =:= <<"/v1/at-limit">> ->
    Stream = cowboy_req:stream_reply(200, #{}, Req),
    lists:foreach(
        fun(_) ->
            cowboy_req:stream_body(binary:copy(<<"x">>, 65536), nofin, Stream)
        end,
        lists:seq(1, 16)
    ),
    Tail =
        case Path of
            <<"/v1/at-limit">> -> <<>>;
            <<"/v1/oversize">> -> <<"x">>
        end,
    ok = cowboy_req:stream_body(Tail, fin, Stream),
    Stream;
respond(<<"/v1/error-json">>, Req, _, _) ->
    cowboy_req:reply(
        500,
        #{<<"content-type">> => <<"application/json">>},
        <<
            "{\"error\":{\"message\":\"Upstream failure\","
            "\"details\":\"extra-response-data\"}}"
        >>,
        Req
    );
respond(<<"/v1/error-html">>, Req, _, _) ->
    cowboy_req:reply(
        500,
        #{<<"content-type">> => <<"text/html">>},
        <<"<html>extra-response-data</html>">>,
        Req
    );
respond(_, Req, _, _) ->
    cowboy_req:reply(204, Req).

captured(Name, Status, Req, Dir) ->
    {ok, Body} = file:read_file(filename:join(Dir, Name ++ ".body.json")),
    {ok, Metadata} = file:read_file(filename:join(Dir, "fixture-headers.json")),
    Headers = maps:get(list_to_binary(Name), json:decode(Metadata)),
    cowboy_req:reply(Status, Headers, Body, Req).

fixture_reply(Status, Headers, Body, Req) ->
    case maps:take(<<"set-cookie">>, Headers) of
        error ->
            cowboy_req:reply(Status, Headers, Body, Req);
        {SetCookie, OtherHeaders} ->
            {ok, Name, Value, Attributes} = cow_cookie:parse_set_cookie(SetCookie),
            CookieRequest = cowboy_req:set_resp_cookie(Name, Value, Req, Attributes),
            cowboy_req:reply(Status, OtherHeaders, Body, CookieRequest)
    end.

read_body(Req, Acc) ->
    case cowboy_req:read_body(Req) of
        {ok, Body, Next} -> {iolist_to_binary(lists:reverse([Body | Acc])), Next};
        {more, Body, Next} -> read_body(Next, [Body | Acc])
    end.

-spec chunks(cowboy_req:req(), settings()) -> cowboy_req:req().
chunks(Req, Settings) ->
    receive
        {barrier, Ref, Caller} ->
            Caller ! {fixture_waiting, self(), Ref},
            chunks(Req, Settings);
        {chunk, Body} ->
            ok = cowboy_req:stream_body(Body, nofin, Req),
            notify(Settings, {fixture_chunk, self()}),
            chunks(Req, Settings);
        {finish, Body} ->
            ok = cowboy_req:stream_body(Body, fin, Req),
            Req;
        abort ->
            exit(maps:get(pid, Req), kill),
            Req
    after 10000 ->
        ok = cowboy_req:stream_body(<<>>, fin, Req),
        Req
    end.

notify(#{observer := undefined}, _) ->
    ok;
notify(#{observer := Observer}, Message) ->
    Observer ! Message,
    ok.

-spec validate_options(options()) -> ok.
validate_options(Options) ->
    Valid =
        is_map(Options) andalso
            is_boolean(maps:get(plain_http, Options, false)) andalso
            is_boolean(maps:get(plain_proxy, Options, false)) andalso
            is_boolean(maps:get(http1_only, Options, false)) andalso
            is_boolean(maps:get(controlled_responses, Options, false)) andalso
            (not maps:get(plain_proxy, Options, false) orelse maps:is_key(proxy, Options)) andalso
            (not maps:get(plain_http, Options, false) orelse
                (not maps:is_key(proxy, Options) andalso
                    maps:get(client_auth, Options, false) =:= false)) andalso
            not (maps:is_key(proxy, Options) andalso maps:is_key(routes, Options)) andalso
            lists:all(
                fun(K) ->
                    lists:member(K, [
                        routes,
                        observer,
                        data_dir,
                        proxy,
                        client_auth,
                        dns_names,
                        uri_names,
                        plain_http,
                        plain_proxy,
                        http1_only,
                        controlled_chat,
                        controlled_responses,
                        controlled_media,
                        controlled_vector_upload
                    ])
                end,
                maps:keys(Options)
            ) andalso
            valid_routes(maps:get(routes, Options, #{})),
    case Valid of
        true -> ok;
        false -> error(invalid_fixture_options)
    end.

-spec valid_routes(term()) -> boolean().
valid_routes(Routes) when is_map(Routes) ->
    lists:all(
        fun
            ({<<"/", _/binary>>, Steps}) when is_list(Steps) ->
                lists:all(fun valid_step/1, Steps);
            (_) ->
                false
        end,
        maps:to_list(Routes)
    );
valid_routes(_) ->
    false.

-spec valid_step(term()) -> boolean().
valid_step(#{response := #{status := Status, headers := Headers, body := Body} = Response} = Step) ->
    lists:all(
        fun(K) ->
            lists:member(K, [expect, response])
        end,
        maps:keys(Step)
    ) andalso
        map_size(Response) =:= 3 andalso is_integer(Status) andalso
        Status >= 200 andalso Status =< 599 andalso is_binary(Body) andalso
        valid_headers(Headers) andalso valid_expectation(maps:get(expect, Step, #{}));
valid_step(_) ->
    false.

-spec valid_expectation(term()) -> boolean().
valid_expectation(Expected) when is_map(Expected) ->
    lists:all(
        fun
            ({headers, Headers}) ->
                valid_headers(Headers);
            ({K, V}) ->
                lists:member(K, [method, query, body]) andalso is_binary(V)
        end,
        maps:to_list(Expected)
    );
valid_expectation(_) ->
    false.

-spec valid_headers(term()) -> boolean().
valid_headers(Headers) when is_map(Headers) ->
    lists:all(
        fun
            ({Name, Value}) when is_binary(Name), is_binary(Value), byte_size(Name) > 0 ->
                string:lowercase(Name) =:= Name andalso
                    binary:match(Name, [<<"\r">>, <<"\n">>]) =:= nomatch andalso
                    binary:match(Value, [<<"\r">>, <<"\n">>]) =:= nomatch;
            (_) ->
                false
        end,
        maps:to_list(Headers)
    );
valid_headers(_) ->
    false.

-spec start_scenario(options()) -> #{scenario => pid()}.
start_scenario(#{routes := Routes}) ->
    {ok, Pid} = gen_server:start(?MODULE, Routes, []),
    #{scenario => Pid};
start_scenario(_) ->
    #{}.

-spec stop_scenario(fixture() | #{scenario => pid()}) -> ok.
stop_scenario(#{scenario := Pid}) ->
    try
        gen_server:stop(Pid, normal, 1000)
    catch
        exit:noproc -> ok;
        %% Listener DOWN can win after the system termination request was queued.
        exit:{normal, {sys, terminate, [Pid, normal, 1000]}} -> ok
    end;
stop_scenario(_) ->
    ok.

-spec init(routes()) -> {ok, scenario_state()}.
init(Routes) ->
    {ok, #{routes => Routes, errors => [], listener_monitor => undefined}}.

-spec handle_call(term(), gen_server:from(), scenario_state()) ->
    {reply, term(), scenario_state()}.
handle_call({listener, Pid}, _, State) ->
    {reply, ok, State#{listener_monitor := monitor(process, Pid)}};
handle_call({request, Info}, _, #{routes := Routes, errors := Errors} = State) ->
    Path = maps:get(path, Info),
    case select_response(Path, Info, Routes) of
        {ok, Response, Next} -> {reply, {ok, Response}, State#{routes := Next}};
        {error, Diagnostic} -> {reply, {error, Diagnostic}, State#{errors := [Diagnostic | Errors]}}
    end;
handle_call(complete, _, #{routes := Routes, errors := Errors} = State) ->
    Remaining = maps:filtermap(
        fun(_, Steps) ->
            case length(Steps) of
                0 -> false;
                N -> {true, N}
            end
        end,
        Routes
    ),
    Result =
        case {Errors, map_size(Remaining)} of
            {[], 0} -> ok;
            _ -> {error, #{errors => lists:reverse(Errors), remaining => Remaining}}
        end,
    {reply, Result, State};
handle_call(_, _, State) ->
    {reply, {error, unsupported_scenario_call}, State}.

-spec handle_cast(term(), scenario_state()) -> {noreply, scenario_state()}.
handle_cast(_, State) ->
    {noreply, State}.

-spec handle_info(term(), scenario_state()) ->
    {stop, normal, scenario_state()} | {noreply, scenario_state()}.
handle_info({'DOWN', M, process, _, _}, #{listener_monitor := M} = State) ->
    {stop, normal, State};
handle_info(_, State) ->
    {noreply, State}.

-doc "Scenario settings and request values must not appear in OTP status/crash diagnostics.".
-spec format_status(map()) -> map().
format_status(Status) ->
    maps:map(
        fun(_, _) ->
            redacted
        end,
        Status
    ).

-spec select_response(binary(), request_info(), routes()) ->
    {ok, response(), routes()} | {error, diagnostic()}.
select_response(Path, Info, Routes) ->
    case maps:find(Path, Routes) of
        error ->
            {error, #{kind => unknown_route}};
        {ok, []} ->
            {error, #{kind => exhausted_route, route => Path}};
        {ok, [#{response := Response} = Step | Rest]} ->
            case mismatches(maps:get(expect, Step, #{}), Info) of
                [] -> {ok, Response, Routes#{Path := Rest}};
                Fields -> {error, #{kind => request_mismatch, route => Path, fields => Fields}}
            end
    end.

-spec mismatches(expectation(), request_info()) -> [method | query | body | {headers, binary()}].
mismatches(Expected, Info) ->
    lists:append([
        case K of
            headers ->
                [
                    {headers, Name}
                 || {Name, Value} <- lists:sort(maps:to_list(V)),
                    maps:get(Name, maps:get(headers, Info), undefined) =/= Value
                ];
            _ ->
                case maps:get(K, Info) =:= V of
                    true -> [];
                    false -> [K]
                end
        end
     || {K, V} <- lists:sort(maps:to_list(Expected))
    ]).
