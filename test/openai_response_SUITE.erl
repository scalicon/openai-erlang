%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_response_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, reachable_model_graph/1]).
-export([
    presence/1,
    aliases/1,
    exclusions/1,
    nested_models/1,
    unsupported/1,
    invalid_options/1,
    output_text/1,
    modes/1,
    buffered_vectors/1,
    metadata/1,
    captured_lifecycle/1,
    controlled_response/1
]).

suite() ->
    [{timetrap, {seconds, 20}}].

all() ->
    [
        reachable_model_graph,
        presence,
        aliases,
        exclusions,
        nested_models,
        unsupported,
        invalid_options,
        output_text,
        modes,
        buffered_vectors,
        metadata,
        captured_lifecycle,
        controlled_response
    ].

presence(_) ->
    Data = (sample())#{
        <<"user">> => null,
        <<"future">> => #{<<"null">> => null},
        <<"unicode">> => <<"東京 🙂"/utf8>>
    },
    R = model(Data),
    ?assertEqual(Data, openai_response:to_map(R)),
    ?assertEqual(error, maps:find(<<"temperature">>, openai_response:to_map(R))),
    WithDefaults = openai_response:to_map(R, #{exclude_unset => false}),
    ?assertEqual(null, maps:get(<<"temperature">>, WithDefaults)),
    ?assertNot(maps:is_key(<<"absent_required">>, WithDefaults)),
    ?assertEqual(Data, json:decode(openai_response:to_json(R))),
    ?assertEqual(Data, json:decode(openai_response:to_json(R, #{indent => compact}))),
    ?assertEqual(Data, json:decode(openai_response:to_json(R, #{indent => 0}))),
    ?assertNotEqual(nomatch, binary:match(openai_response:to_json(R), <<"\n">>)).

aliases(_) ->
    Schema = #{<<"type">> => <<"object">>, <<"properties">> => #{<<"null">> => null}},
    Format = #{<<"type">> => <<"json_schema">>, <<"name">> => <<"sample">>, <<"schema">> => Schema},
    R = model((sample())#{<<"text">> => #{<<"format">> => Format}}),
    Renamed = openai_response:to_map(R, #{use_api_names => false}),
    F = maps:get(<<"format">>, maps:get(<<"text">>, Renamed)),
    ?assertEqual(Schema, maps:get(<<"schema_">>, F)),
    ?assertNot(maps:is_key(<<"schema">>, F)),
    ?assertEqual(openai_response:to_map(R), json:decode(openai_response:to_json(R))),
    %% Pinned Response model: wire alias first; extras override after name selection.
    Base = #{<<"type">> => <<"json_schema">>, <<"name">> => <<"fake">>, <<"future">> => 7},
    Wire = #{<<"wire">> => true},
    Extra = #{<<"name">> => true},
    lists:foreach(
        fun({Input, API, Model}) ->
            Value = model((sample())#{<<"text">> => #{<<"format">> => maps:merge(Base, Input)}}),
            lists:foreach(
                fun({UseAPI, Expected}) ->
                    Options = #{use_api_names => UseAPI},
                    Map = openai_response:to_map(Value, Options),
                    ExpectedFormat = maps:merge(Base, Expected),
                    ?assertEqual(ExpectedFormat, maps:get(<<"format">>, maps:get(<<"text">>, Map))),
                    ?assertEqual(Map, json:decode(openai_response:to_json(Value, Options)))
                end,
                [{true, API}, {false, Model}]
            )
        end,
        [
            {#{<<"schema">> => Wire}, #{<<"schema">> => Wire}, #{<<"schema_">> => Wire}},
            {#{<<"schema_">> => Extra}, #{<<"schema_">> => Extra}, #{}},
            {
                #{<<"schema">> => Wire, <<"schema_">> => Extra},
                #{<<"schema">> => Wire, <<"schema_">> => Extra},
                #{<<"schema_">> => Extra}
            },
            {
                #{<<"schema">> => Wire, <<"schema_">> => null},
                #{<<"schema">> => Wire, <<"schema_">> => null},
                #{<<"schema_">> => null}
            }
        ]
    ),
    NullExtra = model((sample())#{
        <<"text">> => #{
            <<"format">> =>
                maps:merge(Base, #{<<"schema">> => Wire, <<"schema_">> => null})
        }
    }),
    lists:foreach(
        fun({UseAPI, Key}) ->
            Options = #{use_api_names => UseAPI, exclude_null => true},
            Map = openai_response:to_map(NullExtra, Options),
            ?assertEqual(
                Base#{Key => Wire}, maps:get(<<"format">>, maps:get(<<"text">>, Map))
            ),
            ?assertEqual(Map, json:decode(openai_response:to_json(NullExtra, Options)))
        end,
        [{true, <<"schema">>}, {false, <<"schema_">>}]
    ).

exclusions(_) ->
    Data = (sample())#{
        <<"user">> => null,
        <<"extra_null">> => null,
        <<"metadata">> => #{<<"retained">> => null},
        <<"future">> => [null, #{<<"x">> => null}]
    },
    R = model(Data),
    NoNull = openai_response:to_map(R, #{exclude_null => true}),
    ?assertNot(maps:is_key(<<"user">>, NoNull)),
    ?assertNot(maps:is_key(<<"extra_null">>, NoNull)),
    ?assertEqual(#{<<"retained">> => null}, maps:get(<<"metadata">>, NoNull)),
    ?assertEqual([null, #{<<"x">> => null}], maps:get(<<"future">>, NoNull)),
    NoDefaults = openai_response:to_map(R, #{exclude_defaults => true}),
    ?assertNot(maps:is_key(<<"user">>, NoDefaults)),
    ?assert(maps:is_key(<<"extra_null">>, NoDefaults)),
    All = openai_response:to_map(R, #{exclude_unset => false, exclude_null => true}),
    ?assertNot(maps:is_key(<<"temperature">>, All)).

nested_models(_) ->
    Output = #{
        <<"type">> => <<"message">>,
        <<"id">> => <<"msg_local">>,
        <<"role">> => <<"assistant">>,
        <<"status">> => <<"completed">>,
        <<"content">> => [
            #{
                <<"type">> => <<"output_text">>,
                <<"text">> => <<"hi">>,
                <<"annotations">> => []
            },
            #{<<"type">> => <<"refusal">>, <<"refusal">> => <<"no">>}
        ]
    },
    R = model((sample())#{<<"output">> => [Output]}),
    [M] = maps:get(<<"output">>, openai_response:to_map(R, #{exclude_unset => false})),
    ?assertEqual(null, maps:get(<<"phase">>, M)),
    [Text, Refusal] = maps:get(<<"content">>, M),
    ?assertEqual(null, maps:get(<<"logprobs">>, Text)),
    ?assertEqual(#{<<"type">> => <<"refusal">>, <<"refusal">> => <<"no">>}, Refusal),
    lists:foreach(
        fun(Type) ->
            Value = model((sample())#{<<"text">> => #{<<"format">> => #{<<"type">> => Type}}}),
            WithDefaults = openai_response:to_map(Value, #{exclude_unset => false}),
            ?assertEqual(null, maps:get(<<"verbosity">>, maps:get(<<"text">>, WithDefaults)))
        end,
        [<<"text">>, <<"json_object">>]
    ),
    Unknown = (sample())#{<<"output">> => [#{<<"type">> => <<"future_type">>, <<"extra">> => 1}]},
    ?assertEqual(Unknown, openai_response:to_map(model(Unknown))),
    ?assertMatch(
        #{<<"output">> := [#{<<"type">> := <<"future_type">>, <<"extra">> := 1}]},
        openai_response:to_map(model(Unknown), #{exclude_null => true})
    ).

unsupported(_) ->
    R = model(sample()),
    lists:foreach(
        fun(Options) ->
            ?assertMatch({error, _}, openai_response:to_map(R, Options))
        end,
        [#{mode => python}, #{warnings => false}, #{indent => 2}, #{exclude_null => null}]
    ),
    lists:foreach(
        fun(Options) ->
            ?assertMatch({error, _}, openai_response:to_json(R, Options))
        end,
        [#{indent => -1}, #{indent => null}, #{exclude => []}]
    ),
    Opaque = model((sample())#{<<"tool_usage">> => #{<<"future_tool">> => 1}}),
    ?assertMatch(#{<<"tool_usage">> := _}, openai_response:to_map(Opaque)),
    ?assertMatch(
        #{
            <<"tool_usage">> := #{
                <<"future_tool">> := 1,
                <<"image_gen">> := null,
                <<"web_search">> := null
            }
        },
        openai_response:to_map(Opaque, #{exclude_unset => false})
    ),
    ?assertMatch({error, #{kind := invalid_argument}}, openai_response:parse(R)).

invalid_options(_) ->
    R = model(sample()),
    lists:foreach(
        fun(Json) ->
            %% Exercise untyped external configuration at the runtime boundary.
            Options = json:decode(Json),
            ?assertMatch({error, #{kind := invalid_argument}}, openai_response:to_map(R, Options)),
            ?assertMatch({error, #{kind := invalid_argument}}, openai_response:to_json(R, Options))
        end,
        [<<"[]">>, <<"null">>, <<"\"binary\"">>, <<"42">>]
    ).

output_text(_) ->
    Text = fun(V) ->
        #{<<"type">> => <<"output_text">>, <<"text">> => V, <<"annotations">> => []}
    end,
    Message = fun(C) ->
        #{<<"type">> => <<"message">>, <<"content">> => C}
    end,
    Data = (sample())#{
        <<"text">> => #{<<"unrelated">> => <<"not output">>},
        <<"output">> => [
            #{<<"type">> => <<"function_call">>, <<"text">> => <<"ignore">>},
            Message([
                Text(<<"hello ">>),
                #{<<"type">> => <<"refusal">>, <<"refusal">> => <<"ignore">>},
                Text(null)
            ]),
            Message([Text(<<"世界"/utf8>>)])
        ]
    },
    ?assertEqual(<<"hello 世界"/utf8>>, openai_response:output_text(model(Data))),
    ?assertEqual(<<>>, openai_response:output_text(model(sample()))),
    ?assertMatch(
        {error, #{kind := invalid_response}},
        openai_response:output_text(model((sample())#{<<"output">> => [Message([Text(42)])]}))
    ),
    lists:foreach(
        fun(Bad) ->
            ?assertMatch(
                {error, #{kind := invalid_response}},
                openai_response:output_text(model((sample())#{<<"output">> => [Bad]}))
            )
        end,
        [
            #{<<"type">> => <<"message">>},
            Message([#{<<"type">> => <<"output_text">>}]),
            Message([42]),
            Message(null)
        ]
    ).

modes(_) ->
    lists:foreach(
        fun(Data) ->
            Http = http(iolist_to_binary(json:encode(Data))),
            {ok, Data} = openai_response:from_http(Http, json),
            {ok, Raw} = openai_response:from_http(Http, {raw, json}),
            ?assertEqual({ok, Data}, openai_response:parse(Raw)),
            ?assertMatch({error, _}, openai_response:to_map(Raw))
        end,
        [[1, null], null, 1, true, <<"text">>]
    ),
    {ok, Binary} = openai_response:from_http(http(<<0, 255, 1>>), binary),
    ?assertEqual(<<0, 255, 1>>, openai_response:body(Binary)),
    ?assertEqual(200, maps:get(status, openai_response:metadata(Binary))),
    ?assertMatch({error, #{kind := invalid_argument}}, openai_response:to_map(Binary)),
    ?assertEqual({ok, <<16#fffd/utf8>>}, openai_response:from_http(http(<<255>>), text)),
    {ok, Text} = openai_response:from_http(http(<<"hello">>), text),
    ?assertEqual(<<"hello">>, Text),
    lists:foreach(
        fun(Bytes) ->
            {ok, Raw} = openai_response:from_http(http(Bytes), {raw, responses}),
            ?assertEqual(Bytes, openai_response:body(Raw)),
            ?assertMatch(
                {error, #{kind := invalid_response, status := 200, raw_body := Bytes}},
                openai_response:parse(Raw)
            )
        end,
        [<<>>, <<"not json">>]
    ),
    ?assertEqual({ok, []}, openai_response:from_http(http(<<"[]">>), responses)).

metadata(_) ->
    Data = (sample())#{
        <<"_request_id">> => <<"api data">>,
        <<"future">> => #{<<"id">> => <<"nested">>}
    },
    Http = (http(iolist_to_binary(json:encode(Data))))#{
        headers := [
            {<<"X-Request-ID">>, <<"one">>},
            {<<"x-request-id">>, <<"two">>},
            {<<"X-Test">>, <<"value">>}
        ]
    },
    {ok, Raw} = openai_response:from_http(Http, {raw, responses}),
    {ok, R} = openai_response:parse(Raw),
    ?assertEqual(<<"one, two">>, openai_response:request_id(R)),
    ?assertEqual(maps:get(headers, Http), maps:get(headers, openai_response:metadata(R))),
    ?assertEqual(Data, openai_response:to_map(R)),
    ?assertEqual(Data, json:decode(openai_response:to_json(R))),
    ?assertEqual(undefined, openai_response:request_id(model(sample()))).

captured_lifecycle(_) ->
    with_server(#{data_dir => data_dir()}, fun(C) ->
        {ok, Http} = request(C, <<"/models">>),
        {ok, Bytes} = file:read_file(filename:join(data_dir(), "success.body.json")),
        ?assertEqual(Bytes, maps:get(body, Http)),
        %% The models capture is generic JSON, not a Responses schema sample.
        {ok, Data} = openai_response:from_http(Http, json),
        ?assertEqual(json:decode(Bytes), Data),
        {ok, Raw} = openai_response:from_http(Http, {raw, json}),
        Id = openai_response:request_id(Raw),
        ok = openai:close(C),
        ok = application:stop(openai),
        ?assertEqual(Bytes, openai_response:body(Raw)),
        ?assertEqual(Id, openai_response:request_id(Raw)),
        ?assertEqual({ok, Data}, openai_response:parse(Raw))
    end).

controlled_response(_) ->
    Bytes = iolist_to_binary(json:encode(sample())),
    Routes = #{
        <<"/v1/response">> => [
            #{
                response => #{
                    status => 200,
                    headers => #{<<"x-request-id">> => <<"fake-response-id">>},
                    body => Bytes
                }
            }
        ]
    },
    with_server(#{routes => Routes}, fun(C) ->
        {ok, Http} = request(C, <<"/response">>),
        {ok, R} = openai_response:from_http(Http, responses),
        ok = openai:close(C),
        ?assertEqual(sample(), openai_response:to_map(R)),
        ?assertEqual(<<"fake-response-id">>, openai_response:request_id(R)),
        ?assertEqual(<<>>, openai_response:output_text(R))
    end).

sample() ->
    #{
        <<"id">> => <<"resp_local_sample">>,
        <<"created_at">> => 1.0,
        <<"model">> => <<"fake-model">>,
        <<"object">> => <<"response">>,
        <<"parallel_tool_calls">> => true,
        <<"tool_choice">> => <<"auto">>,
        <<"tools">> => [],
        <<"output">> => []
    }.

http(Bytes) ->
    #{status => 200, headers => [{<<"content-type">>, <<"application/json">>}], body => Bytes}.

buffered_vectors(Config) ->
    lists:foreach(
        fun(Name) ->
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                openai_response:from_http(
                    #{
                        status => 200,
                        headers => [{<<"content-type">>, <<"text/plain; charset=", Name/binary>>}],
                        body => <<233>>
                    },
                    text
                )
            ),
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                openai_response:from_http(
                    #{
                        status => 200,
                        headers => [{<<"content-type">>, <<"text/plain; charset=", Name/binary>>}],
                        body => <<>>
                    },
                    text
                )
            )
        end,
        [<<"rot_13">>, <<"base64_codec">>, <<"shift_jis">>]
    ),
    {ok, Saved} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "buffered-vectors.json")
    ),
    #{<<"responses">> := Cases} = json:decode(Saved),
    lists:foreach(
        fun(V) ->
            Bytes = base64:decode(maps:get(<<"body">>, V)),
            Headers = maps:to_list(maps:get(<<"headers">>, V)),
            Mode =
                case maps:get(<<"mode">>, V) of
                    <<"responses">> -> responses;
                    <<"text">> -> text;
                    <<"json">> -> json
                end,
            Http = #{status => 200, headers => Headers, body => Bytes},
            Actual = openai_response:from_http(Http, Mode),
            Unsupported = maps:get(<<"erlang_error">>, V, null) =:= <<"unsupported_option">>,
            case {Unsupported, maps:find(<<"exception">>, V)} of
                {true, _} ->
                    ?assertMatch({error, #{kind := unsupported_option}}, Actual);
                {false, {ok, _}} ->
                    ?assertMatch({error, #{kind := invalid_response}}, Actual);
                {false, error} ->
                    {ok, Value} = Actual,
                    Expected = maps:get(<<"value">>, V),
                    Data =
                        case {Mode, is_map(Value)} of
                            {json, _} -> Value;
                            {_, true} -> openai_response:to_map(Value);
                            _ -> Value
                        end,
                    ?assertEqual(Expected, Data)
            end,
            {ok, Raw} = openai_response:from_http(Http, {raw, Mode}),
            ?assertEqual(Bytes, openai_response:body(Raw)),
            ?assertEqual(Headers, maps:get(headers, openai_response:metadata(Raw))),
            ?assertEqual(Actual, openai_response:parse(Raw)),
            ?assertEqual(Actual, openai_response:parse(Raw))
        end,
        Cases
    ).

model(Data) ->
    {ok, R} = openai_response:from_http(http(iolist_to_binary(json:encode(Data))), responses),
    R.

data_dir() ->
    filename:join(filename:dirname(code:which(?MODULE)), "openai_http_SUITE_data").

request(C, Path) ->
    openai_http:request(C, #{ref => make_ref(), method => get, path => Path}, #{}).

with_server(Options, Fun) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    F = openai_https_fixture:start(Options),
    try
        {ok, C} = openai:new(#{
            api_key => <<"fake-test-key">>,
            base_url => <<(maps:get(url, F))/binary, "v1">>,
            trust_env => false,
            tls => #{cacerts => maps:get(cacerts, F)}
        }),
        try
            Fun(C)
        after
            ok = openai:close(C)
        end,
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai_https_fixture:stop(F),
        _ = application:stop(openai)
    end.

-doc "All reachable ordinary Response/CompactedResponse/count models match pinned API serialization for missing/null/extra fields, unions, alias/default/null options; no network or live inference.".
reachable_model_graph(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "reachable-models.json")
    ),
    Mismatches = lists:flatmap(
        fun(
            #{
                <<"model">> := Model,
                <<"mode">> := Name,
                <<"variant">> := Variant,
                <<"input">> := Input,
                <<"expected">> := Expected
            }
        ) ->
            Mode =
                case Name of
                    <<"responses">> -> responses;
                    <<"compaction">> -> compaction;
                    <<"input_token_count">> -> input_token_count
                end,
            {ok, Response} = openai_response:from_http(
                #{
                    status => 200,
                    headers => [{<<"content-type">>, <<"application/json">>}],
                    body => iolist_to_binary(json:encode(Input))
                },
                Mode
            ),
            lists:flatmap(
                fun(#{<<"options">> := Options0, <<"value">> := Value}) ->
                    Options = maps:from_list([
                        {binary_to_existing_atom(Key), Setting}
                     || {Key, Setting} <- maps:to_list(Options0)
                    ]),
                    Actual = openai_response:to_json(Response, Options#{indent => compact}),
                    Difference =
                        case is_binary(Actual) of
                            true -> model_difference(Value, json:decode(Actual), []);
                            false -> {serialization_error, Actual}
                        end,
                    case Difference of
                        equal -> [];
                        _ -> [{Model, Variant, Options, Difference}]
                    end
                end,
                Expected
            )
        end,
        json:decode(Bytes)
    ),
    case Mismatches of
        [] ->
            ok;
        _ ->
            ok = file:write_file(
                filename:join(proplists:get_value(priv_dir, Config), "model-mismatches.term"),
                io_lib:format("~p.~n", [Mismatches])
            ),
            error({model_projection_mismatches, length(Mismatches), lists:sublist(Mismatches, 10)})
    end.

model_difference(Expected, Actual, _) when Expected == Actual -> equal;
model_difference(Expected, Actual, Path) when is_map(Expected), is_map(Actual) ->
    Keys = lists:usort(maps:keys(Expected) ++ maps:keys(Actual)),
    model_first_difference([
        {maps:find(Key, Expected), maps:find(Key, Actual), Path ++ [Key]}
     || Key <- Keys
    ]);
model_difference(Expected, Actual, Path) when
    is_list(Expected), is_list(Actual), length(Expected) =:= length(Actual)
->
    model_first_difference([
        {{ok, Left}, {ok, Right}, Path ++ [Index]}
     || {{Left, Right}, Index} <- lists:zip(
            lists:zip(Expected, Actual), lists:seq(0, length(Expected) - 1)
        )
    ]);
model_difference(Expected, Actual, Path) ->
    {Path, Expected, Actual}.

model_first_difference([]) ->
    equal;
model_first_difference([{{ok, Expected}, {ok, Actual}, Path} | Rest]) ->
    case model_difference(Expected, Actual, Path) of
        equal -> model_first_difference(Rest);
        Difference -> Difference
    end;
model_first_difference([{Expected, Actual, Path} | _]) ->
    {Path, Expected, Actual}.
