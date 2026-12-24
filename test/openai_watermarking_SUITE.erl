%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_watermarking_SUITE).

-moduledoc "Controlled HTTPS contracts for organization/project watermarking, admin isolation and immutable results.".

-include_lib("stdlib/include/assert.hrl").

-export([all/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([organization/1, project/1, validation/1, admin_credentials/1]).

suite() ->
    [{timetrap, {seconds, 60}}].

all() ->
    [organization, project, validation, admin_credentials].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "Organization GET/POST preserve selected IDs and empty replacement across normal/raw/Body.".
organization(_Config) ->
    lists:foreach(
        fun(Kind) ->
            Initial = #{
                <<"object">> => <<"organization.text_watermarking">>,
                <<"enabled_model_ids">> => [<<"model_fixture">>]
            },
            Updated = Initial#{<<"enabled_model_ids">> := []},
            Path = <<"/v1/organization/text_watermarking">>,
            with_fixture(
                #{Path => [step(Initial), step(Updated)]},
                #{admin_api_key => <<"fake-watermark-admin">>},
                fun(Client) ->
                    Options = options(Kind, admin_text_watermarking),
                    {ok, First} = openai_admin_organization_text_watermarking:retrieve(
                        Client, Options
                    ),
                    request(<<"GET">>, Path, <<>>),
                    ?assertEqual(Initial, result(Kind, First)),
                    {ok, Second} = openai_admin_organization_text_watermarking:update(
                        Client, #{enabled_model_ids => []}, Options
                    ),
                    request(<<"POST">>, Path, #{<<"enabled_model_ids">> => []}),
                    ?assertEqual(Updated, result(Kind, Second))
                end
            )
        end,
        [normal, raw, body]
    ).

-doc "Project IDs are escaped; explicit organization inheritance and request omission are not rewritten.".
project(_Config) ->
    lists:foreach(
        fun(Kind) ->
            Initial = #{
                <<"object">> => <<"project.text_watermarking">>,
                <<"enabled_model_ids">> => [<<"model_fixture">>],
                <<"source">> => <<"project_override">>
            },
            Updated = Initial#{<<"source">> := <<"organization_default">>},
            Path = <<"/v1/organization/projects/proj%2Ffixture/text_watermarking">>,
            with_fixture(
                #{Path => [step(Initial), step(Updated)]},
                #{admin_api_key => <<"fake-watermark-admin">>},
                fun(Client) ->
                    Options = options(Kind, admin_projects_text_watermarking),
                    {ok, First} = openai_admin_organization_projects_text_watermarking:retrieve(
                        Client, <<"proj/fixture">>, Options
                    ),
                    request(<<"GET">>, Path, <<>>),
                    ?assertEqual(Initial, result(Kind, First)),
                    {ok, Second} = openai_admin_organization_projects_text_watermarking:update(
                        Client,
                        <<"proj/fixture">>,
                        #{source => <<"organization_default">>, enabled_model_ids => omit},
                        Options
                    ),
                    request(<<"POST">>, Path, #{<<"source">> => <<"organization_default">>}),
                    ?assertEqual(Updated, result(Kind, Second))
                end
            )
        end,
        [normal, raw, body]
    ).

-doc "Unknown fields, alias collisions and invalid IDs fail without HTTP or user-key callbacks.".
validation(_Config) ->
    Observer = self(),
    Credential = fun() ->
        Observer ! unexpected_credentials,
        <<"fake-watermark-admin">>
    end,
    with_fixture(#{}, #{api_key => Credential, admin_api_key => <<"fake-watermark-admin">>}, fun(
        Client
    ) ->
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_admin_organization_text_watermarking, update, [
                Client, #{unknown => true}
            ])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_admin_organization_text_watermarking:update(
                Client,
                #{enabled_model_ids => [], <<"enabled_model_ids">> => []}
            )
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai_admin_organization_projects_text_watermarking:retrieve(Client, <<>>)
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_admin_organization_projects_text_watermarking, update, [
                Client, undefined, #{}
            ])
        ),
        receive
            unexpected_credentials -> error(credentials_before_validation);
            {fixture_request, _, _} -> error(http_before_validation)
        after 0 -> ok
        end
    end).

-doc "An ordinary API key cannot authenticate these administrative endpoints.".
admin_credentials(_Config) ->
    with_fixture(#{}, #{api_key => <<"fake-watermark-user">>}, fun(Client) ->
        ?assertMatch(
            {error, #{kind := missing_credentials}},
            openai_admin_organization_text_watermarking:retrieve(Client)
        ),
        ?assertMatch(
            {error, #{kind := missing_credentials}},
            openai_admin_organization_projects_text_watermarking:retrieve(
                Client, <<"proj_fixture">>
            )
        ),
        receive
            {fixture_request, _, _} -> error(user_key_sent_to_admin_endpoint)
        after 0 -> ok
        end
    end).

options(normal, _) ->
    #{};
options(Kind, Mode) ->
    #{response_mode => {Kind, Mode}}.

step(Data) ->
    #{
        response => #{
            status => 200,
            body => iolist_to_binary(json:encode(Data)),
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_watermarking_fixture">>
            }
        }
    }.

request(Method, Path, Body) ->
    Info =
        receive
            {fixture_request, _, Captured} -> Captured
        after 3000 -> error(no_request)
        end,
    ?assertEqual(Method, maps:get(method, Info)),
    ?assertEqual(Path, maps:get(path, Info)),
    ?assertEqual(<<>>, maps:get(query, Info)),
    ?assertEqual(<<"Bearer fake-watermark-admin">>, maps:get(authorization, Info)),
    case Body of
        <<>> -> ?assertEqual(<<>>, maps:get(body, Info));
        _ -> ?assertEqual(Body, json:decode(maps:get(body, Info)))
    end.

result(Kind, Container) ->
    try
        Parse =
            case Kind of
                normal ->
                    fun() ->
                        {ok, Container}
                    end;
                raw ->
                    fun() ->
                        openai_response:parse(Container)
                    end;
                body ->
                    fun() ->
                        openai_body:parse(Container)
                    end
            end,
        {ok, Parsed} = Parse(),
        ?assertEqual({ok, Parsed}, Parse()),
        ?assertEqual(<<"req_watermarking_fixture">>, openai_response:request_id(Parsed)),
        openai_response:to_map(Parsed)
    after
        case Kind of
            body -> ok = openai_body:release(Container);
            _ -> ok
        end
    end.

with_fixture(Routes, Options, Fun) ->
    Fixture = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    try
        {ok, Client} = openai:new(
            maps:merge(
                #{
                    base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                    trust_env => false,
                    max_retries => 0,
                    total_timeout_ms => 5000,
                    tls => #{cacerts => maps:get(cacerts, Fixture)}
                },
                Options
            )
        ),
        try
            Fun(Client)
        after
            ok = openai:close(Client)
        end,
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end.

%% Deliberately invalid arguments cross the public type boundary.
boundary_call(Module, Function, Arguments) ->
    apply(Module, Function, Arguments).
