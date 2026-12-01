%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_fine_tuning_alpha_graders).

-moduledoc "Finite pinned fine_tuning.alpha.graders API over existing Client/Response/Page/Body; no extra transport.".

-export([run/2, run/3, validate/2, validate/3]).

-export_type([options/0, run_params/0, validate_params/0]).

-type options() :: openai_request:resource_options().

%% Required keys across atom/binary spellings: grader, model_sample.
-type run_params() :: #{
    grader => openai_request:named_value() | null | omit | undefined,
    model_sample => binary() | null | omit | undefined,
    item => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: grader.
-type validate_params() :: #{
    grader => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec run(openai:client(), run_params()) -> openai:result().
run(Client, Params) ->
    run(Client, Params, #{}).

-doc "POST /fine_tuning/alpha/graders/run; normal/raw/Body share the Client pipeline. Required Params: grader, model_sample.".
-spec run(openai:client(), run_params(), options()) -> openai:result().
run(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/fine_tuning/alpha/graders/run">>],
            keys => [grader, model_sample, item],
            required => [grader, model_sample],
            schema => <<"openai.types.fine_tuning.alpha.grader_run_params:GraderRunParams">>,
            mode => grader_run_response,
            page_kind => none,
            beta => false
        },
        Params,
        Options
    ).

-spec validate(openai:client(), validate_params()) -> openai:result().
validate(Client, Params) ->
    validate(Client, Params, #{}).

-doc "POST /fine_tuning/alpha/graders/validate; normal/raw/Body share the Client pipeline. Required Params: grader.".
-spec validate(openai:client(), validate_params(), options()) -> openai:result().
validate(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/fine_tuning/alpha/graders/validate">>],
            keys => [grader],
            required => [grader],
            schema =>
                <<"openai.types.fine_tuning.alpha.grader_validate_params:GraderValidateParams">>,
            mode => grader_validate_response,
            page_kind => none,
            beta => false
        },
        Params,
        Options
    ).
