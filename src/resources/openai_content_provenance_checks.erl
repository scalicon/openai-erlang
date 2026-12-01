%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_content_provenance_checks).

-moduledoc "Finite content_provenance_checks resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/2, create/3]).

-export_type([options/0, create_params/0]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: file.
-type create_params() :: #{
    file => openai_upload:part() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /content_provenance_checks; required Params file; bearer-only. Normal/raw/Body share existing lifecycle.".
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
