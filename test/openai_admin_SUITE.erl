%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_SUITE).

-moduledoc "Administrative credential isolation, request contracts and controlled HTTPS regressions.".

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    construction/1,
    security_vectors/1,
    resource_isolation/1,
    validation/1,
    undefined_inheritance/1,
    diagnostics/1,
    status_errors/1,
    concurrent_isolation/1,
    redirect_isolation/1
]).
-export([named_wire_extensions/1, project_key_wire_extensions/1, usage_reporting/1]).
-export([custom_storage_provider/1]).

suite() ->
    [{timetrap, {seconds, 60}}].

all() ->
    [
        construction,
        security_vectors,
        resource_isolation,
        validation,
        undefined_inheritance,
        diagnostics,
        status_errors,
        concurrent_isolation,
        redirect_isolation,
        named_wire_extensions,
        project_key_wire_extensions,
        usage_reporting,
        custom_storage_provider
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "Custom storage provider preserves request omission and response defaults across normal/raw/Body without contacting storage.".
custom_storage_provider(_) ->
    Provider = #{
        <<"type">> => <<"custom_endpoint">>,
        <<"endpoint_url">> => <<"https://storage.example.invalid">>,
        <<"signing_secret_hint">> => <<"fixture-hint">>
    },
    Data = #{
        <<"id">> => <<"storage_fixture">>,
        <<"created_at">> => 1,
        <<"geography">> => <<"us">>,
        <<"object">> => <<"organization.external_storage">>,
        <<"project_id">> => <<"proj_fixture">>,
        <<"provider">> => Provider,
        <<"status">> => <<"pending">>
    },
    Path = <<"/v1/organization/external_storage">>,
    Step = #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => iolist_to_binary(json:encode(Data))
        }
    },
    lists:foreach(
        fun(Kind) ->
            with_routes(#{Path => [Step]}, #{admin_api_key => <<"fake-admin">>}, fun(Client) ->
                Options =
                    case Kind of
                        normal -> #{};
                        _ -> #{response_mode => {Kind, admin_external_storage_create}}
                    end,
                RequestProvider = maps:remove(<<"signing_secret_hint">>, Provider),
                {ok, Container} = openai_admin_organization_external_storage:create(
                    Client,
                    #{
                        project_id => <<"proj_fixture">>,
                        provider => RequestProvider#{<<"geography">> => omit}
                    },
                    Options
                ),
                Info = observed(),
                ?assertEqual(<<"POST">>, maps:get(method, Info)),
                ?assertEqual(Path, maps:get(path, Info)),
                ?assertEqual(
                    #{<<"project_id">> => <<"proj_fixture">>, <<"provider">> => RequestProvider},
                    json:decode(maps:get(body, Info))
                ),
                Parsed = reporting_result(Kind, Container),
                ?assertEqual(Data, openai_response:to_map(Parsed)),
                Defaults = openai_response:to_map(Parsed, #{exclude_unset => false}),
                ?assertEqual(
                    Provider#{<<"signing_secret">> => null}, maps:get(<<"provider">>, Defaults)
                )
            end)
        end,
        [normal, raw, body]
    ),
    AuditData = #{
        <<"id">> => <<"audit_fixture">>,
        <<"type">> => <<"external_storage.registered">>,
        <<"external_storage.registered">> => #{
            <<"id">> => <<"storage_fixture">>,
            <<"data">> => #{<<"provider">> => #{<<"type">> => <<"custom_endpoint">>}}
        }
    },
    {ok, Audit} = openai_response:construct(AuditData, admin_audit_logs_list),
    lists:foreach(
        fun(ApiNames) ->
            Projected = openai_response:to_map(Audit, #{
                exclude_unset => false, use_api_names => ApiNames
            }),
            Key =
                case ApiNames of
                    true -> <<"external_storage.registered">>;
                    false -> <<"external_storage_registered">>
                end,
            Registration = maps:get(Key, Projected),
            AuditProvider = maps:get(<<"provider">>, maps:get(<<"data">>, Registration)),
            ?assertEqual(#{<<"type">> => <<"custom_endpoint">>}, AuditProvider),
            ?assertEqual(
                Projected,
                json:decode(
                    openai_response:to_json(
                        Audit,
                        #{exclude_unset => false, use_api_names => ApiNames}
                    )
                )
            )
        end,
        [true, false]
    ).

-doc "Product attribution, reporting families and completion windows retain query/alias semantics in normal/raw/Body.".
usage_reporting(_) ->
    Completion = #{
        <<"object">> => <<"organization.usage.completions.result">>,
        <<"input_tokens">> => 1,
        <<"output_tokens">> => 2,
        <<"num_model_requests">> => 1
    },
    Cost = #{
        <<"object">> => <<"organization.costs.result">>,
        <<"model_family">> => <<"fixture-family">>,
        <<"model">> => <<"model_fixture">>,
        <<"token_type">> => <<"input">>,
        <<"completion_window">> => <<"2h">>
    },
    lists:foreach(
        fun(Mode) ->
            {ok, Response} = openai_response:construct(usage_page([Completion]), Mode),
            #{<<"data">> := [#{<<"results">> := [Item]}]} = openai_response:to_map(Response, #{
                exclude_unset => false
            }),
            ?assertEqual(null, maps:get(<<"completion_window">>, Item))
        end,
        [
            admin_usage_audio_speeches,
            admin_usage_audio_transcriptions,
            admin_usage_code_interpreter_sessions,
            admin_usage_completions,
            admin_usage_costs,
            admin_usage_embeddings,
            admin_usage_file_search_calls,
            admin_usage_images,
            admin_usage_moderations,
            admin_usage_vector_stores,
            admin_usage_web_search_calls
        ]
    ),
    lists:foreach(
        fun(Kind) ->
            lists:foreach(
                fun(Families) ->
                    lists:foreach(
                        fun({Method, Mode, Path, Specific, Results}) ->
                            Data = usage_page(Results),
                            Step = #{
                                response => #{
                                    status => 200,
                                    body => iolist_to_binary(json:encode(Data)),
                                    headers => #{
                                        <<"content-type">> => <<"application/json">>,
                                        <<"x-request-id">> => <<"req_reporting_fixture">>
                                    }
                                }
                            },
                            with_routes(
                                #{Path => [Step]}, #{admin_api_key => <<"fake-admin">>}, fun(
                                    Client
                                ) ->
                                    Options =
                                        case Kind of
                                            normal -> #{};
                                            _ -> #{response_mode => {Kind, Mode}}
                                        end,
                                    Params = Specific#{
                                        start_time => 1, api_source => <<"agents_api">>
                                    },
                                    {ok, Container} = apply(
                                        openai_admin_organization_usage, Method, [
                                            Client, Params, Options
                                        ]
                                    ),
                                    Info = observed(),
                                    ?assertEqual(<<"GET">>, maps:get(method, Info)),
                                    ?assertEqual(Path, maps:get(path, Info)),
                                    ?assertEqual(<<>>, maps:get(body, Info)),
                                    ExpectedQuery =
                                        case Method of
                                            completions ->
                                                [
                                                    {<<"api_source">>, <<"agents_api">>},
                                                    {<<"start_time">>, <<"1">>},
                                                    {<<"group_by[]">>, <<"completion_window">>}
                                                ];
                                            costs ->
                                                FamilyQuery =
                                                    case Families of
                                                        Value when is_binary(Value) ->
                                                            [{<<"model_families">>, Value}];
                                                        Values ->
                                                            [
                                                                {<<"model_families[]">>, Value}
                                                             || Value <- Values
                                                            ]
                                                    end,
                                                [
                                                    {<<"api_source">>, <<"agents_api">>},
                                                    {<<"start_time">>, <<"1">>},
                                                    {<<"group_by[]">>, <<"model_family">>}
                                                ] ++ FamilyQuery
                                        end,
                                    ?assertEqual(
                                        lists:sort(ExpectedQuery),
                                        lists:sort(uri_string:dissect_query(maps:get(query, Info)))
                                    ),
                                    Parsed = reporting_result(Kind, Container),
                                    ?assertEqual(
                                        <<"req_reporting_fixture">>,
                                        openai_response:request_id(Parsed)
                                    ),
                                    ?assertEqual(Data, openai_response:to_map(Parsed)),
                                    case Method of
                                        costs ->
                                            #{<<"data">> := [#{<<"results">> := [Named]}]} = openai_response:to_map(
                                                Parsed, #{use_api_names => false}
                                            ),
                                            ?assertEqual(
                                                <<"fixture-family">>,
                                                maps:get(<<"api_model_family">>, Named)
                                            ),
                                            ?assertNot(maps:is_key(<<"model_family">>, Named));
                                        completions ->
                                            ok
                                    end
                                end
                            )
                        end,
                        [
                            {completions, admin_usage_completions,
                                <<"/v1/organization/usage/completions">>,
                                #{group_by => [<<"completion_window">>]}, [
                                    Completion#{<<"completion_window">> => <<"8h">>}
                                ]},
                            {costs, admin_usage_costs, <<"/v1/organization/costs">>,
                                #{model_families => Families, group_by => [<<"model_family">>]}, [
                                    Cost
                                ]}
                        ]
                    )
                end,
                [<<"fixture-family">>, [<<"fixture-family">>, <<"other-family">>]]
            )
        end,
        [normal, raw, body]
    ).

usage_page(Results) ->
    #{
        <<"object">> => <<"page">>,
        <<"has_more">> => false,
        <<"data">> => [
            #{
                <<"object">> => <<"bucket">>,
                <<"start_time">> => 1,
                <<"end_time">> => 2,
                <<"results">> => Results
            }
        ]
    }.

reporting_result(Kind, Container) ->
    try
        case Kind of
            normal ->
                Container;
            raw ->
                {ok, Parsed} = openai_response:parse(Container),
                ?assertEqual({ok, Parsed}, openai_response:parse(Container)),
                Parsed;
            body ->
                {ok, Parsed} = openai_body:parse(Container),
                ?assertEqual({ok, Parsed}, openai_body:parse(Container)),
                Parsed
        end
    after
        case Kind of
            body -> ok = openai_body:release(Container);
            _ -> ok
        end
    end.

-doc "Named safety/notification fields retain null/omission and nested transforms in normal/raw/Body requests.".
named_wire_extensions(_Config) ->
    lists:foreach(
        fun(Kind) ->
            lists:foreach(
                fun(Value) ->
                    SafetyIdentifier =
                        case is_map(Value) of
                            true -> <<"user_fixture">>;
                            false -> Value
                        end,
                    wire_extension(
                        Kind,
                        conversation,
                        <<"/v1/conversations">>,
                        #{safety_identifier => SafetyIdentifier},
                        optional_wire(<<"safety_identifier">>, SafetyIdentifier),
                        fun(Client, Params, Options) ->
                            openai_conversations:create(Client, Params, Options)
                        end
                    ),
                    lists:foreach(
                        fun({Mode, Path, Call}) ->
                            Base = #{
                                currency => <<"USD">>,
                                interval => <<"month">>,
                                threshold_amount => 100
                            },
                            Expected = #{
                                <<"currency">> => <<"USD">>,
                                <<"interval">> => <<"month">>,
                                <<"threshold_amount">> => 100
                            },
                            wire_extension(
                                Kind,
                                Mode,
                                Path,
                                Base#{notification_channel => Value},
                                maps:merge(
                                    Expected, optional_wire(<<"notification_channel">>, Value)
                                ),
                                Call
                            )
                        end,
                        [
                            {admin_spend_limit_update, <<"/v1/organization/spend_limit">>,
                                fun openai_admin_organization_spend_limit:update/3},
                            {admin_projects_spend_limit_update,
                                <<"/v1/organization/projects/proj_fixture/spend_limit">>, fun(
                                    Client, Params, Options
                                ) ->
                                    openai_admin_organization_projects_spend_limit:update(
                                        Client, <<"proj_fixture">>, Params, Options
                                    )
                                end}
                        ]
                    )
                end,
                [
                    null,
                    omit,
                    undefined,
                    #{type => <<"email">>, recipients => [], subject_prefix => omit}
                ]
            )
        end,
        [normal, raw, body]
    ).

optional_wire(_, Value) when Value =:= omit; Value =:= undefined ->
    #{};
optional_wire(Key, Value) when is_map(Value) ->
    #{Key => #{<<"type">> => <<"email">>, <<"recipients">> => []}};
optional_wire(Key, Value) ->
    #{Key => Value}.

-doc "Project-key queries and nullable spend limits use the same finite public request pipeline in every mode.".
project_key_wire_extensions(_Config) ->
    IDs = #{project_id => <<"proj_fixture">>, api_key_id => <<"key_fixture">>},
    lists:foreach(
        fun(Kind) ->
            wire_exchange(
                Kind,
                page,
                <<"GET">>,
                <<"/v1/organization/projects/proj_fixture/api_keys">>,
                <<"status=inactive">>,
                #{status => <<"inactive">>},
                undefined,
                fun(Client, Params, Options) ->
                    openai_admin_organization_projects_api_keys:list(
                        Client, <<"proj_fixture">>, Params, Options
                    )
                end
            ),
            wire_exchange(
                Kind,
                admin_projects_api_keys_retrieve,
                <<"GET">>,
                <<"/v1/organization/projects/proj_fixture/api_keys/key_fixture">>,
                <<"include_disabled=true">>,
                #{include_disabled => true},
                undefined,
                fun(Client, Params, Options) ->
                    openai_admin_organization_projects_api_keys:retrieve(
                        Client, IDs, Params, Options
                    )
                end
            ),
            wire_exchange(
                Kind,
                admin_projects_api_keys_retrieve,
                <<"GET">>,
                <<"/v1/organization/projects/proj_fixture/api_keys/key_fixture">>,
                <<>>,
                #{},
                undefined,
                fun(Client, _, Options) ->
                    openai_admin_organization_projects_api_keys:retrieve(Client, IDs, Options)
                end
            ),
            lists:foreach(
                fun(Limit) ->
                    Expected = optional_limit(Limit),
                    wire_extension(
                        Kind,
                        admin_projects_api_keys_update,
                        <<"/v1/organization/projects/proj_fixture/api_keys/key_fixture">>,
                        #{spend_limit => Limit},
                        Expected,
                        fun(Client, Params, Options) ->
                            openai_admin_organization_projects_api_keys:update(
                                Client, IDs, Params, Options
                            )
                        end
                    ),
                    wire_extension(
                        Kind,
                        admin_projects_service_accounts_create,
                        <<"/v1/organization/projects/proj_fixture/service_accounts">>,
                        #{name => <<"worker_fixture">>, spend_limit => Limit},
                        Expected#{<<"name">> => <<"worker_fixture">>},
                        fun(Client, Params, Options) ->
                            openai_admin_organization_projects_service_accounts:create(
                                Client, <<"proj_fixture">>, Params, Options
                            )
                        end
                    ),
                    wire_extension(
                        Kind,
                        admin_projects_service_accounts_api_keys_create,
                        <<"/v1/organization/projects/proj_fixture/service_accounts/sa_fixture/api_keys">>,
                        #{spend_limit => Limit},
                        Expected,
                        fun(Client, Params, Options) ->
                            openai_admin_organization_projects_service_accounts_api_keys:create(
                                Client,
                                #{
                                    project_id => <<"proj_fixture">>,
                                    service_account_id => <<"sa_fixture">>
                                },
                                Params,
                                Options
                            )
                        end
                    )
                end,
                [
                    null,
                    omit,
                    undefined,
                    #{currency => <<"USD">>, interval => <<"month">>, threshold_amount => 100}
                ]
            )
        end,
        [normal, raw, body]
    ).

optional_limit(Value) when Value =:= omit; Value =:= undefined ->
    #{};
optional_limit(Value) when is_map(Value) ->
    #{
        <<"spend_limit">> => #{
            <<"currency">> => <<"USD">>,
            <<"interval">> => <<"month">>,
            <<"threshold_amount">> => 100
        }
    };
optional_limit(Value) ->
    #{<<"spend_limit">> => Value}.

wire_extension(Kind, Mode, Path, Params, Expected, Call) ->
    wire_exchange(Kind, Mode, <<"POST">>, Path, <<>>, Params, Expected, Call).

wire_exchange(Kind, Mode, Method, Path, Query, Params, Expected, Call) ->
    Object =
        case Mode of
            conversation ->
                <<"conversation">>;
            admin_spend_limit_update ->
                <<"organization.spend_limit">>;
            admin_projects_spend_limit_update ->
                <<"project.spend_limit">>;
            admin_projects_service_accounts_create ->
                <<"organization.project.service_account">>;
            admin_projects_service_accounts_api_keys_create ->
                <<"organization.project.service_account.api_key">>;
            _ ->
                <<"organization.project.api_key">>
        end,
    Item0 = #{
        <<"id">> => <<"object_fixture">>,
        <<"object">> => Object,
        <<"created_at">> => 1,
        <<"metadata">> => #{},
        <<"currency">> => <<"USD">>,
        <<"interval">> => <<"month">>,
        <<"threshold_amount">> => 100,
        <<"name">> => <<"worker_fixture">>,
        <<"owner">> => #{},
        <<"owner_project_access">> => <<"active">>,
        <<"redacted_value">> => <<"fake_redacted">>,
        <<"role">> => <<"member">>,
        <<"value">> => <<"fake_value">>,
        <<"api_key">> => #{
            <<"id">> => <<"key_fixture">>,
            <<"created_at">> => 1,
            <<"object">> => <<"organization.project.service_account.api_key">>,
            <<"value">> => <<"fake_value">>
        },
        <<"enforcement">> => #{<<"status">> => <<"inactive">>}
    },
    Item =
        response_extensions(Mode, Item0, Expected),
    Response =
        case Mode of
            page -> #{<<"object">> => <<"list">>, <<"data">> => [Item], <<"has_more">> => false};
            _ -> Item
        end,
    Step = #{
        response => #{
            status => 200,
            body => iolist_to_binary(json:encode(Response)),
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_named_fields">>
            }
        }
    },
    with_routes(
        #{Path => [Step]},
        #{api_key => <<"fake-user">>, admin_api_key => <<"fake-admin">>},
        fun(Client) ->
            Options =
                case Kind of
                    normal -> #{};
                    _ -> #{response_mode => {Kind, Mode}}
                end,
            {ok, Container} = Call(Client, Params, Options),
            try
                Info = observed(),
                ?assertEqual(Method, maps:get(method, Info)),
                ?assertEqual(Path, maps:get(path, Info)),
                ?assertEqual(Query, maps:get(query, Info)),
                case Expected of
                    undefined -> ?assertEqual(<<>>, maps:get(body, Info));
                    _ -> ?assertEqual(Expected, json:decode(maps:get(body, Info)))
                end,
                Parse =
                    case Kind of
                        normal ->
                            fun() ->
                                {ok, Container}
                            end;
                        raw ->
                            fun() ->
                                openai_response:parse(Container)
                            end;
                        body ->
                            fun() ->
                                openai_body:parse(Container)
                            end
                    end,
                {ok, Parsed} = Parse(),
                ?assertEqual({ok, Parsed}, Parse()),
                case Mode of
                    SpendMode when
                        SpendMode =:= admin_spend_limit_update;
                        SpendMode =:= admin_projects_spend_limit_update
                    ->
                        Notification =
                            case maps:get(<<"notification_channel">>, Expected, null) of
                                Channel when is_map(Channel) ->
                                    Channel#{<<"subject_prefix">> => null};
                                null ->
                                    null
                            end,
                        ?assertEqual(
                            Notification,
                            maps:get(
                                <<"notification_channel">>,
                                openai_response:to_map(Parsed, #{exclude_unset => false})
                            )
                        ),
                        Public = openai_response:to_map(Parsed),
                        case maps:find(<<"notification_channel">>, Expected) of
                            {ok, WireChannel} ->
                                ?assertEqual(
                                    WireChannel, maps:get(<<"notification_channel">>, Public)
                                );
                            error ->
                                ?assertNot(maps:is_key(<<"notification_channel">>, Public))
                        end;
                    _ ->
                        ok
                end,
                check_key_limits(Mode, Parsed, Expected),
                RequestID =
                    case Mode of
                        page -> maps:get(request_id, openai_page:metadata(Parsed));
                        _ -> openai_response:request_id(Parsed)
                    end,
                ?assertEqual(<<"req_named_fields">>, RequestID)
            after
                case Kind of
                    body -> ok = openai_body:release(Container);
                    _ -> ok
                end
            end
        end
    ).

response_extensions(Mode, Item, Expected) when
    Mode =:= admin_spend_limit_update; Mode =:= admin_projects_spend_limit_update
->
    maps:merge(Item, maps:with([<<"notification_channel">>], Expected));
response_extensions(Mode, Item, Expected) when
    Mode =:= page;
    Mode =:= admin_projects_api_keys_retrieve;
    Mode =:= admin_projects_api_keys_update;
    Mode =:= admin_projects_service_accounts_create;
    Mode =:= admin_projects_service_accounts_api_keys_create
->
    Limit = fixture_limit(Expected),
    case Mode of
        admin_projects_service_accounts_create ->
            Key = (maps:get(<<"api_key">>, Item))#{<<"name">> => <<"worker_fixture">>},
            Item#{<<"api_key">> := maps:merge(Key, Limit)};
        _ ->
            maps:merge(Item#{<<"status">> => <<"inactive">>, <<"deleted_at">> => 10}, Limit)
    end;
response_extensions(_, Item, _) ->
    Item.

fixture_limit(undefined) ->
    fixture_limit(#{
        <<"spend_limit">> => #{
            <<"currency">> => <<"USD">>,
            <<"interval">> => <<"month">>,
            <<"threshold_amount">> => 100
        }
    });
fixture_limit(Expected) ->
    case maps:find(<<"spend_limit">>, Expected) of
        {ok, Limit} when is_map(Limit) ->
            #{
                <<"spend_limit">> => Limit#{
                    <<"enforcement">> => #{<<"status">> => <<"inactive">>}
                }
            };
        {ok, null} ->
            #{<<"spend_limit">> => null};
        error ->
            #{}
    end.

check_key_limits(Mode, Parsed, Expected) when
    Mode =:= page;
    Mode =:= admin_projects_api_keys_retrieve;
    Mode =:= admin_projects_api_keys_update;
    Mode =:= admin_projects_service_accounts_create;
    Mode =:= admin_projects_service_accounts_api_keys_create
->
    Document =
        case Mode of
            page ->
                #{<<"data">> := [Entry]} = openai_page:to_map(Parsed, #{exclude_unset => false}),
                Entry;
            admin_projects_service_accounts_create ->
                maps:get(<<"api_key">>, openai_response:to_map(Parsed, #{exclude_unset => false}));
            _ ->
                openai_response:to_map(Parsed, #{exclude_unset => false})
        end,
    ?assertEqual(
        maps:get(<<"spend_limit">>, fixture_limit(Expected), null),
        maps:get(<<"spend_limit">>, Document)
    );
check_key_limits(_, _, _) ->
    ok.

construction(Config) ->
    with_env(fun() ->
        Cases = maps:get(<<"construction">>, reference(Config)),
        lists:foreach(
            fun(Case) ->
                unset("OPENAI_ADMIN_KEY"),
                put_env("OPENAI_ADMIN_KEY", maps:get(<<"env">>, Case, null)),
                API = maps:get(<<"api">>, Case),
                O = #{admin_api_key => maps:get(<<"admin">>, Case), trust_env => false},
                Options =
                    case API of
                        null -> O;
                        _ -> O#{api_key => API}
                    end,
                E = maps:get(<<"expected">>, Case),
                case openai:new(Options) of
                    {error, #{kind := missing_credentials}} ->
                        ?assertEqual(<<"missing_credentials">>, maps:get(<<"error">>, E));
                    {ok, C} ->
                        try
                            {ok, Cfg} = openai_client:config(C),
                            ?assert(maps:get(admin_api_key, Cfg) =:= maps:get(<<"admin">>, E)),
                            put_env(
                                "OPENAI_ADMIN_KEY",
                                maps:get(
                                    <<"later_env">>,
                                    Case,
                                    maps:get(<<"env">>, Case, null)
                                )
                            ),
                            case
                                maps:is_key(<<"copy">>, Case) orelse
                                    maps:get(<<"copy_absent">>, Case, false)
                            of
                                true ->
                                    Override =
                                        case maps:find(<<"copy">>, Case) of
                                            {ok, V} -> #{admin_api_key => V};
                                            error -> #{}
                                        end,
                                    {ok, D} = openai:copy(C, Override),
                                    {ok, DCfg} = openai_client:config(D),
                                    ?assert(
                                        maps:get(admin_api_key, DCfg) =:=
                                            maps:get(<<"copy_admin">>, E)
                                    ),
                                    {ok, Original} = openai_client:config(C),
                                    ?assert(
                                        maps:get(admin_api_key, Original) =:=
                                            maps:get(<<"admin">>, E)
                                    ),
                                    ok = openai:close(D),
                                    ?assert(openai:is_closed(C));
                                false ->
                                    ok
                            end
                        after
                            ok = openai:close(C)
                        end
                end
            end,
            Cases
        )
    end).

security_vectors(Config) ->
    with_env(fun() ->
        lists:foreach(
            fun(Case) ->
                try
                    security_case(Case)
                catch
                    _:_ -> error({admin_security_case, maps:get(<<"name">>, Case)})
                end
            end,
            maps:get(<<"cases">>, reference(Config))
        )
    end).

security_case(Case) ->
    Expected = maps:get(<<"expected">>, Case),
    Requests = maps:get(<<"requests">>, Expected),
    Steps =
        case maps:get(<<"retry">>, Case, false) of
            true -> [step(500), step(200)];
            false -> [step(200) || _ <- Requests]
        end,
    Parent = self(),
    Token = make_ref(),
    API = maps:get(<<"api">>, Case),
    Provider = fun() ->
        %% The worker is per attempt: the observer sends the next count explicitly.
        Parent ! {provider, Token, self()},
        receive
            {callback_number, Number} ->
                case API of
                    <<"provider_raise">> -> error(<<"fake-private-reason">>);
                    <<"provider_empty">> -> <<>>;
                    _ -> <<"callback-", (integer_to_binary(Number))/binary>>
                end
        after 2000 -> error(callback_test_sync)
        end
    end,
    %% Forward provider numbering without blocking the fixture or driver.
    %% Use a caller process only when a callback is actually expected.
    Key =
        case API of
            <<"provider", _/binary>> -> Provider;
            _ -> API
        end,
    Base = #{
        admin_api_key => maps:get(<<"admin">>, Case),
        default_headers => pairs(maps:get(<<"defaults">>, Case, []))
    },
    Options =
        case Key of
            null -> Base;
            _ -> Base#{api_key => Key}
        end,
    with_server(Steps, Options, fun(C) ->
        O0 =
            case maps:find(<<"security">>, Case) of
                error -> #{};
                {ok, S} -> #{security => security(S)}
            end,
        O = O0#{
            response_mode => json,
            headers => pairs(maps:get(<<"headers">>, Case, [])),
            max_retries =>
                case maps:get(<<"retry">>, Case, false) of
                    true -> 1;
                    false -> 0
                end
        },
        {Pid, M} = spawn_monitor(fun() ->
            Parent ! {request_result, Token, openai:get(C, <<"/probe">>, O)}
        end),
        {Result, Calls} = await_result(Token, 0),
        down(M, Pid),
        ?assertEqual(maps:get(<<"callback_calls">>, Expected), Calls),
        case maps:get(<<"error_class">>, Expected) of
            null ->
                ?assertMatch({ok, #{<<"ok">> := true}}, Result);
            <<"TypeError">> ->
                ?assertMatch({error, #{kind := missing_credentials}}, Result);
            <<"RuntimeError">> ->
                ?assertMatch({error, #{kind := credential_provider_failed}}, Result)
        end,
        lists:foreach(
            fun(E) ->
                I = observed(),
                A = maps:get(authorization, I, undefined),
                Wire =
                    case maps:get(<<"authorization">>, E) of
                        null -> undefined;
                        V -> string:trim(V)
                    end,
                %% Cowboy trims HTTP optional whitespace, including empty Bearer trailing SP.
                ?assert(A =:= Wire),
                ?assertEqual(<<"GET">>, maps:get(method, I))
            end,
            Requests
        ),
        no_request()
    end).

await_result(Token, Calls) ->
    receive
        {provider, Token, Worker} ->
            Worker ! {callback_number, Calls + 1},
            await_result(Token, Calls + 1);
        {request_result, Token, Result} ->
            {Result, Calls}
    after 10000 -> error(request_test_timeout)
    end.

resource_isolation(_) ->
    with_env(fun() ->
        Parent = self(),
        Provider = fun() ->
            Parent ! bearer_called,
            <<"regular">>
        end,
        with_server([], #{admin_api_key => <<"admin">>}, fun(C) ->
            Calls = [
                fun() ->
                    openai_responses:create(C, #{})
                end,
                fun() ->
                    openai_responses:retrieve(C, <<"id">>)
                end,
                fun() ->
                    openai_responses:delete(C, <<"id">>)
                end,
                fun() ->
                    openai_responses:cancel(C, <<"id">>)
                end,
                fun() ->
                    openai_responses:compact(C, #{model => <<"m">>})
                end,
                fun() ->
                    openai_responses_input_tokens:count(C, #{})
                end
            ],
            lists:foreach(
                fun(Call) ->
                    ?assertMatch({error, #{kind := missing_credentials}}, Call())
                end,
                Calls
            ),
            no_request()
        end),
        Body = <<"{\"id\":\"resp_fake\",\"output\":[]}">>,
        with_routes(
            #{
                <<"/v1/responses">> => [
                    #{response => #{status => 200, body => Body, headers => #{}}}
                ]
            },
            #{api_key => Provider, admin_api_key => <<"admin">>},
            fun(C) ->
                {ok, _} = openai_responses:create(C, #{}),
                receive
                    bearer_called -> ok
                after 1000 -> error(no_bearer_callback)
                end,
                ?assert(maps:get(authorization, observed()) =:= <<"Bearer regular">>)
            end
        )
    end).

validation(_) ->
    with_env(fun() ->
        {ok, C} = openai:new(#{
            api_key => <<"regular">>, admin_api_key => <<"admin">>, trust_env => false
        }),
        try
            lists:foreach(
                fun(V) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}}, openai:new(#{admin_api_key => V})
                    ),
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:with_options(C, #{admin_api_key => V})
                    )
                end,
                [
                    omit,
                    42,
                    fun() ->
                        <<"not-supported">>
                    end,
                    <<"fake\nprivate">>
                ]
            ),
            Invalid = json:decode(<<"[[],null,42,\"bad\",{\"other\":true},{\"bearer_auth\":1}]">>),
            lists:foreach(
                fun(V) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:get(C, <<"/probe">>, #{response_mode => json, security => V})
                    )
                end,
                Invalid
            )
        after
            ok = openai:close(C)
        end
    end).

undefined_inheritance(_) ->
    with_env(fun() ->
        put_env("OPENAI_ADMIN_KEY", <<"first">>),
        {ok, C} = openai:new(#{admin_api_key => undefined, trust_env => false}),
        try
            put_env("OPENAI_ADMIN_KEY", <<"later">>),
            {ok, D} = openai:with_options(C, #{admin_api_key => undefined}),
            {ok, N} = openai:new(#{admin_api_key => null, trust_env => false}),
            try
                {ok, DCfg} = openai_client:config(D),
                {ok, NCfg} = openai_client:config(N),
                ?assert(maps:get(admin_api_key, DCfg) =:= <<"first">>),
                ?assert(maps:get(admin_api_key, NCfg) =:= <<"later">>),
                put_env("OPENAI_ADMIN_KEY", <<"invalid\nprivate">>),
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai:new(#{api_key => <<"regular">>, trust_env => false})
                ),
                {ok, Inherited} = openai:with_options(C, #{}),
                {ok, ICfg} = openai_client:config(Inherited),
                ?assert(maps:get(admin_api_key, ICfg) =:= <<"first">>),
                {ok, Explicit} = openai:new(#{admin_api_key => <<"explicit">>, trust_env => false}),
                ok = openai:close(Explicit),
                put_env("OPENAI_API_KEY", <<>>),
                {ok, AdminOnly} = openai:new(#{admin_api_key => <<"explicit">>, trust_env => false}),
                try
                    {ok, ACfg} = openai_client:config(AdminOnly),
                    ?assertEqual(<<>>, maps:get(api_key, ACfg))
                after
                    ok = openai:close(AdminOnly)
                end
            after
                ok = openai:close(N)
            end
        after
            ok = openai:close(C)
        end
    end).

diagnostics(_) ->
    with_env(fun() ->
        Before = children(),
        {ok, C} = openai:new(#{
            api_key => <<"fake-regular-private">>,
            admin_api_key => <<"fake-admin-private">>,
            trust_env => false
        }),
        [Pid] = children() -- Before,
        try
            Status = term_to_binary(sys:get_status(Pid)),
            ?assertEqual(nomatch, binary:match(Status, <<"fake-admin-private">>)),
            ?assertEqual(nomatch, binary:match(Status, <<"fake-regular-private">>))
        after
            ok = openai:close(C)
        end
    end).

status_errors(_) ->
    with_env(fun() ->
        Err = <<"{\"error\":{\"message\":\"fake rejection\"}}">>,
        with_routes(
            #{<<"/v1/probe">> => [#{response => #{status => 401, body => Err, headers => #{}}}]},
            #{admin_api_key => <<"admin">>},
            fun(C) ->
                ?assertMatch(
                    {error, #{kind := authentication_error, raw_body := Err}},
                    openai:get(C, <<"/probe">>, #{
                        security => #{admin_api_key_auth => true}, response_mode => json
                    })
                ),
                _ = observed()
            end
        )
    end).

concurrent_isolation(_) ->
    with_env(fun() ->
        with_server(
            [step(200), step(200)], #{api_key => <<"regular">>, admin_api_key => <<"base">>}, fun(
                C
            ) ->
                {ok, D} = openai:with_options(C, #{admin_api_key => <<"derived">>}),
                Parent = self(),
                Workers = [
                    spawn_monitor(fun() ->
                        Parent !
                            {done, self(),
                                openai:get(Client, <<"/probe">>, #{
                                    security => #{admin_api_key_auth => true}, response_mode => json
                                })}
                    end)
                 || Client <- [C, D]
                ],
                lists:foreach(
                    fun({P, M}) ->
                        receive
                            {done, P, R} -> ?assertMatch({ok, _}, R)
                        after 5000 -> error(concurrent_timeout)
                        end,
                        down(M, P)
                    end,
                    Workers
                ),
                Auths = lists:sort([
                    maps:get(authorization, observed()), maps:get(authorization, observed())
                ]),
                ?assert(Auths =:= [<<"Bearer base">>, <<"Bearer derived">>]),
                ok = openai:close(D),
                ?assert(openai:is_closed(C))
            end
        )
    end).

redirect_isolation(_) ->
    with_env(fun() ->
        A = openai_https_fixture:start(#{observer => self(), routes => #{}}),
        try
            Back = <<(maps:get(url, A))/binary, "v1/back">>,
            BackStep = #{
                response => #{
                    status => 302,
                    body => <<>>,
                    headers => #{<<"location">> => Back}
                }
            },
            B = openai_https_fixture:start(#{
                observer => self(), routes => #{<<"/go">> => [BackStep]}
            }),
            try
                Go = <<(maps:get(url, B))/binary, "go">>,
                Routes = #{
                    <<"/v1/start">> => [
                        #{
                            response => #{
                                status => 302,
                                body => <<>>,
                                headers => #{<<"location">> => Go}
                            }
                        }
                    ],
                    <<"/v1/back">> => [step(200)]
                },
                _ = sys:replace_state(maps:get(scenario, A), fun(S) ->
                    S#{routes := Routes}
                end),
                Parent = self(),
                Provider = fun() ->
                    Parent ! unexpected_provider,
                    receive
                        fail -> error(fake_private);
                        {value, V} -> V
                    after 1000 -> error(fake_private)
                    end
                end,
                Before = children(),
                {ok, C} = openai:new(#{
                    api_key => Provider,
                    admin_api_key => <<"admin">>,
                    base_url => <<(maps:get(url, A))/binary, "v1">>,
                    trust_env => false,
                    tls => #{cacerts => maps:get(cacerts, A) ++ maps:get(cacerts, B)},
                    default_headers => [{<<"X-Account">>, <<"fake-account">>}],
                    max_retries => 0,
                    total_timeout_ms => 5000
                }),
                [Pid] = children() -- Before,
                M = monitor(process, Pid),
                try
                    {ok, _} = openai:get(C, <<"/start">>, #{
                        response_mode => json,
                        security => #{admin_api_key_auth => true}
                    }),
                    First = observed(),
                    Foreign = observed(),
                    Returned = observed(),
                    ?assert(maps:get(authorization, First) =:= <<"Bearer admin">>),
                    lists:foreach(
                        fun(I) ->
                            ?assertEqual(undefined, maps:get(authorization, I)),
                            ?assertNot(maps:is_key(<<"x-account">>, maps:get(headers, I)))
                        end,
                        [Foreign, Returned]
                    ),
                    receive
                        unexpected_provider -> error(admin_called_provider)
                    after 0 -> ok
                    end,
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:get(C, Go, #{
                            response_mode => json, security => #{admin_api_key_auth => true}
                        })
                    ),
                    no_request()
                after
                    ok = openai:close(C),
                    down(M, Pid)
                end,
                ok = openai_https_fixture:assert_complete(A),
                ok = openai_https_fixture:assert_complete(B)
            after
                ok = openai_https_fixture:stop(B)
            end
        after
            ok = openai_https_fixture:stop(A)
        end
    end).

reference(Config) ->
    {ok, B} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "reference.json")
    ),
    json:decode(B).

security(M) ->
    Names = #{<<"bearer_auth">> => bearer_auth, <<"admin_api_key_auth">> => admin_api_key_auth},
    maps:from_list([{maps:get(K, Names), V} || {K, V} <- maps:to_list(M)]).

pairs(L) ->
    [
        {K,
            case V of
                <<"__omit__">> -> omit;
                _ -> V
            end}
     || [K, V] <- L
    ].

step(Status) ->
    #{
        response => #{
            status => Status,
            body => <<"{\"ok\":true}">>,
            headers => #{
                <<"retry-after-ms">> => <<"1">>, <<"content-type">> => <<"application/json">>
            }
        }
    }.

observed() ->
    receive
        {fixture_request, _, I} -> I
    after 3000 -> error(no_request)
    end.

no_request() ->
    receive
        {fixture_request, _, _} -> error(unexpected_request)
    after 0 -> ok
    end.

children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].

down(M, P) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 5000 -> error(cleanup_unconfirmed)
    end.

with_server(Steps, Options, Fun) ->
    with_routes(#{<<"/v1/probe">> => Steps}, Options, Fun).

with_routes(Routes, Options, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    Before = children(),
    try
        {ok, C} = openai:new(
            maps:merge(
                #{
                    base_url => <<(maps:get(url, F))/binary, "v1">>,
                    tls => #{cacerts => maps:get(cacerts, F)},
                    trust_env => false,
                    max_retries => 0,
                    total_timeout_ms => 5000
                },
                Options
            )
        ),
        [Pid] = children() -- Before,
        M = monitor(process, Pid),
        try
            Fun(C)
        after
            ok = openai:close(C),
            down(M, Pid)
        end,
        case lists:append(maps:values(Routes)) of
            [] ->
                Metrics = maps:get(metrics, ranch:info(maps:get(listener, F))),
                ?assertEqual(
                    0, lists:sum([N || {{conns_sup, _, accept}, N} <- maps:to_list(Metrics)])
                );
            _ ->
                ok
        end,
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai_https_fixture:stop(F)
    end.

with_env(Fun) ->
    Names = ["OPENAI_API_KEY", "OPENAI_ADMIN_KEY", "OPENAI_CUSTOM_HEADERS"],
    Saved = [{N, os:getenv(N)} || N <- Names],
    try
        lists:foreach(fun unset/1, Names),
        Fun()
    after
        lists:foreach(
            fun({N, V}) ->
                case V of
                    false -> unset(N);
                    _ -> true = os:putenv(N, V)
                end
            end,
            Saved
        )
    end.

unset(Name) ->
    true = os:unsetenv(Name).

put_env(Name, null) ->
    unset(Name);
put_env(Name, V) ->
    true = os:putenv(Name, binary_to_list(V)).
