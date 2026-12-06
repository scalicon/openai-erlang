%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_public_helpers_SUITE).

-moduledoc "Public pure query, buffered Response and explicit schema/tool-builder contracts. Pinned offline vectors and fake descriptors are local data, not cloud or native-backend evidence.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([query_formats/1, buffered_reads/1, tool_descriptors/1, query_reference/1]).

-export([schema_pointer_segments/1]).

all() ->
    [schema_pointer_segments, query_formats, buffered_reads, tool_descriptors, query_reference].

suite() ->
    [{timetrap, {seconds, 60}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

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
