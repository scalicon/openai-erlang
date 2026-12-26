%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_text_watermarking).

-moduledoc "Organization text-watermarking configuration through the shared admin-authenticated HTTP pipeline.".

-export([retrieve/1, retrieve/2, update/2, update/3]).

-export_type([options/0, update_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `enabled_model_ids`.
""".
-type update_params() :: #{
    enabled_model_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Retrieve the organization's text-watermarking configuration; requires admin credentials.
Equivalent to `retrieve(Client, #{})`.
""".
-spec retrieve(openai:client()) -> openai:result().
retrieve(Client) ->
    retrieve(Client, #{}).

-doc "Fetch the selected organization text watermarking using per-call request options.".
-spec retrieve(openai:client(), options()) -> openai:result().
retrieve(Client, Options) ->
    request(Client, get, #{}, Options).

-doc """
Replace selected model IDs; an empty list disables watermarking. Server policy validates the
selection. Equivalent to `update(Client, Params, #{})`.
""".
-spec update(openai:client(), update_params()) -> openai:result().
update(Client, Params) ->
    update(Client, Params, #{}).

-doc "Apply the supplied changes to the selected organization text watermarking.".
-spec update(openai:client(), update_params(), options()) -> openai:result().
update(Client, Params, Options) ->
    request(Client, post, Params, Options).

%% Build the organization text watermarking route and dispatch with the operation’s
%% authentication and response mode.
-spec request(openai:client(), get | post | delete, update_params(), options()) ->
    openai:result() | openai_page:result().
request(Client, Method, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => Method,
            path => [<<"/organization/text_watermarking">>],
            keys => [enabled_model_ids],
            required => [],
            schema =>
                <<"openai.types.admin.organization.text_watermarking_update_params:TextWatermarkingUpdateParams">>,
            mode => admin_text_watermarking,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
