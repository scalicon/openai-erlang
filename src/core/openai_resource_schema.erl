%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(openai_resource_schema).

-moduledoc false.

-export([fields/1, materializes/1]).

-export_type([shape/0]).

%% Finite pinned TypedDict positions for stage53 JSON omission, not validation.
-type shape() :: raw | binary() | {list, shape()} | {union, [shape()]}.

-spec fields(binary()) -> #{binary() => shape()}.
fields(<<"openai.types.auto_file_chunking_strategy_param:AutoFileChunkingStrategyParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.batch_create_params:BatchCreateParams">>) ->
    #{
        <<"completion_window">> => raw,
        <<"endpoint">> => raw,
        <<"input_file_id">> => raw,
        <<"metadata">> => raw,
        <<"output_expires_after">> => <<"openai.types.batch_create_params:OutputExpiresAfter">>
    };
fields(<<"openai.types.batch_create_params:OutputExpiresAfter">>) ->
    #{
        <<"anchor">> => raw,
        <<"seconds">> => raw
    };
fields(<<"openai.types.batch_list_params:BatchListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw
    };
fields(<<"openai.types.fine_tuning.alpha.grader_run_params:GraderRunParams">>) ->
    #{
        <<"grader">> =>
            {union, [
                <<"openai.types.graders.string_check_grader_param:StringCheckGraderParam">>,
                <<"openai.types.graders.text_similarity_grader_param:TextSimilarityGraderParam">>,
                <<"openai.types.graders.python_grader_param:PythonGraderParam">>,
                <<"openai.types.graders.score_model_grader_param:ScoreModelGraderParam">>,
                <<"openai.types.graders.multi_grader_param:MultiGraderParam">>
            ]},
        <<"model_sample">> => raw,
        <<"item">> => raw
    };
fields(<<"openai.types.fine_tuning.alpha.grader_validate_params:GraderValidateParams">>) ->
    #{
        <<"grader">> =>
            {union, [
                <<"openai.types.graders.string_check_grader_param:StringCheckGraderParam">>,
                <<"openai.types.graders.text_similarity_grader_param:TextSimilarityGraderParam">>,
                <<"openai.types.graders.python_grader_param:PythonGraderParam">>,
                <<"openai.types.graders.score_model_grader_param:ScoreModelGraderParam">>,
                <<"openai.types.graders.multi_grader_param:MultiGraderParam">>
            ]}
    };
fields(<<"openai.types.fine_tuning.checkpoints.permission_create_params:PermissionCreateParams">>) ->
    #{<<"project_ids">> => {list, raw}};
fields(<<"openai.types.fine_tuning.checkpoints.permission_list_params:PermissionListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw,
        <<"project_id">> => raw
    };
fields(
    <<"openai.types.fine_tuning.checkpoints.permission_retrieve_params:PermissionRetrieveParams">>
) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw,
        <<"project_id">> => raw
    };
fields(<<"openai.types.fine_tuning.dpo_hyperparameters_param:DpoHyperparametersParam">>) ->
    #{
        <<"batch_size">> => raw,
        <<"beta">> => raw,
        <<"learning_rate_multiplier">> => raw,
        <<"n_epochs">> => raw
    };
fields(<<"openai.types.fine_tuning.dpo_method_param:DpoMethodParam">>) ->
    #{
        <<"hyperparameters">> =>
            <<"openai.types.fine_tuning.dpo_hyperparameters_param:DpoHyperparametersParam">>
    };
fields(<<"openai.types.fine_tuning.job_create_params:Hyperparameters">>) ->
    #{
        <<"batch_size">> => raw,
        <<"learning_rate_multiplier">> => raw,
        <<"n_epochs">> => raw
    };
fields(<<"openai.types.fine_tuning.job_create_params:Integration">>) ->
    #{
        <<"type">> => raw,
        <<"wandb">> => <<"openai.types.fine_tuning.job_create_params:IntegrationWandb">>
    };
fields(<<"openai.types.fine_tuning.job_create_params:IntegrationWandb">>) ->
    #{
        <<"project">> => raw,
        <<"entity">> => raw,
        <<"name">> => raw,
        <<"tags">> => {list, raw}
    };
fields(<<"openai.types.fine_tuning.job_create_params:JobCreateParams">>) ->
    #{
        <<"model">> => raw,
        <<"training_file">> => raw,
        <<"hyperparameters">> => <<"openai.types.fine_tuning.job_create_params:Hyperparameters">>,
        <<"integrations">> => {list, <<"openai.types.fine_tuning.job_create_params:Integration">>},
        <<"metadata">> => raw,
        <<"method">> => <<"openai.types.fine_tuning.job_create_params:Method">>,
        <<"seed">> => raw,
        <<"suffix">> => raw,
        <<"validation_file">> => raw
    };
fields(<<"openai.types.fine_tuning.job_create_params:Method">>) ->
    #{
        <<"type">> => raw,
        <<"dpo">> => <<"openai.types.fine_tuning.dpo_method_param:DpoMethodParam">>,
        <<"reinforcement">> =>
            <<"openai.types.fine_tuning.reinforcement_method_param:ReinforcementMethodParam">>,
        <<"supervised">> =>
            <<"openai.types.fine_tuning.supervised_method_param:SupervisedMethodParam">>
    };
fields(<<"openai.types.fine_tuning.job_list_events_params:JobListEventsParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw
    };
fields(<<"openai.types.fine_tuning.job_list_params:JobListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"metadata">> => raw
    };
fields(<<"openai.types.fine_tuning.jobs.checkpoint_list_params:CheckpointListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw
    };
fields(
    <<"openai.types.fine_tuning.reinforcement_hyperparameters_param:ReinforcementHyperparametersParam">>
) ->
    #{
        <<"batch_size">> => raw,
        <<"compute_multiplier">> => raw,
        <<"eval_interval">> => raw,
        <<"eval_samples">> => raw,
        <<"learning_rate_multiplier">> => raw,
        <<"n_epochs">> => raw,
        <<"reasoning_effort">> => raw
    };
fields(<<"openai.types.fine_tuning.reinforcement_method_param:ReinforcementMethodParam">>) ->
    #{
        <<"grader">> =>
            {union, [
                <<"openai.types.graders.string_check_grader_param:StringCheckGraderParam">>,
                <<"openai.types.graders.text_similarity_grader_param:TextSimilarityGraderParam">>,
                <<"openai.types.graders.python_grader_param:PythonGraderParam">>,
                <<"openai.types.graders.score_model_grader_param:ScoreModelGraderParam">>,
                <<"openai.types.graders.multi_grader_param:MultiGraderParam">>
            ]},
        <<"hyperparameters">> =>
            <<"openai.types.fine_tuning.reinforcement_hyperparameters_param:ReinforcementHyperparametersParam">>
    };
fields(
    <<"openai.types.fine_tuning.supervised_hyperparameters_param:SupervisedHyperparametersParam">>
) ->
    #{
        <<"batch_size">> => raw,
        <<"learning_rate_multiplier">> => raw,
        <<"n_epochs">> => raw
    };
fields(<<"openai.types.fine_tuning.supervised_method_param:SupervisedMethodParam">>) ->
    #{
        <<"hyperparameters">> =>
            <<"openai.types.fine_tuning.supervised_hyperparameters_param:SupervisedHyperparametersParam">>
    };
fields(<<"openai.types.graders.grader_inputs_param:GraderInputsParamItemInputImage">>) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw
    };
fields(<<"openai.types.graders.grader_inputs_param:GraderInputsParamItemOutputText">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.graders.label_model_grader_param:Input">>) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                <<"openai.types.responses.response_input_text_param:ResponseInputTextParam">>,
                <<"openai.types.graders.label_model_grader_param:InputContentOutputText">>,
                <<"openai.types.graders.label_model_grader_param:InputContentInputImage">>,
                <<"openai.types.responses.response_input_audio_param:ResponseInputAudioParam">>,
                {list,
                    {union, [
                        raw,
                        <<"openai.types.responses.response_input_text_param:ResponseInputTextParam">>,
                        <<"openai.types.graders.grader_inputs_param:GraderInputsParamItemOutputText">>,
                        <<"openai.types.graders.grader_inputs_param:GraderInputsParamItemInputImage">>,
                        <<"openai.types.responses.response_input_audio_param:ResponseInputAudioParam">>
                    ]}}
            ]},
        <<"role">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.graders.label_model_grader_param:InputContentInputImage">>) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw
    };
fields(<<"openai.types.graders.label_model_grader_param:InputContentOutputText">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.graders.label_model_grader_param:LabelModelGraderParam">>) ->
    #{
        <<"input">> => {list, <<"openai.types.graders.label_model_grader_param:Input">>},
        <<"labels">> => {list, raw},
        <<"model">> => raw,
        <<"name">> => raw,
        <<"passing_labels">> => {list, raw},
        <<"type">> => raw
    };
fields(<<"openai.types.graders.multi_grader_param:MultiGraderParam">>) ->
    #{
        <<"calculate_output">> => raw,
        <<"graders">> =>
            {union, [
                <<"openai.types.graders.string_check_grader_param:StringCheckGraderParam">>,
                <<"openai.types.graders.text_similarity_grader_param:TextSimilarityGraderParam">>,
                <<"openai.types.graders.python_grader_param:PythonGraderParam">>,
                <<"openai.types.graders.score_model_grader_param:ScoreModelGraderParam">>,
                <<"openai.types.graders.label_model_grader_param:LabelModelGraderParam">>
            ]},
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.graders.python_grader_param:PythonGraderParam">>) ->
    #{
        <<"name">> => raw,
        <<"source">> => raw,
        <<"type">> => raw,
        <<"image_tag">> => raw
    };
fields(<<"openai.types.graders.score_model_grader_param:Input">>) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                <<"openai.types.responses.response_input_text_param:ResponseInputTextParam">>,
                <<"openai.types.graders.score_model_grader_param:InputContentOutputText">>,
                <<"openai.types.graders.score_model_grader_param:InputContentInputImage">>,
                <<"openai.types.responses.response_input_audio_param:ResponseInputAudioParam">>,
                {list,
                    {union, [
                        raw,
                        <<"openai.types.responses.response_input_text_param:ResponseInputTextParam">>,
                        <<"openai.types.graders.grader_inputs_param:GraderInputsParamItemOutputText">>,
                        <<"openai.types.graders.grader_inputs_param:GraderInputsParamItemInputImage">>,
                        <<"openai.types.responses.response_input_audio_param:ResponseInputAudioParam">>
                    ]}}
            ]},
        <<"role">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.graders.score_model_grader_param:InputContentInputImage">>) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw
    };
fields(<<"openai.types.graders.score_model_grader_param:InputContentOutputText">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.graders.score_model_grader_param:SamplingParams">>) ->
    #{
        <<"max_completions_tokens">> => raw,
        <<"reasoning_effort">> => raw,
        <<"seed">> => raw,
        <<"temperature">> => raw,
        <<"top_p">> => raw
    };
fields(<<"openai.types.graders.score_model_grader_param:ScoreModelGraderParam">>) ->
    #{
        <<"input">> => {list, <<"openai.types.graders.score_model_grader_param:Input">>},
        <<"model">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"range">> => {list, raw},
        <<"sampling_params">> => <<"openai.types.graders.score_model_grader_param:SamplingParams">>
    };
fields(<<"openai.types.graders.string_check_grader_param:StringCheckGraderParam">>) ->
    #{
        <<"input">> => raw,
        <<"name">> => raw,
        <<"operation">> => raw,
        <<"reference">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.graders.text_similarity_grader_param:TextSimilarityGraderParam">>) ->
    #{
        <<"evaluation_metric">> => raw,
        <<"input">> => raw,
        <<"name">> => raw,
        <<"reference">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_audio_param:InputAudio">>) ->
    #{
        <<"data">> => raw,
        <<"format">> => raw
    };
fields(<<"openai.types.responses.response_input_audio_param:ResponseInputAudioParam">>) ->
    #{
        <<"input_audio">> => <<"openai.types.responses.response_input_audio_param:InputAudio">>,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_text_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.responses.response_input_text_param:ResponseInputTextParam">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.responses.response_input_text_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.shared_params.comparison_filter:ComparisonFilter">>) ->
    #{
        <<"key">> => raw,
        <<"type">> => raw,
        <<"value">> => {union, [raw, {list, raw}]}
    };
fields(<<"openai.types.shared_params.compound_filter:CompoundFilter">>) ->
    #{
        <<"filters">> =>
            {list,
                {union, [<<"openai.types.shared_params.comparison_filter:ComparisonFilter">>, raw]}},
        <<"type">> => raw
    };
fields(
    <<"openai.types.static_file_chunking_strategy_object_param:StaticFileChunkingStrategyObjectParam">>
) ->
    #{
        <<"static">> =>
            <<"openai.types.static_file_chunking_strategy_param:StaticFileChunkingStrategyParam">>,
        <<"type">> => raw
    };
fields(<<"openai.types.static_file_chunking_strategy_param:StaticFileChunkingStrategyParam">>) ->
    #{
        <<"chunk_overlap_tokens">> => raw,
        <<"max_chunk_size_tokens">> => raw
    };
fields(<<"openai.types.vector_store_create_params:ExpiresAfter">>) ->
    #{
        <<"anchor">> => raw,
        <<"days">> => raw
    };
fields(<<"openai.types.vector_store_create_params:VectorStoreCreateParams">>) ->
    #{
        <<"chunking_strategy">> =>
            {union, [
                <<"openai.types.auto_file_chunking_strategy_param:AutoFileChunkingStrategyParam">>,
                <<"openai.types.static_file_chunking_strategy_object_param:StaticFileChunkingStrategyObjectParam">>
            ]},
        <<"description">> => raw,
        <<"expires_after">> => <<"openai.types.vector_store_create_params:ExpiresAfter">>,
        <<"file_ids">> => {list, raw},
        <<"metadata">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.vector_store_list_params:VectorStoreListParams">>) ->
    #{
        <<"after">> => raw,
        <<"before">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.vector_store_search_params:RankingOptions">>) ->
    #{
        <<"ranker">> => raw,
        <<"score_threshold">> => raw
    };
fields(<<"openai.types.vector_store_search_params:VectorStoreSearchParams">>) ->
    #{
        <<"query">> => {union, [raw, {list, raw}]},
        <<"filters">> =>
            {union, [
                <<"openai.types.shared_params.comparison_filter:ComparisonFilter">>,
                <<"openai.types.shared_params.compound_filter:CompoundFilter">>
            ]},
        <<"max_num_results">> => raw,
        <<"ranking_options">> => <<"openai.types.vector_store_search_params:RankingOptions">>,
        <<"rewrite_query">> => raw
    };
fields(<<"openai.types.vector_store_update_params:ExpiresAfter">>) ->
    #{
        <<"anchor">> => raw,
        <<"days">> => raw
    };
fields(<<"openai.types.vector_store_update_params:VectorStoreUpdateParams">>) ->
    #{
        <<"expires_after">> => <<"openai.types.vector_store_update_params:ExpiresAfter">>,
        <<"metadata">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.vector_stores.file_batch_create_params:File">>) ->
    #{
        <<"file_id">> => raw,
        <<"attributes">> => raw,
        <<"chunking_strategy">> =>
            {union, [
                <<"openai.types.auto_file_chunking_strategy_param:AutoFileChunkingStrategyParam">>,
                <<"openai.types.static_file_chunking_strategy_object_param:StaticFileChunkingStrategyObjectParam">>
            ]}
    };
fields(<<"openai.types.vector_stores.file_batch_create_params:FileBatchCreateParams">>) ->
    #{
        <<"attributes">> => raw,
        <<"chunking_strategy">> =>
            {union, [
                <<"openai.types.auto_file_chunking_strategy_param:AutoFileChunkingStrategyParam">>,
                <<"openai.types.static_file_chunking_strategy_object_param:StaticFileChunkingStrategyObjectParam">>
            ]},
        <<"file_ids">> => {list, raw},
        <<"files">> => {list, <<"openai.types.vector_stores.file_batch_create_params:File">>}
    };
fields(<<"openai.types.vector_stores.file_batch_list_files_params:FileBatchListFilesParams">>) ->
    #{
        <<"vector_store_id">> => raw,
        <<"after">> => raw,
        <<"before">> => raw,
        <<"filter">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.vector_stores.file_create_params:FileCreateParams">>) ->
    #{
        <<"file_id">> => raw,
        <<"attributes">> => raw,
        <<"chunking_strategy">> =>
            {union, [
                <<"openai.types.auto_file_chunking_strategy_param:AutoFileChunkingStrategyParam">>,
                <<"openai.types.static_file_chunking_strategy_object_param:StaticFileChunkingStrategyObjectParam">>
            ]}
    };
fields(<<"openai.types.vector_stores.file_list_params:FileListParams">>) ->
    #{
        <<"after">> => raw,
        <<"before">> => raw,
        <<"filter">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.vector_stores.file_update_params:FileUpdateParams">>) ->
    #{
        <<"vector_store_id">> => raw,
        <<"attributes">> => raw
    };
fields(_) ->
    #{}.

%% Only these new resource identities use unlimited-by-default buffered Body
%% materialization. Existing generic Client/Page/text contracts are unchanged.
-spec materializes(atom()) -> boolean().
materializes(Mode) ->
    lists:member(Mode, [
        batch,
        grader_run_response,
        grader_validate_response,
        permission_create_response,
        permission_retrieve_response,
        permission_list_response,
        permission_delete_response,
        fine_tuning_job,
        fine_tuning_job_event,
        fine_tuning_job_checkpoint,
        vector_store,
        vector_store_deleted,
        vector_store_search_response,
        vector_store_file,
        vector_store_file_deleted,
        file_content_response,
        vector_store_file_batch
    ]).
