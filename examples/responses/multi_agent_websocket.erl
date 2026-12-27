%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(multi_agent_websocket).

-moduledoc """
Compare fictional proposals and label each agent's output.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/responses/multi_agent_websocket.erl").
3> multi_agent_websocket:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/multi_agent_websocket.erl").
multi_agent_websocket:run().
```

Example output (model responses vary):

````text
/root/alpha: **Alpha:** The quoted 2-week launch is 4 weeks faster than Beta, and the quoted $40k is $30k lower. Confirm that the quotes cover the same costs, including ongoing operations. Alpha’s managed vendor offers a 99.9% SLA versus Beta’s 99.5% target; the SLA is a stronger stated commitment, not evidence of actual uptime. Review its exclusions and remedies.

Alpha’s main drawback is that data leaves the VPC. Choose Alpha if that transfer is permitted and the vendor’s data handling passes security review. If data must stay in the VPC, choose Beta.
/root/beta: **Beta:** Six-week launch and $70k quoted cost. Self-hosting may add ongoing infrastructure and staffing costs that aren’t specified. The 99.5% availability figure is a target, not an SLA or measured result; it corresponds to about 3 hours 36 minutes of downtime in a 30-day month. Data stays in the VPC, making Beta the better fit if residency is mandatory. That alone doesn’t establish stronger overall security: verify that backups and telemetry also stay in scope and that the team can handle patching, monitoring, and recovery.
/root: **Recommendation: Choose Alpha unless data must stay in the VPC.** Alpha launches four weeks sooner, costs $30k less as quoted, and offers a stronger stated availability commitment. If VPC residency is mandatory, choose Beta.

I delegated each proposal to a separate agent. Their assessments show the following trade-offs:
% ...
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Compare fictional proposals and label each agent's output.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Allow a burst of agent events while the shell prints the preceding answer.
        Prompt =
            <<"Compare these fictional proposals on speed, cost, reliability, and security.\nProposal Alpha: 2-week launch, $40k, managed vendor, 99.9% SLA, data leaves the VPC.\nProposal Beta: 6-week launch, $70k, self-hosted, 99.5% target, data stays in the VPC.\nDelegate each proposal to a separate agent, then compare their evidence and recommend one.">>,
        Params = #{
            model => ?MODEL,
            input => Prompt,
            multi_agent => #{<<"enabled">> => true},
            store => false
        },
        {ok, Connection} = openai_responses:connect(Client, #{
            websocket_connection_options => #{max_queue => 256},
            extra_headers => [{<<"OpenAI-Beta">>, <<"responses_multi_agent=v1">>}]
        }),
        try
            ok = openai_responses_connection:send(Connection, Params#{type => <<"response.create">>}),
            read(Connection, #{}, false)
        after
            openai_responses_connection:close(Connection)
        end
    after
        ok = openai:close(Client)
    end.

-doc "Track output indexes and wait for coordinator completion.".
-spec read(openai_responses_connection:connection(), map(), boolean()) -> ok.
read(Connection, Names, Seen) ->
    {ok, Value} = openai_responses_connection:recv(Connection, 120000),
    Event =
        case Value of
            #{<<"type">> := _} -> Value;
            _ -> openai_response:to_map(Value)
        end,
    case Event of
        #{<<"type">> := <<"response.output_text.done">>, <<"text">> := Text} when
            byte_size(Text) > 0
        ->
            Name =
                case Event of
                    #{<<"agent">> := #{<<"agent_name">> := AgentName}} -> AgentName;
                    _ -> <<"/root">>
                end,
            io:format("~ts: ~ts~n", [Name, Text]),
            read(Connection, Names#{Name => true}, Seen orelse Name =:= <<"/root">>);
        #{<<"type">> := <<"response.completed">>, <<"response">> := Response} ->
            case Event of
                #{<<"agent">> := #{<<"agent_name">> := Other}} when Other =/= <<"/root">> ->
                    read(Connection, Names, Seen);
                _ ->
                    #{<<"status">> := <<"completed">>} = Response,
                    true = Seen,
                    ok
            end;
        #{<<"type">> := EventType} when
            EventType =:= <<"error">>;
            EventType =:= <<"response.failed">>;
            EventType =:= <<"response.incomplete">>
        ->
            error(incomplete);
        _ ->
            read(Connection, Names, Seen)
    end.
