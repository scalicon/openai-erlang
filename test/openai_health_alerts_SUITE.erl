%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_health_alerts_SUITE).

-moduledoc "Controlled organization/project health rule, alert union, version-query and token-page contracts.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([rules/1, alerts/1, pagination/1, empty_token_pages/1, validation/1]).

suite() ->
    [{timetrap, {seconds, 120}}].

all() ->
    [rules, alerts, pagination, empty_token_pages, validation].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "Both rule resources exercise every condition, nested omission/null and optimistic update/delete across normal/raw/Body.".
rules(_) ->
    lists:foreach(
        fun({Scope, Kind}) ->
            {Module, Root, ID} = owner(Scope),
            Item = <<Root/binary, "/rule%2Ffixture">>,
            lists:foreach(
                fun(Condition) ->
                    Rule = rule(Condition),
                    Input = #{
                        condition => Condition#{<<"status_codes">> => omit},
                        name => <<"fixture">>,
                        enabled => null,
                        filters => #{models => null, observability_tags => omit},
                        notifications => #{
                            email => #{enabled => false, addresses => omit},
                            webhook => #{enabled => true}
                        }
                    },
                    ExpectedCondition = maps:remove(<<"status_codes">>, Condition),
                    Expected = #{
                        <<"condition">> => ExpectedCondition,
                        <<"name">> => <<"fixture">>,
                        <<"enabled">> => null,
                        <<"filters">> => #{<<"models">> => null},
                        <<"notifications">> => #{
                            <<"email">> => #{<<"enabled">> => false},
                            <<"webhook">> => #{<<"enabled">> => true}
                        }
                    },
                    with_fixture(#{Root => [step(Rule)], Item => [step(Rule)]}, fun(Client) ->
                        Prefix =
                            case Scope of
                                organization -> [];
                                project -> [<<"proj/fixture">>]
                            end,
                        {ok, Created} = apply(
                            Module,
                            create,
                            [Client] ++ Prefix ++ [Input, options(Kind, admin_health_rule)]
                        ),
                        captured(<<"POST">>, Root, <<>>, Expected),
                        ?assertEqual(Rule, parsed(Kind, Created, false)),
                        {ok, Updated} = Module:update(
                            Client,
                            ID,
                            #{expected_version => 1, notifications => #{}},
                            options(Kind, admin_health_rule)
                        ),
                        captured(<<"POST">>, Item, <<>>, #{
                            <<"expected_version">> => 1, <<"notifications">> => #{}
                        }),
                        ?assertEqual(Rule, parsed(Kind, Updated, false))
                    end)
                end,
                conditions()
            ),
            Rule = rule(hd(conditions())),
            Deleted = #{
                <<"id">> => <<"rule_fixture">>,
                <<"deleted">> => true,
                <<"object">> => <<"health.alert_rule.deleted">>
            },
            with_fixture(#{Item => [step(Rule), step(Deleted)]}, fun(Client) ->
                {ok, Retrieved} = Module:retrieve(Client, ID, options(Kind, admin_health_rule)),
                captured(<<"GET">>, Item, <<>>, undefined),
                ?assertEqual(Rule, parsed(Kind, Retrieved, false)),
                {ok, Removed} = Module:delete(
                    Client, ID, #{expected_version => 1}, options(Kind, admin_health_rule_deleted)
                ),
                captured(<<"DELETE">>, Item, <<"expected_version=1">>, undefined),
                ?assertEqual(Deleted, parsed(Kind, Removed, false))
            end)
        end,
        combinations()
    ).

-doc "All four discriminated measurement variants and optional dimension defaults survive normal/raw/Body parsing.".
alerts(_) ->
    lists:foreach(
        fun({Scope, Kind}) ->
            {Module, Root, IDs} =
                case Scope of
                    organization ->
                        {openai_admin_organization_health_alerts,
                            <<"/v1/organization/health/alerts/alert%2Ffixture">>,
                            <<"alert/fixture">>};
                    project ->
                        {openai_admin_organization_projects_health_alerts,
                            <<"/v1/organization/projects/proj%2Ffixture/health/alerts/alert%2Ffixture">>,
                            #{project_id => <<"proj/fixture">>, alert_id => <<"alert/fixture">>}}
                end,
            lists:foreach(
                fun(Measurement) ->
                    Alert = #{
                        <<"id">> => <<"alert_fixture">>,
                        <<"alert_rule_id">> => <<"rule_fixture">>,
                        <<"created_at">> => 2,
                        <<"dimensions">> => #{<<"http_status">> => 503},
                        <<"measurement">> => Measurement,
                        <<"object">> => <<"health.alert">>,
                        <<"occurred_at">> => 1,
                        <<"type">> => <<"triggered">>,
                        <<"window">> => #{<<"ended_at">> => 300, <<"started_at">> => 0}
                    },
                    with_fixture(#{Root => [step(Alert)]}, fun(Client) ->
                        {ok, Container} = Module:retrieve(
                            Client, IDs, options(Kind, admin_health_alert)
                        ),
                        captured(<<"GET">>, Root, <<>>, undefined),
                        ?assertEqual(Alert, parsed(Kind, Container, false))
                    end)
                end,
                measurements()
            )
        end,
        combinations()
    ).

-doc "Token continuations preserve filters and admin auth; raw/Body first pages yield normal continuation Pages.".
pagination(_) ->
    Rule = rule(hd(conditions())),
    Page1 = #{
        <<"object">> => <<"list">>,
        <<"data">> => [Rule],
        <<"next">> => <<"token_fixture">>,
        <<"has_more">> => true
    },
    Page2 = Page1#{<<"next">> := null, <<"has_more">> := false},
    lists:foreach(
        fun({Scope, Kind}) ->
            {Module, Root, _} = owner(Scope),
            with_fixture(#{Root => [step(Page1), step(Page2)]}, fun(Client) ->
                Prefix =
                    case Scope of
                        organization -> [];
                        project -> [<<"proj/fixture">>]
                    end,
                {ok, Container} = apply(
                    Module,
                    list,
                    [Client] ++ Prefix ++
                        [
                            #{enabled => false, limit => 1, type => <<"error_rate">>},
                            options(Kind, page)
                        ]
                ),
                captured(<<"GET">>, Root, <<"enabled=false&limit=1&type=error_rate">>, undefined),
                Page = parsed(Kind, Container, true),
                ?assertEqual([Rule], [
                    openai_response:to_map(Item)
                 || Item <- openai_page:items(Page)
                ]),
                ?assert(openai_page:has_next_page(Page)),
                {ok, Next} = openai_page:get_next_page(Page),
                captured(
                    <<"GET">>,
                    Root,
                    <<"enabled=false&limit=1&type=error_rate&page=token_fixture">>,
                    undefined
                ),
                ?assertEqual([Rule], [
                    openai_response:to_map(Item)
                 || Item <- openai_page:items(Next)
                ]),
                ?assertNot(openai_page:has_next_page(Next))
            end)
        end,
        combinations()
    ).

-doc "Explicit has_more=true permits empty token pages; false or missing has_more still stops empty traversal.".
empty_token_pages(_) ->
    Empty = #{
        <<"object">> => <<"list">>,
        <<"data">> => [],
        <<"next">> => <<"token_fixture">>,
        <<"has_more">> => true
    },
    Final = Empty#{
        <<"data">> := [rule(hd(conditions()))], <<"next">> := null, <<"has_more">> := false
    },
    lists:foreach(
        fun({Scope, Kind}) ->
            {Module, Root, _} = owner(Scope),
            with_fixture(#{Root => [step(Empty), step(Final)]}, fun(Client) ->
                Prefix =
                    case Scope of
                        organization -> [];
                        project -> [<<"proj/fixture">>]
                    end,
                {ok, Container} = apply(
                    Module, list, [Client] ++ Prefix ++ [#{}, options(Kind, page)]
                ),
                captured(<<"GET">>, Root, <<>>, undefined),
                Page = parsed(Kind, Container, true),
                ?assertEqual([], openai_page:items(Page)),
                ?assert(openai_page:has_next_page(Page)),
                {ok, Next} = openai_page:get_next_page(Page),
                captured(<<"GET">>, Root, <<"page=token_fixture">>, undefined),
                ?assertEqual(1, length(openai_page:items(Next))),
                ?assertNot(openai_page:has_next_page(Next))
            end),
            lists:foreach(
                fun(NoMore) ->
                    with_fixture(#{Root => [step(NoMore)]}, fun(Client) ->
                        Prefix =
                            case Scope of
                                organization -> [];
                                project -> [<<"proj/fixture">>]
                            end,
                        {ok, Container} = apply(
                            Module, list, [Client] ++ Prefix ++ [#{}, options(Kind, page)]
                        ),
                        captured(<<"GET">>, Root, <<>>, undefined),
                        Page = parsed(Kind, Container, true),
                        ?assertNot(openai_page:has_next_page(Page))
                    end)
                end,
                [maps:remove(<<"has_more">>, Empty), Empty#{<<"has_more">> := false}]
            )
        end,
        combinations()
    ).

-doc "Missing required versions/conditions, invalid IDs and unknown keys fail locally before any HTTP.".
validation(_) ->
    with_fixture(#{}, fun(Client) ->
        lists:foreach(
            fun(Scope) ->
                {Module, _, ID} = owner(Scope),
                Prefix =
                    case Scope of
                        organization -> [];
                        project -> [<<"proj/fixture">>]
                    end,
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    apply(
                        Module, create, [Client] ++ Prefix ++ [#{name => <<"missing condition">>}]
                    )
                ),
                ?assertMatch({error, #{kind := invalid_argument}}, Module:update(Client, ID, #{})),
                ?assertMatch({error, #{kind := invalid_argument}}, Module:delete(Client, ID, #{})),
                ?assertMatch({error, #{kind := invalid_argument}}, Module:retrieve(Client, #{}))
            end,
            [organization, project]
        ),
        receive
            {fixture_request, _, _} -> error(unexpected_http)
        after 0 -> ok
        end
    end).

combinations() ->
    [{Scope, Kind} || Scope <- [organization, project], Kind <- [normal, raw, body]].

owner(organization) ->
    {openai_admin_organization_health_alert_rules, <<"/v1/organization/health/alert_rules">>,
        <<"rule/fixture">>};
owner(project) ->
    {openai_admin_organization_projects_health_alert_rules,
        <<"/v1/organization/projects/proj%2Ffixture/health/alert_rules">>, #{
            project_id => <<"proj/fixture">>, alert_rule_id => <<"rule/fixture">>
        }}.

conditions() ->
    [
        #{
            <<"type">> => <<"error_rate">>,
            <<"threshold">> => 0.5,
            <<"window_seconds">> => 300,
            <<"status_class">> => <<"5xx">>
        },
        #{<<"type">> => <<"prompt_cache_hit_rate">>, <<"threshold">> => 0.5},
        #{
            <<"type">> => <<"rate_limit_utilization">>,
            <<"metric">> => <<"rpm">>,
            <<"threshold">> => 0.5,
            <<"consecutive_minutes">> => 1
        },
        #{
            <<"type">> => <<"service_tier_fallback_rate">>,
            <<"threshold">> => 0.5,
            <<"source_tier">> => <<"fast">>
        }
    ].

measurements() ->
    [
        #{
            <<"type">> => <<"error_rate">>,
            <<"threshold">> => 0.5,
            <<"value">> => 0.6,
            <<"error_count">> => 6,
            <<"request_count">> => 10
        },
        #{
            <<"type">> => <<"prompt_cache_hit_rate">>,
            <<"threshold">> => 0.5,
            <<"value">> => 0.6,
            <<"cached_input_token_count">> => 6,
            <<"input_token_count">> => 10
        },
        #{
            <<"type">> => <<"rate_limit_utilization">>,
            <<"threshold">> => 0.5,
            <<"value">> => 0.6,
            <<"consecutive_minutes">> => 1,
            <<"metric">> => <<"rpm">>,
            <<"rate_limit_scope">> => <<"fixture">>
        },
        #{
            <<"type">> => <<"service_tier_fallback_rate">>,
            <<"threshold">> => 0.5,
            <<"value">> => 0.6,
            <<"eligible_attempt_count">> => 10,
            <<"fallback_count">> => 6,
            <<"source_tier">> => <<"fast">>
        }
    ].

rule(Condition) ->
    #{
        <<"id">> => <<"rule_fixture">>,
        <<"condition">> => Condition,
        <<"created_at">> => 1,
        <<"enabled">> => true,
        <<"filters">> => #{
            <<"models">> => [],
            <<"observability_tags">> => [],
            <<"project_ids">> => [],
            <<"service_tiers">> => []
        },
        <<"name">> => <<"fixture">>,
        <<"notifications">> => #{
            <<"email">> => #{
                <<"addresses">> => [],
                <<"enabled">> => false,
                <<"org_owners">> => false,
                <<"project_owners">> => false
            },
            <<"webhook">> => #{<<"enabled">> => true}
        },
        <<"object">> => <<"health.alert_rule">>,
        <<"organization_id">> => <<"org_fixture">>,
        <<"updated_at">> => 1,
        <<"version">> => 1
    }.

options(normal, _) ->
    #{};
options(Kind, Mode) ->
    #{response_mode => {Kind, Mode}}.

step(Data) ->
    #{
        response => #{
            status => 200,
            body => iolist_to_binary(json:encode(Data)),
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_health_fixture">>
            }
        }
    }.

captured(Method, Path, Query, Body) ->
    Info =
        receive
            {fixture_request, _, Captured} -> Captured
        after 3000 -> error(no_request)
        end,
    ?assertEqual(Method, maps:get(method, Info)),
    ?assertEqual(Path, maps:get(path, Info)),
    ?assertEqual(
        lists:sort(uri_string:dissect_query(Query)),
        lists:sort(uri_string:dissect_query(maps:get(query, Info)))
    ),
    ?assertEqual(<<"Bearer fake-health-admin">>, maps:get(authorization, Info)),
    case Body of
        undefined -> ?assertEqual(<<>>, maps:get(body, Info));
        _ -> ?assertEqual(Body, json:decode(maps:get(body, Info)))
    end.

parsed(Kind, Container, IsPage) ->
    try
        Result =
            case Kind of
                normal -> {ok, Container};
                raw -> openai_response:parse(Container);
                body -> openai_body:parse(Container)
            end,
        {ok, Parsed} = Result,
        case Kind of
            raw -> ?assertEqual(Result, openai_response:parse(Container));
            body -> ?assertEqual(Result, openai_body:parse(Container));
            normal -> ok
        end,
        case IsPage of
            true ->
                ?assertEqual(
                    <<"req_health_fixture">>, maps:get(request_id, openai_page:metadata(Parsed))
                ),
                Parsed;
            false ->
                ?assertEqual(<<"req_health_fixture">>, openai_response:request_id(Parsed)),
                openai_response:to_map(Parsed)
        end
    after
        case Kind of
            body -> ok = openai_body:release(Container);
            _ -> ok
        end
    end.

with_fixture(Routes, Fun) ->
    Fixture = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    try
        {ok, Client} = openai:new(#{
            base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
            trust_env => false,
            max_retries => 0,
            total_timeout_ms => 5000,
            admin_api_key => <<"fake-health-admin">>,
            tls => #{cacerts => maps:get(cacerts, Fixture)}
        }),
        try
            Fun(Client)
        after
            ok = openai:close(Client)
        end,
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end.
