%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_fine_tuning_jobs_checkpoints).

-moduledoc """
Fine-tuning job checkpoints. Deprecated by OpenAI.
Retained for compatibility with 0.1.0. Availability depends on the provider.
""".

-export([list/3, list/4]).

-deprecated([
    {list, 3, "Deprecated by OpenAI."},
    {list, 4, "Deprecated by OpenAI."}
]).

-export_type([options/0, list_params/0]).

-doc "Request overrides including headers, timeout and response mode.".
-type options() :: openai_request:resource_options().

-doc "Page size, cursor and optional filters.".
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Deprecated by OpenAI. List with default request options.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, FineTuningJobId, Params) ->
    list(Client, FineTuningJobId, Params, #{}).

-doc "Deprecated by OpenAI. GET /fine_tuning/jobs/{fine_tuning_job_id}/checkpoints; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, FineTuningJobId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/fine_tuning/jobs/">>, #{id => FineTuningJobId}, <<"/checkpoints">>],
            keys => ['after', limit],
            required => [],
            schema =>
                <<"openai.types.fine_tuning.jobs.checkpoint_list_params:CheckpointListParams">>,
            mode => fine_tuning_job_checkpoint,
            page_kind => cursor,
            beta => false
        },
        Params,
        Options
    ).
