%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(openai_evals).

-moduledoc "Finite evals resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([
    create/2, create/3,
    delete/2, delete/3,
    list/2, list/3,
    retrieve/2, retrieve/3,
    update/3, update/4
]).

-export_type([options/0, create_params/0, list_params/0, update_params/0]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: data_source_config, testing_criteria.
-type create_params() :: #{
    data_source_config =>
        eval_create_params__data_source_config_custom()
        | eval_create_params__data_source_config_logs()
        | eval_create_params__data_source_config_stored_completions()
        | omit
        | undefined,
    testing_criteria =>
        [
            eval_create_params__testing_criterion_label_model()
            | string_check_grader_param__string_check_grader_param()
            | eval_create_params__testing_criterion_text_similarity()
            | eval_create_params__testing_criterion_python()
            | eval_create_params__testing_criterion_score_model()
        ]
        | omit
        | undefined,
    metadata => #{binary() => binary()} | null | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    order_by => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-type update_params() :: #{
    metadata => #{binary() => binary()} | null | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__data_source_config_custom() :: #{
    item_schema => #{binary() => openai_request:named_value()} | omit | undefined,
    type => binary() | omit | undefined,
    include_sample_schema => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__data_source_config_logs() :: #{
    type => binary() | omit | undefined,
    metadata => #{binary() => openai_request:named_value()} | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__data_source_config_stored_completions() :: #{
    type => binary() | omit | undefined,
    metadata => #{binary() => openai_request:named_value()} | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__testing_criterion_label_model() :: #{
    input =>
        [
            eval_create_params__testing_criterion_label_model_input_simple_input_message()
            | eval_create_params__testing_criterion_label_model_input_eval_item()
        ]
        | omit
        | undefined,
    labels => [binary()] | omit | undefined,
    model => binary() | omit | undefined,
    name => binary() | omit | undefined,
    passing_labels => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type string_check_grader_param__string_check_grader_param() :: #{
    input => binary() | omit | undefined,
    name => binary() | omit | undefined,
    operation => binary() | omit | undefined,
    reference => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__testing_criterion_text_similarity() :: #{
    evaluation_metric => binary() | omit | undefined,
    input => binary() | omit | undefined,
    name => binary() | omit | undefined,
    reference => binary() | omit | undefined,
    type => binary() | omit | undefined,
    pass_threshold => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__testing_criterion_python() :: #{
    name => binary() | omit | undefined,
    source => binary() | omit | undefined,
    type => binary() | omit | undefined,
    image_tag => binary() | omit | undefined,
    pass_threshold => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__testing_criterion_score_model() :: #{
    input => [score_model_grader_param__input()] | omit | undefined,
    model => binary() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    range => [number()] | omit | undefined,
    sampling_params => score_model_grader_param__sampling_params() | omit | undefined,
    pass_threshold => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__testing_criterion_label_model_input_simple_input_message() :: #{
    content => binary() | omit | undefined,
    role => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__testing_criterion_label_model_input_eval_item() :: #{
    content =>
        binary()
        | response_input_text_param__response_input_text_param()
        | eval_create_params__testing_criterion_label_model_input_eval_item_content_output_text()
        | eval_create_params__testing_criterion_label_model_input_eval_item_content_input_image()
        | response_input_audio_param__response_input_audio_param()
        | [
            binary()
            | response_input_text_param__response_input_text_param()
            | grader_inputs_param__grader_inputs_param_item_output_text()
            | grader_inputs_param__grader_inputs_param_item_input_image()
            | response_input_audio_param__response_input_audio_param()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type score_model_grader_param__input() :: #{
    content =>
        binary()
        | response_input_text_param__response_input_text_param()
        | score_model_grader_param__input_content_output_text()
        | score_model_grader_param__input_content_input_image()
        | response_input_audio_param__response_input_audio_param()
        | [
            binary()
            | response_input_text_param__response_input_text_param()
            | grader_inputs_param__grader_inputs_param_item_output_text()
            | grader_inputs_param__grader_inputs_param_item_input_image()
            | response_input_audio_param__response_input_audio_param()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type score_model_grader_param__sampling_params() :: #{
    max_completions_tokens => integer() | null | omit | undefined,
    reasoning_effort => binary() | null | omit | undefined,
    seed => integer() | null | omit | undefined,
    temperature => number() | null | omit | undefined,
    top_p => number() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_text_param__response_input_text_param() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    prompt_cache_breakpoint =>
        response_input_text_param__prompt_cache_breakpoint() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__testing_criterion_label_model_input_eval_item_content_output_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type eval_create_params__testing_criterion_label_model_input_eval_item_content_input_image() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    detail => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_audio_param__response_input_audio_param() :: #{
    input_audio => response_input_audio_param__input_audio() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type grader_inputs_param__grader_inputs_param_item_output_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type grader_inputs_param__grader_inputs_param_item_input_image() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    detail => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type score_model_grader_param__input_content_output_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type score_model_grader_param__input_content_input_image() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    detail => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_text_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_audio_param__input_audio() :: #{
    data => binary() | omit | undefined,
    format => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /evals; required Params data_source_config, testing_criteria; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/evals">>],
            keys => [data_source_config, testing_criteria, metadata, name],
            required => [data_source_config, testing_criteria],
            schema => <<"openai.types.eval_create_params:EvalCreateParams">>,
            mode => eval_create_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, EvalId) ->
    delete(Client, EvalId, #{}).

-doc "DELETE /evals/{eval_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, EvalId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/evals/">>, #{id => EvalId}],
            keys => [],
            required => [],
            schema => raw,
            mode => eval_delete_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "GET /evals; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/evals">>],
            keys => ['after', limit, order, order_by],
            required => [],
            schema => <<"openai.types.eval_list_params:EvalListParams">>,
            mode => eval_list_response,
            page_kind => cursor,
            beta => false,
            query_keys => ['after', limit, order, order_by],
            encoding => json
        },
        Params,
        Options
    ).

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, EvalId) ->
    retrieve(Client, EvalId, #{}).

-doc "GET /evals/{eval_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, EvalId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/evals/">>, #{id => EvalId}],
            keys => [],
            required => [],
            schema => raw,
            mode => eval_retrieve_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, EvalId, Params) ->
    update(Client, EvalId, Params, #{}).

-doc "POST /evals/{eval_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec update(openai:client(), binary(), update_params(), options()) -> openai:result().
update(Client, EvalId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/evals/">>, #{id => EvalId}],
            keys => [metadata, name],
            required => [],
            schema => <<"openai.types.eval_update_params:EvalUpdateParams">>,
            mode => eval_update_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
