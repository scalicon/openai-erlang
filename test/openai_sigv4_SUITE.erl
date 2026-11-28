%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_sigv4_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([
    suite/0,
    all/0,
    reference_signature/1,
    canonical_vectors/1,
    replacement/1,
    invalid_inputs/1,
    google_vectors/1
]).

suite() ->
    [{timetrap, {seconds, 10}}].

all() ->
    [reference_signature, canonical_vectors, replacement, invalid_inputs, google_vectors].

google_vectors(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "google-signing.json")
    ),
    lists:foreach(
        fun(Row) ->
            Wire = #{
                url => maps:get(<<"url">>, Row),
                target => <<"/">>,
                method => <<"POST">>,
                headers => maps:to_list(maps:get(<<"headers">>, Row)),
                body => <<>>
            },
            {ok, Signed} = openai_sigv4:sign_google(
                Wire,
                #{
                    access_key_id => <<"FAKEACCESS">>,
                    secret_access_key => <<"fake-secret">>,
                    session_token => <<"fake-session">>
                },
                <<"us-east-1">>,
                <<"20250102T030405Z">>
            ),
            ?assertEqual(maps:get(<<"expected">>, Row), maps:from_list(maps:get(headers, Signed)))
        end,
        json:decode(Bytes)
    ).

canonical_vectors(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(
            proplists:get_value(data_dir, Config),
            "signing.json"
        )
    ),
    %% Expected signatures execute the locked botocore SigV4Auth methods,
    %% covering query ordering, escaping, runtime, ports, Date and IPv6.
    lists:foreach(
        fun(Row) ->
            Wire = #{
                url => maps:get(<<"url">>, Row),
                target => <<"/">>,
                method => <<"POST">>,
                headers => maps:to_list(maps:get(<<"headers">>, Row)),
                body => maps:get(<<"body">>, Row)
            },
            {ok, Signed} = openai_sigv4:sign(Wire, #{
                credentials => #{
                    access_key_id => <<"FAKEACCESS">>,
                    secret_access_key => <<"fake-secret">>,
                    session_token => maps:get(<<"token">>, Row)
                },
                region => <<"us-east-1">>,
                service => maps:get(<<"service">>, Row),
                timestamp => <<"20250102T030405Z">>,
                style => aws
            }),
            ?assertEqual(maps:get(<<"expected">>, Row), maps:from_list(maps:get(headers, Signed)))
        end,
        json:decode(Bytes)
    ).

reference_signature(_) ->
    %% Public AWS example credentials and expected value from the pinned
    %% Bedrock conformance fixture; no live AWS credential or request.
    {ok, Signed} = sign(wire()),
    Headers = maps:get(headers, Signed),
    ?assertEqual(
        <<"AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/20250102/us-east-1/",
            "bedrock-mantle/aws4_request, SignedHeaders=content-type;host;",
            "x-amz-content-sha256;x-amz-date;x-amz-security-token, ",
            "Signature=dc20c8fbe516daf0ccae7e5b7a78fc2936870413a9f1af6e1b2d44b970ce411f">>,
        proplists:get_value(<<"authorization">>, Headers)
    ),
    ?assertEqual(
        <<"50329e51ad520f21b77bad0b01999930ff556cd1bf18434701251ba6c9f877bc">>,
        proplists:get_value(<<"x-amz-content-sha256">>, Headers)
    ).

replacement(_) ->
    Wire = wire(),
    {ok, Expected} = sign(Wire),
    {ok, Actual} = sign(Wire#{
        headers := maps:get(headers, Wire) ++
            [
                {<<"Authorization">>, <<"old">>},
                {<<"X-Amz-Date">>, <<"old">>},
                {<<"X-Amz-Content-SHA256">>, <<"old">>},
                {<<"X-Amz-Security-Token">>, <<"old">>}
            ]
    }),
    ?assertEqual(Expected, Actual),
    ?assertEqual({ok, Actual}, sign(Actual)).

invalid_inputs(_) ->
    lists:foreach(
        fun(Credentials) ->
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_sigv4:sign(wire(), #{
                    credentials => Credentials,
                    region => <<"us-east-1">>,
                    service => <<"bedrock-mantle">>,
                    timestamp => <<"20250102T030405Z">>,
                    style => aws
                })
            )
        end,
        [
            #{},
            #{access_key_id => <<"a\r\nb">>, secret_access_key => <<"s">>},
            #{access_key_id => <<"a">>, secret_access_key => <<>>}
        ]
    ).

sign(Wire) ->
    openai_sigv4:sign(Wire, #{
        credentials => #{
            access_key_id => <<"AKIDEXAMPLE">>,
            secret_access_key => <<"wJalrXUtnFEMI/K7MDENG+bPxRfiCYEXAMPLEKEY">>,
            session_token => <<"fixture-session-token">>
        },
        region => <<"us-east-1">>,
        service => <<"bedrock-mantle">>,
        timestamp => <<"20250102T030405Z">>,
        style => aws
    }).

wire() ->
    #{
        url => <<"https://bedrock-mantle.us-east-1.api.aws/openai/v1/responses">>,
        method => <<"POST">>,
        target => <<"/openai/v1/responses">>,
        headers => [{<<"content-type">>, <<"application/json">>}],
        body => <<"{\"model\":\"gpt-4o\",\"input\":\"hello\"}">>
    }.
