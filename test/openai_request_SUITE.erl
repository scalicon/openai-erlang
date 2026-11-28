%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_request_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0]).
-export([
    path_segments/1,
    assembled_paths/1,
    invalid_paths/1,
    absolute_urls/1,
    query_defaults/1,
    query_presence/1,
    query_numbers/1,
    json_numbers/1,
    header_layers/1,
    json_utf8/1,
    json_presence_and_routing/1,
    json_header_removal/1
]).

suite() ->
    [{timetrap, {seconds, 10}}].

all() ->
    [
        path_segments,
        assembled_paths,
        invalid_paths,
        absolute_urls,
        query_defaults,
        query_presence,
        query_numbers,
        json_numbers,
        header_layers,
        json_utf8,
        json_presence_and_routing,
        json_header_removal
    ].

path_segments(_) ->
    lists:foreach(
        fun({Raw, Encoded}) ->
            ?assertEqual({ok, Encoded}, openai_request:escape_path_segment(Raw)),
            ?assertEqual(
                <<"/v1/items/", Encoded/binary>>,
                maps:get(target, wire(#{path => <<"/items/", Encoded/binary>>}))
            )
        end,
        [
            {<<"a/b">>, <<"a%2Fb">>},
            {<<"%20">>, <<"%2520">>},
            {<<"x?admin=true#fragment">>, <<"x%3Fadmin=true%23fragment">>},
            {<<"東京 🙂"/utf8>>, <<"%E6%9D%B1%E4%BA%AC%20%F0%9F%99%82">>},
            {<<".hidden">>, <<".hidden">>}
        ]
    ).

assembled_paths(_) ->
    {ok, Unicode} = openai_request:prepare(req(#{path => <<"/a%2Fb/東京"/utf8>>})),
    ?assertEqual(
        <<"/caf%C3%A9/%E6%9D%B1%E4%BA%AC/%20/a%2Fb/%E6%9D%B1%E4%BA%AC">>,
        maps:get(
            target,
            openai_request:build(
                #{
                    base_url => <<"https://localhost/caf%C3%A9/%E6%9D%B1%E4%BA%AC/%20">>,
                    api_key => <<"fake-key">>,
                    client_headers => [],
                    default_query => #{},
                    sdk_headers => []
                },
                Unicode
            )
        )
    ),
    ?assertEqual(
        <<"/v1/a%2Fb/%20/x%20y">>,
        maps:get(target, wire(#{path => <<"/a%2Fb/%20/x y">>}))
    ),
    {ok, P} = openai_request:prepare(req(#{path => <<"items">>})),
    lists:foreach(
        fun(Base) ->
            ?assertEqual(
                <<"/custom/path/items">>,
                maps:get(
                    target,
                    openai_request:build(
                        #{
                            base_url => Base,
                            api_key => <<"fake-key">>,
                            client_headers => [],
                            default_query => #{},
                            sdk_headers => []
                        },
                        P
                    )
                )
            )
        end,
        [<<"https://localhost/custom/path">>, <<"https://localhost/custom/path/">>]
    ).

invalid_paths(_) ->
    lists:foreach(
        fun(Path) ->
            invalid(#{path => Path})
        end,
        [
            <<"/a/./b">>,
            <<"/a/../b">>,
            <<"/%2e/b">>,
            <<"/.%2E">>,
            <<"/%2E%2e">>,
            <<"/bad%">>,
            <<"/%zz">>,
            <<"//elsewhere/a">>,
            <<"/a#b">>,
            <<"/a\\b">>,
            <<"/a\r\n">>,
            <<255>>
        ]
    ),
    lists:foreach(
        fun(V) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_request:escape_path_segment(V)
            )
        end,
        [<<".">>, <<"..">>, <<255>>]
    ).

absolute_urls(_) ->
    lists:foreach(
        fun({Base, URL, Expected}) ->
            {ok, P} = openai_request:prepare(
                req(#{
                    path => URL,
                    query => [{<<"tag">>, [<<"a">>, <<"b">>]}]
                })
            ),
            ?assertEqual(ok, openai_request:validate_origin(Base, P)),
            Wire = openai_request:build(
                #{
                    base_url => Base,
                    api_key => <<"fake-key">>,
                    client_headers => [],
                    default_query => #{},
                    sdk_headers => []
                },
                P
            ),
            ?assertEqual(<<Expected/binary, "?tag%5B%5D=a&tag%5B%5D=b">>, maps:get(target, Wire))
        end,
        [
            {<<"https://example.test/base/v1">>, <<"https://example.test/items">>, <<"/items">>},
            {<<"https://EXAMPLE.test:443/base">>, <<"HTTPS://example.TEST/items">>, <<"/items">>},
            {<<"https://example.test/base">>, <<"https://example.test:443/items">>, <<"/items">>},
            {<<"https://example.test/base">>, <<"https://example.test/a%2Fb/%20">>,
                <<"/a%2Fb/%20">>},
            {<<"https://example.test/base">>, <<"https://example.test/東京"/utf8>>,
                <<"/%E6%9D%B1%E4%BA%AC">>},
            {<<"https://example.test/base">>, <<"https://example.test">>, <<"/">>},
            {<<"https://example.test/base">>, <<"https://example.test//items///a">>,
                <<"//items///a">>},
            {<<"https://example.test:444/base">>, <<"https://EXAMPLE.test:444/items">>,
                <<"/items">>},
            {<<"https://[::1]:444/base">>, <<"https://[::1]:444/items">>, <<"/items">>}
        ]
    ),
    lists:foreach(
        fun(URL) ->
            {ok, P} = openai_request:prepare(req(#{path => URL})),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_request:validate_origin(<<"https://example.test/base">>, P)
            ),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_request:build(
                    #{
                        base_url => <<"https://example.test/base">>,
                        api_key => <<"fake-key">>,
                        client_headers => [],
                        default_query => #{},
                        sdk_headers => []
                    },
                    P
                )
            )
        end,
        [<<"https://other.test/items">>, <<"https://example.test:444/items">>]
    ),
    lists:foreach(
        fun(URL) ->
            invalid(#{path => URL})
        end,
        [
            <<"http://example.test/items">>,
            <<"wss://example.test/items">>,
            <<"ws://example.test/items">>,
            <<"https://user@example.test/items">>,
            <<"https://example.test/items#part">>,
            <<"https://example.test/items#">>,
            <<"https://example.test/a/../b">>,
            <<"https://example.test/%2e%2e/b">>,
            <<"https://example.test/.%2E/b">>,
            <<"https://example.test/%zz">>,
            <<"https://example.test:0/items">>,
            <<"https://example.test:65536/items">>,
            <<"https://example.test/\\evil">>
        ]
    ).

query_defaults(_) ->
    W = wire(#{
        query => [
            {<<"tag">>, <<"first">>},
            {<<"tag">>, [<<"second">>, <<"third">>]},
            {<<"filter">>, #{<<"b">> => [true, false], <<"a">> => #{<<"x">> => <<"a b+&/">>}}}
        ]
    }),
    ?assertEqual(
        <<"/v1/echo?tag=first&tag%5B%5D=second&tag%5B%5D=third&filter%5Ba%5D%5Bx%5D=a+b%2B%26%2F&filter%5Bb%5D%5B%5D=true&filter%5Bb%5D%5B%5D=false">>,
        maps:get(target, W)
    ),
    ?assertEqual(
        <<"/v1/echo?a=1&b=2">>,
        maps:get(
            target,
            wire(#{query => #{<<"b">> => 2, <<"a">> => 1}})
        )
    ).

query_presence(_) ->
    ?assertEqual(
        <<"/v1/echo?empty=&list%5B%5D=keep&nested%5Bempty%5D=">>,
        maps:get(
            target,
            wire(#{
                query => [
                    {<<"empty">>, <<>>},
                    {<<"none">>, null},
                    {<<"omit">>, omit},
                    {<<"unset">>, undefined},
                    {<<"empty-list">>, []},
                    {<<"empty-map">>, #{}},
                    {<<"list">>, [null, <<"keep">>, null]},
                    {<<"nested">>, #{<<"none">> => null, <<"empty">> => <<>>}}
                ]
            })
        )
    ),
    lists:foreach(
        fun(Query) ->
            invalid(#{query => Query})
        end,
        [
            [{<<"x">>, [omit]}],
            [{<<"x">>, #{<<"y">> => undefined}}],
            [{bad_key, <<"value">>}],
            [{<<"x">>, <<255>>}],
            [invalid_pair]
        ]
    ).

query_numbers(_) ->
    lists:foreach(
        fun({Number, Text}) ->
            ?assertEqual(
                <<"/v1/echo?n=", Text/binary>>,
                maps:get(
                    target,
                    wire(#{query => [{<<"n">>, Number}]})
                )
            )
        end,
        [
            {42, <<"42">>},
            {1.23456, <<"1.23456">>},
            {1.0, <<"1.0">>},
            {-0.0, <<"-0.0">>},
            {1.0e-5, <<"1e-05">>},
            {1.0e-4, <<"0.0001">>},
            {1.0e15, <<"1000000000000000.0">>},
            {1.0e16, <<"1e%2B16">>},
            {1.25e20, <<"1.25e%2B20">>}
        ]
    ).

json_numbers(_) ->
    lists:foreach(
        fun({Number, Text}) ->
            ?assertEqual(
                <<"{\"n\":", Text/binary, "}">>,
                maps:get(
                    body,
                    wire(#{method => post, json => #{<<"n">> => Number}})
                )
            )
        end,
        [
            {1.0e16, <<"1e+16">>},
            {1.0e15, <<"1000000000000000.0">>},
            {1.0e-5, <<"1e-05">>},
            {-0.0, <<"-0.0">>}
        ]
    ).

header_layers(_) ->
    ?assertEqual(
        {ok, []},
        openai_request:merge_headers([
            [{<<"Accept">>, <<"application/json">>}],
            [{<<"ACCEPT">>, omit}],
            [{<<"accept">>, undefined}]
        ])
    ),
    ?assertEqual(
        {ok, [{<<"x-a">>, <<"base">>}]},
        openai_request:merge_headers([
            [{<<"X-A">>, <<"base">>}], [{<<"x-a">>, undefined}]
        ])
    ),
    ?assertEqual(
        {ok, [{<<"x-a">>, <<"last">>}]},
        openai_request:merge_headers([
            [{<<"Accept">>, <<"application/json">>}, {<<"X-A">>, <<"base">>}],
            [{<<"ACCEPT">>, omit}, {<<"x-a">>, <<"derived">>}],
            [{<<"X-A">>, undefined}, {<<"x-A">>, <<"last">>}]
        ])
    ),
    Headers = maps:get(headers, wire(#{headers => [{<<"ACCEPT">>, omit}]})),
    ?assertEqual(undefined, proplists:get_value(<<"accept">>, Headers)),
    ?assertEqual(<<"Bearer fake-key">>, proplists:get_value(<<"authorization">>, Headers)),
    lists:foreach(
        fun(Extra) ->
            Auth = [
                {Name, Value}
             || {Name, Value} <- maps:get(headers, wire(#{headers => Extra})),
                Name =:= <<"authorization">>
            ],
            ?assert(length(Auth) =< 1)
        end,
        [
            [{<<"Authorization">>, <<"Bearer override">>}],
            [{<<"Authorization">>, <<"first">>}, {<<"authorization">>, <<"last">>}],
            [{<<"Authorization">>, omit}],
            [{<<"AUTHORIZATION">>, undefined}]
        ]
    ),
    ?assertEqual(
        undefined,
        proplists:get_value(
            <<"authorization">>,
            maps:get(headers, wire(#{headers => [{<<"Authorization">>, omit}]}))
        )
    ),
    lists:foreach(
        fun(H) ->
            invalid(#{headers => H})
        end,
        [
            [{<<"Host">>, <<"other">>}],
            [{<<"X-Test">>, <<"bad\r\nvalue">>}],
            [{<<"bad name">>, <<"x">>}],
            [{<<"X-Test">>, null}]
        ]
    ).

json_utf8(_) ->
    Data = #{
        <<"text">> => <<"東京🙂"/utf8>>,
        <<"nullable">> => null,
        <<"list">> => [false, 42, <<"2026-11-19">>, #{<<"unknown">> => true}]
    },
    W = wire(#{method => post, json => Data}),
    ?assertEqual(Data, json:decode(maps:get(body, W))),
    ?assertNotEqual(nomatch, binary:match(maps:get(body, W), <<"東京🙂"/utf8>>)),
    ?assertEqual(nomatch, binary:match(maps:get(body, W), <<"\\u6771">>)),
    ?assertEqual(
        <<"application/json">>, proplists:get_value(<<"content-type">>, maps:get(headers, W))
    ),
    ?assertEqual(
        <<"{\"value\":null}">>,
        maps:get(
            body,
            wire(#{method => post, json => #{<<"value">> => null}})
        )
    ).

json_presence_and_routing(_) ->
    lists:foreach(
        fun(Value) ->
            ?assertEqual(<<>>, maps:get(body, wire(#{method => post, json => Value})))
        end,
        [undefined, omit, null]
    ),
    lists:foreach(
        fun({Value, Bytes}) ->
            ?assertEqual(Bytes, maps:get(body, wire(#{method => post, json => Value})))
        end,
        [{#{}, <<"{}">>}, {[], <<"[]">>}, {false, <<"false">>}]
    ),
    Get = wire(#{json => #{<<"value">> => true}, headers => [{<<"Content-Type">>, <<"custom">>}]}),
    ?assertEqual(<<>>, maps:get(body, Get)),
    ?assertEqual(undefined, proplists:get_value(<<"content-type">>, maps:get(headers, Get))),
    ?assertEqual(<<>>, maps:get(body, wire(#{body => <<"raw">>}))),
    ?assertEqual(<<>>, maps:get(body, wire(#{body => <<"raw">>, json => #{}}))),
    invalid(#{method => post, body => <<>>, json => #{}}),
    lists:foreach(
        fun(Value) ->
            invalid(#{method => post, json => Value})
        end,
        [
            #{<<"field">> => omit},
            #{<<"field">> => [undefined]},
            #{atom_key => <<"x">>},
            #{<<"x">> => <<255>>},
            [arbitrary_atom]
        ]
    ).

json_header_removal(_) ->
    H = maps:get(
        headers,
        wire(#{
            method => post,
            json => #{},
            headers => [{<<"Content-Type">>, omit}, {<<"Accept">>, omit}]
        })
    ),
    ?assertEqual(undefined, proplists:get_value(<<"content-type">>, H)),
    ?assertEqual(<<"*/*">>, proplists:get_value(<<"accept">>, H)).

req(Overrides) ->
    maps:merge(#{ref => make_ref(), method => get, path => <<"/echo">>}, Overrides).

wire(Overrides) ->
    {ok, Prepared} = openai_request:prepare(req(Overrides)),
    openai_request:build(
        #{
            base_url => <<"https://localhost/v1">>,
            api_key => <<"fake-key">>,
            client_headers => [],
            default_query => #{},
            sdk_headers => []
        },
        Prepared
    ).

invalid(Overrides) ->
    ?assertMatch({error, #{kind := invalid_argument}}, openai_request:prepare(req(Overrides))).
