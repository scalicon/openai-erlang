%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(api_key).

-moduledoc "Local Client lifecycle using only the public API and a fake key.".

-export([run/0]).

-spec run() -> ok.
run() ->
    {ok, _} = application:ensure_all_started(openai),
    %% Explicit URLs take precedence over OPENAI_BASE_URL; no connection is opened.
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => <<"https://example.com/v1">>,
        organization => <<"org-example">>,
        project => <<"proj-example">>,
        default_headers => [{<<"X-Example">>, <<"base">>}],
        default_query => #{<<"example">> => [<<"base">>, <<"second">>]}
    }),
    try
        {ok, Derived} = openai:with_options(Client, #{
            base_url => <<"https://example.com/custom///">>,
            organization => <<"org-derived">>,
            project => <<"proj-derived">>,
            default_headers => [{<<"X-Example">>, <<"derived">>}],
            default_query => #{<<"example">> => [<<"derived">>]}
        }),
        %% Named HTTP routing only; selecting an endpoint does not open a connection.
        {ok, Regional} = openai:with_options(Derived, #{data_residency => <<"eu">>}),
        {ok, Replaced} = openai:with_options(Regional, #{
            base_url => <<"https://example.com/v1">>,
            set_default_headers => [],
            set_default_query => #{}
        }),
        ok = openai:close(Replaced),
        io:format("Derived Client closed the shared context; no network requests made.~n")
    after
        ok = openai:close(Client)
    end.
