%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_text_watermarking).

-moduledoc "Project text-watermarking configuration and explicit organization inheritance over the admin HTTP pipeline.".

-export([retrieve/2, retrieve/3, update/3, update/4]).

-export_type([options/0, update_params/0]).

-type options() :: openai_request:resource_options().

%% source wire values: organization_default or project_override.
-type update_params() :: #{
    enabled_model_ids => [binary()] | omit | undefined,
    source => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Retrieve a project's effective text-watermarking configuration.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, ProjectID) ->
    retrieve(Client, ProjectID, #{}).

-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, ProjectID, Options) ->
    request(Client, get, ProjectID, #{}, Options).

-doc "Select a project override, or restore organization_default inheritance without a model list.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, ProjectID, Params) ->
    update(Client, ProjectID, Params, #{}).

-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, ProjectID, Params, Options) ->
    request(Client, post, ProjectID, Params, Options).

request(Client, Method, ProjectID, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => Method,
            path => [<<"/organization/projects/">>, #{id => ProjectID}, <<"/text_watermarking">>],
            keys => [enabled_model_ids, source],
            required => [],
            schema =>
                <<"openai.types.admin.organization.projects.text_watermarking_update_params:TextWatermarkingUpdateParams">>,
            mode => admin_projects_text_watermarking,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
