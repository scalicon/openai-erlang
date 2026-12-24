%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_usage).

-moduledoc "Finite admin.organization.usage resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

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

-type options() :: openai_request:resource_options().

%% Wire enum values: ["1m", "1h", "1d"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["project_id", "user_id", "api_key_id", "model"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: start_time.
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

-spec audio_speeches(openai:client(), audio_speeches_params()) -> openai:result().
audio_speeches(Client, Params) ->
    audio_speeches(Client, Params, #{}).

-doc "GET /organization/usage/audio_speeches; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec audio_transcriptions(openai:client(), audio_transcriptions_params()) -> openai:result().
audio_transcriptions(Client, Params) ->
    audio_transcriptions(Client, Params, #{}).

-doc "GET /organization/usage/audio_transcriptions; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec code_interpreter_sessions(openai:client(), code_interpreter_sessions_params()) ->
    openai:result().
code_interpreter_sessions(Client, Params) ->
    code_interpreter_sessions(Client, Params, #{}).

-doc "GET /organization/usage/code_interpreter_sessions; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec completions(openai:client(), completions_params()) -> openai:result().
completions(Client, Params) ->
    completions(Client, Params, #{}).

-doc "GET /organization/usage/completions; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec costs(openai:client(), costs_params()) -> openai:result().
costs(Client, Params) ->
    costs(Client, Params, #{}).

-doc "GET /organization/costs; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec decisions(openai:client(), decisions_params()) -> openai:result().
decisions(Client, Params) ->
    decisions(Client, Params, #{}).

-doc "GET /organization/usage/decisions; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec embeddings(openai:client(), embeddings_params()) -> openai:result().
embeddings(Client, Params) ->
    embeddings(Client, Params, #{}).

-doc "GET /organization/usage/embeddings; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec file_search_calls(openai:client(), file_search_calls_params()) -> openai:result().
file_search_calls(Client, Params) ->
    file_search_calls(Client, Params, #{}).

-doc "GET /organization/usage/file_search_calls; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec images(openai:client(), images_params()) -> openai:result().
images(Client, Params) ->
    images(Client, Params, #{}).

-doc "GET /organization/usage/images; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec moderations(openai:client(), moderations_params()) -> openai:result().
moderations(Client, Params) ->
    moderations(Client, Params, #{}).

-doc "GET /organization/usage/moderations; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec vector_stores(openai:client(), vector_stores_params()) -> openai:result().
vector_stores(Client, Params) ->
    vector_stores(Client, Params, #{}).

-doc "GET /organization/usage/vector_stores; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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

-spec web_search_calls(openai:client(), web_search_calls_params()) -> openai:result().
web_search_calls(Client, Params) ->
    web_search_calls(Client, Params, #{}).

-doc "GET /organization/usage/web_search_calls; required Params start_time; admin-only. Normal/raw/Body share existing lifecycle.".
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
