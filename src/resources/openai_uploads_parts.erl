%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_uploads_parts).

-moduledoc "Pinned finite uploads.parts resources over the existing Client/Response/multipart pipeline.".

-export([create/3, create/4]).

-export_type([params/0, options/0, result/0]).
-export_type([create_params/0]).

-type object_value() ::
    openai_request:json_value() | #{atom() | binary() => object_value()} | [object_value()].
%% Finite named request contracts. All names also accept their binary spelling;
%% the builder rejects unknown names and atom/binary collisions before credentials.
%% omit/undefined omit a value; null is supplied JSON null, without server-policy
%% validation. Required groups below are checked independently of optional fields.
% create: required data.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `data`.
""".
-type create_params() :: #{
    data => openai_request:json_value() | object_value() | null | omit | undefined,
    binary() => object_value() | openai_upload:part() | [openai_upload:part()] | omit | undefined
}.
-doc "Resource arguments for uploads parts requests before wire encoding.".
-type params() :: create_params().
-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().
-doc "Successful uploads parts operation in the requested response mode or a public error.".
-type result() :: openai:result() | openai_page:result().

-doc "Equivalent to `create(Client, ID, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> result().
create(Client, ID, Params) ->
    create(Client, ID, Params, #{}).

-doc "Pinned uploads.parts.create; POST /uploads/{upload_id}/parts. Named fields: data.".
-spec create(openai:client(), binary(), create_params(), options()) -> result().
create(Client, ID, Params, Options) ->
    openai:request_resource(
        Client,
        #{
            method => post,
            path => {<<"/uploads/">>, <<"/parts">>},
            resource_id => ID,
            allowed_params => [data],
            required_param_sets => [[data]],
            response_kind => upload_part,
            file_fields => [data],
            encoding => multipart,
            body_policy => always
        },
        Params,
        Options
    ).
