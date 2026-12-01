%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_resources_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([methods/1, all_parameters/1, errors/1, early_validation/1, required_groups/1]).
-export([next_cursor/1, post_pages/1, limits_and_retry/1, security_and_neighbor/1]).
-export([fallback_and_presence/1]).
-export([path_escaping/1]).
-export([capture_replay/1]).

-type row() :: #{binary() => openai_request:json_value()}.
-type context() :: #{client := openai:client()}.

all() ->
    [
        methods,
        all_parameters,
        errors,
        early_validation,
        required_groups,
        next_cursor,
        post_pages,
        limits_and_retry,
        security_and_neighbor,
        fallback_and_presence,
        path_escaping,
        capture_replay
    ].

suite() ->
    [{timetrap, {seconds, 900}}].

%% Sanitized structural replay; original private captures retain exact bytes.
capture_replay(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "captures.json")
    ),
    lists:foreach(
        fun(Capture) ->
            Row = (maps:get(<<"row">>, Capture))#{<<"body">> => maps:get(<<"body">>, Capture)},
            Status = maps:get(<<"status">>, Capture),
            Step = #{
                response => #{
                    status => Status,
                    body => maps:get(<<"body">>, Capture),
                    headers => #{
                        <<"content-type">> => maps:get(<<"content_type">>, Capture),
                        <<"x-request-id">> => <<"req_admin">>
                    }
                }
            },
            lists:foreach(
                fun(Kind) ->
                    with(Row, [Step], fun(#{client := Client}) ->
                        Result = call(Client, Row, options(Kind, Row)),
                        _ = observed(),
                        case Status >= 200 andalso Status < 300 of
                            true ->
                                {ok, Container} = Result,
                                try
                                    Value = parse(Kind, Container, Row),
                                    Actual =
                                        case maps:get(<<"return_kind">>, Row) of
                                            <<"page">> -> openai_page:to_map(Value);
                                            _ -> openai_response:to_map(Value)
                                        end,
                                    ?assertEqual(maps:get(<<"expected">>, Capture), Actual),
                                    no_request()
                                after
                                    case Kind of
                                        body -> ok = openai_body:release(Container);
                                        _ -> ok
                                    end
                                end;
                            false ->
                                {error, Error} = Result,
                                ?assertEqual(Status, maps:get(status, Error)),
                                ?assertEqual(
                                    maps:get(<<"body">>, Capture), maps:get(raw_body, Error)
                                ),
                                ?assertEqual(<<"req_admin">>, maps:get(request_id, Error)),
                                ok
                        end
                    end)
                end,
                [normal, raw, body]
            )
        end,
        json:decode(Bytes)
    ).

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    application:stop(openai).

-spec rows(list()) -> [row()].
rows(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "methods.json")
    ),
    json:decode(Bytes).

-spec response(row()) -> map().
response(#{<<"body">> := Bytes}) ->
    #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/json">>, <<"x-request-id">> => <<"req_admin">>
            },
            body => Bytes
        }
    }.

-spec with(row(), [map()], fun((context()) -> ok)) -> ok.
with(#{<<"request">> := #{<<"path">> := Path}}, Steps, Fun) ->
    Fixture = openai_https_fixture:start(#{
        observer => self(), routes => #{<<"/v1", Path/binary>> => Steps}
    }),
    Parent = self(),
    {ok, Client} = openai:new(#{
        api_key => fun() ->
            Parent ! ordinary_credential_called,
            <<"unused">>
        end,
        admin_api_key => <<"fake-admin">>,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        trust_env => false,
        max_retries => 0
    }),
    try
        ok = Fun(#{client => Client}),
        ok = openai_https_fixture:assert_complete(Fixture),
        receive
            ordinary_credential_called -> error(admin_called_bearer_callback)
        after 0 -> ok
        end
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-spec call(openai:client(), row(), openai_request:resource_options()) ->
    openai:result() | openai_page:result().
call(
    Client,
    #{
        <<"module">> := Module,
        <<"request">> := Request,
        <<"ids_keys">> := IDKeys,
        <<"keys">> := Keys
    },
    Options
) ->
    Kw = maps:get(<<"kwargs">>, Request),
    IDs =
        case IDKeys of
            [] -> [];
            [ID] -> [maps:get(ID, Kw)];
            _ -> [maps:from_list([{binary_to_atom(ID), maps:get(ID, Kw)} || ID <- IDKeys])]
        end,
    Args =
        [Client] ++ IDs ++
            case Keys of
                [] -> [];
                _ -> [maps:with(Keys, Kw)]
            end ++ [Options],
    apply(binary_to_atom(Module), binary_to_atom(maps:get(<<"method">>, Request)), Args).

-spec options(normal | raw | body, row()) -> openai_request:resource_options().
options(normal, _) ->
    #{};
options(Kind, #{<<"return_kind">> := <<"page">>}) ->
    #{response_mode => {Kind, page}};
options(Kind, #{<<"mode">> := Mode}) ->
    #{response_mode => {Kind, binary_to_atom(Mode)}}.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 5000 -> error(no_admin_request)
    end.

no_request() ->
    receive
        {fixture_request, _, _} -> error(unexpected_admin_request)
    after 0 -> ok
    end.

parse(normal, Value, _) ->
    Value;
parse(raw, Raw, #{<<"body">> := Bytes}) ->
    ?assertEqual(Bytes, openai_response:body(Raw)),
    ?assertEqual(<<"req_admin">>, openai_response:request_id(Raw)),
    {ok, Value} = openai_response:parse(Raw),
    ?assertEqual({ok, Value}, openai_response:parse(Raw)),
    Value;
parse(body, Body, #{<<"body">> := Bytes}) ->
    ?assertEqual({ok, Bytes}, openai_body:read(Body)),
    ?assertEqual(<<"req_admin">>, maps:get(request_id, openai_body:metadata(Body))),
    {ok, Value} = openai_body:parse(Body),
    ?assertEqual({ok, Value}, openai_body:parse(Body)),
    ok = openai_body:close(Body),
    Value.

check(Value, #{<<"return_kind">> := <<"page">>} = Row) ->
    [Item] = openai_page:items(Value),
    check_model(Item, maps:get(<<"model_expected">>, Row)),
    ?assertEqual(false, openai_page:has_next_page(Value)),
    ?assert(is_binary(openai_page:to_json(Value))),
    ?assertEqual(<<"req_admin">>, maps:get(request_id, openai_page:metadata(Value))),
    ok;
check(Value, Row) ->
    check_model(Value, maps:get(<<"model_expected">>, Row)).

check_model(Value, Expected) ->
    lists:foreach(
        fun(#{<<"options">> := O, <<"native">> := Native, <<"json">> := JSON}) ->
            Options = maps:from_list([{binary_to_atom(K), V} || {K, V} <- maps:to_list(O)]),
            ?assertEqual(Native, openai_response:to_map(Value, Options)),
            ?assertEqual(JSON, openai_response:to_map(Value, Options#{mode => json})),
            ?assertEqual(JSON, json:decode(openai_response:to_json(Value, Options)))
        end,
        Expected
    ).

methods(Config) ->
    lists:foreach(
        fun(Row) ->
            lists:foreach(
                fun(Kind) ->
                    io:format("admin method ~s ~p~n", [maps:get(<<"name">>, Row), Kind]),
                    with(Row, [response(Row)], fun(#{client := Client}) ->
                        {ok, Container} = call(Client, Row, options(Kind, Row)),
                        Info = observed(),
                        ?assertEqual(<<"Bearer fake-admin">>, maps:get(authorization, Info)),
                        ?assertEqual(
                            maps:get(<<"verb">>, maps:get(<<"request">>, Row)),
                            maps:get(method, Info)
                        ),
                        try
                            Value = parse(Kind, Container, Row),
                            check(Value, Row),
                            ok = openai:close(Client),
                            check(Value, Row),
                            case Kind of
                                normal -> ok;
                                raw -> ?assertEqual({ok, Value}, openai_response:parse(Container));
                                body -> ?assertEqual({ok, Value}, openai_body:parse(Container))
                            end,
                            no_request()
                        after
                            case Kind of
                                body -> ok = openai_body:release(Container);
                                _ -> ok
                            end
                        end,
                        ok
                    end)
                end,
                [normal, raw, body]
            )
        end,
        rows(Config)
    ).

all_parameters(Config) ->
    lists:foreach(
        fun(Row) ->
            Request = maps:get(<<"request">>, Row),
            Changed = Row#{
                <<"request">> => Request#{<<"kwargs">> => maps:get(<<"all_kwargs">>, Row)}
            },
            lists:foreach(
                fun(Kind) ->
                    with(Changed, [response(Row)], fun(#{client := Client}) ->
                        {ok, Container} = call(Client, Changed, (options(Kind, Row))#{
                            extra_headers => [{<<"x-admin-extra">>, <<"present">>}],
                            extra_query => #{<<"trace">> => <<"present">>}
                        }),
                        try
                            Info = observed(),
                            ?assertEqual(<<"Bearer fake-admin">>, maps:get(authorization, Info)),
                            ?assertEqual(
                                <<"present">>,
                                maps:get(<<"x-admin-extra">>, maps:get(headers, Info))
                            ),
                            ?assertNotEqual(
                                nomatch, binary:match(maps:get(query, Info), <<"trace=present">>)
                            ),
                            ExpectedQuery = [
                                {<<"trace">>, <<"present">>}
                                | [{K, V} || [K, V] <- maps:get(<<"expected_all_query">>, Row)]
                            ],
                            ?assertEqual(
                                lists:sort(ExpectedQuery),
                                lists:sort(uri_string:dissect_query(maps:get(query, Info)))
                            ),
                            ?assertEqual(
                                maps:get(<<"expected_all_body">>, Row),
                                case maps:get(body, Info) of
                                    <<>> -> null;
                                    B -> json:decode(B)
                                end
                            ),
                            Value = parse(Kind, Container, Row),
                            check(Value, Row)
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
        rows(Config)
    ).

errors(Config) ->
    Error = #{
        response => #{
            status => 403,
            headers => #{
                <<"x-request-id">> => <<"req_denied">>,
                <<"content-type">> => <<"application/json">>
            },
            body => <<"{\"error\":{\"message\":\"Denied\",\"code\":{\"safe\":true}}}">>
        }
    },
    lists:foreach(
        fun(Row) ->
            lists:foreach(
                fun(Kind) ->
                    with(Row, [Error], fun(#{client := Client}) ->
                        {error, E} = call(Client, Row, options(Kind, Row)),
                        ?assertEqual(403, maps:get(status, E)),
                        ?assertEqual(#{<<"safe">> => true}, maps:get(code, E)),
                        ?assertEqual(<<"req_denied">>, maps:get(request_id, E)),
                        ?assertEqual(<<"Bearer fake-admin">>, maps:get(authorization, observed())),
                        ok
                    end)
                end,
                [normal, raw, body]
            )
        end,
        rows(Config)
    ).

early_validation(Config) ->
    lists:foreach(
        fun(Row) ->
            with(Row, [], fun(#{client := Client}) ->
                lists:foreach(
                    fun(Limits) ->
                        lists:foreach(
                            fun(Kind) ->
                                {error, #{kind := invalid_argument}} = call(
                                    Client,
                                    Row,
                                    (options(Kind, Row))#{body_limits => Limits}
                                )
                            end,
                            [normal, raw, body]
                        )
                    end,
                    [#{decoded_bytes => -1}, #{raw_bytes => <<"bad">>}, #{unknown => 0}]
                ),
                Request = maps:get(<<"request">>, Row),
                Kw = maps:get(<<"kwargs">>, Request),
                lists:foreach(
                    fun(ID) ->
                        Invalid = Row#{<<"request">> => Request#{<<"kwargs">> => Kw#{ID => <<>>}}},
                        {error, #{kind := invalid_argument}} = call(Client, Invalid, #{})
                    end,
                    maps:get(<<"ids_keys">>, Row)
                ),
                lists:foreach(
                    fun(Key) ->
                        Invalid = Row#{
                            <<"request">> => Request#{<<"kwargs">> => maps:remove(Key, Kw)}
                        },
                        {error, #{kind := invalid_argument}} = call(Client, Invalid, #{})
                    end,
                    maps:get(<<"required">>, Row)
                ),
                no_request()
            end)
        end,
        rows(Config)
    ).

required_groups(Config) ->
    [Row] = [
        R
     || R <- rows(Config), maps:get(<<"name">>, R) =:= <<"admin.organization.external_keys.create">>
    ],
    Groups = maps:get(<<"required_groups">>, Row),
    lists:foreach(
        fun(Group) ->
            Kw = maps:from_list([{Key, <<"fixture">>} || Key <- Group]),
            Request = maps:get(<<"request">>, Row),
            Valid = Row#{<<"request">> => Request#{<<"kwargs">> => Kw}},
            lists:foreach(
                fun(Kind) ->
                    with(Valid, [response(Row)], fun(#{client := Client}) ->
                        {ok, Result} = call(Client, Valid, options(Kind, Row)),
                        _ = observed(),
                        case Kind of
                            body -> ok = openai_body:release(Result);
                            _ -> ok
                        end,
                        ok
                    end)
                end,
                [normal, raw, body]
            )
        end,
        Groups
    ),
    with(Row, [], fun(#{client := Client}) ->
        Request = maps:get(<<"request">>, Row),
        Invalid = Row#{
            <<"request">> => Request#{
                <<"kwargs">> => #{<<"name">> => <<"name">>, <<"type">> => <<"aws">>}
            }
        },
        {error, #{kind := invalid_argument}} = call(Client, Invalid, #{}),
        no_request()
    end).

next_cursor(Config) ->
    [Row] = [
        R
     || R <- rows(Config), maps:get(<<"name">>, R) =:= <<"admin.organization.groups.list">>
    ],
    Data = json:decode(maps:get(<<"body">>, Row)),
    NextCursorData = maps:remove(<<"has_more">>, Data),
    First = Row#{
        <<"body">> => iolist_to_binary(
            json:encode(NextCursorData#{<<"next">> => <<"next token/+">>})
        )
    },
    Last = Row#{<<"body">> => iolist_to_binary(json:encode(NextCursorData#{<<"next">> => null}))},
    with(Row, [response(First), response(Last)], fun(#{client := Client}) ->
        {ok, Page} = call(Client, Row, #{}),
        _ = observed(),
        ?assert(openai_page:has_next_page(Page)),
        _ = openai_page:items(Page),
        _ = openai_page:to_map(Page),
        no_request(),
        {ok, Next} = openai_page:get_next_page(Page),
        Query = maps:get(query, observed()),
        ?assertEqual(
            {<<"after">>, <<"next token/+">>},
            lists:keyfind(<<"after">>, 1, uri_string:dissect_query(Query))
        ),
        ?assertNot(openai_page:has_next_page(Next)),
        ok
    end).

post_pages(Config) ->
    Pages = [Row || Row <- rows(Config), maps:get(<<"page">>, Row) =:= <<"single">>],
    ?assertEqual(4, length(Pages)),
    lists:foreach(
        fun(Row) ->
            with(Row, [response(Row)], fun(#{client := Client}) ->
                {ok, Page} = call(Client, Row, #{}),
                ?assertEqual(<<"POST">>, maps:get(method, observed())),
                check(Page, Row),
                no_request()
            end)
        end,
        Pages
    ).

limits_and_retry(Config) ->
    [Row | _] = rows(Config),
    lists:foreach(
        fun(Kind) ->
            Step = response(Row),
            Resp = maps:get(response, Step),
            Gzip = Step#{
                response => Resp#{
                    headers => (maps:get(headers, Resp))#{<<"content-encoding">> => <<"gzip">>},
                    body => zlib:gzip(maps:get(body, Resp))
                }
            },
            with(Row, [Gzip], fun(#{client := Client}) ->
                Result = call(
                    Client,
                    Row,
                    (options(Kind, Row))#{body_limits => #{decoded_bytes => 0}}
                ),
                case Kind of
                    body ->
                        {ok, Body} = Result,
                        try
                            {error, #{kind := body_too_large}} = openai_body:read(Body),
                            ok
                        after
                            ok = openai_body:release(Body)
                        end;
                    _ ->
                        ?assertMatch({error, #{kind := body_too_large}}, Result)
                end,
                _ = observed(),
                ok
            end)
        end,
        [normal, raw, body]
    ),
    Retry = #{
        response => #{
            status => 503, headers => #{<<"retry-after-ms">> => <<"0">>}, body => <<"{}">>
        }
    },
    with(Row, [Retry, response(Row)], fun(#{client := Client}) ->
        {ok, _} = call(Client, Row, #{max_retries => 1}),
        ?assertEqual(<<"Bearer fake-admin">>, maps:get(authorization, observed())),
        ?assertEqual(<<"Bearer fake-admin">>, maps:get(authorization, observed())),
        ok
    end).

security_and_neighbor(Config) ->
    [Row | _] = rows(Config),
    with(Row, [response(Row), response(Row), response(Row), response(Row)], fun(
        #{client := Client}
    ) ->
        {ok, Inherited} = openai:with_options(Client, #{admin_api_key => null}),
        {ok, _} = call(Inherited, Row, #{}),
        ?assertEqual(<<"Bearer fake-admin">>, maps:get(authorization, observed())),
        {ok, _} = call(Client, Row, #{extra_headers => [{<<"authorization">>, <<"custom">>}]}),
        ?assertEqual(<<"custom">>, maps:get(authorization, observed())),
        {ok, _} = call(Client, Row, #{extra_headers => [{<<"authorization">>, omit}]}),
        ?assertEqual(undefined, maps:get(authorization, observed())),
        {ok, _} = call(Client, Row, #{}),
        ?assertEqual(<<"Bearer fake-admin">>, maps:get(authorization, observed())),
        ok
    end).

fallback_and_presence(Config) ->
    [Row | _] = rows(Config),
    Bytes = <<"successful text fallback">>,
    Text = Row#{<<"body">> => Bytes},
    Step = #{
        response => #{
            status => 200,
            body => Bytes,
            headers => #{
                <<"content-type">> => <<"text/plain; charset=utf-8">>,
                <<"x-request-id">> => <<"req_admin">>
            }
        }
    },
    lists:foreach(
        fun(Kind) ->
            with(Text, [Step], fun(#{client := Client}) ->
                {ok, Container} = call(Client, Text, options(Kind, Text)),
                _ = observed(),
                try
                    ?assertEqual(Bytes, parse(Kind, Container, Text))
                after
                    case Kind of
                        body -> ok = openai_body:release(Container);
                        _ -> ok
                    end
                end
            end)
        end,
        [normal, raw, body]
    ),
    [Group] = [
        R
     || R <- rows(Config), maps:get(<<"name">>, R) =:= <<"admin.organization.groups.create">>
    ],
    lists:foreach(
        fun(Name) ->
            with(Group, [response(Group)], fun(#{client := Client}) ->
                {ok, _} = openai_admin_organization_groups:create(Client, #{<<"name">> => Name}),
                ?assertEqual(#{<<"name">> => Name}, json:decode(maps:get(body, observed()))),
                ok
            end)
        end,
        [null, <<>>]
    ),
    with(Group, [response(Group)], fun(#{client := Client}) ->
        {error, #{kind := invalid_argument}} = openai_admin_organization_groups:create(
            Client,
            #{name => <<"one">>, <<"name">> => <<"two">>}
        ),
        {error, #{kind := invalid_argument}} = openai_admin_organization_groups:create(
            Client,
            #{name => undefined},
            #{extra_body => #{<<"name">> => <<"extra">>}}
        ),
        no_request(),
        {ok, _} = openai_admin_organization_groups:create(
            Client,
            #{name => <<"named">>},
            #{extra_body => #{<<"name">> => null, <<"extra">> => false}}
        ),
        ?assertEqual(
            #{<<"name">> => null, <<"extra">> => false}, json:decode(maps:get(body, observed()))
        ),
        ok
    end).

path_escaping(Config) ->
    lists:foreach(
        fun(#{<<"ids_keys">> := IDs, <<"request">> := Request} = Row) ->
            case IDs of
                [] ->
                    ok;
                _ ->
                    Kw = maps:get(<<"kwargs">>, Request),
                    Template = maps:get(<<"path_template">>, Row),
                    Path = lists:foldl(
                        fun(ID, P) ->
                            binary:replace(
                                P,
                                <<"{", ID/binary, "}">>,
                                <<ID/binary, "%2Fspace%20%3F%25">>
                            )
                        end,
                        Template,
                        IDs
                    ),
                    NewKw = lists:foldl(
                        fun(ID, K) ->
                            K#{ID => <<ID/binary, "/space ?%">>}
                        end,
                        Kw,
                        IDs
                    ),
                    New = Row#{
                        <<"request">> => Request#{<<"path">> => Path, <<"kwargs">> => NewKw}
                    },
                    with(New, [response(Row)], fun(#{client := Client}) ->
                        {ok, Body} = call(Client, New, options(body, Row)),
                        try
                            ?assertEqual(<<"/v1", Path/binary>>, maps:get(path, observed())),
                            {ok, _} = openai_body:parse(Body),
                            ok
                        after
                            ok = openai_body:release(Body)
                        end
                    end)
            end
        end,
        rows(Config)
    ).
