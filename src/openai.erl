%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai).

-moduledoc """
Public entry point for the unofficial OpenAI SDK for Erlang/OTP.

Creates independent client contexts, derives immutable option overrides and
explicitly closes shared contexts. The openai application must be started first.
Client creation and application startup do not open network connections.
Client options include api_key, admin_api_key, webhook_secret, base_url, websocket_base_url,
data_residency, organization, project,
default_headers, default_query, follow_redirects, max_redirects, tls, trust_env, proxy,
timeout, max_retries and the separate optional total_timeout_ms;
with_options also accepts set_default_headers and set_default_query. Buffered
Request/verb functions and buffered Responses resources share the HTTPS pipeline.
See docs/CONTRACTS.md.
""".

-export([request_resource/4]).
-export([request_media/3]).
-export([new/1, with_options/2, copy/2, is_closed/1, close/1, platform_headers/0]).
-export([request/3, get/3, post/3, put/3, patch/3, delete/3]).
-export([get_api_list/3]).
-export([rate_limit_retry_budget/3]).

-export_type([
    transport/0,
    client/0,
    options/0,
    copy_options/0,
    error/0,
    request_timeout/0,
    duration_ms/0,
    request/0,
    request_options/0,
    security/0,
    verb_options/0,
    response_value/0,
    result/0
]).

%% Private dispatch metadata; never accepted as a request option or JSON field.
-type response_selection() :: #{mode := openai_response:mode(), materialize_media := boolean()}.

-doc "Replacement HTTP adapter with explicit ownership and session cleanup callbacks.".
-type transport() :: openai_adapter_worker:definition().

-doc "Immutable client view. Copies share a context and closing any view closes that context.".
-type client() :: openai_client:client().

-doc "Authentication schemes the endpoint accepts.".
-type security() :: openai_request:security().

-doc "Settings for creating an independent client context.".
-type options() :: openai_client:options().

-doc "Overrides applied to a new client view sharing the original context.".
-type copy_options() :: options() | openai_azure:options() | openai_bedrock:options().

-doc "Public failure with a stable kind and operation-specific diagnostic fields.".
-type error() :: openai_client:error().

-doc "Request timeout override for the individual transport phases.".
-type request_timeout() :: openai_timeout:request_timeout().

-doc "Duration in milliseconds, with null disabling the corresponding bound.".
-type duration_ms() :: openai_timeout:duration().

-doc "Method, target and payload passed to the generic request entry point.".
-type request() :: #{
    method := get | head | post | put | patch | delete | options,
    path := binary(),
    query => openai_request:query(),
    headers => openai_request:headers(),
    json => openai_request:json_value() | omit | undefined,
    body => openai_upload:source(),
    files => [{binary(), openai_upload:part()}]
}.

-doc "Per-call overrides for the request pipeline.".
-type request_options() :: #{
    stream => boolean(),
    stream_limits => openai_sse:limits(),
    body_limits => openai_body:limits(),
    response_mode := openai_response:mode(),
    security => security(),
    timeout => request_timeout() | undefined,
    total_timeout_ms => duration_ms() | undefined,
    max_retries => non_neg_integer() | undefined,
    follow_redirects => boolean()
}.

-doc "Request payload and transport overrides for the HTTP verb helpers.".
-type verb_options() :: #{
    stream => boolean(),
    stream_limits => openai_sse:limits(),
    body_limits => openai_body:limits(),
    response_mode := openai_response:mode(),
    security => security(),
    timeout => request_timeout() | undefined,
    total_timeout_ms => duration_ms() | undefined,
    max_retries => non_neg_integer() | undefined,
    follow_redirects => boolean(),
    query => openai_request:query(),
    headers => openai_request:headers(),
    json => openai_request:json_value() | omit | undefined,
    body => openai_upload:source(),
    files => [{binary(), openai_upload:part()}]
}.

-doc "Successful result selected by the endpoint and response mode.".
-type response_value() ::
    openai_body:body()
    | openai_response:response()
    | openai_stream:stream()
    | openai_request:json_value().

-doc "Successful openai operation in the requested response mode or a public error.".
-type result() :: {ok, response_value()} | {error, error()}.

-doc "Creates a local client context without network I/O. Requires a running openai application.".
-spec new(options()) -> {ok, client()} | {error, error()}.
new(Options) ->
    openai_client:new(Options).

-doc "Derive a shared-context Client with a monotonic 429 retry deadline in milliseconds. Nested budgets only shorten the allowance.".
-spec rate_limit_retry_budget(client(), non_neg_integer(), #{
    max_saved_error_bytes => non_neg_integer()
}) ->
    {ok, client()} | {error, error()}.
rate_limit_retry_budget(Client, Milliseconds, Options) ->
    openai_client:rate_limit_retry_budget(Client, Milliseconds, Options).

-doc "Derives immutable overrides sharing the original client context and close lifecycle.".
-spec with_options(client(), copy_options()) -> {ok, client()} | {error, error()}.
with_options(Client, Options) ->
    openai_client:with_options(Client, Options).

-doc "Alias of with_options/2: immutable overrides, shared lifecycle, no new context or process.".
-spec copy(client(), copy_options()) -> {ok, client()} | {error, error()}.
copy(Client, Options) ->
    with_options(Client, Options).

-doc "Status snapshot: true for closing/dead contexts. Does not certify resource cleanup or reserve admission.".
-spec is_closed(client()) -> boolean() | {error, error()}.
is_closed(Client) ->
    openai_client:is_closed(Client).

-doc "Active close confirms HTTP cleanup/termination; already dead contexts are safe no-ops without historical cleanup proof.".
-spec close(client()) -> ok | {error, error()}.
close(Client) ->
    openai_client:close(Client).

-doc "Six platform header pairs identifying this SDK and Erlang/OTP; version is unknown if the application is not loaded.".
-spec platform_headers() -> nonempty_list({<<_:64, _:_*8>>, binary()}).
platform_headers() ->
    openai_headers:platform().

-doc "Fetch the first immutable Page with finite page_kind/item_mode selectors. No following page is prefetched.".
-spec get_api_list(client(), binary(), openai_page:options()) -> openai_page:result().
get_api_list(Client, Path, Options) ->
    openai_page:request(Client, Path, Options).

-doc """
Buffered HTTPS operation using the shared Client pipeline. The caller supplies
method/path; an internal request reference is generated. response_mode is required:
json returns JSON-native data; none returns null without body parsing;
responses, text and binary return opaque buffered
Response values; {raw, Mode} returns a deferred-parse Response wrapper. Use
openai_response:body/1 for text/binary bytes and metadata/1 for wrapper metadata.
security accepts only boolean bearer_auth/admin_api_key_auth flags; absent means
both true, bearer first and admin fallback. An explicit map replaces that default;
missing flags are false. Resource wrappers select their own authentication.
Non-2xx results are classified after retries, including raw mode. Unsupported
options/modes fail before credential evaluation or networking. Multipart sources
use explicit files/body descriptors; arbitrary Python casts/iterables are not implied. stream=true with the
Responses modes selects a pull SSE cursor; stream_limits are optional byte budgets.
""".
-spec request(client(), request(), request_options()) -> result().
request(Client, Request, Options) ->
    request_checked(Client, Request, Options, false).

%% Internal resource identity selects materialization without changing generic
%% text/JSON behavior or inferring policy from a caller's URL.
-doc false.
-spec request_media(client(), request(), request_options()) -> result().
request_media(Client, Request, Options) ->
    request_checked(Client, Request, Options, true).

%% Reject an incompatible representation before resolving credentials or sending bytes.
-spec request_checked(client(), request(), request_options(), boolean()) -> result().
request_checked(Client, Request, #{response_mode := Mode} = Options, MaterializeMedia) when
    is_map(Request)
->
    RequestKeys = [method, path, query, headers, json, body, files],
    OptionKeys = [
        response_mode,
        security,
        timeout,
        total_timeout_ms,
        max_retries,
        follow_redirects,
        stream,
        body_limits,
        stream_limits
    ],
    StreamMode =
        lists:member(Mode, [
            transcription_event,
            image_gen_event,
            image_edit_event,
            {raw, transcription_event},
            {raw, image_gen_event},
            {raw, image_edit_event},
            {body, transcription_event},
            {body, image_gen_event},
            {body, image_edit_event}
        ]) orelse
            maps:get(stream, Options, false) =/= true orelse
            Mode =:= responses orelse Mode =:= {raw, responses} orelse
            Mode =:= chat_completion orelse Mode =:= {raw, chat_completion} orelse
            Mode =:= {body, responses} orelse Mode =:= {body, chat_completion} orelse
            Mode =:= completion orelse Mode =:= {raw, completion} orelse
            Mode =:= {body, completion} orelse
            lists:member(Mode, [
                beta_agent_event,
                beta_response_event,
                {raw, beta_agent_event},
                {raw, beta_response_event},
                {body, beta_agent_event},
                {body, beta_response_event}
            ]),
    case
        StreamMode andalso valid_mode(Mode) andalso keys(Request, RequestKeys) andalso
            keys(Options, OptionKeys)
    of
        true ->
            request_mode(Client, Request, Options, #{
                mode => Mode, materialize_media => MaterializeMedia
            });
        false ->
            invalid_request()
    end;
request_checked(_, _, _, _) ->
    invalid_request().

%% Legacy buffered paths keep both 1MiB defaults; each explicit limit overrides
%% independently. Body and already materialized resource paths retain their own
%% existing defaults. A null limit disables that boundary only.
-spec buffered_limits(request_options()) -> request_options().
buffered_limits(#{body_limits := Limits} = Options) when is_map(Limits) ->
    Options#{
        body_limits := maps:merge(
            #{raw_bytes => 1048576, decoded_bytes => 1048576},
            maps:filter(fun(_, Value) -> Value =/= undefined end, Limits)
        )
    };
buffered_limits(Options) ->
    Options.

%% Dispatch the validated request to a buffered, streaming or borrowed-body reader.
-spec request_mode(client(), request(), request_options(), response_selection()) -> result().
request_mode(Client, Request, Options, #{mode := Mode, materialize_media := MaterializeMedia}) ->
    Headers = maps:get(headers, Request, []),
    case openai_request:validate_headers(Headers) of
        ok ->
            RawHeaders =
                case Mode of
                    {Kind, _} when Kind =:= raw; Kind =:= body ->
                        Marker =
                            {<<"X-Stainless-Raw-Response">>,
                                case Kind of
                                    raw -> <<"true">>;
                                    body -> <<"stream">>
                                end},
                        case lists:keymember(element(1, Marker), 1, Headers) of
                            true -> lists:keyreplace(element(1, Marker), 1, Headers, Marker);
                            false -> Headers ++ [Marker]
                        end;
                    _ ->
                        Headers
                end,
            Prepared = maps:merge(
                Request#{ref => make_ref(), headers => RawHeaders}, maps:with([security], Options)
            ),
            case Mode of
                {body, Cast} ->
                    openai_body:open(Client, Prepared, Options, Cast);
                _ ->
                    case
                        (MaterializeMedia orelse openai_response:is_media_mode(Mode) orelse
                            maps:get(body_limits, Options, undefined) =/= undefined) andalso
                            maps:get(stream, Options, false) =/= true
                    of
                        true ->
                            Cast =
                                case Mode of
                                    {raw, ResponseMode} -> ResponseMode;
                                    ResponseMode -> ResponseMode
                                end,
                            BufferedOptions =
                                case MaterializeMedia orelse openai_response:is_media_mode(Mode) of
                                    true -> Options;
                                    false -> buffered_limits(Options)
                                end,
                            openai_body:buffered(Client, Prepared, BufferedOptions, Cast);
                        false ->
                            case
                                openai_http:request(
                                    Client,
                                    maps:merge(
                                        Request#{ref => make_ref(), headers => RawHeaders},
                                        maps:with([security], Options)
                                    ),
                                    maps:without([response_mode, security], Options)
                                )
                            of
                                {ok, Http} -> openai_response:from_http(Http, Mode);
                                {error, _} = Error -> Error
                            end
                    end
            end;
        Error ->
            Error
    end.

%% Internal resource adapter: keeps the pure builder separate from Client I/O.
%% It uses the existing request validation, credentials, retry and cleanup pipeline.
-doc false.
-spec request_resource(
    client(),
    openai_request:media_endpoint(),
    openai_request:media_params(),
    openai_request:resource_options()
) -> result().
request_resource(Client, Endpoint, Params, Options) ->
    case openai_request:prepare_media_request(Endpoint, Params, Options) of
        {ok, Request, EffectiveOptions} -> request_media(Client, Request, EffectiveOptions);
        Error -> Error
    end.

-doc "Buffered GET; request fields query/headers/json/body are supplied in Options alongside required response_mode.".
-spec get(client(), binary(), verb_options()) -> result().
get(Client, Path, Options) ->
    verb(Client, get, Path, Options).

-doc "Buffered POST. json is JSON data; body is immutable raw bytes (Python content), not a stream.".
-spec post(client(), binary(), verb_options()) -> result().
post(Client, Path, Options) ->
    verb(Client, post, Path, Options).

-doc "Buffered PUT using the same options, modes and result variants as request/3.".
-spec put(client(), binary(), verb_options()) -> result().
put(Client, Path, Options) ->
    verb(Client, put, Path, Options).

-doc "Buffered PATCH using the same options, modes and result variants as request/3.".
-spec patch(client(), binary(), verb_options()) -> result().
patch(Client, Path, Options) ->
    verb(Client, patch, Path, Options).

-doc "Buffered DELETE; an empty success body can be read in binary/text/raw mode rather than decoded as JSON.".
-spec delete(client(), binary(), verb_options()) -> result().
delete(Client, Path, Options) ->
    verb(Client, delete, Path, Options).

%% Separate wire fields from per-call options for the selected HTTP method.
-spec verb(client(), get | post | put | patch | delete, binary(), verb_options()) -> result().
verb(Client, Method, Path, Options) when is_map(Options) ->
    Fields = [query, headers, json, body, files],
    Request = (maps:with(Fields, Options))#{method => Method, path => Path},
    request(Client, Request, maps:without(Fields, Options));
verb(_, _, _, _) ->
    invalid_request().

%% Check both the outer response representation and its inner decoding mode.
-spec valid_mode(atom() | tuple()) -> boolean().
valid_mode({body, Mode}) ->
    resource_mode(Mode) orelse
        lists:member(Mode, [
            responses,
            compaction,
            input_token_count,
            chat_completion,
            chat_completion_deleted,
            json,
            text,
            binary,
            none
        ]);
valid_mode({raw, Mode}) ->
    resource_mode(Mode) orelse
        lists:member(Mode, [
            responses,
            compaction,
            input_token_count,
            chat_completion,
            chat_completion_deleted,
            json,
            text,
            binary,
            none
        ]);
valid_mode(Mode) ->
    resource_mode(Mode) orelse
        lists:member(Mode, [
            responses,
            compaction,
            input_token_count,
            chat_completion,
            chat_completion_deleted,
            json,
            text,
            binary,
            none
        ]).

%% Recognize the resource casts supported by the common response pipeline.
-spec resource_mode(atom() | tuple()) -> boolean().
resource_mode(Mode) ->
    lists:member(Mode, [
        embedding_response,
        embedding_response_explicit,
        file_object,
        file_deleted,
        model,
        model_deleted,
        moderation_response,
        file_bytes,
        media_bytes,
        transcription,
        transcription_verbose,
        transcription_diarized,
        voice_consent,
        voice_consent_deleted,
        voice,
        voice_deleted,
        images_response,
        upload,
        upload_part,
        transcription_event,
        image_gen_event,
        image_edit_event,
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

%% Require every supplied key to belong to the operation’s allowlist.
-spec keys(map(), nonempty_list(atom())) -> boolean().
keys(Map, Allowed) ->
    lists:all(
        fun(Key) ->
            lists:member(Key, Allowed)
        end,
        maps:keys(Map)
    ).

%% Report a malformed request without echoing user data.
-spec invalid_request() -> {error, #{kind := invalid_argument, message := <<_:264>>}}.
invalid_request() ->
    {error, #{kind => invalid_argument, message => <<"Invalid public request or options">>}}.
