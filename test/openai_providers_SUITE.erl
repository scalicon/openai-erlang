%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_providers_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([
    suite/0,
    all/0,
    vertex_routing/1,
    vertex_validation/1,
    bedrock_routing/1,
    bedrock_sources/1,
    factory_environment/1
]).

suite() ->
    [{timetrap, {seconds, 10}}].

all() ->
    [vertex_routing, vertex_validation, bedrock_routing, bedrock_sources, factory_environment].

vertex_routing(_) ->
    Callback = callback(),
    {ok, Provider} = openai_providers:vertex(#{
        project => <<"example:project">>,
        location => <<"global">>,
        token_provider => Callback
    }),
    {ok, Definition} = openai_providers:definition(Provider),
    ?assertEqual(
        <<"https://aiplatform.googleapis.com/v1/projects/example:project/",
            "locations/global/publishers/openai/v1">>,
        maps:get(base_url, Definition)
    ),
    ?assertMatch(#{name := vertex, source := #{type := token_provider}}, Definition),
    {ok, Regional} = openai_providers:vertex(#{
        project => <<"example">>,
        location => <<"us-east1">>
    }),
    {ok, RegionalDefinition} = openai_providers:definition(Regional),
    ?assertEqual(
        <<"https://us-east1-aiplatform.googleapis.com/v1/projects/example/",
            "locations/us-east1/publishers/openai/v1">>,
        maps:get(base_url, RegionalDefinition)
    ),
    {ok, Explicit} = openai_providers:vertex(#{base_url => <<"https://localhost/root/">>}),
    ?assertMatch(
        {ok, #{base_url := <<"https://localhost/root/">>}},
        openai_providers:definition(Explicit)
    ),
    not_called().

vertex_validation(_) ->
    lists:foreach(
        fun(Options) ->
            ?assertMatch({error, #{kind := invalid_argument}}, openai_providers:vertex(Options))
        end,
        [
            #{base_url => <<"http://localhost">>},
            #{base_url => <<"https://localhost?q=1">>},
            #{base_url => <<"https://u:p@localhost">>},
            #{base_url => <<"https://localhost#x">>},
            #{
                base_url => <<"https://localhost">>,
                token_provider => fun() ->
                    <<"unused">>
                end,
                credentials => #{}
            },
            #{project => <<"..">>, location => <<"global">>},
            #{project => <<"example">>, location => <<"../bad">>}
        ]
    ).

bedrock_routing(_) ->
    with_environment([], fun() ->
        lists:foreach(
            fun({Region, Suffix}) ->
                {ok, Provider} = openai_providers:bedrock(#{
                    region => Region,
                    endpoint => runtime,
                    api_key => <<"fake">>
                }),
                {ok, Definition} = openai_providers:definition(Provider),
                ?assertEqual(
                    <<"https://bedrock-runtime.", Region/binary, ".", Suffix/binary, "/openai/v1">>,
                    maps:get(base_url, Definition)
                )
            end,
            [
                {<<"us-east-1">>, <<"amazonaws.com">>},
                {<<"cn-north-1">>, <<"amazonaws.com.cn">>},
                {<<"eusc-de-east-1">>, <<"amazonaws.eu">>},
                {<<"us-iso-east-1">>, <<"c2s.ic.gov">>},
                {<<"us-isob-east-1">>, <<"sc2s.sgov.gov">>},
                {<<"eu-isoe-west-1">>, <<"cloud.adc-e.uk">>},
                {<<"us-isof-south-1">>, <<"csp.hci.ic.gov">>}
            ]
        ),
        {ok, Provider} = openai_providers:bedrock(#{
            base_url => <<"https://bedrock-runtime.us-east-1.api.aws/openai/v1/responses/x">>,
            api_key => <<"fake">>
        }),
        ?assertMatch(
            {ok, #{
                endpoint := runtime,
                base_url := <<"https://bedrock-runtime.us-east-1.api.aws/openai/v1">>
            }},
            openai_providers:definition(Provider)
        ),
        ?assertMatch(
            {error, _},
            openai_providers:bedrock(#{
                endpoint => mantle,
                base_url => <<"https://bedrock-runtime.us-east-1.amazonaws.com/openai/v1">>
            })
        )
    end).

bedrock_sources(_) ->
    with_environment([], fun() ->
        lists:foreach(
            fun({Options, Type}) ->
                {ok, Provider} = openai_providers:bedrock(Options#{region => <<"us-east-1">>}),
                ?assertMatch(
                    {ok, #{source := #{type := Type}}},
                    openai_providers:definition(Provider)
                )
            end,
            [
                {#{api_key => <<"fake">>}, bearer},
                {#{}, aws_default},
                {#{profile => <<"test">>}, aws_profile},
                {#{access_key_id => <<"fake">>, secret_access_key => <<"fake">>}, aws_static},
                {
                    #{
                        token_provider => callback()
                    },
                    token_provider
                },
                {
                    #{
                        credential_provider => callback()
                    },
                    aws_provider
                }
            ]
        ),
        lists:foreach(
            fun(Options) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai_providers:bedrock(Options)
                )
            end,
            [
                #{api_key => <<>>},
                #{region => <<" ">>},
                #{profile => <<>>},
                #{access_key_id => <<"a">>},
                #{session_token => <<"a">>},
                #{api_key => <<"a">>, profile => <<"p">>},
                #{access_key_id => <<"a">>, secret_access_key => <<"s">>, profile => <<"p">>}
            ]
        )
    end).

factory_environment(_) ->
    with_environment(
        [
            {"GOOGLE_CLOUD_PROJECT", "env-project"},
            {"GOOGLE_CLOUD_LOCATION", "global"},
            {"AWS_REGION", "us-west-2"},
            {"AWS_DEFAULT_REGION", "us-east-1"},
            {"AWS_BEARER_TOKEN_BEDROCK", "fake-environment-token"},
            {"AWS_BEDROCK_BASE_URL", "https://localhost/environment/responses"}
        ],
        fun() ->
            {ok, Vertex} = openai_providers:vertex(#{}),
            ?assertMatch(
                {ok, #{
                    base_url :=
                        <<"https://aiplatform.googleapis.com/v1/",
                            "projects/env-project/locations/global/publishers/openai/v1">>
                }},
                openai_providers:definition(Vertex)
            ),
            {ok, Bedrock} = openai_providers:bedrock(#{}),
            ?assertMatch(
                {ok, #{
                    base_url := <<"https://localhost/environment">>,
                    source := #{type := environment_bearer},
                    region := null
                }},
                openai_providers:definition(Bedrock)
            ),
            {ok, NoEnvironment} = openai_providers:bedrock(#{api_key => null, base_url => null}),
            ?assertMatch(
                {ok, #{
                    source := #{type := aws_default},
                    region := <<"us-west-2">>,
                    base_url := <<"https://bedrock-mantle.us-west-2.api.aws/openai/v1">>
                }},
                openai_providers:definition(NoEnvironment)
            ),
            true = os:unsetenv("AWS_BEARER_TOKEN_BEDROCK"),
            %% Factory captures selection, not the subsequent environment token value.
            ?assertMatch(
                {ok, #{source := #{type := environment_bearer}}},
                openai_providers:definition(Bedrock)
            )
        end
    ).

callback() ->
    Parent = self(),
    fun() ->
        Parent ! unexpected_callback,
        <<"fake">>
    end.

not_called() ->
    receive
        unexpected_callback -> erlang:error(unexpected_callback)
    after 0 -> ok
    end.

with_environment(Values, Fun) ->
    Names = [
        "GOOGLE_CLOUD_PROJECT",
        "GOOGLE_CLOUD_LOCATION",
        "AWS_REGION",
        "AWS_DEFAULT_REGION",
        "AWS_BEARER_TOKEN_BEDROCK",
        "AWS_BEDROCK_BASE_URL"
    ],
    Previous = [{Name, os:getenv(Name)} || Name <- Names],
    try
        lists:foreach(
            fun(Name) ->
                true = os:unsetenv(Name)
            end,
            Names
        ),
        lists:foreach(
            fun({Name, Value}) ->
                true = os:putenv(Name, Value)
            end,
            Values
        ),
        Result = Fun(),
        not_called(),
        Result
    after
        lists:foreach(
            fun
                ({Name, false}) ->
                    true = os:unsetenv(Name);
                ({Name, Value}) ->
                    true = os:putenv(Name, Value)
            end,
            Previous
        )
    end.
