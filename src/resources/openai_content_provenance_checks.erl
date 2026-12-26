%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_content_provenance_checks).

-moduledoc "Operations on content_provenance_checks: create. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([create/2, create/3]).

-export_type([options/0, create_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: file.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `file`.
""".
-type create_params() :: #{
    file => openai_upload:part() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /content_provenance_checks`. Use bearer authentication and supply `file`. In Body mode,
close the handle after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/content_provenance_checks">>],
            keys => [file],
            required => [file],
            schema =>
                <<"openai.types.content_provenance_check_create_params:ContentProvenanceCheckCreateParams">>,
            mode => content_provenance_check,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => {multipart, [file]}
        },
        Params,
        Options
    ).
