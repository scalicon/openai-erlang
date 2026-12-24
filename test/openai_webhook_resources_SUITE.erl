%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_webhook_resources_SUITE).

-moduledoc "Local webhook resource/model contracts and signature-before-parsing checks using fake secrets.".

-include_lib("stdlib/include/assert.hrl").

-export([model_graph/1, unwrap/1, validation/1, pagination/1, body_limits/1, neighbor/1]).
-export([health_events/1]).
-export([health_event_subscription/1]).
-export([
    all/0, suite/0, init_per_testcase/2, end_per_testcase/2, methods/1, errors/1, invalid_ids/1
]).

all() ->
    [
        methods,
        errors,
        invalid_ids,
        model_graph,
        unwrap,
        validation,
        pagination,
        body_limits,
        neighbor,
        health_events,
        health_event_subscription
    ].

suite() ->
    [{timetrap, {seconds, 120}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    application:stop(openai).

rows(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "methods.json")
    ),
    json:decode(Bytes).

-doc "New health event literals pass create/update/test through the public HTTP API in all modes; fixtures do not establish authentic delivery.".
health_event_subscription(Config) ->
    Selected = [
        Row
     || Row <- rows(Config),
        lists:member(
            maps:get(<<"name">>, Row),
            [<<"webhooks.create">>, <<"webhooks.update">>, <<"webhooks.test">>]
        )
    ],
    ?assertEqual(3, length(Selected)),
    lists:foreach(
        fun(Original) ->
            lists:foreach(
                fun(Type) ->
                    Values =
                        case maps:get(<<"method">>, Original) of
                            <<"test">> -> #{<<"event_type">> => Type};
                            _ -> #{<<"event_types">> => [Type]}
                        end,
                    Params = maps:merge(maps:get(<<"kwargs">>, Original), Values),
                    Expected = maps:merge(maps:get(<<"expected">>, Original), Values),
                    Row = Original#{
                        <<"kwargs">> := Params,
                        <<"expected">> := Expected,
                        <<"body">> := iolist_to_binary(json:encode(Expected))
                    },
                    lists:foreach(
                        fun(Kind) ->
                            with(Row, 200, fun(Client) ->
                                {ok, Container} = call(Client, Row, options(Row, Kind)),
                                Info = observed(),
                                ?assertEqual(<<"POST">>, maps:get(method, Info)),
                                ?assertEqual(
                                    maps:get(<<"path">>, maps:get(<<"request">>, Row)),
                                    maps:get(path, Info)
                                ),
                                ?assertEqual(
                                    maps:without(maps:get(<<"path_ids">>, Row), Params),
                                    json:decode(maps:get(body, Info))
                                ),
                                try
                                    Value = parse(Row, Kind, Container),
                                    check(Row, Value),
                                    ?assertEqual(
                                        <<"req_webhook_fixture">>, openai_response:request_id(Value)
                                    )
                                after
                                    case Kind of
                                        body -> ok = openai_body:release(Container);
                                        _ -> ok
                                    end
                                end
                            end)
                        end,
                        [normal, raw, body]
                    )
                end,
                [<<"health.alert.triggered">>, <<"health.alert.resolved">>]
            )
        end,
        Selected
    ).

methods(Config) ->
    lists:foreach(
        fun(Row) ->
            lists:foreach(
                fun(Kind) ->
                    io:format("webhook_fixture ~s ~p~n", [maps:get(<<"name">>, Row), Kind]),
                    with(Row, 200, fun(Client) ->
                        {ok, Container} = call(Client, Row, options(Row, Kind)),
                        Info = observed(),
                        ExpectedRequest = maps:get(<<"request">>, Row),
                        ?assertEqual(
                            maps:get(<<"method">>, ExpectedRequest), maps:get(method, Info)
                        ),
                        ?assertEqual(
                            <<"Bearer fake-webhook_fixture">>, maps:get(authorization, Info)
                        ),
                        [ExpectedPath | QueryParts] = binary:split(
                            maps:get(<<"path">>, ExpectedRequest), <<"?">>
                        ),
                        ?assertEqual(ExpectedPath, maps:get(path, Info)),
                        ExpectedQuery =
                            case QueryParts of
                                [] -> <<>>;
                                [QueryBytes] -> QueryBytes
                            end,
                        ?assertEqual(
                            query_values(ExpectedQuery), query_values(maps:get(query, Info))
                        ),
                        case maps:get(<<"body">>, ExpectedRequest) of
                            <<>> ->
                                ?assertEqual(<<>>, maps:get(body, Info));
                            ExpectedBody ->
                                ?assertEqual(
                                    json:decode(ExpectedBody), json:decode(maps:get(body, Info))
                                )
                        end,
                        ExpectedHeaders = maps:get(<<"headers">>, ExpectedRequest),
                        ?assertEqual(
                            maps:get(<<"accept">>, ExpectedHeaders),
                            maps:get(<<"accept">>, maps:get(headers, Info))
                        ),
                        case maps:find(<<"openai-beta">>, ExpectedHeaders) of
                            {ok, Beta} ->
                                ?assertEqual(
                                    Beta, maps:get(<<"openai-beta">>, maps:get(headers, Info))
                                );
                            error ->
                                ok
                        end,
                        try
                            Value = parse(Row, Kind, Container),
                            case maps:get(<<"streaming">>, Row) of
                                true ->
                                    {ok, Event} = openai_stream:next(Value),
                                    ?assertEqual(
                                        maps:get(<<"expected">>, Row), openai_response:to_map(Event)
                                    ),
                                    eos = openai_stream:next(Value),
                                    ok = openai_stream:close(Value);
                                false ->
                                    check(Row, Value)
                            end,
                            ok = openai:close(Client),
                            case maps:get(<<"streaming">>, Row) of
                                false -> check(Row, Value);
                                true -> ok
                            end
                        after
                            case Kind of
                                body ->
                                    BodyPid = maps:get(pid, inspect_body(Container)),
                                    BodyMonitor = monitor(process, BodyPid),
                                    ok = openai_body:release(Container),
                                    receive
                                        {'DOWN', BodyMonitor, process, BodyPid, _} -> ok
                                    after 2000 -> error(body_not_down)
                                    end;
                                _ ->
                                    ok
                            end
                        end
                    end)
                end,
                [normal, raw, header_raw, body]
            )
        end,
        rows(Config)
    ).

errors(Config) ->
    lists:foreach(
        fun(Row) ->
            lists:foreach(
                fun(Kind) ->
                    with(Row, 403, fun(Client) ->
                        io:format("webhook_fixture error ~s ~s ~p~n", [
                            maps:get(<<"name">>, Row), maps:get(<<"probe_case">>, Row), Kind
                        ]),
                        {error, #{status := 403, request_id := <<"req_webhook_fixture">>}} = call(
                            Client, Row, options(Row, Kind)
                        ),
                        _ = observed(),
                        ok
                    end)
                end,
                [normal, raw, body]
            )
        end,
        rows(Config)
    ).

invalid_ids(Config) ->
    lists:foreach(
        fun(Row) ->
            case maps:get(<<"path_ids">>, Row) of
                [] ->
                    ok;
                [First | _] ->
                    Parent = self(),
                    {ok, Client} = openai:new(#{
                        base_url => <<"https://127.0.0.1:1/v1">>,
                        trust_env => false,
                        api_key => fun() ->
                            Parent ! forbidden_credentials,
                            <<"fake">>
                        end
                    }),
                    try
                        Kwargs = maps:get(<<"kwargs">>, Row),
                        {error, #{kind := invalid_argument}} = call(
                            Client, Row#{<<"kwargs">> := Kwargs#{First => <<>>}}, #{}
                        ),
                        receive
                            forbidden_credentials -> error(late_validation)
                        after 0 -> ok
                        end
                    after
                        ok = openai:close(Client)
                    end
            end
        end,
        rows(Config)
    ).

with(Row, Status, Fun) ->
    Request = maps:get(<<"request">>, Row),
    [Path | _] = binary:split(maps:get(<<"path">>, Request), <<"?">>),
    IsStream = maps:get(<<"streaming">>, Row),
    Bytes =
        case {Status, maps:get(<<"mode">>, Row), IsStream} of
            {403, _, _} -> <<"{\"error\":{\"message\":\"denied\",\"code\":\"denied\"}}">>;
            {_, <<"media_bytes">>, _} -> <<"agent-artifact", 0, 255>>;
            {_, _, true} -> <<"data: ", (maps:get(<<"body">>, Row))/binary, "\n\n">>;
            _ -> maps:get(<<"body">>, Row)
        end,
    ContentType =
        case IsStream andalso Status =:= 200 of
            true -> <<"text/event-stream">>;
            false -> <<"application/json">>
        end,
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            Path => [
                #{
                    response => #{
                        status => Status,
                        headers => #{
                            <<"content-type">> => ContentType,
                            <<"x-request-id">> => <<"req_webhook_fixture">>
                        },
                        body => Bytes
                    }
                }
            ]
        }
    }),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-webhook_fixture">>,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        trust_env => false,
        max_retries => 0
    }),
    Coordinator = maps:get(coordinator, inspect_client(Client)),
    Monitor = monitor(process, Coordinator),
    try
        _ = Fun(Client),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        receive
            {'DOWN', Monitor, process, Coordinator, _} -> ok
        after 2000 -> error(client_not_down)
        end,
        ok = openai_https_fixture:stop(Fixture)
    end.

call(Client, Row, Options) ->
    Kwargs = maps:get(<<"kwargs">>, Row),
    IDKeys = maps:get(<<"path_ids">>, Row),
    IDs =
        case IDKeys of
            [] -> [];
            [Key] -> [maps:get(Key, Kwargs)];
            _ -> [maps:from_list([{binary_to_atom(Key), maps:get(Key, Kwargs)} || Key <- IDKeys])]
        end,
    Params =
        case maps:get(<<"keys">>, Row) of
            [] -> [];
            Keys -> [maps:with(Keys, Kwargs)]
        end,
    apply(
        binary_to_atom(maps:get(<<"module">>, Row)),
        binary_to_atom(maps:get(<<"method">>, Row)),
        [Client] ++ IDs ++ Params ++ [Options]
    ).

options(_, normal) ->
    #{};
options(_, header_raw) ->
    #{extra_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]};
options(#{<<"page">> := Page}, Kind) when Page =/= null ->
    #{response_mode => {Kind, page}};
options(#{<<"mode">> := <<"media_bytes">>}, Kind) ->
    #{response_mode => {Kind, binary}};
options(#{<<"mode">> := Mode}, Kind) ->
    #{response_mode => {Kind, binary_to_atom(Mode)}}.

parse(_, normal, Value) ->
    Value;
parse(Row, header_raw, Raw) ->
    parse(Row, raw, Raw);
parse(Row, raw, Raw) ->
    ?assertEqual(<<"req_webhook_fixture">>, openai_response:request_id(Raw)),
    case maps:get(<<"streaming">>, Row) of
        false -> ?assertEqual(body_bytes(Row), openai_response:body(Raw));
        true -> ok
    end,
    {ok, Value} = openai_response:parse(Raw),
    ?assertEqual({ok, Value}, openai_response:parse(Raw)),
    Value;
parse(Row, body, Body) ->
    ?assertEqual(<<"req_webhook_fixture">>, maps:get(request_id, openai_body:metadata(Body))),
    {ok, Value} = openai_body:parse(Body),
    ?assertEqual({ok, Value}, openai_body:parse(Body)),
    case maps:get(<<"streaming">>, Row) of
        false -> ?assertEqual({ok, body_bytes(Row)}, openai_body:content(Body));
        true -> ok
    end,
    Value.

body_bytes(#{<<"mode">> := <<"media_bytes">>}) ->
    <<"agent-artifact", 0, 255>>;
body_bytes(Row) ->
    maps:get(<<"body">>, Row).

check(#{<<"page">> := Page, <<"expected">> := Expected}, Value) when Page =/= null ->
    [Item] = openai_page:items(Value),
    ?assertEqual(Expected, openai_response:to_map(Item)),
    ?assertEqual(false, openai_page:has_next_page(Value));
check(#{<<"mode">> := <<"none">>}, Value) ->
    ?assertEqual(null, Value);
check(#{<<"mode">> := <<"media_bytes">>}, Value) ->
    ?assertEqual(<<"agent-artifact", 0, 255>>, Value);
check(#{<<"expected">> := Expected}, Value) ->
    ?assertEqual(Expected, openai_response:to_map(Value)),
    ?assertEqual(Expected, openai_response:to_map(Value, #{mode => json})),
    ?assertEqual(Expected, json:decode(openai_response:to_json(Value))).

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 5000 -> error(no_request)
    end.

query_values(Query) ->
    lists:foldl(
        fun({Key, Value}, Acc) ->
            Acc#{Key => maps:get(Key, Acc, []) ++ [Value]}
        end,
        #{},
        uri_string:dissect_query(Query)
    ).

model_graph(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "model-comparisons.json")
    ),
    lists:foreach(
        fun(
            #{
                <<"mode">> := Mode,
                <<"case">> := Case,
                <<"data">> := Data,
                <<"expected">> := Expected
            }
        ) ->
            io:format("graph ~s ~s~n", [Mode, Case]),
            {ok, Response} = openai_response:from_http(
                #{
                    status => 200,
                    headers => [{<<"content-type">>, <<"application/json">>}],
                    body => iolist_to_binary(json:encode(Data))
                },
                binary_to_atom(Mode)
            ),
            lists:foreach(
                fun(#{<<"options">> := Values, <<"native">> := Native, <<"json">> := JSON}) ->
                    Options = maps:from_list([
                        {binary_to_atom(Key), Value}
                     || {Key, Value} <- maps:to_list(Values)
                    ]),
                    ?assertEqual(Native, openai_response:to_map(Response, Options)),
                    ?assertEqual(JSON, openai_response:to_map(Response, Options#{mode => json})),
                    ?assertEqual(JSON, json:decode(openai_response:to_json(Response, Options)))
                end,
                Expected
            )
        end,
        json:decode(Bytes)
    ).

-doc "Triggered/resolved health events parse original signed bytes, preserve metadata and do not retrieve the alert automatically.".
health_events(_) ->
    {ok, Client} = openai:new(#{
        api_key => <<"fake-webhook_fixture">>,
        webhook_secret => <<"fake-webhook-secret">>,
        trust_env => false
    }),
    try
        lists:foreach(
            fun(Type) ->
                Data = #{
                    <<"id">> => <<"event_fixture">>,
                    <<"created_at">> => 1,
                    <<"object">> => <<"event">>,
                    <<"type">> => Type,
                    <<"data">> => #{<<"id">> => <<"alert_fixture">>}
                },
                Payload = iolist_to_binary(json:encode(Data)),
                Headers = signed(Payload),
                {ok, Parsed} = openai_webhooks:unwrap(Client, Payload, Headers),
                ?assertEqual(Data, openai_response:to_map(Parsed)),
                ?assertEqual(Data, openai_response:to_map(Parsed, #{exclude_unset => false})),
                ?assertEqual(Payload, openai_response:body(Parsed)),
                ?assertEqual({ok, Parsed}, openai_webhooks:unwrap(Client, Payload, Headers)),
                ?assertEqual(
                    #{status => undefined, headers => [], request_id => undefined},
                    openai_response:metadata(Parsed)
                ),
                ?assertMatch(
                    {error, #{kind := invalid_webhook_signature}},
                    openai_webhooks:unwrap(Client, <<Payload/binary, " ">>, Headers)
                )
            end,
            [<<"health.alert.triggered">>, <<"health.alert.resolved">>]
        )
    after
        ok = openai:close(Client)
    end.

unwrap(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "unwrap-reference.json")
    ),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-webhook_fixture">>, webhook_secret => <<"fake-webhook-secret">>
    }),
    try
        lists:foreach(
            fun(#{<<"data">> := Data, <<"expected">> := Expected}) ->
                Payload = iolist_to_binary(json:encode(Data)),
                Headers = signed(Payload),
                {ok, Response} = openai_webhooks:unwrap(Client, Payload, Headers),
                ?assertEqual(Expected, openai_response:to_map(Response)),
                ?assertEqual(Expected, openai_response:to_map(Response, #{mode => native})),
                ?assertEqual(Expected, openai_response:to_map(Response, #{mode => json})),
                ?assertEqual(Expected, json:decode(openai_response:to_json(Response))),
                ?assertEqual(Payload, openai_response:body(Response)),
                ?assertEqual({ok, Response}, openai_webhooks:unwrap(Client, Payload, Headers)),
                ?assertEqual(
                    #{status => undefined, headers => [], request_id => undefined},
                    openai_response:metadata(Response)
                )
            end,
            json:decode(Bytes)
        ),
        Payload = <<"{\"type\":\"response.completed\",\"data\":{\"id\":\"resp_owned\"}}">>,
        Headers = signed(Payload),
        {ok, Saved} = openai_webhooks:unwrap(Client, Payload, Headers),
        ok = openai:close(Client),
        ?assertEqual({ok, Saved}, openai_webhooks:unwrap(Client, Payload, Headers)),
        ?assert(is_map(openai_response:to_map(Saved))),
        {error, #{kind := invalid_response}} = openai_webhooks:unwrap(
            Client, <<"{broken">>, signed(<<"{broken">>)
        ),
        {error, #{kind := invalid_webhook_signature}} = openai_webhooks:unwrap(
            Client, <<"{broken">>, Headers
        ),
        lists:foreach(
            fun(Options) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai_webhooks:unwrap(Client, Payload, Headers, Options)
                )
            end,
            [#{tolerance => 300}, #{secret => 1}, #{unknown => false}, [], null]
        ),
        lists:foreach(
            fun(Secret) ->
                ?assertMatch(
                    {ok, _}, openai_webhooks:unwrap(Client, Payload, Headers, #{secret => Secret})
                )
            end,
            [undefined, null, <<"fake-webhook-secret">>]
        )
    after
        ok = openai:close(Client)
    end.

signed(Payload) ->
    Timestamp = integer_to_binary(erlang:system_time(second)),
    Signature = base64:encode(
        crypto:mac(hmac, sha256, <<"fake-webhook-secret">>, [
            <<"fixture.">>, Timestamp, <<".">>, Payload
        ])
    ),
    [
        {<<"webhook-id">>, <<"fixture">>},
        {<<"webhook-timestamp">>, Timestamp},
        {<<"webhook-signature">>, <<"v1,", Signature/binary>>}
    ].

validation(Config) ->
    Parent = self(),
    {ok, Client} = openai:new(#{
        base_url => <<"https://127.0.0.1:1/v1">>,
        trust_env => false,
        api_key => fun() ->
            Parent ! forbidden_credentials,
            <<"fake-webhook_fixture">>
        end
    }),
    try
        lists:foreach(
            fun(Row) ->
                lists:foreach(
                    fun(Kind) ->
                        Options = options(Row, Kind),
                        {error, #{kind := invalid_argument}} = call(
                            Client,
                            Row#{
                                <<"kwargs">> := (maps:get(<<"kwargs">>, Row))#{
                                    <<"unknown_field">> => true
                                },
                                <<"keys">> := maps:get(<<"keys">>, Row) ++ [<<"unknown_field">>]
                            },
                            Options
                        ),
                        lists:foreach(
                            fun(Key) ->
                                Kwargs = maps:remove(Key, maps:get(<<"kwargs">>, Row)),
                                {error, #{kind := invalid_argument}} = call(
                                    Client, Row#{<<"kwargs">> := Kwargs}, Options
                                )
                            end,
                            maps:get(<<"required_fields">>, Row)
                        )
                    end,
                    [normal, raw, body]
                )
            end,
            [Row || Row <- rows(Config), maps:get(<<"keys">>, Row) =/= []]
        ),
        receive
            forbidden_credentials -> error(late_validation)
        after 0 -> ok
        end
    after
        ok = openai:close(Client)
    end.

pagination(Config) ->
    [Row | _] = [R || R <- rows(Config), maps:get(<<"name">>, R) =:= <<"webhooks.list">>],
    lists:foreach(
        fun(Kind) ->
            FirstData = #{<<"id">> => <<"whe_first">>, <<"name">> => <<"first">>},
            SecondData = #{<<"id">> => <<"whe_second">>, <<"name">> => <<"second">>},
            MakeStep = fun(Data, More) ->
                #{
                    response => #{
                        status => 200,
                        headers => #{
                            <<"content-type">> => <<"application/json">>,
                            <<"x-request-id">> => <<"req_webhook_fixture">>
                        },
                        body => iolist_to_binary(
                            json:encode(#{
                                <<"data">> => [Data],
                                <<"has_more">> => More,
                                <<"object">> => <<"list">>
                            })
                        )
                    }
                }
            end,
            Fixture = openai_https_fixture:start(#{
                observer => self(),
                routes => #{
                    <<"/v1/webhook_endpoints">> => [
                        MakeStep(FirstData, true), MakeStep(SecondData, false)
                    ]
                }
            }),
            {ok, Client} = openai:new(#{
                api_key => <<"fake-webhook_fixture">>,
                base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                tls => #{cacerts => maps:get(cacerts, Fixture)},
                trust_env => false,
                max_retries => 0
            }),
            try
                {ok, Container} = openai_webhooks:list(Client, #{limit => 1}, options(Row, Kind)),
                _ = observed(),
                Page = parse(
                    Row#{
                        <<"body">> := iolist_to_binary(
                            json:encode(#{
                                <<"data">> => [FirstData],
                                <<"has_more">> => true,
                                <<"object">> => <<"list">>
                            })
                        )
                    },
                    Kind,
                    Container
                ),
                [First] = openai_page:items(Page),
                ?assertEqual(<<"whe_first">>, maps:get(<<"id">>, openai_response:to_map(First))),
                ?assert(openai_page:has_next_page(Page)),
                {ok, Next} = openai_page:get_next_page(Page),
                Request = observed(),
                ?assertEqual(
                    [{<<"after">>, <<"whe_first">>}, {<<"limit">>, <<"1">>}],
                    lists:sort(uri_string:dissect_query(maps:get(query, Request)))
                ),
                [Second] = openai_page:items(Next),
                ?assertEqual(<<"whe_second">>, maps:get(<<"id">>, openai_response:to_map(Second))),
                ?assertEqual(false, openai_page:has_next_page(Next)),
                ok = openai_https_fixture:assert_complete(Fixture),
                case Kind of
                    body -> ok = openai_body:release(Container);
                    _ -> ok
                end
            after
                ok = openai:close(Client),
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [normal, raw, body]
    ).

body_limits(Config) ->
    lists:foreach(
        fun(Row) ->
            with(Row, 200, fun(Client) ->
                {ok, Body} = call(Client, Row, (options(Row, body))#{
                    body_limits => #{decoded_bytes => 0}
                }),
                _ = observed(),
                try
                    ?assertMatch({error, #{kind := body_too_large}}, openai_body:parse(Body))
                after
                    ok = openai_body:release(Body)
                end
            end)
        end,
        rows(Config)
    ).

neighbor(Config) ->
    lists:foreach(
        fun(Row) ->
            lists:foreach(
                fun(Kind) ->
                    Request = maps:get(<<"request">>, Row),
                    [Path | _] = binary:split(maps:get(<<"path">>, Request), <<"?">>),
                    Step = #{
                        response => #{
                            status => 200,
                            headers => #{
                                <<"content-type">> => <<"application/json">>,
                                <<"x-request-id">> => <<"req_webhook_fixture">>
                            },
                            body => maps:get(<<"body">>, Row)
                        }
                    },
                    NeighborStep = #{
                        response => #{
                            status => 200,
                            headers => #{<<"content-type">> => <<"application/json">>},
                            body =>
                                <<"{\"object\":\"list\",\"data\":[{\"id\":\"known-neighbor\",\"object\":\"model\"}]}">>
                        }
                    },
                    Fixture = openai_https_fixture:start(#{
                        observer => self(),
                        routes => #{Path => [Step], <<"/v1/models">> => [NeighborStep]}
                    }),
                    {ok, Client} = openai:new(#{
                        api_key => <<"fake-webhook_fixture">>,
                        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                        tls => #{cacerts => maps:get(cacerts, Fixture)},
                        trust_env => false,
                        max_retries => 0
                    }),
                    try
                        {ok, Container} = call(Client, Row, options(Row, Kind)),
                        _ = observed(),
                        Value = parse(Row, Kind, Container),
                        check(Row, Value),
                        {ok, Models} = openai_models:list(Client),
                        _ = observed(),
                        [Model] = openai_page:items(Models),
                        ?assertEqual(
                            <<"known-neighbor">>, maps:get(<<"id">>, openai_response:to_map(Model))
                        ),
                        case Kind of
                            body -> ok = openai_body:release(Container);
                            _ -> ok
                        end,
                        ok = openai_https_fixture:assert_complete(Fixture)
                    after
                        ok = openai:close(Client),
                        ok = openai_https_fixture:stop(Fixture)
                    end
                end,
                [normal, raw, body]
            )
        end,
        rows(Config)
    ).

%% Test-only process monitoring, retaining the public opaque Body type at callers.
-spec inspect_body(openai_body:body()) -> map().
inspect_body(Body) ->
    binary_to_term(term_to_binary(Body), [safe]).

%% Test-only Client monitor, avoiding an opaque-layout assertion at SDK callers.
-spec inspect_client(openai:client()) -> map().
inspect_client(Client) ->
    binary_to_term(term_to_binary(Client), [safe]).
