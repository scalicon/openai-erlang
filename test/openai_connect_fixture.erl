%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_connect_fixture).

-moduledoc "Test-only HTTPS CONNECT protocol for the existing fixture; one fixed TLS target.".

-behaviour(ranch_protocol).

-export([start_link/3, init/3]).
-export([relay/3]).

-type settings() :: #{
    observer := pid() | undefined,
    proxy := #{
        target := binary(),
        authorities => [binary()],
        authorization => binary(),
        status => 200..599,
        hold => boolean(),
        hold_handshake => boolean()
    }
}.

-spec start_link(ranch:ref(), module(), settings()) -> {ok, pid()}.
start_link(Ref, Transport, Settings) ->
    {ok, spawn_link(?MODULE, init, [Ref, Transport, Settings])}.

-spec init(ranch:ref(), module(), settings()) -> ok.
init(Ref, Transport, #{proxy := Proxy} = Settings) ->
    case maps:get(hold_handshake, Proxy, false) of
        true ->
            notify(Settings, {fixture_tls_waiting, self()}),
            receive
                proceed_tls -> ok
            after 40000 -> exit(tls_fixture_deadline)
            end;
        false ->
            ok
    end,
    {ok, Socket} = ranch:handshake(Ref),
    try
        {Method, Authority, Headers} = request(Transport, Socket, <<>>),
        #{host := Host, port := Port} = uri_string:parse(maps:get(target, Proxy)),
        Expected = <<Host/binary, ":", (integer_to_binary(Port))/binary>>,
        Auth = proplists:get_value(<<"proxy-authorization">>, Headers, undefined),
        Valid =
            Method =:= <<"CONNECT">> andalso
                lists:member(Authority, maps:get(authorities, Proxy, [Expected])) andalso
                Auth =:= maps:get(authorization, Proxy, undefined) andalso
                not lists:keymember(<<"authorization">>, 1, Headers),
        notify(Settings, {fixture_connect, self(), Valid}),
        case maps:get(hold, Proxy, false) of
            true ->
                ok = Transport:setopts(Socket, [{active, once}]),
                receive
                    proceed -> ok;
                    {ssl_closed, Socket} -> exit(normal);
                    {ssl_error, Socket, _} -> exit(normal);
                    {tcp_closed, Socket} -> exit(normal);
                    {tcp_error, Socket, _} -> exit(normal)
                after 5000 -> error(proxy_fixture_deadline)
                end,
                ok = Transport:setopts(Socket, [{active, false}]);
            false ->
                ok
        end,
        Status =
            case Valid of
                true -> maps:get(status, Proxy, 200);
                false -> 407
            end,
        case Status of
            200 ->
                {ok, Target} = gen_tcp:connect(
                    binary_to_list(Host),
                    Port,
                    [binary, {active, false}],
                    2000
                ),
                try
                    ok = Transport:send(Socket, <<"HTTP/1.1 200 Connection established\r\n\r\n">>),
                    ok = Transport:setopts(Socket, [{active, once}]),
                    ok = inet:setopts(Target, [{active, once}]),
                    relay(Transport, Socket, Target)
                after
                    gen_tcp:close(Target)
                end;
            _ ->
                Transport:send(Socket, [
                    <<"HTTP/1.1 ">>,
                    integer_to_binary(Status),
                    <<" Refused\r\nContent-Length: 0\r\nConnection: close\r\n\r\n">>
                ])
        end
    catch
        exit:normal -> ok;
        _:_ -> exit(proxy_fixture_failed)
    after
        Transport:close(Socket)
    end.

-spec request(module(), term(), binary()) -> {binary(), binary(), [{binary(), binary()}]}.
request(Transport, Socket, Buffer) when byte_size(Buffer) < 8192 ->
    case binary:match(Buffer, <<"\r\n\r\n">>) of
        nomatch ->
            {ok, Bytes} = Transport:recv(Socket, 0, 3000),
            request(Transport, Socket, <<Buffer/binary, Bytes/binary>>);
        _ ->
            {Method, Authority, _, Rest} = cow_http:parse_request_line(Buffer),
            {Headers, <<>>} = cow_http:parse_headers(Rest),
            {Method, Authority, Headers}
    end.

-spec relay(module(), term(), port()) -> ok.
relay(Transport, Socket, Target) ->
    receive
        {tcp, Socket, Bytes} ->
            ok = gen_tcp:send(Target, Bytes),
            ok = Transport:setopts(Socket, [{active, once}]),
            relay(Transport, Socket, Target);
        {ssl, Socket, Bytes} ->
            ok = gen_tcp:send(Target, Bytes),
            ok = Transport:setopts(Socket, [{active, once}]),
            relay(Transport, Socket, Target);
        {tcp, Target, Bytes} ->
            ok = Transport:send(Socket, Bytes),
            ok = inet:setopts(Target, [{active, once}]),
            relay(Transport, Socket, Target);
        {ssl_closed, Socket} ->
            ok;
        {tcp_closed, Socket} ->
            ok;
        {tcp_closed, Target} ->
            ok;
        {ssl_error, Socket, _} ->
            ok;
        {tcp_error, Target, _} ->
            ok
    after 10000 ->
        error(proxy_fixture_deadline)
    end.

notify(#{observer := undefined}, _) ->
    ok;
notify(#{observer := Observer}, Message) ->
    Observer ! Message,
    ok.
