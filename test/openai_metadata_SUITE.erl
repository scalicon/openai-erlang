%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_metadata_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([gcp/1, azure/1, rejection/1, failures/1, zero_budget/1]).

all() ->
    [gcp, azure, rejection, failures, zero_budget].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Saved = [{N, os:getenv(N)} || N <- ["OPENAI_CUSTOM_HEADERS", "OPENAI_BASE_URL"]],
    lists:foreach(
        fun({N, _}) ->
            true = os:unsetenv(N)
        end,
        Saved
    ),
    [{environment, Saved} | Config].

end_per_testcase(_, Config) ->
    ok = application:stop(openai),
    lists:foreach(
        fun
            ({N, false}) ->
                true = os:unsetenv(N);
            ({N, V}) ->
                true = os:putenv(N, V)
        end,
        proplists:get_value(environment, Config)
    ),
    ok.

gcp(_) ->
    {ok, Provider} = openai_auth:gcp_id_token_provider(#{audience => <<"fake-audience">>}),
    with_fixture(Provider, 200, <<"  fake-subject\n">>, fun(C) ->
        ?assertMatch({ok, #{}}, probe(C)),
        Metadata = observed(),
        ?assertEqual(<<"audience=fake-audience">>, maps:get(query, Metadata)),
        ?assertEqual(<<"Google">>, maps:get(<<"metadata-flavor">>, maps:get(headers, Metadata))),
        verify_no_account(Metadata),
        Exchange = observed(),
        ?assertEqual(
            <<"urn:ietf:params:oauth:token-type:id_token">>,
            maps:get(<<"subject_token_type">>, json:decode(maps:get(body, Exchange)))
        ),
        ?assertEqual(<<"Bearer fake-access">>, maps:get(authorization, observed()))
    end).

azure(_) ->
    {ok, Provider} = openai_auth:azure_managed_identity_token_provider(#{
        resource => <<"https://fake.invalid/">>,
        object_id => <<"object">>,
        client_id => <<"client">>,
        msi_res_id => <<"/fake/resource">>
    }),
    with_fixture(Provider, 200, <<"{\"access_token\":\"fake-subject\"}">>, fun(C) ->
        ?assertMatch({ok, #{}}, probe(C)),
        Metadata = observed(),
        Query = maps:from_list(uri_string:dissect_query(maps:get(query, Metadata))),
        ?assertEqual(<<"2018-02-01">>, maps:get(<<"api-version">>, Query)),
        ?assertEqual(<<"/fake/resource">>, maps:get(<<"msi_res_id">>, Query)),
        ?assertEqual(<<"true">>, maps:get(<<"metadata">>, maps:get(headers, Metadata))),
        verify_no_account(Metadata),
        Exchange = observed(),
        ?assertEqual(
            <<"fake-subject">>, maps:get(<<"subject_token">>, json:decode(maps:get(body, Exchange)))
        ),
        _ = observed()
    end).

rejection(_) ->
    lists:foreach(
        fun(URL) ->
            ?assertEqual({error, invalid_metadata_endpoint}, openai_metadata:endpoint(gcp, URL))
        end,
        [
            <<"http://localhost/computeMetadata/v1/instance/service-accounts/default/identity">>,
            <<"http://metadata.google.internal:81/computeMetadata/v1/instance/service-accounts/default/identity">>,
            <<"http://metadata.google.internal/computeMetadata/v1/../identity">>,
            <<"http://user@metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/identity">>,
            <<"http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/identity?x=1">>
        ]
    ),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        openai_auth:gcp_id_token_provider(#{endpoint => <<"http://localhost">>})
    ),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        openai_auth:azure_managed_identity_token_provider(#{proxy => <<"https://fake.invalid">>})
    ).

failures(_) ->
    {ok, Provider} = openai_auth:gcp_id_token_provider(),
    lists:foreach(
        fun({Status, Body}) ->
            with_fixture(Provider, Status, Body, fun(C) ->
                ?assertMatch({error, #{kind := subject_token_provider_failed}}, probe(C)),
                verify_no_account(observed()),
                receive
                    {fixture_request, _, _} -> error(unexpected_exchange_or_API)
                after 0 -> ok
                end
            end)
        end,
        [{403, <<"fake-private-error">>}, {302, <<>>}, {200, <<"   ">>}]
    ).

zero_budget(_) ->
    {ok, Provider} = openai_auth:gcp_id_token_provider(#{timeout => 0}),
    with_fixture(Provider, 200, <<"unused">>, fun(C) ->
        ?assertMatch({error, #{kind := subject_token_provider_failed}}, probe(C)),
        receive
            {fixture_request, _, _} -> error(zero_budget_sent)
        after 0 -> ok
        end
    end).

with_fixture(Provider, Status, Body, Fun) ->
    Kind = maps:get(kind, maps:get(metadata, Provider)),
    Path =
        case Kind of
            gcp -> <<"/computeMetadata/v1/instance/service-accounts/default/identity">>;
            azure -> <<"/metadata/identity/oauth2/token">>
        end,
    Meta = openai_https_fixture:start(#{
        plain_http => true,
        observer => self(),
        routes => #{Path => [step(Status, Body)]}
    }),
    API = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            <<"/oauth/token">> => [
                step(200, <<"{\"access_token\":\"fake-access\",\"expires_in\":3600}">>)
            ],
            <<"/v1/models">> => [step(200, <<"{}">>)]
        }
    }),
    try
        Before = children(),
        Identity = #{
            identity_provider_id => <<"idp_fake">>,
            service_account_id => <<"sa_fake">>,
            provider => Provider
        },
        {ok, C} = openai:new(#{
            workload_identity => Identity,
            base_url => <<(maps:get(url, API))/binary, "v1">>,
            tls => #{cacerts => maps:get(cacerts, API)},
            trust_env => false,
            default_headers => [{<<"X-Custom">>, <<"account-only">>}],
            organization => <<"fake-org">>,
            project => <<"fake-project">>,
            max_retries => 0
        }),
        [Pid] = children() -- Before,
        #{port := Port} = uri_string:parse(maps:get(url, Meta)),
        {ok, Source0} = openai_auth:source(Identity, #{
            token_exchange_url => <<(maps:get(url, API))/binary, "oauth/token">>,
            tls => #{cacerts => maps:get(cacerts, API)},
            trust_env => false
        }),
        Metadata = (maps:get(metadata, Provider))#{test_peer => {{127, 0, 0, 1}, Port}},
        Source = Source0#{identity := Identity#{provider := Provider#{metadata := Metadata}}},
        _ = sys:replace_state(Pid, fun(S) ->
            S#{config := (maps:get(config, S))#{auth_source := Source}}
        end),
        Monitor = monitor(process, Pid),
        try
            _ = Fun(C)
        after
            ok = openai:close(C),
            receive
                {'DOWN', Monitor, process, Pid, _} -> ok
            after 3000 -> error(cleanup_unconfirmed)
            end
        end
    after
        ok = openai_https_fixture:stop(API),
        ok = openai_https_fixture:stop(Meta)
    end.

step(Status, Body) ->
    #{
        response => #{
            status => Status,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"location">> => <<"https://never-follow.invalid/">>
            },
            body => Body
        }
    }.

verify_no_account(Info) ->
    Headers = maps:get(headers, Info),
    lists:foreach(
        fun(Name) ->
            ?assertNot(maps:is_key(Name, Headers))
        end,
        [
            <<"authorization">>,
            <<"proxy-authorization">>,
            <<"x-custom">>,
            <<"openai-organization">>,
            <<"openai-project">>
        ]
    ).

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 4000 -> error(missing_request)
    end.

probe(C) ->
    openai:get(C, <<"/models">>, #{response_mode => json, max_retries => 0}).

children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].
