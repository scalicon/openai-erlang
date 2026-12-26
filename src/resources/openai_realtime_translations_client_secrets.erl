%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_translations_client_secrets).

-moduledoc "Operations on realtime.translations.client_secrets: create. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([create/2, create/3]).

-export_type([options/0, create_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: session.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `session`, `expires_after`.
""".
-type create_params() :: #{
    session =>
        realtime_translation_session_create_request_param__realtime_translation_session_create_request_param()
        | omit
        | undefined,
    expires_after => client_secret_create_params__expires_after() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_translation_session_create_request_param__realtime_translation_session_create_request_param() :: #{
    model => binary() | omit | undefined,
    audio => realtime_translation_session_create_request_param__audio() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type client_secret_create_params__expires_after() :: #{
    anchor => binary() | omit | undefined,
    seconds => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_translation_session_create_request_param__audio() :: #{
    input => realtime_translation_session_create_request_param__audio_input() | omit | undefined,
    output =>
        realtime_translation_session_create_request_param__audio_output() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_translation_session_create_request_param__audio_input() :: #{
    noise_reduction =>
        realtime_translation_session_create_request_param__audio_input_noise_reduction()
        | null
        | omit
        | undefined,
    transcription =>
        realtime_translation_session_create_request_param__audio_input_transcription()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_translation_session_create_request_param__audio_output() :: #{
    language => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_translation_session_create_request_param__audio_input_noise_reduction() :: #{
    type => binary() | omit | undefined,
    strength => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_translation_session_create_request_param__audio_input_transcription() :: #{
    model => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /realtime/translations/client_secrets`. Use bearer authentication and supply `session`.
In Body mode, close the handle after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/realtime/translations/client_secrets">>],
            keys => [session, expires_after],
            required => [session],
            schema =>
                <<"openai.types.realtime.translations.client_secret_create_params:ClientSecretCreateParams">>,
            mode => realtime_translation_client_secret_create_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
