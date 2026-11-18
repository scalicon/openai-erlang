%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_https_fixture).
-moduledoc "Minimal Cowboy HTTPS listener for connection tests; no API scenarios yet.".
-include_lib("public_key/include/public_key.hrl").
-export([start/0, stop/1, init/2]).

start() ->
    SAN = #'Extension'{extnID = ?'id-ce-subjectAltName',
        extnValue = [{dNSName, "localhost"}], critical = false},
    Key = {namedCurve, ?'secp256r1'},
    TLS = public_key:pkix_test_data(#{root => [{key, Key}, {digest, sha256}],
        peer => [{key, Key}, {digest, sha256}, {extensions, [SAN]}]}),
    Name = make_ref(),
    Dispatch = cowboy_router:compile([{'_', [{"/", ?MODULE, []}]}]),
    {ok, _} = cowboy:start_tls(Name, #{socket_opts =>
        [{ip, {127, 0, 0, 1}}, {port, 0} | TLS]}, #{env => #{dispatch => Dispatch}}),
    Port = integer_to_binary(ranch:get_port(Name)),
    #{listener => Name, cacerts => proplists:get_value(cacerts, TLS),
        url => <<"https://localhost:", Port/binary, "/">>,
        wrong_host => <<"https://127.0.0.1:", Port/binary, "/">>}.

stop(#{listener := Name}) -> cowboy:stop_listener(Name).

init(Req, State) ->
    {ok, cowboy_req:reply(204, Req), State}.
