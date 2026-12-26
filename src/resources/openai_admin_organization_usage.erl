%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_usage).

-moduledoc "Operations on admin.organization.usage: audio_speeches, audio_transcriptions, code_interpreter_sessions, completions, costs, decisions, embeddings, file_search_calls, images, moderations, vector_stores, web_search_calls. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([
    audio_speeches/2, audio_speeches/3,
    audio_transcriptions/2, audio_transcriptions/3,
    code_interpreter_sessions/2, code_interpreter_sessions/3,
    completions/2, completions/3,
    costs/2, costs/3,
    decisions/2, decisions/3,
    embeddings/2, embeddings/3,
    file_search_calls/2, file_search_calls/3,
    images/2, images/3,
    moderations/2, moderations/3,
    vector_stores/2, vector_stores/3,
    web_search_calls/2, web_search_calls/3
]).

-export_type([
    options/0,
    audio_speeches_params/0,
    audio_transcriptions_params/0,
    code_interpreter_sessions_params/0,
    completions_params/0,
    costs_params/0,
    decisions_params/0,
    embeddings_params/0,
    file_search_calls_params/0,
    images_params/0,
    moderations_params/0,
    vector_stores_params/0,
    web_search_calls_params/0
]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "api_key_id", "model"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the audio speeches operation, separate from transport settings. Supported
keys include `start_time`, `api_key_ids`, `bucket_width`, `end_time`.
""".
-type audio_speeches_params() :: #{
    start_time => integer() | omit | undefined,
    api_key_ids => [binary()] | omit | undefined,
    bucket_width => binary() | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    models => [binary()] | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    user_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "api_key_id", "model"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the audio transcriptions operation, separate from transport settings.
Supported keys include `start_time`, `api_key_ids`, `bucket_width`, `end_time`.
""".
-type audio_transcriptions_params() :: #{
    start_time => integer() | omit | undefined,
    api_key_ids => [binary()] | omit | undefined,
    bucket_width => binary() | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    models => [binary()] | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    user_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the code interpreter sessions operation, separate from transport settings.
Supported keys include `start_time`, `bucket_width`, `end_time`, `group_by`.
""".
-type code_interpreter_sessions_params() :: #{
    start_time => integer() | omit | undefined,
    bucket_width => binary() | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "api_key_id", "model", "batch", "service_tier", "api_source"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the completions operation, separate from transport settings. Supported keys
include `api_source`, `start_time`, `api_key_ids`, `batch`.
""".
-type completions_params() :: #{
    api_source => binary() | omit | undefined,
    start_time => integer() | omit | undefined,
    api_key_ids => [binary()] | omit | undefined,
    batch => boolean() | omit | undefined,
    bucket_width => binary() | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    models => [binary()] | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    user_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "line_item", "api_key_id", "api_source"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the costs operation, separate from transport settings. Supported keys
include `api_source`, `model_families`, `start_time`, `api_key_ids`.
""".
-type costs_params() :: #{
    api_source => binary() | omit | undefined,
    model_families => binary() | [binary()] | omit | undefined,
    start_time => integer() | omit | undefined,
    api_key_ids => [binary()] | omit | undefined,
    bucket_width => binary() | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    line_items => [binary()] | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "api_key_id", "model", "batch", "service_tier", "api_source"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the decisions operation, separate from transport settings. Supported keys
include `start_time`, `api_key_ids`, `batch`, `bucket_width`.
""".
-type decisions_params() :: #{
    start_time => integer() | omit | undefined,
    api_key_ids => [binary()] | null | omit | undefined,
    batch => boolean() | null | omit | undefined,
    bucket_width => binary() | null | omit | undefined,
    end_time => integer() | null | omit | undefined,
    group_by => [binary()] | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    models => [binary()] | null | omit | undefined,
    page => binary() | null | omit | undefined,
    project_ids => [binary()] | null | omit | undefined,
    user_ids => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "api_key_id", "model"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the embeddings operation, separate from transport settings. Supported keys
include `start_time`, `api_key_ids`, `bucket_width`, `end_time`.
""".
-type embeddings_params() :: #{
    start_time => integer() | omit | undefined,
    api_key_ids => [binary()] | omit | undefined,
    bucket_width => binary() | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    models => [binary()] | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    user_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "api_key_id", "vector_store_id"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the file search calls operation, separate from transport settings. Supported
keys include `start_time`, `api_key_ids`, `bucket_width`, `end_time`.
""".
-type file_search_calls_params() :: #{
    start_time => integer() | omit | undefined,
    api_key_ids => [binary()] | omit | undefined,
    bucket_width => binary() | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    user_ids => [binary()] | omit | undefined,
    vector_store_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "api_key_id", "model", "size", "source"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["256x256", "512x512", "1024x1024", "1792x1792", "1024x1792"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["image.generation", "image.edit", "image.variation"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the images operation, separate from transport settings. Supported keys
include `start_time`, `api_key_ids`, `bucket_width`, `end_time`.
""".
-type images_params() :: #{
    start_time => integer() | omit | undefined,
    api_key_ids => [binary()] | omit | undefined,
    bucket_width => binary() | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    models => [binary()] | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    sizes => [binary()] | omit | undefined,
    sources => [binary()] | omit | undefined,
    user_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "api_key_id", "model"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the moderations operation, separate from transport settings. Supported keys
include `start_time`, `api_key_ids`, `bucket_width`, `end_time`.
""".
-type moderations_params() :: #{
    start_time => integer() | omit | undefined,
    api_key_ids => [binary()] | omit | undefined,
    bucket_width => binary() | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    models => [binary()] | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    user_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the vector stores operation, separate from transport settings. Supported
keys include `start_time`, `bucket_width`, `end_time`, `group_by`.
""".
-type vector_stores_params() :: #{
    start_time => integer() | omit | undefined,
    bucket_width => binary() | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "medium", "high"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "api_key_id", "model", "context_level", "api_source"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
-doc """
Request fields for the web search calls operation, separate from transport settings. Supported
keys include `start_time`, `api_key_ids`, `bucket_width`, `context_levels`.
""".
-type web_search_calls_params() :: #{
    start_time => integer() | omit | undefined,
    api_key_ids => [binary()] | omit | undefined,
    bucket_width => binary() | omit | undefined,
    context_levels => [binary()] | omit | undefined,
    end_time => integer() | omit | undefined,
    group_by => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    models => [binary()] | omit | undefined,
    page => binary() | omit | undefined,
    project_ids => [binary()] | omit | undefined,
    user_ids => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `audio_speeches(Client, Params, #{})`.".
-spec audio_speeches(openai:client(), audio_speeches_params()) -> openai:result().
audio_speeches(Client, Params) ->
    audio_speeches(Client, Params, #{}).

-doc """
`GET /organization/usage/audio_speeches`. Use an admin key and supply `start_time`. In Body
mode, close the handle after use.
""".
-spec audio_speeches(openai:client(), audio_speeches_params(), options()) -> openai:result().
audio_speeches(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/audio_speeches">>],
            keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            required => [start_time],
            schema =>
                <<"openai.types.admin.organization.usage_audio_speeches_params:UsageAudioSpeechesParams">>,
            mode => admin_usage_audio_speeches,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `audio_transcriptions(Client, Params, #{})`.".
-spec audio_transcriptions(openai:client(), audio_transcriptions_params()) -> openai:result().
audio_transcriptions(Client, Params) ->
    audio_transcriptions(Client, Params, #{}).

-doc """
`GET /organization/usage/audio_transcriptions`. Use an admin key and supply `start_time`. In
Body mode, close the handle after use.
""".
-spec audio_transcriptions(openai:client(), audio_transcriptions_params(), options()) ->
    openai:result().
audio_transcriptions(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/audio_transcriptions">>],
            keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            required => [start_time],
            schema =>
                <<"openai.types.admin.organization.usage_audio_transcriptions_params:UsageAudioTranscriptionsParams">>,
            mode => admin_usage_audio_transcriptions,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `code_interpreter_sessions(Client, Params, #{})`.".
-spec code_interpreter_sessions(openai:client(), code_interpreter_sessions_params()) ->
    openai:result().
code_interpreter_sessions(Client, Params) ->
    code_interpreter_sessions(Client, Params, #{}).

-doc """
`GET /organization/usage/code_interpreter_sessions`. Use an admin key and supply `start_time`.
In Body mode, close the handle after use.
""".
-spec code_interpreter_sessions(openai:client(), code_interpreter_sessions_params(), options()) ->
    openai:result().
code_interpreter_sessions(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/code_interpreter_sessions">>],
            keys => [start_time, bucket_width, end_time, group_by, limit, page, project_ids],
            required => [start_time],
            schema =>
                <<"openai.types.admin.organization.usage_code_interpreter_sessions_params:UsageCodeInterpreterSessionsParams">>,
            mode => admin_usage_code_interpreter_sessions,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [start_time, bucket_width, end_time, group_by, limit, page, project_ids],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `completions(Client, Params, #{})`.".
-spec completions(openai:client(), completions_params()) -> openai:result().
completions(Client, Params) ->
    completions(Client, Params, #{}).

-doc """
`GET /organization/usage/completions`. Use an admin key and supply `start_time`. In Body mode,
close the handle after use.
""".
-spec completions(openai:client(), completions_params(), options()) -> openai:result().
completions(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/completions">>],
            keys => [
                api_source,
                start_time,
                api_key_ids,
                batch,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            required => [start_time],
            schema =>
                <<"openai.types.admin.organization.usage_completions_params:UsageCompletionsParams">>,
            mode => admin_usage_completions,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [
                api_source,
                start_time,
                api_key_ids,
                batch,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `costs(Client, Params, #{})`.".
-spec costs(openai:client(), costs_params()) -> openai:result().
costs(Client, Params) ->
    costs(Client, Params, #{}).

-doc """
`GET /organization/costs`. Use an admin key and supply `start_time`. In Body mode, close the
handle after use.
""".
-spec costs(openai:client(), costs_params(), options()) -> openai:result().
costs(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/costs">>],
            keys => [
                api_source,
                model_families,
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                line_items,
                page,
                project_ids
            ],
            required => [start_time],
            schema => <<"openai.types.admin.organization.usage_costs_params:UsageCostsParams">>,
            mode => admin_usage_costs,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [
                api_source,
                model_families,
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                line_items,
                page,
                project_ids
            ],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `decisions(Client, Params, #{})`.".
-spec decisions(openai:client(), decisions_params()) -> openai:result().
decisions(Client, Params) ->
    decisions(Client, Params, #{}).

-doc """
`GET /organization/usage/decisions`. Use an admin key and supply `start_time`. In Body mode,
close the handle after use.
""".
-spec decisions(openai:client(), decisions_params(), options()) -> openai:result().
decisions(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/decisions">>],
            keys => [
                start_time,
                api_key_ids,
                batch,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            required => [start_time],
            schema =>
                <<"openai.types.admin.organization.usage_decisions_params:UsageDecisionsParams">>,
            mode => admin_usage_decisions,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [
                start_time,
                api_key_ids,
                batch,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `embeddings(Client, Params, #{})`.".
-spec embeddings(openai:client(), embeddings_params()) -> openai:result().
embeddings(Client, Params) ->
    embeddings(Client, Params, #{}).

-doc """
`GET /organization/usage/embeddings`. Use an admin key and supply `start_time`. In Body mode,
close the handle after use.
""".
-spec embeddings(openai:client(), embeddings_params(), options()) -> openai:result().
embeddings(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/embeddings">>],
            keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            required => [start_time],
            schema =>
                <<"openai.types.admin.organization.usage_embeddings_params:UsageEmbeddingsParams">>,
            mode => admin_usage_embeddings,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `file_search_calls(Client, Params, #{})`.".
-spec file_search_calls(openai:client(), file_search_calls_params()) -> openai:result().
file_search_calls(Client, Params) ->
    file_search_calls(Client, Params, #{}).

-doc """
`GET /organization/usage/file_search_calls`. Use an admin key and supply `start_time`. In Body
mode, close the handle after use.
""".
-spec file_search_calls(openai:client(), file_search_calls_params(), options()) -> openai:result().
file_search_calls(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/file_search_calls">>],
            keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                page,
                project_ids,
                user_ids,
                vector_store_ids
            ],
            required => [start_time],
            schema =>
                <<"openai.types.admin.organization.usage_file_search_calls_params:UsageFileSearchCallsParams">>,
            mode => admin_usage_file_search_calls,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                page,
                project_ids,
                user_ids,
                vector_store_ids
            ],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `images(Client, Params, #{})`.".
-spec images(openai:client(), images_params()) -> openai:result().
images(Client, Params) ->
    images(Client, Params, #{}).

-doc """
`GET /organization/usage/images`. Use an admin key and supply `start_time`. In Body mode, close
the handle after use.
""".
-spec images(openai:client(), images_params(), options()) -> openai:result().
images(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/images">>],
            keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                sizes,
                sources,
                user_ids
            ],
            required => [start_time],
            schema => <<"openai.types.admin.organization.usage_images_params:UsageImagesParams">>,
            mode => admin_usage_images,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                sizes,
                sources,
                user_ids
            ],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `moderations(Client, Params, #{})`.".
-spec moderations(openai:client(), moderations_params()) -> openai:result().
moderations(Client, Params) ->
    moderations(Client, Params, #{}).

-doc """
`GET /organization/usage/moderations`. Use an admin key and supply `start_time`. In Body mode,
close the handle after use.
""".
-spec moderations(openai:client(), moderations_params(), options()) -> openai:result().
moderations(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/moderations">>],
            keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            required => [start_time],
            schema =>
                <<"openai.types.admin.organization.usage_moderations_params:UsageModerationsParams">>,
            mode => admin_usage_moderations,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [
                start_time,
                api_key_ids,
                bucket_width,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `vector_stores(Client, Params, #{})`.".
-spec vector_stores(openai:client(), vector_stores_params()) -> openai:result().
vector_stores(Client, Params) ->
    vector_stores(Client, Params, #{}).

-doc """
`GET /organization/usage/vector_stores`. Use an admin key and supply `start_time`. In Body
mode, close the handle after use.
""".
-spec vector_stores(openai:client(), vector_stores_params(), options()) -> openai:result().
vector_stores(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/vector_stores">>],
            keys => [start_time, bucket_width, end_time, group_by, limit, page, project_ids],
            required => [start_time],
            schema =>
                <<"openai.types.admin.organization.usage_vector_stores_params:UsageVectorStoresParams">>,
            mode => admin_usage_vector_stores,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [start_time, bucket_width, end_time, group_by, limit, page, project_ids],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `web_search_calls(Client, Params, #{})`.".
-spec web_search_calls(openai:client(), web_search_calls_params()) -> openai:result().
web_search_calls(Client, Params) ->
    web_search_calls(Client, Params, #{}).

-doc """
`GET /organization/usage/web_search_calls`. Use an admin key and supply `start_time`. In Body
mode, close the handle after use.
""".
-spec web_search_calls(openai:client(), web_search_calls_params(), options()) -> openai:result().
web_search_calls(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/usage/web_search_calls">>],
            keys => [
                start_time,
                api_key_ids,
                bucket_width,
                context_levels,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            required => [start_time],
            schema =>
                <<"openai.types.admin.organization.usage_web_search_calls_params:UsageWebSearchCallsParams">>,
            mode => admin_usage_web_search_calls,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            required_param_sets => [[start_time]],
            query_keys => [
                start_time,
                api_key_ids,
                bucket_width,
                context_levels,
                end_time,
                group_by,
                limit,
                models,
                page,
                project_ids,
                user_ids
            ],
            encoding => json
        },
        Params,
        Options
    ).
