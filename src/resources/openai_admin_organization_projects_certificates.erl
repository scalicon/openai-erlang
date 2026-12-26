%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_certificates).

-moduledoc "Operations on admin.organization.projects.certificates: activate, deactivate, list. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([activate/3, activate/4, deactivate/3, deactivate/4, list/3, list/4]).

-export_type([options/0, activate_params/0, deactivate_params/0, list_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: certificate_ids.
-doc """
Request fields for the activate operation, separate from transport settings. Supported keys
include `certificate_ids`.
""".
-type activate_params() :: #{
    certificate_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: certificate_ids.
-doc """
Request fields for the deactivate operation, separate from transport settings. Supported keys
include `certificate_ids`.
""".
-type deactivate_params() :: #{
    certificate_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `order`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `activate(Client, ProjectId, Params, #{})`.".
-spec activate(openai:client(), binary(), activate_params()) -> openai_page:result().
activate(Client, ProjectId, Params) ->
    activate(Client, ProjectId, Params, #{}).

-doc """
`POST /organization/projects/{project_id}/certificates/activate`. Use an admin key and supply
`certificate_ids`. The result is a single page with no continuation. In Body mode, close the
handle after use.
""".
-spec activate(openai:client(), binary(), activate_params(), options()) -> openai_page:result().
activate(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/certificates/activate">>
            ],
            keys => [certificate_ids],
            required => [certificate_ids],
            schema =>
                <<"openai.types.admin.organization.projects.certificate_activate_params:CertificateActivateParams">>,
            mode => admin_projects_certificates_activate,
            page_kind => single,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[certificate_ids]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `deactivate(Client, ProjectId, Params, #{})`.".
-spec deactivate(openai:client(), binary(), deactivate_params()) -> openai_page:result().
deactivate(Client, ProjectId, Params) ->
    deactivate(Client, ProjectId, Params, #{}).

-doc """
`POST /organization/projects/{project_id}/certificates/deactivate`. Use an admin key and
supply `certificate_ids`. The result is a single page with no continuation. In Body mode,
close the handle after use.
""".
-spec deactivate(openai:client(), binary(), deactivate_params(), options()) -> openai_page:result().
deactivate(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/organization/projects/">>, #{id => ProjectId}, <<"/certificates/deactivate">>
            ],
            keys => [certificate_ids],
            required => [certificate_ids],
            schema =>
                <<"openai.types.admin.organization.projects.certificate_deactivate_params:CertificateDeactivateParams">>,
            mode => admin_projects_certificates_deactivate,
            page_kind => single,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[certificate_ids]],
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `list(Client, ProjectId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, ProjectId, Params) ->
    list(Client, ProjectId, Params, #{}).

-doc """
`GET /organization/projects/{project_id}/certificates`. Use an admin key. Fetch one page
without prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, ProjectId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/projects/">>, #{id => ProjectId}, <<"/certificates">>],
            keys => ['after', limit, order],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.certificate_list_params:CertificateListParams">>,
            mode => admin_projects_certificates_list,
            page_kind => conversation_cursor,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[]],
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).
