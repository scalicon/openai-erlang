%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_fine_tuning_jobs).

-moduledoc "Finite pinned fine_tuning.jobs API over existing Client/Response/Page/Body; no extra transport.".

-export([
    create/2, create/3,
    retrieve/2, retrieve/3,
    list/2, list/3,
    cancel/2, cancel/3,
    list_events/3, list_events/4,
    pause/2, pause/3,
    resume/2, resume/3
]).

-export_type([options/0, create_params/0, list_params/0, list_events_params/0]).

-type options() :: openai_request:resource_options().

%% Required keys across atom/binary spellings: model, training_file.
-type create_params() :: #{
    model => openai_request:named_value() | null | omit | undefined,
    training_file => binary() | null | omit | undefined,
    hyperparameters => openai_request:named_value() | null | omit | undefined,
    integrations => openai_request:named_value() | null | omit | undefined,
    metadata => openai_request:named_value() | null | omit | undefined,
    method => openai_request:named_value() | null | omit | undefined,
    seed => openai_request:named_value() | null | omit | undefined,
    suffix => openai_request:named_value() | null | omit | undefined,
    validation_file => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    metadata => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: none.
-type list_events_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /fine_tuning/jobs; normal/raw/Body share the Client pipeline. Required Params: model, training_file.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/fine_tuning/jobs">>],
            keys => [
                model,
                training_file,
                hyperparameters,
                integrations,
                metadata,
                method,
                seed,
                suffix,
                validation_file
            ],
            required => [model, training_file],
            schema => <<"openai.types.fine_tuning.job_create_params:JobCreateParams">>,
            mode => fine_tuning_job,
            page_kind => none,
            beta => false
        },
        Params,
        Options
    ).

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, FineTuningJobId) ->
    retrieve(Client, FineTuningJobId, #{}).

-doc "GET /fine_tuning/jobs/{fine_tuning_job_id}; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, FineTuningJobId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/fine_tuning/jobs/">>, #{id => FineTuningJobId}],
            keys => [],
            required => [],
            schema => raw,
            mode => fine_tuning_job,
            page_kind => none,
            beta => false
        },
        #{},
        Options
    ).

-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "GET /fine_tuning/jobs; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/fine_tuning/jobs">>],
            keys => ['after', limit, metadata],
            required => [],
            schema => <<"openai.types.fine_tuning.job_list_params:JobListParams">>,
            mode => fine_tuning_job,
            page_kind => cursor,
            beta => false
        },
        Params,
        Options
    ).

-spec cancel(openai:client(), binary()) -> openai:result().
cancel(Client, FineTuningJobId) ->
    cancel(Client, FineTuningJobId, #{}).

-doc "POST /fine_tuning/jobs/{fine_tuning_job_id}/cancel; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec cancel(openai:client(), binary(), options()) -> openai:result().
cancel(Client, FineTuningJobId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/fine_tuning/jobs/">>, #{id => FineTuningJobId}, <<"/cancel">>],
            keys => [],
            required => [],
            schema => raw,
            mode => fine_tuning_job,
            page_kind => none,
            beta => false
        },
        #{},
        Options
    ).

-spec list_events(openai:client(), binary(), list_events_params()) -> openai_page:result().
list_events(Client, FineTuningJobId, Params) ->
    list_events(Client, FineTuningJobId, Params, #{}).

-doc "GET /fine_tuning/jobs/{fine_tuning_job_id}/events; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec list_events(openai:client(), binary(), list_events_params(), options()) ->
    openai_page:result().
list_events(Client, FineTuningJobId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/fine_tuning/jobs/">>, #{id => FineTuningJobId}, <<"/events">>],
            keys => ['after', limit],
            required => [],
            schema => <<"openai.types.fine_tuning.job_list_events_params:JobListEventsParams">>,
            mode => fine_tuning_job_event,
            page_kind => cursor,
            beta => false
        },
        Params,
        Options
    ).

-spec pause(openai:client(), binary()) -> openai:result().
pause(Client, FineTuningJobId) ->
    pause(Client, FineTuningJobId, #{}).

-doc "POST /fine_tuning/jobs/{fine_tuning_job_id}/pause; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec pause(openai:client(), binary(), options()) -> openai:result().
pause(Client, FineTuningJobId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/fine_tuning/jobs/">>, #{id => FineTuningJobId}, <<"/pause">>],
            keys => [],
            required => [],
            schema => raw,
            mode => fine_tuning_job,
            page_kind => none,
            beta => false
        },
        #{},
        Options
    ).

-spec resume(openai:client(), binary()) -> openai:result().
resume(Client, FineTuningJobId) ->
    resume(Client, FineTuningJobId, #{}).

-doc "POST /fine_tuning/jobs/{fine_tuning_job_id}/resume; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec resume(openai:client(), binary(), options()) -> openai:result().
resume(Client, FineTuningJobId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/fine_tuning/jobs/">>, #{id => FineTuningJobId}, <<"/resume">>],
            keys => [],
            required => [],
            schema => raw,
            mode => fine_tuning_job,
            page_kind => none,
            beta => false
        },
        #{},
        Options
    ).
