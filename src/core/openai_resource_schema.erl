%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_resource_schema).

-moduledoc false.

-export([fields/1, materializes/1]).

-export_type([shape/0]).

%% Finite pinned TypedDict positions for JSON omission, not validation.
-doc "Field descriptor used to project a nested resource value.".
-type shape() :: raw | binary() | {list, shape()} | {union, [shape()]}.

-doc "Return declared wire fields, aliases and nested descriptors for a resource.".
-spec fields(binary()) -> #{binary() => shape()}.
fields(<<"openai.types.beta.agents.session_create_params:AccessPrograms">>) ->
    #{<<"cyber">> => raw};
fields(<<"openai.types.responses.clock_tool_param:ClockToolParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_video_read_tool_param:ResponseVideoReadToolParam">>) ->
    #{<<"type">> => raw, <<"execution">> => raw};
fields(<<"openai.types.responses.replace_tool_update_param:ReplaceToolUpdateParam">>) ->
    #{
        <<"replace">> =>
            {list,
                {union, [
                    <<"openai.types.responses.tool_definition_entry_param:ToolDefinitionEntryParam">>,
                    <<"openai.types.responses.tool_reference_entry_param:ToolReferenceEntryParam">>
                ]}}
    };
fields(<<"openai.types.responses.incremental_tool_update_param:IncrementalToolUpdateParam">>) ->
    #{
        <<"add">> =>
            {list,
                {union, [
                    <<"openai.types.responses.tool_definition_entry_param:ToolDefinitionEntryParam">>,
                    <<"openai.types.responses.tool_reference_entry_param:ToolReferenceEntryParam">>
                ]}},
        <<"remove">> =>
            {list,
                {union, [
                    <<"openai.types.responses.function_tool_reference_param:FunctionToolReferenceParam">>,
                    <<"openai.types.responses.custom_tool_reference_param:CustomToolReferenceParam">>,
                    <<"openai.types.responses.namespace_tool_reference_param:NamespaceToolReferenceParam">>,
                    <<"openai.types.responses.mcp_tool_reference_param:McpToolReferenceParam">>,
                    <<"openai.types.responses.hosted_tool_reference_param:HostedToolReferenceParam">>
                ]}}
    };
fields(<<"openai.types.responses.tool_definition_entry_param:ToolDefinitionEntryParam">>) ->
    #{
        <<"definition">> =>
            {union, [
                <<"openai.types.responses.function_tool_param:FunctionToolParam">>,
                <<"openai.types.responses.file_search_tool_param:FileSearchToolParam">>,
                <<"openai.types.responses.computer_tool_param:ComputerToolParam">>,
                <<"openai.types.responses.computer_use_preview_tool_param:ComputerUsePreviewToolParam">>,
                <<"openai.types.responses.web_search_tool_param:WebSearchToolParam">>,
                <<"openai.types.responses.tool_param:Mcp">>,
                <<"openai.types.responses.tool_param:CodeInterpreter">>,
                <<"openai.types.responses.clock_tool_param:ClockToolParam">>,
                <<"openai.types.responses.tool_param:ProgrammaticToolCalling">>,
                <<"openai.types.responses.tool_param:ImageGeneration">>,
                <<"openai.types.responses.function_shell_tool_param:FunctionShellToolParam">>,
                <<"openai.types.responses.custom_tool_param:CustomToolParam">>,
                <<"openai.types.responses.namespace_tool_param:NamespaceToolParam">>,
                <<"openai.types.responses.tool_search_tool_param:ToolSearchToolParam">>,
                <<"openai.types.responses.web_search_preview_tool_param:WebSearchPreviewToolParam">>,
                <<"openai.types.responses.apply_patch_tool_param:ApplyPatchToolParam">>,
                <<"openai.types.responses.response_video_read_tool_param:ResponseVideoReadToolParam">>
            ]}
    };
fields(<<"openai.types.responses.tool_reference_entry_param:ToolReferenceEntryParam">>) ->
    {list, Reference} = maps:get(
        <<"remove">>,
        fields(
            <<"openai.types.responses.incremental_tool_update_param:IncrementalToolUpdateParam">>
        )
    ),
    #{<<"reference">> => Reference};
fields(<<"openai.types.responses.function_tool_reference_param:FunctionToolReferenceParam">>) ->
    #{<<"type">> => raw, <<"name">> => raw, <<"namespace">> => raw};
fields(<<"openai.types.responses.custom_tool_reference_param:CustomToolReferenceParam">>) ->
    fields(<<"openai.types.responses.function_tool_reference_param:FunctionToolReferenceParam">>);
fields(<<"openai.types.responses.namespace_tool_reference_param:NamespaceToolReferenceParam">>) ->
    #{<<"type">> => raw, <<"name">> => raw};
fields(<<"openai.types.responses.mcp_tool_reference_param:McpToolReferenceParam">>) ->
    #{<<"type">> => raw, <<"server_label">> => raw, <<"name">> => raw};
fields(<<"openai.types.responses.hosted_tool_reference_param:HostedToolReferenceParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.media_session_config_param:WakePolicy">>) ->
    #{<<"type">> => raw, <<"vad_threshold">> => raw};
fields(<<"openai.types.responses.response_function_web_search_param:ResultText">>) ->
    #{<<"type">> => raw, <<"snippet">> => raw, <<"title">> => raw, <<"url">> => raw};
fields(<<"openai.types.responses.response_function_web_search_param:ResultImage">>) ->
    #{
        <<"type">> => raw,
        <<"caption">> => raw,
        <<"image_url">> => raw,
        <<"source_website_url">> => raw,
        <<"thumbnail_url">> => raw,
        <<"image_height">> => raw,
        <<"image_width">> => raw,
        <<"thumbnail_height">> => raw,
        <<"thumbnail_width">> => raw
    };
fields(<<"openai.types.beta.beta_replace_tool_update_param:BetaReplaceToolUpdateParam">>) ->
    fields(<<"openai.types.responses.replace_tool_update_param:ReplaceToolUpdateParam">>);
fields(<<"openai.types.beta.beta_incremental_tool_update_param:BetaIncrementalToolUpdateParam">>) ->
    fields(<<"openai.types.responses.incremental_tool_update_param:IncrementalToolUpdateParam">>);
fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamMemory">>) ->
    #{
        <<"type">> => raw,
        <<"instructions">> => raw,
        <<"store_id">> => raw,
        <<"memory_store_id">> => raw
    };
fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamHistory">>) ->
    #{<<"type">> => raw, <<"store_id">> => raw};
fields(<<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamMemory">>) ->
    fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamMemory">>);
fields(<<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamHistory">>) ->
    fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamHistory">>);
fields(<<"openai.types.beta.agents.session_update_params:AccessPrograms">>) ->
    fields(<<"openai.types.beta.agents.session_create_params:AccessPrograms">>);
fields(<<"openai.types.beta.agent_session_expiration_param:AgentSessionExpirationParam">>) ->
    #{<<"anchor">> => raw, <<"minutes">> => raw};
fields(
    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputSetOutcome">>
) ->
    #{
        <<"type">> => raw,
        <<"outcome">> =>
            <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputSetOutcomeOutcome">>
    };
fields(
    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputSetOutcomeOutcome">>
) ->
    #{
        <<"input">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.input_content_param:InputContentParamInputText">>,
                        <<"openai.types.beta.input_content_param:InputContentParamInputImage">>
                    ]}}
            ]},
        <<"max_iterations">> => raw,
        <<"model">> => raw
    };
fields(
    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputClearOutcome">>
) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.response_create_params:BackgroundOptions">>) ->
    #{<<"completion_window">> => raw, <<"continuation_id">> => raw};
fields(<<"openai.types.beta.response_create_params:StorageRouting">>) ->
    #{<<"routing_key">> => raw};
fields(<<"openai.types.beta.response_compact_params:Reasoning">>) ->
    fields(<<"openai.types.beta.response_create_params:Reasoning">>);
fields(<<"openai.types.beta.response_create_params:ReasoningExperimental">>) ->
    #{
        <<"persistent">> =>
            <<"openai.types.beta.response_create_params:ReasoningExperimentalPersistent">>
    };
fields(<<"openai.types.beta.response_create_params:ReasoningExperimentalPersistent">>) ->
    #{<<"deadline">> => raw};
fields(<<"openai.types.shared_params.reasoning:Experimental">>) ->
    #{<<"persistent">> => <<"openai.types.shared_params.reasoning:ExperimentalPersistent">>};
fields(<<"openai.types.shared_params.reasoning:ExperimentalPersistent">>) ->
    #{<<"deadline">> => raw};
fields(<<"openai.types.beta.agent_create_params:DefaultEnvironmentAgentEnvironmentParamNone">>) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.beta.agent_create_params:DefaultEnvironmentAgentEnvironmentParamOpenAIHosted">>
) ->
    maps:without(
        [<<"environment_id">>, <<"environment_template_id">>],
        fields(<<"openai.types.beta.environment_param:EnvironmentParamOpenAIHosted">>)
    );
fields(<<"openai.types.beta.agents.memory_store_create_params:MemoryStoreCreateParams">>) ->
    #{<<"metadata">> => raw, <<"name">> => raw};
fields(<<"openai.types.beta.agents.memory_store_update_params:MemoryStoreUpdateParams">>) ->
    fields(<<"openai.types.beta.agents.memory_store_create_params:MemoryStoreCreateParams">>);
fields(<<"openai.types.beta.agents.history_store_create_params:HistoryStoreCreateParams">>) ->
    fields(<<"openai.types.beta.agents.memory_store_create_params:MemoryStoreCreateParams">>);
fields(<<"openai.types.beta.agents.history_store_update_params:HistoryStoreUpdateParams">>) ->
    fields(<<"openai.types.beta.agents.memory_store_create_params:MemoryStoreCreateParams">>);
fields(<<"openai.types.beta.agents.memory_store_list_params:MemoryStoreListParams">>) ->
    #{<<"limit">> => raw, <<"page">> => raw};
fields(<<"openai.types.beta.agents.history_store_list_params:HistoryStoreListParams">>) ->
    fields(<<"openai.types.beta.agents.memory_store_list_params:MemoryStoreListParams">>);
fields(<<"openai.types.beta.agents.history_stores.session_list_params:SessionListParams">>) ->
    fields(<<"openai.types.beta.agents.memory_store_list_params:MemoryStoreListParams">>);
fields(<<"openai.types.beta.agents.memory_stores.note_create_params:NoteCreateParams">>) ->
    #{<<"content">> => raw, <<"path">> => raw};
fields(<<"openai.types.beta.agents.memory_stores.note_update_params:NoteUpdateParams">>) ->
    #{<<"content">> => raw, <<"expected_revision">> => raw};
fields(<<"openai.types.beta.agents.memory_stores.note_delete_params:NoteDeleteParams">>) ->
    #{<<"expected_revision">> => raw};
fields(<<"openai.types.beta.agents.memory_stores.note_list_params:NoteListParams">>) ->
    #{<<"after">> => raw, <<"limit">> => raw};
fields(
    <<"openai.types.beta.agents.sessions.outcome_evaluation_list_params:OutcomeEvaluationListParams">>
) ->
    #{<<"after">> => raw, <<"limit">> => raw, <<"order">> => raw};
fields(<<"openai.types.admin.organization.health.alert_rule_create_params:AlertRuleCreateParams">>) ->
    #{
        <<"condition">> =>
            {union, [
                <<"openai.types.admin.organization.health.alert_rule_create_params:ConditionErrorRate">>,
                <<"openai.types.admin.organization.health.alert_rule_create_params:ConditionPromptCacheHitRate">>,
                <<"openai.types.admin.organization.health.alert_rule_create_params:ConditionRateLimitUtilization">>,
                <<"openai.types.admin.organization.health.alert_rule_create_params:ConditionServiceTierFallbackRate">>
            ]},
        <<"name">> => raw,
        <<"enabled">> => raw,
        <<"filters">> =>
            <<"openai.types.admin.organization.health.alert_rule_create_params:Filters">>,
        <<"notifications">> =>
            <<"openai.types.admin.organization.health.alert_rule_create_params:Notifications">>
    };
fields(<<"openai.types.admin.organization.health.alert_rule_update_params:AlertRuleUpdateParams">>) ->
    (fields(
        <<"openai.types.admin.organization.health.alert_rule_create_params:AlertRuleCreateParams">>
    ))#{
        <<"expected_version">> => raw
    };
fields(<<"openai.types.admin.organization.health.alert_rule_create_params:ConditionErrorRate">>) ->
    #{
        <<"threshold">> => raw,
        <<"type">> => raw,
        <<"window_seconds">> => raw,
        <<"status_class">> => raw,
        <<"status_codes">> => {list, raw}
    };
fields(
    <<"openai.types.admin.organization.health.alert_rule_create_params:ConditionPromptCacheHitRate">>
) ->
    #{<<"threshold">> => raw, <<"type">> => raw};
fields(
    <<"openai.types.admin.organization.health.alert_rule_create_params:ConditionRateLimitUtilization">>
) ->
    #{
        <<"metric">> => raw,
        <<"type">> => raw,
        <<"consecutive_minutes">> => raw,
        <<"threshold">> => raw
    };
fields(
    <<"openai.types.admin.organization.health.alert_rule_create_params:ConditionServiceTierFallbackRate">>
) ->
    #{<<"threshold">> => raw, <<"type">> => raw, <<"source_tier">> => raw};
fields(<<"openai.types.admin.organization.health.alert_rule_create_params:Filters">>) ->
    #{
        <<"models">> => {list, raw},
        <<"observability_tags">> => {list, raw},
        <<"project_ids">> => {list, raw},
        <<"service_tiers">> => {list, raw}
    };
fields(<<"openai.types.admin.organization.health.alert_rule_create_params:Notifications">>) ->
    #{
        <<"email">> =>
            <<"openai.types.admin.organization.health.alert_rule_create_params:NotificationsEmail">>,
        <<"webhook">> =>
            <<"openai.types.admin.organization.health.alert_rule_create_params:NotificationsWebhook">>
    };
fields(<<"openai.types.admin.organization.health.alert_rule_create_params:NotificationsEmail">>) ->
    #{
        <<"addresses">> => {list, raw},
        <<"enabled">> => raw,
        <<"org_owners">> => raw,
        <<"project_owners">> => raw
    };
fields(<<"openai.types.admin.organization.health.alert_rule_create_params:NotificationsWebhook">>) ->
    #{<<"enabled">> => raw};
fields(<<"openai.types.admin.organization.health.alert_rule_list_params:AlertRuleListParams">>) ->
    #{<<"enabled">> => raw, <<"limit">> => raw, <<"page">> => raw, <<"type">> => raw};
fields(<<"openai.types.admin.organization.health.alert_rule_delete_params:AlertRuleDeleteParams">>) ->
    #{<<"expected_version">> => raw};
fields(<<"openai.types.admin.organization.webhook_create_params:WebhookCreateParams">>) ->
    #{<<"event_types">> => {list, raw}, <<"name">> => raw, <<"url">> => raw};
fields(<<"openai.types.admin.organization.webhook_update_params:WebhookUpdateParams">>) ->
    fields(<<"openai.types.admin.organization.webhook_create_params:WebhookCreateParams">>);
fields(<<"openai.types.admin.organization.webhook_list_params:WebhookListParams">>) ->
    #{<<"after">> => raw, <<"limit">> => raw, <<"order">> => raw};
fields(
    <<"openai.types.admin.organization.webhook_rotate_secret_params:WebhookRotateSecretParams">>
) ->
    #{<<"keep_old_secret_active_for_24_hours">> => raw};
fields(<<"openai.types.admin.organization.webhook_test_params:WebhookTestParams">>) ->
    #{<<"event_type">> => raw};
fields(
    <<"openai.types.admin.organization.text_watermarking_update_params:TextWatermarkingUpdateParams">>
) ->
    #{<<"enabled_model_ids">> => {list, raw}};
fields(
    <<"openai.types.admin.organization.projects.text_watermarking_update_params:TextWatermarkingUpdateParams">>
) ->
    #{<<"enabled_model_ids">> => {list, raw}, <<"source">> => raw};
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
fields(<<"openai.types.chat.chat_completion_function_tool_param:ChatCompletionFunctionToolParam">>) ->
    #{
        <<"function">> => <<"openai.types.shared_params.function_definition:FunctionDefinition">>,
        <<"type">> => raw
    };
fields(
    <<"openai.types.chat.chat_completion_stream_options_param:ChatCompletionStreamOptionsParam">>
) ->
    #{
        <<"include_obfuscation">> => raw,
        <<"include_usage">> => raw
    };
fields(<<"openai.types.completion_create_params:CompletionCreateParamsNonStreaming">>) ->
    #{
        <<"model">> => raw,
        <<"prompt">> => {union, [raw, {list, raw}, {list, {list, raw}}]},
        <<"best_of">> => raw,
        <<"echo">> => raw,
        <<"frequency_penalty">> => raw,
        <<"logit_bias">> => raw,
        <<"logprobs">> => raw,
        <<"max_tokens">> => raw,
        <<"n">> => raw,
        <<"presence_penalty">> => raw,
        <<"seed">> => raw,
        <<"stop">> => {union, [raw, {list, raw}]},
        <<"stream_options">> =>
            <<"openai.types.chat.chat_completion_stream_options_param:ChatCompletionStreamOptionsParam">>,
        <<"suffix">> => raw,
        <<"temperature">> => raw,
        <<"top_p">> => raw,
        <<"user">> => raw,
        <<"stream">> => raw
    };
fields(<<"openai.types.container_create_params:ContainerCreateParams">>) ->
    #{
        <<"name">> => raw,
        <<"expires_after">> => <<"openai.types.container_create_params:ExpiresAfter">>,
        <<"file_ids">> => {list, raw},
        <<"memory_limit">> => raw,
        <<"network_policy">> =>
            {union, [
                <<"openai.types.responses.container_network_policy_disabled_param:ContainerNetworkPolicyDisabledParam">>,
                <<"openai.types.responses.container_network_policy_allowlist_param:ContainerNetworkPolicyAllowlistParam">>
            ]},
        <<"skills">> =>
            {list,
                {union, [
                    <<"openai.types.responses.skill_reference_param:SkillReferenceParam">>,
                    <<"openai.types.responses.inline_skill_param:InlineSkillParam">>
                ]}}
    };
fields(<<"openai.types.container_create_params:ExpiresAfter">>) ->
    #{
        <<"anchor">> => raw,
        <<"minutes">> => raw
    };
fields(<<"openai.types.container_list_params:ContainerListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"name">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.containers.file_create_params:FileCreateParams">>) ->
    #{
        <<"file">> => raw,
        <<"file_id">> => raw
    };
fields(<<"openai.types.containers.file_list_params:FileListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(
    <<"openai.types.content_provenance_check_create_params:ContentProvenanceCheckCreateParams">>
) ->
    #{<<"file">> => raw};
fields(<<"openai.types.conversations.conversation_create_params:ConversationCreateParams">>) ->
    #{
        <<"safety_identifier">> => raw,
        <<"items">> =>
            {list,
                {union, [
                    <<"openai.types.responses.easy_input_message_param:EasyInputMessageParam">>,
                    <<"openai.types.responses.response_input_item_param:Message">>,
                    <<"openai.types.responses.response_output_message_param:ResponseOutputMessageParam">>,
                    <<"openai.types.responses.response_file_search_tool_call_param:ResponseFileSearchToolCallParam">>,
                    <<"openai.types.responses.response_computer_tool_call_param:ResponseComputerToolCallParam">>,
                    <<"openai.types.responses.response_input_item_param:ComputerCallOutput">>,
                    <<"openai.types.responses.response_function_web_search_param:ResponseFunctionWebSearchParam">>,
                    <<"openai.types.responses.response_function_tool_call_param:ResponseFunctionToolCallParam">>,
                    <<"openai.types.responses.response_input_item_param:FunctionCallOutput">>,
                    <<"openai.types.responses.response_input_item_param:ToolSearchCall">>,
                    <<"openai.types.responses.response_tool_search_output_item_param_param:ResponseToolSearchOutputItemParamParam">>,
                    <<"openai.types.responses.response_input_item_param:AdditionalTools">>,
                    <<"openai.types.responses.response_configuration_update_item_param_param:ResponseConfigurationUpdateItemParamParam">>,
                    <<"openai.types.responses.response_reasoning_item_param:ResponseReasoningItemParam">>,
                    <<"openai.types.responses.response_compaction_item_param_param:ResponseCompactionItemParamParam">>,
                    <<"openai.types.responses.response_input_item_param:ImageGenerationCall">>,
                    <<"openai.types.responses.response_code_interpreter_tool_call_param:ResponseCodeInterpreterToolCallParam">>,
                    <<"openai.types.responses.response_input_item_param:LocalShellCall">>,
                    <<"openai.types.responses.response_input_item_param:LocalShellCallOutput">>,
                    <<"openai.types.responses.response_input_item_param:ShellCall">>,
                    <<"openai.types.responses.response_input_item_param:ShellCallOutput">>,
                    <<"openai.types.responses.response_input_item_param:ApplyPatchCall">>,
                    <<"openai.types.responses.response_input_item_param:ApplyPatchCallOutput">>,
                    <<"openai.types.responses.response_input_item_param:McpListTools">>,
                    <<"openai.types.responses.response_input_item_param:McpApprovalRequest">>,
                    <<"openai.types.responses.response_input_item_param:McpApprovalResponse">>,
                    <<"openai.types.responses.response_input_item_param:McpCall">>,
                    <<"openai.types.responses.response_custom_tool_call_output_param:ResponseCustomToolCallOutputParam">>,
                    <<"openai.types.responses.response_custom_tool_call_param:ResponseCustomToolCallParam">>,
                    <<"openai.types.responses.response_input_item_param:CompactionTrigger">>,
                    <<"openai.types.responses.response_input_item_param:ItemReference">>,
                    <<"openai.types.responses.response_input_item_param:Program">>,
                    <<"openai.types.responses.response_input_item_param:ProgramOutput">>
                ]}},
        <<"metadata">> => raw
    };
fields(<<"openai.types.conversations.conversation_update_params:ConversationUpdateParams">>) ->
    #{<<"metadata">> => raw};
fields(<<"openai.types.conversations.item_create_params:ItemCreateParams">>) ->
    #{
        <<"items">> =>
            {list,
                {union, [
                    <<"openai.types.responses.easy_input_message_param:EasyInputMessageParam">>,
                    <<"openai.types.responses.response_input_item_param:Message">>,
                    <<"openai.types.responses.response_output_message_param:ResponseOutputMessageParam">>,
                    <<"openai.types.responses.response_file_search_tool_call_param:ResponseFileSearchToolCallParam">>,
                    <<"openai.types.responses.response_computer_tool_call_param:ResponseComputerToolCallParam">>,
                    <<"openai.types.responses.response_input_item_param:ComputerCallOutput">>,
                    <<"openai.types.responses.response_function_web_search_param:ResponseFunctionWebSearchParam">>,
                    <<"openai.types.responses.response_function_tool_call_param:ResponseFunctionToolCallParam">>,
                    <<"openai.types.responses.response_input_item_param:FunctionCallOutput">>,
                    <<"openai.types.responses.response_input_item_param:ToolSearchCall">>,
                    <<"openai.types.responses.response_tool_search_output_item_param_param:ResponseToolSearchOutputItemParamParam">>,
                    <<"openai.types.responses.response_input_item_param:AdditionalTools">>,
                    <<"openai.types.responses.response_configuration_update_item_param_param:ResponseConfigurationUpdateItemParamParam">>,
                    <<"openai.types.responses.response_reasoning_item_param:ResponseReasoningItemParam">>,
                    <<"openai.types.responses.response_compaction_item_param_param:ResponseCompactionItemParamParam">>,
                    <<"openai.types.responses.response_input_item_param:ImageGenerationCall">>,
                    <<"openai.types.responses.response_code_interpreter_tool_call_param:ResponseCodeInterpreterToolCallParam">>,
                    <<"openai.types.responses.response_input_item_param:LocalShellCall">>,
                    <<"openai.types.responses.response_input_item_param:LocalShellCallOutput">>,
                    <<"openai.types.responses.response_input_item_param:ShellCall">>,
                    <<"openai.types.responses.response_input_item_param:ShellCallOutput">>,
                    <<"openai.types.responses.response_input_item_param:ApplyPatchCall">>,
                    <<"openai.types.responses.response_input_item_param:ApplyPatchCallOutput">>,
                    <<"openai.types.responses.response_input_item_param:McpListTools">>,
                    <<"openai.types.responses.response_input_item_param:McpApprovalRequest">>,
                    <<"openai.types.responses.response_input_item_param:McpApprovalResponse">>,
                    <<"openai.types.responses.response_input_item_param:McpCall">>,
                    <<"openai.types.responses.response_custom_tool_call_output_param:ResponseCustomToolCallOutputParam">>,
                    <<"openai.types.responses.response_custom_tool_call_param:ResponseCustomToolCallParam">>,
                    <<"openai.types.responses.response_input_item_param:CompactionTrigger">>,
                    <<"openai.types.responses.response_input_item_param:ItemReference">>,
                    <<"openai.types.responses.response_input_item_param:Program">>,
                    <<"openai.types.responses.response_input_item_param:ProgramOutput">>
                ]}},
        <<"include">> => {list, raw}
    };
fields(<<"openai.types.conversations.item_list_params:ItemListParams">>) ->
    #{
        <<"after">> => raw,
        <<"include">> => {list, raw},
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.conversations.item_retrieve_params:ItemRetrieveParams">>) ->
    #{
        <<"conversation_id">> => raw,
        <<"include">> => {list, raw}
    };
fields(<<"openai.types.decision_create_params:DecisionCreateParams">>) ->
    #{
        <<"input">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.decision_create_params:InputUnionMember1DecisionInputUserMessage">>,
                        <<"openai.types.decision_create_params:InputUnionMember1DecisionInputDeveloperMessage">>,
                        <<"openai.types.decision_create_params:InputUnionMember1DecisionInputSystemMessage">>,
                        <<"openai.types.decision_create_params:InputUnionMember1DecisionInputAssistantMessage">>,
                        <<"openai.types.decision_create_params:InputUnionMember1DecisionInputFunctionCall">>,
                        <<"openai.types.decision_create_params:InputUnionMember1DecisionInputFunctionCallOutput">>,
                        <<"openai.types.decision_create_params:InputUnionMember1DecisionInputCustomToolCall">>,
                        <<"openai.types.decision_create_params:InputUnionMember1DecisionInputCustomToolCallOutput">>
                    ]}}
            ]},
        <<"model">> => raw,
        <<"questions">> =>
            {list,
                {union, [
                    <<"openai.types.decision_create_params:QuestionQuestionParamPredicate">>,
                    <<"openai.types.decision_create_params:QuestionQuestionParamChoice">>,
                    <<"openai.types.decision_create_params:QuestionQuestionParamScore">>
                ]}},
        <<"prompt_cache_key">> => raw,
        <<"prompt_cache_options">> => <<"openai.types.decision_create_params:PromptCacheOptions">>,
        <<"safety_identifier">> => raw
    };
fields(
    <<"openai.types.decision_create_params:InputDecisionInputAssistantMessageContentDecisionInputAssistantContentPartDecisionInputOutputText">>
) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.decision_create_params:InputDecisionInputAssistantMessageContentDecisionInputAssistantContentPartDecisionInputRefusal">>
) ->
    #{
        <<"refusal">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.decision_create_params:InputUnionMember1DecisionInputAssistantMessage">>) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.decision_create_params:InputDecisionInputAssistantMessageContentDecisionInputAssistantContentPartDecisionInputOutputText">>,
                        <<"openai.types.decision_create_params:InputDecisionInputAssistantMessageContentDecisionInputAssistantContentPartDecisionInputRefusal">>
                    ]}}
            ]},
        <<"role">> => raw,
        <<"phase">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.decision_create_params:InputUnionMember1DecisionInputCustomToolCall">>) ->
    #{
        <<"call_id">> => raw,
        <<"input">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(
    <<"openai.types.decision_create_params:InputUnionMember1DecisionInputCustomToolCallOutput">>
) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.decision_input_text_param:DecisionInputTextParam">>,
                        <<"openai.types.decision_input_image_param:DecisionInputImageParam">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.decision_create_params:InputUnionMember1DecisionInputDeveloperMessage">>) ->
    #{
        <<"content">> =>
            {union, [
                raw, {list, <<"openai.types.decision_input_text_param:DecisionInputTextParam">>}
            ]},
        <<"role">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.decision_create_params:InputUnionMember1DecisionInputFunctionCall">>) ->
    #{
        <<"arguments">> => raw,
        <<"call_id">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.decision_create_params:InputUnionMember1DecisionInputFunctionCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.decision_input_text_param:DecisionInputTextParam">>,
                        <<"openai.types.decision_input_image_param:DecisionInputImageParam">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.decision_create_params:InputUnionMember1DecisionInputSystemMessage">>) ->
    #{
        <<"content">> =>
            {union, [
                raw, {list, <<"openai.types.decision_input_text_param:DecisionInputTextParam">>}
            ]},
        <<"role">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.decision_create_params:InputUnionMember1DecisionInputUserMessage">>) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.decision_input_text_param:DecisionInputTextParam">>,
                        <<"openai.types.decision_input_image_param:DecisionInputImageParam">>,
                        <<"openai.types.shared_params.decision_input_json:DecisionInputJSON">>
                    ]}}
            ]},
        <<"role">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.decision_create_params:PromptCacheOptions">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.decision_create_params:QuestionQuestionParamChoice">>) ->
    #{
        <<"choices">> =>
            {list, <<"openai.types.decision_create_params:QuestionQuestionParamChoiceChoice">>},
        <<"instructions">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.shared_params.decision_question_input_text:DecisionQuestionInputText">>,
                        <<"openai.types.shared_params.decision_question_input_image:DecisionQuestionInputImage">>,
                        <<"openai.types.shared_params.decision_input_json:DecisionInputJSON">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.decision_create_params:QuestionQuestionParamChoiceChoice">>) ->
    #{
        <<"value">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.decision_create_params:QuestionQuestionParamPredicate">>) ->
    #{
        <<"instructions">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.shared_params.decision_question_input_text:DecisionQuestionInputText">>,
                        <<"openai.types.shared_params.decision_question_input_image:DecisionQuestionInputImage">>,
                        <<"openai.types.shared_params.decision_input_json:DecisionInputJSON">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.decision_create_params:QuestionQuestionParamScore">>) ->
    #{
        <<"instructions">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.shared_params.decision_question_input_text:DecisionQuestionInputText">>,
                        <<"openai.types.shared_params.decision_question_input_image:DecisionQuestionInputImage">>,
                        <<"openai.types.shared_params.decision_input_json:DecisionInputJSON">>
                    ]}}
            ]},
        <<"levels">> =>
            {list, <<"openai.types.decision_create_params:QuestionQuestionParamScoreLevel">>},
        <<"type">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.decision_create_params:QuestionQuestionParamScoreLevel">>) ->
    #{
        <<"label">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.decision_input_image_param:DecisionInputImageParam">>) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.decision_prompt_cache_breakpoint_param:DecisionPromptCacheBreakpointParam">>
    };
fields(<<"openai.types.decision_input_text_param:DecisionInputTextParam">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.decision_prompt_cache_breakpoint_param:DecisionPromptCacheBreakpointParam">>
    };
fields(
    <<"openai.types.decision_prompt_cache_breakpoint_param:DecisionPromptCacheBreakpointParam">>
) ->
    #{<<"mode">> => raw};
fields(<<"openai.types.live.audio_format_param:AudioPCM">>) ->
    #{
        <<"rate">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.audio_format_param:AudioPCMA">>) ->
    #{
        <<"rate">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.audio_format_param:AudioPCMU">>) ->
    #{
        <<"rate">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.client_config_param:ClientConfigParam">>) ->
    #{
        <<"data_channel">> =>
            <<"openai.types.live.data_channel_config_param:DataChannelConfigParam">>
    };
fields(<<"openai.types.live.client_delegation_param:ClientDelegationParam">>) ->
    #{
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw
    };
fields(<<"openai.types.live.commentary_append_event_param:CommentaryAppendEventParam">>) ->
    #{
        <<"content">> => raw,
        <<"delegation_id">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.connect_client_event_param:TransportDtmfSend">>) ->
    #{
        <<"event">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.custom_voice_param:CustomVoiceParam">>) ->
    #{<<"id">> => raw};
fields(<<"openai.types.live.data_channel_config_param:DataChannelConfigParam">>) ->
    #{
        <<"allowed_client_events">> => {union, [raw, {list, raw}]},
        <<"allowed_server_events">> =>
            {union, [
                raw,
                {list, <<"openai.types.live.server_event_selector_param:ServerEventSelectorParam">>}
            ]}
    };
fields(<<"openai.types.live.decision_assistant_message_param:ContentPartOutputText">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_assistant_message_param:ContentPartRefusal">>) ->
    #{
        <<"refusal">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_assistant_message_param:DecisionAssistantMessageParam">>) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.live.decision_assistant_message_param:ContentPartOutputText">>,
                        <<"openai.types.live.decision_assistant_message_param:ContentPartRefusal">>
                    ]}}
            ]},
        <<"role">> => raw,
        <<"id">> => raw,
        <<"phase">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_choice_option_param:DecisionChoiceOptionParam">>) ->
    #{
        <<"value">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.live.decision_create_event_param:DecisionCreateEventParam">>) ->
    #{
        <<"event_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_developer_message_param:DecisionDeveloperMessageParam">>) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list, <<"openai.types.live.decision_input_text_param:DecisionInputTextParam">>}
            ]},
        <<"role">> => raw,
        <<"id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_input_text_param:DecisionInputTextParam">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_item_create_event_param:DecisionItemCreateEventParam">>) ->
    #{
        <<"item">> =>
            {union, [
                <<"openai.types.live.decision_user_message_param:DecisionUserMessageParam">>,
                <<"openai.types.live.decision_developer_message_param:DecisionDeveloperMessageParam">>,
                <<"openai.types.live.decision_system_message_param:DecisionSystemMessageParam">>,
                <<"openai.types.live.decision_assistant_message_param:DecisionAssistantMessageParam">>,
                <<"openai.types.live.decision_item_create_event_param:ItemFunctionCall">>,
                <<"openai.types.live.decision_item_create_event_param:ItemFunctionCallOutput">>,
                <<"openai.types.live.decision_item_create_event_param:ItemCustomToolCall">>,
                <<"openai.types.live.decision_item_create_event_param:ItemCustomToolCallOutput">>
            ]},
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.decision_item_create_event_param:ItemCustomToolCall">>) ->
    #{
        <<"call_id">> => raw,
        <<"input">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.live.decision_item_create_event_param:ItemCustomToolCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.live.decision_input_text_param:DecisionInputTextParam">>,
                        <<"openai.types.live.decision_item_create_event_param:ItemCustomToolCallOutputOutputPartsInputImage">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"status">> => raw
    };
fields(
    <<"openai.types.live.decision_item_create_event_param:ItemCustomToolCallOutputOutputPartsInputImage">>
) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw
    };
fields(<<"openai.types.live.decision_item_create_event_param:ItemFunctionCall">>) ->
    #{
        <<"arguments">> => raw,
        <<"call_id">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.live.decision_item_create_event_param:ItemFunctionCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.live.decision_input_text_param:DecisionInputTextParam">>,
                        <<"openai.types.live.decision_item_create_event_param:ItemFunctionCallOutputOutputPartsInputImage">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"status">> => raw
    };
fields(
    <<"openai.types.live.decision_item_create_event_param:ItemFunctionCallOutputOutputPartsInputImage">>
) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw
    };
fields(<<"openai.types.live.decision_item_delete_event_param:DecisionItemDeleteEventParam">>) ->
    #{
        <<"item_id">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.decision_question_param:Choice">>) ->
    #{
        <<"choices">> =>
            {list, <<"openai.types.live.decision_choice_option_param:DecisionChoiceOptionParam">>},
        <<"instructions">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.live.decision_input_text_param:DecisionInputTextParam">>,
                        <<"openai.types.live.decision_question_param:ChoiceInstructionsPartsInputImage">>,
                        <<"openai.types.live.decision_question_param:ChoiceInstructionsPartsInputJSON">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.live.decision_question_param:ChoiceInstructionsPartsInputImage">>) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw
    };
fields(<<"openai.types.live.decision_question_param:ChoiceInstructionsPartsInputJSON">>) ->
    #{
        <<"data">> => {union, [raw, {list, raw}]},
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_question_param:Predicate">>) ->
    #{
        <<"instructions">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.live.decision_input_text_param:DecisionInputTextParam">>,
                        <<"openai.types.live.decision_question_param:PredicateInstructionsPartsInputImage">>,
                        <<"openai.types.live.decision_question_param:PredicateInstructionsPartsInputJSON">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.live.decision_question_param:PredicateInstructionsPartsInputImage">>) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw
    };
fields(<<"openai.types.live.decision_question_param:PredicateInstructionsPartsInputJSON">>) ->
    #{
        <<"data">> => {union, [raw, {list, raw}]},
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_question_param:Score">>) ->
    #{
        <<"instructions">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.live.decision_input_text_param:DecisionInputTextParam">>,
                        <<"openai.types.live.decision_question_param:ScoreInstructionsPartsInputImage">>,
                        <<"openai.types.live.decision_question_param:ScoreInstructionsPartsInputJSON">>
                    ]}}
            ]},
        <<"levels">> => {list, <<"openai.types.live.decision_question_param:ScoreLevel">>},
        <<"type">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.live.decision_question_param:ScoreInstructionsPartsInputImage">>) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw
    };
fields(<<"openai.types.live.decision_question_param:ScoreInstructionsPartsInputJSON">>) ->
    #{
        <<"data">> => {union, [raw, {list, raw}]},
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_question_param:ScoreLevel">>) ->
    #{
        <<"label">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.live.decision_system_message_param:DecisionSystemMessageParam">>) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list, <<"openai.types.live.decision_input_text_param:DecisionInputTextParam">>}
            ]},
        <<"role">> => raw,
        <<"id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_trigger_param:DecisionTriggerParam">>) ->
    #{
        <<"decisions">> => <<"openai.types.live.decision_trigger_param:Decisions">>,
        <<"event_type">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_trigger_param:Decisions">>) ->
    #{
        <<"questions">> =>
            {list,
                {union, [
                    <<"openai.types.live.decision_question_param:Choice">>,
                    <<"openai.types.live.decision_question_param:Predicate">>,
                    <<"openai.types.live.decision_question_param:Score">>
                ]}}
    };
fields(<<"openai.types.live.decision_user_message_param:ContentPartInputImage">>) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw
    };
fields(<<"openai.types.live.decision_user_message_param:ContentPartInputJSON">>) ->
    #{
        <<"data">> => {union, [raw, {list, raw}]},
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_user_message_param:ContentPartInputText">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.decision_user_message_param:DecisionUserMessageParam">>) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.live.decision_user_message_param:ContentPartInputText">>,
                        <<"openai.types.live.decision_user_message_param:ContentPartInputImage">>,
                        <<"openai.types.live.decision_user_message_param:ContentPartInputJSON">>
                    ]}}
            ]},
        <<"role">> => raw,
        <<"id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.decisions_delegation_config_param:DecisionsDelegationConfigParam">>) ->
    #{
        <<"model">> => raw,
        <<"questions">> =>
            {list,
                {union, [
                    <<"openai.types.live.decision_question_param:Choice">>,
                    <<"openai.types.live.decision_question_param:Predicate">>,
                    <<"openai.types.live.decision_question_param:Score">>
                ]}}
    };
fields(
    <<"openai.types.live.decisions_delegation_update_config_param:DecisionsDelegationUpdateConfigParam">>
) ->
    #{
        <<"model">> => raw,
        <<"questions">> =>
            {list,
                {union, [
                    <<"openai.types.live.decision_question_param:Choice">>,
                    <<"openai.types.live.decision_question_param:Predicate">>,
                    <<"openai.types.live.decision_question_param:Score">>
                ]}}
    };
fields(<<"openai.types.live.fork_session_config_param:Audio">>) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.live.audio_format_param:AudioPCM">>,
                <<"openai.types.live.audio_format_param:AudioPCMU">>,
                <<"openai.types.live.audio_format_param:AudioPCMA">>
            ]}
    };
fields(<<"openai.types.live.fork_session_config_param:Delegation">>) ->
    #{
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw,
        <<"responses">> =>
            <<"openai.types.live.responses_delegation_update_config_param:ResponsesDelegationUpdateConfigParam">>
    };
fields(<<"openai.types.live.fork_session_config_param:ForkSessionConfigParam">>) ->
    #{
        <<"audio">> => <<"openai.types.live.fork_session_config_param:Audio">>,
        <<"client">> => <<"openai.types.live.client_config_param:ClientConfigParam">>,
        <<"delegation">> => <<"openai.types.live.fork_session_config_param:Delegation">>,
        <<"store">> => raw
    };
fields(<<"openai.types.live.fork_session_start_event_param:ForkSessionStartEventParam">>) ->
    #{
        <<"session">> => <<"openai.types.live.fork_session_config_param:ForkSessionConfigParam">>,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.function_tool_param:FunctionToolParam">>) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw,
        <<"description">> => raw,
        <<"parameters">> => raw,
        <<"strict">> => raw
    };
fields(<<"openai.types.live.initial_item_param:Assistant">>) ->
    #{
        <<"content">> =>
            {list,
                {union, [
                    <<"openai.types.live.initial_item_param:AssistantContentText">>,
                    <<"openai.types.live.initial_item_param:AssistantContentOutputText">>
                ]}},
        <<"role">> => raw,
        <<"id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.initial_item_param:AssistantContentOutputText">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.initial_item_param:AssistantContentText">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.initial_item_param:Developer">>) ->
    #{
        <<"content">> => {list, <<"openai.types.live.initial_item_param:DeveloperContent">>},
        <<"role">> => raw,
        <<"id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.initial_item_param:DeveloperContent">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.initial_item_param:User">>) ->
    #{
        <<"content">> => {list, <<"openai.types.live.initial_item_param:UserContent">>},
        <<"role">> => raw,
        <<"id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.initial_item_param:UserContent">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.input_audio_append_event_param:InputAudioAppendEventParam">>) ->
    #{
        <<"audio">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.input_audio_mute_event_param:InputAudioMuteEventParam">>) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.input_audio_unmute_event_param:InputAudioUnmuteEventParam">>) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.instructions_append_event_param:InstructionsAppendEventParam">>) ->
    #{
        <<"content">> => raw,
        <<"delegation_id">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.live_create_params:LiveCreateParams">>) ->
    #{
        <<"session">> => <<"openai.types.live.media_session_config_param:MediaSessionConfigParam">>,
        <<"transport">> => <<"openai.types.live.live_create_params:Transport">>
    };
fields(<<"openai.types.live.live_create_params:Transport">>) ->
    #{
        <<"sdp">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.media_session_config_param:Audio">>) ->
    #{<<"output">> => <<"openai.types.live.media_session_config_param:AudioOutput">>};
fields(<<"openai.types.live.media_session_config_param:AudioOutput">>) ->
    #{<<"voice">> => {union, [raw, <<"openai.types.live.custom_voice_param:CustomVoiceParam">>]}};
fields(<<"openai.types.live.media_session_config_param:DelegationDecisions">>) ->
    #{
        <<"decisions">> =>
            <<"openai.types.live.decisions_delegation_config_param:DecisionsDelegationConfigParam">>,
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw
    };
fields(<<"openai.types.live.media_session_config_param:DelegationResponses">>) ->
    #{
        <<"responses">> =>
            <<"openai.types.live.responses_delegation_config_param:ResponsesDelegationConfigParam">>,
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw
    };
fields(<<"openai.types.live.media_session_config_param:MediaSessionConfigParam">>) ->
    #{
        <<"model">> => raw,
        <<"idle_timeout_s">> => raw,
        <<"speech_eagerness">> => raw,
        <<"wake_policy">> => <<"openai.types.live.media_session_config_param:WakePolicy">>,
        <<"audio">> => <<"openai.types.live.media_session_config_param:Audio">>,
        <<"client">> => <<"openai.types.live.client_config_param:ClientConfigParam">>,
        <<"delegation">> =>
            {union, [
                <<"openai.types.live.client_delegation_param:ClientDelegationParam">>,
                <<"openai.types.live.media_session_config_param:DelegationResponses">>,
                <<"openai.types.live.media_session_config_param:DelegationDecisions">>
            ]},
        <<"input">> =>
            {list,
                {union, [
                    <<"openai.types.live.initial_item_param:Developer">>,
                    <<"openai.types.live.initial_item_param:User">>,
                    <<"openai.types.live.initial_item_param:Assistant">>
                ]}},
        <<"instructions">> => raw,
        <<"safety_identifier">> => raw,
        <<"store">> => raw,
        <<"triggers">> =>
            {list, <<"openai.types.live.decision_trigger_param:DecisionTriggerParam">>}
    };
fields(<<"openai.types.live.media_session_fork_config_param:Delegation">>) ->
    #{
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw,
        <<"responses">> =>
            <<"openai.types.live.responses_delegation_update_config_param:ResponsesDelegationUpdateConfigParam">>
    };
fields(<<"openai.types.live.media_session_fork_config_param:MediaSessionForkConfigParam">>) ->
    #{
        <<"client">> => <<"openai.types.live.client_config_param:ClientConfigParam">>,
        <<"delegation">> => <<"openai.types.live.media_session_fork_config_param:Delegation">>,
        <<"store">> => raw
    };
fields(
    <<"openai.types.live.output_audio_fixture_play_event_param:OutputAudioFixturePlayEventParam">>
) ->
    #{
        <<"audio">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.response_create_event_param:ResponseCreateEventParam">>) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.response_item_create_event_param:ResponseItemCreateEventParam">>) ->
    #{
        <<"item">> =>
            {union, [
                <<"openai.types.responses.easy_input_message_param:EasyInputMessageParam">>,
                <<"openai.types.responses.response_input_item_param:Message">>,
                <<"openai.types.responses.response_output_message_param:ResponseOutputMessageParam">>,
                <<"openai.types.responses.response_file_search_tool_call_param:ResponseFileSearchToolCallParam">>,
                <<"openai.types.responses.response_computer_tool_call_param:ResponseComputerToolCallParam">>,
                <<"openai.types.responses.response_input_item_param:ComputerCallOutput">>,
                <<"openai.types.responses.response_function_web_search_param:ResponseFunctionWebSearchParam">>,
                <<"openai.types.responses.response_function_tool_call_param:ResponseFunctionToolCallParam">>,
                <<"openai.types.responses.response_input_item_param:FunctionCallOutput">>,
                <<"openai.types.responses.response_input_item_param:ToolSearchCall">>,
                <<"openai.types.responses.response_tool_search_output_item_param_param:ResponseToolSearchOutputItemParamParam">>,
                <<"openai.types.responses.response_input_item_param:AdditionalTools">>,
                <<"openai.types.responses.response_configuration_update_item_param_param:ResponseConfigurationUpdateItemParamParam">>,
                <<"openai.types.responses.response_reasoning_item_param:ResponseReasoningItemParam">>,
                <<"openai.types.responses.response_compaction_item_param_param:ResponseCompactionItemParamParam">>,
                <<"openai.types.responses.response_input_item_param:ImageGenerationCall">>,
                <<"openai.types.responses.response_code_interpreter_tool_call_param:ResponseCodeInterpreterToolCallParam">>,
                <<"openai.types.responses.response_input_item_param:LocalShellCall">>,
                <<"openai.types.responses.response_input_item_param:LocalShellCallOutput">>,
                <<"openai.types.responses.response_input_item_param:ShellCall">>,
                <<"openai.types.responses.response_input_item_param:ShellCallOutput">>,
                <<"openai.types.responses.response_input_item_param:ApplyPatchCall">>,
                <<"openai.types.responses.response_input_item_param:ApplyPatchCallOutput">>,
                <<"openai.types.responses.response_input_item_param:McpListTools">>,
                <<"openai.types.responses.response_input_item_param:McpApprovalRequest">>,
                <<"openai.types.responses.response_input_item_param:McpApprovalResponse">>,
                <<"openai.types.responses.response_input_item_param:McpCall">>,
                <<"openai.types.responses.response_custom_tool_call_output_param:ResponseCustomToolCallOutputParam">>,
                <<"openai.types.responses.response_custom_tool_call_param:ResponseCustomToolCallParam">>,
                <<"openai.types.responses.response_input_item_param:CompactionTrigger">>,
                <<"openai.types.responses.response_input_item_param:ItemReference">>,
                <<"openai.types.responses.response_input_item_param:Program">>,
                <<"openai.types.responses.response_input_item_param:ProgramOutput">>
            ]},
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.responses_delegation_config_param:Reasoning">>) ->
    #{
        <<"effort">> => raw,
        <<"summary">> => raw
    };
fields(<<"openai.types.live.responses_delegation_config_param:ResponsesDelegationConfigParam">>) ->
    #{
        <<"model">> => raw,
        <<"include_input_audio">> => raw,
        <<"instructions">> => raw,
        <<"max_output_tokens">> => raw,
        <<"parallel_tool_calls">> => raw,
        <<"reasoning">> => <<"openai.types.live.responses_delegation_config_param:Reasoning">>,
        <<"service_tier">> => raw,
        <<"text">> => <<"openai.types.live.responses_delegation_config_param:Text">>,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveFunctionToolChoiceParam">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveMCPToolChoiceParam">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceFileSearch">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceWebSearch">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceWebSearchPreview">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceImageGeneration">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceComputer">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceCodeInterpreter">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceProgrammaticToolCalling">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceShell">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceCustom">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceApplyPatch">>,
                <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.live.function_tool_param:FunctionToolParam">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolWebSearch">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolFileSearch">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolCodeInterpreter">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolShell">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolImageGeneration">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolMcp">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolCustom">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolNamespace">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolSearch">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolProgrammaticToolCalling">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolComputer">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolApplyPatch">>
                ]}}
    };
fields(<<"openai.types.live.responses_delegation_config_param:Text">>) ->
    #{<<"verbosity">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolApplyPatch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceApplyPatch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceCodeInterpreter">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceComputer">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceCustom">>) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceFileSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceImageGeneration">>) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParam">>
) ->
    #{
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolLiveFunctionToolChoiceParam">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolLiveMCPToolChoiceParam">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolFileSearch">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolWebSearch">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolWebSearchPreview">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolImageGeneration">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolComputer">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolCodeInterpreter">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolProgrammaticToolCalling">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolShell">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolCustom">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolApplyPatch">>
                ]}},
        <<"type">> => raw,
        <<"mode">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolApplyPatch">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolCodeInterpreter">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolComputer">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolCustom">>
) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolFileSearch">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolImageGeneration">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolLiveFunctionToolChoiceParam">>
) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolLiveMCPToolChoiceParam">>
) ->
    #{
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolProgrammaticToolCalling">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolShell">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolWebSearch">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolWebSearchPreview">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveFunctionToolChoiceParam">>
) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceLiveMCPToolChoiceParam">>) ->
    #{
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceProgrammaticToolCalling">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceShell">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceWebSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolChoiceWebSearchPreview">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolCodeInterpreter">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolComputer">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolCustom">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolFileSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolImageGeneration">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolMcp">>) ->
    #{
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"allowed_tools">> =>
            {union, [
                {list, raw},
                <<"openai.types.live.responses_delegation_config_param:ToolMcpAllowedToolsLiveMCPToolFilterParam">>
            ]},
        <<"authorization">> => raw,
        <<"connector_id">> => raw,
        <<"defer_loading">> => raw,
        <<"headers">> => raw,
        <<"require_approval">> =>
            {union, [
                raw,
                <<"openai.types.live.responses_delegation_config_param:ToolMcpRequireApprovalLiveMCPRequireApprovalFilterParam">>
            ]},
        <<"server_description">> => raw,
        <<"server_label">> => raw,
        <<"server_url">> => raw,
        <<"tunnel_id">> => raw
    };
fields(<<"openai.types.live.responses_delegation_config_param:ToolNamespace">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolProgrammaticToolCalling">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_config_param:ToolShell">>) ->
    #{
        <<"type">> => raw,
        <<"environment">> =>
            {union, [
                <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAuto">>,
                <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerReference">>,
                <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentLocal">>
            ]}
    };
fields(<<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAuto">>) ->
    #{
        <<"type">> => raw,
        <<"file_ids">> => {list, raw},
        <<"memory_limit">> => raw,
        <<"network_policy">> =>
            {union, [
                <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAutoNetworkPolicyDisabled">>,
                <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAutoNetworkPolicyAllowlist">>
            ]},
        <<"skills">> =>
            {list,
                {union, [
                    <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAutoSkillSkillReference">>,
                    <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAutoSkillInline">>
                ]}}
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAutoNetworkPolicyAllowlist">>
) ->
    #{
        <<"allowed_domains">> => {list, raw},
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAutoNetworkPolicyDisabled">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAutoSkillInline">>
) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"source">> =>
            <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAutoSkillInlineSource">>,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAutoSkillInlineSource">>
) ->
    #{
        <<"data">> => raw,
        <<"media_type">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerAutoSkillSkillReference">>
) ->
    #{
        <<"skill_id">> => raw,
        <<"type">> => raw,
        <<"version">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentContainerReference">>
) ->
    #{
        <<"container_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentLocal">>) ->
    #{
        <<"type">> => raw,
        <<"skills">> =>
            {list,
                <<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentLocalSkill">>}
    };
fields(<<"openai.types.live.responses_delegation_config_param:ToolShellEnvironmentLocalSkill">>) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"path">> => raw
    };
fields(<<"openai.types.live.responses_delegation_config_param:ToolWebSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:Reasoning">>) ->
    #{
        <<"effort">> => raw,
        <<"summary">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ResponsesDelegationUpdateConfigParam">>
) ->
    #{
        <<"instructions">> => raw,
        <<"max_output_tokens">> => raw,
        <<"model">> => raw,
        <<"parallel_tool_calls">> => raw,
        <<"reasoning">> =>
            <<"openai.types.live.responses_delegation_update_config_param:Reasoning">>,
        <<"service_tier">> => raw,
        <<"text">> => <<"openai.types.live.responses_delegation_update_config_param:Text">>,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveFunctionToolChoiceParam">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveMCPToolChoiceParam">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceFileSearch">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceWebSearch">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceWebSearchPreview">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceImageGeneration">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceComputer">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceCodeInterpreter">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceProgrammaticToolCalling">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceShell">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceCustom">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceApplyPatch">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.live.function_tool_param:FunctionToolParam">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolWebSearch">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolFileSearch">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolCodeInterpreter">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolShell">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolImageGeneration">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolMcp">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolCustom">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolNamespace">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolSearch">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolProgrammaticToolCalling">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolComputer">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolApplyPatch">>
                ]}}
    };
fields(<<"openai.types.live.responses_delegation_update_config_param:Text">>) ->
    #{<<"verbosity">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolApplyPatch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolChoiceApplyPatch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolChoiceCodeInterpreter">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolChoiceComputer">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolChoiceCustom">>) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolChoiceFileSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolChoiceImageGeneration">>) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParam">>
) ->
    #{
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolLiveFunctionToolChoiceParam">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolLiveMCPToolChoiceParam">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolFileSearch">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolWebSearch">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolWebSearchPreview">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolImageGeneration">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolComputer">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolCodeInterpreter">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolProgrammaticToolCalling">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolShell">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolCustom">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolApplyPatch">>
                ]}},
        <<"type">> => raw,
        <<"mode">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolApplyPatch">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolCodeInterpreter">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolComputer">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolCustom">>
) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolFileSearch">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolImageGeneration">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolLiveFunctionToolChoiceParam">>
) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolLiveMCPToolChoiceParam">>
) ->
    #{
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolProgrammaticToolCalling">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolShell">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolWebSearch">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveAllowedToolsChoiceParamToolWebSearchPreview">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveFunctionToolChoiceParam">>
) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceLiveMCPToolChoiceParam">>
) ->
    #{
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolChoiceProgrammaticToolCalling">>
) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolChoiceShell">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolChoiceWebSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolChoiceWebSearchPreview">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolCodeInterpreter">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolComputer">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolCustom">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolFileSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolImageGeneration">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolMcp">>) ->
    fields(<<"openai.types.live.responses_delegation_config_param:ToolMcp">>);
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolNamespace">>) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolProgrammaticToolCalling">>
) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolShell">>) ->
    #{
        <<"type">> => raw,
        <<"environment">> =>
            {union, [
                <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAuto">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerReference">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentLocal">>
            ]}
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAuto">>
) ->
    #{
        <<"type">> => raw,
        <<"file_ids">> => {list, raw},
        <<"memory_limit">> => raw,
        <<"network_policy">> =>
            {union, [
                <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAutoNetworkPolicyDisabled">>,
                <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAutoNetworkPolicyAllowlist">>
            ]},
        <<"skills">> =>
            {list,
                {union, [
                    <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAutoSkillSkillReference">>,
                    <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAutoSkillInline">>
                ]}}
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAutoNetworkPolicyAllowlist">>
) ->
    #{
        <<"allowed_domains">> => {list, raw},
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAutoNetworkPolicyDisabled">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAutoSkillInline">>
) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"source">> =>
            <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAutoSkillInlineSource">>,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAutoSkillInlineSource">>
) ->
    #{
        <<"data">> => raw,
        <<"media_type">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerAutoSkillSkillReference">>
) ->
    #{
        <<"skill_id">> => raw,
        <<"type">> => raw,
        <<"version">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentContainerReference">>
) ->
    #{
        <<"container_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentLocal">>) ->
    #{
        <<"type">> => raw,
        <<"skills">> =>
            {list,
                <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentLocalSkill">>}
    };
fields(
    <<"openai.types.live.responses_delegation_update_config_param:ToolShellEnvironmentLocalSkill">>
) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"path">> => raw
    };
fields(<<"openai.types.live.responses_delegation_update_config_param:ToolWebSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.live.server_event_selector_param:ServerEventSelectorParam">>) ->
    #{
        <<"type">> => raw,
        <<"response_event">> => raw
    };
fields(<<"openai.types.live.session_accept_params:Session">>) ->
    #{
        <<"model">> => raw,
        <<"speech_eagerness">> => raw,
        <<"type">> => raw,
        <<"audio">> => <<"openai.types.live.session_accept_params:SessionAudio">>,
        <<"delegation">> =>
            {union, [
                <<"openai.types.live.client_delegation_param:ClientDelegationParam">>,
                <<"openai.types.live.session_accept_params:SessionDelegationResponses">>,
                <<"openai.types.live.session_accept_params:SessionDelegationDecisions">>
            ]},
        <<"input">> =>
            {list,
                {union, [
                    <<"openai.types.live.initial_item_param:Developer">>,
                    <<"openai.types.live.initial_item_param:User">>,
                    <<"openai.types.live.initial_item_param:Assistant">>
                ]}},
        <<"instructions">> => raw,
        <<"safety_identifier">> => raw,
        <<"store">> => raw,
        <<"triggers">> =>
            {list, <<"openai.types.live.decision_trigger_param:DecisionTriggerParam">>}
    };
fields(<<"openai.types.live.session_accept_params:SessionAcceptParams">>) ->
    #{<<"session">> => <<"openai.types.live.session_accept_params:Session">>};
fields(<<"openai.types.live.session_accept_params:SessionAudio">>) ->
    #{<<"output">> => <<"openai.types.live.session_accept_params:SessionAudioOutput">>};
fields(<<"openai.types.live.session_accept_params:SessionAudioOutput">>) ->
    #{<<"voice">> => {union, [raw, <<"openai.types.live.custom_voice_param:CustomVoiceParam">>]}};
fields(<<"openai.types.live.session_accept_params:SessionDelegationDecisions">>) ->
    #{
        <<"decisions">> =>
            <<"openai.types.live.decisions_delegation_config_param:DecisionsDelegationConfigParam">>,
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw
    };
fields(<<"openai.types.live.session_accept_params:SessionDelegationResponses">>) ->
    #{
        <<"responses">> =>
            <<"openai.types.live.responses_delegation_config_param:ResponsesDelegationConfigParam">>,
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw
    };
fields(<<"openai.types.live.session_close_event_param:SessionCloseEventParam">>) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.session_config_param:Audio">>) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.live.audio_format_param:AudioPCM">>,
                <<"openai.types.live.audio_format_param:AudioPCMU">>,
                <<"openai.types.live.audio_format_param:AudioPCMA">>
            ]},
        <<"output">> => <<"openai.types.live.session_config_param:AudioOutput">>
    };
fields(<<"openai.types.live.session_config_param:AudioOutput">>) ->
    #{<<"voice">> => {union, [raw, <<"openai.types.live.custom_voice_param:CustomVoiceParam">>]}};
fields(<<"openai.types.live.session_config_param:DelegationDecisions">>) ->
    #{
        <<"decisions">> =>
            <<"openai.types.live.decisions_delegation_config_param:DecisionsDelegationConfigParam">>,
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw
    };
fields(<<"openai.types.live.session_config_param:DelegationResponses">>) ->
    #{
        <<"responses">> =>
            <<"openai.types.live.responses_delegation_config_param:ResponsesDelegationConfigParam">>,
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw
    };
fields(<<"openai.types.live.session_config_param:SessionConfigParam">>) ->
    #{
        <<"model">> => raw,
        <<"speech_eagerness">> => raw,
        <<"audio">> => <<"openai.types.live.session_config_param:Audio">>,
        <<"client">> => <<"openai.types.live.client_config_param:ClientConfigParam">>,
        <<"delegation">> =>
            {union, [
                <<"openai.types.live.client_delegation_param:ClientDelegationParam">>,
                <<"openai.types.live.session_config_param:DelegationResponses">>,
                <<"openai.types.live.session_config_param:DelegationDecisions">>
            ]},
        <<"input">> =>
            {list,
                {union, [
                    <<"openai.types.live.initial_item_param:Developer">>,
                    <<"openai.types.live.initial_item_param:User">>,
                    <<"openai.types.live.initial_item_param:Assistant">>
                ]}},
        <<"instructions">> => raw,
        <<"safety_identifier">> => raw,
        <<"store">> => raw,
        <<"triggers">> =>
            {list, <<"openai.types.live.decision_trigger_param:DecisionTriggerParam">>}
    };
fields(<<"openai.types.live.session_fork_params:SessionForkParams">>) ->
    #{
        <<"transport">> => <<"openai.types.live.session_fork_params:Transport">>,
        <<"session">> =>
            <<"openai.types.live.media_session_fork_config_param:MediaSessionForkConfigParam">>
    };
fields(<<"openai.types.live.session_fork_params:Transport">>) ->
    #{
        <<"sdp">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.live.session_refer_params:SessionReferParams">>) ->
    #{<<"target_uri">> => raw};
fields(<<"openai.types.live.session_reject_params:SessionRejectParams">>) ->
    #{<<"status_code">> => raw};
fields(<<"openai.types.live.session_start_event_param:SessionStartEventParam">>) ->
    #{
        <<"session">> => <<"openai.types.live.session_config_param:SessionConfigParam">>,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.session_update_config_param:DelegationDecisions">>) ->
    #{
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw,
        <<"decisions">> =>
            <<"openai.types.live.decisions_delegation_update_config_param:DecisionsDelegationUpdateConfigParam">>
    };
fields(<<"openai.types.live.session_update_config_param:DelegationResponses">>) ->
    #{
        <<"type">> => raw,
        <<"acknowledgement_delay_ms">> => raw,
        <<"responses">> =>
            <<"openai.types.live.responses_delegation_update_config_param:ResponsesDelegationUpdateConfigParam">>
    };
fields(<<"openai.types.live.session_update_config_param:SessionUpdateConfigParam">>) ->
    #{
        <<"delegation">> =>
            {union, [
                <<"openai.types.live.client_delegation_param:ClientDelegationParam">>,
                <<"openai.types.live.session_update_config_param:DelegationResponses">>,
                <<"openai.types.live.session_update_config_param:DelegationDecisions">>
            ]},
        <<"triggers">> =>
            {list, <<"openai.types.live.decision_trigger_param:DecisionTriggerParam">>}
    };
fields(<<"openai.types.live.session_update_event_param:SessionUpdateEventParam">>) ->
    #{
        <<"session">> =>
            <<"openai.types.live.session_update_config_param:SessionUpdateConfigParam">>,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.live.sideband_connect_params:SidebandConnectParams">>) ->
    #{<<"graceful_close">> => raw};
fields(<<"openai.types.live.thinking_append_event_param:ThinkingAppendEventParam">>) ->
    #{
        <<"content">> => raw,
        <<"delegation_id">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.realtime.audio_transcription_param:AudioTranscriptionParam">>) ->
    #{
        <<"delay">> => raw,
        <<"keywords">> => {list, raw},
        <<"language">> => raw,
        <<"languages">> => {list, raw},
        <<"model">> => raw,
        <<"prompt">> => raw
    };
fields(<<"openai.types.realtime.call_accept_params:CallAcceptParams">>) ->
    #{
        <<"type">> => raw,
        <<"audio">> =>
            <<"openai.types.realtime.realtime_audio_config_param:RealtimeAudioConfigParam">>,
        <<"include">> => {list, raw},
        <<"instructions">> => raw,
        <<"max_output_tokens">> => raw,
        <<"model">> => raw,
        <<"output_modalities">> => {list, raw},
        <<"parallel_tool_calls">> => raw,
        <<"prompt">> => <<"openai.types.responses.response_prompt_param:ResponsePromptParam">>,
        <<"reasoning">> =>
            <<"openai.types.realtime.realtime_reasoning_param:RealtimeReasoningParam">>,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.responses.tool_choice_function_param:ToolChoiceFunctionParam">>,
                <<"openai.types.responses.tool_choice_mcp_param:ToolChoiceMcpParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.realtime.realtime_function_tool_param:RealtimeFunctionToolParam">>,
                    <<"openai.types.realtime.realtime_tools_config_param:Mcp">>
                ]}},
        <<"tracing">> =>
            {union, [
                raw, <<"openai.types.realtime.realtime_tracing_config_param:TracingConfiguration">>
            ]},
        <<"truncation">> =>
            {union, [
                raw,
                <<"openai.types.realtime.realtime_truncation_retention_ratio_param:RealtimeTruncationRetentionRatioParam">>
            ]}
    };
fields(<<"openai.types.realtime.call_create_params:CallCreateParams">>) ->
    #{
        <<"sdp">> => raw,
        <<"session">> =>
            <<"openai.types.realtime.realtime_session_create_request_param:RealtimeSessionCreateRequestParam">>
    };
fields(<<"openai.types.realtime.call_refer_params:CallReferParams">>) ->
    #{<<"target_uri">> => raw};
fields(<<"openai.types.realtime.call_reject_params:CallRejectParams">>) ->
    #{<<"status_code">> => raw};
fields(<<"openai.types.realtime.client_secret_create_params:ClientSecretCreateParams">>) ->
    #{
        <<"expires_after">> => <<"openai.types.realtime.client_secret_create_params:ExpiresAfter">>,
        <<"session">> =>
            {union, [
                <<"openai.types.realtime.realtime_session_create_request_param:RealtimeSessionCreateRequestParam">>,
                <<"openai.types.realtime.realtime_transcription_session_create_request_param:RealtimeTranscriptionSessionCreateRequestParam">>
            ]}
    };
fields(<<"openai.types.realtime.client_secret_create_params:ExpiresAfter">>) ->
    #{
        <<"anchor">> => raw,
        <<"seconds">> => raw
    };
fields(
    <<"openai.types.realtime.conversation_item_create_event_param:ConversationItemCreateEventParam">>
) ->
    #{
        <<"item">> =>
            {union, [
                <<"openai.types.realtime.realtime_conversation_item_system_message_param:RealtimeConversationItemSystemMessageParam">>,
                <<"openai.types.realtime.realtime_conversation_item_user_message_param:RealtimeConversationItemUserMessageParam">>,
                <<"openai.types.realtime.realtime_conversation_item_assistant_message_param:RealtimeConversationItemAssistantMessageParam">>,
                <<"openai.types.realtime.realtime_conversation_item_function_call_param:RealtimeConversationItemFunctionCallParam">>,
                <<"openai.types.realtime.realtime_conversation_item_function_call_output_param:RealtimeConversationItemFunctionCallOutputParam">>,
                <<"openai.types.realtime.realtime_mcp_approval_response_param:RealtimeMcpApprovalResponseParam">>,
                <<"openai.types.realtime.realtime_mcp_list_tools_param:RealtimeMcpListToolsParam">>,
                <<"openai.types.realtime.realtime_mcp_tool_call_param:RealtimeMcpToolCallParam">>,
                <<"openai.types.realtime.realtime_mcp_approval_request_param:RealtimeMcpApprovalRequestParam">>
            ]},
        <<"type">> => raw,
        <<"event_id">> => raw,
        <<"previous_item_id">> => raw
    };
fields(
    <<"openai.types.realtime.conversation_item_delete_event_param:ConversationItemDeleteEventParam">>
) ->
    #{
        <<"item_id">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(
    <<"openai.types.realtime.conversation_item_retrieve_event_param:ConversationItemRetrieveEventParam">>
) ->
    #{
        <<"item_id">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(
    <<"openai.types.realtime.conversation_item_truncate_event_param:ConversationItemTruncateEventParam">>
) ->
    #{
        <<"audio_end_ms">> => raw,
        <<"content_index">> => raw,
        <<"item_id">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(
    <<"openai.types.realtime.input_audio_buffer_append_event_param:InputAudioBufferAppendEventParam">>
) ->
    #{
        <<"audio">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(
    <<"openai.types.realtime.input_audio_buffer_clear_event_param:InputAudioBufferClearEventParam">>
) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(
    <<"openai.types.realtime.input_audio_buffer_commit_event_param:InputAudioBufferCommitEventParam">>
) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(
    <<"openai.types.realtime.output_audio_buffer_clear_event_param:OutputAudioBufferClearEventParam">>
) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.realtime.realtime_audio_config_input_param:NoiseReduction">>) ->
    #{
        <<"strength">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.realtime.realtime_audio_config_input_param:RealtimeAudioConfigInputParam">>) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCM">>,
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCMU">>,
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCMA">>
            ]},
        <<"noise_reduction">> =>
            <<"openai.types.realtime.realtime_audio_config_input_param:NoiseReduction">>,
        <<"transcription">> =>
            <<"openai.types.realtime.audio_transcription_param:AudioTranscriptionParam">>,
        <<"turn_detection">> =>
            {union, [
                <<"openai.types.realtime.realtime_audio_input_turn_detection_param:ServerVad">>,
                <<"openai.types.realtime.realtime_audio_input_turn_detection_param:SemanticVad">>
            ]}
    };
fields(
    <<"openai.types.realtime.realtime_audio_config_output_param:RealtimeAudioConfigOutputParam">>
) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCM">>,
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCMU">>,
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCMA">>
            ]},
        <<"speed">> => raw,
        <<"voice">> =>
            {union, [raw, <<"openai.types.realtime.realtime_audio_config_output_param:VoiceID">>]}
    };
fields(<<"openai.types.realtime.realtime_audio_config_output_param:VoiceID">>) ->
    #{<<"id">> => raw};
fields(<<"openai.types.realtime.realtime_audio_config_param:RealtimeAudioConfigParam">>) ->
    #{
        <<"input">> =>
            <<"openai.types.realtime.realtime_audio_config_input_param:RealtimeAudioConfigInputParam">>,
        <<"output">> =>
            <<"openai.types.realtime.realtime_audio_config_output_param:RealtimeAudioConfigOutputParam">>
    };
fields(<<"openai.types.realtime.realtime_audio_formats_param:AudioPCM">>) ->
    #{
        <<"rate">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.realtime.realtime_audio_formats_param:AudioPCMA">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.realtime.realtime_audio_formats_param:AudioPCMU">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.realtime.realtime_audio_input_turn_detection_param:SemanticVad">>) ->
    #{
        <<"type">> => raw,
        <<"create_response">> => raw,
        <<"eagerness">> => raw,
        <<"interrupt_response">> => raw
    };
fields(<<"openai.types.realtime.realtime_audio_input_turn_detection_param:ServerVad">>) ->
    #{
        <<"type">> => raw,
        <<"create_response">> => raw,
        <<"idle_timeout_ms">> => raw,
        <<"interrupt_response">> => raw,
        <<"prefix_padding_ms">> => raw,
        <<"silence_duration_ms">> => raw,
        <<"threshold">> => raw
    };
fields(<<"openai.types.realtime.realtime_connect_params:RealtimeConnectParams">>) ->
    #{
        <<"call_id">> => raw,
        <<"model">> => raw
    };
fields(<<"openai.types.realtime.realtime_conversation_item_assistant_message_param:Content">>) ->
    #{
        <<"audio">> => raw,
        <<"text">> => raw,
        <<"transcript">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_conversation_item_assistant_message_param:RealtimeConversationItemAssistantMessageParam">>
) ->
    #{
        <<"content">> =>
            {list,
                <<"openai.types.realtime.realtime_conversation_item_assistant_message_param:Content">>},
        <<"role">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"object">> => raw,
        <<"status">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_conversation_item_function_call_output_param:RealtimeConversationItemFunctionCallOutputParam">>
) ->
    #{
        <<"call_id">> => raw,
        <<"output">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"object">> => raw,
        <<"status">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_conversation_item_function_call_param:RealtimeConversationItemFunctionCallParam">>
) ->
    #{
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"object">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.realtime.realtime_conversation_item_system_message_param:Content">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_conversation_item_system_message_param:RealtimeConversationItemSystemMessageParam">>
) ->
    #{
        <<"content">> =>
            {list,
                <<"openai.types.realtime.realtime_conversation_item_system_message_param:Content">>},
        <<"role">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"object">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.realtime.realtime_conversation_item_user_message_param:Content">>) ->
    #{
        <<"audio">> => raw,
        <<"detail">> => raw,
        <<"image_url">> => raw,
        <<"text">> => raw,
        <<"transcript">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_conversation_item_user_message_param:RealtimeConversationItemUserMessageParam">>
) ->
    #{
        <<"content">> =>
            {list,
                <<"openai.types.realtime.realtime_conversation_item_user_message_param:Content">>},
        <<"role">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"object">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.realtime.realtime_function_tool_param:RealtimeFunctionToolParam">>) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"parameters">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_mcp_approval_request_param:RealtimeMcpApprovalRequestParam">>
) ->
    #{
        <<"id">> => raw,
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_mcp_approval_response_param:RealtimeMcpApprovalResponseParam">>
) ->
    #{
        <<"id">> => raw,
        <<"approval_request_id">> => raw,
        <<"approve">> => raw,
        <<"type">> => raw,
        <<"reason">> => raw
    };
fields(<<"openai.types.realtime.realtime_mcp_list_tools_param:RealtimeMcpListToolsParam">>) ->
    #{
        <<"server_label">> => raw,
        <<"tools">> => {list, <<"openai.types.realtime.realtime_mcp_list_tools_param:Tool">>},
        <<"type">> => raw,
        <<"id">> => raw
    };
fields(<<"openai.types.realtime.realtime_mcp_list_tools_param:Tool">>) ->
    #{
        <<"input_schema">> => raw,
        <<"name">> => raw,
        <<"annotations">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.realtime.realtime_mcp_protocol_error_param:RealtimeMcpProtocolErrorParam">>) ->
    #{
        <<"code">> => raw,
        <<"message">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.realtime.realtime_mcp_tool_call_param:RealtimeMcpToolCallParam">>) ->
    #{
        <<"id">> => raw,
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"approval_request_id">> => raw,
        <<"error">> =>
            {union, [
                <<"openai.types.realtime.realtime_mcp_protocol_error_param:RealtimeMcpProtocolErrorParam">>,
                <<"openai.types.realtime.realtime_mcp_tool_execution_error_param:RealtimeMcpToolExecutionErrorParam">>,
                <<"openai.types.realtime.realtime_mcphttp_error_param:RealtimeMcphttpErrorParam">>
            ]},
        <<"output">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_mcp_tool_execution_error_param:RealtimeMcpToolExecutionErrorParam">>
) ->
    #{
        <<"message">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.realtime.realtime_mcphttp_error_param:RealtimeMcphttpErrorParam">>) ->
    #{
        <<"code">> => raw,
        <<"message">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.realtime.realtime_reasoning_param:RealtimeReasoningParam">>) ->
    #{<<"effort">> => raw};
fields(<<"openai.types.realtime.realtime_response_create_audio_output_param:Output">>) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCM">>,
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCMU">>,
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCMA">>
            ]},
        <<"voice">> =>
            {union, [
                raw,
                <<"openai.types.realtime.realtime_response_create_audio_output_param:OutputVoiceID">>
            ]}
    };
fields(<<"openai.types.realtime.realtime_response_create_audio_output_param:OutputVoiceID">>) ->
    #{<<"id">> => raw};
fields(
    <<"openai.types.realtime.realtime_response_create_audio_output_param:RealtimeResponseCreateAudioOutputParam">>
) ->
    #{
        <<"output">> =>
            <<"openai.types.realtime.realtime_response_create_audio_output_param:Output">>
    };
fields(
    <<"openai.types.realtime.realtime_response_create_mcp_tool_param:AllowedToolsMcpToolFilter">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.realtime.realtime_response_create_mcp_tool_param:RealtimeResponseCreateMcpToolParam">>
) ->
    #{
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"allowed_tools">> =>
            {union, [
                {list, raw},
                <<"openai.types.realtime.realtime_response_create_mcp_tool_param:AllowedToolsMcpToolFilter">>
            ]},
        <<"authorization">> => raw,
        <<"connector_id">> => raw,
        <<"defer_loading">> => raw,
        <<"headers">> => raw,
        <<"require_approval">> =>
            {union, [
                <<"openai.types.realtime.realtime_response_create_mcp_tool_param:RequireApprovalMcpToolApprovalFilter">>,
                raw
            ]},
        <<"server_description">> => raw,
        <<"server_url">> => raw,
        <<"tunnel_id">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_response_create_mcp_tool_param:RequireApprovalMcpToolApprovalFilter">>
) ->
    #{
        <<"always">> =>
            <<"openai.types.realtime.realtime_response_create_mcp_tool_param:RequireApprovalMcpToolApprovalFilterAlways">>,
        <<"never">> =>
            <<"openai.types.realtime.realtime_response_create_mcp_tool_param:RequireApprovalMcpToolApprovalFilterNever">>
    };
fields(
    <<"openai.types.realtime.realtime_response_create_mcp_tool_param:RequireApprovalMcpToolApprovalFilterAlways">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.realtime.realtime_response_create_mcp_tool_param:RequireApprovalMcpToolApprovalFilterNever">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.realtime.realtime_response_create_params_param:RealtimeResponseCreateParamsParam">>
) ->
    #{
        <<"audio">> =>
            <<"openai.types.realtime.realtime_response_create_audio_output_param:RealtimeResponseCreateAudioOutputParam">>,
        <<"conversation">> => raw,
        <<"input">> =>
            {list,
                {union, [
                    <<"openai.types.realtime.realtime_conversation_item_system_message_param:RealtimeConversationItemSystemMessageParam">>,
                    <<"openai.types.realtime.realtime_conversation_item_user_message_param:RealtimeConversationItemUserMessageParam">>,
                    <<"openai.types.realtime.realtime_conversation_item_assistant_message_param:RealtimeConversationItemAssistantMessageParam">>,
                    <<"openai.types.realtime.realtime_conversation_item_function_call_param:RealtimeConversationItemFunctionCallParam">>,
                    <<"openai.types.realtime.realtime_conversation_item_function_call_output_param:RealtimeConversationItemFunctionCallOutputParam">>,
                    <<"openai.types.realtime.realtime_mcp_approval_response_param:RealtimeMcpApprovalResponseParam">>,
                    <<"openai.types.realtime.realtime_mcp_list_tools_param:RealtimeMcpListToolsParam">>,
                    <<"openai.types.realtime.realtime_mcp_tool_call_param:RealtimeMcpToolCallParam">>,
                    <<"openai.types.realtime.realtime_mcp_approval_request_param:RealtimeMcpApprovalRequestParam">>
                ]}},
        <<"instructions">> => raw,
        <<"max_output_tokens">> => raw,
        <<"metadata">> => raw,
        <<"output_modalities">> => {list, raw},
        <<"parallel_tool_calls">> => raw,
        <<"prompt">> => <<"openai.types.responses.response_prompt_param:ResponsePromptParam">>,
        <<"reasoning">> =>
            <<"openai.types.realtime.realtime_reasoning_param:RealtimeReasoningParam">>,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.responses.tool_choice_function_param:ToolChoiceFunctionParam">>,
                <<"openai.types.responses.tool_choice_mcp_param:ToolChoiceMcpParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.realtime.realtime_function_tool_param:RealtimeFunctionToolParam">>,
                    <<"openai.types.realtime.realtime_response_create_mcp_tool_param:RealtimeResponseCreateMcpToolParam">>
                ]}}
    };
fields(
    <<"openai.types.realtime.realtime_response_create_params_with_references_param:RealtimeResponseCreateParamsWithReferencesParam">>
) ->
    #{
        <<"audio">> =>
            <<"openai.types.realtime.realtime_response_create_audio_output_param:RealtimeResponseCreateAudioOutputParam">>,
        <<"conversation">> => raw,
        <<"input">> =>
            {list,
                {union, [
                    <<"openai.types.realtime.realtime_conversation_item_system_message_param:RealtimeConversationItemSystemMessageParam">>,
                    <<"openai.types.realtime.realtime_conversation_item_user_message_param:RealtimeConversationItemUserMessageParam">>,
                    <<"openai.types.realtime.realtime_conversation_item_assistant_message_param:RealtimeConversationItemAssistantMessageParam">>,
                    <<"openai.types.realtime.realtime_conversation_item_function_call_param:RealtimeConversationItemFunctionCallParam">>,
                    <<"openai.types.realtime.realtime_conversation_item_function_call_output_param:RealtimeConversationItemFunctionCallOutputParam">>,
                    <<"openai.types.realtime.realtime_mcp_approval_response_param:RealtimeMcpApprovalResponseParam">>,
                    <<"openai.types.realtime.realtime_mcp_list_tools_param:RealtimeMcpListToolsParam">>,
                    <<"openai.types.realtime.realtime_mcp_tool_call_param:RealtimeMcpToolCallParam">>,
                    <<"openai.types.realtime.realtime_mcp_approval_request_param:RealtimeMcpApprovalRequestParam">>,
                    <<"openai.types.realtime.response_item_reference_param:ResponseItemReferenceParam">>
                ]}},
        <<"instructions">> => raw,
        <<"max_output_tokens">> => raw,
        <<"metadata">> => raw,
        <<"output_modalities">> => {list, raw},
        <<"parallel_tool_calls">> => raw,
        <<"prompt">> => <<"openai.types.responses.response_prompt_param:ResponsePromptParam">>,
        <<"reasoning">> =>
            <<"openai.types.realtime.realtime_reasoning_param:RealtimeReasoningParam">>,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.responses.tool_choice_function_param:ToolChoiceFunctionParam">>,
                <<"openai.types.responses.tool_choice_mcp_param:ToolChoiceMcpParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.realtime.realtime_function_tool_param:RealtimeFunctionToolParam">>,
                    <<"openai.types.realtime.realtime_response_create_mcp_tool_param:RealtimeResponseCreateMcpToolParam">>
                ]}}
    };
fields(
    <<"openai.types.realtime.realtime_session_create_request_param:RealtimeSessionCreateRequestParam">>
) ->
    #{
        <<"type">> => raw,
        <<"audio">> =>
            <<"openai.types.realtime.realtime_audio_config_param:RealtimeAudioConfigParam">>,
        <<"include">> => {list, raw},
        <<"instructions">> => raw,
        <<"max_output_tokens">> => raw,
        <<"model">> => raw,
        <<"output_modalities">> => {list, raw},
        <<"parallel_tool_calls">> => raw,
        <<"prompt">> => <<"openai.types.responses.response_prompt_param:ResponsePromptParam">>,
        <<"reasoning">> =>
            <<"openai.types.realtime.realtime_reasoning_param:RealtimeReasoningParam">>,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.responses.tool_choice_function_param:ToolChoiceFunctionParam">>,
                <<"openai.types.responses.tool_choice_mcp_param:ToolChoiceMcpParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.realtime.realtime_function_tool_param:RealtimeFunctionToolParam">>,
                    <<"openai.types.realtime.realtime_tools_config_param:Mcp">>
                ]}},
        <<"tracing">> =>
            {union, [
                raw, <<"openai.types.realtime.realtime_tracing_config_param:TracingConfiguration">>
            ]},
        <<"truncation">> =>
            {union, [
                raw,
                <<"openai.types.realtime.realtime_truncation_retention_ratio_param:RealtimeTruncationRetentionRatioParam">>
            ]}
    };
fields(<<"openai.types.realtime.realtime_tools_config_param:Mcp">>) ->
    #{
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"allowed_tools">> =>
            {union, [
                {list, raw},
                <<"openai.types.realtime.realtime_tools_config_param:McpAllowedToolsMcpToolFilter">>
            ]},
        <<"authorization">> => raw,
        <<"connector_id">> => raw,
        <<"defer_loading">> => raw,
        <<"headers">> => raw,
        <<"require_approval">> =>
            {union, [
                <<"openai.types.realtime.realtime_tools_config_param:McpRequireApprovalMcpToolApprovalFilter">>,
                raw
            ]},
        <<"server_description">> => raw,
        <<"server_url">> => raw,
        <<"tunnel_id">> => raw
    };
fields(<<"openai.types.realtime.realtime_tools_config_param:McpAllowedToolsMcpToolFilter">>) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.realtime.realtime_tools_config_param:McpRequireApprovalMcpToolApprovalFilter">>
) ->
    #{
        <<"always">> =>
            <<"openai.types.realtime.realtime_tools_config_param:McpRequireApprovalMcpToolApprovalFilterAlways">>,
        <<"never">> =>
            <<"openai.types.realtime.realtime_tools_config_param:McpRequireApprovalMcpToolApprovalFilterNever">>
    };
fields(
    <<"openai.types.realtime.realtime_tools_config_param:McpRequireApprovalMcpToolApprovalFilterAlways">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.realtime.realtime_tools_config_param:McpRequireApprovalMcpToolApprovalFilterNever">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(<<"openai.types.realtime.realtime_tools_config_union_param:Mcp">>) ->
    #{
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"allowed_tools">> =>
            {union, [
                {list, raw},
                <<"openai.types.realtime.realtime_tools_config_union_param:McpAllowedToolsMcpToolFilter">>
            ]},
        <<"authorization">> => raw,
        <<"connector_id">> => raw,
        <<"defer_loading">> => raw,
        <<"headers">> => raw,
        <<"require_approval">> =>
            {union, [
                <<"openai.types.realtime.realtime_tools_config_union_param:McpRequireApprovalMcpToolApprovalFilter">>,
                raw
            ]},
        <<"server_description">> => raw,
        <<"server_url">> => raw,
        <<"tunnel_id">> => raw
    };
fields(<<"openai.types.realtime.realtime_tools_config_union_param:McpAllowedToolsMcpToolFilter">>) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.realtime.realtime_tools_config_union_param:McpRequireApprovalMcpToolApprovalFilter">>
) ->
    #{
        <<"always">> =>
            <<"openai.types.realtime.realtime_tools_config_union_param:McpRequireApprovalMcpToolApprovalFilterAlways">>,
        <<"never">> =>
            <<"openai.types.realtime.realtime_tools_config_union_param:McpRequireApprovalMcpToolApprovalFilterNever">>
    };
fields(
    <<"openai.types.realtime.realtime_tools_config_union_param:McpRequireApprovalMcpToolApprovalFilterAlways">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.realtime.realtime_tools_config_union_param:McpRequireApprovalMcpToolApprovalFilterNever">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(<<"openai.types.realtime.realtime_tracing_config_param:TracingConfiguration">>) ->
    #{
        <<"group_id">> => raw,
        <<"metadata">> => raw,
        <<"workflow_name">> => raw
    };
fields(<<"openai.types.realtime.realtime_transcription_session_audio_input_param:NoiseReduction">>) ->
    #{
        <<"strength">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_transcription_session_audio_input_param:RealtimeTranscriptionSessionAudioInputParam">>
) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCM">>,
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCMU">>,
                <<"openai.types.realtime.realtime_audio_formats_param:AudioPCMA">>
            ]},
        <<"noise_reduction">> =>
            <<"openai.types.realtime.realtime_transcription_session_audio_input_param:NoiseReduction">>,
        <<"transcription">> =>
            <<"openai.types.realtime.audio_transcription_param:AudioTranscriptionParam">>,
        <<"turn_detection">> =>
            {union, [
                <<"openai.types.realtime.realtime_transcription_session_audio_input_turn_detection_param:ServerVad">>,
                <<"openai.types.realtime.realtime_transcription_session_audio_input_turn_detection_param:SemanticVad">>
            ]}
    };
fields(
    <<"openai.types.realtime.realtime_transcription_session_audio_input_turn_detection_param:SemanticVad">>
) ->
    #{
        <<"type">> => raw,
        <<"create_response">> => raw,
        <<"eagerness">> => raw,
        <<"interrupt_response">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_transcription_session_audio_input_turn_detection_param:ServerVad">>
) ->
    #{
        <<"type">> => raw,
        <<"create_response">> => raw,
        <<"idle_timeout_ms">> => raw,
        <<"interrupt_response">> => raw,
        <<"prefix_padding_ms">> => raw,
        <<"silence_duration_ms">> => raw,
        <<"threshold">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_transcription_session_audio_param:RealtimeTranscriptionSessionAudioParam">>
) ->
    #{
        <<"input">> =>
            <<"openai.types.realtime.realtime_transcription_session_audio_input_param:RealtimeTranscriptionSessionAudioInputParam">>
    };
fields(
    <<"openai.types.realtime.realtime_transcription_session_create_request_param:RealtimeTranscriptionSessionCreateRequestParam">>
) ->
    #{
        <<"type">> => raw,
        <<"audio">> =>
            <<"openai.types.realtime.realtime_transcription_session_audio_param:RealtimeTranscriptionSessionAudioParam">>,
        <<"include">> => {list, raw}
    };
fields(
    <<"openai.types.realtime.realtime_translation_input_audio_buffer_append_event_param:RealtimeTranslationInputAudioBufferAppendEventParam">>
) ->
    #{
        <<"audio">> => raw,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_translation_session_close_event_param:RealtimeTranslationSessionCloseEventParam">>
) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.realtime.realtime_translation_session_create_request_param:Audio">>) ->
    #{
        <<"input">> =>
            <<"openai.types.realtime.realtime_translation_session_create_request_param:AudioInput">>,
        <<"output">> =>
            <<"openai.types.realtime.realtime_translation_session_create_request_param:AudioOutput">>
    };
fields(<<"openai.types.realtime.realtime_translation_session_create_request_param:AudioInput">>) ->
    #{
        <<"noise_reduction">> =>
            <<"openai.types.realtime.realtime_translation_session_create_request_param:AudioInputNoiseReduction">>,
        <<"transcription">> =>
            <<"openai.types.realtime.realtime_translation_session_create_request_param:AudioInputTranscription">>
    };
fields(
    <<"openai.types.realtime.realtime_translation_session_create_request_param:AudioInputNoiseReduction">>
) ->
    #{
        <<"type">> => raw,
        <<"strength">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_translation_session_create_request_param:AudioInputTranscription">>
) ->
    #{<<"model">> => raw};
fields(<<"openai.types.realtime.realtime_translation_session_create_request_param:AudioOutput">>) ->
    #{<<"language">> => raw};
fields(
    <<"openai.types.realtime.realtime_translation_session_create_request_param:RealtimeTranslationSessionCreateRequestParam">>
) ->
    #{
        <<"model">> => raw,
        <<"audio">> =>
            <<"openai.types.realtime.realtime_translation_session_create_request_param:Audio">>
    };
fields(
    <<"openai.types.realtime.realtime_translation_session_update_event_param:RealtimeTranslationSessionUpdateEventParam">>
) ->
    #{
        <<"session">> =>
            <<"openai.types.realtime.realtime_translation_session_update_request_param:RealtimeTranslationSessionUpdateRequestParam">>,
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(<<"openai.types.realtime.realtime_translation_session_update_request_param:Audio">>) ->
    #{
        <<"input">> =>
            <<"openai.types.realtime.realtime_translation_session_update_request_param:AudioInput">>,
        <<"output">> =>
            <<"openai.types.realtime.realtime_translation_session_update_request_param:AudioOutput">>
    };
fields(<<"openai.types.realtime.realtime_translation_session_update_request_param:AudioInput">>) ->
    #{
        <<"noise_reduction">> =>
            <<"openai.types.realtime.realtime_translation_session_update_request_param:AudioInputNoiseReduction">>,
        <<"transcription">> =>
            <<"openai.types.realtime.realtime_translation_session_update_request_param:AudioInputTranscription">>
    };
fields(
    <<"openai.types.realtime.realtime_translation_session_update_request_param:AudioInputNoiseReduction">>
) ->
    #{
        <<"type">> => raw,
        <<"strength">> => raw
    };
fields(
    <<"openai.types.realtime.realtime_translation_session_update_request_param:AudioInputTranscription">>
) ->
    #{<<"model">> => raw};
fields(<<"openai.types.realtime.realtime_translation_session_update_request_param:AudioOutput">>) ->
    #{<<"language">> => raw};
fields(
    <<"openai.types.realtime.realtime_translation_session_update_request_param:RealtimeTranslationSessionUpdateRequestParam">>
) ->
    #{
        <<"audio">> =>
            <<"openai.types.realtime.realtime_translation_session_update_request_param:Audio">>
    };
fields(
    <<"openai.types.realtime.realtime_truncation_retention_ratio_param:RealtimeTruncationRetentionRatioParam">>
) ->
    #{
        <<"retention_ratio">> => raw,
        <<"type">> => raw,
        <<"token_limits">> =>
            <<"openai.types.realtime.realtime_truncation_retention_ratio_param:TokenLimits">>
    };
fields(<<"openai.types.realtime.realtime_truncation_retention_ratio_param:TokenLimits">>) ->
    #{<<"post_instructions">> => raw};
fields(<<"openai.types.realtime.response_cancel_event_param:ResponseCancelEventParam">>) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw,
        <<"response_id">> => raw
    };
fields(<<"openai.types.realtime.response_create_event_param:ResponseCreateEventParam">>) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw,
        <<"response">> =>
            <<"openai.types.realtime.realtime_response_create_params_param:RealtimeResponseCreateParamsParam">>
    };
fields(
    <<"openai.types.realtime.response_create_event_with_references_param:ResponseCreateEventWithReferencesParam">>
) ->
    #{
        <<"type">> => raw,
        <<"event_id">> => raw,
        <<"response">> =>
            <<"openai.types.realtime.realtime_response_create_params_with_references_param:RealtimeResponseCreateParamsWithReferencesParam">>
    };
fields(<<"openai.types.realtime.response_item_reference_param:ResponseItemReferenceParam">>) ->
    #{
        <<"id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.realtime.session_update_event_param:SessionUpdateEventParam">>) ->
    #{
        <<"session">> =>
            {union, [
                <<"openai.types.realtime.realtime_session_create_request_param:RealtimeSessionCreateRequestParam">>,
                <<"openai.types.realtime.realtime_transcription_session_create_request_param:RealtimeTranscriptionSessionCreateRequestParam">>
            ]},
        <<"type">> => raw,
        <<"event_id">> => raw
    };
fields(
    <<"openai.types.realtime.translations.client_secret_create_params:ClientSecretCreateParams">>
) ->
    #{
        <<"session">> =>
            <<"openai.types.realtime.realtime_translation_session_create_request_param:RealtimeTranslationSessionCreateRequestParam">>,
        <<"expires_after">> =>
            <<"openai.types.realtime.translations.client_secret_create_params:ExpiresAfter">>
    };
fields(<<"openai.types.realtime.translations.client_secret_create_params:ExpiresAfter">>) ->
    #{
        <<"anchor">> => raw,
        <<"seconds">> => raw
    };
fields(<<"openai.types.responses.apply_patch_tool_param:ApplyPatchToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw}
    };
fields(<<"openai.types.responses.computer_action_list_param:Click">>) ->
    #{
        <<"button">> => raw,
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.responses.computer_action_list_param:DoubleClick">>) ->
    #{
        <<"keys">> => {list, raw},
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw
    };
fields(<<"openai.types.responses.computer_action_list_param:Drag">>) ->
    #{
        <<"path">> => {list, <<"openai.types.responses.computer_action_list_param:DragPath">>},
        <<"type">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.responses.computer_action_list_param:DragPath">>) ->
    #{
        <<"x">> => raw,
        <<"y">> => raw
    };
fields(<<"openai.types.responses.computer_action_list_param:Keypress">>) ->
    #{
        <<"keys">> => {list, raw},
        <<"type">> => raw
    };
fields(<<"openai.types.responses.computer_action_list_param:Move">>) ->
    #{
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.responses.computer_action_list_param:Screenshot">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.computer_action_list_param:Scroll">>) ->
    #{
        <<"scroll_x">> => raw,
        <<"scroll_y">> => raw,
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.responses.computer_action_list_param:Type">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.computer_action_list_param:Wait">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.computer_tool_param:ComputerToolParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.computer_use_preview_tool_param:ComputerUsePreviewToolParam">>) ->
    #{
        <<"display_height">> => raw,
        <<"display_width">> => raw,
        <<"environment">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.container_auto_param:ContainerAutoParam">>) ->
    #{
        <<"type">> => raw,
        <<"file_ids">> => {list, raw},
        <<"memory_limit">> => raw,
        <<"network_policy">> =>
            {union, [
                <<"openai.types.responses.container_network_policy_disabled_param:ContainerNetworkPolicyDisabledParam">>,
                <<"openai.types.responses.container_network_policy_allowlist_param:ContainerNetworkPolicyAllowlistParam">>
            ]},
        <<"skills">> =>
            {list,
                {union, [
                    <<"openai.types.responses.skill_reference_param:SkillReferenceParam">>,
                    <<"openai.types.responses.inline_skill_param:InlineSkillParam">>
                ]}}
    };
fields(
    <<"openai.types.responses.container_network_policy_allowlist_param:ContainerNetworkPolicyAllowlistParam">>
) ->
    #{
        <<"allowed_domains">> => {list, raw},
        <<"type">> => raw,
        <<"domain_secrets">> =>
            {list,
                <<"openai.types.responses.container_network_policy_domain_secret_param:ContainerNetworkPolicyDomainSecretParam">>}
    };
fields(
    <<"openai.types.responses.container_network_policy_disabled_param:ContainerNetworkPolicyDisabledParam">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.responses.container_network_policy_domain_secret_param:ContainerNetworkPolicyDomainSecretParam">>
) ->
    #{
        <<"domain">> => raw,
        <<"name">> => raw,
        <<"value">> => raw
    };
fields(<<"openai.types.responses.container_reference_param:ContainerReferenceParam">>) ->
    #{
        <<"container_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.custom_tool_param:CustomToolParam">>) ->
    #{
        <<"async">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"defer_loading">> => raw,
        <<"description">> => raw,
        <<"format">> =>
            {union, [
                <<"openai.types.shared_params.custom_tool_input_format:Text">>,
                <<"openai.types.shared_params.custom_tool_input_format:Grammar">>
            ]}
    };
fields(<<"openai.types.responses.easy_input_message_param:EasyInputMessageParam">>) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.responses.response_input_text_param:ResponseInputTextParam">>,
                        <<"openai.types.responses.response_input_image_param:ResponseInputImageParam">>,
                        <<"openai.types.responses.response_input_file_param:ResponseInputFileParam">>
                    ]}}
            ]},
        <<"role">> => raw,
        <<"phase">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.file_search_tool_param:FileSearchToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"vector_store_ids">> => {list, raw},
        <<"filters">> =>
            {union, [
                <<"openai.types.shared_params.comparison_filter:ComparisonFilter">>,
                <<"openai.types.shared_params.compound_filter:CompoundFilter">>
            ]},
        <<"max_num_results">> => raw,
        <<"ranking_options">> => <<"openai.types.responses.file_search_tool_param:RankingOptions">>
    };
fields(<<"openai.types.responses.file_search_tool_param:RankingOptions">>) ->
    #{
        <<"hybrid_search">> =>
            <<"openai.types.responses.file_search_tool_param:RankingOptionsHybridSearch">>,
        <<"ranker">> => raw,
        <<"score_threshold">> => raw
    };
fields(<<"openai.types.responses.file_search_tool_param:RankingOptionsHybridSearch">>) ->
    #{
        <<"embedding_weight">> => raw,
        <<"text_weight">> => raw
    };
fields(<<"openai.types.responses.function_shell_tool_param:FunctionShellToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"environment">> =>
            {union, [
                <<"openai.types.responses.container_auto_param:ContainerAutoParam">>,
                <<"openai.types.responses.local_environment_param:LocalEnvironmentParam">>,
                <<"openai.types.responses.container_reference_param:ContainerReferenceParam">>
            ]}
    };
fields(<<"openai.types.responses.function_tool_param:FunctionToolParam">>) ->
    #{
        <<"async">> => raw,
        <<"name">> => raw,
        <<"parameters">> => raw,
        <<"strict">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"defer_loading">> => raw,
        <<"description">> => raw,
        <<"output_schema">> => raw
    };
fields(<<"openai.types.responses.inline_skill_param:InlineSkillParam">>) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"source">> =>
            <<"openai.types.responses.inline_skill_source_param:InlineSkillSourceParam">>,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.inline_skill_source_param:InlineSkillSourceParam">>) ->
    #{
        <<"data">> => raw,
        <<"media_type">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.local_environment_param:LocalEnvironmentParam">>) ->
    #{
        <<"type">> => raw,
        <<"skills">> => {list, <<"openai.types.responses.local_skill_param:LocalSkillParam">>}
    };
fields(<<"openai.types.responses.local_skill_param:LocalSkillParam">>) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"path">> => raw
    };
fields(<<"openai.types.responses.mcp_tool_call_error_param:HTTPError">>) ->
    #{
        <<"code">> => raw,
        <<"message">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.mcp_tool_call_error_param:McpProtocolError">>) ->
    #{
        <<"code">> => raw,
        <<"message">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.mcp_tool_call_error_param:McpToolExecutionError">>) ->
    #{
        <<"content">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.namespace_tool_param:NamespaceToolParam">>) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.responses.namespace_tool_param:ToolFunction">>,
                    <<"openai.types.responses.custom_tool_param:CustomToolParam">>
                ]}},
        <<"type">> => raw
    };
fields(<<"openai.types.responses.namespace_tool_param:ToolFunction">>) ->
    #{
        <<"async">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"defer_loading">> => raw,
        <<"description">> => raw,
        <<"output_schema">> => raw,
        <<"parameters">> => raw,
        <<"strict">> => raw
    };
fields(<<"openai.types.responses.response_code_interpreter_tool_call_param:OutputImage">>) ->
    #{
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.responses.response_code_interpreter_tool_call_param:OutputLogs">>) ->
    #{
        <<"logs">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.responses.response_code_interpreter_tool_call_param:ResponseCodeInterpreterToolCallParam">>
) ->
    #{
        <<"id">> => raw,
        <<"code">> => raw,
        <<"container_id">> => raw,
        <<"outputs">> =>
            {list,
                {union, [
                    <<"openai.types.responses.response_code_interpreter_tool_call_param:OutputLogs">>,
                    <<"openai.types.responses.response_code_interpreter_tool_call_param:OutputImage">>
                ]}},
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.responses.response_compaction_item_param_param:ResponseCompactionItemParamParam">>
) ->
    #{
        <<"encrypted_content">> => raw,
        <<"type">> => raw,
        <<"id">> => raw
    };
fields(
    <<"openai.types.responses.response_computer_tool_call_output_screenshot_param:ResponseComputerToolCallOutputScreenshotParam">>
) ->
    #{
        <<"type">> => raw,
        <<"file_id">> => raw,
        <<"image_url">> => raw
    };
fields(<<"openai.types.responses.response_computer_tool_call_param:ActionClick">>) ->
    #{
        <<"button">> => raw,
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.responses.response_computer_tool_call_param:ActionDoubleClick">>) ->
    #{
        <<"keys">> => {list, raw},
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw
    };
fields(<<"openai.types.responses.response_computer_tool_call_param:ActionDrag">>) ->
    #{
        <<"path">> =>
            {list, <<"openai.types.responses.response_computer_tool_call_param:ActionDragPath">>},
        <<"type">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.responses.response_computer_tool_call_param:ActionDragPath">>) ->
    #{
        <<"x">> => raw,
        <<"y">> => raw
    };
fields(<<"openai.types.responses.response_computer_tool_call_param:ActionKeypress">>) ->
    #{
        <<"keys">> => {list, raw},
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_computer_tool_call_param:ActionMove">>) ->
    #{
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.responses.response_computer_tool_call_param:ActionScreenshot">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_computer_tool_call_param:ActionScroll">>) ->
    #{
        <<"scroll_x">> => raw,
        <<"scroll_y">> => raw,
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.responses.response_computer_tool_call_param:ActionType">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_computer_tool_call_param:ActionWait">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_computer_tool_call_param:PendingSafetyCheck">>) ->
    #{
        <<"id">> => raw,
        <<"code">> => raw,
        <<"message">> => raw
    };
fields(
    <<"openai.types.responses.response_computer_tool_call_param:ResponseComputerToolCallParam">>
) ->
    #{
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"pending_safety_checks">> =>
            {list,
                <<"openai.types.responses.response_computer_tool_call_param:PendingSafetyCheck">>},
        <<"status">> => raw,
        <<"type">> => raw,
        <<"action">> =>
            {union, [
                <<"openai.types.responses.response_computer_tool_call_param:ActionClick">>,
                <<"openai.types.responses.response_computer_tool_call_param:ActionDoubleClick">>,
                <<"openai.types.responses.response_computer_tool_call_param:ActionDrag">>,
                <<"openai.types.responses.response_computer_tool_call_param:ActionKeypress">>,
                <<"openai.types.responses.response_computer_tool_call_param:ActionMove">>,
                <<"openai.types.responses.response_computer_tool_call_param:ActionScreenshot">>,
                <<"openai.types.responses.response_computer_tool_call_param:ActionScroll">>,
                <<"openai.types.responses.response_computer_tool_call_param:ActionType">>,
                <<"openai.types.responses.response_computer_tool_call_param:ActionWait">>
            ]},
        <<"actions">> =>
            {list,
                {union, [
                    <<"openai.types.responses.computer_action_list_param:Click">>,
                    <<"openai.types.responses.computer_action_list_param:DoubleClick">>,
                    <<"openai.types.responses.computer_action_list_param:Drag">>,
                    <<"openai.types.responses.computer_action_list_param:Keypress">>,
                    <<"openai.types.responses.computer_action_list_param:Move">>,
                    <<"openai.types.responses.computer_action_list_param:Screenshot">>,
                    <<"openai.types.responses.computer_action_list_param:Scroll">>,
                    <<"openai.types.responses.computer_action_list_param:Type">>,
                    <<"openai.types.responses.computer_action_list_param:Wait">>
                ]}}
    };
fields(<<"openai.types.responses.response_configuration_update_item_param_param:Reasoning">>) ->
    #{
        <<"effort">> => raw,
        <<"experimental">> => <<"openai.types.shared_params.reasoning:Experimental">>
    };
fields(
    <<"openai.types.responses.response_configuration_update_item_param_param:ResponseConfigurationUpdateItemParamParam">>
) ->
    #{
        <<"type">> => raw,
        <<"tools">> =>
            {union, [
                <<"openai.types.responses.replace_tool_update_param:ReplaceToolUpdateParam">>,
                <<"openai.types.responses.incremental_tool_update_param:IncrementalToolUpdateParam">>
            ]},
        <<"id">> => raw,
        <<"reasoning">> =>
            <<"openai.types.responses.response_configuration_update_item_param_param:Reasoning">>,
        <<"text">> =>
            <<"openai.types.responses.response_configuration_update_item_param_param:Text">>
    };
fields(<<"openai.types.responses.response_configuration_update_item_param_param:Text">>) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.shared_params.response_format_text:ResponseFormatText">>,
                <<"openai.types.responses.response_format_text_json_schema_config_param:ResponseFormatTextJSONSchemaConfigParam">>
            ]}
    };
fields(<<"openai.types.responses.response_custom_tool_call_output_param:CallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_custom_tool_call_output_param:CallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.responses.response_custom_tool_call_output_param:ResponseCustomToolCallOutputParam">>
) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.responses.response_input_text_param:ResponseInputTextParam">>,
                        <<"openai.types.responses.response_input_image_param:ResponseInputImageParam">>,
                        <<"openai.types.responses.response_input_file_param:ResponseInputFileParam">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_custom_tool_call_output_param:CallerDirect">>,
                <<"openai.types.responses.response_custom_tool_call_output_param:CallerProgram">>
            ]}
    };
fields(<<"openai.types.responses.response_custom_tool_call_param:CallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_custom_tool_call_param:CallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_custom_tool_call_param:ResponseCustomToolCallParam">>) ->
    #{
        <<"async">> => raw,
        <<"call_id">> => raw,
        <<"input">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_custom_tool_call_param:CallerDirect">>,
                <<"openai.types.responses.response_custom_tool_call_param:CallerProgram">>
            ]},
        <<"namespace">> => raw
    };
fields(
    <<"openai.types.responses.response_file_search_tool_call_param:ResponseFileSearchToolCallParam">>
) ->
    #{
        <<"id">> => raw,
        <<"queries">> => {list, raw},
        <<"status">> => raw,
        <<"type">> => raw,
        <<"results">> =>
            {list, <<"openai.types.responses.response_file_search_tool_call_param:Result">>}
    };
fields(<<"openai.types.responses.response_file_search_tool_call_param:Result">>) ->
    #{
        <<"attributes">> => raw,
        <<"file_id">> => raw,
        <<"filename">> => raw,
        <<"score">> => raw,
        <<"text">> => raw
    };
fields(
    <<"openai.types.responses.response_format_text_json_schema_config_param:ResponseFormatTextJSONSchemaConfigParam">>
) ->
    #{
        <<"name">> => raw,
        <<"schema">> => raw,
        <<"type">> => raw,
        <<"description">> => raw,
        <<"strict">> => raw
    };
fields(<<"openai.types.responses.response_function_shell_call_output_content_param:OutcomeExit">>) ->
    #{
        <<"exit_code">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.responses.response_function_shell_call_output_content_param:OutcomeTimeout">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.responses.response_function_shell_call_output_content_param:ResponseFunctionShellCallOutputContentParam">>
) ->
    #{
        <<"outcome">> =>
            {union, [
                <<"openai.types.responses.response_function_shell_call_output_content_param:OutcomeTimeout">>,
                <<"openai.types.responses.response_function_shell_call_output_content_param:OutcomeExit">>
            ]},
        <<"stderr">> => raw,
        <<"stdout">> => raw
    };
fields(<<"openai.types.responses.response_function_tool_call_param:CallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_function_tool_call_param:CallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.responses.response_function_tool_call_param:ResponseFunctionToolCallParam">>
) ->
    #{
        <<"async">> => raw,
        <<"arguments">> => raw,
        <<"call_id">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_function_tool_call_param:CallerDirect">>,
                <<"openai.types.responses.response_function_tool_call_param:CallerProgram">>
            ]},
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_function_web_search_param:ActionFind">>) ->
    #{
        <<"pattern">> => raw,
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.responses.response_function_web_search_param:ActionOpenPage">>) ->
    #{
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.responses.response_function_web_search_param:ActionSearch">>) ->
    #{
        <<"type">> => raw,
        <<"queries">> => {list, raw},
        <<"query">> => raw,
        <<"sources">> =>
            {list,
                <<"openai.types.responses.response_function_web_search_param:ActionSearchSource">>}
    };
fields(<<"openai.types.responses.response_function_web_search_param:ActionSearchSource">>) ->
    #{
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(
    <<"openai.types.responses.response_function_web_search_param:ResponseFunctionWebSearchParam">>
) ->
    #{
        <<"id">> => raw,
        <<"results">> =>
            {list,
                {union, [
                    <<"openai.types.responses.response_function_web_search_param:ResultText">>,
                    <<"openai.types.responses.response_function_web_search_param:ResultImage">>
                ]}},
        <<"action">> =>
            {union, [
                <<"openai.types.responses.response_function_web_search_param:ActionSearch">>,
                <<"openai.types.responses.response_function_web_search_param:ActionOpenPage">>,
                <<"openai.types.responses.response_function_web_search_param:ActionFind">>
            ]},
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_file_content_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(
    <<"openai.types.responses.response_input_file_content_param:ResponseInputFileContentParam">>
) ->
    #{
        <<"type">> => raw,
        <<"detail">> => raw,
        <<"file_data">> => raw,
        <<"file_id">> => raw,
        <<"file_url">> => raw,
        <<"filename">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.responses.response_input_file_content_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.responses.response_input_file_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.responses.response_input_file_param:ResponseInputFileParam">>) ->
    #{
        <<"type">> => raw,
        <<"detail">> => raw,
        <<"file_data">> => raw,
        <<"file_id">> => raw,
        <<"file_url">> => raw,
        <<"filename">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.responses.response_input_file_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.responses.response_input_image_content_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(
    <<"openai.types.responses.response_input_image_content_param:ResponseInputImageContentParam">>
) ->
    #{
        <<"type">> => raw,
        <<"detail">> => raw,
        <<"file_id">> => raw,
        <<"image_url">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.responses.response_input_image_content_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.responses.response_input_image_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.responses.response_input_image_param:ResponseInputImageParam">>) ->
    #{
        <<"detail">> => raw,
        <<"type">> => raw,
        <<"file_id">> => raw,
        <<"image_url">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.responses.response_input_image_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.responses.response_input_item_param:AdditionalTools">>) ->
    #{
        <<"role">> => raw,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.responses.function_tool_param:FunctionToolParam">>,
                    <<"openai.types.responses.file_search_tool_param:FileSearchToolParam">>,
                    <<"openai.types.responses.computer_tool_param:ComputerToolParam">>,
                    <<"openai.types.responses.computer_use_preview_tool_param:ComputerUsePreviewToolParam">>,
                    <<"openai.types.responses.web_search_tool_param:WebSearchToolParam">>,
                    <<"openai.types.responses.tool_param:Mcp">>,
                    <<"openai.types.responses.tool_param:CodeInterpreter">>,
                    <<"openai.types.responses.tool_param:ProgrammaticToolCalling">>,
                    <<"openai.types.responses.tool_param:ImageGeneration">>,
                    <<"openai.types.responses.tool_param:LocalShell">>,
                    <<"openai.types.responses.function_shell_tool_param:FunctionShellToolParam">>,
                    <<"openai.types.responses.custom_tool_param:CustomToolParam">>,
                    <<"openai.types.responses.namespace_tool_param:NamespaceToolParam">>,
                    <<"openai.types.responses.tool_search_tool_param:ToolSearchToolParam">>,
                    <<"openai.types.responses.web_search_preview_tool_param:WebSearchPreviewToolParam">>,
                    <<"openai.types.responses.apply_patch_tool_param:ApplyPatchToolParam">>
                ]}},
        <<"type">> => raw,
        <<"id">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ApplyPatchCall">>) ->
    #{
        <<"call_id">> => raw,
        <<"operation">> =>
            {union, [
                <<"openai.types.responses.response_input_item_param:ApplyPatchCallOperationCreateFile">>,
                <<"openai.types.responses.response_input_item_param:ApplyPatchCallOperationDeleteFile">>,
                <<"openai.types.responses.response_input_item_param:ApplyPatchCallOperationUpdateFile">>
            ]},
        <<"status">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_input_item_param:ApplyPatchCallCallerDirect">>,
                <<"openai.types.responses.response_input_item_param:ApplyPatchCallCallerProgram">>
            ]}
    };
fields(<<"openai.types.responses.response_input_item_param:ApplyPatchCallCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_item_param:ApplyPatchCallCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ApplyPatchCallOperationCreateFile">>) ->
    #{
        <<"diff">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ApplyPatchCallOperationDeleteFile">>) ->
    #{
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ApplyPatchCallOperationUpdateFile">>) ->
    #{
        <<"diff">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ApplyPatchCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_input_item_param:ApplyPatchCallOutputCallerDirect">>,
                <<"openai.types.responses.response_input_item_param:ApplyPatchCallOutputCallerProgram">>
            ]},
        <<"output">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ApplyPatchCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_item_param:ApplyPatchCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:CompactionTrigger">>) ->
    #{
        <<"type">> => raw,
        <<"id">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ComputerCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            <<"openai.types.responses.response_computer_tool_call_output_screenshot_param:ResponseComputerToolCallOutputScreenshotParam">>,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"acknowledged_safety_checks">> =>
            {list,
                <<"openai.types.responses.response_input_item_param:ComputerCallOutputAcknowledgedSafetyCheck">>},
        <<"status">> => raw
    };
fields(
    <<"openai.types.responses.response_input_item_param:ComputerCallOutputAcknowledgedSafetyCheck">>
) ->
    #{
        <<"id">> => raw,
        <<"code">> => raw,
        <<"message">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:FunctionCallOutput">>) ->
    #{
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.responses.response_input_text_content_param:ResponseInputTextContentParam">>,
                        <<"openai.types.responses.response_input_image_content_param:ResponseInputImageContentParam">>,
                        <<"openai.types.responses.response_input_file_content_param:ResponseInputFileContentParam">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_input_item_param:FunctionCallOutputCallerDirect">>,
                <<"openai.types.responses.response_input_item_param:FunctionCallOutputCallerProgram">>
            ]},
        <<"name">> => raw,
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:FunctionCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_item_param:FunctionCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ImageGenerationCall">>) ->
    #{
        <<"id">> => raw,
        <<"result">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"action">> => raw,
        <<"background">> => raw,
        <<"error">> =>
            <<"openai.types.responses.response_input_item_param:ImageGenerationCallError">>,
        <<"output_format">> => raw,
        <<"quality">> => raw,
        <<"revised_prompt">> => raw,
        <<"size">> => raw,
        <<"svg_usage">> =>
            <<"openai.types.responses.response_input_item_param:ImageGenerationCallSvgUsage">>
    };
fields(<<"openai.types.responses.response_input_item_param:ImageGenerationCallError">>) ->
    #{
        <<"code">> => raw,
        <<"message">> => raw,
        <<"param">> => raw,
        <<"type">> => raw,
        <<"moderation_details">> =>
            <<"openai.types.responses.response_input_item_param:ImageGenerationCallErrorModerationDetails">>
    };
fields(
    <<"openai.types.responses.response_input_item_param:ImageGenerationCallErrorModerationDetails">>
) ->
    #{
        <<"categories">> => {list, raw},
        <<"moderation_stage">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ImageGenerationCallSvgUsage">>) ->
    #{
        <<"input_tokens">> => raw,
        <<"model">> => raw,
        <<"output_tokens">> => raw,
        <<"reasoning_tokens">> => raw,
        <<"total_tokens">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ItemReference">>) ->
    #{
        <<"id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:LocalShellCall">>) ->
    #{
        <<"id">> => raw,
        <<"action">> => <<"openai.types.responses.response_input_item_param:LocalShellCallAction">>,
        <<"call_id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:LocalShellCallAction">>) ->
    #{
        <<"command">> => {list, raw},
        <<"env">> => raw,
        <<"type">> => raw,
        <<"timeout_ms">> => raw,
        <<"user">> => raw,
        <<"working_directory">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:LocalShellCallOutput">>) ->
    #{
        <<"id">> => raw,
        <<"output">> => raw,
        <<"type">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:McpApprovalRequest">>) ->
    #{
        <<"id">> => raw,
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:McpApprovalResponse">>) ->
    #{
        <<"approval_request_id">> => raw,
        <<"approve">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"reason">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:McpCall">>) ->
    #{
        <<"id">> => raw,
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"approval_request_id">> => raw,
        <<"error">> =>
            {union, [
                <<"openai.types.responses.mcp_tool_call_error_param:McpProtocolError">>,
                <<"openai.types.responses.mcp_tool_call_error_param:McpToolExecutionError">>,
                <<"openai.types.responses.mcp_tool_call_error_param:HTTPError">>
            ]},
        <<"output">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:McpListTools">>) ->
    #{
        <<"id">> => raw,
        <<"server_label">> => raw,
        <<"tools">> =>
            {list, <<"openai.types.responses.response_input_item_param:McpListToolsTool">>},
        <<"type">> => raw,
        <<"error">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:McpListToolsTool">>) ->
    #{
        <<"input_schema">> => raw,
        <<"name">> => raw,
        <<"annotations">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:Message">>) ->
    #{
        <<"content">> =>
            {list,
                {union, [
                    <<"openai.types.responses.response_input_text_param:ResponseInputTextParam">>,
                    <<"openai.types.responses.response_input_image_param:ResponseInputImageParam">>,
                    <<"openai.types.responses.response_input_file_param:ResponseInputFileParam">>
                ]}},
        <<"role">> => raw,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:Program">>) ->
    #{
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"code">> => raw,
        <<"fingerprint">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ProgramOutput">>) ->
    #{
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"result">> => raw,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ShellCall">>) ->
    #{
        <<"action">> => <<"openai.types.responses.response_input_item_param:ShellCallAction">>,
        <<"call_id">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_input_item_param:ShellCallCallerDirect">>,
                <<"openai.types.responses.response_input_item_param:ShellCallCallerProgram">>
            ]},
        <<"environment">> =>
            {union, [
                <<"openai.types.responses.local_environment_param:LocalEnvironmentParam">>,
                <<"openai.types.responses.container_reference_param:ContainerReferenceParam">>
            ]},
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ShellCallAction">>) ->
    #{
        <<"commands">> => {list, raw},
        <<"max_output_length">> => raw,
        <<"timeout_ms">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ShellCallCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_item_param:ShellCallCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ShellCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            {list,
                <<"openai.types.responses.response_function_shell_call_output_content_param:ResponseFunctionShellCallOutputContentParam">>},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_input_item_param:ShellCallOutputCallerDirect">>,
                <<"openai.types.responses.response_input_item_param:ShellCallOutputCallerProgram">>
            ]},
        <<"max_output_length">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ShellCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_item_param:ShellCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_item_param:ToolSearchCall">>) ->
    #{
        <<"arguments">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"execution">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_text_content_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(
    <<"openai.types.responses.response_input_text_content_param:ResponseInputTextContentParam">>
) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.responses.response_input_text_content_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.responses.response_output_message_param:ResponseOutputMessageParam">>) ->
    #{
        <<"id">> => raw,
        <<"content">> =>
            {list,
                {union, [
                    <<"openai.types.responses.response_output_text_param:ResponseOutputTextParam">>,
                    <<"openai.types.responses.response_output_refusal_param:ResponseOutputRefusalParam">>
                ]}},
        <<"role">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"phase">> => raw
    };
fields(<<"openai.types.responses.response_output_refusal_param:ResponseOutputRefusalParam">>) ->
    #{
        <<"refusal">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_output_text_param:AnnotationContainerFileCitation">>) ->
    #{
        <<"container_id">> => raw,
        <<"end_index">> => raw,
        <<"file_id">> => raw,
        <<"filename">> => raw,
        <<"start_index">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_output_text_param:AnnotationFileCitation">>) ->
    #{
        <<"file_id">> => raw,
        <<"filename">> => raw,
        <<"index">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_output_text_param:AnnotationFilePath">>) ->
    #{
        <<"file_id">> => raw,
        <<"index">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_output_text_param:AnnotationURLCitation">>) ->
    #{
        <<"end_index">> => raw,
        <<"start_index">> => raw,
        <<"title">> => raw,
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.responses.response_output_text_param:Logprob">>) ->
    #{
        <<"token">> => raw,
        <<"bytes">> => {list, raw},
        <<"logprob">> => raw,
        <<"top_logprobs">> =>
            {list, <<"openai.types.responses.response_output_text_param:LogprobTopLogprob">>}
    };
fields(<<"openai.types.responses.response_output_text_param:LogprobTopLogprob">>) ->
    #{
        <<"token">> => raw,
        <<"bytes">> => {list, raw},
        <<"logprob">> => raw
    };
fields(<<"openai.types.responses.response_output_text_param:ResponseOutputTextParam">>) ->
    #{
        <<"annotations">> =>
            {list,
                {union, [
                    <<"openai.types.responses.response_output_text_param:AnnotationFileCitation">>,
                    <<"openai.types.responses.response_output_text_param:AnnotationURLCitation">>,
                    <<"openai.types.responses.response_output_text_param:AnnotationContainerFileCitation">>,
                    <<"openai.types.responses.response_output_text_param:AnnotationFilePath">>
                ]}},
        <<"text">> => raw,
        <<"type">> => raw,
        <<"logprobs">> => {list, <<"openai.types.responses.response_output_text_param:Logprob">>}
    };
fields(<<"openai.types.responses.response_prompt_param:ResponsePromptParam">>) ->
    #{
        <<"id">> => raw,
        <<"variables">> => raw,
        <<"version">> => raw
    };
fields(<<"openai.types.responses.response_reasoning_item_param:Content">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_reasoning_item_param:ResponseReasoningItemParam">>) ->
    #{
        <<"id">> => raw,
        <<"summary">> => {list, <<"openai.types.responses.response_reasoning_item_param:Summary">>},
        <<"type">> => raw,
        <<"content">> => {list, <<"openai.types.responses.response_reasoning_item_param:Content">>},
        <<"encrypted_content">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_reasoning_item_param:Summary">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ResponseToolSearchOutputItemParamParam">>
) ->
    #{
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.responses.function_tool_param:FunctionToolParam">>,
                    <<"openai.types.responses.file_search_tool_param:FileSearchToolParam">>,
                    <<"openai.types.responses.computer_tool_param:ComputerToolParam">>,
                    <<"openai.types.responses.computer_use_preview_tool_param:ComputerUsePreviewToolParam">>,
                    <<"openai.types.responses.web_search_tool_param:WebSearchToolParam">>,
                    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolMcp">>,
                    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolCodeInterpreter">>,
                    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolProgrammaticToolCalling">>,
                    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolImageGeneration">>,
                    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolLocalShell">>,
                    <<"openai.types.responses.function_shell_tool_param:FunctionShellToolParam">>,
                    <<"openai.types.responses.custom_tool_param:CustomToolParam">>,
                    <<"openai.types.responses.tool_search_output_namespace_tool_param:ToolSearchOutputNamespaceToolParam">>,
                    <<"openai.types.responses.tool_search_tool_param:ToolSearchToolParam">>,
                    <<"openai.types.responses.web_search_preview_tool_param:WebSearchPreviewToolParam">>,
                    <<"openai.types.responses.apply_patch_tool_param:ApplyPatchToolParam">>
                ]}},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"execution">> => raw,
        <<"status">> => raw
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolCodeInterpreter">>
) ->
    #{
        <<"container">> =>
            {union, [
                raw,
                <<"openai.types.responses.response_tool_search_output_item_param_param:ToolCodeInterpreterContainerCodeInterpreterToolAuto">>
            ]},
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw}
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolCodeInterpreterContainerCodeInterpreterToolAuto">>
) ->
    #{
        <<"type">> => raw,
        <<"file_ids">> => {list, raw},
        <<"memory_limit">> => raw,
        <<"network_policy">> =>
            {union, [
                <<"openai.types.responses.container_network_policy_disabled_param:ContainerNetworkPolicyDisabledParam">>,
                <<"openai.types.responses.container_network_policy_allowlist_param:ContainerNetworkPolicyAllowlistParam">>
            ]}
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolImageGeneration">>
) ->
    #{
        <<"type">> => raw,
        <<"action">> => raw,
        <<"background">> => raw,
        <<"complexity">> => raw,
        <<"frame_count">> => raw,
        <<"frame_duration_ms">> => raw,
        <<"input_fidelity">> => raw,
        <<"input_image_mask">> =>
            <<"openai.types.responses.response_tool_search_output_item_param_param:ToolImageGenerationInputImageMask">>,
        <<"model">> => raw,
        <<"moderation">> => raw,
        <<"output_compression">> => raw,
        <<"output_format">> => raw,
        <<"partial_images">> => raw,
        <<"quality">> => raw,
        <<"size">> => raw,
        <<"svg">> =>
            <<"openai.types.responses.response_tool_search_output_item_param_param:ToolImageGenerationSvg">>
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolImageGenerationInputImageMask">>
) ->
    #{
        <<"file_id">> => raw,
        <<"image_url">> => raw
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolImageGenerationSvg">>
) ->
    #{
        <<"model">> => raw,
        <<"reasoning">> =>
            <<"openai.types.responses.response_tool_search_output_item_param_param:ToolImageGenerationSvgReasoning">>
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolImageGenerationSvgReasoning">>
) ->
    #{<<"effort">> => raw};
fields(<<"openai.types.responses.response_tool_search_output_item_param_param:ToolLocalShell">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_tool_search_output_item_param_param:ToolMcp">>) ->
    #{
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"allowed_tools">> =>
            {union, [
                {list, raw},
                <<"openai.types.responses.response_tool_search_output_item_param_param:ToolMcpAllowedToolsMcpToolFilter">>
            ]},
        <<"authorization">> => raw,
        <<"connector_id">> => raw,
        <<"defer_loading">> => raw,
        <<"headers">> => raw,
        <<"require_approval">> =>
            {union, [
                <<"openai.types.responses.response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilter">>,
                raw
            ]},
        <<"server_description">> => raw,
        <<"server_url">> => raw,
        <<"tunnel_id">> => raw
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolMcpAllowedToolsMcpToolFilter">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilter">>
) ->
    #{
        <<"always">> =>
            <<"openai.types.responses.response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilterAlways">>,
        <<"never">> =>
            <<"openai.types.responses.response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilterNever">>
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilterAlways">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilterNever">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.responses.response_tool_search_output_item_param_param:ToolProgrammaticToolCalling">>
) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.skill_reference_param:SkillReferenceParam">>) ->
    #{
        <<"skill_id">> => raw,
        <<"type">> => raw,
        <<"version">> => raw
    };
fields(<<"openai.types.responses.tool_choice_function_param:ToolChoiceFunctionParam">>) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.tool_choice_mcp_param:ToolChoiceMcpParam">>) ->
    #{
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.responses.tool_param:CodeInterpreter">>) ->
    #{
        <<"container">> =>
            {union, [
                raw,
                <<"openai.types.responses.tool_param:CodeInterpreterContainerCodeInterpreterToolAuto">>
            ]},
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw}
    };
fields(<<"openai.types.responses.tool_param:CodeInterpreterContainerCodeInterpreterToolAuto">>) ->
    #{
        <<"type">> => raw,
        <<"file_ids">> => {list, raw},
        <<"memory_limit">> => raw,
        <<"network_policy">> =>
            {union, [
                <<"openai.types.responses.container_network_policy_disabled_param:ContainerNetworkPolicyDisabledParam">>,
                <<"openai.types.responses.container_network_policy_allowlist_param:ContainerNetworkPolicyAllowlistParam">>
            ]}
    };
fields(<<"openai.types.responses.tool_param:ImageGeneration">>) ->
    #{
        <<"type">> => raw,
        <<"action">> => raw,
        <<"background">> => raw,
        <<"complexity">> => raw,
        <<"frame_count">> => raw,
        <<"frame_duration_ms">> => raw,
        <<"input_fidelity">> => raw,
        <<"input_image_mask">> =>
            <<"openai.types.responses.tool_param:ImageGenerationInputImageMask">>,
        <<"model">> => raw,
        <<"moderation">> => raw,
        <<"output_compression">> => raw,
        <<"output_format">> => raw,
        <<"partial_images">> => raw,
        <<"quality">> => raw,
        <<"size">> => raw,
        <<"svg">> => <<"openai.types.responses.tool_param:ImageGenerationSvg">>
    };
fields(<<"openai.types.responses.tool_param:ImageGenerationInputImageMask">>) ->
    #{
        <<"file_id">> => raw,
        <<"image_url">> => raw
    };
fields(<<"openai.types.responses.tool_param:ImageGenerationSvg">>) ->
    #{
        <<"model">> => raw,
        <<"reasoning">> => <<"openai.types.responses.tool_param:ImageGenerationSvgReasoning">>
    };
fields(<<"openai.types.responses.tool_param:ImageGenerationSvgReasoning">>) ->
    #{<<"effort">> => raw};
fields(<<"openai.types.responses.tool_param:LocalShell">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.tool_param:Mcp">>) ->
    #{
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"allowed_tools">> =>
            {union, [
                {list, raw}, <<"openai.types.responses.tool_param:McpAllowedToolsMcpToolFilter">>
            ]},
        <<"authorization">> => raw,
        <<"connector_id">> => raw,
        <<"defer_loading">> => raw,
        <<"headers">> => raw,
        <<"require_approval">> =>
            {union, [
                <<"openai.types.responses.tool_param:McpRequireApprovalMcpToolApprovalFilter">>, raw
            ]},
        <<"server_description">> => raw,
        <<"server_url">> => raw,
        <<"tunnel_id">> => raw
    };
fields(<<"openai.types.responses.tool_param:McpAllowedToolsMcpToolFilter">>) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(<<"openai.types.responses.tool_param:McpRequireApprovalMcpToolApprovalFilter">>) ->
    #{
        <<"always">> =>
            <<"openai.types.responses.tool_param:McpRequireApprovalMcpToolApprovalFilterAlways">>,
        <<"never">> =>
            <<"openai.types.responses.tool_param:McpRequireApprovalMcpToolApprovalFilterNever">>
    };
fields(<<"openai.types.responses.tool_param:McpRequireApprovalMcpToolApprovalFilterAlways">>) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(<<"openai.types.responses.tool_param:McpRequireApprovalMcpToolApprovalFilterNever">>) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(<<"openai.types.responses.tool_param:ProgrammaticToolCalling">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.tool_search_output_namespace_tool_param:ToolFunction">>) ->
    #{
        <<"async">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"defer_loading">> => raw,
        <<"description">> => raw,
        <<"output_schema">> => raw,
        <<"parameters">> => raw,
        <<"strict">> => raw
    };
fields(
    <<"openai.types.responses.tool_search_output_namespace_tool_param:ToolSearchOutputNamespaceToolParam">>
) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.responses.tool_search_output_namespace_tool_param:ToolFunction">>,
                    <<"openai.types.responses.custom_tool_param:CustomToolParam">>
                ]}},
        <<"type">> => raw
    };
fields(<<"openai.types.responses.tool_search_tool_param:ToolSearchToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"description">> => raw,
        <<"execution">> => raw,
        <<"parameters">> => raw
    };
fields(<<"openai.types.responses.web_search_preview_tool_param:UserLocation">>) ->
    #{
        <<"type">> => raw,
        <<"city">> => raw,
        <<"country">> => raw,
        <<"region">> => raw,
        <<"timezone">> => raw
    };
fields(<<"openai.types.responses.web_search_preview_tool_param:WebSearchPreviewToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"search_content_types">> => {list, raw},
        <<"search_context_size">> => raw,
        <<"user_location">> =>
            <<"openai.types.responses.web_search_preview_tool_param:UserLocation">>
    };
fields(<<"openai.types.responses.web_search_tool_param:Filters">>) ->
    #{<<"allowed_domains">> => {list, raw}};
fields(<<"openai.types.responses.web_search_tool_param:UserLocation">>) ->
    #{
        <<"city">> => raw,
        <<"country">> => raw,
        <<"region">> => raw,
        <<"timezone">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.web_search_tool_param:WebSearchToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"external_web_access">> => raw,
        <<"filters">> => <<"openai.types.responses.web_search_tool_param:Filters">>,
        <<"image_settings">> => <<"openai.types.responses.web_search_tool_param:ImageSettings">>,
        <<"search_content_types">> => {list, raw},
        <<"search_context_size">> => raw,
        <<"user_location">> => <<"openai.types.responses.web_search_tool_param:UserLocation">>
    };
fields(<<"openai.types.responses.web_search_tool_param:ImageSettings">>) ->
    #{<<"caption">> => raw, <<"max_results">> => raw};
fields(<<"openai.types.shared_params.custom_tool_input_format:Grammar">>) ->
    #{
        <<"definition">> => raw,
        <<"syntax">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.shared_params.custom_tool_input_format:Text">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.shared_params.decision_input_json:DecisionInputJSON">>) ->
    #{
        <<"data">> => {union, [raw, {list, raw}]},
        <<"type">> => raw
    };
fields(<<"openai.types.shared_params.decision_question_input_image:DecisionQuestionInputImage">>) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw,
        <<"detail">> => raw
    };
fields(<<"openai.types.shared_params.decision_question_input_text:DecisionQuestionInputText">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.shared_params.function_definition:FunctionDefinition">>) ->
    #{
        <<"name">> => raw,
        <<"description">> => raw,
        <<"parameters">> => raw,
        <<"strict">> => raw
    };
fields(<<"openai.types.shared_params.response_format_json_object:ResponseFormatJSONObject">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.shared_params.response_format_json_schema:JSONSchema">>) ->
    #{
        <<"name">> => raw,
        <<"description">> => raw,
        <<"schema">> => raw,
        <<"strict">> => raw
    };
fields(<<"openai.types.shared_params.response_format_json_schema:ResponseFormatJSONSchema">>) ->
    #{
        <<"json_schema">> =>
            <<"openai.types.shared_params.response_format_json_schema:JSONSchema">>,
        <<"type">> => raw
    };
fields(<<"openai.types.shared_params.response_format_text:ResponseFormatText">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.skill_create_params:SkillCreateParams">>) ->
    #{<<"files">> => {union, [{list, raw}, raw]}};
fields(<<"openai.types.skill_list_params:SkillListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.skill_update_params:SkillUpdateParams">>) ->
    #{<<"default_version">> => raw};
fields(<<"openai.types.skills.version_create_params:VersionCreateParams">>) ->
    #{
        <<"default">> => raw,
        <<"files">> => {union, [{list, raw}, raw]}
    };
fields(<<"openai.types.skills.version_list_params:VersionListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.admin_api_key_create_params:AdminAPIKeyCreateParams">>) ->
    #{
        <<"name">> => raw,
        <<"expires_in_seconds">> => raw
    };
fields(<<"openai.types.admin.organization.admin_api_key_list_params:AdminAPIKeyListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.audit_log_list_params:AuditLogListParams">>) ->
    #{
        <<"actor_emails">> => {list, raw},
        <<"actor_ids">> => {list, raw},
        <<"after">> => raw,
        <<"before">> => raw,
        <<"effective_at">> =>
            <<"openai.types.admin.organization.audit_log_list_params:EffectiveAt">>,
        <<"event_types">> => {list, raw},
        <<"limit">> => raw,
        <<"project_ids">> => {list, raw},
        <<"resource_ids">> => {list, raw},
        <<"tenant_only">> => raw
    };
fields(<<"openai.types.admin.organization.audit_log_list_params:EffectiveAt">>) ->
    #{
        <<"gt">> => raw,
        <<"gte">> => raw,
        <<"lt">> => raw,
        <<"lte">> => raw
    };
fields(<<"openai.types.admin.organization.certificate_activate_params:CertificateActivateParams">>) ->
    #{<<"certificate_ids">> => {list, raw}};
fields(<<"openai.types.admin.organization.certificate_create_params:CertificateCreateParams">>) ->
    #{
        <<"certificate">> => raw,
        <<"name">> => raw
    };
fields(
    <<"openai.types.admin.organization.certificate_deactivate_params:CertificateDeactivateParams">>
) ->
    #{<<"certificate_ids">> => {list, raw}};
fields(<<"openai.types.admin.organization.certificate_list_params:CertificateListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.certificate_retrieve_params:CertificateRetrieveParams">>) ->
    #{<<"include">> => {list, raw}};
fields(<<"openai.types.admin.organization.certificate_update_params:CertificateUpdateParams">>) ->
    #{<<"name">> => raw};
fields(
    <<"openai.types.admin.organization.data_retention_update_params:DataRetentionUpdateParams">>
) ->
    #{<<"retention_type">> => raw};
fields(
    <<"openai.types.admin.organization.external_key_create_params:V1OrganizationExternalKeysPostRequestAws">>
) ->
    #{
        <<"external_id">> => raw,
        <<"kms_arn">> => raw,
        <<"name">> => raw,
        <<"role_arn">> => raw,
        <<"type">> => raw,
        <<"purpose">> => raw
    };
fields(
    <<"openai.types.admin.organization.external_key_create_params:V1OrganizationExternalKeysPostRequestAzure">>
) ->
    #{
        <<"key_name">> => raw,
        <<"name">> => raw,
        <<"tenant_id">> => raw,
        <<"type">> => raw,
        <<"vault_uri">> => raw,
        <<"key_version">> => raw,
        <<"purpose">> => raw
    };
fields(
    <<"openai.types.admin.organization.external_key_create_params:V1OrganizationExternalKeysPostRequestGcp">>
) ->
    #{
        <<"audience">> => raw,
        <<"kms_key_location">> => raw,
        <<"kms_key_name">> => raw,
        <<"kms_key_ring_name">> => raw,
        <<"kms_project_id">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"workload_identity_pool_id">> => raw,
        <<"workload_identity_project_number">> => raw,
        <<"workload_identity_provider_id">> => raw,
        <<"kms_key_version">> => raw,
        <<"purpose">> => raw
    };
fields(
    <<"openai.types.admin.organization.external_key_create_params:V1OrganizationExternalKeysPostRequestOci">>
) ->
    #{
        <<"key_ocid">> => raw,
        <<"name">> => raw,
        <<"region">> => raw,
        <<"type">> => raw,
        <<"vault_ocid">> => raw,
        <<"key_version_ocid">> => raw,
        <<"purpose">> => raw
    };
fields(<<"openai.types.admin.organization.external_key_list_params:ExternalKeyListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw,
        <<"purpose">> => raw
    };
fields(
    <<"openai.types.admin.organization.external_storage_create_params:ExternalStorageCreateParams">>
) ->
    #{
        <<"project_id">> => raw,
        <<"provider">> =>
            {union, [
                <<"openai.types.admin.organization.external_storage_create_params:ProviderAws">>,
                <<"openai.types.admin.organization.external_storage_create_params:ProviderAzure">>,
                <<"openai.types.admin.organization.external_storage_create_params:ProviderGcp">>,
                <<"openai.types.admin.organization.external_storage_create_params:ProviderOci">>,
                <<"openai.types.admin.organization.external_storage_create_params:ProviderCustomEndpoint">>
            ]}
    };
fields(<<"openai.types.admin.organization.external_storage_create_params:ProviderCustomEndpoint">>) ->
    #{<<"endpoint_url">> => raw, <<"type">> => raw, <<"geography">> => raw};
fields(<<"openai.types.admin.organization.external_storage_create_params:ProviderAws">>) ->
    #{
        <<"bucket">> => raw,
        <<"role_arn">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.admin.organization.external_storage_create_params:ProviderAzure">>) ->
    #{
        <<"account_name">> => raw,
        <<"container">> => raw,
        <<"resource_group">> => raw,
        <<"subscription_id">> => raw,
        <<"tenant_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.admin.organization.external_storage_create_params:ProviderGcp">>) ->
    #{
        <<"bucket">> => raw,
        <<"type">> => raw,
        <<"workload_identity_pool_id">> => raw,
        <<"workload_identity_project_number">> => raw,
        <<"workload_identity_provider_id">> => raw
    };
fields(<<"openai.types.admin.organization.external_storage_create_params:ProviderOci">>) ->
    #{
        <<"bucket">> => raw,
        <<"region">> => raw,
        <<"tenancy_ocid">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.admin.organization.external_storage_list_params:ExternalStorageListParams">>
) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw,
        <<"project_id">> => raw
    };
fields(<<"openai.types.admin.organization.group_create_params:GroupCreateParams">>) ->
    #{<<"name">> => raw};
fields(<<"openai.types.admin.organization.group_list_params:GroupListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.group_update_params:GroupUpdateParams">>) ->
    #{<<"name">> => raw};
fields(<<"openai.types.admin.organization.groups.role_create_params:RoleCreateParams">>) ->
    #{<<"role_id">> => raw};
fields(<<"openai.types.admin.organization.groups.role_list_params:RoleListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.groups.user_create_params:UserCreateParams">>) ->
    #{<<"user_id">> => raw};
fields(<<"openai.types.admin.organization.groups.user_list_params:UserListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.invite_create_params:InviteCreateParams">>) ->
    #{
        <<"email">> => raw,
        <<"role">> => raw,
        <<"projects">> => {list, <<"openai.types.admin.organization.invite_create_params:Project">>}
    };
fields(<<"openai.types.admin.organization.invite_create_params:Project">>) ->
    #{
        <<"id">> => raw,
        <<"role">> => raw
    };
fields(<<"openai.types.admin.organization.invite_list_params:InviteListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw
    };
fields(<<"openai.types.admin.organization.project_create_params:ProjectCreateParams">>) ->
    #{
        <<"name">> => raw,
        <<"external_key_id">> => raw,
        <<"geography">> => raw,
        <<"residency">> => raw
    };
fields(<<"openai.types.admin.organization.project_list_params:ProjectListParams">>) ->
    #{
        <<"after">> => raw,
        <<"include_archived">> => raw,
        <<"limit">> => raw
    };
fields(<<"openai.types.admin.organization.project_update_params:ProjectUpdateParams">>) ->
    #{
        <<"external_key_id">> => raw,
        <<"geography">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.admin.organization.projects.api_key_list_params:APIKeyListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"owner_project_access">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.admin.organization.projects.api_key_retrieve_params:APIKeyRetrieveParams">>) ->
    #{<<"project_id">> => raw, <<"include_disabled">> => raw};
fields(<<"openai.types.admin.organization.projects.api_key_update_params:APIKeyUpdateParams">>) ->
    #{
        <<"project_id">> => raw,
        <<"expires_in_seconds">> => raw,
        <<"scopes">> => {list, raw},
        <<"spend_limit">> =>
            <<"openai.types.admin.organization.projects.api_key_update_params:SpendLimit">>
    };
fields(<<"openai.types.admin.organization.projects.api_key_update_params:SpendLimit">>) ->
    #{<<"currency">> => raw, <<"interval">> => raw, <<"threshold_amount">> => raw};
fields(
    <<"openai.types.admin.organization.projects.certificate_activate_params:CertificateActivateParams">>
) ->
    #{<<"certificate_ids">> => {list, raw}};
fields(
    <<"openai.types.admin.organization.projects.certificate_deactivate_params:CertificateDeactivateParams">>
) ->
    #{<<"certificate_ids">> => {list, raw}};
fields(
    <<"openai.types.admin.organization.projects.certificate_list_params:CertificateListParams">>
) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.data_retention_update_params:DataRetentionUpdateParams">>
) ->
    #{<<"retention_type">> => raw};
fields(<<"openai.types.admin.organization.projects.group_create_params:GroupCreateParams">>) ->
    #{
        <<"group_id">> => raw,
        <<"role">> => raw
    };
fields(<<"openai.types.admin.organization.projects.group_list_params:GroupListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.projects.group_retrieve_params:GroupRetrieveParams">>) ->
    #{
        <<"project_id">> => raw,
        <<"group_type">> => raw
    };
fields(<<"openai.types.admin.organization.projects.groups.role_create_params:RoleCreateParams">>) ->
    #{
        <<"project_id">> => raw,
        <<"role_id">> => raw
    };
fields(<<"openai.types.admin.organization.projects.groups.role_list_params:RoleListParams">>) ->
    #{
        <<"project_id">> => raw,
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:CodeInterpreter">>
) ->
    #{<<"enabled">> => raw};
fields(
    <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:FileSearch">>
) ->
    #{<<"enabled">> => raw};
fields(
    <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:HostedToolPermissionUpdateParams">>
) ->
    #{
        <<"code_interpreter">> =>
            <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:CodeInterpreter">>,
        <<"file_search">> =>
            <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:FileSearch">>,
        <<"image_generation">> =>
            <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:ImageGeneration">>,
        <<"mcp">> =>
            <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:Mcp">>,
        <<"web_search">> =>
            <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:WebSearch">>
    };
fields(
    <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:ImageGeneration">>
) ->
    #{<<"enabled">> => raw};
fields(<<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:Mcp">>) ->
    #{<<"enabled">> => raw};
fields(
    <<"openai.types.admin.organization.projects.hosted_tool_permission_update_params:WebSearch">>
) ->
    #{<<"enabled">> => raw};
fields(
    <<"openai.types.admin.organization.projects.model_permission_update_params:ModelPermissionUpdateParams">>
) ->
    #{
        <<"mode">> => raw,
        <<"model_ids">> => {list, raw}
    };
fields(
    <<"openai.types.admin.organization.projects.rate_limit_list_rate_limits_params:RateLimitListRateLimitsParams">>
) ->
    #{
        <<"after">> => raw,
        <<"before">> => raw,
        <<"limit">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.rate_limit_update_rate_limit_params:RateLimitUpdateRateLimitParams">>
) ->
    #{
        <<"project_id">> => raw,
        <<"batch_1_day_max_input_tokens">> => raw,
        <<"max_audio_megabytes_per_1_minute">> => raw,
        <<"max_images_per_1_minute">> => raw,
        <<"max_requests_per_1_day">> => raw,
        <<"max_requests_per_1_minute">> => raw,
        <<"max_tokens_per_1_minute">> => raw
    };
fields(<<"openai.types.admin.organization.projects.role_create_params:RoleCreateParams">>) ->
    #{
        <<"permissions">> => {list, raw},
        <<"role_name">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.admin.organization.projects.role_list_params:RoleListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.projects.role_update_params:RoleUpdateParams">>) ->
    #{
        <<"project_id">> => raw,
        <<"description">> => raw,
        <<"permissions">> => {list, raw},
        <<"role_name">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.service_account_create_params:ServiceAccountCreateParams">>
) ->
    #{
        <<"name">> => raw,
        <<"create_service_account_only">> => raw,
        <<"expires_in_seconds">> => raw,
        <<"spend_limit">> =>
            <<"openai.types.admin.organization.projects.service_account_create_params:SpendLimit">>
    };
fields(<<"openai.types.admin.organization.projects.service_account_create_params:SpendLimit">>) ->
    #{<<"currency">> => raw, <<"interval">> => raw, <<"threshold_amount">> => raw};
fields(
    <<"openai.types.admin.organization.projects.service_account_list_params:ServiceAccountListParams">>
) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.service_account_update_params:ServiceAccountUpdateParams">>
) ->
    #{
        <<"project_id">> => raw,
        <<"name">> => raw,
        <<"role">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.service_accounts.api_key_create_params:APIKeyCreateParams">>
) ->
    #{
        <<"project_id">> => raw,
        <<"expires_in_seconds">> => raw,
        <<"name">> => raw,
        <<"scopes">> => {list, raw},
        <<"spend_limit">> =>
            <<"openai.types.admin.organization.projects.service_accounts.api_key_create_params:SpendLimit">>
    };
fields(
    <<"openai.types.admin.organization.projects.service_accounts.api_key_create_params:SpendLimit">>
) ->
    #{<<"currency">> => raw, <<"interval">> => raw, <<"threshold_amount">> => raw};
fields(
    <<"openai.types.admin.organization.projects.service_tier_setting_update_params:ServiceTierSettingUpdateParams">>
) ->
    #{
        <<"default">> => raw,
        <<"enabled_tiers">> => {union, [raw, {list, raw}]}
    };
fields(
    <<"openai.types.admin.organization.projects.spend_alert_create_params:NotificationChannel">>
) ->
    #{
        <<"recipients">> => {list, raw},
        <<"type">> => raw,
        <<"subject_prefix">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.spend_alert_create_params:SpendAlertCreateParams">>
) ->
    #{
        <<"currency">> => raw,
        <<"interval">> => raw,
        <<"notification_channel">> =>
            <<"openai.types.admin.organization.projects.spend_alert_create_params:NotificationChannel">>,
        <<"threshold_amount">> => raw
    };
fields(<<"openai.types.admin.organization.projects.spend_alert_list_params:SpendAlertListParams">>) ->
    #{
        <<"after">> => raw,
        <<"before">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.spend_alert_update_params:NotificationChannel">>
) ->
    #{
        <<"recipients">> => {list, raw},
        <<"type">> => raw,
        <<"subject_prefix">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.spend_alert_update_params:SpendAlertUpdateParams">>
) ->
    #{
        <<"project_id">> => raw,
        <<"currency">> => raw,
        <<"interval">> => raw,
        <<"notification_channel">> =>
            <<"openai.types.admin.organization.projects.spend_alert_update_params:NotificationChannel">>,
        <<"threshold_amount">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.spend_limit_update_params:SpendLimitUpdateParams">>
) ->
    #{
        <<"currency">> => raw,
        <<"interval">> => raw,
        <<"notification_channel">> =>
            <<"openai.types.admin.organization.projects.spend_limit_update_params:NotificationChannel">>,
        <<"threshold_amount">> => raw
    };
fields(
    <<"openai.types.admin.organization.projects.spend_limit_update_params:NotificationChannel">>
) ->
    #{<<"type">> => raw, <<"recipients">> => {list, raw}, <<"subject_prefix">> => raw};
fields(<<"openai.types.admin.organization.projects.user_create_params:UserCreateParams">>) ->
    #{
        <<"role">> => raw,
        <<"email">> => raw,
        <<"user_id">> => raw
    };
fields(<<"openai.types.admin.organization.projects.user_list_params:UserListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw
    };
fields(<<"openai.types.admin.organization.projects.user_update_params:UserUpdateParams">>) ->
    #{
        <<"project_id">> => raw,
        <<"role">> => raw
    };
fields(<<"openai.types.admin.organization.projects.users.role_create_params:RoleCreateParams">>) ->
    #{
        <<"project_id">> => raw,
        <<"role_id">> => raw
    };
fields(<<"openai.types.admin.organization.projects.users.role_list_params:RoleListParams">>) ->
    #{
        <<"project_id">> => raw,
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.role_create_params:RoleCreateParams">>) ->
    #{
        <<"permissions">> => {list, raw},
        <<"role_name">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.admin.organization.role_list_params:RoleListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.role_update_params:RoleUpdateParams">>) ->
    #{
        <<"description">> => raw,
        <<"permissions">> => {list, raw},
        <<"role_name">> => raw
    };
fields(<<"openai.types.admin.organization.spend_alert_create_params:NotificationChannel">>) ->
    #{
        <<"recipients">> => {list, raw},
        <<"type">> => raw,
        <<"subject_prefix">> => raw
    };
fields(<<"openai.types.admin.organization.spend_alert_create_params:SpendAlertCreateParams">>) ->
    #{
        <<"currency">> => raw,
        <<"interval">> => raw,
        <<"notification_channel">> =>
            <<"openai.types.admin.organization.spend_alert_create_params:NotificationChannel">>,
        <<"threshold_amount">> => raw
    };
fields(<<"openai.types.admin.organization.spend_alert_list_params:SpendAlertListParams">>) ->
    #{
        <<"after">> => raw,
        <<"before">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.admin.organization.spend_alert_update_params:NotificationChannel">>) ->
    #{
        <<"recipients">> => {list, raw},
        <<"type">> => raw,
        <<"subject_prefix">> => raw
    };
fields(<<"openai.types.admin.organization.spend_alert_update_params:SpendAlertUpdateParams">>) ->
    #{
        <<"currency">> => raw,
        <<"interval">> => raw,
        <<"notification_channel">> =>
            <<"openai.types.admin.organization.spend_alert_update_params:NotificationChannel">>,
        <<"threshold_amount">> => raw
    };
fields(<<"openai.types.admin.organization.spend_limit_update_params:SpendLimitUpdateParams">>) ->
    #{
        <<"currency">> => raw,
        <<"interval">> => raw,
        <<"notification_channel">> =>
            <<"openai.types.admin.organization.spend_limit_update_params:NotificationChannel">>,
        <<"threshold_amount">> => raw
    };
fields(<<"openai.types.admin.organization.spend_limit_update_params:NotificationChannel">>) ->
    #{<<"type">> => raw, <<"recipients">> => {list, raw}, <<"subject_prefix">> => raw};
fields(<<"openai.types.admin.organization.usage_audio_speeches_params:UsageAudioSpeechesParams">>) ->
    #{
        <<"start_time">> => raw,
        <<"api_key_ids">> => {list, raw},
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"models">> => {list, raw},
        <<"page">> => raw,
        <<"project_ids">> => {list, raw},
        <<"user_ids">> => {list, raw}
    };
fields(
    <<"openai.types.admin.organization.usage_audio_transcriptions_params:UsageAudioTranscriptionsParams">>
) ->
    #{
        <<"start_time">> => raw,
        <<"api_key_ids">> => {list, raw},
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"models">> => {list, raw},
        <<"page">> => raw,
        <<"project_ids">> => {list, raw},
        <<"user_ids">> => {list, raw}
    };
fields(
    <<"openai.types.admin.organization.usage_code_interpreter_sessions_params:UsageCodeInterpreterSessionsParams">>
) ->
    #{
        <<"start_time">> => raw,
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"page">> => raw,
        <<"project_ids">> => {list, raw}
    };
fields(<<"openai.types.admin.organization.usage_completions_params:UsageCompletionsParams">>) ->
    #{
        <<"api_source">> => raw,
        <<"start_time">> => raw,
        <<"api_key_ids">> => {list, raw},
        <<"batch">> => raw,
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"models">> => {list, raw},
        <<"page">> => raw,
        <<"project_ids">> => {list, raw},
        <<"user_ids">> => {list, raw}
    };
fields(<<"openai.types.admin.organization.usage_costs_params:UsageCostsParams">>) ->
    #{
        <<"api_source">> => raw,
        <<"model_families">> => {union, [raw, {list, raw}]},
        <<"start_time">> => raw,
        <<"api_key_ids">> => {list, raw},
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"line_items">> => {list, raw},
        <<"page">> => raw,
        <<"project_ids">> => {list, raw}
    };
fields(<<"openai.types.admin.organization.usage_decisions_params:UsageDecisionsParams">>) ->
    #{
        <<"start_time">> => raw,
        <<"api_key_ids">> => {list, raw},
        <<"batch">> => raw,
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"models">> => {list, raw},
        <<"page">> => raw,
        <<"project_ids">> => {list, raw},
        <<"user_ids">> => {list, raw}
    };
fields(<<"openai.types.admin.organization.usage_embeddings_params:UsageEmbeddingsParams">>) ->
    #{
        <<"start_time">> => raw,
        <<"api_key_ids">> => {list, raw},
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"models">> => {list, raw},
        <<"page">> => raw,
        <<"project_ids">> => {list, raw},
        <<"user_ids">> => {list, raw}
    };
fields(
    <<"openai.types.admin.organization.usage_file_search_calls_params:UsageFileSearchCallsParams">>
) ->
    #{
        <<"start_time">> => raw,
        <<"api_key_ids">> => {list, raw},
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"page">> => raw,
        <<"project_ids">> => {list, raw},
        <<"user_ids">> => {list, raw},
        <<"vector_store_ids">> => {list, raw}
    };
fields(<<"openai.types.admin.organization.usage_images_params:UsageImagesParams">>) ->
    #{
        <<"start_time">> => raw,
        <<"api_key_ids">> => {list, raw},
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"models">> => {list, raw},
        <<"page">> => raw,
        <<"project_ids">> => {list, raw},
        <<"sizes">> => {list, raw},
        <<"sources">> => {list, raw},
        <<"user_ids">> => {list, raw}
    };
fields(<<"openai.types.admin.organization.usage_moderations_params:UsageModerationsParams">>) ->
    #{
        <<"start_time">> => raw,
        <<"api_key_ids">> => {list, raw},
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"models">> => {list, raw},
        <<"page">> => raw,
        <<"project_ids">> => {list, raw},
        <<"user_ids">> => {list, raw}
    };
fields(<<"openai.types.admin.organization.usage_vector_stores_params:UsageVectorStoresParams">>) ->
    #{
        <<"start_time">> => raw,
        <<"bucket_width">> => raw,
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"page">> => raw,
        <<"project_ids">> => {list, raw}
    };
fields(
    <<"openai.types.admin.organization.usage_web_search_calls_params:UsageWebSearchCallsParams">>
) ->
    #{
        <<"start_time">> => raw,
        <<"api_key_ids">> => {list, raw},
        <<"bucket_width">> => raw,
        <<"context_levels">> => {list, raw},
        <<"end_time">> => raw,
        <<"group_by">> => {list, raw},
        <<"limit">> => raw,
        <<"models">> => {list, raw},
        <<"page">> => raw,
        <<"project_ids">> => {list, raw},
        <<"user_ids">> => {list, raw}
    };
fields(<<"openai.types.admin.organization.user_list_params:UserListParams">>) ->
    #{
        <<"after">> => raw,
        <<"emails">> => {list, raw},
        <<"limit">> => raw
    };
fields(<<"openai.types.admin.organization.user_update_params:UserUpdateParams">>) ->
    #{
        <<"developer_persona">> => raw,
        <<"role">> => raw,
        <<"role_id">> => raw,
        <<"technical_level">> => raw
    };
fields(<<"openai.types.admin.organization.users.role_create_params:RoleCreateParams">>) ->
    #{<<"role_id">> => raw};
fields(<<"openai.types.admin.organization.users.role_list_params:RoleListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(
    <<"openai.types.admin.organization.workload_identity_provider_create_params:AttributeTransformation">>
) ->
    #{
        <<"attribute">> => raw,
        <<"expression">> => raw
    };
fields(
    <<"openai.types.admin.organization.workload_identity_provider_create_params:VerificationDiscovery">>
) ->
    #{
        <<"discovery_url">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.admin.organization.workload_identity_provider_create_params:VerificationUploadedJwks">>
) ->
    #{
        <<"jwks">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.admin.organization.workload_identity_provider_create_params:WorkloadIdentityProviderCreateParams">>
) ->
    #{
        <<"audience">> => raw,
        <<"issuer">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"attribute_transformations">> =>
            {list,
                <<"openai.types.admin.organization.workload_identity_provider_create_params:AttributeTransformation">>},
        <<"description">> => raw,
        <<"enabled">> => raw,
        <<"verification">> =>
            {union, [
                <<"openai.types.admin.organization.workload_identity_provider_create_params:VerificationDiscovery">>,
                <<"openai.types.admin.organization.workload_identity_provider_create_params:VerificationUploadedJwks">>
            ]}
    };
fields(
    <<"openai.types.admin.organization.workload_identity_provider_list_params:WorkloadIdentityProviderListParams">>
) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(
    <<"openai.types.admin.organization.workload_identity_provider_update_params:AttributeTransformation">>
) ->
    #{
        <<"attribute">> => raw,
        <<"expression">> => raw
    };
fields(
    <<"openai.types.admin.organization.workload_identity_provider_update_params:VerificationDiscoveryVerificationParam">>
) ->
    #{
        <<"discovery_url">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.admin.organization.workload_identity_provider_update_params:VerificationUploadedJwksVerificationParam">>
) ->
    #{
        <<"jwks">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.admin.organization.workload_identity_provider_update_params:WorkloadIdentityProviderUpdateParams">>
) ->
    #{
        <<"attribute_transformations">> =>
            {list,
                <<"openai.types.admin.organization.workload_identity_provider_update_params:AttributeTransformation">>},
        <<"audience">> => raw,
        <<"description">> => raw,
        <<"enabled">> => raw,
        <<"issuer">> => raw,
        <<"name">> => raw,
        <<"verification">> =>
            {union, [
                <<"openai.types.admin.organization.workload_identity_provider_update_params:VerificationDiscoveryVerificationParam">>,
                <<"openai.types.admin.organization.workload_identity_provider_update_params:VerificationUploadedJwksVerificationParam">>
            ]}
    };
fields(
    <<"openai.types.admin.organization.workload_identity_providers.federation_rule_create_params:FederationRuleCreateParams">>
) ->
    #{
        <<"attribute_matchers">> => raw,
        <<"project_id">> => raw,
        <<"service_account_id">> => raw,
        <<"description">> => raw,
        <<"enabled">> => raw,
        <<"name">> => raw,
        <<"permissions">> =>
            {union, [
                <<"openai.types.admin.organization.workload_identity_providers.federation_rule_create_params:PermissionsServiceAccountDefault">>,
                <<"openai.types.admin.organization.workload_identity_providers.federation_rule_create_params:PermissionsRestricted">>
            ]}
    };
fields(
    <<"openai.types.admin.organization.workload_identity_providers.federation_rule_create_params:PermissionsRestricted">>
) ->
    #{
        <<"scopes">> => {list, raw},
        <<"type">> => raw
    };
fields(
    <<"openai.types.admin.organization.workload_identity_providers.federation_rule_create_params:PermissionsServiceAccountDefault">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.admin.organization.workload_identity_providers.federation_rule_list_params:FederationRuleListParams">>
) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw,
        <<"service_account_id">> => raw
    };
fields(
    <<"openai.types.admin.organization.workload_identity_providers.federation_rule_update_params:FederationRuleUpdateParams">>
) ->
    #{
        <<"workload_identity_provider_id">> => raw,
        <<"attribute_matchers">> => raw,
        <<"description">> => raw,
        <<"enabled">> => raw,
        <<"name">> => raw,
        <<"permissions">> =>
            {union, [
                <<"openai.types.admin.organization.workload_identity_providers.federation_rule_update_params:PermissionsDefaultPermissionsParam">>,
                <<"openai.types.admin.organization.workload_identity_providers.federation_rule_update_params:PermissionsRestrictedPermissionsParam">>
            ]}
    };
fields(
    <<"openai.types.admin.organization.workload_identity_providers.federation_rule_update_params:PermissionsDefaultPermissionsParam">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.admin.organization.workload_identity_providers.federation_rule_update_params:PermissionsRestrictedPermissionsParam">>
) ->
    #{
        <<"scopes">> => {list, raw},
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agent_browser_authentication_cancel_param_param:AgentBrowserAuthenticationCancelParamParam">>
) ->
    #{
        <<"action">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agent_browser_authentication_submit_param_param:AgentBrowserAuthenticationSubmitParamParam">>
) ->
    #{
        <<"action">> => raw,
        <<"fields">> =>
            {list, <<"openai.types.beta.agent_browser_authentication_submit_param_param:Field">>},
        <<"type">> => raw,
        <<"selected_option">> => raw
    };
fields(<<"openai.types.beta.agent_browser_authentication_submit_param_param:Field">>) ->
    #{
        <<"field_id">> => raw,
        <<"value">> => raw
    };
fields(
    <<"openai.types.beta.agent_browser_origin_access_param_param:AgentBrowserOriginAccessParamParam">>
) ->
    #{
        <<"decision">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.agent_create_params:AgentCreateParams">>) ->
    #{
        <<"default_environment">> =>
            {union, [
                <<"openai.types.beta.agent_create_params:DefaultEnvironmentAgentEnvironmentParamNone">>,
                <<"openai.types.beta.agent_create_params:DefaultEnvironmentAgentEnvironmentParamOpenAIHosted">>
            ]},
        <<"model">> => raw,
        <<"compaction">> => <<"openai.types.beta.agent_create_params:Compaction">>,
        <<"experimental">> => <<"openai.types.beta.agent_create_params:Experimental">>,
        <<"instructions">> => raw,
        <<"metadata">> => raw,
        <<"multi_agent">> => <<"openai.types.beta.multi_agent_config_param:MultiAgentConfigParam">>,
        <<"name">> => raw,
        <<"reasoning">> => <<"openai.types.beta.agent_reasoning_param:AgentReasoningParam">>,
        <<"service_tier">> => raw,
        <<"text">> => <<"openai.types.beta.agent_text_param:AgentTextParam">>,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamFunction">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamToolSearch">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamProgrammaticToolCalling">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamMcp">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamWebSearch">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamComputerUse">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamAutomations">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamMemory">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamHistory">>
                ]}}
    };
fields(<<"openai.types.beta.agent_create_params:Compaction">>) ->
    #{<<"async_">> => raw};
fields(<<"openai.types.beta.agent_create_params:Experimental">>) ->
    #{<<"time_awareness">> => raw};
fields(<<"openai.types.beta.agent_list_params:AgentListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agent_reasoning_param:AgentReasoningParam">>) ->
    #{
        <<"effort">> => raw,
        <<"summary">> => raw
    };
fields(<<"openai.types.beta.agent_session_input_message_param:AgentSessionInputMessageParam">>) ->
    #{
        <<"content">> =>
            {list,
                {union, [
                    <<"openai.types.beta.input_content_param:InputContentParamInputText">>,
                    <<"openai.types.beta.input_content_param:InputContentParamInputImage">>
                ]}},
        <<"role">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputCancel">>) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputComputerUseApprovalRequestResult">>
) ->
    #{
        <<"request_id">> => raw,
        <<"response">> =>
            {union, [
                <<"openai.types.beta.agent_browser_authentication_submit_param_param:AgentBrowserAuthenticationSubmitParamParam">>,
                <<"openai.types.beta.agent_browser_authentication_cancel_param_param:AgentBrowserAuthenticationCancelParamParam">>,
                <<"openai.types.beta.agent_browser_origin_access_param_param:AgentBrowserOriginAccessParamParam">>
            ]},
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputMcpApprovalRequestResult">>
) ->
    #{
        <<"request_id">> => raw,
        <<"response">> =>
            <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputMcpApprovalRequestResultResponse">>,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputMcpApprovalRequestResultResponse">>
) ->
    #{
        <<"decision">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputMessage">>) ->
    #{
        <<"input">> =>
            {list,
                <<"openai.types.beta.agent_session_input_message_param:AgentSessionInputMessageParam">>},
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputToolResult">>
) ->
    #{
        <<"call_id">> => raw,
        <<"success">> => raw,
        <<"turn_id">> => raw,
        <<"type">> => raw,
        <<"error">> => raw,
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.input_content_param:InputContentParamInputText">>,
                        <<"openai.types.beta.input_content_param:InputContentParamInputImage">>
                    ]}}
            ]}
    };
fields(<<"openai.types.beta.agent_text_param:AgentTextParam">>) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.beta.text_format_param:TextFormatParamText">>,
                <<"openai.types.beta.text_format_param:TextFormatParamJSONSchema">>
            ]},
        <<"verbosity">> => raw
    };
fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamAutomations">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamComputerUse">>) ->
    #{
        <<"type">> => raw,
        <<"include_screenshots">> => raw
    };
fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamFunction">>) ->
    #{
        <<"async">> => raw,
        <<"description">> => raw,
        <<"name">> => raw,
        <<"parameters">> => raw,
        <<"type">> => raw,
        <<"defer_loading">> => raw
    };
fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamMcp">>) ->
    #{
        <<"server_label">> => raw,
        <<"transport">> =>
            {union, [
                <<"openai.types.beta.mcp_transport_param:McpTransportConfigParamHTTP">>,
                <<"openai.types.beta.mcp_transport_param:McpTransportConfigParamStdio">>
            ]},
        <<"type">> => raw,
        <<"allowed_tools">> => {list, raw},
        <<"connection_origin">> => raw,
        <<"credential_id">> => raw,
        <<"request_metadata">> => raw,
        <<"required">> => raw
    };
fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamProgrammaticToolCalling">>) ->
    #{
        <<"type">> => raw,
        <<"enabled">> => raw
    };
fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamToolSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamWebSearch">>) ->
    #{
        <<"type">> => raw,
        <<"allowed_domains">> => {list, raw},
        <<"context_size">> => raw,
        <<"location">> =>
            <<"openai.types.beta.agent_tool_param:AgentToolConfigParamWebSearchLocation">>,
        <<"mode">> => raw
    };
fields(<<"openai.types.beta.agent_tool_param:AgentToolConfigParamWebSearchLocation">>) ->
    #{
        <<"city">> => raw,
        <<"country">> => raw,
        <<"region">> => raw,
        <<"timezone">> => raw
    };
fields(<<"openai.types.beta.agent_update_params:AgentUpdateParams">>) ->
    #{
        <<"default_environment">> =>
            {union, [
                <<"openai.types.beta.agent_create_params:DefaultEnvironmentAgentEnvironmentParamNone">>,
                <<"openai.types.beta.agent_create_params:DefaultEnvironmentAgentEnvironmentParamOpenAIHosted">>
            ]},
        <<"compaction">> => <<"openai.types.beta.agent_update_params:Compaction">>,
        <<"experimental">> => <<"openai.types.beta.agent_update_params:Experimental">>,
        <<"instructions">> => raw,
        <<"metadata">> => raw,
        <<"model">> => raw,
        <<"multi_agent">> => <<"openai.types.beta.multi_agent_config_param:MultiAgentConfigParam">>,
        <<"name">> => raw,
        <<"reasoning">> => <<"openai.types.beta.agent_reasoning_param:AgentReasoningParam">>,
        <<"service_tier">> => raw,
        <<"text">> => <<"openai.types.beta.agent_text_param:AgentTextParam">>,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamFunction">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamToolSearch">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamProgrammaticToolCalling">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamMcp">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamWebSearch">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamComputerUse">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamAutomations">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamMemory">>,
                    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamHistory">>
                ]}}
    };
fields(<<"openai.types.beta.agent_update_params:Compaction">>) ->
    #{<<"async_">> => raw};
fields(<<"openai.types.beta.agent_update_params:Experimental">>) ->
    #{<<"time_awareness">> => raw};
fields(<<"openai.types.beta.agents.automation_create_params:CreateAutomationParamsOnce">>) ->
    #{
        <<"name">> => raw,
        <<"run_at">> => raw,
        <<"target">> =>
            {union, [
                <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamNewSession">>,
                <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamExistingSession">>
            ]},
        <<"type">> => raw,
        <<"metadata">> => raw
    };
fields(<<"openai.types.beta.agents.automation_create_params:CreateAutomationParamsPeriodic">>) ->
    #{
        <<"expression">> => raw,
        <<"name">> => raw,
        <<"target">> =>
            {union, [
                <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamNewSession">>,
                <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamExistingSession">>
            ]},
        <<"timezone">> => raw,
        <<"type">> => raw,
        <<"metadata">> => raw
    };
fields(<<"openai.types.beta.agents.automation_list_params:AutomationListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw,
        <<"session_id">> => raw
    };
fields(<<"openai.types.beta.agents.automation_target_param:AutomationTargetParamExistingSession">>) ->
    #{
        <<"instructions">> => raw,
        <<"session_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.agents.automation_target_param:AutomationTargetParamNewSession">>) ->
    #{
        <<"environment">> =>
            {union, [
                <<"openai.types.beta.environment_param:EnvironmentParamNone">>,
                <<"openai.types.beta.environment_param:EnvironmentParamOpenAIHosted">>,
                <<"openai.types.beta.environment_param:EnvironmentParamSelfHosted">>
            ]},
        <<"input">> =>
            {list,
                <<"openai.types.beta.agent_session_input_message_param:AgentSessionInputMessageParam">>},
        <<"type">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamNewSessionAgent">>,
        <<"agent_id">> => raw,
        <<"metadata">> => raw,
        <<"vault_ids">> => {list, raw}
    };
fields(<<"openai.types.beta.agents.automation_target_param:AutomationTargetParamNewSessionAgent">>) ->
    #{
        <<"compaction">> =>
            <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamNewSessionAgentCompaction">>,
        <<"experimental">> =>
            <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamNewSessionAgentExperimental">>,
        <<"instructions">> => raw,
        <<"model">> => raw,
        <<"multi_agent">> => <<"openai.types.beta.multi_agent_config_param:MultiAgentConfigParam">>,
        <<"reasoning">> => <<"openai.types.beta.agent_reasoning_param:AgentReasoningParam">>,
        <<"service_tier">> => raw,
        <<"text">> => <<"openai.types.beta.agent_text_param:AgentTextParam">>,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamFunction">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamToolSearch">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamProgrammaticToolCalling">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamMcp">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamWebSearch">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamComputerUse">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamAutomations">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamMemory">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamHistory">>
                ]}}
    };
fields(
    <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamNewSessionAgentCompaction">>
) ->
    #{<<"async_">> => raw};
fields(
    <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamNewSessionAgentExperimental">>
) ->
    #{<<"time_awareness">> => raw};
fields(<<"openai.types.beta.agents.automation_update_params:AutomationUpdateParams">>) ->
    #{
        <<"expression">> => raw,
        <<"metadata">> => raw,
        <<"name">> => raw,
        <<"run_at">> => raw,
        <<"target">> =>
            {union, [
                <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamNewSession">>,
                <<"openai.types.beta.agents.automation_target_param:AutomationTargetParamExistingSession">>
            ]},
        <<"timezone">> => raw
    };
fields(<<"openai.types.beta.agents.automations.invocation_list_params:InvocationListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.environment_create_params:Environment">>) ->
    #{
        <<"type">> => raw,
        <<"capability_directories">> => {list, raw},
        <<"desktop">> =>
            <<"openai.types.beta.agents.environment_create_params:EnvironmentDesktop">>,
        <<"env">> => raw,
        <<"environment_template_id">> => raw,
        <<"files">> =>
            {list,
                {union, [
                    <<"openai.types.beta.hosted_environment_file_param:HostedEnvironmentFileParamFileID">>,
                    <<"openai.types.beta.hosted_environment_file_param:HostedEnvironmentFileParamInline">>
                ]}},
        <<"network">> =>
            <<"openai.types.beta.agents.environment_create_params:EnvironmentNetwork">>,
        <<"packages">> =>
            <<"openai.types.beta.agents.environment_create_params:EnvironmentPackages">>,
        <<"plugins">> => {list, <<"openai.types.beta.hosted_plugin_param:HostedPluginParam">>},
        <<"setup_commands">> =>
            {list, <<"openai.types.beta.setup_command_param:SetupCommandParam">>},
        <<"skills">> =>
            {list,
                {union, [
                    <<"openai.types.beta.hosted_skill_param:HostedSkillParamSkillReference">>,
                    <<"openai.types.beta.hosted_skill_param:HostedSkillParamInline">>
                ]}}
    };
fields(<<"openai.types.beta.agents.environment_create_params:EnvironmentCreateParams">>) ->
    #{
        <<"environment">> => <<"openai.types.beta.agents.environment_create_params:Environment">>,
        <<"vault_ids">> => {list, raw},
        <<"idempotency_key">> => raw
    };
fields(<<"openai.types.beta.agents.environment_create_params:EnvironmentDesktop">>) ->
    #{<<"enabled">> => raw};
fields(<<"openai.types.beta.agents.environment_create_params:EnvironmentNetwork">>) ->
    #{
        <<"access">> => raw,
        <<"allowed_domains">> => {list, raw},
        <<"blocked_domains">> => {list, raw}
    };
fields(<<"openai.types.beta.agents.environment_create_params:EnvironmentPackages">>) ->
    #{
        <<"npm">> => {list, raw},
        <<"python">> => {list, raw},
        <<"system">> => {list, raw}
    };
fields(<<"openai.types.beta.agents.environment_list_params:EnvironmentListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agents.environments.file_create_params:HostedEnvironmentFileParamFileID">>
) ->
    #{
        <<"file_id">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agents.environments.file_create_params:HostedEnvironmentFileParamInline">>
) ->
    #{
        <<"data">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.agents.environments.file_list_params:FileListParams">>) ->
    #{
        <<"limit">> => raw,
        <<"order">> => raw,
        <<"page">> => raw,
        <<"path">> => raw
    };
fields(<<"openai.types.beta.agents.environments.template_create_params:Desktop">>) ->
    #{<<"enabled">> => raw};
fields(<<"openai.types.beta.agents.environments.template_create_params:Network">>) ->
    #{
        <<"access">> => raw,
        <<"allowed_domains">> => {list, raw},
        <<"blocked_domains">> => {list, raw}
    };
fields(<<"openai.types.beta.agents.environments.template_create_params:Packages">>) ->
    #{
        <<"npm">> => {list, raw},
        <<"python">> => {list, raw},
        <<"system">> => {list, raw}
    };
fields(<<"openai.types.beta.agents.environments.template_create_params:TemplateCreateParams">>) ->
    #{
        <<"capability_directories">> => {list, raw},
        <<"desktop">> => <<"openai.types.beta.agents.environments.template_create_params:Desktop">>,
        <<"env">> => raw,
        <<"files">> =>
            {list,
                {union, [
                    <<"openai.types.beta.hosted_environment_file_param:HostedEnvironmentFileParamFileID">>,
                    <<"openai.types.beta.hosted_environment_file_param:HostedEnvironmentFileParamInline">>
                ]}},
        <<"name">> => raw,
        <<"network">> => <<"openai.types.beta.agents.environments.template_create_params:Network">>,
        <<"packages">> =>
            <<"openai.types.beta.agents.environments.template_create_params:Packages">>,
        <<"plugins">> => {list, <<"openai.types.beta.hosted_plugin_param:HostedPluginParam">>},
        <<"setup_commands">> =>
            {list, <<"openai.types.beta.setup_command_param:SetupCommandParam">>},
        <<"skills">> =>
            {list,
                {union, [
                    <<"openai.types.beta.hosted_skill_param:HostedSkillParamSkillReference">>,
                    <<"openai.types.beta.hosted_skill_param:HostedSkillParamInline">>
                ]}}
    };
fields(<<"openai.types.beta.agents.environments.template_list_params:TemplateListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.environments.template_update_params:Desktop">>) ->
    #{<<"enabled">> => raw};
fields(<<"openai.types.beta.agents.environments.template_update_params:Network">>) ->
    #{
        <<"access">> => raw,
        <<"allowed_domains">> => {list, raw},
        <<"blocked_domains">> => {list, raw}
    };
fields(<<"openai.types.beta.agents.environments.template_update_params:Packages">>) ->
    #{
        <<"npm">> => {list, raw},
        <<"python">> => {list, raw},
        <<"system">> => {list, raw}
    };
fields(<<"openai.types.beta.agents.environments.template_update_params:TemplateUpdateParams">>) ->
    #{
        <<"capability_directories">> => {list, raw},
        <<"desktop">> => <<"openai.types.beta.agents.environments.template_update_params:Desktop">>,
        <<"env">> => raw,
        <<"files">> =>
            {list,
                {union, [
                    <<"openai.types.beta.hosted_environment_file_param:HostedEnvironmentFileParamFileID">>,
                    <<"openai.types.beta.hosted_environment_file_param:HostedEnvironmentFileParamInline">>
                ]}},
        <<"name">> => raw,
        <<"network">> => <<"openai.types.beta.agents.environments.template_update_params:Network">>,
        <<"packages">> =>
            <<"openai.types.beta.agents.environments.template_update_params:Packages">>,
        <<"plugins">> => {list, <<"openai.types.beta.hosted_plugin_param:HostedPluginParam">>},
        <<"setup_commands">> =>
            {list, <<"openai.types.beta.setup_command_param:SetupCommandParam">>},
        <<"skills">> =>
            {list,
                {union, [
                    <<"openai.types.beta.hosted_skill_param:HostedSkillParamSkillReference">>,
                    <<"openai.types.beta.hosted_skill_param:HostedSkillParamInline">>
                ]}}
    };
fields(<<"openai.types.beta.agents.session_list_params:SessionListParams">>) ->
    #{
        <<"fleet_id">> => raw,
        <<"after">> => raw,
        <<"agent_id">> => raw,
        <<"limit">> => raw,
        <<"metadata">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.session_update_params:Agent">>) ->
    #{
        <<"model">> => raw,
        <<"reasoning">> => <<"openai.types.beta.agents.session_update_params:AgentReasoning">>,
        <<"service_tier">> => raw,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamFunction">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamToolSearch">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamProgrammaticToolCalling">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamMcp">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamWebSearch">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamComputerUse">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamAutomations">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamMemory">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamHistory">>
                ]}}
    };
fields(<<"openai.types.beta.agents.session_update_params:AgentReasoning">>) ->
    #{<<"effort">> => raw};
fields(<<"openai.types.beta.agents.session_update_params:PromptCacheOptions">>) ->
    #{<<"ttl">> => raw};
fields(<<"openai.types.beta.agents.session_update_params:SessionUpdateParams">>) ->
    #{
        <<"access_programs">> =>
            <<"openai.types.beta.agents.session_update_params:AccessPrograms">>,
        <<"expires_after">> =>
            <<"openai.types.beta.agent_session_expiration_param:AgentSessionExpirationParam">>,
        <<"vault_ids">> => {list, raw},
        <<"agent">> => <<"openai.types.beta.agents.session_update_params:Agent">>,
        <<"metadata">> => raw,
        <<"prompt_cache_options">> =>
            <<"openai.types.beta.agents.session_update_params:PromptCacheOptions">>,
        <<"review">> => raw,
        <<"spend_control">> => <<"openai.types.beta.agents.session_update_params:SpendControl">>
    };
fields(<<"openai.types.beta.agents.session_update_params:SpendControl">>) ->
    #{<<"limit">> => raw};
fields(<<"openai.types.beta.agents.sessions.artifact_list_params:ArtifactListParams">>) ->
    #{
        <<"after">> => raw,
        <<"environment_id">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.sessions.event_create_params:EventCreateParams">>) ->
    #{
        <<"events">> =>
            {list,
                {union, [
                    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputSetOutcome">>,
                    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputClearOutcome">>,
                    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputMcpApprovalRequestResult">>,
                    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputComputerUseApprovalRequestResult">>,
                    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputMessage">>,
                    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputCancel">>,
                    <<"openai.types.beta.agent_session_input_param:SessionInputParamAgentSessionInputToolResult">>
                ]}},
        <<"idempotency_key">> => raw
    };
fields(<<"openai.types.beta.agents.sessions.event_stream_params:EventStreamParams">>) ->
    #{<<"include_obfuscation">> => raw};
fields(<<"openai.types.beta.agents.sessions.item_list_params:ItemListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.sessions.subagent_list_params:SubagentListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.sessions.subagents.item_list_params:ItemListParams">>) ->
    #{
        <<"session_id">> => raw,
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.sessions.subagents.turn_list_params:TurnListParams">>) ->
    #{
        <<"session_id">> => raw,
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.sessions.subagents.turns.item_list_params:ItemListParams">>) ->
    #{
        <<"session_id">> => raw,
        <<"subagent_id">> => raw,
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.sessions.trace_list_params:TraceListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.sessions.turn_list_params:TurnListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.sessions.turns.item_list_params:ItemListParams">>) ->
    #{
        <<"session_id">> => raw,
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.agents.vault_create_params:VaultCreateParams">>) ->
    #{
        <<"metadata">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.beta.agents.vault_list_params:VaultListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"metadata">> => raw,
        <<"order">> => raw,
        <<"status">> => {union, [raw, {list, raw}]}
    };
fields(<<"openai.types.beta.agents.vault_update_params:VaultUpdateParams">>) ->
    #{
        <<"metadata">> => raw,
        <<"name">> => raw
    };
fields(
    <<"openai.types.beta.agents.vaults.credential_auth_create_param:CreateVaultCredentialAuthParamEnvironmentVariable">>
) ->
    #{
        <<"networking">> =>
            {union, [
                <<"openai.types.beta.agents.vaults.credential_networking_param:VaultCredentialNetworkingParamUnrestricted">>,
                <<"openai.types.beta.agents.vaults.credential_networking_param:VaultCredentialNetworkingParamLimited">>
            ]},
        <<"secret_name">> => raw,
        <<"secret_value">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agents.vaults.credential_auth_create_param:CreateVaultCredentialAuthParamMcpOauth">>
) ->
    #{
        <<"access_token">> => raw,
        <<"mcp_server_url">> => raw,
        <<"type">> => raw,
        <<"expires_at">> => raw,
        <<"refresh">> =>
            <<"openai.types.beta.agents.vaults.credential_auth_create_param:CreateVaultCredentialAuthParamMcpOauthRefresh">>
    };
fields(
    <<"openai.types.beta.agents.vaults.credential_auth_create_param:CreateVaultCredentialAuthParamMcpOauthRefresh">>
) ->
    #{
        <<"client_id">> => raw,
        <<"refresh_token">> => raw,
        <<"token_endpoint">> => raw,
        <<"token_endpoint_auth">> =>
            {union, [
                <<"openai.types.beta.agents.vaults.mcp_oauth_token_endpoint_auth_create_param:CreateMcpOauthTokenEndpointAuthParamNone">>,
                <<"openai.types.beta.agents.vaults.mcp_oauth_token_endpoint_auth_create_param:CreateMcpOauthTokenEndpointAuthParamClientSecretBasic">>,
                <<"openai.types.beta.agents.vaults.mcp_oauth_token_endpoint_auth_create_param:CreateMcpOauthTokenEndpointAuthParamClientSecretPost">>
            ]},
        <<"resource">> => raw,
        <<"scope">> => raw
    };
fields(
    <<"openai.types.beta.agents.vaults.credential_auth_create_param:CreateVaultCredentialAuthParamStaticBearer">>
) ->
    #{
        <<"token">> => raw,
        <<"mcp_server_url">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agents.vaults.credential_auth_rotate_param:RotateVaultCredentialAuthParamEnvironmentVariable">>
) ->
    #{
        <<"secret_value">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agents.vaults.credential_auth_rotate_param:RotateVaultCredentialAuthParamMcpOauth">>
) ->
    #{
        <<"type">> => raw,
        <<"access_token">> => raw,
        <<"expires_at">> => raw,
        <<"refresh">> =>
            <<"openai.types.beta.agents.vaults.credential_auth_rotate_param:RotateVaultCredentialAuthParamMcpOauthRefresh">>
    };
fields(
    <<"openai.types.beta.agents.vaults.credential_auth_rotate_param:RotateVaultCredentialAuthParamMcpOauthRefresh">>
) ->
    #{
        <<"refresh_token">> => raw,
        <<"scope">> => raw,
        <<"token_endpoint_auth">> =>
            {union, [
                <<"openai.types.beta.agents.vaults.mcp_oauth_token_endpoint_auth_rotate_param:RotateMcpOauthTokenEndpointAuthParamClientSecretBasic">>,
                <<"openai.types.beta.agents.vaults.mcp_oauth_token_endpoint_auth_rotate_param:RotateMcpOauthTokenEndpointAuthParamClientSecretPost">>
            ]}
    };
fields(
    <<"openai.types.beta.agents.vaults.credential_auth_rotate_param:RotateVaultCredentialAuthParamStaticBearer">>
) ->
    #{
        <<"token">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.agents.vaults.credential_create_params:CredentialCreateParams">>) ->
    #{
        <<"auth">> =>
            {union, [
                <<"openai.types.beta.agents.vaults.credential_auth_create_param:CreateVaultCredentialAuthParamMcpOauth">>,
                <<"openai.types.beta.agents.vaults.credential_auth_create_param:CreateVaultCredentialAuthParamStaticBearer">>,
                <<"openai.types.beta.agents.vaults.credential_auth_create_param:CreateVaultCredentialAuthParamEnvironmentVariable">>
            ]},
        <<"name">> => raw,
        <<"metadata">> => raw
    };
fields(<<"openai.types.beta.agents.vaults.credential_list_params:CredentialListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw,
        <<"metadata">> => raw,
        <<"order">> => raw,
        <<"status">> => {union, [raw, {list, raw}]}
    };
fields(
    <<"openai.types.beta.agents.vaults.credential_networking_param:VaultCredentialNetworkingParamLimited">>
) ->
    #{
        <<"allowed_hosts">> => {list, raw},
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agents.vaults.credential_networking_param:VaultCredentialNetworkingParamUnrestricted">>
) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.agents.vaults.credential_update_params:CredentialUpdateParams">>) ->
    #{
        <<"vault_id">> => raw,
        <<"auth">> =>
            {union, [
                <<"openai.types.beta.agents.vaults.credential_auth_rotate_param:RotateVaultCredentialAuthParamMcpOauth">>,
                <<"openai.types.beta.agents.vaults.credential_auth_rotate_param:RotateVaultCredentialAuthParamStaticBearer">>,
                <<"openai.types.beta.agents.vaults.credential_auth_rotate_param:RotateVaultCredentialAuthParamEnvironmentVariable">>
            ]},
        <<"metadata">> => raw
    };
fields(
    <<"openai.types.beta.agents.vaults.mcp_oauth_token_endpoint_auth_create_param:CreateMcpOauthTokenEndpointAuthParamClientSecretBasic">>
) ->
    #{
        <<"client_secret">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agents.vaults.mcp_oauth_token_endpoint_auth_create_param:CreateMcpOauthTokenEndpointAuthParamClientSecretPost">>
) ->
    #{
        <<"client_secret">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.agents.vaults.mcp_oauth_token_endpoint_auth_create_param:CreateMcpOauthTokenEndpointAuthParamNone">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.beta.agents.vaults.mcp_oauth_token_endpoint_auth_rotate_param:RotateMcpOauthTokenEndpointAuthParamClientSecretBasic">>
) ->
    #{
        <<"type">> => raw,
        <<"client_secret">> => raw
    };
fields(
    <<"openai.types.beta.agents.vaults.mcp_oauth_token_endpoint_auth_rotate_param:RotateMcpOauthTokenEndpointAuthParamClientSecretPost">>
) ->
    #{
        <<"type">> => raw,
        <<"client_secret">> => raw
    };
fields(<<"openai.types.beta.beta_apply_patch_tool_param:BetaApplyPatchToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_computer_action_list_param:Click">>) ->
    #{
        <<"button">> => raw,
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_computer_action_list_param:DoubleClick">>) ->
    #{
        <<"keys">> => {list, raw},
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw
    };
fields(<<"openai.types.beta.beta_computer_action_list_param:Drag">>) ->
    #{
        <<"path">> => {list, <<"openai.types.beta.beta_computer_action_list_param:DragPath">>},
        <<"type">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_computer_action_list_param:DragPath">>) ->
    #{
        <<"x">> => raw,
        <<"y">> => raw
    };
fields(<<"openai.types.beta.beta_computer_action_list_param:Keypress">>) ->
    #{
        <<"keys">> => {list, raw},
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_computer_action_list_param:Move">>) ->
    #{
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_computer_action_list_param:Screenshot">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_computer_action_list_param:Scroll">>) ->
    #{
        <<"scroll_x">> => raw,
        <<"scroll_y">> => raw,
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_computer_action_list_param:Type">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_computer_action_list_param:Wait">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_computer_action_param:Click">>) ->
    #{
        <<"button">> => raw,
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_computer_action_param:DoubleClick">>) ->
    #{
        <<"keys">> => {list, raw},
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw
    };
fields(<<"openai.types.beta.beta_computer_action_param:Drag">>) ->
    #{
        <<"path">> => {list, <<"openai.types.beta.beta_computer_action_param:DragPath">>},
        <<"type">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_computer_action_param:DragPath">>) ->
    #{
        <<"x">> => raw,
        <<"y">> => raw
    };
fields(<<"openai.types.beta.beta_computer_action_param:Keypress">>) ->
    #{
        <<"keys">> => {list, raw},
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_computer_action_param:Move">>) ->
    #{
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_computer_action_param:Screenshot">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_computer_action_param:Scroll">>) ->
    #{
        <<"scroll_x">> => raw,
        <<"scroll_y">> => raw,
        <<"type">> => raw,
        <<"x">> => raw,
        <<"y">> => raw,
        <<"keys">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_computer_action_param:Type">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_computer_action_param:Wait">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_computer_tool_param:BetaComputerToolParam">>) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.beta.beta_computer_use_preview_tool_param:BetaComputerUsePreviewToolParam">>
) ->
    #{
        <<"display_height">> => raw,
        <<"display_width">> => raw,
        <<"environment">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_container_auto_param:BetaContainerAutoParam">>) ->
    #{
        <<"type">> => raw,
        <<"file_ids">> => {list, raw},
        <<"memory_limit">> => raw,
        <<"network_policy">> =>
            {union, [
                <<"openai.types.beta.beta_container_network_policy_disabled_param:BetaContainerNetworkPolicyDisabledParam">>,
                <<"openai.types.beta.beta_container_network_policy_allowlist_param:BetaContainerNetworkPolicyAllowlistParam">>
            ]},
        <<"skills">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_skill_reference_param:BetaSkillReferenceParam">>,
                    <<"openai.types.beta.beta_inline_skill_param:BetaInlineSkillParam">>
                ]}}
    };
fields(
    <<"openai.types.beta.beta_container_network_policy_allowlist_param:BetaContainerNetworkPolicyAllowlistParam">>
) ->
    #{
        <<"allowed_domains">> => {list, raw},
        <<"type">> => raw,
        <<"domain_secrets">> =>
            {list,
                <<"openai.types.beta.beta_container_network_policy_domain_secret_param:BetaContainerNetworkPolicyDomainSecretParam">>}
    };
fields(
    <<"openai.types.beta.beta_container_network_policy_disabled_param:BetaContainerNetworkPolicyDisabledParam">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.beta.beta_container_network_policy_domain_secret_param:BetaContainerNetworkPolicyDomainSecretParam">>
) ->
    #{
        <<"domain">> => raw,
        <<"name">> => raw,
        <<"value">> => raw
    };
fields(<<"openai.types.beta.beta_container_reference_param:BetaContainerReferenceParam">>) ->
    #{
        <<"container_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_custom_tool_param:BetaCustomToolParam">>) ->
    #{
        <<"async">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"defer_loading">> => raw,
        <<"description">> => raw,
        <<"format">> =>
            {union, [
                <<"openai.types.beta.beta_custom_tool_param:FormatText">>,
                <<"openai.types.beta.beta_custom_tool_param:FormatGrammar">>
            ]}
    };
fields(<<"openai.types.beta.beta_custom_tool_param:FormatGrammar">>) ->
    #{
        <<"definition">> => raw,
        <<"syntax">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_custom_tool_param:FormatText">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_easy_input_message_param:BetaEasyInputMessageParam">>) ->
    #{
        <<"content">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.beta_response_input_text_param:BetaResponseInputTextParam">>,
                        <<"openai.types.beta.beta_response_input_image_param:BetaResponseInputImageParam">>,
                        <<"openai.types.beta.beta_response_input_file_param:BetaResponseInputFileParam">>
                    ]}}
            ]},
        <<"role">> => raw,
        <<"phase">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_file_search_tool_param:BetaFileSearchToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"vector_store_ids">> => {list, raw},
        <<"filters">> =>
            {union, [
                <<"openai.types.beta.beta_file_search_tool_param:FiltersComparisonFilter">>,
                <<"openai.types.beta.beta_file_search_tool_param:FiltersCompoundFilter">>
            ]},
        <<"max_num_results">> => raw,
        <<"ranking_options">> => <<"openai.types.beta.beta_file_search_tool_param:RankingOptions">>
    };
fields(<<"openai.types.beta.beta_file_search_tool_param:FiltersComparisonFilter">>) ->
    #{
        <<"key">> => raw,
        <<"type">> => raw,
        <<"value">> => {union, [raw, {list, raw}]}
    };
fields(<<"openai.types.beta.beta_file_search_tool_param:FiltersCompoundFilter">>) ->
    #{
        <<"filters">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_file_search_tool_param:FiltersCompoundFilterFilterComparisonFilter">>,
                    raw
                ]}},
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.beta_file_search_tool_param:FiltersCompoundFilterFilterComparisonFilter">>
) ->
    #{
        <<"key">> => raw,
        <<"type">> => raw,
        <<"value">> => {union, [raw, {list, raw}]}
    };
fields(<<"openai.types.beta.beta_file_search_tool_param:RankingOptions">>) ->
    #{
        <<"hybrid_search">> =>
            <<"openai.types.beta.beta_file_search_tool_param:RankingOptionsHybridSearch">>,
        <<"ranker">> => raw,
        <<"score_threshold">> => raw
    };
fields(<<"openai.types.beta.beta_file_search_tool_param:RankingOptionsHybridSearch">>) ->
    #{
        <<"embedding_weight">> => raw,
        <<"text_weight">> => raw
    };
fields(<<"openai.types.beta.beta_function_shell_tool_param:BetaFunctionShellToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"environment">> =>
            {union, [
                <<"openai.types.beta.beta_container_auto_param:BetaContainerAutoParam">>,
                <<"openai.types.beta.beta_local_environment_param:BetaLocalEnvironmentParam">>,
                <<"openai.types.beta.beta_container_reference_param:BetaContainerReferenceParam">>
            ]}
    };
fields(<<"openai.types.beta.beta_function_tool_param:BetaFunctionToolParam">>) ->
    #{
        <<"async">> => raw,
        <<"name">> => raw,
        <<"parameters">> => raw,
        <<"strict">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"defer_loading">> => raw,
        <<"description">> => raw,
        <<"output_schema">> => raw
    };
fields(<<"openai.types.beta.beta_inline_skill_param:BetaInlineSkillParam">>) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"source">> =>
            <<"openai.types.beta.beta_inline_skill_source_param:BetaInlineSkillSourceParam">>,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_inline_skill_source_param:BetaInlineSkillSourceParam">>) ->
    #{
        <<"data">> => raw,
        <<"media_type">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_local_environment_param:BetaLocalEnvironmentParam">>) ->
    #{
        <<"type">> => raw,
        <<"skills">> => {list, <<"openai.types.beta.beta_local_skill_param:BetaLocalSkillParam">>}
    };
fields(<<"openai.types.beta.beta_local_skill_param:BetaLocalSkillParam">>) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"path">> => raw
    };
fields(<<"openai.types.beta.beta_mcp_tool_call_error_param:HTTPError">>) ->
    #{
        <<"code">> => raw,
        <<"message">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_mcp_tool_call_error_param:McpProtocolError">>) ->
    #{
        <<"code">> => raw,
        <<"message">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_mcp_tool_call_error_param:McpToolExecutionError">>) ->
    #{
        <<"content">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_namespace_tool_param:BetaNamespaceToolParam">>) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_namespace_tool_param:ToolFunction">>,
                    <<"openai.types.beta.beta_custom_tool_param:BetaCustomToolParam">>
                ]}},
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_namespace_tool_param:ToolFunction">>) ->
    #{
        <<"async">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"defer_loading">> => raw,
        <<"description">> => raw,
        <<"output_schema">> => raw,
        <<"parameters">> => raw,
        <<"strict">> => raw
    };
fields(<<"openai.types.beta.beta_response_code_interpreter_tool_call_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_code_interpreter_tool_call_param:BetaResponseCodeInterpreterToolCallParam">>
) ->
    #{
        <<"id">> => raw,
        <<"code">> => raw,
        <<"container_id">> => raw,
        <<"outputs">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_response_code_interpreter_tool_call_param:OutputLogs">>,
                    <<"openai.types.beta.beta_response_code_interpreter_tool_call_param:OutputImage">>
                ]}},
        <<"status">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_code_interpreter_tool_call_param:Agent">>
    };
fields(<<"openai.types.beta.beta_response_code_interpreter_tool_call_param:OutputImage">>) ->
    #{
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.beta.beta_response_code_interpreter_tool_call_param:OutputLogs">>) ->
    #{
        <<"logs">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_compaction_item_param_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_compaction_item_param_param:BetaResponseCompactionItemParamParam">>
) ->
    #{
        <<"encrypted_content">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_compaction_item_param_param:Agent">>
    };
fields(
    <<"openai.types.beta.beta_response_computer_tool_call_output_screenshot_param:BetaResponseComputerToolCallOutputScreenshotParam">>
) ->
    #{
        <<"type">> => raw,
        <<"file_id">> => raw,
        <<"image_url">> => raw
    };
fields(<<"openai.types.beta.beta_response_computer_tool_call_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_computer_tool_call_param:BetaResponseComputerToolCallParam">>
) ->
    #{
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"pending_safety_checks">> =>
            {list,
                <<"openai.types.beta.beta_response_computer_tool_call_param:PendingSafetyCheck">>},
        <<"status">> => raw,
        <<"type">> => raw,
        <<"action">> =>
            {union, [
                <<"openai.types.beta.beta_computer_action_param:Click">>,
                <<"openai.types.beta.beta_computer_action_param:DoubleClick">>,
                <<"openai.types.beta.beta_computer_action_param:Drag">>,
                <<"openai.types.beta.beta_computer_action_param:Keypress">>,
                <<"openai.types.beta.beta_computer_action_param:Move">>,
                <<"openai.types.beta.beta_computer_action_param:Screenshot">>,
                <<"openai.types.beta.beta_computer_action_param:Scroll">>,
                <<"openai.types.beta.beta_computer_action_param:Type">>,
                <<"openai.types.beta.beta_computer_action_param:Wait">>
            ]},
        <<"actions">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_computer_action_list_param:Click">>,
                    <<"openai.types.beta.beta_computer_action_list_param:DoubleClick">>,
                    <<"openai.types.beta.beta_computer_action_list_param:Drag">>,
                    <<"openai.types.beta.beta_computer_action_list_param:Keypress">>,
                    <<"openai.types.beta.beta_computer_action_list_param:Move">>,
                    <<"openai.types.beta.beta_computer_action_list_param:Screenshot">>,
                    <<"openai.types.beta.beta_computer_action_list_param:Scroll">>,
                    <<"openai.types.beta.beta_computer_action_list_param:Type">>,
                    <<"openai.types.beta.beta_computer_action_list_param:Wait">>
                ]}},
        <<"agent">> => <<"openai.types.beta.beta_response_computer_tool_call_param:Agent">>
    };
fields(<<"openai.types.beta.beta_response_computer_tool_call_param:PendingSafetyCheck">>) ->
    #{
        <<"id">> => raw,
        <<"code">> => raw,
        <<"message">> => raw
    };
fields(<<"openai.types.beta.beta_response_configuration_update_item_param_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_configuration_update_item_param_param:BetaResponseConfigurationUpdateItemParamParam">>
) ->
    #{
        <<"type">> => raw,
        <<"tools">> =>
            {union, [
                <<"openai.types.beta.beta_replace_tool_update_param:BetaReplaceToolUpdateParam">>,
                <<"openai.types.beta.beta_incremental_tool_update_param:BetaIncrementalToolUpdateParam">>
            ]},
        <<"id">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_configuration_update_item_param_param:Agent">>,
        <<"reasoning">> =>
            <<"openai.types.beta.beta_response_configuration_update_item_param_param:Reasoning">>,
        <<"text">> =>
            <<"openai.types.beta.beta_response_configuration_update_item_param_param:Text">>
    };
fields(<<"openai.types.beta.beta_response_configuration_update_item_param_param:Reasoning">>) ->
    #{
        <<"effort">> => raw,
        <<"experimental">> => <<"openai.types.shared_params.reasoning:Experimental">>
    };
fields(<<"openai.types.beta.beta_response_configuration_update_item_param_param:Text">>) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.beta.beta_response_configuration_update_item_param_param:TextFormatText">>,
                <<"openai.types.beta.beta_response_format_text_json_schema_config_param:BetaResponseFormatTextJSONSchemaConfigParam">>
            ]}
    };
fields(<<"openai.types.beta.beta_response_configuration_update_item_param_param:TextFormatText">>) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.beta.beta_response_conversation_param_param:BetaResponseConversationParamParam">>
) ->
    #{<<"id">> => raw};
fields(<<"openai.types.beta.beta_response_custom_tool_call_output_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_custom_tool_call_output_param:BetaResponseCustomToolCallOutputParam">>
) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.beta_response_input_text_param:BetaResponseInputTextParam">>,
                        <<"openai.types.beta.beta_response_input_image_param:BetaResponseInputImageParam">>,
                        <<"openai.types.beta.beta_response_input_file_param:BetaResponseInputFileParam">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_custom_tool_call_output_param:Agent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_custom_tool_call_output_param:CallerDirect">>,
                <<"openai.types.beta.beta_response_custom_tool_call_output_param:CallerProgram">>
            ]}
    };
fields(<<"openai.types.beta.beta_response_custom_tool_call_output_param:CallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_custom_tool_call_output_param:CallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_custom_tool_call_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_custom_tool_call_param:BetaResponseCustomToolCallParam">>
) ->
    #{
        <<"async">> => raw,
        <<"call_id">> => raw,
        <<"input">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_custom_tool_call_param:Agent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_custom_tool_call_param:CallerDirect">>,
                <<"openai.types.beta.beta_response_custom_tool_call_param:CallerProgram">>
            ]},
        <<"namespace">> => raw
    };
fields(<<"openai.types.beta.beta_response_custom_tool_call_param:CallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_custom_tool_call_param:CallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_file_search_tool_call_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_file_search_tool_call_param:BetaResponseFileSearchToolCallParam">>
) ->
    #{
        <<"id">> => raw,
        <<"queries">> => {list, raw},
        <<"status">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_file_search_tool_call_param:Agent">>,
        <<"results">> =>
            {list, <<"openai.types.beta.beta_response_file_search_tool_call_param:Result">>}
    };
fields(<<"openai.types.beta.beta_response_file_search_tool_call_param:Result">>) ->
    #{
        <<"attributes">> => raw,
        <<"file_id">> => raw,
        <<"filename">> => raw,
        <<"score">> => raw,
        <<"text">> => raw
    };
fields(<<"openai.types.beta.beta_response_format_text_config_param:JSONObject">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_format_text_config_param:Text">>) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.beta.beta_response_format_text_json_schema_config_param:BetaResponseFormatTextJSONSchemaConfigParam">>
) ->
    #{
        <<"name">> => raw,
        <<"schema">> => raw,
        <<"type">> => raw,
        <<"description">> => raw,
        <<"strict">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_function_shell_call_output_content_param:BetaResponseFunctionShellCallOutputContentParam">>
) ->
    #{
        <<"outcome">> =>
            {union, [
                <<"openai.types.beta.beta_response_function_shell_call_output_content_param:OutcomeTimeout">>,
                <<"openai.types.beta.beta_response_function_shell_call_output_content_param:OutcomeExit">>
            ]},
        <<"stderr">> => raw,
        <<"stdout">> => raw
    };
fields(<<"openai.types.beta.beta_response_function_shell_call_output_content_param:OutcomeExit">>) ->
    #{
        <<"exit_code">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_function_shell_call_output_content_param:OutcomeTimeout">>
) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_function_tool_call_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_function_tool_call_param:BetaResponseFunctionToolCallParam">>
) ->
    #{
        <<"async">> => raw,
        <<"arguments">> => raw,
        <<"call_id">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_function_tool_call_param:Agent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_function_tool_call_param:CallerDirect">>,
                <<"openai.types.beta.beta_response_function_tool_call_param:CallerProgram">>
            ]},
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_function_tool_call_param:CallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_function_tool_call_param:CallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_function_web_search_param:ActionFindInPage">>) ->
    #{
        <<"pattern">> => raw,
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.beta.beta_response_function_web_search_param:ActionOpenPage">>) ->
    #{
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.beta.beta_response_function_web_search_param:ActionSearch">>) ->
    #{
        <<"type">> => raw,
        <<"queries">> => {list, raw},
        <<"query">> => raw,
        <<"sources">> =>
            {list,
                <<"openai.types.beta.beta_response_function_web_search_param:ActionSearchSource">>}
    };
fields(<<"openai.types.beta.beta_response_function_web_search_param:ActionSearchSource">>) ->
    #{
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.beta.beta_response_function_web_search_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_function_web_search_param:BetaResponseFunctionWebSearchParam">>
) ->
    #{
        <<"id">> => raw,
        <<"results">> =>
            {list,
                {union, [
                    <<"openai.types.responses.response_function_web_search_param:ResultText">>,
                    <<"openai.types.responses.response_function_web_search_param:ResultImage">>
                ]}},
        <<"action">> =>
            {union, [
                <<"openai.types.beta.beta_response_function_web_search_param:ActionSearch">>,
                <<"openai.types.beta.beta_response_function_web_search_param:ActionOpenPage">>,
                <<"openai.types.beta.beta_response_function_web_search_param:ActionFindInPage">>
            ]},
        <<"status">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_function_web_search_param:Agent">>
    };
fields(
    <<"openai.types.beta.beta_response_input_file_content_param:BetaResponseInputFileContentParam">>
) ->
    #{
        <<"type">> => raw,
        <<"detail">> => raw,
        <<"file_data">> => raw,
        <<"file_id">> => raw,
        <<"file_url">> => raw,
        <<"filename">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.beta.beta_response_input_file_content_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.beta.beta_response_input_file_content_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_file_param:BetaResponseInputFileParam">>) ->
    #{
        <<"type">> => raw,
        <<"detail">> => raw,
        <<"file_data">> => raw,
        <<"file_id">> => raw,
        <<"file_url">> => raw,
        <<"filename">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.beta.beta_response_input_file_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.beta.beta_response_input_file_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_input_image_content_param:BetaResponseInputImageContentParam">>
) ->
    #{
        <<"type">> => raw,
        <<"detail">> => raw,
        <<"file_id">> => raw,
        <<"image_url">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.beta.beta_response_input_image_content_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.beta.beta_response_input_image_content_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_image_param:BetaResponseInputImageParam">>) ->
    #{
        <<"detail">> => raw,
        <<"type">> => raw,
        <<"file_id">> => raw,
        <<"image_url">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.beta.beta_response_input_image_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.beta.beta_response_input_image_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:AdditionalTools">>) ->
    #{
        <<"role">> => raw,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_function_tool_param:BetaFunctionToolParam">>,
                    <<"openai.types.beta.beta_file_search_tool_param:BetaFileSearchToolParam">>,
                    <<"openai.types.beta.beta_computer_tool_param:BetaComputerToolParam">>,
                    <<"openai.types.beta.beta_computer_use_preview_tool_param:BetaComputerUsePreviewToolParam">>,
                    <<"openai.types.beta.beta_web_search_tool_param:BetaWebSearchToolParam">>,
                    <<"openai.types.beta.beta_tool_param:Mcp">>,
                    <<"openai.types.beta.beta_tool_param:CodeInterpreter">>,
                    <<"openai.types.beta.beta_tool_param:ProgrammaticToolCalling">>,
                    <<"openai.types.beta.beta_tool_param:ImageGeneration">>,
                    <<"openai.types.beta.beta_tool_param:LocalShell">>,
                    <<"openai.types.beta.beta_function_shell_tool_param:BetaFunctionShellToolParam">>,
                    <<"openai.types.beta.beta_custom_tool_param:BetaCustomToolParam">>,
                    <<"openai.types.beta.beta_namespace_tool_param:BetaNamespaceToolParam">>,
                    <<"openai.types.beta.beta_tool_search_tool_param:BetaToolSearchToolParam">>,
                    <<"openai.types.beta.beta_web_search_preview_tool_param:BetaWebSearchPreviewToolParam">>,
                    <<"openai.types.beta.beta_apply_patch_tool_param:BetaApplyPatchToolParam">>
                ]}},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:AdditionalToolsAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_item_param:AdditionalToolsAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:AgentMessage">>) ->
    #{
        <<"author">> => raw,
        <<"content">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_response_input_text_content_param:BetaResponseInputTextContentParam">>,
                    <<"openai.types.beta.beta_response_input_image_content_param:BetaResponseInputImageContentParam">>,
                    <<"openai.types.beta.beta_response_input_item_param:AgentMessageContentEncryptedContent">>
                ]}},
        <<"recipient">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:AgentMessageAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_item_param:AgentMessageAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:AgentMessageContentEncryptedContent">>) ->
    #{
        <<"encrypted_content">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCall">>) ->
    #{
        <<"call_id">> => raw,
        <<"operation">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOperationCreateFile">>,
                <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOperationDeleteFile">>,
                <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOperationUpdateFile">>
            ]},
        <<"status">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallAgent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallCallerDirect">>,
                <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallCallerProgram">>
            ]}
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOperationCreateFile">>) ->
    #{
        <<"diff">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOperationDeleteFile">>) ->
    #{
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOperationUpdateFile">>) ->
    #{
        <<"diff">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOutputAgent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOutputCallerDirect">>,
                <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOutputCallerProgram">>
            ]},
        <<"output">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:CompactionTrigger">>) ->
    #{
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:CompactionTriggerAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_item_param:CompactionTriggerAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ComputerCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            <<"openai.types.beta.beta_response_computer_tool_call_output_screenshot_param:BetaResponseComputerToolCallOutputScreenshotParam">>,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"acknowledged_safety_checks">> =>
            {list,
                <<"openai.types.beta.beta_response_input_item_param:ComputerCallOutputAcknowledgedSafetyCheck">>},
        <<"agent">> =>
            <<"openai.types.beta.beta_response_input_item_param:ComputerCallOutputAgent">>,
        <<"status">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_input_item_param:ComputerCallOutputAcknowledgedSafetyCheck">>
) ->
    #{
        <<"id">> => raw,
        <<"code">> => raw,
        <<"message">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ComputerCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:FunctionCallOutput">>) ->
    #{
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.beta_response_input_text_content_param:BetaResponseInputTextContentParam">>,
                        <<"openai.types.beta.beta_response_input_image_content_param:BetaResponseInputImageContentParam">>,
                        <<"openai.types.beta.beta_response_input_file_content_param:BetaResponseInputFileContentParam">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_input_item_param:FunctionCallOutputAgent">>,
        <<"call_id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_item_param:FunctionCallOutputCallerDirect">>,
                <<"openai.types.beta.beta_response_input_item_param:FunctionCallOutputCallerProgram">>
            ]},
        <<"name">> => raw,
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:FunctionCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:FunctionCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:FunctionCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ImageGenerationCall">>) ->
    #{
        <<"id">> => raw,
        <<"result">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"action">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_input_item_param:ImageGenerationCallAgent">>,
        <<"background">> => raw,
        <<"error">> =>
            <<"openai.types.beta.beta_response_input_item_param:ImageGenerationCallError">>,
        <<"output_format">> => raw,
        <<"quality">> => raw,
        <<"revised_prompt">> => raw,
        <<"size">> => raw,
        <<"svg_usage">> =>
            <<"openai.types.beta.beta_response_input_item_param:ImageGenerationCallSvgUsage">>
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ImageGenerationCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ImageGenerationCallError">>) ->
    #{
        <<"code">> => raw,
        <<"message">> => raw,
        <<"param">> => raw,
        <<"type">> => raw,
        <<"moderation_details">> =>
            <<"openai.types.beta.beta_response_input_item_param:ImageGenerationCallErrorModerationDetails">>
    };
fields(
    <<"openai.types.beta.beta_response_input_item_param:ImageGenerationCallErrorModerationDetails">>
) ->
    #{
        <<"categories">> => {list, raw},
        <<"moderation_stage">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ImageGenerationCallSvgUsage">>) ->
    #{
        <<"input_tokens">> => raw,
        <<"model">> => raw,
        <<"output_tokens">> => raw,
        <<"reasoning_tokens">> => raw,
        <<"total_tokens">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ItemReference">>) ->
    #{
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:ItemReferenceAgent">>,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ItemReferenceAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:LocalShellCall">>) ->
    #{
        <<"id">> => raw,
        <<"action">> => <<"openai.types.beta.beta_response_input_item_param:LocalShellCallAction">>,
        <<"call_id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:LocalShellCallAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_item_param:LocalShellCallAction">>) ->
    #{
        <<"command">> => {list, raw},
        <<"env">> => raw,
        <<"type">> => raw,
        <<"timeout_ms">> => raw,
        <<"user">> => raw,
        <<"working_directory">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:LocalShellCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:LocalShellCallOutput">>) ->
    #{
        <<"id">> => raw,
        <<"output">> => raw,
        <<"type">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_input_item_param:LocalShellCallOutputAgent">>,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:LocalShellCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:McpApprovalRequest">>) ->
    #{
        <<"id">> => raw,
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_input_item_param:McpApprovalRequestAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_item_param:McpApprovalRequestAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:McpApprovalResponse">>) ->
    #{
        <<"approval_request_id">> => raw,
        <<"approve">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_input_item_param:McpApprovalResponseAgent">>,
        <<"reason">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:McpApprovalResponseAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:McpCall">>) ->
    #{
        <<"id">> => raw,
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:McpCallAgent">>,
        <<"approval_request_id">> => raw,
        <<"error">> =>
            {union, [
                <<"openai.types.beta.beta_mcp_tool_call_error_param:McpProtocolError">>,
                <<"openai.types.beta.beta_mcp_tool_call_error_param:McpToolExecutionError">>,
                <<"openai.types.beta.beta_mcp_tool_call_error_param:HTTPError">>
            ]},
        <<"output">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:McpCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:McpListTools">>) ->
    #{
        <<"id">> => raw,
        <<"server_label">> => raw,
        <<"tools">> =>
            {list, <<"openai.types.beta.beta_response_input_item_param:McpListToolsTool">>},
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:McpListToolsAgent">>,
        <<"error">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:McpListToolsAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:McpListToolsTool">>) ->
    #{
        <<"input_schema">> => raw,
        <<"name">> => raw,
        <<"annotations">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:Message">>) ->
    #{
        <<"content">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_response_input_text_param:BetaResponseInputTextParam">>,
                    <<"openai.types.beta.beta_response_input_image_param:BetaResponseInputImageParam">>,
                    <<"openai.types.beta.beta_response_input_file_param:BetaResponseInputFileParam">>
                ]}},
        <<"role">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:MessageAgent">>,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:MessageAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:MultiAgentCall">>) ->
    #{
        <<"action">> => raw,
        <<"arguments">> => raw,
        <<"call_id">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_item_param:MultiAgentCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutput">>) ->
    #{
        <<"action">> => raw,
        <<"call_id">> => raw,
        <<"output">> =>
            {list,
                <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutputOutput">>},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutputAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutputOutput">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw,
        <<"annotations">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutputOutputAnnotationFileCitation">>,
                    <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutputOutputAnnotationURLCitation">>,
                    <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutputOutputAnnotationContainerFileCitation">>
                ]}}
    };
fields(
    <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutputOutputAnnotationContainerFileCitation">>
) ->
    #{
        <<"container_id">> => raw,
        <<"end_index">> => raw,
        <<"file_id">> => raw,
        <<"filename">> => raw,
        <<"start_index">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutputOutputAnnotationFileCitation">>
) ->
    #{
        <<"file_id">> => raw,
        <<"filename">> => raw,
        <<"index">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutputOutputAnnotationURLCitation">>
) ->
    #{
        <<"end_index">> => raw,
        <<"start_index">> => raw,
        <<"title">> => raw,
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:Program">>) ->
    #{
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"code">> => raw,
        <<"fingerprint">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:ProgramAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ProgramAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ProgramOutput">>) ->
    #{
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"result">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:ProgramOutputAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ProgramOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ShellCall">>) ->
    #{
        <<"action">> => <<"openai.types.beta.beta_response_input_item_param:ShellCallAction">>,
        <<"call_id">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:ShellCallAgent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_item_param:ShellCallCallerDirect">>,
                <<"openai.types.beta.beta_response_input_item_param:ShellCallCallerProgram">>
            ]},
        <<"environment">> =>
            {union, [
                <<"openai.types.beta.beta_local_environment_param:BetaLocalEnvironmentParam">>,
                <<"openai.types.beta.beta_container_reference_param:BetaContainerReferenceParam">>
            ]},
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ShellCallAction">>) ->
    #{
        <<"commands">> => {list, raw},
        <<"max_output_length">> => raw,
        <<"timeout_ms">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ShellCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ShellCallCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ShellCallCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ShellCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            {list,
                <<"openai.types.beta.beta_response_function_shell_call_output_content_param:BetaResponseFunctionShellCallOutputContentParam">>},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:ShellCallOutputAgent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_item_param:ShellCallOutputCallerDirect">>,
                <<"openai.types.beta.beta_response_input_item_param:ShellCallOutputCallerProgram">>
            ]},
        <<"max_output_length">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ShellCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ShellCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_input_item_param:ShellCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ToolSearchCall">>) ->
    #{
        <<"arguments">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_item_param:ToolSearchCallAgent">>,
        <<"call_id">> => raw,
        <<"execution">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_item_param:ToolSearchCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_input_text_content_param:BetaResponseInputTextContentParam">>
) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.beta.beta_response_input_text_content_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.beta.beta_response_input_text_content_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_text_param:BetaResponseInputTextParam">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw,
        <<"prompt_cache_breakpoint">> =>
            <<"openai.types.beta.beta_response_input_text_param:PromptCacheBreakpoint">>
    };
fields(<<"openai.types.beta.beta_response_input_text_param:PromptCacheBreakpoint">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.beta.beta_response_output_message_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_output_message_param:BetaResponseOutputMessageParam">>) ->
    #{
        <<"id">> => raw,
        <<"content">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_response_output_text_param:BetaResponseOutputTextParam">>,
                    <<"openai.types.beta.beta_response_output_refusal_param:BetaResponseOutputRefusalParam">>
                ]}},
        <<"role">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_output_message_param:Agent">>,
        <<"phase">> => raw
    };
fields(<<"openai.types.beta.beta_response_output_refusal_param:BetaResponseOutputRefusalParam">>) ->
    #{
        <<"refusal">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_output_text_param:AnnotationContainerFileCitation">>) ->
    #{
        <<"container_id">> => raw,
        <<"end_index">> => raw,
        <<"file_id">> => raw,
        <<"filename">> => raw,
        <<"start_index">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_output_text_param:AnnotationFileCitation">>) ->
    #{
        <<"file_id">> => raw,
        <<"filename">> => raw,
        <<"index">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_output_text_param:AnnotationFilePath">>) ->
    #{
        <<"file_id">> => raw,
        <<"index">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_output_text_param:AnnotationURLCitation">>) ->
    #{
        <<"end_index">> => raw,
        <<"start_index">> => raw,
        <<"title">> => raw,
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.beta.beta_response_output_text_param:BetaResponseOutputTextParam">>) ->
    #{
        <<"annotations">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_response_output_text_param:AnnotationFileCitation">>,
                    <<"openai.types.beta.beta_response_output_text_param:AnnotationURLCitation">>,
                    <<"openai.types.beta.beta_response_output_text_param:AnnotationContainerFileCitation">>,
                    <<"openai.types.beta.beta_response_output_text_param:AnnotationFilePath">>
                ]}},
        <<"text">> => raw,
        <<"type">> => raw,
        <<"logprobs">> => {list, <<"openai.types.beta.beta_response_output_text_param:Logprob">>}
    };
fields(<<"openai.types.beta.beta_response_output_text_param:Logprob">>) ->
    #{
        <<"token">> => raw,
        <<"bytes">> => {list, raw},
        <<"logprob">> => raw,
        <<"top_logprobs">> =>
            {list, <<"openai.types.beta.beta_response_output_text_param:LogprobTopLogprob">>}
    };
fields(<<"openai.types.beta.beta_response_output_text_param:LogprobTopLogprob">>) ->
    #{
        <<"token">> => raw,
        <<"bytes">> => {list, raw},
        <<"logprob">> => raw
    };
fields(<<"openai.types.beta.beta_response_reasoning_item_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_reasoning_item_param:BetaResponseReasoningItemParam">>) ->
    #{
        <<"id">> => raw,
        <<"summary">> => {list, <<"openai.types.beta.beta_response_reasoning_item_param:Summary">>},
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_reasoning_item_param:Agent">>,
        <<"content">> => {list, <<"openai.types.beta.beta_response_reasoning_item_param:Content">>},
        <<"encrypted_content">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_reasoning_item_param:Content">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_reasoning_item_param:Summary">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_tool_search_output_item_param_param:Agent">>) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:BetaResponseToolSearchOutputItemParamParam">>
) ->
    #{
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_function_tool_param:BetaFunctionToolParam">>,
                    <<"openai.types.beta.beta_file_search_tool_param:BetaFileSearchToolParam">>,
                    <<"openai.types.beta.beta_computer_tool_param:BetaComputerToolParam">>,
                    <<"openai.types.beta.beta_computer_use_preview_tool_param:BetaComputerUsePreviewToolParam">>,
                    <<"openai.types.beta.beta_web_search_tool_param:BetaWebSearchToolParam">>,
                    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolMcp">>,
                    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolCodeInterpreter">>,
                    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolProgrammaticToolCalling">>,
                    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolImageGeneration">>,
                    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolLocalShell">>,
                    <<"openai.types.beta.beta_function_shell_tool_param:BetaFunctionShellToolParam">>,
                    <<"openai.types.beta.beta_custom_tool_param:BetaCustomToolParam">>,
                    <<"openai.types.beta.beta_tool_search_output_namespace_tool_param:BetaToolSearchOutputNamespaceToolParam">>,
                    <<"openai.types.beta.beta_tool_search_tool_param:BetaToolSearchToolParam">>,
                    <<"openai.types.beta.beta_web_search_preview_tool_param:BetaWebSearchPreviewToolParam">>,
                    <<"openai.types.beta.beta_apply_patch_tool_param:BetaApplyPatchToolParam">>
                ]}},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_tool_search_output_item_param_param:Agent">>,
        <<"call_id">> => raw,
        <<"execution">> => raw,
        <<"status">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolCodeInterpreter">>
) ->
    #{
        <<"container">> =>
            {union, [
                raw,
                <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolCodeInterpreterContainerCodeInterpreterToolAuto">>
            ]},
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw}
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolCodeInterpreterContainerCodeInterpreterToolAuto">>
) ->
    #{
        <<"type">> => raw,
        <<"file_ids">> => {list, raw},
        <<"memory_limit">> => raw,
        <<"network_policy">> =>
            {union, [
                <<"openai.types.beta.beta_container_network_policy_disabled_param:BetaContainerNetworkPolicyDisabledParam">>,
                <<"openai.types.beta.beta_container_network_policy_allowlist_param:BetaContainerNetworkPolicyAllowlistParam">>
            ]}
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolImageGeneration">>
) ->
    #{
        <<"type">> => raw,
        <<"action">> => raw,
        <<"background">> => raw,
        <<"complexity">> => raw,
        <<"frame_count">> => raw,
        <<"frame_duration_ms">> => raw,
        <<"input_fidelity">> => raw,
        <<"input_image_mask">> =>
            <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolImageGenerationInputImageMask">>,
        <<"model">> => raw,
        <<"moderation">> => raw,
        <<"output_compression">> => raw,
        <<"output_format">> => raw,
        <<"partial_images">> => raw,
        <<"quality">> => raw,
        <<"size">> => raw,
        <<"svg">> =>
            <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolImageGenerationSvg">>
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolImageGenerationInputImageMask">>
) ->
    #{
        <<"file_id">> => raw,
        <<"image_url">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolImageGenerationSvg">>
) ->
    #{
        <<"model">> => raw,
        <<"reasoning">> =>
            <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolImageGenerationSvgReasoning">>
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolImageGenerationSvgReasoning">>
) ->
    #{<<"effort">> => raw};
fields(<<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolLocalShell">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolMcp">>) ->
    #{
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"allowed_tools">> =>
            {union, [
                {list, raw},
                <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolMcpAllowedToolsMcpToolFilter">>
            ]},
        <<"authorization">> => raw,
        <<"connector_id">> => raw,
        <<"defer_loading">> => raw,
        <<"headers">> => raw,
        <<"require_approval">> =>
            {union, [
                <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilter">>,
                raw
            ]},
        <<"server_description">> => raw,
        <<"server_url">> => raw,
        <<"tunnel_id">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolMcpAllowedToolsMcpToolFilter">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilter">>
) ->
    #{
        <<"always">> =>
            <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilterAlways">>,
        <<"never">> =>
            <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilterNever">>
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilterAlways">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolMcpRequireApprovalMcpToolApprovalFilterNever">>
) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(
    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:ToolProgrammaticToolCalling">>
) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_skill_reference_param:BetaSkillReferenceParam">>) ->
    #{
        <<"skill_id">> => raw,
        <<"type">> => raw,
        <<"version">> => raw
    };
fields(<<"openai.types.beta.beta_tool_choice_allowed_param:BetaToolChoiceAllowedParam">>) ->
    #{
        <<"mode">> => raw,
        <<"tools">> => {list, raw},
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_tool_choice_apply_patch_param:BetaToolChoiceApplyPatchParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_tool_choice_custom_param:BetaToolChoiceCustomParam">>) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_tool_choice_function_param:BetaToolChoiceFunctionParam">>) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_tool_choice_mcp_param:BetaToolChoiceMcpParam">>) ->
    #{
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"name">> => raw
    };
fields(<<"openai.types.beta.beta_tool_choice_shell_param:BetaToolChoiceShellParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_tool_choice_types_param:BetaToolChoiceTypesParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_tool_param:CodeInterpreter">>) ->
    #{
        <<"container">> =>
            {union, [
                raw,
                <<"openai.types.beta.beta_tool_param:CodeInterpreterContainerCodeInterpreterToolAuto">>
            ]},
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_tool_param:CodeInterpreterContainerCodeInterpreterToolAuto">>) ->
    #{
        <<"type">> => raw,
        <<"file_ids">> => {list, raw},
        <<"memory_limit">> => raw,
        <<"network_policy">> =>
            {union, [
                <<"openai.types.beta.beta_container_network_policy_disabled_param:BetaContainerNetworkPolicyDisabledParam">>,
                <<"openai.types.beta.beta_container_network_policy_allowlist_param:BetaContainerNetworkPolicyAllowlistParam">>
            ]}
    };
fields(<<"openai.types.beta.beta_tool_param:ImageGeneration">>) ->
    #{
        <<"type">> => raw,
        <<"action">> => raw,
        <<"background">> => raw,
        <<"complexity">> => raw,
        <<"frame_count">> => raw,
        <<"frame_duration_ms">> => raw,
        <<"input_fidelity">> => raw,
        <<"input_image_mask">> =>
            <<"openai.types.beta.beta_tool_param:ImageGenerationInputImageMask">>,
        <<"model">> => raw,
        <<"moderation">> => raw,
        <<"output_compression">> => raw,
        <<"output_format">> => raw,
        <<"partial_images">> => raw,
        <<"quality">> => raw,
        <<"size">> => raw,
        <<"svg">> => <<"openai.types.beta.beta_tool_param:ImageGenerationSvg">>
    };
fields(<<"openai.types.beta.beta_tool_param:ImageGenerationInputImageMask">>) ->
    #{
        <<"file_id">> => raw,
        <<"image_url">> => raw
    };
fields(<<"openai.types.beta.beta_tool_param:ImageGenerationSvg">>) ->
    #{
        <<"model">> => raw,
        <<"reasoning">> => <<"openai.types.beta.beta_tool_param:ImageGenerationSvgReasoning">>
    };
fields(<<"openai.types.beta.beta_tool_param:ImageGenerationSvgReasoning">>) ->
    #{<<"effort">> => raw};
fields(<<"openai.types.beta.beta_tool_param:LocalShell">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_tool_param:Mcp">>) ->
    #{
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"allowed_tools">> =>
            {union, [
                {list, raw}, <<"openai.types.beta.beta_tool_param:McpAllowedToolsMcpToolFilter">>
            ]},
        <<"authorization">> => raw,
        <<"connector_id">> => raw,
        <<"defer_loading">> => raw,
        <<"headers">> => raw,
        <<"require_approval">> =>
            {union, [
                <<"openai.types.beta.beta_tool_param:McpRequireApprovalMcpToolApprovalFilter">>, raw
            ]},
        <<"server_description">> => raw,
        <<"server_url">> => raw,
        <<"tunnel_id">> => raw
    };
fields(<<"openai.types.beta.beta_tool_param:McpAllowedToolsMcpToolFilter">>) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_tool_param:McpRequireApprovalMcpToolApprovalFilter">>) ->
    #{
        <<"always">> =>
            <<"openai.types.beta.beta_tool_param:McpRequireApprovalMcpToolApprovalFilterAlways">>,
        <<"never">> =>
            <<"openai.types.beta.beta_tool_param:McpRequireApprovalMcpToolApprovalFilterNever">>
    };
fields(<<"openai.types.beta.beta_tool_param:McpRequireApprovalMcpToolApprovalFilterAlways">>) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_tool_param:McpRequireApprovalMcpToolApprovalFilterNever">>) ->
    #{
        <<"read_only">> => raw,
        <<"tool_names">> => {list, raw}
    };
fields(<<"openai.types.beta.beta_tool_param:ProgrammaticToolCalling">>) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.beta.beta_tool_search_output_namespace_tool_param:BetaToolSearchOutputNamespaceToolParam">>
) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_tool_search_output_namespace_tool_param:ToolFunction">>,
                    <<"openai.types.beta.beta_custom_tool_param:BetaCustomToolParam">>
                ]}},
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_tool_search_output_namespace_tool_param:ToolFunction">>) ->
    #{
        <<"async">> => raw,
        <<"name">> => raw,
        <<"type">> => raw,
        <<"allowed_callers">> => {list, raw},
        <<"defer_loading">> => raw,
        <<"description">> => raw,
        <<"output_schema">> => raw,
        <<"parameters">> => raw,
        <<"strict">> => raw
    };
fields(<<"openai.types.beta.beta_tool_search_tool_param:BetaToolSearchToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"description">> => raw,
        <<"execution">> => raw,
        <<"parameters">> => raw
    };
fields(<<"openai.types.beta.beta_web_search_preview_tool_param:BetaWebSearchPreviewToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"search_content_types">> => {list, raw},
        <<"search_context_size">> => raw,
        <<"user_location">> =>
            <<"openai.types.beta.beta_web_search_preview_tool_param:UserLocation">>
    };
fields(<<"openai.types.beta.beta_web_search_preview_tool_param:UserLocation">>) ->
    #{
        <<"type">> => raw,
        <<"city">> => raw,
        <<"country">> => raw,
        <<"region">> => raw,
        <<"timezone">> => raw
    };
fields(<<"openai.types.beta.beta_web_search_tool_param:BetaWebSearchToolParam">>) ->
    #{
        <<"type">> => raw,
        <<"external_web_access">> => raw,
        <<"filters">> => <<"openai.types.beta.beta_web_search_tool_param:Filters">>,
        <<"image_settings">> => <<"openai.types.beta.beta_web_search_tool_param:ImageSettings">>,
        <<"search_content_types">> => {list, raw},
        <<"search_context_size">> => raw,
        <<"user_location">> => <<"openai.types.beta.beta_web_search_tool_param:UserLocation">>
    };
fields(<<"openai.types.beta.beta_web_search_tool_param:ImageSettings">>) ->
    fields(<<"openai.types.responses.web_search_tool_param:ImageSettings">>);
fields(<<"openai.types.beta.beta_web_search_tool_param:Filters">>) ->
    #{<<"allowed_domains">> => {list, raw}};
fields(<<"openai.types.beta.beta_web_search_tool_param:UserLocation">>) ->
    #{
        <<"city">> => raw,
        <<"country">> => raw,
        <<"region">> => raw,
        <<"timezone">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.chatkit.chat_session_chatkit_configuration_param:AutomaticThreadTitling">>
) ->
    #{<<"enabled">> => raw};
fields(
    <<"openai.types.beta.chatkit.chat_session_chatkit_configuration_param:ChatSessionChatKitConfigurationParam">>
) ->
    #{
        <<"automatic_thread_titling">> =>
            <<"openai.types.beta.chatkit.chat_session_chatkit_configuration_param:AutomaticThreadTitling">>,
        <<"file_upload">> =>
            <<"openai.types.beta.chatkit.chat_session_chatkit_configuration_param:FileUpload">>,
        <<"history">> =>
            <<"openai.types.beta.chatkit.chat_session_chatkit_configuration_param:History">>
    };
fields(<<"openai.types.beta.chatkit.chat_session_chatkit_configuration_param:FileUpload">>) ->
    #{
        <<"enabled">> => raw,
        <<"max_file_size">> => raw,
        <<"max_files">> => raw
    };
fields(<<"openai.types.beta.chatkit.chat_session_chatkit_configuration_param:History">>) ->
    #{
        <<"enabled">> => raw,
        <<"recent_threads">> => raw
    };
fields(
    <<"openai.types.beta.chatkit.chat_session_expires_after_param:ChatSessionExpiresAfterParam">>
) ->
    #{
        <<"anchor">> => raw,
        <<"seconds">> => raw
    };
fields(<<"openai.types.beta.chatkit.chat_session_rate_limits_param:ChatSessionRateLimitsParam">>) ->
    #{<<"max_requests_per_1_minute">> => raw};
fields(<<"openai.types.beta.chatkit.chat_session_workflow_param:ChatSessionWorkflowParam">>) ->
    #{
        <<"id">> => raw,
        <<"state_variables">> => raw,
        <<"tracing">> => <<"openai.types.beta.chatkit.chat_session_workflow_param:Tracing">>,
        <<"version">> => raw
    };
fields(<<"openai.types.beta.chatkit.chat_session_workflow_param:Tracing">>) ->
    #{<<"enabled">> => raw};
fields(<<"openai.types.beta.chatkit.session_create_params:SessionCreateParams">>) ->
    #{
        <<"user">> => raw,
        <<"workflow">> =>
            <<"openai.types.beta.chatkit.chat_session_workflow_param:ChatSessionWorkflowParam">>,
        <<"chatkit_configuration">> =>
            <<"openai.types.beta.chatkit.chat_session_chatkit_configuration_param:ChatSessionChatKitConfigurationParam">>,
        <<"expires_after">> =>
            <<"openai.types.beta.chatkit.chat_session_expires_after_param:ChatSessionExpiresAfterParam">>,
        <<"rate_limits">> =>
            <<"openai.types.beta.chatkit.chat_session_rate_limits_param:ChatSessionRateLimitsParam">>
    };
fields(<<"openai.types.beta.chatkit.thread_list_items_params:ThreadListItemsParams">>) ->
    #{
        <<"after">> => raw,
        <<"before">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw
    };
fields(<<"openai.types.beta.chatkit.thread_list_params:ThreadListParams">>) ->
    #{
        <<"after">> => raw,
        <<"before">> => raw,
        <<"limit">> => raw,
        <<"order">> => raw,
        <<"user">> => raw
    };
fields(<<"openai.types.beta.environment_param:EnvironmentParamNone">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.environment_param:EnvironmentParamOpenAIHosted">>) ->
    #{
        <<"type">> => raw,
        <<"capability_directories">> => {list, raw},
        <<"container_size">> => raw,
        <<"desktop">> =>
            <<"openai.types.beta.environment_param:EnvironmentParamOpenAIHostedDesktop">>,
        <<"env">> => raw,
        <<"environment_id">> => raw,
        <<"environment_template_id">> => raw,
        <<"files">> =>
            {list,
                {union, [
                    <<"openai.types.beta.hosted_environment_file_param:HostedEnvironmentFileParamFileID">>,
                    <<"openai.types.beta.hosted_environment_file_param:HostedEnvironmentFileParamInline">>
                ]}},
        <<"network">> =>
            <<"openai.types.beta.environment_param:EnvironmentParamOpenAIHostedNetwork">>,
        <<"packages">> =>
            <<"openai.types.beta.environment_param:EnvironmentParamOpenAIHostedPackages">>,
        <<"plugins">> => {list, <<"openai.types.beta.hosted_plugin_param:HostedPluginParam">>},
        <<"setup_commands">> =>
            {list, <<"openai.types.beta.setup_command_param:SetupCommandParam">>},
        <<"skills">> =>
            {list,
                {union, [
                    <<"openai.types.beta.hosted_skill_param:HostedSkillParamSkillReference">>,
                    <<"openai.types.beta.hosted_skill_param:HostedSkillParamInline">>
                ]}}
    };
fields(<<"openai.types.beta.environment_param:EnvironmentParamOpenAIHostedDesktop">>) ->
    #{<<"enabled">> => raw};
fields(<<"openai.types.beta.environment_param:EnvironmentParamOpenAIHostedNetwork">>) ->
    #{
        <<"access">> => raw,
        <<"allowed_domains">> => {list, raw},
        <<"blocked_domains">> => {list, raw}
    };
fields(<<"openai.types.beta.environment_param:EnvironmentParamOpenAIHostedPackages">>) ->
    #{
        <<"npm">> => {list, raw},
        <<"python">> => {list, raw},
        <<"system">> => {list, raw}
    };
fields(<<"openai.types.beta.environment_param:EnvironmentParamSelfHosted">>) ->
    #{
        <<"type">> => raw,
        <<"workspace_directory">> => raw,
        <<"capability_directories">> => {list, raw}
    };
fields(<<"openai.types.beta.hosted_environment_file_param:HostedEnvironmentFileParamFileID">>) ->
    #{
        <<"file_id">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.hosted_environment_file_param:HostedEnvironmentFileParamInline">>) ->
    #{
        <<"data">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.hosted_plugin_param:HostedPluginParam">>) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"source">> =>
            <<"openai.types.beta.inline_capability_source_param:InlineCapabilitySourceParam">>,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.hosted_skill_param:HostedSkillParamInline">>) ->
    #{
        <<"description">> => raw,
        <<"name">> => raw,
        <<"source">> =>
            <<"openai.types.beta.inline_capability_source_param:InlineCapabilitySourceParam">>,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.hosted_skill_param:HostedSkillParamSkillReference">>) ->
    #{
        <<"skill_id">> => raw,
        <<"type">> => raw,
        <<"version">> => raw
    };
fields(<<"openai.types.beta.inline_capability_source_param:InlineCapabilitySourceParam">>) ->
    #{
        <<"data">> => raw,
        <<"media_type">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.input_content_param:InputContentParamInputImage">>) ->
    #{
        <<"image_url">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.input_content_param:InputContentParamInputText">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.mcp_transport_param:McpTransportConfigParamHTTP">>) ->
    #{
        <<"server_url">> => raw,
        <<"type">> => raw,
        <<"authorization">> => raw,
        <<"headers">> => raw
    };
fields(<<"openai.types.beta.mcp_transport_param:McpTransportConfigParamStdio">>) ->
    #{
        <<"command">> => raw,
        <<"cwd">> => raw,
        <<"type">> => raw,
        <<"args">> => {list, raw},
        <<"env">> => raw,
        <<"env_vars">> => {list, raw}
    };
fields(<<"openai.types.beta.multi_agent_config_param:MultiAgentConfigParam">>) ->
    #{
        <<"enabled">> => raw,
        <<"max_concurrent_subagents">> => raw
    };
fields(<<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamAutomations">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamComputerUse">>) ->
    #{
        <<"type">> => raw,
        <<"include_screenshots">> => raw
    };
fields(<<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamFunction">>) ->
    #{
        <<"async">> => raw,
        <<"description">> => raw,
        <<"name">> => raw,
        <<"parameters">> => raw,
        <<"type">> => raw,
        <<"defer_loading">> => raw
    };
fields(<<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamMcp">>) ->
    #{
        <<"server_label">> => raw,
        <<"transport">> =>
            {union, [
                <<"openai.types.beta.persisted_mcp_transport_param:PersistedMcpTransportConfigParamHTTP">>,
                <<"openai.types.beta.persisted_mcp_transport_param:PersistedMcpTransportConfigParamStdio">>
            ]},
        <<"type">> => raw,
        <<"allowed_tools">> => {list, raw},
        <<"connection_origin">> => raw,
        <<"credential_id">> => raw,
        <<"request_metadata">> => raw,
        <<"required">> => raw
    };
fields(
    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamProgrammaticToolCalling">>
) ->
    #{
        <<"type">> => raw,
        <<"enabled">> => raw
    };
fields(<<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamToolSearch">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamWebSearch">>) ->
    #{
        <<"type">> => raw,
        <<"allowed_domains">> => {list, raw},
        <<"context_size">> => raw,
        <<"location">> =>
            <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamWebSearchLocation">>,
        <<"mode">> => raw
    };
fields(
    <<"openai.types.beta.persisted_agent_tool_param:PersistedAgentToolConfigParamWebSearchLocation">>
) ->
    #{
        <<"city">> => raw,
        <<"country">> => raw,
        <<"region">> => raw,
        <<"timezone">> => raw
    };
fields(<<"openai.types.beta.persisted_mcp_transport_param:PersistedMcpTransportConfigParamHTTP">>) ->
    #{
        <<"server_url">> => raw,
        <<"type">> => raw,
        <<"headers">> => raw
    };
fields(<<"openai.types.beta.persisted_mcp_transport_param:PersistedMcpTransportConfigParamStdio">>) ->
    #{
        <<"command">> => raw,
        <<"cwd">> => raw,
        <<"type">> => raw,
        <<"args">> => {list, raw},
        <<"env_vars">> => {list, raw}
    };
fields(<<"openai.types.beta.response_compact_params:Image">>) ->
    #{<<"context_compression">> => raw};
fields(<<"openai.types.beta.response_compact_params:PromptCacheOptions">>) ->
    #{
        <<"mode">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.beta.response_compact_params:ResponseCompactParams">>) ->
    #{
        <<"reasoning">> => <<"openai.types.beta.response_compact_params:Reasoning">>,
        <<"safety_identifier">> => raw,
        <<"tools">> => maps:get(
            <<"tools">>, fields(<<"openai.types.beta.beta_response_input_param:AdditionalTools">>)
        ),
        <<"model">> => raw,
        <<"image">> => <<"openai.types.beta.response_compact_params:Image">>,
        <<"input">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.beta_easy_input_message_param:BetaEasyInputMessageParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:Message">>,
                        <<"openai.types.beta.beta_response_output_message_param:BetaResponseOutputMessageParam">>,
                        <<"openai.types.beta.beta_response_file_search_tool_call_param:BetaResponseFileSearchToolCallParam">>,
                        <<"openai.types.beta.beta_response_computer_tool_call_param:BetaResponseComputerToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:ComputerCallOutput">>,
                        <<"openai.types.beta.beta_response_function_web_search_param:BetaResponseFunctionWebSearchParam">>,
                        <<"openai.types.beta.beta_response_function_tool_call_param:BetaResponseFunctionToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:FunctionCallOutput">>,
                        <<"openai.types.beta.beta_response_input_item_param:AgentMessage">>,
                        <<"openai.types.beta.beta_response_input_item_param:MultiAgentCall">>,
                        <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutput">>,
                        <<"openai.types.beta.beta_response_input_item_param:ToolSearchCall">>,
                        <<"openai.types.beta.beta_response_tool_search_output_item_param_param:BetaResponseToolSearchOutputItemParamParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:AdditionalTools">>,
                        <<"openai.types.beta.beta_response_configuration_update_item_param_param:BetaResponseConfigurationUpdateItemParamParam">>,
                        <<"openai.types.beta.beta_response_reasoning_item_param:BetaResponseReasoningItemParam">>,
                        <<"openai.types.beta.beta_response_compaction_item_param_param:BetaResponseCompactionItemParamParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:ImageGenerationCall">>,
                        <<"openai.types.beta.beta_response_code_interpreter_tool_call_param:BetaResponseCodeInterpreterToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:LocalShellCall">>,
                        <<"openai.types.beta.beta_response_input_item_param:LocalShellCallOutput">>,
                        <<"openai.types.beta.beta_response_input_item_param:ShellCall">>,
                        <<"openai.types.beta.beta_response_input_item_param:ShellCallOutput">>,
                        <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCall">>,
                        <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOutput">>,
                        <<"openai.types.beta.beta_response_input_item_param:McpListTools">>,
                        <<"openai.types.beta.beta_response_input_item_param:McpApprovalRequest">>,
                        <<"openai.types.beta.beta_response_input_item_param:McpApprovalResponse">>,
                        <<"openai.types.beta.beta_response_input_item_param:McpCall">>,
                        <<"openai.types.beta.beta_response_custom_tool_call_output_param:BetaResponseCustomToolCallOutputParam">>,
                        <<"openai.types.beta.beta_response_custom_tool_call_param:BetaResponseCustomToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:CompactionTrigger">>,
                        <<"openai.types.beta.beta_response_input_item_param:ItemReference">>,
                        <<"openai.types.beta.beta_response_input_item_param:Program">>,
                        <<"openai.types.beta.beta_response_input_item_param:ProgramOutput">>
                    ]}}
            ]},
        <<"instructions">> => raw,
        <<"previous_response_id">> => raw,
        <<"prompt_cache_key">> => raw,
        <<"prompt_cache_options">> =>
            <<"openai.types.beta.response_compact_params:PromptCacheOptions">>,
        <<"prompt_cache_retention">> => raw,
        <<"service_tier">> => raw,
        <<"betas">> => {list, raw}
    };
fields(<<"openai.types.beta.response_retrieve_params:ResponseRetrieveParamsNonStreaming">>) ->
    #{
        <<"include">> => {list, raw},
        <<"include_obfuscation">> => raw,
        <<"starting_after">> => raw,
        <<"betas">> => {list, raw},
        <<"stream">> => raw
    };
fields(<<"openai.types.beta.response_retrieve_params:ResponseRetrieveParamsStreaming">>) ->
    #{
        <<"include">> => {list, raw},
        <<"include_obfuscation">> => raw,
        <<"starting_after">> => raw,
        <<"betas">> => {list, raw},
        <<"stream">> => raw
    };
fields(<<"openai.types.beta.responses.input_item_list_params:InputItemListParams">>) ->
    #{
        <<"after">> => raw,
        <<"include">> => {list, raw},
        <<"limit">> => raw,
        <<"order">> => raw,
        <<"betas">> => {list, raw}
    };
fields(<<"openai.types.beta.responses.input_token_count_params:InputTokenCountParams">>) ->
    #{
        <<"conversation">> =>
            {union, [
                raw,
                <<"openai.types.beta.beta_response_conversation_param_param:BetaResponseConversationParamParam">>
            ]},
        <<"input">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.beta_easy_input_message_param:BetaEasyInputMessageParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:Message">>,
                        <<"openai.types.beta.beta_response_output_message_param:BetaResponseOutputMessageParam">>,
                        <<"openai.types.beta.beta_response_file_search_tool_call_param:BetaResponseFileSearchToolCallParam">>,
                        <<"openai.types.beta.beta_response_computer_tool_call_param:BetaResponseComputerToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:ComputerCallOutput">>,
                        <<"openai.types.beta.beta_response_function_web_search_param:BetaResponseFunctionWebSearchParam">>,
                        <<"openai.types.beta.beta_response_function_tool_call_param:BetaResponseFunctionToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:FunctionCallOutput">>,
                        <<"openai.types.beta.beta_response_input_item_param:AgentMessage">>,
                        <<"openai.types.beta.beta_response_input_item_param:MultiAgentCall">>,
                        <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutput">>,
                        <<"openai.types.beta.beta_response_input_item_param:ToolSearchCall">>,
                        <<"openai.types.beta.beta_response_tool_search_output_item_param_param:BetaResponseToolSearchOutputItemParamParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:AdditionalTools">>,
                        <<"openai.types.beta.beta_response_configuration_update_item_param_param:BetaResponseConfigurationUpdateItemParamParam">>,
                        <<"openai.types.beta.beta_response_reasoning_item_param:BetaResponseReasoningItemParam">>,
                        <<"openai.types.beta.beta_response_compaction_item_param_param:BetaResponseCompactionItemParamParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:ImageGenerationCall">>,
                        <<"openai.types.beta.beta_response_code_interpreter_tool_call_param:BetaResponseCodeInterpreterToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:LocalShellCall">>,
                        <<"openai.types.beta.beta_response_input_item_param:LocalShellCallOutput">>,
                        <<"openai.types.beta.beta_response_input_item_param:ShellCall">>,
                        <<"openai.types.beta.beta_response_input_item_param:ShellCallOutput">>,
                        <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCall">>,
                        <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOutput">>,
                        <<"openai.types.beta.beta_response_input_item_param:McpListTools">>,
                        <<"openai.types.beta.beta_response_input_item_param:McpApprovalRequest">>,
                        <<"openai.types.beta.beta_response_input_item_param:McpApprovalResponse">>,
                        <<"openai.types.beta.beta_response_input_item_param:McpCall">>,
                        <<"openai.types.beta.beta_response_custom_tool_call_output_param:BetaResponseCustomToolCallOutputParam">>,
                        <<"openai.types.beta.beta_response_custom_tool_call_param:BetaResponseCustomToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_item_param:CompactionTrigger">>,
                        <<"openai.types.beta.beta_response_input_item_param:ItemReference">>,
                        <<"openai.types.beta.beta_response_input_item_param:Program">>,
                        <<"openai.types.beta.beta_response_input_item_param:ProgramOutput">>
                    ]}}
            ]},
        <<"instructions">> => raw,
        <<"model">> => raw,
        <<"parallel_tool_calls">> => raw,
        <<"personality">> => raw,
        <<"previous_response_id">> => raw,
        <<"reasoning">> => <<"openai.types.beta.responses.input_token_count_params:Reasoning">>,
        <<"text">> => <<"openai.types.beta.responses.input_token_count_params:Text">>,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.beta.beta_tool_choice_allowed_param:BetaToolChoiceAllowedParam">>,
                <<"openai.types.beta.beta_tool_choice_types_param:BetaToolChoiceTypesParam">>,
                <<"openai.types.beta.beta_tool_choice_function_param:BetaToolChoiceFunctionParam">>,
                <<"openai.types.beta.beta_tool_choice_mcp_param:BetaToolChoiceMcpParam">>,
                <<"openai.types.beta.beta_tool_choice_custom_param:BetaToolChoiceCustomParam">>,
                <<"openai.types.beta.responses.input_token_count_params:ToolChoiceBetaSpecificProgrammaticToolCallingParam">>,
                <<"openai.types.beta.beta_tool_choice_apply_patch_param:BetaToolChoiceApplyPatchParam">>,
                <<"openai.types.beta.beta_tool_choice_shell_param:BetaToolChoiceShellParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_function_tool_param:BetaFunctionToolParam">>,
                    <<"openai.types.beta.beta_file_search_tool_param:BetaFileSearchToolParam">>,
                    <<"openai.types.beta.beta_computer_tool_param:BetaComputerToolParam">>,
                    <<"openai.types.beta.beta_computer_use_preview_tool_param:BetaComputerUsePreviewToolParam">>,
                    <<"openai.types.beta.beta_web_search_tool_param:BetaWebSearchToolParam">>,
                    <<"openai.types.beta.beta_tool_param:Mcp">>,
                    <<"openai.types.beta.beta_tool_param:CodeInterpreter">>,
                    <<"openai.types.beta.beta_tool_param:ProgrammaticToolCalling">>,
                    <<"openai.types.beta.beta_tool_param:ImageGeneration">>,
                    <<"openai.types.beta.beta_tool_param:LocalShell">>,
                    <<"openai.types.beta.beta_function_shell_tool_param:BetaFunctionShellToolParam">>,
                    <<"openai.types.beta.beta_custom_tool_param:BetaCustomToolParam">>,
                    <<"openai.types.beta.beta_namespace_tool_param:BetaNamespaceToolParam">>,
                    <<"openai.types.beta.beta_tool_search_tool_param:BetaToolSearchToolParam">>,
                    <<"openai.types.beta.beta_web_search_preview_tool_param:BetaWebSearchPreviewToolParam">>,
                    <<"openai.types.beta.beta_apply_patch_tool_param:BetaApplyPatchToolParam">>
                ]}},
        <<"truncation">> => raw,
        <<"betas">> => {list, raw}
    };
fields(<<"openai.types.beta.responses.input_token_count_params:Reasoning">>) ->
    #{
        <<"experimental">> => <<"openai.types.beta.response_create_params:ReasoningExperimental">>,
        <<"context">> => raw,
        <<"effort">> => raw,
        <<"generate_summary">> => raw,
        <<"mode">> => raw,
        <<"summary">> => raw
    };
fields(<<"openai.types.beta.responses.input_token_count_params:Text">>) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.beta.beta_response_format_text_config_param:Text">>,
                <<"openai.types.beta.beta_response_format_text_json_schema_config_param:BetaResponseFormatTextJSONSchemaConfigParam">>,
                <<"openai.types.beta.beta_response_format_text_config_param:JSONObject">>
            ]},
        <<"verbosity">> => raw
    };
fields(
    <<"openai.types.beta.responses.input_token_count_params:ToolChoiceBetaSpecificProgrammaticToolCallingParam">>
) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.setup_command_param:SetupCommandParam">>) ->
    #{
        <<"command">> => raw,
        <<"cwd">> => raw
    };
fields(<<"openai.types.beta.text_format_param:TextFormatParamJSONSchema">>) ->
    #{
        <<"schema">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.text_format_param:TextFormatParamText">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.agents.session_create_params:Agent">>) ->
    #{
        <<"id">> => raw,
        <<"created_at">> => raw,
        <<"updated_at">> => raw,
        <<"metadata">> => raw,
        <<"name">> => raw,
        <<"object">> => raw,
        <<"default_environment">> =>
            {union, [
                <<"openai.types.beta.agent_create_params:DefaultEnvironmentAgentEnvironmentParamNone">>,
                <<"openai.types.beta.agent_create_params:DefaultEnvironmentAgentEnvironmentParamOpenAIHosted">>
            ]},
        <<"compaction">> => <<"openai.types.beta.agents.session_create_params:AgentCompaction">>,
        <<"experimental">> =>
            <<"openai.types.beta.agents.session_create_params:AgentExperimental">>,
        <<"instructions">> => raw,
        <<"model">> => raw,
        <<"multi_agent">> => <<"openai.types.beta.multi_agent_config_param:MultiAgentConfigParam">>,
        <<"reasoning">> => <<"openai.types.beta.agent_reasoning_param:AgentReasoningParam">>,
        <<"service_tier">> => raw,
        <<"text">> => <<"openai.types.beta.agent_text_param:AgentTextParam">>,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamFunction">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamToolSearch">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamProgrammaticToolCalling">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamMcp">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamWebSearch">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamComputerUse">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamAutomations">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamMemory">>,
                    <<"openai.types.beta.agent_tool_param:AgentToolConfigParamHistory">>
                ]}}
    };
fields(<<"openai.types.beta.agents.session_create_params:AgentCompaction">>) ->
    #{<<"async_">> => raw};
fields(<<"openai.types.beta.agents.session_create_params:AgentExperimental">>) ->
    #{<<"time_awareness">> => raw};
fields(<<"openai.types.beta.agents.session_create_params:PromptCacheOptions">>) ->
    #{<<"ttl">> => raw};
fields(<<"openai.types.beta.agents.session_create_params:SessionCreateParamsNonStreaming">>) ->
    #{
        <<"access_programs">> =>
            <<"openai.types.beta.agents.session_create_params:AccessPrograms">>,
        <<"events">> => maps:get(
            <<"events">>,
            fields(<<"openai.types.beta.agents.sessions.event_create_params:EventCreateParams">>)
        ),
        <<"expires_after">> =>
            <<"openai.types.beta.agent_session_expiration_param:AgentSessionExpirationParam">>,
        <<"environment">> =>
            {union, [
                <<"openai.types.beta.environment_param:EnvironmentParamNone">>,
                <<"openai.types.beta.environment_param:EnvironmentParamOpenAIHosted">>,
                <<"openai.types.beta.environment_param:EnvironmentParamSelfHosted">>
            ]},
        <<"agent">> => <<"openai.types.beta.agents.session_create_params:Agent">>,
        <<"agent_id">> => raw,
        <<"input">> =>
            {union, [
                raw,
                {list,
                    <<"openai.types.beta.agent_session_input_message_param:AgentSessionInputMessageParam">>}
            ]},
        <<"metadata">> => raw,
        <<"prompt_cache_options">> =>
            <<"openai.types.beta.agents.session_create_params:PromptCacheOptions">>,
        <<"review">> => raw,
        <<"spend_control">> => <<"openai.types.beta.agents.session_create_params:SpendControl">>,
        <<"stream_options">> => <<"openai.types.beta.agents.session_create_params:StreamOptions">>,
        <<"vault_ids">> => {list, raw},
        <<"stream">> => raw
    };
fields(<<"openai.types.beta.agents.session_create_params:SpendControl">>) ->
    #{<<"limit">> => raw};
fields(<<"openai.types.beta.agents.session_create_params:StreamOptions">>) ->
    #{<<"include_obfuscation">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:AdditionalTools">>) ->
    #{
        <<"role">> => raw,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_function_tool_param:BetaFunctionToolParam">>,
                    <<"openai.types.beta.beta_file_search_tool_param:BetaFileSearchToolParam">>,
                    <<"openai.types.beta.beta_computer_tool_param:BetaComputerToolParam">>,
                    <<"openai.types.beta.beta_computer_use_preview_tool_param:BetaComputerUsePreviewToolParam">>,
                    <<"openai.types.beta.beta_web_search_tool_param:BetaWebSearchToolParam">>,
                    <<"openai.types.beta.beta_tool_param:Mcp">>,
                    <<"openai.types.beta.beta_tool_param:CodeInterpreter">>,
                    <<"openai.types.beta.beta_tool_param:ProgrammaticToolCalling">>,
                    <<"openai.types.beta.beta_tool_param:ImageGeneration">>,
                    <<"openai.types.beta.beta_tool_param:LocalShell">>,
                    <<"openai.types.beta.beta_function_shell_tool_param:BetaFunctionShellToolParam">>,
                    <<"openai.types.beta.beta_custom_tool_param:BetaCustomToolParam">>,
                    <<"openai.types.beta.beta_namespace_tool_param:BetaNamespaceToolParam">>,
                    <<"openai.types.beta.beta_tool_search_tool_param:BetaToolSearchToolParam">>,
                    <<"openai.types.beta.beta_web_search_preview_tool_param:BetaWebSearchPreviewToolParam">>,
                    <<"openai.types.beta.beta_apply_patch_tool_param:BetaApplyPatchToolParam">>
                ]}},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:AdditionalToolsAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_param:AdditionalToolsAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:AgentMessage">>) ->
    #{
        <<"author">> => raw,
        <<"content">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_response_input_text_content_param:BetaResponseInputTextContentParam">>,
                    <<"openai.types.beta.beta_response_input_image_content_param:BetaResponseInputImageContentParam">>,
                    <<"openai.types.beta.beta_response_input_param:AgentMessageContentEncryptedContent">>
                ]}},
        <<"recipient">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:AgentMessageAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_param:AgentMessageAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:AgentMessageContentEncryptedContent">>) ->
    #{
        <<"encrypted_content">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCall">>) ->
    #{
        <<"call_id">> => raw,
        <<"operation">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_param:ApplyPatchCallOperationCreateFile">>,
                <<"openai.types.beta.beta_response_input_param:ApplyPatchCallOperationDeleteFile">>,
                <<"openai.types.beta.beta_response_input_param:ApplyPatchCallOperationUpdateFile">>
            ]},
        <<"status">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:ApplyPatchCallAgent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_param:ApplyPatchCallCallerDirect">>,
                <<"openai.types.beta.beta_response_input_param:ApplyPatchCallCallerProgram">>
            ]}
    };
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCallCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCallCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCallOperationCreateFile">>) ->
    #{
        <<"diff">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCallOperationDeleteFile">>) ->
    #{
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCallOperationUpdateFile">>) ->
    #{
        <<"diff">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:ApplyPatchCallOutputAgent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_param:ApplyPatchCallOutputCallerDirect">>,
                <<"openai.types.beta.beta_response_input_param:ApplyPatchCallOutputCallerProgram">>
            ]},
        <<"output">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ApplyPatchCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:CompactionTrigger">>) ->
    #{
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:CompactionTriggerAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_param:CompactionTriggerAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ComputerCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            <<"openai.types.beta.beta_response_computer_tool_call_output_screenshot_param:BetaResponseComputerToolCallOutputScreenshotParam">>,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"acknowledged_safety_checks">> =>
            {list,
                <<"openai.types.beta.beta_response_input_param:ComputerCallOutputAcknowledgedSafetyCheck">>},
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:ComputerCallOutputAgent">>,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ComputerCallOutputAcknowledgedSafetyCheck">>) ->
    #{
        <<"id">> => raw,
        <<"code">> => raw,
        <<"message">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ComputerCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:FunctionCallOutput">>) ->
    #{
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.beta_response_input_text_content_param:BetaResponseInputTextContentParam">>,
                        <<"openai.types.beta.beta_response_input_image_content_param:BetaResponseInputImageContentParam">>,
                        <<"openai.types.beta.beta_response_input_file_content_param:BetaResponseInputFileContentParam">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:FunctionCallOutputAgent">>,
        <<"call_id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_param:FunctionCallOutputCallerDirect">>,
                <<"openai.types.beta.beta_response_input_param:FunctionCallOutputCallerProgram">>
            ]},
        <<"name">> => raw,
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:FunctionCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:FunctionCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:FunctionCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ImageGenerationCall">>) ->
    #{
        <<"id">> => raw,
        <<"result">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"action">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:ImageGenerationCallAgent">>,
        <<"background">> => raw,
        <<"error">> => <<"openai.types.beta.beta_response_input_param:ImageGenerationCallError">>,
        <<"output_format">> => raw,
        <<"quality">> => raw,
        <<"revised_prompt">> => raw,
        <<"size">> => raw,
        <<"svg_usage">> =>
            <<"openai.types.beta.beta_response_input_param:ImageGenerationCallSvgUsage">>
    };
fields(<<"openai.types.beta.beta_response_input_param:ImageGenerationCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ImageGenerationCallError">>) ->
    #{
        <<"code">> => raw,
        <<"message">> => raw,
        <<"param">> => raw,
        <<"type">> => raw,
        <<"moderation_details">> =>
            <<"openai.types.beta.beta_response_input_param:ImageGenerationCallErrorModerationDetails">>
    };
fields(<<"openai.types.beta.beta_response_input_param:ImageGenerationCallErrorModerationDetails">>) ->
    #{
        <<"categories">> => {list, raw},
        <<"moderation_stage">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ImageGenerationCallSvgUsage">>) ->
    #{
        <<"input_tokens">> => raw,
        <<"model">> => raw,
        <<"output_tokens">> => raw,
        <<"reasoning_tokens">> => raw,
        <<"total_tokens">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ItemReference">>) ->
    #{
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:ItemReferenceAgent">>,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ItemReferenceAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:LocalShellCall">>) ->
    #{
        <<"id">> => raw,
        <<"action">> => <<"openai.types.beta.beta_response_input_param:LocalShellCallAction">>,
        <<"call_id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:LocalShellCallAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_param:LocalShellCallAction">>) ->
    #{
        <<"command">> => {list, raw},
        <<"env">> => raw,
        <<"type">> => raw,
        <<"timeout_ms">> => raw,
        <<"user">> => raw,
        <<"working_directory">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:LocalShellCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:LocalShellCallOutput">>) ->
    #{
        <<"id">> => raw,
        <<"output">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:LocalShellCallOutputAgent">>,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:LocalShellCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:McpApprovalRequest">>) ->
    #{
        <<"id">> => raw,
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:McpApprovalRequestAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_param:McpApprovalRequestAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:McpApprovalResponse">>) ->
    #{
        <<"approval_request_id">> => raw,
        <<"approve">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:McpApprovalResponseAgent">>,
        <<"reason">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:McpApprovalResponseAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:McpCall">>) ->
    #{
        <<"id">> => raw,
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:McpCallAgent">>,
        <<"approval_request_id">> => raw,
        <<"error">> =>
            {union, [
                <<"openai.types.beta.beta_mcp_tool_call_error_param:McpProtocolError">>,
                <<"openai.types.beta.beta_mcp_tool_call_error_param:McpToolExecutionError">>,
                <<"openai.types.beta.beta_mcp_tool_call_error_param:HTTPError">>
            ]},
        <<"output">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:McpCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:McpListTools">>) ->
    #{
        <<"id">> => raw,
        <<"server_label">> => raw,
        <<"tools">> => {list, <<"openai.types.beta.beta_response_input_param:McpListToolsTool">>},
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:McpListToolsAgent">>,
        <<"error">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:McpListToolsAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:McpListToolsTool">>) ->
    #{
        <<"input_schema">> => raw,
        <<"name">> => raw,
        <<"annotations">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:Message">>) ->
    #{
        <<"content">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_response_input_text_param:BetaResponseInputTextParam">>,
                    <<"openai.types.beta.beta_response_input_image_param:BetaResponseInputImageParam">>,
                    <<"openai.types.beta.beta_response_input_file_param:BetaResponseInputFileParam">>
                ]}},
        <<"role">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:MessageAgent">>,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:MessageAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:MultiAgentCall">>) ->
    #{
        <<"action">> => raw,
        <<"arguments">> => raw,
        <<"call_id">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:MultiAgentCallAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_param:MultiAgentCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:MultiAgentCallOutput">>) ->
    #{
        <<"action">> => raw,
        <<"call_id">> => raw,
        <<"output">> =>
            {list, <<"openai.types.beta.beta_response_input_param:MultiAgentCallOutputOutput">>},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:MultiAgentCallOutputAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_param:MultiAgentCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:MultiAgentCallOutputOutput">>) ->
    #{
        <<"text">> => raw,
        <<"type">> => raw,
        <<"annotations">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_response_input_param:MultiAgentCallOutputOutputAnnotationFileCitation">>,
                    <<"openai.types.beta.beta_response_input_param:MultiAgentCallOutputOutputAnnotationURLCitation">>,
                    <<"openai.types.beta.beta_response_input_param:MultiAgentCallOutputOutputAnnotationContainerFileCitation">>
                ]}}
    };
fields(
    <<"openai.types.beta.beta_response_input_param:MultiAgentCallOutputOutputAnnotationContainerFileCitation">>
) ->
    #{
        <<"container_id">> => raw,
        <<"end_index">> => raw,
        <<"file_id">> => raw,
        <<"filename">> => raw,
        <<"start_index">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_input_param:MultiAgentCallOutputOutputAnnotationFileCitation">>
) ->
    #{
        <<"file_id">> => raw,
        <<"filename">> => raw,
        <<"index">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_input_param:MultiAgentCallOutputOutputAnnotationURLCitation">>
) ->
    #{
        <<"end_index">> => raw,
        <<"start_index">> => raw,
        <<"title">> => raw,
        <<"type">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:Program">>) ->
    #{
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"code">> => raw,
        <<"fingerprint">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:ProgramAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_param:ProgramAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ProgramOutput">>) ->
    #{
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"result">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:ProgramOutputAgent">>
    };
fields(<<"openai.types.beta.beta_response_input_param:ProgramOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ShellCall">>) ->
    #{
        <<"action">> => <<"openai.types.beta.beta_response_input_param:ShellCallAction">>,
        <<"call_id">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:ShellCallAgent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_param:ShellCallCallerDirect">>,
                <<"openai.types.beta.beta_response_input_param:ShellCallCallerProgram">>
            ]},
        <<"environment">> =>
            {union, [
                <<"openai.types.beta.beta_local_environment_param:BetaLocalEnvironmentParam">>,
                <<"openai.types.beta.beta_container_reference_param:BetaContainerReferenceParam">>
            ]},
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ShellCallAction">>) ->
    #{
        <<"commands">> => {list, raw},
        <<"max_output_length">> => raw,
        <<"timeout_ms">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ShellCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ShellCallCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ShellCallCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ShellCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            {list,
                <<"openai.types.beta.beta_response_function_shell_call_output_content_param:BetaResponseFunctionShellCallOutputContentParam">>},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:ShellCallOutputAgent">>,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_input_param:ShellCallOutputCallerDirect">>,
                <<"openai.types.beta.beta_response_input_param:ShellCallOutputCallerProgram">>
            ]},
        <<"max_output_length">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ShellCallOutputAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ShellCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.beta.beta_response_input_param:ShellCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ToolSearchCall">>) ->
    #{
        <<"arguments">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> => <<"openai.types.beta.beta_response_input_param:ToolSearchCallAgent">>,
        <<"call_id">> => raw,
        <<"execution">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.beta.beta_response_input_param:ToolSearchCallAgent">>) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.beta.beta_response_prompt_param:BetaResponsePromptParam">>) ->
    #{
        <<"id">> => raw,
        <<"variables">> => raw,
        <<"version">> => raw
    };
fields(<<"openai.types.beta.beta_response_text_config_param:BetaResponseTextConfigParam">>) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.beta.beta_response_format_text_config_param:Text">>,
                <<"openai.types.beta.beta_response_format_text_json_schema_config_param:BetaResponseFormatTextJSONSchemaConfigParam">>,
                <<"openai.types.beta.beta_response_format_text_config_param:JSONObject">>
            ]},
        <<"verbosity">> => raw
    };
fields(<<"openai.types.beta.response_create_params:AccessPrograms">>) ->
    #{<<"cyber">> => raw};
fields(<<"openai.types.beta.response_create_params:ContextManagement">>) ->
    #{
        <<"type">> => raw,
        <<"compact_threshold">> => raw
    };
fields(<<"openai.types.beta.response_create_params:Image">>) ->
    #{<<"context_compression">> => raw};
fields(<<"openai.types.beta.response_create_params:Moderation">>) ->
    #{
        <<"model">> => raw,
        <<"policy">> => <<"openai.types.beta.response_create_params:ModerationPolicy">>
    };
fields(<<"openai.types.beta.response_create_params:ModerationPolicy">>) ->
    #{
        <<"input">> => <<"openai.types.beta.response_create_params:ModerationPolicyInput">>,
        <<"output">> => <<"openai.types.beta.response_create_params:ModerationPolicyOutput">>
    };
fields(<<"openai.types.beta.response_create_params:ModerationPolicyInput">>) ->
    #{<<"mode">> => raw};
fields(<<"openai.types.beta.response_create_params:ModerationPolicyOutput">>) ->
    #{<<"mode">> => raw};
fields(<<"openai.types.beta.response_create_params:MultiAgent">>) ->
    #{
        <<"enabled">> => raw,
        <<"max_concurrent_subagents">> => raw
    };
fields(<<"openai.types.beta.response_create_params:PromptCacheOptions">>) ->
    #{
        <<"comparison_response_id">> => raw,
        <<"mode">> => raw,
        <<"prewarm">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.beta.response_create_params:Reasoning">>) ->
    #{
        <<"experimental">> => <<"openai.types.beta.response_create_params:ReasoningExperimental">>,
        <<"context">> => raw,
        <<"effort">> => raw,
        <<"generate_summary">> => raw,
        <<"mode">> => raw,
        <<"summary">> => raw
    };
fields(<<"openai.types.beta.response_create_params:ResponseCreateParamsNonStreaming">>) ->
    #{
        <<"background_options">> =>
            <<"openai.types.beta.response_create_params:BackgroundOptions">>,
        <<"storage_routing">> => <<"openai.types.beta.response_create_params:StorageRouting">>,
        <<"access_programs">> => <<"openai.types.beta.response_create_params:AccessPrograms">>,
        <<"background">> => raw,
        <<"context_management">> =>
            {list, <<"openai.types.beta.response_create_params:ContextManagement">>},
        <<"conversation">> =>
            {union, [
                raw,
                <<"openai.types.beta.beta_response_conversation_param_param:BetaResponseConversationParamParam">>
            ]},
        <<"image">> => <<"openai.types.beta.response_create_params:Image">>,
        <<"include">> => {list, raw},
        <<"input">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.beta_easy_input_message_param:BetaEasyInputMessageParam">>,
                        <<"openai.types.beta.beta_response_input_param:Message">>,
                        <<"openai.types.beta.beta_response_output_message_param:BetaResponseOutputMessageParam">>,
                        <<"openai.types.beta.beta_response_file_search_tool_call_param:BetaResponseFileSearchToolCallParam">>,
                        <<"openai.types.beta.beta_response_computer_tool_call_param:BetaResponseComputerToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_param:ComputerCallOutput">>,
                        <<"openai.types.beta.beta_response_function_web_search_param:BetaResponseFunctionWebSearchParam">>,
                        <<"openai.types.beta.beta_response_function_tool_call_param:BetaResponseFunctionToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_param:FunctionCallOutput">>,
                        <<"openai.types.beta.beta_response_input_param:AgentMessage">>,
                        <<"openai.types.beta.beta_response_input_param:MultiAgentCall">>,
                        <<"openai.types.beta.beta_response_input_param:MultiAgentCallOutput">>,
                        <<"openai.types.beta.beta_response_input_param:ToolSearchCall">>,
                        <<"openai.types.beta.beta_response_tool_search_output_item_param_param:BetaResponseToolSearchOutputItemParamParam">>,
                        <<"openai.types.beta.beta_response_input_param:AdditionalTools">>,
                        <<"openai.types.beta.beta_response_configuration_update_item_param_param:BetaResponseConfigurationUpdateItemParamParam">>,
                        <<"openai.types.beta.beta_response_reasoning_item_param:BetaResponseReasoningItemParam">>,
                        <<"openai.types.beta.beta_response_compaction_item_param_param:BetaResponseCompactionItemParamParam">>,
                        <<"openai.types.beta.beta_response_input_param:ImageGenerationCall">>,
                        <<"openai.types.beta.beta_response_code_interpreter_tool_call_param:BetaResponseCodeInterpreterToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_param:LocalShellCall">>,
                        <<"openai.types.beta.beta_response_input_param:LocalShellCallOutput">>,
                        <<"openai.types.beta.beta_response_input_param:ShellCall">>,
                        <<"openai.types.beta.beta_response_input_param:ShellCallOutput">>,
                        <<"openai.types.beta.beta_response_input_param:ApplyPatchCall">>,
                        <<"openai.types.beta.beta_response_input_param:ApplyPatchCallOutput">>,
                        <<"openai.types.beta.beta_response_input_param:McpListTools">>,
                        <<"openai.types.beta.beta_response_input_param:McpApprovalRequest">>,
                        <<"openai.types.beta.beta_response_input_param:McpApprovalResponse">>,
                        <<"openai.types.beta.beta_response_input_param:McpCall">>,
                        <<"openai.types.beta.beta_response_custom_tool_call_output_param:BetaResponseCustomToolCallOutputParam">>,
                        <<"openai.types.beta.beta_response_custom_tool_call_param:BetaResponseCustomToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_param:CompactionTrigger">>,
                        <<"openai.types.beta.beta_response_input_param:ItemReference">>,
                        <<"openai.types.beta.beta_response_input_param:Program">>,
                        <<"openai.types.beta.beta_response_input_param:ProgramOutput">>
                    ]}}
            ]},
        <<"instructions">> => raw,
        <<"max_output_tokens">> => raw,
        <<"max_tool_calls">> => raw,
        <<"metadata">> => raw,
        <<"model">> => raw,
        <<"moderation">> => <<"openai.types.beta.response_create_params:Moderation">>,
        <<"multi_agent">> => <<"openai.types.beta.response_create_params:MultiAgent">>,
        <<"parallel_tool_calls">> => raw,
        <<"previous_response_id">> => raw,
        <<"prompt">> => <<"openai.types.beta.beta_response_prompt_param:BetaResponsePromptParam">>,
        <<"prompt_cache_key">> => raw,
        <<"prompt_cache_options">> =>
            <<"openai.types.beta.response_create_params:PromptCacheOptions">>,
        <<"prompt_cache_retention">> => raw,
        <<"reasoning">> => <<"openai.types.beta.response_create_params:Reasoning">>,
        <<"safety_identifier">> => raw,
        <<"service_tier">> => raw,
        <<"store">> => raw,
        <<"stream_options">> => <<"openai.types.beta.response_create_params:StreamOptions">>,
        <<"temperature">> => raw,
        <<"text">> =>
            <<"openai.types.beta.beta_response_text_config_param:BetaResponseTextConfigParam">>,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.beta.beta_tool_choice_allowed_param:BetaToolChoiceAllowedParam">>,
                <<"openai.types.beta.beta_tool_choice_types_param:BetaToolChoiceTypesParam">>,
                <<"openai.types.beta.beta_tool_choice_function_param:BetaToolChoiceFunctionParam">>,
                <<"openai.types.beta.beta_tool_choice_mcp_param:BetaToolChoiceMcpParam">>,
                <<"openai.types.beta.beta_tool_choice_custom_param:BetaToolChoiceCustomParam">>,
                <<"openai.types.beta.response_create_params:ToolChoiceBetaSpecificProgrammaticToolCallingParam">>,
                <<"openai.types.beta.beta_tool_choice_apply_patch_param:BetaToolChoiceApplyPatchParam">>,
                <<"openai.types.beta.beta_tool_choice_shell_param:BetaToolChoiceShellParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_function_tool_param:BetaFunctionToolParam">>,
                    <<"openai.types.beta.beta_file_search_tool_param:BetaFileSearchToolParam">>,
                    <<"openai.types.beta.beta_computer_tool_param:BetaComputerToolParam">>,
                    <<"openai.types.beta.beta_computer_use_preview_tool_param:BetaComputerUsePreviewToolParam">>,
                    <<"openai.types.beta.beta_web_search_tool_param:BetaWebSearchToolParam">>,
                    <<"openai.types.beta.beta_tool_param:Mcp">>,
                    <<"openai.types.beta.beta_tool_param:CodeInterpreter">>,
                    <<"openai.types.beta.beta_tool_param:ProgrammaticToolCalling">>,
                    <<"openai.types.beta.beta_tool_param:ImageGeneration">>,
                    <<"openai.types.beta.beta_tool_param:LocalShell">>,
                    <<"openai.types.beta.beta_function_shell_tool_param:BetaFunctionShellToolParam">>,
                    <<"openai.types.beta.beta_custom_tool_param:BetaCustomToolParam">>,
                    <<"openai.types.beta.beta_namespace_tool_param:BetaNamespaceToolParam">>,
                    <<"openai.types.beta.beta_tool_search_tool_param:BetaToolSearchToolParam">>,
                    <<"openai.types.beta.beta_web_search_preview_tool_param:BetaWebSearchPreviewToolParam">>,
                    <<"openai.types.beta.beta_apply_patch_tool_param:BetaApplyPatchToolParam">>
                ]}},
        <<"top_logprobs">> => raw,
        <<"top_p">> => raw,
        <<"truncation">> => raw,
        <<"user">> => raw,
        <<"betas">> => {list, raw},
        <<"stream">> => raw
    };
fields(<<"openai.types.beta.response_create_params:StreamOptions">>) ->
    #{<<"include_obfuscation">> => raw};
fields(
    <<"openai.types.beta.response_create_params:ToolChoiceBetaSpecificProgrammaticToolCallingParam">>
) ->
    #{<<"type">> => raw};
fields(<<"openai.types.webhooks.webhook_create_params:WebhookCreateParams">>) ->
    #{
        <<"event_types">> => {list, raw},
        <<"name">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.webhooks.webhook_list_params:WebhookListParams">>) ->
    #{
        <<"after">> => raw,
        <<"limit">> => raw
    };
fields(<<"openai.types.webhooks.webhook_rotate_secret_params:WebhookRotateSecretParams">>) ->
    #{<<"keep_old_secret_active_for_24_hours">> => raw};
fields(<<"openai.types.webhooks.webhook_test_params:WebhookTestParams">>) ->
    #{<<"event_type">> => raw};
fields(<<"openai.types.webhooks.webhook_update_params:WebhookUpdateParams">>) ->
    #{
        <<"event_types">> => {list, raw},
        <<"name">> => raw,
        <<"url">> => raw
    };
fields(<<"openai.types.beta.beta_responses_client_event_param:ResponseCreate">>) ->
    #{
        <<"type">> => raw,
        <<"background_options">> =>
            <<"openai.types.beta.response_create_params:BackgroundOptions">>,
        <<"storage_routing">> => <<"openai.types.beta.response_create_params:StorageRouting">>,
        <<"access_programs">> =>
            <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateAccessPrograms">>,
        <<"background">> => raw,
        <<"context_management">> =>
            {list,
                <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateContextManagement">>},
        <<"conversation">> =>
            {union, [
                raw,
                <<"openai.types.beta.beta_response_conversation_param_param:BetaResponseConversationParamParam">>
            ]},
        <<"generate">> => raw,
        <<"image">> =>
            <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateImage">>,
        <<"include">> => {list, raw},
        <<"input">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.beta_easy_input_message_param:BetaEasyInputMessageParam">>,
                        <<"openai.types.beta.beta_response_input_param:Message">>,
                        <<"openai.types.beta.beta_response_output_message_param:BetaResponseOutputMessageParam">>,
                        <<"openai.types.beta.beta_response_file_search_tool_call_param:BetaResponseFileSearchToolCallParam">>,
                        <<"openai.types.beta.beta_response_computer_tool_call_param:BetaResponseComputerToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_param:ComputerCallOutput">>,
                        <<"openai.types.beta.beta_response_function_web_search_param:BetaResponseFunctionWebSearchParam">>,
                        <<"openai.types.beta.beta_response_function_tool_call_param:BetaResponseFunctionToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_param:FunctionCallOutput">>,
                        <<"openai.types.beta.beta_response_input_param:AgentMessage">>,
                        <<"openai.types.beta.beta_response_input_param:MultiAgentCall">>,
                        <<"openai.types.beta.beta_response_input_param:MultiAgentCallOutput">>,
                        <<"openai.types.beta.beta_response_input_param:ToolSearchCall">>,
                        <<"openai.types.beta.beta_response_tool_search_output_item_param_param:BetaResponseToolSearchOutputItemParamParam">>,
                        <<"openai.types.beta.beta_response_input_param:AdditionalTools">>,
                        <<"openai.types.beta.beta_response_configuration_update_item_param_param:BetaResponseConfigurationUpdateItemParamParam">>,
                        <<"openai.types.beta.beta_response_reasoning_item_param:BetaResponseReasoningItemParam">>,
                        <<"openai.types.beta.beta_response_compaction_item_param_param:BetaResponseCompactionItemParamParam">>,
                        <<"openai.types.beta.beta_response_input_param:ImageGenerationCall">>,
                        <<"openai.types.beta.beta_response_code_interpreter_tool_call_param:BetaResponseCodeInterpreterToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_param:LocalShellCall">>,
                        <<"openai.types.beta.beta_response_input_param:LocalShellCallOutput">>,
                        <<"openai.types.beta.beta_response_input_param:ShellCall">>,
                        <<"openai.types.beta.beta_response_input_param:ShellCallOutput">>,
                        <<"openai.types.beta.beta_response_input_param:ApplyPatchCall">>,
                        <<"openai.types.beta.beta_response_input_param:ApplyPatchCallOutput">>,
                        <<"openai.types.beta.beta_response_input_param:McpListTools">>,
                        <<"openai.types.beta.beta_response_input_param:McpApprovalRequest">>,
                        <<"openai.types.beta.beta_response_input_param:McpApprovalResponse">>,
                        <<"openai.types.beta.beta_response_input_param:McpCall">>,
                        <<"openai.types.beta.beta_response_custom_tool_call_output_param:BetaResponseCustomToolCallOutputParam">>,
                        <<"openai.types.beta.beta_response_custom_tool_call_param:BetaResponseCustomToolCallParam">>,
                        <<"openai.types.beta.beta_response_input_param:CompactionTrigger">>,
                        <<"openai.types.beta.beta_response_input_param:ItemReference">>,
                        <<"openai.types.beta.beta_response_input_param:Program">>,
                        <<"openai.types.beta.beta_response_input_param:ProgramOutput">>
                    ]}}
            ]},
        <<"instructions">> => raw,
        <<"max_output_tokens">> => raw,
        <<"max_tool_calls">> => raw,
        <<"metadata">> => raw,
        <<"model">> => raw,
        <<"moderation">> =>
            <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateModeration">>,
        <<"multi_agent">> =>
            <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateMultiAgent">>,
        <<"parallel_tool_calls">> => raw,
        <<"previous_response_id">> => raw,
        <<"prompt">> => <<"openai.types.beta.beta_response_prompt_param:BetaResponsePromptParam">>,
        <<"prompt_cache_key">> => raw,
        <<"prompt_cache_options">> =>
            <<"openai.types.beta.beta_responses_client_event_param:ResponseCreatePromptCacheOptions">>,
        <<"prompt_cache_retention">> => raw,
        <<"reasoning">> =>
            <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateReasoning">>,
        <<"safety_identifier">> => raw,
        <<"service_tier">> => raw,
        <<"store">> => raw,
        <<"stream">> => raw,
        <<"stream_id">> => raw,
        <<"stream_options">> =>
            <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateStreamOptions">>,
        <<"temperature">> => raw,
        <<"text">> =>
            <<"openai.types.beta.beta_response_text_config_param:BetaResponseTextConfigParam">>,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.beta.beta_tool_choice_allowed_param:BetaToolChoiceAllowedParam">>,
                <<"openai.types.beta.beta_tool_choice_types_param:BetaToolChoiceTypesParam">>,
                <<"openai.types.beta.beta_tool_choice_function_param:BetaToolChoiceFunctionParam">>,
                <<"openai.types.beta.beta_tool_choice_mcp_param:BetaToolChoiceMcpParam">>,
                <<"openai.types.beta.beta_tool_choice_custom_param:BetaToolChoiceCustomParam">>,
                <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateToolChoiceBetaSpecificProgrammaticToolCallingParam">>,
                <<"openai.types.beta.beta_tool_choice_apply_patch_param:BetaToolChoiceApplyPatchParam">>,
                <<"openai.types.beta.beta_tool_choice_shell_param:BetaToolChoiceShellParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_function_tool_param:BetaFunctionToolParam">>,
                    <<"openai.types.beta.beta_file_search_tool_param:BetaFileSearchToolParam">>,
                    <<"openai.types.beta.beta_computer_tool_param:BetaComputerToolParam">>,
                    <<"openai.types.beta.beta_computer_use_preview_tool_param:BetaComputerUsePreviewToolParam">>,
                    <<"openai.types.beta.beta_web_search_tool_param:BetaWebSearchToolParam">>,
                    <<"openai.types.beta.beta_tool_param:Mcp">>,
                    <<"openai.types.beta.beta_tool_param:CodeInterpreter">>,
                    <<"openai.types.beta.beta_tool_param:ProgrammaticToolCalling">>,
                    <<"openai.types.beta.beta_tool_param:ImageGeneration">>,
                    <<"openai.types.beta.beta_tool_param:LocalShell">>,
                    <<"openai.types.beta.beta_function_shell_tool_param:BetaFunctionShellToolParam">>,
                    <<"openai.types.beta.beta_custom_tool_param:BetaCustomToolParam">>,
                    <<"openai.types.beta.beta_namespace_tool_param:BetaNamespaceToolParam">>,
                    <<"openai.types.beta.beta_tool_search_tool_param:BetaToolSearchToolParam">>,
                    <<"openai.types.beta.beta_web_search_preview_tool_param:BetaWebSearchPreviewToolParam">>,
                    <<"openai.types.beta.beta_apply_patch_tool_param:BetaApplyPatchToolParam">>
                ]}},
        <<"top_logprobs">> => raw,
        <<"top_p">> => raw,
        <<"truncation">> => raw,
        <<"user">> => raw
    };
fields(<<"openai.types.beta.beta_responses_client_event_param:ResponseCreateAccessPrograms">>) ->
    #{<<"cyber">> => raw};
fields(<<"openai.types.beta.beta_responses_client_event_param:ResponseCreateContextManagement">>) ->
    #{
        <<"type">> => raw,
        <<"compact_threshold">> => raw
    };
fields(<<"openai.types.beta.beta_responses_client_event_param:ResponseCreateImage">>) ->
    #{<<"context_compression">> => raw};
fields(<<"openai.types.beta.beta_responses_client_event_param:ResponseCreateModeration">>) ->
    #{
        <<"model">> => raw,
        <<"policy">> =>
            <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateModerationPolicy">>
    };
fields(<<"openai.types.beta.beta_responses_client_event_param:ResponseCreateModerationPolicy">>) ->
    #{
        <<"input">> =>
            <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateModerationPolicyInput">>,
        <<"output">> =>
            <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateModerationPolicyOutput">>
    };
fields(
    <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateModerationPolicyInput">>
) ->
    #{<<"mode">> => raw};
fields(
    <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateModerationPolicyOutput">>
) ->
    #{<<"mode">> => raw};
fields(<<"openai.types.beta.beta_responses_client_event_param:ResponseCreateMultiAgent">>) ->
    #{
        <<"enabled">> => raw,
        <<"max_concurrent_subagents">> => raw
    };
fields(<<"openai.types.beta.beta_responses_client_event_param:ResponseCreatePromptCacheOptions">>) ->
    #{
        <<"comparison_response_id">> => raw,
        <<"mode">> => raw,
        <<"prewarm">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.beta.beta_responses_client_event_param:ResponseCreateReasoning">>) ->
    #{
        <<"experimental">> => <<"openai.types.beta.response_create_params:ReasoningExperimental">>,
        <<"context">> => raw,
        <<"effort">> => raw,
        <<"generate_summary">> => raw,
        <<"mode">> => raw,
        <<"summary">> => raw
    };
fields(<<"openai.types.beta.beta_responses_client_event_param:ResponseCreateStreamOptions">>) ->
    #{<<"include_obfuscation">> => raw};
fields(
    <<"openai.types.beta.beta_responses_client_event_param:ResponseCreateToolChoiceBetaSpecificProgrammaticToolCallingParam">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.responses.response_conversation_param_param:ResponseConversationParamParam">>
) ->
    #{<<"id">> => raw};
fields(<<"openai.types.responses.response_input_param:AdditionalTools">>) ->
    #{
        <<"role">> => raw,
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.responses.function_tool_param:FunctionToolParam">>,
                    <<"openai.types.responses.file_search_tool_param:FileSearchToolParam">>,
                    <<"openai.types.responses.computer_tool_param:ComputerToolParam">>,
                    <<"openai.types.responses.computer_use_preview_tool_param:ComputerUsePreviewToolParam">>,
                    <<"openai.types.responses.web_search_tool_param:WebSearchToolParam">>,
                    <<"openai.types.responses.tool_param:Mcp">>,
                    <<"openai.types.responses.tool_param:CodeInterpreter">>,
                    <<"openai.types.responses.tool_param:ProgrammaticToolCalling">>,
                    <<"openai.types.responses.tool_param:ImageGeneration">>,
                    <<"openai.types.responses.tool_param:LocalShell">>,
                    <<"openai.types.responses.function_shell_tool_param:FunctionShellToolParam">>,
                    <<"openai.types.responses.custom_tool_param:CustomToolParam">>,
                    <<"openai.types.responses.namespace_tool_param:NamespaceToolParam">>,
                    <<"openai.types.responses.tool_search_tool_param:ToolSearchToolParam">>,
                    <<"openai.types.responses.web_search_preview_tool_param:WebSearchPreviewToolParam">>,
                    <<"openai.types.responses.apply_patch_tool_param:ApplyPatchToolParam">>
                ]}},
        <<"type">> => raw,
        <<"id">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ApplyPatchCall">>) ->
    #{
        <<"call_id">> => raw,
        <<"operation">> =>
            {union, [
                <<"openai.types.responses.response_input_param:ApplyPatchCallOperationCreateFile">>,
                <<"openai.types.responses.response_input_param:ApplyPatchCallOperationDeleteFile">>,
                <<"openai.types.responses.response_input_param:ApplyPatchCallOperationUpdateFile">>
            ]},
        <<"status">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_input_param:ApplyPatchCallCallerDirect">>,
                <<"openai.types.responses.response_input_param:ApplyPatchCallCallerProgram">>
            ]}
    };
fields(<<"openai.types.responses.response_input_param:ApplyPatchCallCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_param:ApplyPatchCallCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ApplyPatchCallOperationCreateFile">>) ->
    #{
        <<"diff">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ApplyPatchCallOperationDeleteFile">>) ->
    #{
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ApplyPatchCallOperationUpdateFile">>) ->
    #{
        <<"diff">> => raw,
        <<"path">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ApplyPatchCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_input_param:ApplyPatchCallOutputCallerDirect">>,
                <<"openai.types.responses.response_input_param:ApplyPatchCallOutputCallerProgram">>
            ]},
        <<"output">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ApplyPatchCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_param:ApplyPatchCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:CompactionTrigger">>) ->
    #{
        <<"type">> => raw,
        <<"id">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ComputerCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            <<"openai.types.responses.response_computer_tool_call_output_screenshot_param:ResponseComputerToolCallOutputScreenshotParam">>,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"acknowledged_safety_checks">> =>
            {list,
                <<"openai.types.responses.response_input_param:ComputerCallOutputAcknowledgedSafetyCheck">>},
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ComputerCallOutputAcknowledgedSafetyCheck">>) ->
    #{
        <<"id">> => raw,
        <<"code">> => raw,
        <<"message">> => raw
    };
fields(<<"openai.types.responses.response_input_param:FunctionCallOutput">>) ->
    #{
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.responses.response_input_text_content_param:ResponseInputTextContentParam">>,
                        <<"openai.types.responses.response_input_image_content_param:ResponseInputImageContentParam">>,
                        <<"openai.types.responses.response_input_file_content_param:ResponseInputFileContentParam">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_input_param:FunctionCallOutputCallerDirect">>,
                <<"openai.types.responses.response_input_param:FunctionCallOutputCallerProgram">>
            ]},
        <<"name">> => raw,
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_param:FunctionCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_param:FunctionCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ImageGenerationCall">>) ->
    #{
        <<"id">> => raw,
        <<"result">> => raw,
        <<"status">> => raw,
        <<"type">> => raw,
        <<"action">> => raw,
        <<"background">> => raw,
        <<"error">> => <<"openai.types.responses.response_input_param:ImageGenerationCallError">>,
        <<"output_format">> => raw,
        <<"quality">> => raw,
        <<"revised_prompt">> => raw,
        <<"size">> => raw,
        <<"svg_usage">> =>
            <<"openai.types.responses.response_input_param:ImageGenerationCallSvgUsage">>
    };
fields(<<"openai.types.responses.response_input_param:ImageGenerationCallError">>) ->
    #{
        <<"code">> => raw,
        <<"message">> => raw,
        <<"param">> => raw,
        <<"type">> => raw,
        <<"moderation_details">> =>
            <<"openai.types.responses.response_input_param:ImageGenerationCallErrorModerationDetails">>
    };
fields(<<"openai.types.responses.response_input_param:ImageGenerationCallErrorModerationDetails">>) ->
    #{
        <<"categories">> => {list, raw},
        <<"moderation_stage">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ImageGenerationCallSvgUsage">>) ->
    #{
        <<"input_tokens">> => raw,
        <<"model">> => raw,
        <<"output_tokens">> => raw,
        <<"reasoning_tokens">> => raw,
        <<"total_tokens">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ItemReference">>) ->
    #{
        <<"id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:LocalShellCall">>) ->
    #{
        <<"id">> => raw,
        <<"action">> => <<"openai.types.responses.response_input_param:LocalShellCallAction">>,
        <<"call_id">> => raw,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:LocalShellCallAction">>) ->
    #{
        <<"command">> => {list, raw},
        <<"env">> => raw,
        <<"type">> => raw,
        <<"timeout_ms">> => raw,
        <<"user">> => raw,
        <<"working_directory">> => raw
    };
fields(<<"openai.types.responses.response_input_param:LocalShellCallOutput">>) ->
    #{
        <<"id">> => raw,
        <<"output">> => raw,
        <<"type">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_param:McpApprovalRequest">>) ->
    #{
        <<"id">> => raw,
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:McpApprovalResponse">>) ->
    #{
        <<"approval_request_id">> => raw,
        <<"approve">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"reason">> => raw
    };
fields(<<"openai.types.responses.response_input_param:McpCall">>) ->
    #{
        <<"id">> => raw,
        <<"arguments">> => raw,
        <<"name">> => raw,
        <<"server_label">> => raw,
        <<"type">> => raw,
        <<"approval_request_id">> => raw,
        <<"error">> =>
            {union, [
                <<"openai.types.responses.mcp_tool_call_error_param:McpProtocolError">>,
                <<"openai.types.responses.mcp_tool_call_error_param:McpToolExecutionError">>,
                <<"openai.types.responses.mcp_tool_call_error_param:HTTPError">>
            ]},
        <<"output">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_param:McpListTools">>) ->
    #{
        <<"id">> => raw,
        <<"server_label">> => raw,
        <<"tools">> => {list, <<"openai.types.responses.response_input_param:McpListToolsTool">>},
        <<"type">> => raw,
        <<"error">> => raw
    };
fields(<<"openai.types.responses.response_input_param:McpListToolsTool">>) ->
    #{
        <<"input_schema">> => raw,
        <<"name">> => raw,
        <<"annotations">> => raw,
        <<"description">> => raw
    };
fields(<<"openai.types.responses.response_input_param:Message">>) ->
    #{
        <<"content">> =>
            {list,
                {union, [
                    <<"openai.types.responses.response_input_text_param:ResponseInputTextParam">>,
                    <<"openai.types.responses.response_input_image_param:ResponseInputImageParam">>,
                    <<"openai.types.responses.response_input_file_param:ResponseInputFileParam">>
                ]}},
        <<"role">> => raw,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:Program">>) ->
    #{
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"code">> => raw,
        <<"fingerprint">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ProgramOutput">>) ->
    #{
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"result">> => raw,
        <<"status">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ShellCall">>) ->
    #{
        <<"action">> => <<"openai.types.responses.response_input_param:ShellCallAction">>,
        <<"call_id">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_input_param:ShellCallCallerDirect">>,
                <<"openai.types.responses.response_input_param:ShellCallCallerProgram">>
            ]},
        <<"environment">> =>
            {union, [
                <<"openai.types.responses.local_environment_param:LocalEnvironmentParam">>,
                <<"openai.types.responses.container_reference_param:ContainerReferenceParam">>
            ]},
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ShellCallAction">>) ->
    #{
        <<"commands">> => {list, raw},
        <<"max_output_length">> => raw,
        <<"timeout_ms">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ShellCallCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_param:ShellCallCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ShellCallOutput">>) ->
    #{
        <<"call_id">> => raw,
        <<"output">> =>
            {list,
                <<"openai.types.responses.response_function_shell_call_output_content_param:ResponseFunctionShellCallOutputContentParam">>},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_input_param:ShellCallOutputCallerDirect">>,
                <<"openai.types.responses.response_input_param:ShellCallOutputCallerProgram">>
            ]},
        <<"max_output_length">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ShellCallOutputCallerDirect">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_param:ShellCallOutputCallerProgram">>) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_input_param:ToolSearchCall">>) ->
    #{
        <<"arguments">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"execution">> => raw,
        <<"status">> => raw
    };
fields(<<"openai.types.responses.response_text_config_param:ResponseTextConfigParam">>) ->
    #{
        <<"format">> =>
            {union, [
                <<"openai.types.shared_params.response_format_text:ResponseFormatText">>,
                <<"openai.types.responses.response_format_text_json_schema_config_param:ResponseFormatTextJSONSchemaConfigParam">>,
                <<"openai.types.shared_params.response_format_json_object:ResponseFormatJSONObject">>
            ]},
        <<"verbosity">> => raw
    };
fields(<<"openai.types.responses.responses_client_event_param:ResponseCreate">>) ->
    #{
        <<"type">> => raw,
        <<"background_options">> =>
            <<"openai.types.beta.response_create_params:BackgroundOptions">>,
        <<"storage_routing">> => <<"openai.types.beta.response_create_params:StorageRouting">>,
        <<"access_programs">> =>
            <<"openai.types.responses.responses_client_event_param:ResponseCreateAccessPrograms">>,
        <<"background">> => raw,
        <<"context_management">> =>
            {list,
                <<"openai.types.responses.responses_client_event_param:ResponseCreateContextManagement">>},
        <<"conversation">> =>
            {union, [
                raw,
                <<"openai.types.responses.response_conversation_param_param:ResponseConversationParamParam">>
            ]},
        <<"generate">> => raw,
        <<"image">> =>
            <<"openai.types.responses.responses_client_event_param:ResponseCreateImage">>,
        <<"include">> => {list, raw},
        <<"input">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.responses.easy_input_message_param:EasyInputMessageParam">>,
                        <<"openai.types.responses.response_input_param:Message">>,
                        <<"openai.types.responses.response_output_message_param:ResponseOutputMessageParam">>,
                        <<"openai.types.responses.response_file_search_tool_call_param:ResponseFileSearchToolCallParam">>,
                        <<"openai.types.responses.response_computer_tool_call_param:ResponseComputerToolCallParam">>,
                        <<"openai.types.responses.response_input_param:ComputerCallOutput">>,
                        <<"openai.types.responses.response_function_web_search_param:ResponseFunctionWebSearchParam">>,
                        <<"openai.types.responses.response_function_tool_call_param:ResponseFunctionToolCallParam">>,
                        <<"openai.types.responses.response_input_param:FunctionCallOutput">>,
                        <<"openai.types.responses.response_input_param:ToolSearchCall">>,
                        <<"openai.types.responses.response_tool_search_output_item_param_param:ResponseToolSearchOutputItemParamParam">>,
                        <<"openai.types.responses.response_input_param:AdditionalTools">>,
                        <<"openai.types.responses.response_configuration_update_item_param_param:ResponseConfigurationUpdateItemParamParam">>,
                        <<"openai.types.responses.response_reasoning_item_param:ResponseReasoningItemParam">>,
                        <<"openai.types.responses.response_compaction_item_param_param:ResponseCompactionItemParamParam">>,
                        <<"openai.types.responses.response_input_param:ImageGenerationCall">>,
                        <<"openai.types.responses.response_code_interpreter_tool_call_param:ResponseCodeInterpreterToolCallParam">>,
                        <<"openai.types.responses.response_input_param:LocalShellCall">>,
                        <<"openai.types.responses.response_input_param:LocalShellCallOutput">>,
                        <<"openai.types.responses.response_input_param:ShellCall">>,
                        <<"openai.types.responses.response_input_param:ShellCallOutput">>,
                        <<"openai.types.responses.response_input_param:ApplyPatchCall">>,
                        <<"openai.types.responses.response_input_param:ApplyPatchCallOutput">>,
                        <<"openai.types.responses.response_input_param:McpListTools">>,
                        <<"openai.types.responses.response_input_param:McpApprovalRequest">>,
                        <<"openai.types.responses.response_input_param:McpApprovalResponse">>,
                        <<"openai.types.responses.response_input_param:McpCall">>,
                        <<"openai.types.responses.response_custom_tool_call_output_param:ResponseCustomToolCallOutputParam">>,
                        <<"openai.types.responses.response_custom_tool_call_param:ResponseCustomToolCallParam">>,
                        <<"openai.types.responses.response_input_param:CompactionTrigger">>,
                        <<"openai.types.responses.response_input_param:ItemReference">>,
                        <<"openai.types.responses.response_input_param:Program">>,
                        <<"openai.types.responses.response_input_param:ProgramOutput">>
                    ]}}
            ]},
        <<"instructions">> => raw,
        <<"max_output_tokens">> => raw,
        <<"max_tool_calls">> => raw,
        <<"metadata">> => raw,
        <<"model">> => raw,
        <<"moderation">> =>
            <<"openai.types.responses.responses_client_event_param:ResponseCreateModeration">>,
        <<"parallel_tool_calls">> => raw,
        <<"previous_response_id">> => raw,
        <<"prompt">> => <<"openai.types.responses.response_prompt_param:ResponsePromptParam">>,
        <<"prompt_cache_key">> => raw,
        <<"prompt_cache_options">> =>
            <<"openai.types.responses.responses_client_event_param:ResponseCreatePromptCacheOptions">>,
        <<"prompt_cache_retention">> => raw,
        <<"reasoning">> => <<"openai.types.shared_params.reasoning:Reasoning">>,
        <<"safety_identifier">> => raw,
        <<"service_tier">> => raw,
        <<"store">> => raw,
        <<"stream">> => raw,
        <<"stream_id">> => raw,
        <<"stream_options">> =>
            <<"openai.types.responses.responses_client_event_param:ResponseCreateStreamOptions">>,
        <<"temperature">> => raw,
        <<"text">> =>
            <<"openai.types.responses.response_text_config_param:ResponseTextConfigParam">>,
        <<"tool_choice">> =>
            {union, [
                raw,
                <<"openai.types.responses.tool_choice_allowed_param:ToolChoiceAllowedParam">>,
                <<"openai.types.responses.tool_choice_types_param:ToolChoiceTypesParam">>,
                <<"openai.types.responses.tool_choice_function_param:ToolChoiceFunctionParam">>,
                <<"openai.types.responses.tool_choice_mcp_param:ToolChoiceMcpParam">>,
                <<"openai.types.responses.tool_choice_custom_param:ToolChoiceCustomParam">>,
                <<"openai.types.responses.responses_client_event_param:ResponseCreateToolChoiceSpecificProgrammaticToolCallingParam">>,
                <<"openai.types.responses.tool_choice_apply_patch_param:ToolChoiceApplyPatchParam">>,
                <<"openai.types.responses.tool_choice_shell_param:ToolChoiceShellParam">>
            ]},
        <<"tools">> =>
            {list,
                {union, [
                    <<"openai.types.responses.function_tool_param:FunctionToolParam">>,
                    <<"openai.types.responses.file_search_tool_param:FileSearchToolParam">>,
                    <<"openai.types.responses.computer_tool_param:ComputerToolParam">>,
                    <<"openai.types.responses.computer_use_preview_tool_param:ComputerUsePreviewToolParam">>,
                    <<"openai.types.responses.web_search_tool_param:WebSearchToolParam">>,
                    <<"openai.types.responses.tool_param:Mcp">>,
                    <<"openai.types.responses.tool_param:CodeInterpreter">>,
                    <<"openai.types.responses.tool_param:ProgrammaticToolCalling">>,
                    <<"openai.types.responses.tool_param:ImageGeneration">>,
                    <<"openai.types.responses.tool_param:LocalShell">>,
                    <<"openai.types.responses.function_shell_tool_param:FunctionShellToolParam">>,
                    <<"openai.types.responses.custom_tool_param:CustomToolParam">>,
                    <<"openai.types.responses.namespace_tool_param:NamespaceToolParam">>,
                    <<"openai.types.responses.tool_search_tool_param:ToolSearchToolParam">>,
                    <<"openai.types.responses.web_search_preview_tool_param:WebSearchPreviewToolParam">>,
                    <<"openai.types.responses.apply_patch_tool_param:ApplyPatchToolParam">>
                ]}},
        <<"top_logprobs">> => raw,
        <<"top_p">> => raw,
        <<"truncation">> => raw,
        <<"user">> => raw
    };
fields(<<"openai.types.responses.responses_client_event_param:ResponseCreateAccessPrograms">>) ->
    #{<<"cyber">> => raw};
fields(<<"openai.types.responses.responses_client_event_param:ResponseCreateContextManagement">>) ->
    #{
        <<"type">> => raw,
        <<"compact_threshold">> => raw
    };
fields(<<"openai.types.responses.responses_client_event_param:ResponseCreateImage">>) ->
    #{<<"context_compression">> => raw};
fields(<<"openai.types.responses.responses_client_event_param:ResponseCreateModeration">>) ->
    #{
        <<"model">> => raw,
        <<"policy">> =>
            <<"openai.types.responses.responses_client_event_param:ResponseCreateModerationPolicy">>
    };
fields(<<"openai.types.responses.responses_client_event_param:ResponseCreateModerationPolicy">>) ->
    #{
        <<"input">> =>
            <<"openai.types.responses.responses_client_event_param:ResponseCreateModerationPolicyInput">>,
        <<"output">> =>
            <<"openai.types.responses.responses_client_event_param:ResponseCreateModerationPolicyOutput">>
    };
fields(
    <<"openai.types.responses.responses_client_event_param:ResponseCreateModerationPolicyInput">>
) ->
    #{<<"mode">> => raw};
fields(
    <<"openai.types.responses.responses_client_event_param:ResponseCreateModerationPolicyOutput">>
) ->
    #{<<"mode">> => raw};
fields(<<"openai.types.responses.responses_client_event_param:ResponseCreatePromptCacheOptions">>) ->
    #{
        <<"comparison_response_id">> => raw,
        <<"mode">> => raw,
        <<"prewarm">> => raw,
        <<"ttl">> => raw
    };
fields(<<"openai.types.responses.responses_client_event_param:ResponseCreateStreamOptions">>) ->
    #{<<"include_obfuscation">> => raw};
fields(
    <<"openai.types.responses.responses_client_event_param:ResponseCreateToolChoiceSpecificProgrammaticToolCallingParam">>
) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.tool_choice_allowed_param:ToolChoiceAllowedParam">>) ->
    #{
        <<"mode">> => raw,
        <<"tools">> => {list, raw},
        <<"type">> => raw
    };
fields(<<"openai.types.responses.tool_choice_apply_patch_param:ToolChoiceApplyPatchParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.tool_choice_custom_param:ToolChoiceCustomParam">>) ->
    #{
        <<"name">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.tool_choice_shell_param:ToolChoiceShellParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.tool_choice_types_param:ToolChoiceTypesParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.shared_params.reasoning:Reasoning">>) ->
    #{
        <<"experimental">> => <<"openai.types.shared_params.reasoning:Experimental">>,
        <<"context">> => raw,
        <<"effort">> => raw,
        <<"generate_summary">> => raw,
        <<"mode">> => raw,
        <<"summary">> => raw
    };
fields(<<"openai.types.beta.beta_response_inject_event_param:BetaResponseInjectEventParam">>) ->
    #{
        <<"input">> =>
            {list,
                {union, [
                    <<"openai.types.beta.beta_easy_input_message_param:BetaEasyInputMessageParam">>,
                    <<"openai.types.beta.beta_response_input_item_param:Message">>,
                    <<"openai.types.beta.beta_response_output_message_param:BetaResponseOutputMessageParam">>,
                    <<"openai.types.beta.beta_response_file_search_tool_call_param:BetaResponseFileSearchToolCallParam">>,
                    <<"openai.types.beta.beta_response_computer_tool_call_param:BetaResponseComputerToolCallParam">>,
                    <<"openai.types.beta.beta_response_input_item_param:ComputerCallOutput">>,
                    <<"openai.types.beta.beta_response_function_web_search_param:BetaResponseFunctionWebSearchParam">>,
                    <<"openai.types.beta.beta_response_function_tool_call_param:BetaResponseFunctionToolCallParam">>,
                    <<"openai.types.beta.beta_response_input_item_param:FunctionCallOutput">>,
                    <<"openai.types.beta.beta_response_input_item_param:AgentMessage">>,
                    <<"openai.types.beta.beta_response_input_item_param:MultiAgentCall">>,
                    <<"openai.types.beta.beta_response_input_item_param:MultiAgentCallOutput">>,
                    <<"openai.types.beta.beta_response_input_item_param:ToolSearchCall">>,
                    <<"openai.types.beta.beta_response_tool_search_output_item_param_param:BetaResponseToolSearchOutputItemParamParam">>,
                    <<"openai.types.beta.beta_response_input_item_param:AdditionalTools">>,
                    <<"openai.types.beta.beta_response_configuration_update_item_param_param:BetaResponseConfigurationUpdateItemParamParam">>,
                    <<"openai.types.beta.beta_response_reasoning_item_param:BetaResponseReasoningItemParam">>,
                    <<"openai.types.beta.beta_response_compaction_item_param_param:BetaResponseCompactionItemParamParam">>,
                    <<"openai.types.beta.beta_response_input_item_param:ImageGenerationCall">>,
                    <<"openai.types.beta.beta_response_code_interpreter_tool_call_param:BetaResponseCodeInterpreterToolCallParam">>,
                    <<"openai.types.beta.beta_response_input_item_param:LocalShellCall">>,
                    <<"openai.types.beta.beta_response_input_item_param:LocalShellCallOutput">>,
                    <<"openai.types.beta.beta_response_input_item_param:ShellCall">>,
                    <<"openai.types.beta.beta_response_input_item_param:ShellCallOutput">>,
                    <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCall">>,
                    <<"openai.types.beta.beta_response_input_item_param:ApplyPatchCallOutput">>,
                    <<"openai.types.beta.beta_response_input_item_param:McpListTools">>,
                    <<"openai.types.beta.beta_response_input_item_param:McpApprovalRequest">>,
                    <<"openai.types.beta.beta_response_input_item_param:McpApprovalResponse">>,
                    <<"openai.types.beta.beta_response_input_item_param:McpCall">>,
                    <<"openai.types.beta.beta_response_custom_tool_call_output_param:BetaResponseCustomToolCallOutputParam">>,
                    <<"openai.types.beta.beta_response_custom_tool_call_param:BetaResponseCustomToolCallParam">>,
                    <<"openai.types.beta.beta_response_input_item_param:CompactionTrigger">>,
                    <<"openai.types.beta.beta_response_input_item_param:ItemReference">>,
                    <<"openai.types.beta.beta_response_input_item_param:Program">>,
                    <<"openai.types.beta.beta_response_input_item_param:ProgramOutput">>
                ]}},
        <<"response_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_steer_event_param:BetaResponseSteerEventParam">>) ->
    #{
        <<"input">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListMessage">>,
                        <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListFunctionCallOutput">>
                    ]}}
            ]},
        <<"previous_response_id">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListFunctionCallOutput">>
) ->
    #{
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.beta.beta_response_input_text_content_param:BetaResponseInputTextContentParam">>,
                        <<"openai.types.beta.beta_response_input_image_content_param:BetaResponseInputImageContentParam">>,
                        <<"openai.types.beta.beta_response_input_file_content_param:BetaResponseInputFileContentParam">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListFunctionCallOutputAgent">>,
        <<"call_id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListFunctionCallOutputCallerDirect">>,
                <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListFunctionCallOutputCallerProgram">>
            ]},
        <<"name">> => raw,
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListFunctionCallOutputAgent">>
) ->
    #{<<"agent_name">> => raw};
fields(
    <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListFunctionCallOutputCallerDirect">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListFunctionCallOutputCallerProgram">>
) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListMessage">>) ->
    #{
        <<"content">> =>
            {union, [
                {list,
                    {union, [
                        <<"openai.types.beta.beta_response_input_text_content_param:BetaResponseInputTextContentParam">>,
                        <<"openai.types.beta.beta_response_input_image_content_param:BetaResponseInputImageContentParam">>,
                        <<"openai.types.beta.beta_response_input_file_content_param:BetaResponseInputFileContentParam">>
                    ]}},
                raw
            ]},
        <<"role">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"agent">> =>
            <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListMessageAgent">>,
        <<"status">> => raw
    };
fields(
    <<"openai.types.beta.beta_response_steer_input_param:ResponseSteerInputItemListMessageAgent">>
) ->
    #{<<"agent_name">> => raw};
fields(<<"openai.types.responses.response_steer_event_param:ResponseSteerEventParam">>) ->
    #{
        <<"input">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.responses.response_steer_input_param:ResponseSteerInputItemListMessage">>,
                        <<"openai.types.responses.response_steer_input_param:ResponseSteerInputItemListFunctionCallOutput">>
                    ]}}
            ]},
        <<"previous_response_id">> => raw,
        <<"type">> => raw
    };
fields(
    <<"openai.types.responses.response_steer_input_param:ResponseSteerInputItemListFunctionCallOutput">>
) ->
    #{
        <<"output">> =>
            {union, [
                raw,
                {list,
                    {union, [
                        <<"openai.types.responses.response_input_text_content_param:ResponseInputTextContentParam">>,
                        <<"openai.types.responses.response_input_image_content_param:ResponseInputImageContentParam">>,
                        <<"openai.types.responses.response_input_file_content_param:ResponseInputFileContentParam">>
                    ]}}
            ]},
        <<"type">> => raw,
        <<"id">> => raw,
        <<"call_id">> => raw,
        <<"caller">> =>
            {union, [
                <<"openai.types.responses.response_steer_input_param:ResponseSteerInputItemListFunctionCallOutputCallerDirect">>,
                <<"openai.types.responses.response_steer_input_param:ResponseSteerInputItemListFunctionCallOutputCallerProgram">>
            ]},
        <<"name">> => raw,
        <<"namespace">> => raw,
        <<"status">> => raw
    };
fields(
    <<"openai.types.responses.response_steer_input_param:ResponseSteerInputItemListFunctionCallOutputCallerDirect">>
) ->
    #{<<"type">> => raw};
fields(
    <<"openai.types.responses.response_steer_input_param:ResponseSteerInputItemListFunctionCallOutputCallerProgram">>
) ->
    #{
        <<"caller_id">> => raw,
        <<"type">> => raw
    };
fields(<<"openai.types.responses.response_steer_input_param:ResponseSteerInputItemListMessage">>) ->
    #{
        <<"content">> =>
            {union, [
                {list,
                    {union, [
                        <<"openai.types.responses.response_input_text_content_param:ResponseInputTextContentParam">>,
                        <<"openai.types.responses.response_input_image_content_param:ResponseInputImageContentParam">>,
                        <<"openai.types.responses.response_input_file_content_param:ResponseInputFileContentParam">>
                    ]}},
                raw
            ]},
        <<"role">> => raw,
        <<"type">> => raw,
        <<"id">> => raw,
        <<"status">> => raw
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolMcpAllowedToolsLiveMCPToolFilterParam">>
) ->
    #{<<"read_only">> => raw, <<"tool_names">> => {list, raw}};
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolMcpRequireApprovalLiveMCPRequireApprovalFilterParam">>
) ->
    #{
        <<"always">> =>
            <<"openai.types.live.responses_delegation_config_param:ToolMcpRequireApprovalLiveMCPRequireApprovalFilterParamAlways">>,
        <<"never">> =>
            <<"openai.types.live.responses_delegation_config_param:ToolMcpRequireApprovalLiveMCPRequireApprovalFilterParamNever">>
    };
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolMcpRequireApprovalLiveMCPRequireApprovalFilterParamAlways">>
) ->
    fields(
        <<"openai.types.live.responses_delegation_config_param:ToolMcpAllowedToolsLiveMCPToolFilterParam">>
    );
fields(
    <<"openai.types.live.responses_delegation_config_param:ToolMcpRequireApprovalLiveMCPRequireApprovalFilterParamNever">>
) ->
    fields(
        <<"openai.types.live.responses_delegation_config_param:ToolMcpAllowedToolsLiveMCPToolFilterParam">>
    );
fields(
    <<"openai.types.responses.response_content_part_buffer_create_event_param:ResponseContentPartBufferCreateEventParam">>
) ->
    #{
        <<"buffer_id">> => raw,
        <<"stream_id">> => raw,
        <<"type">> => raw,
        <<"content">> =>
            <<"openai.types.responses.response_content_part_buffer_audio_param:ResponseContentPartBufferAudioParam">>
    };
fields(
    <<"openai.types.responses.response_content_part_buffer_audio_param:ResponseContentPartBufferAudioParam">>
) ->
    #{
        <<"type">> => raw,
        <<"format">> =>
            {union, [
                <<"openai.types.responses.response_input_audio_format_param:EncodedAudioFormatParam">>,
                <<"openai.types.responses.response_input_audio_format_param:RawAudioFormatParam">>
            ]}
    };
fields(<<"openai.types.responses.response_input_audio_format_param:EncodedAudioFormatParam">>) ->
    #{<<"type">> => raw};
fields(<<"openai.types.responses.response_input_audio_format_param:RawAudioFormatParam">>) ->
    #{<<"type">> => raw, <<"sample_rate">> => raw};
fields(
    <<"openai.types.responses.response_content_part_buffer_append_event_param:ResponseContentPartBufferAppendEventParam">>
) ->
    #{<<"buffer_id">> => raw, <<"stream_id">> => raw, <<"type">> => raw, <<"data">> => raw};
fields(
    <<"openai.types.responses.response_content_part_buffer_delete_event_param:ResponseContentPartBufferDeleteEventParam">>
) ->
    #{<<"buffer_id">> => raw, <<"stream_id">> => raw, <<"type">> => raw};
fields(_) ->
    #{}.

%% Only these new resource identities use unlimited-by-default buffered Body
%% materialization. Existing generic Client/Page/text contracts are unchanged.
-doc "Check whether a schema produces a projected resource value.".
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
        vector_store_file_batch,
        completion,
        container_create_response,
        container_list_response,
        container_retrieve_response,
        file_create_response,
        file_list_response,
        file_retrieve_response,
        content_provenance_check,
        conversation,
        conversation_deleted_resource,
        conversation_item_list,
        conversation_item,
        decision,
        live_create_response,
        session_fork_response,
        client_secret_create_response,
        realtime_translation_client_secret_create_response,
        safety_alert,
        safety_case,
        skill,
        deleted_skill,
        skill_version,
        beta_agents_create,
        beta_agents_delete,
        beta_agents_list,
        beta_agents_retrieve,
        beta_agents_update,
        beta_agents_automations_create,
        beta_agents_automations_delete,
        beta_agents_automations_list,
        beta_agents_automations_pause,
        beta_agents_automations_resume,
        beta_agents_automations_retrieve,
        beta_agents_automations_update,
        beta_agents_automations_invocations_create,
        beta_agents_automations_invocations_list,
        beta_agents_automations_invocations_retrieve,
        beta_agents_environments_create,
        beta_agents_environments_list,
        beta_agents_environments_retrieve,
        beta_agents_environments_files_create,
        beta_agents_environments_files_list,
        beta_agents_environments_templates_create,
        beta_agents_environments_templates_delete,
        beta_agents_environments_templates_list,
        beta_agents_environments_templates_retrieve,
        beta_agents_environments_templates_update,
        beta_agents_sessions_create,
        beta_agents_sessions_delete,
        beta_agents_sessions_list,
        beta_agents_sessions_retrieve,
        beta_agents_sessions_update,
        beta_agents_sessions_artifacts_delete,
        beta_agents_sessions_artifacts_list,
        beta_agents_sessions_artifacts_retrieve,
        beta_agents_sessions_events_stream,
        beta_agents_sessions_items_list,
        beta_agents_sessions_subagents_list,
        beta_agents_sessions_subagents_retrieve,
        beta_agents_sessions_subagents_items_list,
        beta_agents_sessions_subagents_turns_list,
        beta_agents_sessions_subagents_turns_retrieve,
        beta_agents_sessions_subagents_turns_items_list,
        beta_agents_sessions_traces_list,
        beta_agents_sessions_turns_list,
        beta_agents_sessions_turns_retrieve,
        beta_agents_sessions_turns_items_list,
        beta_agents_vaults_create,
        beta_agents_vaults_delete,
        beta_agents_vaults_list,
        beta_agents_vaults_retrieve,
        beta_agents_vaults_update,
        beta_agents_vaults_credentials_create,
        beta_agents_vaults_credentials_delete,
        beta_agents_vaults_credentials_list,
        beta_agents_vaults_credentials_retrieve,
        beta_agents_vaults_credentials_update,
        beta_chatkit_sessions_cancel,
        beta_chatkit_sessions_create,
        beta_chatkit_threads_delete,
        beta_chatkit_threads_list,
        beta_chatkit_threads_list_items,
        beta_chatkit_threads_retrieve,
        beta_responses_cancel,
        beta_responses_compact,
        beta_responses_create,
        beta_responses_retrieve,
        beta_responses_input_items_list,
        beta_responses_input_tokens_count,
        beta_agent_event,
        beta_response_event,
        webhooks_create,
        admin_text_watermarking,
        admin_projects_text_watermarking,
        admin_health_rule,
        admin_health_rule_deleted,
        admin_health_alert,
        admin_health_rules_list,
        beta_agents_memory_store,
        beta_agents_memory_stores_list,
        beta_agents_history_store,
        beta_agents_history_stores_list,
        beta_agents_history_store_deleted,
        beta_agents_history_stores_sessions_list,
        beta_agents_memory_note,
        beta_agents_memory_notes_list,
        beta_agents_memory_note_deleted,
        beta_agents_outcome_evaluation,
        beta_agents_outcome_evaluations_list,
        admin_webhooks_create,
        admin_webhooks_retrieve,
        admin_webhooks_update,
        admin_webhooks_list,
        admin_webhooks_delete,
        admin_webhooks_rotate_secret,
        admin_webhooks_test,
        admin_webhooks_event_types_list,
        webhooks_delete,
        webhooks_list,
        webhooks_retrieve,
        webhooks_rotate_secret,
        webhooks_test,
        webhooks_update,
        webhooks_event_types_list,
        webhook_event,
        deleted_skill_version,
        admin_admin_api_keys_create,
        admin_admin_api_keys_delete,
        admin_admin_api_keys_list,
        admin_admin_api_keys_retrieve,
        admin_audit_logs_list,
        admin_certificates_activate,
        admin_certificates_create,
        admin_certificates_deactivate,
        admin_certificates_delete,
        admin_certificates_list,
        admin_certificates_retrieve,
        admin_certificates_update,
        admin_data_retention_retrieve,
        admin_data_retention_update,
        admin_external_keys_create,
        admin_external_keys_delete,
        admin_external_keys_list,
        admin_external_keys_retrieve,
        admin_external_keys_validate,
        admin_external_storage_create,
        admin_external_storage_delete,
        admin_external_storage_list,
        admin_external_storage_retrieve,
        admin_external_storage_validate,
        admin_groups_create,
        admin_groups_delete,
        admin_groups_list,
        admin_groups_retrieve,
        admin_groups_update,
        admin_groups_roles_create,
        admin_groups_roles_delete,
        admin_groups_roles_list,
        admin_groups_roles_retrieve,
        admin_groups_users_create,
        admin_groups_users_delete,
        admin_groups_users_list,
        admin_groups_users_retrieve,
        admin_invites_create,
        admin_invites_delete,
        admin_invites_list,
        admin_invites_retrieve,
        admin_projects_archive,
        admin_projects_create,
        admin_projects_list,
        admin_projects_retrieve,
        admin_projects_update,
        admin_projects_api_keys_delete,
        admin_projects_api_keys_list,
        admin_projects_api_keys_retrieve,
        admin_projects_api_keys_update,
        admin_projects_certificates_activate,
        admin_projects_certificates_deactivate,
        admin_projects_certificates_list,
        admin_projects_data_retention_retrieve,
        admin_projects_data_retention_update,
        admin_projects_groups_create,
        admin_projects_groups_delete,
        admin_projects_groups_list,
        admin_projects_groups_retrieve,
        admin_projects_groups_roles_create,
        admin_projects_groups_roles_delete,
        admin_projects_groups_roles_list,
        admin_projects_groups_roles_retrieve,
        admin_projects_hosted_tool_permissions_retrieve,
        admin_projects_hosted_tool_permissions_update,
        admin_projects_model_permissions_delete,
        admin_projects_model_permissions_retrieve,
        admin_projects_model_permissions_update,
        admin_projects_rate_limits_list_rate_limits,
        admin_projects_rate_limits_update_rate_limit,
        admin_projects_roles_create,
        admin_projects_roles_delete,
        admin_projects_roles_list,
        admin_projects_roles_retrieve,
        admin_projects_roles_update,
        admin_projects_service_accounts_create,
        admin_projects_service_accounts_delete,
        admin_projects_service_accounts_list,
        admin_projects_service_accounts_retrieve,
        admin_projects_service_accounts_update,
        admin_projects_service_accounts_api_keys_create,
        admin_projects_service_tier_settings_retrieve,
        admin_projects_service_tier_settings_update,
        admin_projects_spend_alerts_create,
        admin_projects_spend_alerts_delete,
        admin_projects_spend_alerts_list,
        admin_projects_spend_alerts_retrieve,
        admin_projects_spend_alerts_update,
        admin_projects_spend_limit_delete,
        admin_projects_spend_limit_retrieve,
        admin_projects_spend_limit_update,
        admin_projects_users_create,
        admin_projects_users_delete,
        admin_projects_users_list,
        admin_projects_users_retrieve,
        admin_projects_users_update,
        admin_projects_users_roles_create,
        admin_projects_users_roles_delete,
        admin_projects_users_roles_list,
        admin_projects_users_roles_retrieve,
        admin_roles_create,
        admin_roles_delete,
        admin_roles_list,
        admin_roles_retrieve,
        admin_roles_update,
        admin_spend_alerts_create,
        admin_spend_alerts_delete,
        admin_spend_alerts_list,
        admin_spend_alerts_retrieve,
        admin_spend_alerts_update,
        admin_spend_limit_delete,
        admin_spend_limit_retrieve,
        admin_spend_limit_update,
        admin_usage_audio_speeches,
        admin_usage_audio_transcriptions,
        admin_usage_code_interpreter_sessions,
        admin_usage_completions,
        admin_usage_costs,
        admin_usage_decisions,
        admin_usage_embeddings,
        admin_usage_file_search_calls,
        admin_usage_images,
        admin_usage_moderations,
        admin_usage_vector_stores,
        admin_usage_web_search_calls,
        admin_users_delete,
        admin_users_list,
        admin_users_retrieve,
        admin_users_update,
        admin_users_roles_create,
        admin_users_roles_delete,
        admin_users_roles_list,
        admin_users_roles_retrieve,
        admin_workload_identity_providers_create,
        admin_workload_identity_providers_delete,
        admin_workload_identity_providers_list,
        admin_workload_identity_providers_retrieve,
        admin_workload_identity_providers_update,
        admin_workload_identity_providers_federation_rules_create,
        admin_workload_identity_providers_federation_rules_delete,
        admin_workload_identity_providers_federation_rules_list,
        admin_workload_identity_providers_federation_rules_retrieve,
        admin_workload_identity_providers_federation_rules_update
    ]).
