%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_https_fixture).
-moduledoc "Cowboy HTTPS fixture with complete sanitized captures and controlled HTTP cases.".
-include_lib("public_key/include/public_key.hrl").
-export([start/0, start/1, stop/1, init/2]).

start() ->
    start(#{}).

start(Options) ->
    SAN = #'Extension'{
        extnID = ?'id-ce-subjectAltName',
        extnValue = [{dNSName, "localhost"}],
        critical = false
    },
    Key = {namedCurve, ?'secp256r1'},
    TLS = public_key:pkix_test_data(#{
        root => [{key, Key}, {digest, sha256}],
        peer => [{key, Key}, {digest, sha256}, {extensions, [SAN]}]
    }),
    Name = make_ref(),
    DataDir = filename:join(filename:dirname(code:which(?MODULE)), "openai_http_SUITE_data"),
    Settings = maps:merge(#{data_dir => DataDir, observer => undefined}, Options),
    Dispatch = cowboy_router:compile([{'_', [{"/[...]", ?MODULE, Settings}]}]),
    {ok, _} = cowboy:start_tls(
        Name,
        #{
            socket_opts =>
                [{ip, {127, 0, 0, 1}}, {port, 0} | TLS]
        },
        #{env => #{dispatch => Dispatch}}
    ),
    Port = integer_to_binary(ranch:get_port(Name)),
    #{
        listener => Name,
        cacerts => proplists:get_value(cacerts, TLS),
        url => <<"https://localhost:", Port/binary, "/">>,
        wrong_host => <<"https://127.0.0.1:", Port/binary, "/">>
    }.

stop(#{listener := Name}) -> cowboy:stop_listener(Name).

init(Req0, Settings) ->
    {Body, Req} = read_body(Req0, []),
    Info = #{
        method => cowboy_req:method(Req),
        path => cowboy_req:path(Req),
        query => cowboy_req:qs(Req),
        authorization => cowboy_req:header(<<"authorization">>, Req),
        body => Body,
        connection => maps:get(pid, Req)
    },
    notify(Settings, {fixture_request, self(), Info}),
    Path = cowboy_req:path(Req),
    Response = respond(Path, Req, Info, Settings),
    {ok, Response, Settings}.

respond(<<"/v1/models">>, Req, Info, #{data_dir := Dir}) ->
    case {maps:get(method, Info), maps:get(authorization, Info)} of
        {<<"GET">>, <<"Bearer fake-test-key">>} -> captured("success", 200, Req, Dir);
        {<<"GET">>, <<"Bearer fake-invalid-key">>} -> captured("invalid-key", 401, Req, Dir);
        _ -> cowboy_req:reply(400, #{}, <<"Unsupported fixture input">>, Req)
    end;
respond(<<"/v1/echo">>, Req, Info, _) ->
    Echo = maps:remove(connection, Info),
    cowboy_req:reply(200, #{<<"content-type">> => <<"application/json">>}, json:encode(Echo), Req);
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
    Count =
        case Path of
            <<"/v1/at-limit">> -> 16;
            _ -> 17
        end,
    lists:foreach(
        fun(_) -> cowboy_req:stream_body(binary:copy(<<"x">>, 65536), nofin, Stream) end,
        lists:seq(1, Count)
    ),
    ok = cowboy_req:stream_body(<<>>, fin, Stream),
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

read_body(Req, Acc) ->
    case cowboy_req:read_body(Req) of
        {ok, Body, Next} -> {iolist_to_binary(lists:reverse([Body | Acc])), Next};
        {more, Body, Next} -> read_body(Next, [Body | Acc])
    end.

chunks(Req, Settings) ->
    receive
        {chunk, Body} ->
            ok = cowboy_req:stream_body(Body, nofin, Req),
            notify(Settings, {fixture_chunk, self()}),
            chunks(Req, Settings);
        {finish, Body} ->
            ok = cowboy_req:stream_body(Body, fin, Req),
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
