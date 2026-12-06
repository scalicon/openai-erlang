%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(browser_callbacks).

-moduledoc "A local Browser toolset with a read-only synthetic callback. No browser, network, files, script or device is opened; replace callbacks explicitly to integrate an application-owned driver.".

-export([run/0]).

-spec run() -> map().
run() ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    Driver = #{
        state => fun() ->
            #{
                <<"tabs">> => [
                    #{
                        <<"id">> => <<"local-tab">>,
                        <<"title">> => <<"Local fixture">>,
                        <<"url">> => <<"about:blank">>,
                        <<"active">> => true
                    }
                ]
            }
        end
    },
    try
        {ok, Browser} = openai_browser_tools:new(Client, #{
            driver => Driver, members => [<<"list_tabs">>]
        }),
        try
            {ok, Output} = openai_browser_tools:execute(
                Browser,
                #{
                    <<"type">> => <<"function_call">>,
                    <<"call_id">> => <<"local-call">>,
                    <<"name">> => <<"browser_list_tabs">>,
                    <<"arguments">> => <<"{}">>
                },
                #{}
            ),
            Output
        after
            {ok, #{status := closed}} = openai_browser_tools:close(Browser)
        end
    after
        ok = openai:close(Client)
    end.
