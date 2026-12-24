%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_basic_resources_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    methods/1,
    errors/1,
    parameters/1,
    invalid/1,
    model_graph/1,
    embedding_formats/1,
    billing_scopes/1,
    billing_recovery/1,
    embedding_errors/1,
    nonfinite/1,
    binary_decode/1,
    pagination/1,
    polling/1,
    poll_close/1,
    retries/1,
    native_serialization/1,
    body_limits/1,
    model_edges/1,
    embedding_padding/1
]).

all() ->
    [
        methods,
        errors,
        parameters,
        invalid,
        model_graph,
        embedding_formats,
        billing_scopes,
        billing_recovery,
        embedding_errors,
        nonfinite,
        binary_decode,
        pagination,
        polling,
        poll_close,
        retries,
        native_serialization,
        body_limits,
        model_edges,
        embedding_padding
    ].

suite() ->
    [{timetrap, {seconds, 120}}].

init_per_testcase(_, C) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    C.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

read(C, N) ->
    {ok, B} = file:read_file(filename:join(proplists:get_value(data_dir, C), N)),
    B.

json(C, N) ->
    json:decode(read(C, N)).

file_obj(C) ->
    json(C, "file.json").

embedding_params() ->
    #{input => <<"SDK smoke">>, model => <<"text-embedding-3-small">>, dimensions => 8}.

cases(C) ->
    File = #{
        file => {<<"smoke.jsonl">>, <<"bytes">>, <<"application/jsonl">>}, purpose => <<"batch">>
    },
    [
        {openai_embeddings, create, [embedding_params()], embedding_response, <<"/v1/embeddings">>,
            read(C, "embedding.json")},
        {openai_moderations, create,
            [#{input => <<"SDK smoke.">>, model => <<"omni-moderation-latest">>}],
            moderation_response, <<"/v1/moderations">>, read(C, "moderation.json")},
        {openai_models, list, [], page, <<"/v1/models">>, read(C, "models.json")},
        {openai_models, retrieve, [<<"text-embedding-3-small">>], model,
            <<"/v1/models/text-embedding-3-small">>, read(C, "model.json")},
        {openai_models, delete, [<<"model-fixture">>], model_deleted,
            <<"/v1/models/model-fixture">>,
            <<"{\"id\":\"model-fixture\",\"object\":\"model\",\"deleted\":true}">>},
        {openai_files, create, [File], file_object, <<"/v1/files">>, read(C, "file.json")},
        {openai_files, retrieve, [<<"file-fixture">>], file_object, <<"/v1/files/file-fixture">>,
            read(C, "file.json")},
        {openai_files, list, [#{limit => 1}], page, <<"/v1/files">>, read(C, "files.json")},
        {openai_files, delete, [<<"file-fixture">>], file_deleted, <<"/v1/files/file-fixture">>,
            <<"{\"id\":\"file-fixture\",\"object\":\"file\",\"deleted\":true}">>},
        {openai_files, content, [<<"file-fixture">>], binary, <<"/v1/files/file-fixture/content">>,
            <<"bytes\n">>},
        {openai_files, retrieve_content, [<<"file-fixture">>], text,
            <<"/v1/files/file-fixture/content">>, <<"bytes\n">>}
    ].

step(Bytes) ->
    step(Bytes, 200).

step(Bytes, Status) ->
    #{
        response => #{
            status => Status,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_basic">>,
                <<"retry-after-ms">> => <<"1">>
            },
            body => Bytes
        }
    }.

with(Routes, Fun) ->
    with(Routes, #{}, Fun).

with(Routes, Extra, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    {ok, C} = openai:new(
        maps:merge(
            #{
                api_key => <<"fake">>,
                base_url => <<(maps:get(url, F))/binary, "v1">>,
                tls => #{cacerts => maps:get(cacerts, F)},
                trust_env => false,
                max_retries => 0
            },
            Extra
        )
    ),
    try
        Fun(C),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 3000 -> error(no_request)
    end.

opts(normal, _) ->
    #{};
opts(K, Mode) ->
    #{response_mode => {K, Mode}}.

map(Value, page) ->
    openai_page:to_map(Value);
map(Value, Mode) when Mode =:= binary; Mode =:= text ->
    Value;
map(Value, _) ->
    openai_response:to_map(Value).

-doc "Billing scopes are shared by verified aliases. Stale confirmations and unclaimed probes cannot send.".
billing_scopes(_) ->
    Options = #{
        api_key => <<"fixture-key">>,
        organization => <<"org-fixture">>,
        project => <<"proj-fixture">>,
        follow_redirects => false,
        trust_env => false,
        base_url => <<"https://api.openai.com/v1">>
    },
    {ok, Client} = openai:new(Options),
    {ok, Pool} = openai_embedding_billing:new(<<"fixture-model">>),
    try
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_embedding_billing:bind(Pool, Client, #{key_alias => <<"fixture-key">>})
        ),
        {ok, A} = openai_embedding_billing:bind(Pool, Client, #{key_alias => <<"first">>}),
        Size = billing_table_size(),
        lists:foreach(
            fun(_) ->
                {ok, _} = openai_embedding_billing:bind(Pool, Client, #{key_alias => <<"first">>})
            end,
            lists:seq(1, 1000)
        ),
        ?assertEqual(Size, billing_table_size()),
        ?assertEqual(
            nomatch, binary:match(iolist_to_binary(io_lib:format("~p", [A])), <<"fixture-key">>)
        ),
        {ok, B} = openai_embedding_billing:bind(Pool, Client, #{key_alias => <<"second">>}),
        {ok, #{project := Project, key := KeyA}} = openai_embedding_billing:snapshot(A),
        {ok, #{project := Project, key := KeyB}} = openai_embedding_billing:snapshot(B),
        ?assertNotEqual(KeyA, KeyB),
        {ok, Updated} = openai_embedding_billing:confirm_change(A, Project),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_embedding_billing:confirm_change(B, Project)
        ),
        {ok, #{project := Updated}} = openai_embedding_billing:snapshot(B),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_embedding_billing:create(
                A,
                #{input => <<"fixture">>, timeout_ms => 1000, probe => Project}
            )
        )
    after
        ok = openai_embedding_billing:close(Pool),
        false = openai:is_closed(Client),
        ok = openai:close(Client)
    end.

-doc "Independent workers share denials but retain their borrowed clients and reject stale confirmations.".
billing_recovery(_) ->
    Headers = #{<<"content-type">> => <<"application/json">>},
    Denial = #{
        status => 429,
        headers => Headers,
        body => iolist_to_binary(
            json:encode(#{error => #{code => <<"project_spend_limit_exceeded">>}})
        )
    },
    Ambiguous = #{response => Denial},
    Definite = #{response => Denial#{headers := Headers#{<<"x-should-retry">> => <<"false">>}}},
    Success = step(
        iolist_to_binary(
            json:encode(#{
                object => <<"list">>,
                model => <<"fixture">>,
                data => [#{object => <<"embedding">>, index => 0, embedding => [0.5]}],
                usage => #{prompt_tokens => 1, total_tokens => 1}
            })
        )
    ),
    Steps = [Success, Ambiguous, Ambiguous, Definite, Success, Success, Success],
    Fixture = openai_https_fixture:start(#{routes => #{<<"/v1/embeddings">> => Steps}}),
    URL = <<(maps:get(url, Fixture))/binary, "v1">>,
    Options = #{
        base_url => URL,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        api_key => <<"fixture-key">>,
        organization => <<"org">>,
        project => <<"project">>,
        follow_redirects => false,
        trust_env => false
    },
    {ok, First} = openai:new(Options),
    {ok, Second} = openai:new(Options),
    {ok, Pool} = openai_embedding_billing:new(<<"fixture">>),
    Bind = fun(Client) ->
        openai_embedding_billing:bind(Pool, Client, #{key_alias => <<"shared">>}, [URL])
    end,
    Params = #{input => <<"test">>, timeout_ms => 5000},
    try
        {ok, A} = Bind(First),
        {ok, B} = Bind(Second),
        ?assertNotEqual(A, B),
        {ok, _} = openai_embedding_billing:create(A, Params),
        OriginalSize = billing_table_size(),
        {paused, Issue} = openai_embedding_billing:create(A, Params),
        {paused, Duplicate} = openai_embedding_billing:create(A, Params),
        ?assertEqual(OriginalSize, billing_table_size()),
        ?assertEqual(maps:get(confirmation, Issue), maps:get(confirmation, Duplicate)),
        ?assertMatch(
            {error, #{kind := invalid_argument}}, openai_embedding_billing:confirm_issue(B, Issue)
        ),
        {ok, SameClient} = Bind(First),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_embedding_billing:confirm_issue(SameClient, Issue)
        ),
        {ok, Pause} = openai_embedding_billing:confirm_issue(A, Issue),
        ?assertEqual(OriginalSize, billing_table_size()),
        {paused, #{state := Pause, error := null}} = openai_embedding_billing:create(B, Params),
        {ok, _} = openai_embedding_billing:confirm_change(B, Pause),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_embedding_billing:confirm_issue(A, Duplicate)
        ),
        {paused, #{state := Probe}} = openai_embedding_billing:create(B, Params),
        {ok, _} = openai_embedding_billing:create(A, Params#{probe => Probe}),
        {ok, #{project := #{code := null}}} = openai_embedding_billing:snapshot(B),
        ok = openai:close(Second),
        ?assertMatch({error, _}, openai_embedding_billing:create(B, Params)),
        {ok, _} = openai_embedding_billing:create(A, Params),
        {ok, _} = openai_embedding_billing:bind(
            Pool,
            First,
            #{key_alias => <<"shared">>, verified_organization_name => <<"updated">>},
            [URL]
        ),
        ?assertMatch({error, #{kind := invalid_argument}}, openai_embedding_billing:snapshot(A)),
        ok = openai_embedding_billing:close(Pool),
        {ok, _} = openai_embeddings:create(First, embedding_params()),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        _ = openai_embedding_billing:close(Pool),
        _ = openai:close(First),
        _ = openai:close(Second),
        ok = openai_https_fixture:stop(Fixture)
    end.

billing_table_size() ->
    [Size] = [
        ets:info(Table, size)
     || Table <- ets:all(),
        ets:info(Table, owner) =:= self(),
        ets:info(Table, name) =:= openai_embedding_billing
    ],
    Size.

methods(Config) ->
    lists:foreach(
        fun({M, F, Args, Mode, Path, Bytes}) ->
            lists:foreach(
                fun(Kind) ->
                    with(#{Path => [step(Bytes)]}, fun(C) ->
                        {ok, Result} = apply(M, F, [C | Args] ++ [opts(Kind, Mode)]),
                        _ = observed(),
                        {Value, Raw} =
                            case Kind of
                                normal ->
                                    {Result, undefined};
                                raw ->
                                    ?assertEqual(Bytes, openai_response:body(Result)),
                                    ?assertEqual(
                                        <<"req_basic">>, openai_response:request_id(Result)
                                    ),
                                    {ok, V} = openai_response:parse(Result),
                                    ?assertEqual({ok, V}, openai_response:parse(Result)),
                                    {V, Result};
                                body ->
                                    ?assertMatch(
                                        {error, #{kind := response_not_read}},
                                        openai_body:content(Result)
                                    ),
                                    {ok, V} = openai_body:parse(Result),
                                    ?assertEqual({ok, V}, openai_body:parse(Result)),
                                    ?assertEqual(Bytes, element(2, openai_body:read(Result))),
                                    ok = openai_body:close(Result),
                                    {V, undefined}
                            end,
                        Expected = map(Value, Mode),
                        case Mode of
                            binary -> ?assertEqual(Bytes, Value);
                            text -> ?assertEqual(Bytes, Value);
                            _ -> ?assert(is_map(Expected))
                        end,
                        Pids = resources(),
                        Monitors = [{P, monitor(process, P)} || P <- Pids],
                        ok = openai:close(C),
                        ?assertEqual(Expected, map(Value, Mode)),
                        case Raw of
                            undefined -> ok;
                            _ -> ?assertEqual({ok, Value}, openai_response:parse(Raw))
                        end,
                        case Kind of
                            body ->
                                ?assertEqual({ok, Value}, openai_body:parse(Result)),
                                ok = openai_body:release(Result);
                            _ ->
                                ok
                        end,
                        lists:foreach(
                            fun({P, Ref}) ->
                                down(P, Ref)
                            end,
                            Monitors
                        )
                    end)
                end,
                [normal, raw, body]
            )
        end,
        cases(Config)
    ).

resources() ->
    [
        P
     || P <- processes(),
        lists:member(initial(P), [openai_client, openai_http, gun, openai_connection_worker])
    ].

initial(P) ->
    try proc_lib:initial_call(P) of
        {M, _, _} -> M;
        _ -> undefined
    catch
        _:_ -> undefined
    end.

down(P, M) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 5000 -> error(resource_alive)
    end.

errors(Config) ->
    Bytes = <<"{\"error\":{\"message\":\"controlled\",\"code\":null}}">>,
    lists:foreach(
        fun({M, F, Args, Mode, Path, _}) ->
            lists:foreach(
                fun(Kind) ->
                    with(#{Path => [step(Bytes, 401)]}, fun(C) ->
                        {error, E} = apply(M, F, [C | Args] ++ [opts(Kind, Mode)]),
                        ?assertMatch(
                            #{kind := authentication_error, status := 401, raw_body := Bytes}, E
                        ),
                        _ = observed()
                    end)
                end,
                [normal, raw, body]
            )
        end,
        cases(Config)
    ).

parameters(Config) ->
    with(#{<<"/v1/files">> => [step(read(Config, "file.json"))]}, fun(C) ->
        {ok, _} = openai_files:create(
            C,
            #{
                file => {<<"x.txt">>, <<"abc">>},
                purpose => <<"batch">>,
                expires_after => #{anchor => <<"created_at">>, seconds => 3600}
            },
            #{
                extra_body => #{purpose => <<"user_data">>, file => <<"shadow">>},
                extra_query => #{<<"x">> => 1},
                extra_headers => [{<<"X-Test">>, <<"present">>}]
            }
        ),
        Info = observed(),
        B = maps:get(body, Info),
        ?assertEqual(2, length(binary:matches(B, <<"name=\"file\"">>))),
        ?assertNotEqual(nomatch, binary:match(B, <<"user_data">>)),
        ?assertNotEqual(nomatch, binary:match(B, <<"expires_after[seconds]">>)),
        ?assertEqual(<<"x=1">>, maps:get(query, Info))
    end),
    with(#{<<"/v1/moderations">> => [step(read(Config, "moderation.json"))]}, fun(C) ->
        {ok, _} = openai_moderations:create(
            C,
            #{
                input => [
                    #{
                        type => <<"image_url">>,
                        image_url => #{url => <<"data:image/png;base64,AA==">>}
                    },
                    #{type => <<"text">>, text => <<"hello">>}
                ]
            },
            #{extra_body => #{model => null}}
        ),
        Wire = json:decode(maps:get(body, observed())),
        ?assertEqual(null, maps:get(<<"model">>, Wire)),
        [#{<<"image_url">> := #{<<"url">> := _}}, #{<<"text">> := <<"hello">>}] = maps:get(
            <<"input">>, Wire
        )
    end),
    with(#{<<"/v1/files/a%2Fb%20%25">> => [step(<<"{}">>)]}, fun(C) ->
        {ok, _} = openai_files:retrieve(C, <<"a/b %">>, #{extra_body => #{x => 1}}),
        Info = observed(),
        ?assertEqual(<<"/v1/files/a%2Fb%20%25">>, maps:get(path, Info)),
        ?assertEqual(<<>>, maps:get(body, Info))
    end).

invalid(_) ->
    Parent = self(),
    Key = fun() ->
        Parent ! unexpected_callback,
        <<"fake">>
    end,
    with(#{}, #{api_key => Key}, fun(C) ->
        Calls = [
            fun() ->
                openai_models:retrieve(C, <<>>)
            end,
            fun() ->
                openai_files:delete(C, json:decode(<<"null">>))
            end,
            fun() ->
                openai_embeddings:create(C, #{model => <<"x">>})
            end,
            fun() ->
                openai_embeddings:create(C, #{
                    model => <<"x">>, <<"model">> => <<"y">>, input => <<"x">>
                })
            end,
            fun() ->
                openai_files:create(C, #{purpose => <<"batch">>})
            end,
            fun() ->
                openai_moderations:create(C, #{input => <<"x">>}, #{response_mode => json})
            end,
            fun() ->
                openai_files:wait_for_processing(C, <<"x">>, #{
                    poll_interval_ms => json:decode(<<"-1">>)
                })
            end,
            fun() ->
                openai_models:list(C, json:decode(<<"{\"unknown\":true}">>))
            end
        ],
        lists:foreach(
            fun(F) ->
                ?assertMatch({error, #{kind := invalid_argument}}, F())
            end,
            Calls
        ),
        receive
            unexpected_callback -> error(callback_on_invalid)
        after 0 -> ok
        end,
        receive
            {fixture_request, _, _} -> error(network_on_invalid)
        after 0 -> ok
        end
    end).

model_graph(Config) ->
    #{<<"cases">> := Cases} = json(Config, "model-reference.json"),
    lists:foreach(
        fun(#{<<"mode">> := M, <<"data">> := Data, <<"observations">> := Obs}) ->
            Mode = binary_to_existing_atom(M),
            {ok, V} = openai_response:construct(Data, Mode),
            lists:foreach(
                fun(#{<<"options">> := RawOptions, <<"expected">> := Expected}) ->
                    O = maps:from_list([
                        {reference_option(K), X}
                     || {K, X} <- maps:to_list(RawOptions)
                    ]),
                    APIExpected = openai_extra_expectation:api(Data, Expected, O),
                    ?assertEqual(APIExpected, openai_response:to_map(V, O)),
                    ?assertEqual(APIExpected, openai_response:to_map(V, O#{mode => native})),
                    ?assertEqual(APIExpected, openai_response:to_map(V, O#{mode => json})),
                    ?assertEqual(APIExpected, json:decode(openai_response:to_json(V, O)))
                end,
                Obs
            )
        end,
        Cases
    ).

embedding_formats(Config) ->
    lists:foreach(
        fun(Format) ->
            with(#{<<"/v1/embeddings">> => [step(read(Config, "embedding.json"))]}, fun(C) ->
                P = (embedding_params())#{encoding_format => Format},
                {ok, R} = openai_embeddings:create(C, P),
                Wire = json:decode(maps:get(body, observed())),
                Expected =
                    case Format of
                        Absent when Absent =:= omit; Absent =:= undefined -> <<"base64">>;
                        _ -> Format
                    end,
                ?assertEqual(Expected, maps:get(<<"encoding_format">>, Wire)),
                [#{<<"embedding">> := Vector}] = maps:get(<<"data">>, openai_response:to_map(R)),
                ?assertEqual(Format =:= omit orelse Format =:= undefined, is_list(Vector))
            end)
        end,
        [omit, undefined, null, <<"float">>, <<"base64">>]
    ).

embedding_padding(Config) ->
    #{<<"observations">> := Cases} = json(Config, "padding-reference.json"),
    lists:foreach(
        fun(Case) ->
            Encoded = maps:get(<<"encoded">>, Case),
            Bytes = iolist_to_binary(
                json:encode(#{
                    object => <<"list">>,
                    model => <<"fixture">>,
                    usage => #{prompt_tokens => 1, total_tokens => 1},
                    data => [#{object => <<"embedding">>, index => 0, embedding => Encoded}]
                })
            ),
            lists:foreach(
                fun(Kind) ->
                    with(
                        #{
                            <<"/v1/embeddings">> => [step(Bytes), step(Bytes)],
                            <<"/v1/models">> => [step(read(Config, "models.json"))]
                        },
                        fun(C) ->
                            Result = openai_embeddings:create(
                                C, embedding_params(), opts(Kind, embedding_response)
                            ),
                            _ = observed(),
                            Expected =
                                case maps:get(<<"result">>, Case) of
                                    <<"ok">> -> {vector, maps:get(<<"vector">>, Case)};
                                    <<"error">> -> invalid
                                end,
                            check_embedding(Kind, Result, Bytes, Expected),
                            Explicit = openai_embeddings:create(
                                C,
                                (embedding_params())#{encoding_format => <<"base64">>},
                                opts(Kind, embedding_response)
                            ),
                            _ = observed(),
                            check_embedding(Kind, Explicit, Bytes, {vector, Encoded}),
                            {ok, _} = openai_models:list(C),
                            _ = observed(),
                            Monitors = [{P, monitor(process, P)} || P <- resources()],
                            ok = openai:close(C),
                            lists:foreach(
                                fun({P, Ref}) ->
                                    down(P, Ref)
                                end,
                                Monitors
                            )
                        end
                    )
                end,
                [normal, raw, body]
            )
        end,
        Cases
    ).

check_embedding(Kind, Result, Bytes, Expected) ->
    Parsed =
        case {Kind, Result} of
            {normal, _} ->
                Result;
            {raw, {ok, Raw}} ->
                ?assertEqual(Bytes, openai_response:body(Raw)),
                ?assertMatch(#{status := 200}, openai_response:metadata(Raw)),
                First = openai_response:parse(Raw),
                ?assertEqual(First, openai_response:parse(Raw)),
                ?assertEqual(Bytes, openai_response:body(Raw)),
                First;
            {body, {ok, Body}} ->
                Ref = monitor(process, self_body_owner()),
                try
                    First = openai_body:parse(Body),
                    ?assertEqual(First, openai_body:parse(Body)),
                    ?assertEqual({ok, Bytes}, openai_body:read(Body)),
                    ?assertMatch(#{status := 200}, openai_body:metadata(Body)),
                    First
                after
                    ok = openai_body:release(Body),
                    receive
                        {'DOWN', Ref, process, _, _} -> ok
                    after 5000 -> error(body_owner_alive)
                    end
                end
        end,
    case Expected of
        invalid when Kind =:= normal ->
            ?assertMatch({error, #{kind := invalid_response, raw_body := Bytes}}, Parsed);
        invalid ->
            %% Deferred raw/Body parsing reports the decoder error separately;
            %% the original bytes were checked on their owning container above.
            ?assertMatch({error, #{kind := invalid_response}}, Parsed);
        {vector, Vector} ->
            {ok, R} = Parsed,
            ?assertMatch(#{<<"data">> := [#{<<"embedding">> := Vector}]}, openai_response:to_map(R))
    end.

self_body_owner() ->
    [Owner] = [P || P <- processes(), initial(P) =:= openai_body],
    Owner.

embedding_errors(_) ->
    Base = #{
        <<"model">> => <<"fixture">>,
        <<"object">> => <<"list">>,
        <<"usage">> => #{<<"prompt_tokens">> => 1, <<"total_tokens">> => 1}
    },
    lists:foreach(
        fun(Data) ->
            B = iolist_to_binary(json:encode(Base#{<<"data">> => Data})),
            with(#{<<"/v1/embeddings">> => [step(B)]}, fun(C) ->
                ?assertMatch(
                    {error, #{kind := invalid_response, raw_body := B}},
                    openai_embeddings:create(C, embedding_params())
                ),
                _ = observed()
            end)
        end,
        [
            [],
            null,
            [#{<<"embedding">> => <<"abc">>, <<"index">> => 0, <<"object">> => <<"embedding">>}],
            [#{<<"embedding">> => <<"YWJj">>, <<"index">> => 0, <<"object">> => <<"embedding">>}]
        ]
    ),
    lists:foreach(
        fun({Payload, Type}) ->
            lists:foreach(
                fun(Kind) ->
                    S = #{
                        response => #{
                            status => 200,
                            headers => #{
                                <<"content-type">> => Type, <<"x-request-id">> => <<"req_fallback">>
                            },
                            body => Payload
                        }
                    },
                    with(#{<<"/v1/embeddings">> => [S, S]}, fun(C) ->
                        Auto = openai_embeddings:create(
                            C, embedding_params(), opts(Kind, embedding_response)
                        ),
                        _ = observed(),
                        AutoParsed =
                            case {Kind, Auto} of
                                {normal, R} ->
                                    R;
                                {raw, {ok, R}} ->
                                    openai_response:parse(R);
                                {body, {ok, R}} ->
                                    Result = openai_body:parse(R),
                                    ok = openai_body:release(R),
                                    Result
                            end,
                        ?assertMatch({error, #{kind := invalid_response}}, AutoParsed),
                        Explicit = openai_embeddings:create(
                            C,
                            (embedding_params())#{encoding_format => <<"base64">>},
                            opts(Kind, embedding_response)
                        ),
                        _ = observed(),
                        Expected =
                            case Type of
                                <<"text/plain">> -> Payload;
                                _ -> json:decode(Payload)
                            end,
                        case {Kind, Explicit} of
                            {normal, R1} ->
                                ?assertEqual({ok, Expected}, R1);
                            {raw, {ok, R1}} ->
                                ?assertEqual({ok, Expected}, openai_response:parse(R1));
                            {body, {ok, R1}} ->
                                ?assertEqual({ok, Expected}, openai_body:parse(R1)),
                                ok = openai_body:release(R1)
                        end
                    end)
                end,
                [normal, raw, body]
            )
        end,
        [
            {<<"null">>, <<"application/json">>},
            {<<"42">>, <<"application/json">>},
            {<<"hello">>, <<"text/plain">>}
        ]
    ).

nonfinite(_) ->
    Bits = <<16#7fc00000:32/native, 16#7f800000:32/native, 16#ff800000:32/native>>,
    Data = #{
        <<"data">> => [
            #{
                <<"embedding">> => base64:encode(Bits),
                <<"index">> => 0,
                <<"object">> => <<"embedding">>
            }
        ],
        <<"model">> => <<"fixture">>,
        <<"object">> => <<"list">>,
        <<"usage">> => #{<<"prompt_tokens">> => 1, <<"total_tokens">> => 1}
    },
    with(#{<<"/v1/embeddings">> => [step(iolist_to_binary(json:encode(Data)))]}, fun(C) ->
        {ok, Raw} = openai_embeddings:create(C, embedding_params(), #{
            response_mode => {raw, embedding_response}
        }),
        _ = observed(),
        {ok, R} = openai_response:parse(Raw),
        lists:foreach(
            fun(O) ->
                [#{<<"embedding">> := V}] = maps:get(<<"data">>, openai_response:to_map(R, O)),
                ?assertEqual([json_nan, json_positive_infinity, json_negative_infinity], V)
            end,
            [#{}, #{mode => native}, #{mode => json}]
        ),
        [#{<<"embedding">> := V}] = maps:get(<<"data">>, json:decode(openai_response:to_json(R))),
        ?assertEqual([null, null, null], V),
        ?assertMatch(
            {error, #{kind := unsupported_option}},
            openai_response:to_map(R, removed_options())
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_embeddings:create(C, (embedding_params())#{
                input => binary_to_existing_atom(json:decode(<<"\"json_nan\"">>))
            })
        )
    end).

binary_decode(_) ->
    Bytes = <<0, 255, 1, 10>>,
    Entity = zlib:gzip(Bytes),
    S = #{
        response => #{
            status => 200, headers => #{<<"content-encoding">> => <<"gzip">>}, body => Entity
        }
    },
    lists:foreach(
        fun(Kind) ->
            with(#{<<"/v1/files/file-fixture/content">> => [S]}, fun(C) ->
                {ok, R} = openai_files:content(C, <<"file-fixture">>, opts(Kind, binary)),
                _ = observed(),
                case Kind of
                    normal ->
                        ?assertEqual(Bytes, R);
                    raw ->
                        ?assertEqual(Entity, openai_response:body(R)),
                        ?assertEqual({ok, Bytes}, openai_response:parse(R));
                    body ->
                        ?assertEqual({ok, Bytes}, openai_body:parse(R)),
                        ?assertEqual({ok, Bytes}, openai_body:read(R)),
                        ok = openai_body:release(R)
                end
            end)
        end,
        [normal, raw, body]
    ).

pagination(Config) ->
    F = file_obj(Config),
    A = F#{<<"id">> => <<"file-a">>},
    B = F#{<<"id">> => <<"file-b">>},
    Pages = [
        step(iolist_to_binary(json:encode(#{<<"data">> => [A], <<"has_more">> => true}))),
        step(iolist_to_binary(json:encode(#{<<"data">> => [B], <<"has_more">> => false})))
    ],
    with(#{<<"/v1/files">> => Pages}, fun(C) ->
        {ok, P} = openai_files:list(C, #{limit => 1, purpose => <<"batch">>}, #{
            extra_query => #{<<"custom">> => <<"yes">>}
        }),
        _ = observed(),
        ?assertEqual(true, openai_page:has_next_page(P)),
        receive
            {fixture_request, _, _} -> error(prefetch)
        after 0 -> ok
        end,
        {ok, N} = openai_page:get_next_page(P),
        Info = observed(),
        ?assertNotEqual(nomatch, binary:match(maps:get(query, Info), <<"after=file-a">>)),
        ?assertNotEqual(nomatch, binary:match(maps:get(query, Info), <<"custom=yes">>)),
        ?assertEqual(false, openai_page:has_next_page(N)),
        ?assertEqual(openai_page:to_map(N), openai_page:to_map(N, #{mode => native})),
        ?assertMatch(
            {error, #{kind := unsupported_option}}, openai_page:to_map(N, removed_options())
        )
    end).

polling(Config) ->
    lists:foreach(
        fun(Status) ->
            B = iolist_to_binary(json:encode((file_obj(Config))#{<<"status">> => Status})),
            with(#{<<"/v1/files/file-fixture">> => [step(B)]}, fun(C) ->
                {ok, _} = openai_files:wait_for_processing(C, <<"file-fixture">>, #{
                    max_wait_ms => 0
                }),
                _ = observed()
            end)
        end,
        [<<"processed">>, <<"error">>, <<"deleted">>]
    ),
    Uploaded = iolist_to_binary(json:encode((file_obj(Config))#{<<"status">> => <<"uploaded">>})),
    %% This is the configured polling timer, not an artificial test sleep.
    %% A terminal second GET still precedes the max_wait=0 timeout check.
    with(#{<<"/v1/files/file-fixture">> => [step(Uploaded), step(read(Config, "file.json"))]}, fun(
        C
    ) ->
        ?assertMatch(
            {error, #{kind := timeout, phase := file_processing}},
            openai_files:wait_for_processing(C, <<"file-fixture">>, #{
                poll_interval_ms => 1, max_wait_ms => 0
            })
        ),
        _ = observed(),
        _ = observed()
    end),
    with(#{<<"/v1/files/file-fixture">> => [step(Uploaded), step(read(Config, "file.json"))]}, fun(
        C
    ) ->
        {ok, _} = openai_files:wait_for_processing(C, <<"file-fixture">>, #{poll_interval_ms => 0}),
        _ = observed(),
        _ = observed()
    end),
    with(
        #{
            <<"/v1/files/file-fixture">> => [
                step(Uploaded), step(<<"{\"error\":{\"message\":\"failure\"}}">>, 500)
            ]
        },
        fun(C) ->
            ?assertMatch(
                {error, #{status := 500}},
                openai_files:wait_for_processing(C, <<"file-fixture">>, #{
                    poll_interval_ms => 0, max_wait_ms => 0
                })
            ),
            _ = observed(),
            _ = observed()
        end
    ).

poll_close(Config) ->
    B = iolist_to_binary(json:encode((file_obj(Config))#{<<"status">> => <<"uploaded">>})),
    Parent = self(),
    with(#{<<"/v1/files/file-fixture">> => [step(B)]}, fun(C) ->
        {P, M} = spawn_monitor(fun() ->
            Parent ! {polled, openai_files:wait_for_processing(C, <<"file-fixture">>)}
        end),
        _ = observed(),
        ok = openai:close(C),
        receive
            {polled, {error, #{kind := closed}}} -> ok
        after 4000 -> error(poll_not_cancelled)
        end,
        down(P, M)
    end).

retries(Config) ->
    Count = atomics:new(1, []),
    Key = fun() ->
        atomics:add(Count, 1, 1),
        <<"fake">>
    end,
    with(
        #{
            <<"/v1/embeddings">> => [
                step(<<"{\"error\":{\"message\":\"retry\"}}">>, 500),
                step(read(Config, "embedding.json"))
            ]
        },
        #{api_key => Key},
        fun(C) ->
            {ok, _} = openai_embeddings:create(C, embedding_params(), #{max_retries => 1}),
            A = observed(),
            B = observed(),
            ?assertEqual(maps:get(body, A), maps:get(body, B)),
            ?assertEqual(2, atomics:get(Count, 1)),
            ?assertMatch(
                {error, #{kind := timeout, phase := total}},
                openai_embeddings:create(C, embedding_params(), #{total_timeout_ms => 0})
            )
        end
    ).

native_serialization(_) ->
    Data = #{
        <<"id">> => <<"chat-fixture">>,
        <<"choices">> => [
            #{
                <<"index">> => 0,
                <<"finish_reason">> => <<"stop">>,
                <<"message">> => #{
                    <<"role">> => <<"assistant">>,
                    <<"content">> => null,
                    <<"tool_calls">> => [
                        #{
                            <<"id">> => <<"call-fixture">>,
                            <<"type">> => <<"function">>,
                            <<"function">> => #{
                                <<"name">> => <<"f">>,
                                <<"arguments">> => <<"{}">>,
                                <<"parsed_arguments">> => #{
                                    <<"n">> => json_nan, <<"v">> => json_positive_infinity
                                }
                            }
                        }
                    ]
                }
            }
        ],
        <<"extra">> => null
    },
    {ok, R} = openai_response:construct(Data, parsed_chat_completion),
    Default = openai_response:to_map(R),
    ?assertEqual(Default, openai_response:to_map(R, #{mode => native})),
    ?assertMatch(
        {error, #{kind := unsupported_option}}, openai_response:to_map(R, removed_options())
    ),
    ?assertMatch(
        {error, #{kind := unsupported_option}},
        openai_response:to_json(R, removed_options())
    ),
    JSON = openai_response:to_map(R, #{mode => json}),
    ?assertEqual(JSON, json:decode(openai_response:to_json(R))),
    ?assertNotEqual(Default, JSON),
    ?assert(maps:is_key(<<"extra">>, Default)),
    ?assertNot(
        maps:is_key(<<"extra">>, openai_response:to_map(R, #{mode => native, exclude_null => true}))
    ).

body_limits(_) ->
    with(#{<<"/v1/files/file-fixture/content">> => [step(<<"12345">>)]}, fun(C) ->
        {ok, B} = openai_files:content(C, <<"file-fixture">>, #{
            response_mode => {body, binary}, body_limits => #{decoded_bytes => 2}
        }),
        _ = observed(),
        ?assertMatch({error, #{kind := body_too_large}}, openai_body:read(B)),
        ok = openai_body:release(B)
    end).

%% Invalid selector comes from external input, outside the valid options type.
removed_options() ->
    maps:from_list([
        {binary_to_atom(K), binary_to_atom(V)}
     || {K, V} <-
            maps:to_list(json:decode(<<"{\"mode\":\"python\"}">>))
    ]).

model_edges(Config) ->
    lists:foreach(
        fun(
            #{
                <<"mode">> := Mode,
                <<"data">> := Data,
                <<"options">> := Opts,
                <<"expected">> := Expected,
                <<"json">> := JSON,
                <<"encoded">> := Encoded
            }
        ) ->
            {ok, R} = openai_response:construct(Data, binary_to_existing_atom(Mode)),
            Options = maps:from_list([
                {reference_option(K), V}
             || {K, V} <- maps:to_list(Opts)
            ]),
            ?assertEqual(Expected, openai_response:to_map(R, Options#{mode => native})),
            ?assertEqual(JSON, openai_response:to_map(R, Options#{mode => json})),
            ?assertEqual(Encoded, json:decode(openai_response:to_json(R, Options)))
        end,
        json(Config, "model-edges.json")
    ).

%% External pinned fixture names stay unchanged; translate only the selector.
reference_option(<<"exclude_none">>) ->
    exclude_null;
reference_option(K) ->
    binary_to_existing_atom(K).
