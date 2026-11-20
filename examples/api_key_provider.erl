%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(api_key_provider).

-moduledoc "Client creation stores a user callback without evaluating it.".

-export([run/0]).

-spec run() -> ok.
run() ->
    {ok, _} = application:ensure_all_started(openai),
    Provider = fun() ->
        <<"fake-example-provider-key">>
    end,
    {ok, Client} = openai:new(#{api_key => Provider}),
    try
        io:format("Client created; the credential callback has not been evaluated.~n")
    after
        ok = openai:close(Client)
    end.
