%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(admin_organization).

-moduledoc """
Local administration example: own Group lifecycle, next-cursor Page, a read-only composite binding and a usage Body. No real credentials are read.

No cloud credentials are needed.

From the project root:

```text
$ rebar3 as test shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/sdk/admin_organization.erl").
3> admin_organization:run_local().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/admin_organization.erl").
admin_organization:run_local().
```

Example output:

````text
First groups page: #{<<"data">> =>
                         [#{<<"created_at">> => 1,
                            <<"id">> => <<"group-owned">>,
                            <<"name">> => <<"local-admin-group">>,
                            <<"object">> => <<"organization.group">>}],
                     <<"next">> => <<"next-local">>,
                     <<"object">> => <<"list">>}
% ...
````
""".

-export([run/2, run_local/0]).

-doc "Run the example with a temporary local fixture.".
-spec run_local() -> ok.
run_local() ->
    % The local fixture owns the group and usage data. No organization credentials are
    % needed.
    {ok, _} = application:ensure_all_started(cowboy),
    Group = #{
        <<"id">> => <<"group-owned">>,
        <<"name">> => <<"local-admin-group">>,
        <<"object">> => <<"organization.group">>,
        <<"created_at">> => 1
    },
    Updated = Group#{<<"name">> => <<"local-admin-renamed">>},
    MakeResponseStep = fun(Data) ->
        #{
            response => #{
                status => 200,
                headers => #{
                    <<"content-type">> => <<"application/json">>,
                    <<"x-request-id">> => <<"req_example">>
                },
                body => iolist_to_binary(json:encode(Data))
            }
        }
    end,
    Page = #{<<"object">> => <<"list">>, <<"data">> => [Group], <<"next">> => <<"next-local">>},
    Empty = Page#{<<"data">> => [], <<"next">> => null},
    Missing = #{
        response => #{
            status => 404,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => <<"{\"error\":{\"message\":\"not found\",\"type\":\"invalid_request_error\"}}">>
        }
    },
    Fixture = openai_https_fixture:start(#{
        routes => #{
            <<"/v1/organization/groups">> => [
                MakeResponseStep(Group), MakeResponseStep(Page), MakeResponseStep(Empty)
            ],
            <<"/v1/organization/groups/group-owned">> => [
                MakeResponseStep(Updated),
                MakeResponseStep(Updated),
                MakeResponseStep(#{<<"id">> => <<"group-owned">>, <<"deleted">> => true}),
                Missing
            ],
            <<"/v1/projects/proj-readonly/groups/group-readonly/roles/role-readonly">> =>
                [
                    MakeResponseStep(#{
                        <<"id">> => <<"role-readonly">>,
                        <<"name">> => <<"reader">>,
                        <<"permissions">> => []
                    })
                ],
            <<"/v1/organization/usage/completions">> =>
                [
                    MakeResponseStep(#{
                        <<"object">> => <<"page">>,
                        <<"data">> => [],
                        <<"has_more">> => false,
                        <<"next_page">> => null
                    })
                ]
        }
    }),
    CAFile = "_checkout/tmp/admin-example/ca.pem",
    ok = filelib:ensure_dir(CAFile),
    ok = file:write_file(
        CAFile,
        public_key:pem_encode(
            [
                {'Certificate', Certificate, not_encrypted}
             || Certificate <- maps:get(cacerts, Fixture)
            ]
        )
    ),
    try
        ok = run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai_https_fixture:stop(Fixture)
    end.

-doc "Local administration example: own Group lifecycle, next-cursor Page, a read-only composite binding and a usage Body. No real credentials are read.".
-spec run(binary(), file:filename_all()) -> ok.
run(BaseURL, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<>>,
        admin_api_key => <<"fake-example-admin">>,
        base_url => BaseURL,
        tls => #{cacertfile => unicode:characters_to_binary(CAFile)},
        trust_env => false,
        max_retries => 0,
        follow_redirects => false
    }),
    try
        {ok, RawResponse} = openai_admin_organization_groups:create(
            Client,
            #{name => <<"local-admin-group">>},
            #{response_mode => {raw, admin_groups_create}}
        ),
        %% Obtain the acknowledged new ID before subsequent model assertions.
        #{<<"id">> := GroupID} = json:decode(openai_response:body(RawResponse)),
        try
            {ok, Created} = openai_response:parse(RawResponse),
            {ok, Created} = openai_response:parse(RawResponse),
            {ok, Page} = openai_admin_organization_groups:list(Client, #{limit => 1}),
            io:format("First groups page: ~p~n", [openai_page:to_map(Page)]),
            {ok, Next} = openai_page:get_next_page(Page),
            io:format("Next groups page: ~p~n", [openai_page:to_map(Next)]),
            {ok, UpdateBody} = openai_admin_organization_groups:update(
                Client,
                GroupID,
                #{name => <<"local-admin-renamed">>},
                #{response_mode => {body, admin_groups_update}}
            ),
            try
                {ok, Updated} = openai_body:parse(UpdateBody),
                {ok, Updated} = openai_body:parse(UpdateBody),
                io:format("Updated group: ~p~n", [openai_response:to_map(Updated)])
            after
                ok = openai_body:release(UpdateBody)
            end,
            {ok, _} = openai_admin_organization_groups:retrieve(Client, GroupID),
            %% This binding already exists in the local fixture. No grant/attach
            %% call is made, and it is separate from our newly created Group.
            {ok, Binding} = openai_admin_organization_projects_groups_roles:retrieve(
                Client,
                #{
                    project_id => <<"proj-readonly">>,
                    group_id => <<"group-readonly">>,
                    role_id => <<"role-readonly">>
                }
            ),
            io:format("Read-only binding: ~p~n", [openai_response:to_map(Binding)]),
            ok
        after
            {ok, DeletedRaw} = openai_admin_organization_groups:delete(
                Client,
                GroupID,
                #{response_mode => {raw, admin_groups_delete}}
            ),
            {ok, Deleted} = openai_response:parse(DeletedRaw),
            {ok, Deleted} = openai_response:parse(DeletedRaw),
            #{<<"deleted">> := true, <<"id">> := GroupID} = openai_response:to_map(Deleted),
            {error, #{status := 404}} = openai_admin_organization_groups:retrieve(Client, GroupID)
        end,
        usage_after_close(Client)
    after
        ok = openai:close(Client)
    end.

-doc "Check usage body ownership after closing the client.".
-spec usage_after_close(openai:client()) -> ok.
usage_after_close(Client) ->
    {ok, Body} = openai_admin_organization_usage:completions(
        Client,
        #{start_time => 0, end_time => 86400},
        #{response_mode => {body, admin_usage_completions}}
    ),
    try
        {ok, Usage} = openai_body:parse(Body),
        io:format("Usage metadata: ~p~n", [openai_body:metadata(Body)]),
        ok = openai_body:close(Body),
        ok = openai:close(Client),
        {ok, Usage} = openai_body:parse(Body),
        io:format("Retained usage model: ~p~n", [openai_response:to_map(Usage)]),
        ok
    after
        ok = openai_body:release(Body)
    end.
