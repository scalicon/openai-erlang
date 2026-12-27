%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_page).

-moduledoc "Immutable pages and explicit lazy traversal over the existing Client pipeline. No Page process or prefetch.".

-export([
    request/3,
    resource_request/4,
    from_response/2,
    merge_info/2,
    items/1,
    metadata/1,
    has_next_page/1,
    next_page_info/1,
    get_next_page/1,
    fold/3,
    fold_pages/3,
    to_map/1, to_map/2,
    to_json/1, to_json/2
]).

-export_type([page/0, kind/0, item_mode/0, info/0, options/0, resource_options/0, result/0]).

%% Collection URL, item descriptor and finite named query keys. Page kind still
%% follows the established item_mode mapping; continuations retain effective options.
-type page_endpoint() :: #{
    path := binary(),
    item_mode := item_mode(),
    allowed_query_params := [atom()]
}.

-doc "Pagination strategy used to derive the next request.".
-type kind() :: single | cursor | conversation_cursor | next_cursor | token.
-doc "Decoder selected for each entry of a page.".
-type item_mode() ::
    webhooks_list
    | admin_webhooks_list
    | admin_health_rules_list
    | beta_agents_memory_stores_list
    | beta_agents_history_stores_list
    | beta_agents_history_stores_sessions_list
    | beta_agents_memory_notes_list
    | beta_agents_outcome_evaluations_list
    | beta_agent_event
    | beta_response_event
    | beta_agents_create
    | beta_agents_delete
    | beta_agents_list
    | beta_agents_retrieve
    | beta_agents_update
    | beta_agents_automations_create
    | beta_agents_automations_delete
    | beta_agents_automations_list
    | beta_agents_automations_pause
    | beta_agents_automations_resume
    | beta_agents_automations_retrieve
    | beta_agents_automations_update
    | beta_agents_automations_invocations_create
    | beta_agents_automations_invocations_list
    | beta_agents_automations_invocations_retrieve
    | beta_agents_environments_create
    | beta_agents_environments_list
    | beta_agents_environments_retrieve
    | beta_agents_environments_files_create
    | beta_agents_environments_files_list
    | beta_agents_environments_templates_create
    | beta_agents_environments_templates_delete
    | beta_agents_environments_templates_list
    | beta_agents_environments_templates_retrieve
    | beta_agents_environments_templates_update
    | beta_agents_sessions_create
    | beta_agents_sessions_delete
    | beta_agents_sessions_list
    | beta_agents_sessions_retrieve
    | beta_agents_sessions_update
    | beta_agents_sessions_artifacts_delete
    | beta_agents_sessions_artifacts_list
    | beta_agents_sessions_artifacts_retrieve
    | beta_agents_sessions_events_stream
    | beta_agents_sessions_items_list
    | beta_agents_sessions_subagents_list
    | beta_agents_sessions_subagents_retrieve
    | beta_agents_sessions_subagents_items_list
    | beta_agents_sessions_subagents_turns_list
    | beta_agents_sessions_subagents_turns_retrieve
    | beta_agents_sessions_subagents_turns_items_list
    | beta_agents_sessions_traces_list
    | beta_agents_sessions_turns_list
    | beta_agents_sessions_turns_retrieve
    | beta_agents_sessions_turns_items_list
    | beta_agents_vaults_create
    | beta_agents_vaults_delete
    | beta_agents_vaults_list
    | beta_agents_vaults_retrieve
    | beta_agents_vaults_update
    | beta_agents_vaults_credentials_create
    | beta_agents_vaults_credentials_delete
    | beta_agents_vaults_credentials_list
    | beta_agents_vaults_credentials_retrieve
    | beta_agents_vaults_credentials_update
    | beta_chatkit_sessions_cancel
    | beta_chatkit_sessions_create
    | beta_chatkit_threads_delete
    | beta_chatkit_threads_list
    | beta_chatkit_threads_list_items
    | beta_chatkit_threads_retrieve
    | beta_responses_cancel
    | beta_responses_compact
    | beta_responses_create
    | beta_responses_retrieve
    | beta_responses_input_items_list
    | beta_responses_input_tokens_count
    | json
    | chat_completion
    | chat_completion_store_message
    | response_item
    | file_object
    | model
    | voice_consent
    | batch
    | grader_run_response
    | grader_validate_response
    | permission_create_response
    | permission_retrieve_response
    | permission_list_response
    | permission_delete_response
    | fine_tuning_job
    | fine_tuning_job_event
    | fine_tuning_job_checkpoint
    | vector_store
    | vector_store_deleted
    | vector_store_search_response
    | vector_store_file
    | vector_store_file_deleted
    | file_content_response
    | vector_store_file_batch
    | completion
    | container_create_response
    | container_list_response
    | container_retrieve_response
    | file_create_response
    | file_list_response
    | file_retrieve_response
    | content_provenance_check
    | conversation
    | conversation_deleted_resource
    | conversation_item_list
    | conversation_item
    | decision
    | live_create_response
    | session_fork_response
    | client_secret_create_response
    | realtime_translation_client_secret_create_response
    | safety_alert
    | safety_case
    | skill
    | deleted_skill
    | skill_version
    | deleted_skill_version
    | admin_admin_api_keys_create
    | admin_admin_api_keys_delete
    | admin_admin_api_keys_list
    | admin_admin_api_keys_retrieve
    | admin_audit_logs_list
    | admin_certificates_activate
    | admin_certificates_create
    | admin_certificates_deactivate
    | admin_certificates_delete
    | admin_certificates_list
    | admin_certificates_retrieve
    | admin_certificates_update
    | admin_data_retention_retrieve
    | admin_data_retention_update
    | admin_external_keys_create
    | admin_external_keys_delete
    | admin_external_keys_list
    | admin_external_keys_retrieve
    | admin_external_keys_validate
    | admin_external_storage_create
    | admin_external_storage_delete
    | admin_external_storage_list
    | admin_external_storage_retrieve
    | admin_external_storage_validate
    | admin_groups_create
    | admin_groups_delete
    | admin_groups_list
    | admin_groups_retrieve
    | admin_groups_update
    | admin_groups_roles_create
    | admin_groups_roles_delete
    | admin_groups_roles_list
    | admin_groups_roles_retrieve
    | admin_groups_users_create
    | admin_groups_users_delete
    | admin_groups_users_list
    | admin_groups_users_retrieve
    | admin_invites_create
    | admin_invites_delete
    | admin_invites_list
    | admin_invites_retrieve
    | admin_projects_archive
    | admin_projects_create
    | admin_projects_list
    | admin_projects_retrieve
    | admin_projects_update
    | admin_projects_api_keys_delete
    | admin_projects_api_keys_list
    | admin_projects_api_keys_retrieve
    | admin_projects_api_keys_update
    | admin_projects_certificates_activate
    | admin_projects_certificates_deactivate
    | admin_projects_certificates_list
    | admin_projects_data_retention_retrieve
    | admin_projects_data_retention_update
    | admin_projects_groups_create
    | admin_projects_groups_delete
    | admin_projects_groups_list
    | admin_projects_groups_retrieve
    | admin_projects_groups_roles_create
    | admin_projects_groups_roles_delete
    | admin_projects_groups_roles_list
    | admin_projects_groups_roles_retrieve
    | admin_projects_hosted_tool_permissions_retrieve
    | admin_projects_hosted_tool_permissions_update
    | admin_projects_model_permissions_delete
    | admin_projects_model_permissions_retrieve
    | admin_projects_model_permissions_update
    | admin_projects_rate_limits_list_rate_limits
    | admin_projects_rate_limits_update_rate_limit
    | admin_projects_roles_create
    | admin_projects_roles_delete
    | admin_projects_roles_list
    | admin_projects_roles_retrieve
    | admin_projects_roles_update
    | admin_projects_service_accounts_create
    | admin_projects_service_accounts_delete
    | admin_projects_service_accounts_list
    | admin_projects_service_accounts_retrieve
    | admin_projects_service_accounts_update
    | admin_projects_service_accounts_api_keys_create
    | admin_projects_service_tier_settings_retrieve
    | admin_projects_service_tier_settings_update
    | admin_projects_spend_alerts_create
    | admin_projects_spend_alerts_delete
    | admin_projects_spend_alerts_list
    | admin_projects_spend_alerts_retrieve
    | admin_projects_spend_alerts_update
    | admin_projects_spend_limit_delete
    | admin_projects_spend_limit_retrieve
    | admin_projects_spend_limit_update
    | admin_projects_users_create
    | admin_projects_users_delete
    | admin_projects_users_list
    | admin_projects_users_retrieve
    | admin_projects_users_update
    | admin_projects_users_roles_create
    | admin_projects_users_roles_delete
    | admin_projects_users_roles_list
    | admin_projects_users_roles_retrieve
    | admin_roles_create
    | admin_roles_delete
    | admin_roles_list
    | admin_roles_retrieve
    | admin_roles_update
    | admin_spend_alerts_create
    | admin_spend_alerts_delete
    | admin_spend_alerts_list
    | admin_spend_alerts_retrieve
    | admin_spend_alerts_update
    | admin_spend_limit_delete
    | admin_spend_limit_retrieve
    | admin_spend_limit_update
    | admin_usage_audio_speeches
    | admin_usage_audio_transcriptions
    | admin_usage_code_interpreter_sessions
    | admin_usage_completions
    | admin_usage_costs
    | admin_usage_decisions
    | admin_usage_embeddings
    | admin_usage_file_search_calls
    | admin_usage_images
    | admin_usage_moderations
    | admin_usage_vector_stores
    | admin_usage_web_search_calls
    | admin_users_delete
    | admin_users_list
    | admin_users_retrieve
    | admin_users_update
    | admin_users_roles_create
    | admin_users_roles_delete
    | admin_users_roles_list
    | admin_users_roles_retrieve
    | admin_workload_identity_providers_create
    | admin_workload_identity_providers_delete
    | admin_workload_identity_providers_list
    | admin_workload_identity_providers_retrieve
    | admin_workload_identity_providers_update
    | admin_workload_identity_providers_federation_rules_create
    | admin_workload_identity_providers_federation_rules_delete
    | admin_workload_identity_providers_federation_rules_list
    | admin_workload_identity_providers_federation_rules_retrieve
    | admin_workload_identity_providers_federation_rules_update.
-doc "Continuation information for constructing the next page request.".
-type info() :: null | {params, openai_request:query()} | {url, binary()} | {json, map()}.
-doc "Query and response settings for fetching a page.".
-type options() :: #{
    page_kind := kind(),
    item_mode := item_mode(),
    method => get | head | post | put | patch | delete | options,
    response_mode => page | {raw, page} | {body, page},
    body_limits => openai_body:limits(),
    query => openai_request:query(),
    headers => openai_request:headers(),
    json => openai_request:json_value() | omit | undefined,
    body => binary(),
    security => openai:security(),
    timeout => openai_timeout:request_timeout() | undefined,
    total_timeout_ms => openai:duration_ms() | undefined,
    max_retries => non_neg_integer() | undefined,
    follow_redirects => boolean()
}.
-doc "Current page and continuation context. Fetching another page requires a usable client.".
-opaque page() :: #{
    '$openai_page' := true,
    data := map(),
    model := openai_response:response(),
    context := #{client := openai:client(), path := binary(), options := options()}
}.
-doc "Decoded page, raw response or owned body depending on the requested mode.".
-type result() ::
    {ok, page() | openai_response:response() | openai_body:body()} | {error, openai:error()}.
-doc "Per-request headers, query overrides, response mode and transport settings.".
-type resource_options() :: #{
    response_mode => page | {raw, page} | {body, page},
    body_limits => openai_body:limits(),
    extra_headers => openai_request:headers() | null | undefined,
    extra_query => openai_request:query() | null | undefined,
    extra_body => map() | null | undefined,
    timeout => openai_timeout:request_timeout() | undefined,
    total_timeout_ms => openai:duration_ms() | undefined,
    max_retries => non_neg_integer() | undefined,
    follow_redirects => boolean()
}.

%% Request a page using the supplied continuation and request options.
-doc false.
-spec request(openai:client(), binary(), options()) -> result().
request(Client, Path, Options) when is_binary(Path), is_map(Options) ->
    protect(fun() ->
        true = lists:member(maps:get(page_kind, Options), [
            single, cursor, conversation_cursor, next_cursor, token
        ]),
        true = lists:member(maps:get(item_mode, Options), [
            json,
            chat_completion,
            chat_completion_store_message,
            response_item,
            file_object,
            model,
            voice_consent,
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
            webhooks_list,
            admin_webhooks_list,
            admin_health_rules_list,
            beta_agents_memory_stores_list,
            beta_agents_history_stores_list,
            beta_agents_history_stores_sessions_list,
            beta_agents_memory_notes_list,
            beta_agents_outcome_evaluations_list,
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
        ]),
        Allowed = [
            page_kind,
            item_mode,
            method,
            response_mode,
            query,
            headers,
            json,
            body,
            security,
            timeout,
            total_timeout_ms,
            max_retries,
            follow_redirects,
            body_limits
        ],
        true = lists:all(
            fun(Key) ->
                lists:member(Key, Allowed)
            end,
            maps:keys(Options)
        ),
        Mode =
            case maps:get(response_mode, Options, page) of
                page -> binary;
                {raw, page} -> {raw, binary};
                {body, page} -> {body, binary};
                _ -> throw(unsupported_option)
            end,
        Fields = [query, headers, json, body],
        Req = (maps:with(Fields, Options))#{path => Path, method => maps:get(method, Options, get)},
        HTTPOptions = (maps:without([page_kind, item_mode, method | Fields], Options))#{
            response_mode => Mode
        },
        Result =
            case openai_resource_schema:materializes(maps:get(item_mode, Options)) of
                true -> openai:request_media(Client, Req, HTTPOptions);
                false -> openai:request(Client, Req, HTTPOptions)
            end,
        case Result of
            {ok, Value} ->
                openai_response:with_page(Value, #{
                    client => Client, path => Path, options => Options
                });
            Error ->
                Error
        end
    end);
request(_, _, _) ->
    failure(invalid_argument).

%% Attach resource and item decoding information to the page request.
-doc false.
-spec resource_request(openai:client(), page_endpoint(), map(), map()) -> result().
resource_request(
    Client, #{path := Path, item_mode := ItemMode, allowed_query_params := Names}, Params, Options
) when
    is_map(Params), is_map(Options)
->
    protect(fun() ->
        true = openai_body:valid_limits(maps:get(body_limits, Options, #{})),
        true = lists:all(
            fun(Key) ->
                lists:member(Key, [
                    response_mode,
                    extra_headers,
                    extra_query,
                    extra_body,
                    timeout,
                    total_timeout_ms,
                    max_retries,
                    follow_redirects,
                    body_limits
                ])
            end,
            maps:keys(Options)
        ),
        Named = maps:fold(
            fun(Key, Value, Acc) ->
                BinaryKey =
                    case Key of
                        Atom when is_atom(Atom) -> atom_to_binary(Atom);
                        Bin when is_binary(Bin) -> Bin
                    end,
                true = lists:member(BinaryKey, [atom_to_binary(Name) || Name <- Names]),
                true = not maps:is_key(BinaryKey, Acc),
                Acc#{BinaryKey => Value}
            end,
            #{},
            Params
        ),
        ExtraQuery = absent(maps:get(extra_query, Options, undefined), #{}),
        {ok, Query} = openai_request:merge_query(Named, ExtraQuery),
        Base = (maps:with(
            [timeout, total_timeout_ms, max_retries, follow_redirects, response_mode, body_limits],
            Options
        ))#{
            page_kind => cursor,
            item_mode => ItemMode,
            query => Query,
            headers => absent(maps:get(extra_headers, Options, undefined), []),
            security => #{bearer_auth => true}
        },
        Body = maps:get(extra_body, Options, undefined),
        Effective =
            case Body of
                Absent when Absent =:= undefined; Absent =:= null -> Base;
                _ when is_map(Body) -> Base#{json => Body};
                _ -> throw(invalid_argument)
            end,
        request(Client, Path, Effective)
    end);
resource_request(_, #{path := _, item_mode := _, allowed_query_params := _}, _, _) ->
    failure(invalid_argument).

%% Determine whether the continuation field is absent.
-spec absent(Value, [] | #{}) -> Value | [] | #{}.
absent(Value, Default) when Value =:= undefined; Value =:= null ->
    Default;
absent(Value, _) ->
    Value.

%% Build a page from a decoded response and its request context.
-doc false.
-spec from_response(openai_response:response(), map()) -> result().
from_response(Response, #{options := #{page_kind := Kind, item_mode := Item}} = Context) ->
    case openai_response:page_model(Response, Kind, Item) of
        {ok, Model, Data} ->
            {ok, #{'$openai_page' => true, data => Data, model => Model, context => Context}};
        Error ->
            Error
    end;
from_response(_, _) ->
    failure(invalid_argument).

-doc "Loaded items only. Falsy data is empty; non-strict strings/objects follow JSON-native iteration. No HTTP.".
-spec items(page()) ->
    [openai_response:response() | openai_request:json_value()] | {error, openai:error()}.
items(#{'$openai_page' := true, data := Data, context := #{options := #{item_mode := Mode}}}) ->
    protect(fun() ->
        Value = maps:get(<<"data">>, Data, null),
        case truthy(Value) of
            false ->
                [];
            true when is_list(Value) -> [item(Item, Mode) || Item <- Value];
            true when is_binary(Value) ->
                [
                    unicode:characters_to_binary([Codepoint])
                 || Codepoint <- unicode:characters_to_list(Value)
                ];
            true when is_map(Value) -> lists:sort(maps:keys(Value));
            true ->
                throw(invalid_response)
        end
    end);
items(_) ->
    failure(invalid_argument).

%% Apply the declared item schema to a page entry.
-spec item(openai_request:json_value(), item_mode()) -> openai_request:json_value().
item(Value, json) ->
    Value;
item(Value, Mode) when is_map(Value) ->
    {ok, Item} = openai_response:construct(Value, Mode),
    Item;
item(Value, _) ->
    Value.

-doc "This page's HTTP metadata, independent of the Client lifetime.".
-spec metadata(page()) -> openai_response:metadata() | {error, openai:error()}.
metadata(#{'$openai_page' := true, model := Model}) ->
    openai_response:metadata(Model);
metadata(_) ->
    failure(invalid_argument).

-doc "Pure continuation predicate. has_more=false stops traversal, but direct get_next_page consults info separately.".
-spec has_next_page(page()) -> boolean() | {error, openai:error()}.
has_next_page(
    #{'$openai_page' := true, data := Data, context := #{options := #{page_kind := Kind}}} = Page
) ->
    %% TokenPage explicitly permits an empty page when has_more is true. With
    %% absent/null has_more it keeps the base-page empty-data stopping rule.
    EmptyStops =
        not truthy(maps:get(<<"data">>, Data, null)) andalso
            not (Kind =:= token andalso maps:get(<<"has_more">>, Data, null) =:= true),
    case
        (Kind =/= single andalso maps:get(<<"has_more">>, Data, null) =:= false) orelse
            EmptyStops
    of
        true ->
            false;
        false ->
            case next_page_info(Page) of
                {error, _} = Error -> Error;
                null -> false;
                _ -> true
            end
    end;
has_next_page(_) ->
    failure(invalid_argument).

-doc "Pure tagged PageInfo; null means no continuation. Does not check has_more or perform HTTP.".
-spec next_page_info(page()) -> null | {params, openai_request:query()} | {error, openai:error()}.
next_page_info(#{
    '$openai_page' := true,
    data := Data,
    context := #{options := #{page_kind := Kind, item_mode := Item}}
}) ->
    protect(fun() ->
        case Kind of
            single -> null;
            cursor -> cursor(maps:get(<<"data">>, Data, null), Item);
            conversation_cursor -> continuation(<<"after">>, maps:get(<<"last_id">>, Data, null));
            next_cursor -> continuation(<<"after">>, maps:get(<<"next">>, Data, null));
            token -> continuation(<<"page">>, maps:get(<<"next">>, Data, null))
        end
    end);
next_page_info(_) ->
    failure(invalid_argument).

%% Extract the continuation cursor from the selected page format.
-spec cursor(map(), item_mode()) -> null | {params, map()}.
cursor(Data, Mode) ->
    case truthy(Data) of
        false ->
            null;
        true when is_list(Data) ->
            case {lists:last(Data), Mode} of
                {_, json} -> null;
                {#{<<"id">> := ID}, _} when ID =/= null -> {params, #{<<"after">> => ID}};
                _ -> null
            end;
        true when is_binary(Data) -> null;
        true ->
            throw(invalid_response)
    end.

%% Determine the request needed to fetch the following page.
-spec continuation(binary(), binary() | null | undefined) ->
    null | {params, #{binary() => binary()}}.
continuation(Key, Value) ->
    case truthy(Value) of
        true -> {params, #{Key => Value}};
        false -> null
    end.

%% Interpret the response's more-results flag.
-spec truthy(openai_request:json_value() | undefined) -> boolean().
truthy(Value) when
    Value =:= null;
    Value =:= undefined;
    Value =:= omit;
    Value =:= false;
    Value == 0;
    Value =:= <<>>;
    Value =:= []
->
    false;
truthy(Value) when is_map(Value), map_size(Value) =:= 0 ->
    false;
truthy(_) ->
    true.

-doc "Explicitly fetch a following page from PageInfo, using original effective Client/options. No info returns no_next_page.".
-spec get_next_page(page()) -> result().
get_next_page(#{'$openai_page' := true, context := Context} = Page) ->
    case next_page_info(Page) of
        null ->
            failure(no_next_page);
        {error, _} = Error ->
            Error;
        Info ->
            case merge_info(Context, Info) of
                {ok, #{client := Client, path := Path, options := Options}} ->
                    request(Client, Path, Options);
                Error ->
                    Error
            end
    end;
get_next_page(_) ->
    failure(invalid_argument).

%% Merge continuation metadata into the original request.
-doc false.
-spec merge_info(map(), info()) -> {ok, map()} | {error, openai:error()}.
merge_info(#{options := Options} = Context, Info) ->
    protect(fun() ->
        Headers = maps:get(headers, Options, []),
        CleanHeaders = [
            MergedHeaders
         || {Key, Value} = MergedHeaders <- Headers,
            not (Key =:= <<"X-Stainless-Raw-Response">> andalso truthy(Value))
        ],
        Base = Options#{response_mode => page, headers => CleanHeaders},
        case Info of
            {params, Params} ->
                {ok, Query} = openai_request:merge_query(maps:get(query, Base, #{}), Params),
                {ok, Context#{options := Base#{query => Query}}};
            {json, Body} when is_map(Body) ->
                Old = maps:get(json, Base, null),
                true = not truthy(Old) orelse is_map(Old),
                New =
                    case truthy(Old) of
                        false -> Body;
                        true -> maps:merge(Old, Body)
                    end,
                {ok, Context#{options := Base#{json => New}}};
            {url, URL} when is_binary(URL) ->
                Parsed = uri_string:parse(URL),
                URLQuery = uri_string:dissect_query(maps:get(query, Parsed, <<>>)),
                true = is_list(URLQuery),
                FirstValues = lists:foldl(
                    fun({Key, Value}, Acc) ->
                        case maps:is_key(Key, Acc) of
                            true ->
                                Acc;
                            false ->
                                Acc#{
                                    Key =>
                                        case Value of
                                            true -> <<>>;
                                            _ -> Value
                                        end
                                }
                        end
                    end,
                    #{},
                    URLQuery
                ),
                {ok, Query} = openai_request:merge_query(
                    url_params(maps:get(query, Base, #{})), FirstValues
                ),
                {ok, Context#{path := URL, options := Base#{query => Query}}};
            _ ->
                throw(invalid_argument)
        end
    end);
merge_info(_, _) ->
    failure(invalid_argument).

%% Extract query parameters from a continuation URL.
-spec url_params(openai_request:query()) -> map().
url_params(Query) when is_map(Query) ->
    url_params(lists:sort(maps:to_list(Query)));
url_params(Query) ->
    lists:foldl(
        fun({Key, Value}, Acc) ->
            case
                maps:is_key(Key, Acc) orelse Value =:= [] orelse Value =:= omit orelse
                    Value =:= undefined
            of
                true ->
                    Acc;
                false ->
                    First =
                        case Value of
                            [Head | _] -> Head;
                            _ -> Value
                        end,
                    Acc#{Key => url_value(First)}
            end
        end,
        #{},
        Query
    ).

%% Convert a URL parameter to the expected query representation.
-spec url_value(openai_request:json_value()) -> binary().
url_value(null) ->
    <<>>;
url_value(true) ->
    <<"true">>;
url_value(false) ->
    <<"false">>;
url_value(Bytes) when is_binary(Bytes) ->
    Bytes;
url_value(Value) ->
    openai_error:json_repr(Value).

-doc "Lazy item fold. {halt,Acc} stops before another HTTP request; ordinary Acc or {cont,Acc} continues.".
-spec fold(page(), fun((term(), term()) -> term()), term()) ->
    {ok, term()} | {error, openai:error()}.
fold(Page, Fun, Acc) when is_function(Fun, 2) ->
    fold_pages(
        Page,
        fun(CurrentPage, ItemAcc) ->
            case items(CurrentPage) of
                {error, _} = Error -> throw({page_error, Error});
                Values -> fold_items(Values, Fun, ItemAcc)
            end
        end,
        Acc
    );
fold(_, _, _) ->
    failure(invalid_argument).

%% Fold the current page's entries before fetching more data.
-spec fold_items([openai_request:json_value()], fun((term(), term()) -> term()), term()) ->
    {cont, term()} | {halt, term()}.
fold_items([], _, Acc) ->
    {cont, Acc};
fold_items([Item | Rest], Fun, Acc) ->
    case Fun(Item, Acc) of
        {halt, NextAcc} -> {halt, NextAcc};
        {cont, NextAcc} -> fold_items(Rest, Fun, NextAcc);
        NextAcc -> fold_items(Rest, Fun, NextAcc)
    end.

-doc "Lazy Page fold, current page first. No prefetch and no Page owner/process.".
-spec fold_pages(page(), fun((page(), term()) -> term()), term()) ->
    {ok, term()} | {error, openai:error()}.
fold_pages(#{'$openai_page' := true} = Page, Fun, Acc) when is_function(Fun, 2) ->
    try
        case Fun(Page, Acc) of
            {halt, NextAcc} -> {ok, NextAcc};
            {cont, NextAcc} -> fold_next(Page, Fun, NextAcc);
            NextAcc -> fold_next(Page, Fun, NextAcc)
        end
    catch
        throw:{page_error, Error} -> Error
    end;
fold_pages(_, _, _) ->
    failure(invalid_argument).

%% Fetch another page only when the fold needs it.
-spec fold_next(page(), fun((term(), term()) -> term()), term()) ->
    {ok, term()} | {error, openai:error()}.
fold_next(Page, Fun, Acc) ->
    case has_next_page(Page) of
        false ->
            {ok, Acc};
        true ->
            case get_next_page(Page) of
                {ok, #{'$openai_page' := true} = Next} -> fold_pages(Next, Fun, Acc);
                {ok, _} -> failure(invalid_response);
                Error -> Error
            end;
        Error ->
            Error
    end.

-doc """
Serialize API data only; excludes Client/options and HTTP metadata. Equivalent to `to_map(Page,
#{})`.
""".
-spec to_map(page()) -> map() | {error, openai:error()}.
to_map(Page) ->
    to_map(Page, #{}).

-doc "Project the page and its items using the supplied output options.".
-spec to_map(page(), openai_response:options()) -> map() | {error, openai:error()}.
to_map(#{'$openai_page' := true, model := Model}, Options) ->
    openai_response:to_map(Model, Options);
to_map(_, _) ->
    failure(invalid_argument).

-doc """
Serialize Page API data as JSON, with the common model options. Equivalent to `to_json(Page,
#{})`.
""".
-spec to_json(page()) -> binary() | {error, openai:error()}.
to_json(Page) ->
    to_json(Page, #{}).

-doc "Encode the projected page with the requested JSON options.".
-spec to_json(page(), openai_response:json_options()) -> binary() | {error, openai:error()}.
to_json(#{'$openai_page' := true, model := Model}, Options) ->
    openai_response:to_json(Model, Options);
to_json(_, _) ->
    failure(invalid_argument).

%% Translate page construction failures into public errors.
-spec protect(fun(() -> Value)) -> Value | {error, openai:error()} when
    Value :: null | [term()] | {params, map()} | {error, map()} | {ok, map()}.
protect(Fun) ->
    try
        Fun()
    catch
        throw:Kind when Kind =:= unsupported_option; Kind =:= invalid_response -> failure(Kind);
        _:_ -> failure(invalid_argument)
    end.

%% Report an invalid page or continuation without leaking request data.
-spec failure(invalid_argument | invalid_response | no_next_page | unsupported_option) ->
    {error, #{
        kind := invalid_argument | invalid_response | no_next_page | unsupported_option,
        message := <<_:168>>
    }}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Page operation failed">>}}.
