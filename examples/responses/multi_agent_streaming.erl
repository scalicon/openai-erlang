%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(multi_agent_streaming).

-moduledoc """
Compare fictional proposals and label each agent's output.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/responses/multi_agent_streaming.erl").
3> multi_agent_streaming:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/multi_agent_streaming.erl").
multi_agent_streaming:run().
```

Example output (model responses vary):

````text
/root/alpha: Alpha launches four weeks sooner and costs $30k less as quoted. Its managed vendor offers a 99.9% SLA, a stronger stated commitment than Beta’s 99.5% target, though neither establishes actual uptime. Alpha is the better choice if external data processing is permitted and the vendor’s security controls and SLA terms pass review. If data must remain in the VPC, choose Beta.
/root/beta: Beta launches in 6 weeks and costs $70k as quoted: 4 weeks slower and $30k more than Alpha. Its 99.5% availability figure is a target, not an SLA, so it offers less assurance on paper without proving lower actual uptime. Self-hosting keeps data in the VPC, making Beta preferable if that is a firm requirement, but your team takes on patching, monitoring, and incident response. Confirm that the quoted costs cover comparable items and that the team can support the availability target.
/root: **Recommendation: Choose Alpha if external data processing is permitted and the vendor passes security review. Choose Beta if data must stay inside the VPC.**

I delegated Alpha and Beta to separate agents. Their assessments show that Alpha leads on launch speed, quoted cost, and stated availability, while Beta meets the stricter data boundary.

| Criterion | Alpha | Beta | Takeaway |
% ...
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Compare fictional proposals and label each agent's output.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Delegated output can interleave. Print each complete message with its agent name.
        Prompt =
            <<"Compare these fictional proposals on speed, cost, reliability, and security.\nProposal Alpha: 2-week launch, $40k, managed vendor, 99.9% SLA, data leaves the VPC.\nProposal Beta: 6-week launch, $70k, self-hosted, 99.5% target, data stays in the VPC.\nDelegate each proposal to a separate agent, then compare their evidence and recommend one.">>,
        Params = #{
            model => ?MODEL,
            input => Prompt,
            multi_agent => #{<<"enabled">> => true},
            store => false
        },
        {ok, Stream} = openai_beta_responses:create(Client, Params#{
            stream => true, betas => [<<"responses_multi_agent=v1">>]
        }),
        try
            read(Stream, #{}, false)
        after
            openai_stream:close(Stream)
        end
    after
        ok = openai:close(Client)
    end.

-doc "Track output indexes and wait for coordinator completion.".
-spec read(openai_stream:stream(), map(), boolean()) -> ok.
read(Stream, Names, Seen) ->
    {ok, Value} = openai_stream:next(Stream),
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
            read(Stream, Names#{Name => true}, Seen orelse Name =:= <<"/root">>);
        #{<<"type">> := <<"response.completed">>, <<"response">> := Response} ->
            case Event of
                #{<<"agent">> := #{<<"agent_name">> := Other}} when Other =/= <<"/root">> ->
                    read(Stream, Names, Seen);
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
            read(Stream, Names, Seen)
    end.
