%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(agents_budget_warnings).

-moduledoc """
Summarize an existing Agent session and report budget threshold events.

Supply OPENAI_API_KEY and OPENAI_AGENT_SESSION_ID for your own budget-enabled session.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/agents_budget_warnings.erl").
3> agents_budget_warnings:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/agents_budget_warnings.erl").
agents_budget_warnings:run().
```

No recorded output. This requires a configured external account or session.
""".

-export([run/0]).

-doc "Summarize an existing Agent session and report budget threshold events.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Enable result collection before pulling events so the final answer includes the
        % whole turn.
        Id = list_to_binary(os:getenv("OPENAI_AGENT_SESSION_ID")),
        {ok, Stream} = openai_beta_agents_sessions:stream(Client, Id, #{
            input => <<"Summarize the latest progress in one sentence.">>
        }),
        try
            {ok, Stream} = openai_agent_stream:with_result_collection(Stream),
            watch(Stream),
            {ok, Result} = openai_agent_stream:get_final_result(Stream),
            io:format("~ts~n", [maps:get(output_text, Result)])
        after
            openai_stream:close(Stream)
        end
    after
        ok = openai:close(Client)
    end.

-doc "Inspect each event before reading the final result.".
-spec watch(openai_stream:stream()) -> ok.
watch(Stream) ->
    case openai_stream:next(Stream) of
        eos ->
            ok;
        {ok, Event} ->
            case Event of
                #{
                    <<"type">> := <<"agent.session.budget_consumed_percentage">>,
                    <<"threshold_percentage">> := Threshold,
                    <<"spend_control">> := #{<<"limit">> := Limit, <<"currency">> := Currency}
                } ->
                    io:format("Crossed ~p% of ~ts ~.2f~n", [Threshold, Currency, Limit / 100]);
                _ ->
                    ok
            end,
            watch(Stream)
    end.
