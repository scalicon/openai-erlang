%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_public_helpers_SUITE).

-moduledoc "Public pure query, buffered Response and explicit schema/tool-builder contracts. Pinned offline vectors and fake descriptors are local data, not cloud or native-backend evidence.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([query_formats/1, buffered_reads/1, tool_descriptors/1, query_reference/1]).

-export([schema_pointer_segments/1]).
-export([encoding_accessors/1, computed_properties/1, stream_computed/1]).

all() ->
    [
        encoding_accessors,
        stream_computed,
        computed_properties,
        schema_pointer_segments,
        query_formats,
        buffered_reads,
        tool_descriptors,
        query_reference
    ].

suite() ->
    [{timetrap, {seconds, 60}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "Public structured SSE properties retain typed native values but serialize the original API fields; repeated final access never reruns parsing, and metadata, neighbor HTTP and cleanup remain valid.".
stream_computed(_) ->
    Part = #{
        <<"type">> => <<"output_text">>,
        <<"text">> => <<"{\"answer\":42}">>,
        <<"annotations">> => [],
        <<"parsed">> => <<"ordinary service field">>
    },
    Message = #{
        <<"type">> => <<"message">>,
        <<"id">> => <<"message_stream">>,
        <<"role">> => <<"assistant">>,
        <<"status">> => <<"completed">>,
        <<"content">> => [Part]
    },
    Data = #{
        <<"id">> => <<"resp_stream">>, <<"status">> => <<"completed">>, <<"output">> => [Message]
    },
    Events = [
        #{
            <<"type">> => <<"response.created">>,
            <<"sequence_number">> => 0,
            <<"response">> => Data#{<<"output">> := [], <<"status">> := <<"in_progress">>}
        },
        #{
            <<"type">> => <<"response.completed">>,
            <<"sequence_number">> => 1,
            <<"response">> => Data
        }
    ],
    Wire = iolist_to_binary([
        [<<"event: ">>, maps:get(<<"type">>, Event), <<"\ndata: ">>, json:encode(Event), <<"\n\n">>]
     || Event <- Events
    ]),
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/responses">> => [
                #{
                    response => #{
                        status => 200,
                        headers => #{
                            <<"content-type">> => <<"text/event-stream">>,
                            <<"x-request-id">> => <<"req_computed_stream">>
                        },
                        body => Wire
                    }
                }
            ],
            <<"/v1/neighbor">> => [
                #{response => #{status => 200, headers => #{}, body => <<"OK">>}}
            ]
        }
    }),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    Tag = make_ref(),
    put(Tag, 0),
    Descriptor = #{
        name => <<"answer">>,
        schema => #{},
        parse => fun(Bytes) ->
            put(Tag, get(Tag) + 1),
            {ok, json:decode(Bytes)}
        end
    },
    try
        {ok, Stream} = openai_responses:stream(
            Client, #{model => <<"fixture">>, input => <<"hello">>, text_format => Descriptor}, #{}
        ),
        try
            {ok, Response} = openai_responses_stream:get_final_response(Stream),
            ?assertEqual({ok, #{<<"answer">> => 42}}, openai_response:output_parsed(Response)),
            ?assertEqual(Data, json:decode(openai_response:to_json(Response))),
            {ok, Repeated} = openai_responses_stream:get_final_response(Stream),
            ?assertEqual({ok, #{<<"answer">> => 42}}, openai_response:output_parsed(Repeated)),
            ?assertEqual(1, get(Tag)),
            #{request_id := <<"req_computed_stream">>} = openai_response:metadata(Response),
            ok = openai_stream:close(Stream),
            ?assertEqual(Data, json:decode(openai_response:to_json(Response))),
            ?assertMatch({ok, _}, openai:get(Client, <<"/neighbor">>, #{response_mode => binary})),
            ok = openai_https_fixture:assert_complete(Fixture)
        after
            ok = openai_stream:close(Stream)
        end
    after
        erase(Tag),
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "Pinned charset/effective encoding metadata through public normal/raw/Body requests does not consume a lazy Body, change bytes or metadata; repeated parse and neighbor cleanup remain valid.".
encoding_accessors(Config) ->
    {ok, ReferenceBytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "encoding-reference.json")
    ),
    Reference = json:decode(ReferenceBytes),
    lists:foreach(
        fun(Row) ->
            Type = maps:get(<<"content_type">>, Row),
            Headers =
                case Type of
                    null -> #{};
                    _ -> #{<<"content-type">> => Type}
                end,
            Step = #{
                response => #{
                    status => 200,
                    headers => Headers#{<<"x-request-id">> => <<"req_encoding">>},
                    body => <<"{}">>
                }
            },
            Fixture = openai_https_fixture:start(#{
                routes => #{
                    <<"/v1/probe">> => [Step, Step, Step],
                    <<"/v1/neighbor">> => [
                        #{response => #{status => 200, headers => #{}, body => <<"OK">>}}
                    ]
                }
            }),
            {ok, Client} = openai:new(#{
                api_key => <<"fake">>,
                trust_env => false,
                max_retries => 0,
                base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                tls => #{cacerts => maps:get(cacerts, Fixture)}
            }),
            try
                lists:foreach(
                    fun(Mode) ->
                        {ok, Value} = openai:request(
                            Client, #{method => get, path => <<"/probe">>}, #{response_mode => Mode}
                        ),
                        case Mode of
                            {body, binary} ->
                                Before = openai_body:content(Value),
                                ?assertEqual(
                                    {ok, maps:get(<<"encoding">>, Row)}, openai_body:encoding(Value)
                                ),
                                ?assertEqual(
                                    {ok, maps:get(<<"charset_encoding">>, Row)},
                                    openai_body:charset_encoding(Value)
                                ),
                                ?assertEqual(Before, openai_body:content(Value)),
                                ?assertEqual({ok, <<"{}">>}, openai_body:read(Value)),
                                {ok, Parsed} = openai_body:parse(Value),
                                ?assertEqual({ok, Parsed}, openai_body:parse(Value)),
                                ?assertEqual(
                                    {ok, maps:get(<<"encoding">>, Row)},
                                    openai_response:encoding(Parsed)
                                ),
                                ok = openai_body:release(Value);
                            _ ->
                                Before = openai_response:metadata(Value),
                                ?assertEqual(
                                    {ok, maps:get(<<"encoding">>, Row)},
                                    openai_response:encoding(Value)
                                ),
                                ?assertEqual(
                                    {ok, maps:get(<<"charset_encoding">>, Row)},
                                    openai_response:charset_encoding(Value)
                                ),
                                ?assertEqual(Before, openai_response:metadata(Value)),
                                ?assertEqual(<<"{}">>, openai_response:body(Value))
                        end
                    end,
                    [binary, {raw, binary}, {body, binary}]
                ),
                ?assertMatch(
                    {ok, _}, openai:get(Client, <<"/neighbor">>, #{response_mode => binary})
                ),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai:close(Client),
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        maps:get(<<"headers">>, Reference)
    ).

-doc "All four pinned computed properties retain output order/truthiness and standalone message semantics; parser-derived values are excluded from API serialization while ordinary JSON keys survive in normal/raw/Body, repeated parse and immutable results after close.".
computed_properties(_) ->
    Values = [false, 0, <<>>, [], #{}, null, #{<<"n">> => 0}, #{<<"n">> => 1}],
    Message = #{
        <<"type">> => <<"message">>,
        <<"role">> => <<"assistant">>,
        <<"content">> => [
            #{
                <<"type">> => <<"output_text">>,
                <<"text">> => iolist_to_binary(json:encode(Value)),
                <<"annotations">> => []
            }
         || Value <- Values
        ]
    },
    Data = #{
        <<"id">> => <<"resp_computed">>,
        <<"object">> => <<"response">>,
        <<"status">> => <<"completed">>,
        <<"output">> => [Message],
        <<"metadata">> => #{<<"parsed">> => <<"ordinary wire field">>}
    },
    Bytes = iolist_to_binary(json:encode(Data)),
    Step = #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_computed">>
            },
            body => Bytes
        }
    },
    lists:foreach(
        fun(Mode) ->
            Fixture = openai_https_fixture:start(#{routes => #{<<"/v1/responses">> => [Step]}}),
            {ok, Client} = openai:new(#{
                api_key => <<"fake">>,
                trust_env => false,
                max_retries => 0,
                base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                tls => #{cacerts => maps:get(cacerts, Fixture)}
            }),
            Descriptor = #{
                name => <<"value">>,
                schema => #{},
                parse => fun(Input) ->
                    {ok, json:decode(Input)}
                end
            },
            Options =
                case Mode of
                    normal -> #{};
                    raw -> #{response_mode => {raw, parsed_responses}};
                    body -> #{response_mode => {body, responses}}
                end,
            try
                {ok, Wrapped} =
                    case Mode of
                        body -> openai_responses:create(Client, #{}, Options);
                        _ -> openai_responses:parse(Client, #{text_format => Descriptor}, Options)
                    end,
                Response =
                    case Mode of
                        normal ->
                            Wrapped;
                        _ ->
                            {ok, Parsed} = openai_body:parse(Wrapped),
                            ?assertEqual({ok, Parsed}, openai_body:parse(Wrapped)),
                            ok = openai_body:release(Wrapped),
                            Parsed
                    end,
                ExpectedAggregate =
                    case Mode of
                        body -> null;
                        _ -> #{<<"n">> => 0}
                    end,
                ?assertEqual({ok, ExpectedAggregate}, openai_response:output_parsed(Response)),
                {ok, #{values := ParsedValues}} = openai_response:parsed(Response),
                ?assertEqual(
                    case Mode of
                        body -> [];
                        _ -> Values
                    end,
                    [Value || {_, Value} <- ParsedValues]
                ),
                ExpectedText = iolist_to_binary([json:encode(Value) || Value <- Values]),
                ?assertEqual(ExpectedText, openai_response:message_output_text(Message)),
                ?assertEqual(ExpectedText, openai_response:output_text(Response)),
                Native = openai_response:to_map(Response),
                ?assertEqual(
                    #{<<"parsed">> => <<"ordinary wire field">>}, maps:get(<<"metadata">>, Native)
                ),
                ?assertEqual(
                    Native, json:decode(openai_response:to_json(Response, #{indent => compact}))
                ),
                ?assertEqual(<<"req_computed">>, openai_response:request_id(Response)),
                ok = openai:close(Client),
                ?assertEqual({ok, ExpectedAggregate}, openai_response:output_parsed(Response)),
                ok = openai_https_fixture:assert_complete(Fixture)
            after
                ok = openai:close(Client),
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        [normal, raw, body]
    ).

-doc "Pure query formats preserve omission/false/zero and reject unsupported options without HTTP or cleanup handles.".
query_formats(_) ->
    Params = #{<<"a">> => [1, null, false], <<"x">> => #{<<"y">> => <<"ok">>}},
    ?assertEqual({ok, <<"a=1&a=false&x%5By%5D=ok">>}, openai_query:stringify(Params)),
    ?assertEqual(
        {ok, [{<<"a">>, <<"1,false">>}, {<<"x.y">>, <<"ok">>}]},
        openai_query:stringify_items(Params, #{array_format => comma, nested_format => dots})
    ),
    ?assertEqual(
        {ok, [{<<"a[0]">>, <<"1">>}, {<<"a[2]">>, <<"false">>}, {<<"x[y]">>, <<"ok">>}]},
        openai_query:stringify_items(Params, #{array_format => indices})
    ),
    ?assertEqual(
        {ok, #{<<"x">> => [<<"1">>, <<"2">>]}}, openai_query:parse(<<"x=&x=1&x=2&blank=">>)
    ),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        invalid_call(openai_query, stringify, [Params, #{array_format => other}])
    ).

-doc "Immutable buffered read/text/json decode gzip without changing entity bytes; repeated reads need no process or cleanup.".
buffered_reads(_) ->
    Bytes = <<"{\"x\":false,\"n\":0,\"empty\":\"\"}">>,
    Gzip = zlib:gzip(Bytes),
    {ok, Raw} = openai_response:from_http(
        #{
            status => 200,
            body => Gzip,
            headers => [
                {<<"content-type">>, <<"application/json; charset=utf-8">>},
                {<<"content-encoding">>, <<"gzip">>}
            ]
        },
        {raw, json}
    ),
    ?assertEqual(Gzip, openai_response:body(Raw)),
    ?assertEqual({ok, Bytes}, openai_response:read(Raw)),
    ?assertEqual({ok, Bytes}, openai_response:text(Raw)),
    ?assertEqual(
        {ok, #{<<"x">> => false, <<"n">> => 0, <<"empty">> => <<>>}}, openai_response:json(Raw)
    ),
    ?assertEqual({ok, Bytes}, openai_response:read(Raw)).

-doc "Explicit Chat/Responses/Agents descriptors preserve schema and parser contracts, reject invalid input and never execute a tool during construction.".
tool_descriptors(_) ->
    Parse = fun(Bytes) ->
        {ok, json:decode(Bytes)}
    end,
    Descriptor = #{name => <<"echo">>, schema => #{<<"type">> => <<"object">>}, parse => Parse},
    {ok, Chat} = openai_tools:chat_function(Descriptor),
    {ok, Response} = openai_tools:response_function(Descriptor),
    ?assertEqual(maps:get(<<"function">>, Chat), maps:remove(<<"type">>, Response)),
    {ok, Tool} = openai_tools:agent_function(Descriptor, fun(Value) ->
        Value
    end),
    ?assertEqual(#{<<"n">> => 0}, (maps:get(handler, Tool))(#{<<"n">> => 0})),
    RefSchema = #{
        <<"$ref">> => <<"#/$defs/Args">>,
        <<"$defs">> => #{<<"Args">> => #{<<"type">> => <<"object">>}}
    },
    {ok, RefTool} = openai_tools:agent_function(Descriptor#{schema := RefSchema}, fun(Value) ->
        Value
    end),
    ?assertEqual(RefSchema, maps:get(<<"parameters">>, maps:get(definition, RefTool))),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        openai_tools:agent_function(
            Descriptor#{schema := #{<<"$ref">> => <<"#/$defs/Absent">>}}, fun(Value) ->
                Value
            end
        )
    ),
    {ok, Deferred} = openai_tools:response_function(Descriptor, #{defer_loading => true}),
    ?assertEqual(true, maps:get(<<"defer_loading">>, Deferred)),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        invalid_call(openai_tools, agent_function, [
            Descriptor,
            fun(Value) ->
                Value
            end,
            false
        ])
    ).

%% Negative inputs deliberately cross the typed public boundary dynamically.
invalid_call(Module, Function, Arguments) ->
    erlang:apply(Module, Function, Arguments).

-doc "Pure query and parse results match the saved pinned vectors on identical input; no HTTP or resources are created.".
query_reference(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "query-reference.json")
    ),
    #{<<"reference_version">> := <<"3.52.0">>, <<"query">> := Rows, <<"parse">> := Parses} = json:decode(
        Bytes
    ),
    lists:foreach(
        fun(Row) ->
            Formats = #{
                <<"repeat">> => repeat,
                <<"comma">> => comma,
                <<"indices">> => indices,
                <<"brackets">> => brackets,
                <<"dots">> => dots
            },
            Options = #{
                array_format => maps:get(maps:get(<<"array_format">>, Row), Formats),
                nested_format => maps:get(maps:get(<<"nested_format">>, Row), Formats)
            },
            Params = maps:get(<<"params">>, Row),
            {ok, Items} = openai_query:stringify_items(Params, Options),
            ?assertEqual(maps:get(<<"items">>, Row), [[Key, Value] || {Key, Value} <- Items]),
            ?assertEqual({ok, maps:get(<<"string">>, Row)}, openai_query:stringify(Params, Options))
        end,
        Rows
    ),
    lists:foreach(
        fun(#{<<"query">> := Query, <<"expected">> := Expected}) ->
            ?assertEqual({ok, Expected}, openai_query:parse(Query))
        end,
        Parses
    ).

-doc "Explicit tool descriptors resolve ordinary and escaped local JSON Pointers without schema rewriting; missing/invalid/cyclic targets safely fail before any handler execution.".
schema_pointer_segments(_) ->
    Object = #{<<"type">> => <<"object">>},
    Schemas = [
        #{<<"$ref">> => <<"#/$defs/plain">>, <<"$defs">> => #{<<"plain">> => Object}},
        #{<<"$ref">> => <<"#/$defs/a~1b~0c">>, <<"$defs">> => #{<<"a/b~c">> => Object}},
        #{<<"$ref">> => <<"#/$defs/~01">>, <<"$defs">> => #{<<"~1">> => Object}}
    ],
    Descriptor = #{
        name => <<"pointer_tool">>,
        parse => fun(Bytes) ->
            {ok, json:decode(Bytes)}
        end
    },
    lists:foreach(
        fun(Schema) ->
            {ok, Tool} = openai_tools:agent_function(Descriptor#{schema => Schema}, fun(Value) ->
                Value
            end),
            ?assertEqual(Schema, maps:get(<<"parameters">>, maps:get(definition, Tool)))
        end,
        Schemas
    ),
    Invalid = [
        #{<<"$ref">> => <<"#/$defs/missing">>, <<"$defs">> => #{}},
        #{<<"$ref">> => <<"#/$defs/a~2b">>, <<"$defs">> => #{<<"a~2b">> => Object}},
        #{
            <<"$ref">> => <<"#/$defs/a~1b">>,
            <<"$defs">> => #{<<"a/b">> => #{<<"$ref">> => <<"#/$defs/a~1b">>}}
        }
    ],
    lists:foreach(
        fun(Schema) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_tools:agent_function(Descriptor#{schema => Schema}, fun(Value) ->
                    Value
                end)
            )
        end,
        Invalid
    ).
