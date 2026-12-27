%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_platform_resources_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2, methods/1, errors/1, validation/1]).
-export([parameters/1, signaling/1, completion_stream/1, limits_retry/1]).
-export([capture_replay/1]).
-export([path_escaping/1]).
-export([schema_edges/1]).
-export([deprecated_resources/1]).

all() ->
    [
        methods,
        errors,
        validation,
        parameters,
        signaling,
        completion_stream,
        limits_retry,
        capture_replay,
        path_escaping,
        schema_edges,
        deprecated_resources
    ].

suite() ->
    [{timetrap, {seconds, 300}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    application:stop(openai).

-doc "Check every retained legacy arity and keep passive event models independent of credentials.".
deprecated_resources(_) ->
    lists:foreach(
        fun({Module, Functions}) ->
            {module, Module} = code:ensure_loaded(Module),
            Deprecated = proplists:get_all_values(deprecated, Module:module_info(attributes)),
            Expected = lists:sort([
                {Name, Arity}
             || {Name, First} <- Functions, Arity <- [First, First + 1]
            ]),
            ?assertEqual(
                Expected,
                lists:sort([
                    {Name, Arity}
                 || {Name, Arity, Message} <- lists:append(Deprecated),
                    is_list(Message),
                    Message =/= []
                ])
            ),
            lists:foreach(
                fun({Name, Arity}) -> ?assert(erlang:function_exported(Module, Name, Arity)) end,
                Expected
            )
        end,
        [
            {openai_completions, [{create, 2}]},
            {openai_fine_tuning_alpha_graders, [{run, 2}, {validate, 2}]},
            {openai_fine_tuning_checkpoints_permissions, [
                {create, 3}, {retrieve, 3}, {list, 3}, {delete, 2}
            ]},
            {openai_fine_tuning_jobs, [
                {create, 2},
                {retrieve, 2},
                {list, 2},
                {cancel, 2},
                {pause, 2},
                {resume, 2},
                {list_events, 3}
            ]},
            {openai_fine_tuning_jobs_checkpoints, [{list, 3}]}
        ]
    ),
    CredentialCalls = atomics:new(1, []),
    {ok, Client} = openai:new(#{
        api_key => fun() ->
            atomics:add(CredentialCalls, 1, 1),
            <<"fake-unused">>
        end,
        trust_env => false,
        max_retries => 0
    }),
    try
        lists:foreach(
            fun(Mode) ->
                lists:foreach(
                    fun(Cast) ->
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            openai:get(Client, <<"/models">>, #{response_mode => Cast})
                        )
                    end,
                    [Mode, {raw, Mode}, {body, Mode}]
                )
            end,
            [unsupported_completion, unsupported_fine_tuning]
        ),
        ?assertEqual(0, atomics:get(CredentialCalls, 1)),
        Event = #{
            <<"id">> => <<"evt_fixture">>,
            <<"created_at">> => 1,
            <<"object">> => <<"event">>,
            <<"type">> => <<"fine_tuning.job.succeeded">>,
            <<"data">> => #{<<"id">> => <<"ftjob_fixture">>}
        },
        {ok, Passive} = openai_response:construct(Event, webhook_event),
        ?assertEqual(Event, openai_response:to_map(Passive))
    after
        ok = openai:close(Client)
    end.

rows(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "methods.json")
    ),
    %% Historical captures retain excluded operations; the release matrix does not.
    [
        Row
     || Row <- json:decode(Bytes),
        not lists:member(
            maps:get(<<"module">>, Row),
            [
                <<"openai_evals">>,
                <<"openai_evals_runs">>,
                <<"openai_evals_runs_output_items">>
            ]
        )
    ].

step(#{<<"body">> := Bytes, <<"content_type">> := Type}) ->
    #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => Type,
                <<"x-request-id">> => <<"req_platform">>
            },
            body => Bytes
        }
    }.

with(#{<<"request">> := #{<<"path">> := Path}} = Row, Steps, Fun) ->
    [Plain | _] = binary:split(Path, <<"?">>),
    Fixture = openai_https_fixture:start(#{
        observer => self(), routes => #{<<"/v1", Plain/binary>> => Steps}
    }),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        trust_env => false,
        max_retries => 0
    }),
    try
        Fun(Client),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end,
    _ = Row,
    ok.

%% Requests use the actual public signatures; binary parameter spellings remain
%% wire names, while composite path identifiers are the documented named maps.
call(
    Client,
    #{
        <<"module">> := MB,
        <<"request">> := Request,
        <<"ids_keys">> := IDs,
        <<"keys">> := Keys
    },
    Options
) ->
    Kw = maps:get(<<"kwargs">>, Request),
    IDArgs =
        case IDs of
            [] -> [];
            [ID] -> [maps:get(ID, Kw)];
            _ -> [maps:from_list([{binary_to_atom(ID), maps:get(ID, Kw)} || ID <- IDs])]
        end,
    Params = maps:with(Keys, Kw),
    Prepared = maps:map(fun file_param/2, Params),
    Args =
        [Client] ++ IDArgs ++
            case Keys of
                [] -> [];
                _ -> [Prepared]
            end ++ [Options],
    apply(binary_to_atom(MB), binary_to_atom(maps:get(<<"method">>, Request)), Args).

file_param(<<"file">>, #{<<"filename">> := Name}) ->
    {Name, <<"platform_fixture local fixture\n">>, <<"text/plain">>};
file_param(<<"files">>, Values) when is_list(Values) ->
    [file_param(<<"file">>, V) || V <- Values];
file_param(<<"files">>, Value) ->
    file_param(<<"file">>, Value);
file_param(_, Value) ->
    Value.

options(normal, _) ->
    #{};
options(Kind, #{<<"return_kind">> := <<"page">>}) ->
    #{response_mode => {Kind, page}};
options(Kind, #{<<"mode">> := <<"media_bytes">>}) ->
    #{response_mode => {Kind, binary}};
options(Kind, #{<<"mode">> := Mode}) ->
    #{response_mode => {Kind, binary_to_atom(Mode)}}.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 5000 -> error(no_request)
    end.

methods(Config) ->
    lists:foreach(
        fun(Row) ->
            lists:foreach(
                fun(Kind) ->
                    io:format("~s ~p~n", [maps:get(<<"name">>, Row), Kind]),
                    with(Row, [step(Row)], fun(Client) ->
                        {ok, Container} = call(Client, Row, options(Kind, Row)),
                        Info = observed(),
                        ?assertEqual(
                            maps:get(<<"verb">>, maps:get(<<"request">>, Row)),
                            maps:get(method, Info)
                        ),
                        Value = parse(Kind, Container, Row),
                        check(Value, Row),
                        ok = openai:close(Client),
                        check(Value, Row),
                        case Kind of
                            raw ->
                                ?assertEqual({ok, Value}, openai_response:parse(Container));
                            body ->
                                ?assertEqual({ok, Value}, openai_body:parse(Container)),
                                ok = openai_body:release(Container);
                            normal ->
                                ok
                        end
                    end)
                end,
                [normal, raw, body]
            )
        end,
        rows(Config)
    ).

parse(normal, Value, _) ->
    Value;
parse(raw, Container, #{<<"body">> := Bytes}) ->
    ?assertEqual(Bytes, openai_response:body(Container)),
    ?assertEqual(<<"req_platform">>, openai_response:request_id(Container)),
    {ok, Value} = openai_response:parse(Container),
    ?assertEqual({ok, Value}, openai_response:parse(Container)),
    Value;
parse(body, Container, #{<<"body">> := Bytes}) ->
    ?assertEqual({ok, Bytes}, openai_body:read(Container)),
    {ok, Value} = openai_body:parse(Container),
    ?assertEqual({ok, Value}, openai_body:parse(Container)),
    ok = openai_body:close(Container),
    Value.

check(Value, #{<<"return_kind">> := <<"none">>}) ->
    ?assertEqual(null, Value);
check(Value, #{<<"return_kind">> := <<"binary">>, <<"body">> := Bytes}) ->
    ?assertEqual(Bytes, Value);
check(Value, #{<<"return_kind">> := <<"page">>, <<"model_expected">> := Expectations}) ->
    [Item] = openai_page:items(Value),
    check_model(Item, Expectations),
    ?assertEqual(false, openai_page:has_next_page(Value)),
    ?assert(is_map(openai_page:to_map(Value)));
check(Value, #{<<"model_expected">> := Expectations}) ->
    check_model(Value, Expectations).

check_model(Value, Expectations) ->
    lists:foreach(
        fun(#{<<"options">> := O, <<"native">> := Native, <<"json">> := JSON}) ->
            Options = maps:from_list([{binary_to_atom(K), V} || {K, V} <- maps:to_list(O)]),
            ?assertEqual(Native, openai_response:to_map(Value, Options)),
            ?assertEqual(JSON, openai_response:to_map(Value, Options#{mode => json})),
            ?assertEqual(JSON, json:decode(openai_response:to_json(Value, Options)))
        end,
        Expectations
    ).

errors(Config) ->
    Error = #{
        response => #{
            status => 403,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_denied">>
            },
            body => <<"{\"error\":{\"message\":\"Denied\",\"code\":{\"safe\":true}}}">>
        }
    },
    lists:foreach(
        fun(Row) ->
            lists:foreach(
                fun(Kind) ->
                    with(Row, [Error], fun(Client) ->
                        {error, E} = call(Client, Row, options(Kind, Row)),
                        _ = observed(),
                        ?assertEqual(403, maps:get(status, E)),
                        ?assertEqual(<<"req_denied">>, maps:get(request_id, E)),
                        ?assertEqual(#{<<"safe">> => true}, maps:get(code, E))
                    end)
                end,
                [normal, raw, body]
            )
        end,
        rows(Config)
    ).

validation(Config) ->
    lists:foreach(
        fun(Row) ->
            lists:foreach(
                fun(Limits) ->
                    with(Row, [], fun(Client) ->
                        Parent = self(),
                        Tag = make_ref(),
                        {ok, View} = openai:with_options(Client, #{
                            api_key => fun() ->
                                Parent ! {credential, Tag},
                                <<"fake">>
                            end
                        }),
                        {error, #{kind := invalid_argument}} = call(View, Row, #{
                            body_limits => Limits
                        }),
                        receive
                            {credential, Tag} -> error(credential_called)
                        after 0 -> ok
                        end
                    end)
                end,
                [#{decoded_bytes => -1}, #{raw_bytes => <<"bad">>}, #{unknown => 1}]
            ),
            Request = maps:get(<<"request">>, Row),
            Kw = maps:get(<<"kwargs">>, Request),
            lists:foreach(
                fun(ID) ->
                    Invalid = Row#{<<"request">> => Request#{<<"kwargs">> => Kw#{ID => <<>>}}},
                    with(Invalid, [], fun(Client) ->
                        {error, #{kind := invalid_argument}} = call(Client, Invalid, #{})
                    end)
                end,
                maps:get(<<"ids_keys">>, Row)
            ),
            lists:foreach(
                fun(Name) ->
                    Invalid = Row#{
                        <<"request">> => Request#{<<"kwargs">> => maps:remove(Name, Kw)}
                    },
                    with(Invalid, [], fun(Client) ->
                        {error, #{kind := invalid_argument}} = call(Client, Invalid, #{})
                    end)
                end,
                maps:get(<<"required">>, Row)
            )
        end,
        rows(Config)
    ).

parameters(Config) ->
    lists:foreach(
        fun(Row) ->
            with(Row, [step(Row)], fun(Client) ->
                {ok, Value} = call(Client, Row, #{
                    response_mode =>
                        {body,
                            case maps:get(<<"return_kind">>, Row) of
                                <<"page">> -> page;
                                <<"binary">> -> binary;
                                _ -> binary_to_atom(maps:get(<<"mode">>, Row))
                            end},
                    extra_query => #{<<"trace">> => <<"yes">>},
                    extra_headers => [{<<"x-platform-check">>, <<"yes">>}]
                }),
                Info = observed(),
                ?assertNotEqual(nomatch, binary:match(maps:get(query, Info), <<"trace=yes">>)),
                ?assertEqual(<<"yes">>, maps:get(<<"x-platform-check">>, maps:get(headers, Info))),
                {ok, _} = openai_body:parse(Value),
                ok = openai_body:release(Value)
            end)
        end,
        rows(Config)
    ).

signaling(_) ->
    SDP = <<"v=0\r\ns=controlled signaling\r\n">>,
    Row = #{<<"request">> => #{<<"path">> => <<"/realtime/calls">>}},
    lists:foreach(
        fun(Session) ->
            with(
                Row, [step(#{<<"body">> => SDP, <<"content_type">> => <<"application/sdp">>})], fun(
                    Client
                ) ->
                    Params =
                        case Session of
                            undefined -> #{sdp => SDP};
                            _ -> #{sdp => SDP, session => Session}
                        end,
                    {ok, Raw} = openai_realtime_calls:create(Client, Params, #{
                        response_mode => {raw, binary},
                        extra_headers => [
                            {<<"Content-Type">>, <<"wrong/type">>},
                            {<<"Accept">>, <<"application/sdp">>}
                        ]
                    }),
                    Info = observed(),
                    H = maps:get(headers, Info),
                    B = maps:get(body, Info),
                    ?assertEqual(<<"application/sdp">>, maps:get(<<"accept">>, H)),
                    case Session of
                        undefined ->
                            ?assertEqual(SDP, B),
                            ?assertEqual(<<"application/sdp">>, maps:get(<<"content-type">>, H));
                        _ ->
                            ?assertMatch(
                                <<"multipart/form-data;", _/binary>>,
                                maps:get(<<"content-type">>, H)
                            ),
                            ?assertNotEqual(nomatch, binary:match(B, SDP)),
                            ?assertNotEqual(nomatch, binary:match(B, <<"name=\"session\"">>))
                    end,
                    ?assertEqual(SDP, openai_response:body(Raw)),
                    ?assertEqual({ok, SDP}, openai_response:parse(Raw)),
                    ?assertEqual({ok, SDP}, openai_response:parse(Raw))
                end
            )
        end,
        [undefined, null, #{type => <<"realtime">>}]
    ),
    with(Row, [step(#{<<"body">> => SDP, <<"content_type">> => <<"application/sdp">>})], fun(
        Client
    ) ->
        {ok, SDP} = openai_realtime_calls:create(
            Client,
            #{sdp => <<"original">>},
            #{extra_body => #{<<"sdp">> => SDP, <<"session">> => null, <<"extra">> => false}}
        ),
        Info = observed(),
        B = maps:get(body, Info),
        ?assertNotEqual(nomatch, binary:match(B, SDP)),
        ?assertEqual(nomatch, binary:match(B, <<"original">>)),
        ?assertNotEqual(nomatch, binary:match(B, <<"false">>))
    end).

-doc "Consume legacy SSE through normal, raw and Body cursors and verify terminal cleanup.".
completion_stream(Config) ->
    [Row] = [Entry || #{<<"module">> := <<"openai_completions">>} = Entry <- rows(Config)],
    Resource = binary_to_existing_atom(maps:get(<<"module">>, Row)),
    Bytes =
        <<"data: {\"id\":\"c\",\"object\":\"text_completion\",\"choices\":[{\"text\":\"hello\",\"index\":0,\"finish_reason\":null}],\"created\":1,\"model\":\"fixture\"}\n\ndata: [DONE]\n\n">>,
    lists:foreach(
        fun(Kind) ->
            with(
                Row,
                [step(#{<<"body">> => Bytes, <<"content_type">> => <<"text/event-stream">>})],
                fun(Client) ->
                    {ok, Container} = Resource:create(
                        Client,
                        #{model => <<"fixture">>, prompt => <<"hello">>, stream => true},
                        options(Kind, Row)
                    ),
                    _ = observed(),
                    Stream =
                        case Kind of
                            normal ->
                                Container;
                            _ ->
                                {ok, ParsedStream} = parse_cursor(Kind, Container),
                                {ok, ParsedStream} = parse_cursor(Kind, Container),
                                ParsedStream
                        end,
                    {ok, Event} = openai_stream:next(Stream),
                    ?assertEqual(<<"c">>, maps:get(<<"id">>, openai_response:to_map(Event))),
                    ?assertEqual(eos, openai_stream:next(Stream)),
                    ok = openai_stream:close(Stream),
                    ?assertMatch({error, #{kind := closed}}, openai_stream:next(Stream)),
                    case Kind of
                        body -> ok = openai_body:release(Container);
                        _ -> ok
                    end
                end
            )
        end,
        [normal, raw, body]
    ).

parse_cursor(raw, Container) ->
    openai_response:parse(Container);
parse_cursor(body, Container) ->
    openai_body:parse(Container).

limits_retry(Config) ->
    Row = hd(rows(Config)),
    lists:foreach(
        fun(Kind) ->
            with(Row, [step(Row)], fun(Client) ->
                Options = (options(Kind, Row))#{body_limits => #{decoded_bytes => 0}},
                Result = call(Client, Row, Options),
                _ = observed(),
                case {Kind, Result} of
                    {body, {ok, B}} ->
                        ?assertMatch({error, #{kind := body_too_large}}, openai_body:parse(B)),
                        ok = openai_body:release(B);
                    {_, E} ->
                        ?assertMatch({error, #{kind := body_too_large}}, E)
                end
            end)
        end,
        [normal, raw, body]
    ),
    Retry = #{
        response => #{
            status => 429, headers => #{<<"retry-after-ms">> => <<"1">>}, body => <<"{}">>
        }
    },
    with(Row, [Retry, step(Row)], fun(Client) ->
        {ok, _} = call(Client, Row, #{max_retries => 1}),
        _ = observed(),
        _ = observed()
    end).

capture_replay(Config) ->
    {ok, B} = file:read_file(filename:join(proplists:get_value(data_dir, Config), "captures.json")),
    Rows = rows(Config),
    lists:foreach(
        fun(#{<<"name">> := Name, <<"body">> := Bytes, <<"items">> := Expected}) ->
            [Original] = [R || R <- Rows, maps:get(<<"name">>, R) =:= Name],
            Row = Original#{<<"body">> => Bytes},
            lists:foreach(
                fun(Kind) ->
                    with(Row, [step(Row)], fun(Client) ->
                        {ok, Container} = call(Client, Row, options(Kind, Row)),
                        _ = observed(),
                        Value = parse(Kind, Container, Row),
                        Values =
                            case maps:get(<<"return_kind">>, Row) of
                                <<"page">> -> openai_page:items(Value);
                                _ -> [Value]
                            end,
                        ?assertEqual(length(Expected), length(Values)),
                        lists:foreach(
                            fun({V, #{<<"native">> := Native, <<"json">> := JSON}}) ->
                                ?assertEqual(Native, openai_response:to_map(V)),
                                ?assertEqual(JSON, openai_response:to_map(V, #{mode => json}))
                            end,
                            lists:zip(Values, Expected)
                        ),
                        case Kind of
                            body -> ok = openai_body:release(Container);
                            _ -> ok
                        end
                    end)
                end,
                [normal, raw, body]
            )
        end,
        [
            Capture
         || #{<<"name">> := Name} = Capture <- json:decode(B),
            lists:any(fun(Row) -> maps:get(<<"name">>, Row) =:= Name end, Rows)
        ]
    ).

path_escaping(Config) ->
    lists:foreach(
        fun(#{<<"ids_keys">> := IDs, <<"request">> := Request} = Row) ->
            case IDs of
                [] ->
                    ok;
                _ ->
                    Kw = maps:get(<<"kwargs">>, Request),
                    [Template | _] = binary:split(maps:get(<<"path_template">>, Row), <<"?">>),
                    Path = lists:foldl(
                        fun(ID, P) ->
                            binary:replace(P, <<"{", ID/binary, "}">>, <<"part%2Fspace%20%3F%25">>)
                        end,
                        Template,
                        IDs
                    ),
                    NewKw = lists:foldl(
                        fun(ID, K) ->
                            K#{ID => <<"part/space ?%">>}
                        end,
                        Kw,
                        IDs
                    ),
                    New = Row#{
                        <<"request">> => Request#{<<"path">> => Path, <<"kwargs">> => NewKw}
                    },
                    with(New, [step(Row)], fun(Client) ->
                        {ok, Body} = call(Client, New, options(body, Row)),
                        Info = observed(),
                        ?assertEqual(<<"/v1", Path/binary>>, maps:get(path, Info)),
                        {ok, _} = openai_body:parse(Body),
                        ok = openai_body:release(Body)
                    end)
            end
        end,
        rows(Config)
    ).

schema_edges(Config) ->
    [Original] = [
        R
     || R <- rows(Config), maps:get(<<"name">>, R) =:= <<"realtime.client_secrets.create">>
    ],
    Extra = #{<<"unexpected">> => [false, null]},
    Data = #{
        <<"value">> => <<"fake-secret">>,
        <<"expires_at">> => 1,
        <<"session">> => #{
            <<"type">> => <<"realtime">>, <<"audio">> => #{<<"output">> => #{<<"voice">> => Extra}}
        }
    },
    Bytes = iolist_to_binary(json:encode(Data)),
    Row = Original#{<<"body">> => Bytes},
    lists:foreach(
        fun(Kind) ->
            with(Row, [step(Row)], fun(Client) ->
                {ok, Container} = call(Client, Row, options(Kind, Row)),
                _ = observed(),
                Value = parse(Kind, Container, Row),
                lists:foreach(
                    fun(Mode) ->
                        Map = openai_response:to_map(Value, #{mode => Mode, exclude_unset => false}),
                        ?assertEqual(
                            Extra, at([<<"session">>, <<"audio">>, <<"output">>, <<"voice">>], Map)
                        )
                    end,
                    [native, json]
                ),
                case Kind of
                    body -> ok = openai_body:release(Container);
                    _ -> ok
                end
            end)
        end,
        [normal, raw, body]
    ).

at([], Value) ->
    Value;
at([Key | Rest], Value) ->
    at(Rest, maps:get(Key, Value)).
