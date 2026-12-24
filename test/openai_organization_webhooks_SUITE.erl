%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_organization_webhooks_SUITE).

-moduledoc "Organization webhook wire contracts, lazy pagination, one-shot secrets and admin credential isolation on a controlled HTTPS peer.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([operations/1, pagination/1, no_secret_retries/1, validation/1]).

suite() ->
    [{timetrap, {seconds, 60}}].

all() ->
    [operations, pagination, no_secret_retries, validation].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "All non-page methods preserve wire fields, escaped IDs, typed results, metadata and repeated parsing in normal/raw/Body modes.".
operations(_) ->
    Endpoint = endpoint(<<"wh_fixture">>),
    Secret = Endpoint#{<<"signing_secret">> => <<"fake-signing-secret">>},
    Events = [<<"organization.health.alert.triggered">>],
    Params = #{
        event_types => Events, name => <<"fixture">>, url => <<"https://receiver.invalid/hook">>
    },
    Expected = #{
        <<"event_types">> => Events,
        <<"name">> => <<"fixture">>,
        <<"url">> => <<"https://receiver.invalid/hook">>
    },
    Root = <<"/v1/organization/webhook_endpoints">>,
    Item = <<Root/binary, "/wh%2Ffixture">>,
    Cases = [
        {create, <<"POST">>, Root, Expected, Secret, fun(C, O) ->
            openai_admin_organization_webhooks:create(C, Params, O)
        end},
        {retrieve, <<"GET">>, Item, undefined, Endpoint, fun(C, O) ->
            openai_admin_organization_webhooks:retrieve(C, <<"wh/fixture">>, O)
        end},
        {update, <<"POST">>, Item, #{<<"name">> => <<"renamed">>}, Endpoint, fun(C, O) ->
            openai_admin_organization_webhooks:update(
                C, <<"wh/fixture">>, #{name => <<"renamed">>, url => omit}, O
            )
        end},
        {delete, <<"DELETE">>, Item, undefined,
            #{
                <<"id">> => <<"wh_fixture">>,
                <<"deleted">> => true,
                <<"object">> => <<"webhook_endpoint.deleted">>
            },
            fun(C, O) ->
                openai_admin_organization_webhooks:delete(C, <<"wh/fixture">>, O)
            end},
        {rotate_secret, <<"POST">>, <<Item/binary, "/rotate_secret">>,
            #{<<"keep_old_secret_active_for_24_hours">> => false}, Secret, fun(C, O) ->
                openai_admin_organization_webhooks:rotate_secret(
                    C, <<"wh/fixture">>, #{keep_old_secret_active_for_24_hours => false}, O
                )
            end},
        {test, <<"POST">>, <<Item/binary, "/test">>, #{<<"event_type">> => hd(Events)},
            #{
                <<"event_type">> => hd(Events),
                <<"object">> => <<"webhook_endpoint.test">>,
                <<"status_code">> => 202,
                <<"success">> => true,
                <<"webhook_endpoint_id">> => <<"wh_fixture">>
            },
            fun(C, O) ->
                openai_admin_organization_webhooks:test(
                    C, <<"wh/fixture">>, #{event_type => hd(Events)}, O
                )
            end},
        {event_types_list, <<"GET">>, <<"/v1/organization/webhook_event_types">>, undefined,
            #{<<"data">> => Events, <<"object">> => <<"list">>}, fun(C, O) ->
                openai_admin_organization_webhooks_event_types:list(C, O)
            end}
    ],
    lists:foreach(
        fun({Operation, Method, Path, Body, Response, Call}) ->
            lists:foreach(
                fun(Kind) ->
                    with_fixture(#{Path => [step(Response)]}, #{}, fun(Client) ->
                        {ok, Container} = Call(Client, options(Kind, mode(Operation))),
                        captured(Method, Path, <<>>, Body),
                        ?assertEqual(Response, parsed(Kind, Container, false))
                    end)
                end,
                [normal, raw, body]
            )
        end,
        Cases
    ).

-doc "Nonempty cursor pages retain order/limit and after across lazy continuations in all response modes.".
pagination(_) ->
    Path = <<"/v1/organization/webhook_endpoints">>,
    First = endpoint(<<"wh_one">>),
    Second = endpoint(<<"wh_two">>),
    Page1 = #{
        <<"object">> => <<"list">>,
        <<"data">> => [First],
        <<"has_more">> => true,
        <<"last_id">> => <<"wh_one">>
    },
    Page2 = #{
        <<"object">> => <<"list">>,
        <<"data">> => [Second],
        <<"has_more">> => false,
        <<"last_id">> => <<"wh_two">>
    },
    lists:foreach(
        fun(Kind) ->
            with_fixture(#{Path => [step(Page1), step(Page2)]}, #{}, fun(Client) ->
                {ok, Container} = openai_admin_organization_webhooks:list(
                    Client,
                    #{limit => 1, order => <<"asc">>, 'after' => omit},
                    options(Kind, page)
                ),
                captured(<<"GET">>, Path, <<"limit=1&order=asc">>, undefined),
                Page = parsed_page(Kind, Container),
                ?assertEqual([First], [openai_response:to_map(I) || I <- openai_page:items(Page)]),
                ?assert(openai_page:has_next_page(Page)),
                {ok, NextContainer} = openai_page:get_next_page(Page),
                captured(<<"GET">>, Path, <<"after=wh_one&limit=1&order=asc">>, undefined),
                Next = parsed_page(normal, NextContainer),
                ?assertEqual([Second], [openai_response:to_map(I) || I <- openai_page:items(Next)]),
                ?assertNot(openai_page:has_next_page(Next))
            end)
        end,
        [normal, raw, body]
    ).

-doc "Creation and rotation return the original 500 once, despite Client and request retry settings.".
no_secret_retries(_) ->
    Calls = [
        {<<"/v1/organization/webhook_endpoints">>, fun(C) ->
            openai_admin_organization_webhooks:create(
                C,
                #{
                    event_types => [],
                    name => <<"fixture">>,
                    url => <<"https://receiver.invalid/hook">>
                },
                #{max_retries => 3}
            )
        end},
        {<<"/v1/organization/webhook_endpoints/wh_fixture/rotate_secret">>, fun(C) ->
            openai_admin_organization_webhooks:rotate_secret(C, <<"wh_fixture">>, #{}, #{
                max_retries => 3
            })
        end}
    ],
    lists:foreach(
        fun({Path, Call}) ->
            Failure = #{
                response => #{
                    status => 500,
                    body => <<"{\"error\":{\"message\":\"fixture failure\"}}">>,
                    headers => #{<<"content-type">> => <<"application/json">>}
                }
            },
            with_fixture(#{Path => [Failure]}, #{max_retries => 3}, fun(Client) ->
                ?assertMatch({error, #{status := 500}}, Call(Client)),
                receive
                    {fixture_request, _, _} -> ok
                after 3000 -> error(no_request)
                end,
                receive
                    {fixture_request, _, _} -> error(secret_operation_retried)
                after 0 -> ok
                end
            end)
        end,
        Calls
    ).

-doc "Invalid identifiers, missing/unknown fields and ordinary credentials fail before sending any request.".
validation(_) ->
    with_fixture(#{}, #{}, fun(Client) ->
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_admin_organization_webhooks:create(Client, #{})
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_admin_organization_webhooks:retrieve(Client, <<>>)
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_admin_organization_webhooks, update, [
                Client, <<"wh_fixture">>, #{unknown => true}
            ])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_admin_organization_webhooks:list(Client, #{
                order => <<"asc">>, <<"order">> => <<"desc">>
            })
        )
    end),
    with_fixture(#{}, #{admin_api_key => undefined}, fun(Client) ->
        ?assertMatch(
            {error, #{kind := missing_credentials}},
            openai_admin_organization_webhooks_event_types:list(Client)
        ),
        ?assertMatch(
            {error, #{kind := missing_credentials}},
            openai_admin_organization_webhooks:retrieve(Client, <<"wh_fixture">>)
        )
    end),
    receive
        {fixture_request, _, _} -> error(unexpected_http)
    after 0 -> ok
    end.

mode(create) ->
    admin_webhooks_create;
mode(retrieve) ->
    admin_webhooks_retrieve;
mode(update) ->
    admin_webhooks_update;
mode(delete) ->
    admin_webhooks_delete;
mode(rotate_secret) ->
    admin_webhooks_rotate_secret;
mode(test) ->
    admin_webhooks_test;
mode(event_types_list) ->
    admin_webhooks_event_types_list.

options(normal, _) ->
    #{};
options(Kind, Mode) ->
    #{response_mode => {Kind, Mode}}.

endpoint(ID) ->
    #{
        <<"id">> => ID,
        <<"object">> => <<"webhook_endpoint">>,
        <<"created_at">> => 1,
        <<"event_types">> => [<<"organization.health.alert.triggered">>],
        <<"name">> => <<"fixture">>,
        <<"url">> => <<"https://receiver.invalid/hook">>
    }.

step(Data) ->
    #{
        response => #{
            status => 200,
            body => iolist_to_binary(json:encode(Data)),
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_org_webhooks_fixture">>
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
    ?assertEqual(<<"Bearer fake-organization-admin">>, maps:get(authorization, Info)),
    case Body of
        undefined -> ?assertEqual(<<>>, maps:get(body, Info));
        _ -> ?assertEqual(Body, json:decode(maps:get(body, Info)))
    end.

parsed_page(Kind, Container) ->
    parsed(Kind, Container, true).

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
                    <<"req_org_webhooks_fixture">>,
                    maps:get(request_id, openai_page:metadata(Parsed))
                ),
                Parsed;
            false ->
                ?assertEqual(<<"req_org_webhooks_fixture">>, openai_response:request_id(Parsed)),
                openai_response:to_map(Parsed)
        end
    after
        case Kind of
            body -> ok = openai_body:release(Container);
            _ -> ok
        end
    end.

with_fixture(Routes, Extra, Fun) ->
    Fixture = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    try
        {ok, Client} = openai:new(
            maps:merge(
                #{
                    base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                    trust_env => false,
                    max_retries => 0,
                    total_timeout_ms => 5000,
                    api_key => <<"fake-ordinary-key">>,
                    admin_api_key => <<"fake-organization-admin">>,
                    tls => #{cacerts => maps:get(cacerts, Fixture)}
                },
                Extra
            )
        ),
        try
            Fun(Client)
        after
            ok = openai:close(Client)
        end,
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end.

%% Deliberately invalid arguments cross the public type boundary.
boundary_call(Module, Function, Arguments) ->
    apply(Module, Function, Arguments).
