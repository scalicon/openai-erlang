%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_socks_fixture).

-moduledoc "Controlled local SOCKS5 peer; forwards only to its fixed local TLS target.".

-behaviour(ranch_protocol).

-export([start_link/3, init/3]).

-spec start_link(ranch:ref(), module(), map()) -> {ok, pid()}.
start_link(Ref, Transport, Settings) ->
    {ok, spawn_link(?MODULE, init, [Ref, Transport, Settings])}.

-spec init(ranch:ref(), module(), #{proxy := map(), atom() => term()}) -> ok.
init(Ref, Transport, #{proxy := Proxy} = Settings) ->
    {ok, Socket} = ranch:handshake(Ref),
    try
        {ok, <<5, 1>>} = Transport:recv(Socket, 2, 3000),
        {ok, <<Method>>} = Transport:recv(Socket, 1, 3000),
        true = lists:member(Method, [0, 2]),
        case maps:get(fragment_method_reply, Proxy, false) of
            false ->
                ok = Transport:send(Socket, <<5, Method>>);
            true ->
                ok = Transport:send(Socket, <<5>>),
                notify(Settings, {fixture_socks_fragment, self()}),
                receive
                    complete_fragment -> ok = Transport:send(Socket, <<Method>>)
                after 3000 -> error(fragment_barrier_expired)
                end
        end,
        case Method of
            0 ->
                true = maps:get(auth, Proxy, undefined) =:= undefined;
            2 ->
                {ok, <<1, UserLength>>} = Transport:recv(Socket, 2, 3000),
                {ok, User} = Transport:recv(Socket, UserLength, 3000),
                {ok, <<PasswordLength>>} = Transport:recv(Socket, 1, 3000),
                {ok, Password} = Transport:recv(Socket, PasswordLength, 3000),
                true = {User, Password} =:= maps:get(auth, Proxy),
                ok = Transport:send(Socket, <<1, 0>>)
        end,
        {ok, <<5, 1, 0, AddressType>>} = Transport:recv(Socket, 4, 3000),
        {Host, Port} = destination(Transport, Socket, AddressType),
        notify(
            Settings,
            {fixture_socks, self(), #{address_type => AddressType, host => Host, port => Port}}
        ),
        #{host := TargetHost, port := TargetPort} = uri_string:parse(maps:get(target, Proxy)),
        {ok, Target} = gen_tcp:connect(
            binary_to_list(TargetHost), TargetPort, [binary, {active, false}], 2000
        ),
        try
            ok = Transport:send(Socket, <<5, 0, 0, 1, 127, 0, 0, 1, 0, 0>>),
            ok = Transport:setopts(Socket, [{active, once}]),
            ok = inet:setopts(Target, [{active, once}]),
            openai_connect_fixture:relay(Transport, Socket, Target)
        after
            gen_tcp:close(Target)
        end
    catch
        _:_ -> ok
    after
        Transport:close(Socket)
    end.

-spec destination(module(), term(), 1 | 3 | 4) -> {binary(), inet:port_number()}.
destination(Transport, Socket, 3) ->
    {ok, <<Length>>} = Transport:recv(Socket, 1, 3000),
    {ok, Host} = Transport:recv(Socket, Length, 3000),
    {ok, <<Port:16>>} = Transport:recv(Socket, 2, 3000),
    {Host, Port};
destination(Transport, Socket, Type) ->
    Size =
        case Type of
            1 -> 4;
            4 -> 16
        end,
    {ok, Bytes} = Transport:recv(Socket, Size, 3000),
    {ok, <<Port:16>>} = Transport:recv(Socket, 2, 3000),
    {binary:encode_hex(Bytes), Port}.

-spec notify(
    #{proxy := map(), atom() => term()},
    {fixture_socks_fragment, pid()}
    | {fixture_socks, pid(), #{address_type := 1 | 3 | 4, host := binary(), port := 0..65535}}
) -> ok.
notify(#{observer := Observer}, Message) when is_pid(Observer) ->
    Observer ! Message,
    ok;
notify(_, _) ->
    ok.
