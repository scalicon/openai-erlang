%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_error_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([
    suite/0,
    all/0,
    status_matrix/1,
    fields/1,
    code_shapes/1,
    code_projection/1,
    code_projection_fast_path/1,
    raw_bodies/1,
    captured_error/1,
    transport_errors/1
]).

suite() ->
    [{timetrap, {seconds, 20}}].

all() ->
    [
        status_matrix,
        fields,
        code_shapes,
        code_projection,
        code_projection_fast_path,
        raw_bodies,
        captured_error,
        transport_errors
    ].

status_matrix(_) ->
    Cases = [
        {302, api_status_error},
        {400, bad_request},
        {401, authentication_error},
        {403, permission_denied},
        {404, not_found},
        {409, conflict},
        {422, unprocessable_entity},
        {429, rate_limit},
        {418, api_status_error},
        {500, internal_server_error},
        {503, internal_server_error}
    ],
    Routes = maps:from_list([
        {path(S), [
            #{
                response => #{
                    status => S,
                    headers => #{<<"x-request-id">> => <<"fake-status-id">>},
                    body => <<"{\"error\":{}}">>
                }
            }
        ]}
     || {S, _} <- Cases
    ]),
    with_server(#{routes => Routes}, fun(C) ->
        lists:foreach(
            fun({Status, Kind}) ->
                {ok, Http} = request(C, <<"/status/", (integer_to_binary(Status))/binary>>),
                ?assertEqual(Status, maps:get(status, Http)),
                {error, Error} = openai_response:from_http(Http, responses),
                ?assertEqual(Kind, maps:get(kind, Error)),
                ?assertEqual(Status, maps:get(status, Error)),
                ?assertEqual(<<"fake-status-id">>, maps:get(request_id, Error))
            end,
            Cases
        )
    end).

fields(_) ->
    Unicode = <<16#2003/utf8, "{\"error\":{\"code\":\"unicode\"}}", 16#2003/utf8>>,
    ?assertEqual(<<"unicode">>, maps:get(code, classify(Unicode))),
    Raw =
        <<" {\"error\":{\"message\":\"private body\",\"type\":null,\"param\":null,\"code\":23}} ">>,
    Error = classify(Raw),
    ?assertEqual(23, maps:get(code, Error)),
    ?assertEqual(null, maps:get(type, Error)),
    ?assertEqual(null, maps:get(param, Error)),
    ?assertEqual(Raw, maps:get(raw_body, Error)),
    ?assertEqual(
        #{
            <<"message">> => <<"private body">>,
            <<"type">> => null,
            <<"param">> => null,
            <<"code">> => 23
        },
        maps:get(body, Error)
    ),
    ?assertEqual(<<"HTTP status 401">>, maps:get(message, Error)),
    ?assertNot(maps:is_key(request_id, Error)),
    Missing = classify(<<"{}">>),
    ?assertNot(maps:is_key(code, Missing)),
    ?assertEqual(null, maps:get(code, classify(<<"{\"code\":null}">>))),
    ?assertEqual(true, maps:get(code, classify(<<"{\"code\":true}">>))),
    ?assertEqual(authentication_error, maps:get(kind, classify(<<"{\"code\":{}}">>))).

code_shapes(_) ->
    Values = [
        missing,
        null,
        <<"private-code">>,
        23,
        -7,
        1.5,
        2.0,
        true,
        false,
        #{},
        [],
        [null, true, 2.0],
        #{<<"x">> => [true, null]}
    ],
    Cases = [{N, V, code_body(V)} || {N, V} <- lists:zip(lists:seq(1, length(Values)), Values)],
    Routes = maps:from_list([
        {path(N), [
            #{
                response => #{
                    status => 401,
                    headers => #{
                        <<"x-request-id">> => <<"req_code_native">>,
                        <<"x-code-metadata">> => <<"retained">>
                    },
                    body => Raw
                }
            }
         || _ <- lists:seq(1, 3)
        ]}
     || {N, _, Raw} <- Cases
    ]),
    with_server(#{routes => Routes}, fun(C) ->
        lists:foreach(
            fun({N, V, Raw}) ->
                lists:foreach(
                    fun(Mode) ->
                        {error, Error} = openai:get(
                            C,
                            <<"/status/", (integer_to_binary(N))/binary>>,
                            #{response_mode => Mode}
                        ),
                        ?assertEqual(authentication_error, maps:get(kind, Error)),
                        ?assertEqual(401, maps:get(status, Error)),
                        case V of
                            missing -> ?assertEqual(error, maps:find(code, Error));
                            _ -> ?assertEqual({ok, V}, maps:find(code, Error))
                        end,
                        ?assertEqual(
                            maps:get(<<"error">>, json:decode(Raw)), maps:get(body, Error)
                        ),
                        ?assertEqual(Raw, maps:get(raw_body, Error)),
                        ?assertEqual(<<"req_code_native">>, maps:get(request_id, Error)),
                        ?assert(
                            lists:member(
                                {<<"x-code-metadata">>, <<"retained">>}, maps:get(headers, Error)
                            )
                        ),
                        ?assertEqual(<<"HTTP status 401">>, maps:get(message, Error))
                    end,
                    [responses, {raw, responses}, {body, responses}]
                )
            end,
            Cases
        ),
        ok = openai:close(C)
    end).

code_body(Value) ->
    Body = #{
        <<"message">> => <<"private-message">>,
        <<"type">> => <<"fixture_error">>,
        <<"param">> => null
    },
    WithCode =
        case Value of
            missing -> Body;
            _ -> Body#{<<"code">> => Value}
        end,
    iolist_to_binary([<<" \n">>, json:encode(#{<<"error">> => WithCode}), <<"\n ">>]).

code_projection(_) ->
    {ok, Saved} = file:read_file(
        filename:join([
            filename:dirname(code:which(?MODULE)),
            "openai_response_SUITE_data",
            "buffered-vectors.json"
        ])
    ),
    #{<<"codes">> := Values} = json:decode(Saved),
    Cases = lists:zip(lists:seq(1, length(Values)), Values),
    Routes = maps:from_list([
        {path(N), [
            #{
                response => #{
                    status => 401, headers => #{}, body => maps:get(<<"body">>, V)
                }
            }
        ]}
     || {N, V} <- Cases
    ]),
    with_server(#{routes => Routes}, fun(C) ->
        lists:foreach(
            fun({N, V}) ->
                Raw = maps:get(<<"body">>, V),
                {ok, Http} = request(C, <<"/status/", (integer_to_binary(N))/binary>>),
                {error, E} = openai_response:from_http(Http, responses),
                ?assertEqual(authentication_error, maps:get(kind, E)),
                %% Keep external reference fixtures intact: native code deliberately
                %% differs from their Python str(code) expectation.
                Native = maps:get(<<"code">>, maps:get(<<"error">>, json:decode(Raw))),
                ?assertEqual(Native, maps:get(code, E)),
                case is_binary(Native) orelse Native =:= null of
                    true -> ?assertEqual(maps:get(<<"code">>, V), Native);
                    false -> ?assertNotEqual(maps:get(<<"code">>, V), Native)
                end,
                ?assertEqual(maps:get(<<"error">>, json:decode(Raw)), maps:get(body, E)),
                ?assertEqual(Raw, maps:get(raw_body, E)),
                ?assertEqual(<<"HTTP status 401">>, maps:get(message, E))
            end,
            Cases
        )
    end).

code_projection_fast_path(_) ->
    {module, openai_error} = code:ensure_loaded(openai_error),
    Pattern = {openai_error, repr, 1},
    1 = erlang:trace_pattern(Pattern, true, [call_count]),
    try
        lists:foreach(
            fun(Raw) ->
                Error = classify(Raw),
                ?assertEqual(authentication_error, maps:get(kind, Error)),
                ?assertEqual(Raw, maps:get(raw_body, Error))
            end,
            [
                <<"not json">>,
                <<"[]">>,
                <<"{}">>,
                <<"{\"code\":null}">>,
                <<"{\"code\":\"string\"}">>,
                <<"{\"code\":23}">>,
                <<"{\"code\":true}">>,
                <<"{\"code\":false}">>,
                <<"{\"code\":1.5}">>,
                <<"{\"code\":[[null,1.5],true]}">>,
                <<"{\"code\":{\"z\":1,\"a\":2}}">>
            ]
        ),
        ?assertEqual({call_count, 0}, erlang:trace_info(Pattern, call_count)),
        %% The shared finite formatter remains available to Page, unchanged.
        ?assertEqual(
            <<"{'x': [True, None]}">>,
            openai_error:json_repr(#{<<"x">> => [true, null]})
        )
    after
        1 = erlang:trace_pattern(Pattern, false, [call_count])
    end.

raw_bodies(_) ->
    lists:foreach(
        fun({Raw, Body}) ->
            Error = classify(Raw),
            ?assertEqual(Body, maps:get(body, Error)),
            ?assertEqual(Raw, maps:get(raw_body, Error)),
            ?assertEqual(<<"HTTP status 401">>, maps:get(message, Error))
        end,
        [
            {<<" \n<html>private</html> \n">>, <<"<html>private</html>">>},
            {<<>>, <<>>},
            {<<"null">>, null},
            {<<"[1,null]">>, [1, null]},
            {<<255, 0>>, <<255, 0>>}
        ]
    ),
    E = openai_error:from_http(#{
        status => 401,
        body => <<"bad">>,
        headers => [
            {<<"X-Request-ID">>, <<"one">>}, {<<"x-request-id">>, <<"two">>}
        ]
    }),
    ?assertEqual(<<"one, two">>, maps:get(request_id, E)).

captured_error(_) ->
    Dir = filename:join(filename:dirname(code:which(?MODULE)), "openai_http_SUITE_data"),
    with_server(#{data_dir => Dir}, fun(C) ->
        {ok, Invalid} = openai:with_options(C, #{api_key => <<"fake-invalid-key">>}),
        {ok, Http} = request(Invalid, <<"/models">>),
        {ok, Raw} = file:read_file(filename:join(Dir, "invalid-key.body.json")),
        ?assertEqual(Raw, maps:get(body, Http)),
        {error, E} = openai_response:from_http(Http, responses),
        ?assertEqual(authentication_error, maps:get(kind, E)),
        ?assertEqual(maps:get(<<"error">>, json:decode(Raw)), maps:get(body, E)),
        ?assertEqual(Raw, maps:get(raw_body, E)),
        ok = openai:close(C),
        ?assertEqual(401, maps:get(status, E))
    end).

transport_errors(_) ->
    with_server(#{}, fun(C) ->
        {error, Timeout} = openai_http:request(
            C,
            #{ref => make_ref(), method => get, path => <<"/models">>},
            #{total_timeout_ms => 0}
        ),
        ?assertEqual(timeout, maps:get(kind, Timeout)),
        lists:foreach(
            fun(Key) ->
                ?assertNot(maps:is_key(Key, Timeout))
            end,
            [status, body, raw_body, headers]
        ),
        {error, Connection} = openai_http:request(
            C,
            #{ref => make_ref(), method => get, path => <<"/disconnect">>},
            #{}
        ),
        ?assertEqual(connection_error, maps:get(kind, Connection)),
        ?assertNot(maps:is_key(status, Connection)),
        ?assertNot(maps:is_key(body, Connection))
    end).

classify(Bytes) ->
    openai_error:from_http(#{status => 401, headers => [], body => Bytes}).

path(Status) ->
    <<"/v1/status/", (integer_to_binary(Status))/binary>>.

request(C, Path) ->
    openai_http:request(C, #{ref => make_ref(), method => get, path => Path}, #{
        follow_redirects => false
    }).

with_server(Options, Fun) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    F = openai_https_fixture:start(Options),
    try
        {ok, C} = openai:new(#{
            max_retries => 0,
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
