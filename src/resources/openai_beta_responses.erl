%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_responses).

-moduledoc "Operations on beta.responses: connect, cancel, compact, create, delete, retrieve. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([connect/2]).
-export([
    cancel/3, cancel/4,
    compact/2, compact/3,
    create/2, create/3,
    delete/3, delete/4,
    retrieve/3, retrieve/4
]).

-export_type([
    options/0,
    cancel_params/0,
    compact_params/0,
    create_params/0,
    delete_params/0,
    retrieve_params/0
]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["responses_multi_agent=v1"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the cancel operation, separate from transport settings. Supported keys
include `betas`.
""".
-type cancel_params() :: #{
    betas => [binary()] | openai_request:named_value() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["gpt-6-astra", "gpt-6.1-sol", "gpt-6.1-terra", "gpt-6-sol", "gpt-6-luna", "gpt-5.6-sol", "gpt-5.6-terra", "gpt-5.6-luna", "gpt-5.5", "gpt-5.5-2026-04-23", "gpt-5.4", "gpt-5.4-mini", "gpt-5.4-nano", "gpt-5.4-mini-2026-03-17", "gpt-5.4-nano-2026-03-17", "gpt-5.3-chat-latest", "gpt-5.2", "gpt-5.2-2025-12-11", "gpt-5.2-chat-latest", "gpt-5.2-pro", "gpt-5.2-pro-2025-12-11", "gpt-5.1", "gpt-5.1-2025-11-13", "gpt-5.1-codex", "gpt-5.1-mini", "gpt-5.1-chat-latest", "gpt-5", "gpt-5-mini", "gpt-5-nano", "gpt-5-2025-08-07", "gpt-5-mini-2025-08-07", "gpt-5-nano-2025-08-07", "gpt-5-chat-latest", "gpt-4.1", "gpt-4.1-mini", "gpt-4.1-nano", "gpt-4.1-2025-04-14", "gpt-4.1-mini-2025-04-14", "gpt-4.1-nano-2025-04-14", "o4-mini", "o4-mini-2025-04-16", "o3", "o3-2025-04-16", "o3-mini", "o3-mini-2025-01-31", "o1", "o1-2024-12-17", "o1-preview", "o1-preview-2024-09-12", "o1-mini", "o1-mini-2024-09-12", "gpt-4o", "gpt-4o-2024-11-20", "gpt-4o-2024-08-06", "gpt-4o-2024-05-13", "gpt-audio-mini", "gpt-audio-mini-2025-12-15", "gpt-4o-audio-preview", "gpt-4o-audio-preview-2024-10-01", "gpt-4o-audio-preview-2024-12-17", "gpt-4o-audio-preview-2025-06-03", "gpt-4o-mini-audio-preview", "gpt-4o-mini-audio-preview-2024-12-17", "gpt-4o-search-preview", "gpt-4o-mini-search-preview", "gpt-4o-search-preview-2025-03-11", "gpt-4o-mini-search-preview-2025-03-11", "chatgpt-4o-latest", "codex-mini-latest", "gpt-4o-mini", "gpt-4o-mini-2024-07-18", "gpt-4-turbo", "gpt-4-turbo-2024-04-09", "gpt-4-0125-preview", "gpt-4-turbo-preview", "gpt-4-1106-preview", "gpt-4-vision-preview", "gpt-4", "gpt-4-0314", "gpt-4-0613", "gpt-4-32k", "gpt-4-32k-0314", "gpt-4-32k-0613", "gpt-3.5-turbo", "gpt-3.5-turbo-16k", "gpt-3.5-turbo-0301", "gpt-3.5-turbo-0613", "gpt-3.5-turbo-1106", "gpt-3.5-turbo-0125", "gpt-3.5-turbo-16k-0613", "o1-pro", "o1-pro-2025-03-19", "o3-pro", "o3-pro-2025-06-10", "o3-deep-research", "o3-deep-research-2025-06-26", "o4-mini-deep-research", "o4-mini-deep-research-2025-06-26", "computer-use-preview", "computer-use-preview-2025-03-11", "gpt-5.5-pro", "gpt-5.5-pro-2026-04-23", "gpt-5-codex", "gpt-5-pro", "gpt-5-pro-2025-10-06", "gpt-5.1-codex-max", "gpt-daybreak-blue-latest", "gpt-daybreak-red-latest", "gpt-5.6-cyber", "gpt-6-cyber", "gpt-rosalind-research", "gpt-6-rosalind"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_memory", "24h"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["auto", "default", "fast", "flex", "priority"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["responses_multi_agent=v1"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: model.
-doc """
Request fields for the compact operation, separate from transport settings. Supported keys
include `reasoning`, `safety_identifier`, `tools`, `model`.
""".
-type compact_params() :: #{
    reasoning => #{atom() | binary() => openai_request:named_value()} | null | omit | undefined,
    safety_identifier => binary() | null | omit | undefined,
    tools => [#{atom() | binary() => openai_request:named_value()}] | omit | undefined,
    model => binary() | null | omit | undefined,
    image => response_compact_params__image() | omit | undefined,
    input =>
        binary()
        | [
            beta_easy_input_message_param__beta_easy_input_message_param()
            | beta_response_input_item_param__message()
            | beta_response_output_message_param__beta_response_output_message_param()
            | beta_response_file_search_tool_call_param__beta_response_file_search_tool_call_param()
            | beta_response_computer_tool_call_param__beta_response_computer_tool_call_param()
            | beta_response_input_item_param__computer_call_output()
            | beta_response_function_web_search_param__beta_response_function_web_search_param()
            | beta_response_function_tool_call_param__beta_response_function_tool_call_param()
            | beta_response_input_item_param__function_call_output()
            | beta_response_input_item_param__agent_message()
            | beta_response_input_item_param__multi_agent_call()
            | beta_response_input_item_param__multi_agent_call_output()
            | beta_response_input_item_param__tool_search_call()
            | beta_response_tool_search_output_item_param_param__beta_response_tool_search_output_item_param_param()
            | beta_response_input_item_param__additional_tools()
            | beta_response_configuration_update_item_param_param__beta_response_configuration_update_item_param_param()
            | beta_response_reasoning_item_param__beta_response_reasoning_item_param()
            | beta_response_compaction_item_param_param__beta_response_compaction_item_param_param()
            | beta_response_input_item_param__image_generation_call()
            | beta_response_code_interpreter_tool_call_param__beta_response_code_interpreter_tool_call_param()
            | beta_response_input_item_param__local_shell_call()
            | beta_response_input_item_param__local_shell_call_output()
            | beta_response_input_item_param__shell_call()
            | beta_response_input_item_param__shell_call_output()
            | beta_response_input_item_param__apply_patch_call()
            | beta_response_input_item_param__apply_patch_call_output()
            | beta_response_input_item_param__mcp_list_tools()
            | beta_response_input_item_param__mcp_approval_request()
            | beta_response_input_item_param__mcp_approval_response()
            | beta_response_input_item_param__mcp_call()
            | beta_response_custom_tool_call_output_param__beta_response_custom_tool_call_output_param()
            | beta_response_custom_tool_call_param__beta_response_custom_tool_call_param()
            | beta_response_input_item_param__compaction_trigger()
            | beta_response_input_item_param__item_reference()
            | beta_response_input_item_param__program()
            | beta_response_input_item_param__program_output()
        ]
        | null
        | omit
        | undefined,
    instructions => binary() | null | omit | undefined,
    previous_response_id => binary() | null | omit | undefined,
    prompt_cache_key => binary() | null | omit | undefined,
    prompt_cache_options =>
        response_compact_params__prompt_cache_options() | null | omit | undefined,
    prompt_cache_retention => binary() | null | omit | undefined,
    service_tier => binary() | null | omit | undefined,
    betas => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["file_search_call.results", "web_search_call.results", "web_search_call.action.sources", "message.input_image.image_url", "computer_call_output.output.image_url", "code_interpreter_call.outputs", "reasoning.encrypted_content", "message.output_text.logprobs"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["gpt-6-astra", "gpt-6.1-sol", "gpt-6.1-terra", "gpt-6-sol", "gpt-6-luna", "gpt-5.6-sol", "gpt-5.6-terra", "gpt-5.6-luna", "gpt-5.5", "gpt-5.5-2026-04-23", "gpt-5.4", "gpt-5.4-mini", "gpt-5.4-nano", "gpt-5.4-mini-2026-03-17", "gpt-5.4-nano-2026-03-17", "gpt-5.3-chat-latest", "gpt-5.2", "gpt-5.2-2025-12-11", "gpt-5.2-chat-latest", "gpt-5.2-pro", "gpt-5.2-pro-2025-12-11", "gpt-5.1", "gpt-5.1-2025-11-13", "gpt-5.1-codex", "gpt-5.1-mini", "gpt-5.1-chat-latest", "gpt-5", "gpt-5-mini", "gpt-5-nano", "gpt-5-2025-08-07", "gpt-5-mini-2025-08-07", "gpt-5-nano-2025-08-07", "gpt-5-chat-latest", "gpt-4.1", "gpt-4.1-mini", "gpt-4.1-nano", "gpt-4.1-2025-04-14", "gpt-4.1-mini-2025-04-14", "gpt-4.1-nano-2025-04-14", "o4-mini", "o4-mini-2025-04-16", "o3", "o3-2025-04-16", "o3-mini", "o3-mini-2025-01-31", "o1", "o1-2024-12-17", "o1-preview", "o1-preview-2024-09-12", "o1-mini", "o1-mini-2024-09-12", "gpt-4o", "gpt-4o-2024-11-20", "gpt-4o-2024-08-06", "gpt-4o-2024-05-13", "gpt-audio-mini", "gpt-audio-mini-2025-12-15", "gpt-4o-audio-preview", "gpt-4o-audio-preview-2024-10-01", "gpt-4o-audio-preview-2024-12-17", "gpt-4o-audio-preview-2025-06-03", "gpt-4o-mini-audio-preview", "gpt-4o-mini-audio-preview-2024-12-17", "gpt-4o-search-preview", "gpt-4o-mini-search-preview", "gpt-4o-search-preview-2025-03-11", "gpt-4o-mini-search-preview-2025-03-11", "chatgpt-4o-latest", "codex-mini-latest", "gpt-4o-mini", "gpt-4o-mini-2024-07-18", "gpt-4-turbo", "gpt-4-turbo-2024-04-09", "gpt-4-0125-preview", "gpt-4-turbo-preview", "gpt-4-1106-preview", "gpt-4-vision-preview", "gpt-4", "gpt-4-0314", "gpt-4-0613", "gpt-4-32k", "gpt-4-32k-0314", "gpt-4-32k-0613", "gpt-3.5-turbo", "gpt-3.5-turbo-16k", "gpt-3.5-turbo-0301", "gpt-3.5-turbo-0613", "gpt-3.5-turbo-1106", "gpt-3.5-turbo-0125", "gpt-3.5-turbo-16k-0613", "o1-pro", "o1-pro-2025-03-19", "o3-pro", "o3-pro-2025-06-10", "o3-deep-research", "o3-deep-research-2025-06-26", "o4-mini-deep-research", "o4-mini-deep-research-2025-06-26", "computer-use-preview", "computer-use-preview-2025-03-11", "gpt-5.5-pro", "gpt-5.5-pro-2026-04-23", "gpt-5-codex", "gpt-5-pro", "gpt-5-pro-2025-10-06", "gpt-5.1-codex-max", "gpt-daybreak-blue-latest", "gpt-daybreak-red-latest", "gpt-5.6-cyber", "gpt-6-cyber", "gpt-rosalind-research", "gpt-6-rosalind"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_memory", "24h"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["auto", "default", "flex", "scale", "priority", "fast", "ultrafast"]. Erlang specs express JSON strings as binary().
%% Wire enum values: [false]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["none", "auto", "required"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["auto", "disabled"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["responses_multi_agent=v1"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `background_options`, `storage_routing`, `access_programs`, `background`.
""".
-type create_params() :: #{
    background_options => #{atom() | binary() => openai_request:named_value()} | omit | undefined,
    storage_routing =>
        #{atom() | binary() => openai_request:named_value()} | null | omit | undefined,
    access_programs => response_create_params__access_programs() | omit | undefined,
    background => boolean() | null | omit | undefined,
    context_management => [response_create_params__context_management()] | null | omit | undefined,
    conversation =>
        binary()
        | beta_response_conversation_param_param__beta_response_conversation_param_param()
        | null
        | omit
        | undefined,
    image => response_create_params__image() | omit | undefined,
    include => [binary()] | null | omit | undefined,
    input =>
        binary()
        | [
            beta_easy_input_message_param__beta_easy_input_message_param()
            | beta_response_input_param__message()
            | beta_response_output_message_param__beta_response_output_message_param()
            | beta_response_file_search_tool_call_param__beta_response_file_search_tool_call_param()
            | beta_response_computer_tool_call_param__beta_response_computer_tool_call_param()
            | beta_response_input_param__computer_call_output()
            | beta_response_function_web_search_param__beta_response_function_web_search_param()
            | beta_response_function_tool_call_param__beta_response_function_tool_call_param()
            | beta_response_input_param__function_call_output()
            | beta_response_input_param__agent_message()
            | beta_response_input_param__multi_agent_call()
            | beta_response_input_param__multi_agent_call_output()
            | beta_response_input_param__tool_search_call()
            | beta_response_tool_search_output_item_param_param__beta_response_tool_search_output_item_param_param()
            | beta_response_input_param__additional_tools()
            | beta_response_configuration_update_item_param_param__beta_response_configuration_update_item_param_param()
            | beta_response_reasoning_item_param__beta_response_reasoning_item_param()
            | beta_response_compaction_item_param_param__beta_response_compaction_item_param_param()
            | beta_response_input_param__image_generation_call()
            | beta_response_code_interpreter_tool_call_param__beta_response_code_interpreter_tool_call_param()
            | beta_response_input_param__local_shell_call()
            | beta_response_input_param__local_shell_call_output()
            | beta_response_input_param__shell_call()
            | beta_response_input_param__shell_call_output()
            | beta_response_input_param__apply_patch_call()
            | beta_response_input_param__apply_patch_call_output()
            | beta_response_input_param__mcp_list_tools()
            | beta_response_input_param__mcp_approval_request()
            | beta_response_input_param__mcp_approval_response()
            | beta_response_input_param__mcp_call()
            | beta_response_custom_tool_call_output_param__beta_response_custom_tool_call_output_param()
            | beta_response_custom_tool_call_param__beta_response_custom_tool_call_param()
            | beta_response_input_param__compaction_trigger()
            | beta_response_input_param__item_reference()
            | beta_response_input_param__program()
            | beta_response_input_param__program_output()
        ]
        | omit
        | undefined,
    instructions => binary() | null | omit | undefined,
    max_output_tokens => integer() | null | omit | undefined,
    max_tool_calls => integer() | null | omit | undefined,
    metadata => #{binary() => binary()} | null | omit | undefined,
    model => binary() | omit | undefined,
    moderation => response_create_params__moderation() | null | omit | undefined,
    multi_agent => response_create_params__multi_agent() | null | omit | undefined,
    parallel_tool_calls => boolean() | null | omit | undefined,
    previous_response_id => binary() | null | omit | undefined,
    prompt => beta_response_prompt_param__beta_response_prompt_param() | null | omit | undefined,
    prompt_cache_key => binary() | null | omit | undefined,
    prompt_cache_options => response_create_params__prompt_cache_options() | omit | undefined,
    prompt_cache_retention => binary() | null | omit | undefined,
    reasoning => response_create_params__reasoning() | null | omit | undefined,
    safety_identifier => binary() | null | omit | undefined,
    service_tier => binary() | null | omit | undefined,
    store => boolean() | null | omit | undefined,
    stream => boolean() | null | omit | undefined,
    stream_options => response_create_params__stream_options() | null | omit | undefined,
    temperature => number() | null | omit | undefined,
    text => beta_response_text_config_param__beta_response_text_config_param() | omit | undefined,
    tool_choice =>
        binary()
        | beta_tool_choice_allowed_param__beta_tool_choice_allowed_param()
        | beta_tool_choice_types_param__beta_tool_choice_types_param()
        | beta_tool_choice_function_param__beta_tool_choice_function_param()
        | beta_tool_choice_mcp_param__beta_tool_choice_mcp_param()
        | beta_tool_choice_custom_param__beta_tool_choice_custom_param()
        | response_create_params__tool_choice_beta_specific_programmatic_tool_calling_param()
        | beta_tool_choice_apply_patch_param__beta_tool_choice_apply_patch_param()
        | beta_tool_choice_shell_param__beta_tool_choice_shell_param()
        | omit
        | undefined,
    tools =>
        [
            beta_function_tool_param__beta_function_tool_param()
            | beta_file_search_tool_param__beta_file_search_tool_param()
            | beta_computer_tool_param__beta_computer_tool_param()
            | beta_computer_use_preview_tool_param__beta_computer_use_preview_tool_param()
            | beta_web_search_tool_param__beta_web_search_tool_param()
            | beta_tool_param__mcp()
            | beta_tool_param__code_interpreter()
            | beta_tool_param__programmatic_tool_calling()
            | beta_tool_param__image_generation()
            | beta_tool_param__local_shell()
            | beta_function_shell_tool_param__beta_function_shell_tool_param()
            | beta_custom_tool_param__beta_custom_tool_param()
            | beta_namespace_tool_param__beta_namespace_tool_param()
            | beta_tool_search_tool_param__beta_tool_search_tool_param()
            | beta_web_search_preview_tool_param__beta_web_search_preview_tool_param()
            | beta_apply_patch_tool_param__beta_apply_patch_tool_param()
        ]
        | omit
        | undefined,
    top_logprobs => integer() | null | omit | undefined,
    top_p => number() | null | omit | undefined,
    truncation => binary() | null | omit | undefined,
    user => binary() | omit | undefined,
    betas => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["responses_multi_agent=v1"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the delete operation, separate from transport settings. Supported keys
include `betas`.
""".
-type delete_params() :: #{
    betas => [binary()] | openai_request:named_value() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["file_search_call.results", "web_search_call.results", "web_search_call.action.sources", "message.input_image.image_url", "computer_call_output.output.image_url", "code_interpreter_call.outputs", "reasoning.encrypted_content", "message.output_text.logprobs"]. Erlang specs express JSON strings as binary().
%% Wire enum values: [false]. Erlang specs express JSON strings as binary().
%% Wire enum values: [true]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["responses_multi_agent=v1"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the retrieve operation, separate from transport settings. Supported keys
include `include`, `include_obfuscation`, `starting_after`, `stream`.
""".
-type retrieve_params() :: #{
    include => [binary()] | openai_request:named_value() | omit | undefined,
    include_obfuscation => boolean() | openai_request:named_value() | omit | undefined,
    starting_after => integer() | openai_request:named_value() | omit | undefined,
    stream => false | true | openai_request:named_value() | omit | undefined,
    betas => [binary()] | openai_request:named_value() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["auto", "enabled", "disabled"]. Erlang specs express JSON strings as binary().
-type response_compact_params__image() :: #{
    context_compression => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["user", "assistant", "system", "developer"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["commentary", "final_answer"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["message"]. Erlang specs express JSON strings as binary().
-type beta_easy_input_message_param__beta_easy_input_message_param() :: #{
    content =>
        binary()
        | [
            beta_response_input_text_param__beta_response_input_text_param()
            | beta_response_input_image_param__beta_response_input_image_param()
            | beta_response_input_file_param__beta_response_input_file_param()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    phase => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["user", "system", "developer"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["message"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__message() :: #{
    content =>
        [
            beta_response_input_text_param__beta_response_input_text_param()
            | beta_response_input_image_param__beta_response_input_image_param()
            | beta_response_input_file_param__beta_response_input_file_param()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    agent => beta_response_input_item_param__message_agent() | null | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["assistant"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["message"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["commentary", "final_answer"]. Erlang specs express JSON strings as binary().
-type beta_response_output_message_param__beta_response_output_message_param() :: #{
    id => binary() | omit | undefined,
    content =>
        [
            beta_response_output_text_param__beta_response_output_text_param()
            | beta_response_output_refusal_param__beta_response_output_refusal_param()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_output_message_param__agent() | null | omit | undefined,
    phase => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["in_progress", "searching", "completed", "incomplete", "failed"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["file_search_call"]. Erlang specs express JSON strings as binary().
-type beta_response_file_search_tool_call_param__beta_response_file_search_tool_call_param() :: #{
    id => binary() | omit | undefined,
    queries => [binary()] | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_file_search_tool_call_param__agent() | null | omit | undefined,
    results => [beta_response_file_search_tool_call_param__result()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["computer_call"]. Erlang specs express JSON strings as binary().
-type beta_response_computer_tool_call_param__beta_response_computer_tool_call_param() :: #{
    id => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    pending_safety_checks =>
        [beta_response_computer_tool_call_param__pending_safety_check()] | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    action =>
        beta_computer_action_param__click()
        | beta_computer_action_param__double_click()
        | beta_computer_action_param__drag()
        | beta_computer_action_param__keypress()
        | beta_computer_action_param__move()
        | beta_computer_action_param__screenshot()
        | beta_computer_action_param__scroll()
        | beta_computer_action_param__type()
        | beta_computer_action_param__wait()
        | omit
        | undefined,
    actions =>
        [
            beta_computer_action_list_param__click()
            | beta_computer_action_list_param__double_click()
            | beta_computer_action_list_param__drag()
            | beta_computer_action_list_param__keypress()
            | beta_computer_action_list_param__move()
            | beta_computer_action_list_param__screenshot()
            | beta_computer_action_list_param__scroll()
            | beta_computer_action_list_param__type()
            | beta_computer_action_list_param__wait()
        ]
        | omit
        | undefined,
    agent => beta_response_computer_tool_call_param__agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["computer_call_output"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__computer_call_output() :: #{
    call_id => binary() | omit | undefined,
    output =>
        beta_response_computer_tool_call_output_screenshot_param__beta_response_computer_tool_call_output_screenshot_param()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    acknowledged_safety_checks =>
        [beta_response_input_item_param__computer_call_output_acknowledged_safety_check()]
        | null
        | omit
        | undefined,
    agent => beta_response_input_item_param__computer_call_output_agent() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["in_progress", "searching", "completed", "incomplete", "failed"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["web_search_call"]. Erlang specs express JSON strings as binary().
-type beta_response_function_web_search_param__beta_response_function_web_search_param() :: #{
    id => binary() | omit | undefined,
    action =>
        beta_response_function_web_search_param__action_search()
        | beta_response_function_web_search_param__action_open_page()
        | beta_response_function_web_search_param__action_find_in_page()
        | omit
        | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_function_web_search_param__agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["function_call"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_function_tool_call_param__beta_response_function_tool_call_param() :: #{
    async => boolean() | omit | undefined,
    arguments => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | omit | undefined,
    agent => beta_response_function_tool_call_param__agent() | null | omit | undefined,
    caller =>
        beta_response_function_tool_call_param__caller_direct()
        | beta_response_function_tool_call_param__caller_program()
        | null
        | omit
        | undefined,
    namespace => binary() | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["function_call_output"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__function_call_output() :: #{
    output =>
        binary()
        | [
            beta_response_input_text_content_param__beta_response_input_text_content_param()
            | beta_response_input_image_content_param__beta_response_input_image_content_param()
            | beta_response_input_file_content_param__beta_response_input_file_content_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_item_param__function_call_output_agent() | null | omit | undefined,
    call_id => binary() | null | omit | undefined,
    caller =>
        beta_response_input_item_param__function_call_output_caller_direct()
        | beta_response_input_item_param__function_call_output_caller_program()
        | null
        | omit
        | undefined,
    name => binary() | null | omit | undefined,
    namespace => binary() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["agent_message"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__agent_message() :: #{
    author => binary() | omit | undefined,
    content =>
        [
            beta_response_input_text_content_param__beta_response_input_text_content_param()
            | beta_response_input_image_content_param__beta_response_input_image_content_param()
            | beta_response_input_item_param__agent_message_content_encrypted_content()
        ]
        | omit
        | undefined,
    recipient => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_item_param__agent_message_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["spawn_agent", "interrupt_agent", "list_agents", "send_message", "followup_task", "wait_agent"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["multi_agent_call"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__multi_agent_call() :: #{
    action => binary() | omit | undefined,
    arguments => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_item_param__multi_agent_call_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["spawn_agent", "interrupt_agent", "list_agents", "send_message", "followup_task", "wait_agent"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["multi_agent_call_output"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__multi_agent_call_output() :: #{
    action => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    output => [beta_response_input_item_param__multi_agent_call_output_output()] | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent =>
        beta_response_input_item_param__multi_agent_call_output_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["tool_search_call"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["server", "client"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__tool_search_call() :: #{
    arguments => openai_request:named_value() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_item_param__tool_search_call_agent() | null | omit | undefined,
    call_id => binary() | null | omit | undefined,
    execution => binary() | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["tool_search_output"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["server", "client"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_tool_search_output_item_param_param__beta_response_tool_search_output_item_param_param() :: #{
    tools =>
        [
            beta_function_tool_param__beta_function_tool_param()
            | beta_file_search_tool_param__beta_file_search_tool_param()
            | beta_computer_tool_param__beta_computer_tool_param()
            | beta_computer_use_preview_tool_param__beta_computer_use_preview_tool_param()
            | beta_web_search_tool_param__beta_web_search_tool_param()
            | beta_response_tool_search_output_item_param_param__tool_mcp()
            | beta_response_tool_search_output_item_param_param__tool_code_interpreter()
            | beta_response_tool_search_output_item_param_param__tool_programmatic_tool_calling()
            | beta_response_tool_search_output_item_param_param__tool_image_generation()
            | beta_response_tool_search_output_item_param_param__tool_local_shell()
            | beta_function_shell_tool_param__beta_function_shell_tool_param()
            | beta_custom_tool_param__beta_custom_tool_param()
            | beta_tool_search_output_namespace_tool_param__beta_tool_search_output_namespace_tool_param()
            | beta_tool_search_tool_param__beta_tool_search_tool_param()
            | beta_web_search_preview_tool_param__beta_web_search_preview_tool_param()
            | beta_apply_patch_tool_param__beta_apply_patch_tool_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_tool_search_output_item_param_param__agent() | null | omit | undefined,
    call_id => binary() | null | omit | undefined,
    execution => binary() | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["developer"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["additional_tools"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__additional_tools() :: #{
    role => binary() | omit | undefined,
    tools =>
        [
            beta_function_tool_param__beta_function_tool_param()
            | beta_file_search_tool_param__beta_file_search_tool_param()
            | beta_computer_tool_param__beta_computer_tool_param()
            | beta_computer_use_preview_tool_param__beta_computer_use_preview_tool_param()
            | beta_web_search_tool_param__beta_web_search_tool_param()
            | beta_tool_param__mcp()
            | beta_tool_param__code_interpreter()
            | beta_tool_param__programmatic_tool_calling()
            | beta_tool_param__image_generation()
            | beta_tool_param__local_shell()
            | beta_function_shell_tool_param__beta_function_shell_tool_param()
            | beta_custom_tool_param__beta_custom_tool_param()
            | beta_namespace_tool_param__beta_namespace_tool_param()
            | beta_tool_search_tool_param__beta_tool_search_tool_param()
            | beta_web_search_preview_tool_param__beta_web_search_preview_tool_param()
            | beta_apply_patch_tool_param__beta_apply_patch_tool_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_item_param__additional_tools_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["configuration_update"]. Erlang specs express JSON strings as binary().
-type beta_response_configuration_update_item_param_param__beta_response_configuration_update_item_param_param() :: #{
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_configuration_update_item_param_param__agent() | null | omit | undefined,
    reasoning =>
        beta_response_configuration_update_item_param_param__reasoning() | omit | undefined,
    text => beta_response_configuration_update_item_param_param__text() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["reasoning"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_reasoning_item_param__beta_response_reasoning_item_param() :: #{
    id => binary() | omit | undefined,
    summary => [beta_response_reasoning_item_param__summary()] | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_reasoning_item_param__agent() | null | omit | undefined,
    content => [beta_response_reasoning_item_param__content()] | omit | undefined,
    encrypted_content => binary() | null | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["compaction"]. Erlang specs express JSON strings as binary().
-type beta_response_compaction_item_param_param__beta_response_compaction_item_param_param() :: #{
    encrypted_content => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_compaction_item_param_param__agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["in_progress", "completed", "generating", "failed"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["image_generation_call"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["generate", "edit", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["transparent", "opaque", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["png", "webp", "jpeg", "gif", "svg"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "medium", "high", "xhigh", "max", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["1024x1024", "1024x1536", "1536x1024"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__image_generation_call() :: #{
    id => binary() | omit | undefined,
    result => binary() | null | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    action => binary() | null | omit | undefined,
    agent =>
        beta_response_input_item_param__image_generation_call_agent() | null | omit | undefined,
    background => binary() | null | omit | undefined,
    error => beta_response_input_item_param__image_generation_call_error() | omit | undefined,
    output_format => binary() | null | omit | undefined,
    quality => binary() | null | omit | undefined,
    revised_prompt => binary() | null | omit | undefined,
    size => binary() | null | omit | undefined,
    svg_usage =>
        beta_response_input_item_param__image_generation_call_svg_usage() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["in_progress", "completed", "incomplete", "interpreting", "failed"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["code_interpreter_call"]. Erlang specs express JSON strings as binary().
-type beta_response_code_interpreter_tool_call_param__beta_response_code_interpreter_tool_call_param() :: #{
    id => binary() | omit | undefined,
    code => binary() | null | omit | undefined,
    container_id => binary() | omit | undefined,
    outputs =>
        [
            beta_response_code_interpreter_tool_call_param__output_logs()
            | beta_response_code_interpreter_tool_call_param__output_image()
        ]
        | null
        | omit
        | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_code_interpreter_tool_call_param__agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["local_shell_call"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__local_shell_call() :: #{
    id => binary() | omit | undefined,
    action => beta_response_input_item_param__local_shell_call_action() | omit | undefined,
    call_id => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_item_param__local_shell_call_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["local_shell_call_output"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__local_shell_call_output() :: #{
    id => binary() | omit | undefined,
    output => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent =>
        beta_response_input_item_param__local_shell_call_output_agent() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["shell_call"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__shell_call() :: #{
    action => beta_response_input_item_param__shell_call_action() | omit | undefined,
    call_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_item_param__shell_call_agent() | null | omit | undefined,
    caller =>
        beta_response_input_item_param__shell_call_caller_direct()
        | beta_response_input_item_param__shell_call_caller_program()
        | null
        | omit
        | undefined,
    environment =>
        beta_local_environment_param__beta_local_environment_param()
        | beta_container_reference_param__beta_container_reference_param()
        | null
        | omit
        | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["shell_call_output"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__shell_call_output() :: #{
    call_id => binary() | omit | undefined,
    output =>
        [
            beta_response_function_shell_call_output_content_param__beta_response_function_shell_call_output_content_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_item_param__shell_call_output_agent() | null | omit | undefined,
    caller =>
        beta_response_input_item_param__shell_call_output_caller_direct()
        | beta_response_input_item_param__shell_call_output_caller_program()
        | null
        | omit
        | undefined,
    max_output_length => integer() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["in_progress", "completed"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["apply_patch_call"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__apply_patch_call() :: #{
    call_id => binary() | omit | undefined,
    operation =>
        beta_response_input_item_param__apply_patch_call_operation_create_file()
        | beta_response_input_item_param__apply_patch_call_operation_delete_file()
        | beta_response_input_item_param__apply_patch_call_operation_update_file()
        | omit
        | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_item_param__apply_patch_call_agent() | null | omit | undefined,
    caller =>
        beta_response_input_item_param__apply_patch_call_caller_direct()
        | beta_response_input_item_param__apply_patch_call_caller_program()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["completed", "failed"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["apply_patch_call_output"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__apply_patch_call_output() :: #{
    call_id => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent =>
        beta_response_input_item_param__apply_patch_call_output_agent() | null | omit | undefined,
    caller =>
        beta_response_input_item_param__apply_patch_call_output_caller_direct()
        | beta_response_input_item_param__apply_patch_call_output_caller_program()
        | null
        | omit
        | undefined,
    output => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_list_tools"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__mcp_list_tools() :: #{
    id => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    tools => [beta_response_input_item_param__mcp_list_tools_tool()] | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_item_param__mcp_list_tools_agent() | null | omit | undefined,
    error => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_approval_request"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__mcp_approval_request() :: #{
    id => binary() | omit | undefined,
    arguments => binary() | omit | undefined,
    name => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_item_param__mcp_approval_request_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_approval_response"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__mcp_approval_response() :: #{
    approval_request_id => binary() | omit | undefined,
    approve => boolean() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent =>
        beta_response_input_item_param__mcp_approval_response_agent() | null | omit | undefined,
    reason => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_call"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete", "calling", "failed"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__mcp_call() :: #{
    id => binary() | omit | undefined,
    arguments => binary() | omit | undefined,
    name => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_item_param__mcp_call_agent() | null | omit | undefined,
    approval_request_id => binary() | null | omit | undefined,
    error =>
        beta_mcp_tool_call_error_param__mcp_protocol_error()
        | beta_mcp_tool_call_error_param__mcp_tool_execution_error()
        | beta_mcp_tool_call_error_param__h_t_t_p_error()
        | null
        | omit
        | undefined,
    output => binary() | null | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["custom_tool_call_output"]. Erlang specs express JSON strings as binary().
-type beta_response_custom_tool_call_output_param__beta_response_custom_tool_call_output_param() :: #{
    call_id => binary() | omit | undefined,
    output =>
        binary()
        | [
            beta_response_input_text_param__beta_response_input_text_param()
            | beta_response_input_image_param__beta_response_input_image_param()
            | beta_response_input_file_param__beta_response_input_file_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | omit | undefined,
    agent => beta_response_custom_tool_call_output_param__agent() | null | omit | undefined,
    caller =>
        beta_response_custom_tool_call_output_param__caller_direct()
        | beta_response_custom_tool_call_output_param__caller_program()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["custom_tool_call"]. Erlang specs express JSON strings as binary().
-type beta_response_custom_tool_call_param__beta_response_custom_tool_call_param() :: #{
    async => boolean() | omit | undefined,
    call_id => binary() | omit | undefined,
    input => binary() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | omit | undefined,
    agent => beta_response_custom_tool_call_param__agent() | null | omit | undefined,
    caller =>
        beta_response_custom_tool_call_param__caller_direct()
        | beta_response_custom_tool_call_param__caller_program()
        | null
        | omit
        | undefined,
    namespace => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["compaction_trigger"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__compaction_trigger() :: #{
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_item_param__compaction_trigger_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["item_reference"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__item_reference() :: #{
    id => binary() | omit | undefined,
    agent => beta_response_input_item_param__item_reference_agent() | null | omit | undefined,
    type => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__program() :: #{
    id => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    code => binary() | omit | undefined,
    fingerprint => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_item_param__program_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["completed", "incomplete"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["program_output"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__program_output() :: #{
    id => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    result => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_item_param__program_output_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["implicit", "explicit"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["30m"]. Erlang specs express JSON strings as binary().
-type response_compact_params__prompt_cache_options() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["standard", "daybreak_blue", "daybreak_red"]. Erlang specs express JSON strings as binary().
-type response_create_params__access_programs() :: #{
    cyber => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_create_params__context_management() :: #{
    type => binary() | omit | undefined,
    compact_threshold => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_conversation_param_param__beta_response_conversation_param_param() :: #{
    id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["auto", "enabled", "disabled"]. Erlang specs express JSON strings as binary().
-type response_create_params__image() :: #{
    context_compression => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["user", "system", "developer"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["message"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__message() :: #{
    content =>
        [
            beta_response_input_text_param__beta_response_input_text_param()
            | beta_response_input_image_param__beta_response_input_image_param()
            | beta_response_input_file_param__beta_response_input_file_param()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    agent => beta_response_input_param__message_agent() | null | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["computer_call_output"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__computer_call_output() :: #{
    call_id => binary() | omit | undefined,
    output =>
        beta_response_computer_tool_call_output_screenshot_param__beta_response_computer_tool_call_output_screenshot_param()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    acknowledged_safety_checks =>
        [beta_response_input_param__computer_call_output_acknowledged_safety_check()]
        | null
        | omit
        | undefined,
    agent => beta_response_input_param__computer_call_output_agent() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["function_call_output"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__function_call_output() :: #{
    output =>
        binary()
        | [
            beta_response_input_text_content_param__beta_response_input_text_content_param()
            | beta_response_input_image_content_param__beta_response_input_image_content_param()
            | beta_response_input_file_content_param__beta_response_input_file_content_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__function_call_output_agent() | null | omit | undefined,
    call_id => binary() | null | omit | undefined,
    caller =>
        beta_response_input_param__function_call_output_caller_direct()
        | beta_response_input_param__function_call_output_caller_program()
        | null
        | omit
        | undefined,
    name => binary() | null | omit | undefined,
    namespace => binary() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["agent_message"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__agent_message() :: #{
    author => binary() | omit | undefined,
    content =>
        [
            beta_response_input_text_content_param__beta_response_input_text_content_param()
            | beta_response_input_image_content_param__beta_response_input_image_content_param()
            | beta_response_input_param__agent_message_content_encrypted_content()
        ]
        | omit
        | undefined,
    recipient => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__agent_message_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["spawn_agent", "interrupt_agent", "list_agents", "send_message", "followup_task", "wait_agent"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["multi_agent_call"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__multi_agent_call() :: #{
    action => binary() | omit | undefined,
    arguments => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__multi_agent_call_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["spawn_agent", "interrupt_agent", "list_agents", "send_message", "followup_task", "wait_agent"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["multi_agent_call_output"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__multi_agent_call_output() :: #{
    action => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    output => [beta_response_input_param__multi_agent_call_output_output()] | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__multi_agent_call_output_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["tool_search_call"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["server", "client"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__tool_search_call() :: #{
    arguments => openai_request:named_value() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__tool_search_call_agent() | null | omit | undefined,
    call_id => binary() | null | omit | undefined,
    execution => binary() | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["developer"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["additional_tools"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__additional_tools() :: #{
    role => binary() | omit | undefined,
    tools =>
        [
            beta_function_tool_param__beta_function_tool_param()
            | beta_file_search_tool_param__beta_file_search_tool_param()
            | beta_computer_tool_param__beta_computer_tool_param()
            | beta_computer_use_preview_tool_param__beta_computer_use_preview_tool_param()
            | beta_web_search_tool_param__beta_web_search_tool_param()
            | beta_tool_param__mcp()
            | beta_tool_param__code_interpreter()
            | beta_tool_param__programmatic_tool_calling()
            | beta_tool_param__image_generation()
            | beta_tool_param__local_shell()
            | beta_function_shell_tool_param__beta_function_shell_tool_param()
            | beta_custom_tool_param__beta_custom_tool_param()
            | beta_namespace_tool_param__beta_namespace_tool_param()
            | beta_tool_search_tool_param__beta_tool_search_tool_param()
            | beta_web_search_preview_tool_param__beta_web_search_preview_tool_param()
            | beta_apply_patch_tool_param__beta_apply_patch_tool_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__additional_tools_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["in_progress", "completed", "generating", "failed"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["image_generation_call"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["generate", "edit", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["transparent", "opaque", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["png", "webp", "jpeg", "gif", "svg"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "medium", "high", "xhigh", "max", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["1024x1024", "1024x1536", "1536x1024"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__image_generation_call() :: #{
    id => binary() | omit | undefined,
    result => binary() | null | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    action => binary() | null | omit | undefined,
    agent => beta_response_input_param__image_generation_call_agent() | null | omit | undefined,
    background => binary() | null | omit | undefined,
    error => beta_response_input_param__image_generation_call_error() | omit | undefined,
    output_format => binary() | null | omit | undefined,
    quality => binary() | null | omit | undefined,
    revised_prompt => binary() | null | omit | undefined,
    size => binary() | null | omit | undefined,
    svg_usage => beta_response_input_param__image_generation_call_svg_usage() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["local_shell_call"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__local_shell_call() :: #{
    id => binary() | omit | undefined,
    action => beta_response_input_param__local_shell_call_action() | omit | undefined,
    call_id => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_param__local_shell_call_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["local_shell_call_output"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__local_shell_call_output() :: #{
    id => binary() | omit | undefined,
    output => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_param__local_shell_call_output_agent() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["shell_call"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__shell_call() :: #{
    action => beta_response_input_param__shell_call_action() | omit | undefined,
    call_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__shell_call_agent() | null | omit | undefined,
    caller =>
        beta_response_input_param__shell_call_caller_direct()
        | beta_response_input_param__shell_call_caller_program()
        | null
        | omit
        | undefined,
    environment =>
        beta_local_environment_param__beta_local_environment_param()
        | beta_container_reference_param__beta_container_reference_param()
        | null
        | omit
        | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["shell_call_output"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__shell_call_output() :: #{
    call_id => binary() | omit | undefined,
    output =>
        [
            beta_response_function_shell_call_output_content_param__beta_response_function_shell_call_output_content_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__shell_call_output_agent() | null | omit | undefined,
    caller =>
        beta_response_input_param__shell_call_output_caller_direct()
        | beta_response_input_param__shell_call_output_caller_program()
        | null
        | omit
        | undefined,
    max_output_length => integer() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["in_progress", "completed"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["apply_patch_call"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__apply_patch_call() :: #{
    call_id => binary() | omit | undefined,
    operation =>
        beta_response_input_param__apply_patch_call_operation_create_file()
        | beta_response_input_param__apply_patch_call_operation_delete_file()
        | beta_response_input_param__apply_patch_call_operation_update_file()
        | omit
        | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__apply_patch_call_agent() | null | omit | undefined,
    caller =>
        beta_response_input_param__apply_patch_call_caller_direct()
        | beta_response_input_param__apply_patch_call_caller_program()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["completed", "failed"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["apply_patch_call_output"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__apply_patch_call_output() :: #{
    call_id => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__apply_patch_call_output_agent() | null | omit | undefined,
    caller =>
        beta_response_input_param__apply_patch_call_output_caller_direct()
        | beta_response_input_param__apply_patch_call_output_caller_program()
        | null
        | omit
        | undefined,
    output => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_list_tools"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__mcp_list_tools() :: #{
    id => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    tools => [beta_response_input_param__mcp_list_tools_tool()] | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_param__mcp_list_tools_agent() | null | omit | undefined,
    error => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_approval_request"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__mcp_approval_request() :: #{
    id => binary() | omit | undefined,
    arguments => binary() | omit | undefined,
    name => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_param__mcp_approval_request_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_approval_response"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__mcp_approval_response() :: #{
    approval_request_id => binary() | omit | undefined,
    approve => boolean() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__mcp_approval_response_agent() | null | omit | undefined,
    reason => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_call"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["in_progress", "completed", "incomplete", "calling", "failed"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__mcp_call() :: #{
    id => binary() | omit | undefined,
    arguments => binary() | omit | undefined,
    name => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_param__mcp_call_agent() | null | omit | undefined,
    approval_request_id => binary() | null | omit | undefined,
    error =>
        beta_mcp_tool_call_error_param__mcp_protocol_error()
        | beta_mcp_tool_call_error_param__mcp_tool_execution_error()
        | beta_mcp_tool_call_error_param__h_t_t_p_error()
        | null
        | omit
        | undefined,
    output => binary() | null | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["compaction_trigger"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__compaction_trigger() :: #{
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    agent => beta_response_input_param__compaction_trigger_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["item_reference"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__item_reference() :: #{
    id => binary() | omit | undefined,
    agent => beta_response_input_param__item_reference_agent() | null | omit | undefined,
    type => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__program() :: #{
    id => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    code => binary() | omit | undefined,
    fingerprint => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_param__program_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["completed", "incomplete"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["program_output"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__program_output() :: #{
    id => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    result => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    agent => beta_response_input_param__program_output_agent() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_create_params__moderation() :: #{
    model => binary() | omit | undefined,
    policy => response_create_params__moderation_policy() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_create_params__multi_agent() :: #{
    enabled => boolean() | omit | undefined,
    max_concurrent_subagents => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_prompt_param__beta_response_prompt_param() :: #{
    id => binary() | omit | undefined,
    variables =>
        #{
            binary() =>
                binary()
                | beta_response_input_text_param__beta_response_input_text_param()
                | beta_response_input_image_param__beta_response_input_image_param()
                | beta_response_input_file_param__beta_response_input_file_param()
        }
        | null
        | omit
        | undefined,
    version => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["implicit", "explicit"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["30m", "12h"]. Erlang specs express JSON strings as binary().
-type response_create_params__prompt_cache_options() :: #{
    comparison_response_id => binary() | null | omit | undefined,
    mode => binary() | omit | undefined,
    prewarm => boolean() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["auto", "current_turn", "all_turns"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["none", "minimal", "low", "medium", "high", "xhigh", "max"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["auto", "concise", "detailed"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["standard", "pro"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["auto", "concise", "detailed"]. Erlang specs express JSON strings as binary().
-type response_create_params__reasoning() :: #{
    context => binary() | null | omit | undefined,
    effort => binary() | null | omit | undefined,
    generate_summary => binary() | null | omit | undefined,
    mode => binary() | omit | undefined,
    summary => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_create_params__stream_options() :: #{
    include_obfuscation => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["low", "medium", "high"]. Erlang specs express JSON strings as binary().
-type beta_response_text_config_param__beta_response_text_config_param() :: #{
    format =>
        beta_response_format_text_config_param__text()
        | beta_response_format_text_json_schema_config_param__beta_response_format_text_j_s_o_n_schema_config_param()
        | beta_response_format_text_config_param__j_s_o_n_object()
        | omit
        | undefined,
    verbosity => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["auto", "required"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["allowed_tools"]. Erlang specs express JSON strings as binary().
-type beta_tool_choice_allowed_param__beta_tool_choice_allowed_param() :: #{
    mode => binary() | omit | undefined,
    tools => [#{binary() => openai_request:named_value()}] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["file_search", "web_search_preview", "computer", "computer_use_preview", "computer_use", "web_search_preview_2025_03_11", "image_generation", "code_interpreter"]. Erlang specs express JSON strings as binary().
-type beta_tool_choice_types_param__beta_tool_choice_types_param() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["function"]. Erlang specs express JSON strings as binary().
-type beta_tool_choice_function_param__beta_tool_choice_function_param() :: #{
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp"]. Erlang specs express JSON strings as binary().
-type beta_tool_choice_mcp_param__beta_tool_choice_mcp_param() :: #{
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    name => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["custom"]. Erlang specs express JSON strings as binary().
-type beta_tool_choice_custom_param__beta_tool_choice_custom_param() :: #{
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["programmatic_tool_calling"]. Erlang specs express JSON strings as binary().
-type response_create_params__tool_choice_beta_specific_programmatic_tool_calling_param() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["apply_patch"]. Erlang specs express JSON strings as binary().
-type beta_tool_choice_apply_patch_param__beta_tool_choice_apply_patch_param() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["shell"]. Erlang specs express JSON strings as binary().
-type beta_tool_choice_shell_param__beta_tool_choice_shell_param() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["function"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["direct", "programmatic"]. Erlang specs express JSON strings as binary().
-type beta_function_tool_param__beta_function_tool_param() :: #{
    async => boolean() | omit | undefined,
    name => binary() | omit | undefined,
    parameters => #{binary() => openai_request:named_value()} | null | omit | undefined,
    strict => boolean() | null | omit | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    description => binary() | null | omit | undefined,
    output_schema => #{binary() => openai_request:named_value()} | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["file_search"]. Erlang specs express JSON strings as binary().
-type beta_file_search_tool_param__beta_file_search_tool_param() :: #{
    type => binary() | omit | undefined,
    vector_store_ids => [binary()] | omit | undefined,
    filters =>
        beta_file_search_tool_param__filters_comparison_filter()
        | beta_file_search_tool_param__filters_compound_filter()
        | null
        | omit
        | undefined,
    max_num_results => integer() | omit | undefined,
    ranking_options => beta_file_search_tool_param__ranking_options() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["computer"]. Erlang specs express JSON strings as binary().
-type beta_computer_tool_param__beta_computer_tool_param() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["windows", "mac", "linux", "ubuntu", "browser"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["computer_use_preview"]. Erlang specs express JSON strings as binary().
-type beta_computer_use_preview_tool_param__beta_computer_use_preview_tool_param() :: #{
    display_height => integer() | omit | undefined,
    display_width => integer() | omit | undefined,
    environment => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["web_search", "web_search_2025_08_26"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "medium", "high"]. Erlang specs express JSON strings as binary().
-type beta_web_search_tool_param__beta_web_search_tool_param() :: #{
    type => binary() | omit | undefined,
    external_web_access => boolean() | omit | undefined,
    filters => beta_web_search_tool_param__filters() | null | omit | undefined,
    search_context_size => binary() | omit | undefined,
    user_location => beta_web_search_tool_param__user_location() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["direct", "programmatic"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["connector_dropbox", "connector_gmail", "connector_googlecalendar", "connector_googledrive", "connector_microsoftteams", "connector_outlookcalendar", "connector_outlookemail", "connector_sharepoint"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["always", "never"]. Erlang specs express JSON strings as binary().
-type beta_tool_param__mcp() :: #{
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    allowed_tools =>
        [binary()] | beta_tool_param__mcp_allowed_tools_mcp_tool_filter() | null | omit | undefined,
    authorization => binary() | omit | undefined,
    connector_id => binary() | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    headers => #{binary() => binary()} | null | omit | undefined,
    require_approval =>
        beta_tool_param__mcp_require_approval_mcp_tool_approval_filter()
        | binary()
        | null
        | omit
        | undefined,
    server_description => binary() | omit | undefined,
    server_url => binary() | omit | undefined,
    tunnel_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["code_interpreter"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["direct", "programmatic"]. Erlang specs express JSON strings as binary().
-type beta_tool_param__code_interpreter() :: #{
    container =>
        binary()
        | beta_tool_param__code_interpreter_container_code_interpreter_tool_auto()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["programmatic_tool_calling"]. Erlang specs express JSON strings as binary().
-type beta_tool_param__programmatic_tool_calling() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["image_generation"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["generate", "edit", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["transparent", "opaque", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "medium", "high"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["high", "low"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["gpt-image-1", "gpt-image-1-mini", "gpt-image-2", "gpt-image-2-2026-04-21", "gpt-image-2.5-sunburst", "gpt-image-2.5-sunburst-2026-09-08", "gpt-image-2.5-flare", "gpt-image-2.5-flare-2026-09-08", "gpt-image-2.6-sunburst", "gpt-image-2.6-flare", "gpt-image-1.5", "chatgpt-image-latest"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["auto", "low"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["png", "webp", "jpeg", "gif", "svg"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "medium", "high", "xhigh", "max", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["1024x1024", "1024x1536", "1536x1024", "auto"]. Erlang specs express JSON strings as binary().
-type beta_tool_param__image_generation() :: #{
    type => binary() | omit | undefined,
    action => binary() | omit | undefined,
    background => binary() | omit | undefined,
    complexity => binary() | omit | undefined,
    frame_count => integer() | omit | undefined,
    frame_duration_ms => integer() | omit | undefined,
    input_fidelity => binary() | null | omit | undefined,
    input_image_mask => beta_tool_param__image_generation_input_image_mask() | omit | undefined,
    model => binary() | omit | undefined,
    moderation => binary() | omit | undefined,
    output_compression => integer() | omit | undefined,
    output_format => binary() | omit | undefined,
    partial_images => integer() | omit | undefined,
    quality => binary() | omit | undefined,
    size => binary() | omit | undefined,
    svg => beta_tool_param__image_generation_svg() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["local_shell"]. Erlang specs express JSON strings as binary().
-type beta_tool_param__local_shell() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["shell"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["direct", "programmatic"]. Erlang specs express JSON strings as binary().
-type beta_function_shell_tool_param__beta_function_shell_tool_param() :: #{
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    environment =>
        beta_container_auto_param__beta_container_auto_param()
        | beta_local_environment_param__beta_local_environment_param()
        | beta_container_reference_param__beta_container_reference_param()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["custom"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["direct", "programmatic"]. Erlang specs express JSON strings as binary().
-type beta_custom_tool_param__beta_custom_tool_param() :: #{
    async => boolean() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    description => binary() | omit | undefined,
    format =>
        beta_custom_tool_param__format_text()
        | beta_custom_tool_param__format_grammar()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["namespace"]. Erlang specs express JSON strings as binary().
-type beta_namespace_tool_param__beta_namespace_tool_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    tools =>
        [
            beta_namespace_tool_param__tool_function()
            | beta_custom_tool_param__beta_custom_tool_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["tool_search"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["server", "client"]. Erlang specs express JSON strings as binary().
-type beta_tool_search_tool_param__beta_tool_search_tool_param() :: #{
    type => binary() | omit | undefined,
    description => binary() | null | omit | undefined,
    execution => binary() | omit | undefined,
    parameters => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["web_search_preview", "web_search_preview_2025_03_11"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["text", "image"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "medium", "high"]. Erlang specs express JSON strings as binary().
-type beta_web_search_preview_tool_param__beta_web_search_preview_tool_param() :: #{
    type => binary() | omit | undefined,
    search_content_types => [binary()] | omit | undefined,
    search_context_size => binary() | omit | undefined,
    user_location => beta_web_search_preview_tool_param__user_location() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["apply_patch"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["direct", "programmatic"]. Erlang specs express JSON strings as binary().
-type beta_apply_patch_tool_param__beta_apply_patch_tool_param() :: #{
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input_text"]. Erlang specs express JSON strings as binary().
-type beta_response_input_text_param__beta_response_input_text_param() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    prompt_cache_breakpoint =>
        beta_response_input_text_param__prompt_cache_breakpoint() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["low", "high", "auto", "original"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["input_image"]. Erlang specs express JSON strings as binary().
-type beta_response_input_image_param__beta_response_input_image_param() :: #{
    detail => binary() | omit | undefined,
    type => binary() | omit | undefined,
    file_id => binary() | null | omit | undefined,
    image_url => binary() | null | omit | undefined,
    prompt_cache_breakpoint =>
        beta_response_input_image_param__prompt_cache_breakpoint() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input_file"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["auto", "low", "high"]. Erlang specs express JSON strings as binary().
-type beta_response_input_file_param__beta_response_input_file_param() :: #{
    type => binary() | omit | undefined,
    detail => binary() | omit | undefined,
    file_data => binary() | omit | undefined,
    file_id => binary() | null | omit | undefined,
    file_url => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    prompt_cache_breakpoint =>
        beta_response_input_file_param__prompt_cache_breakpoint() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__message_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["output_text"]. Erlang specs express JSON strings as binary().
-type beta_response_output_text_param__beta_response_output_text_param() :: #{
    annotations =>
        [
            beta_response_output_text_param__annotation_file_citation()
            | beta_response_output_text_param__annotation_u_r_l_citation()
            | beta_response_output_text_param__annotation_container_file_citation()
            | beta_response_output_text_param__annotation_file_path()
        ]
        | omit
        | undefined,
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    logprobs => [beta_response_output_text_param__logprob()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["refusal"]. Erlang specs express JSON strings as binary().
-type beta_response_output_refusal_param__beta_response_output_refusal_param() :: #{
    refusal => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_output_message_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_file_search_tool_call_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_file_search_tool_call_param__result() :: #{
    attributes => #{binary() => binary() | number() | boolean()} | null | omit | undefined,
    file_id => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    score => number() | omit | undefined,
    text => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_computer_tool_call_param__pending_safety_check() :: #{
    id => binary() | omit | undefined,
    code => binary() | null | omit | undefined,
    message => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["left", "right", "wheel", "back", "forward"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["click"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_param__click() :: #{
    button => binary() | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["double_click"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_param__double_click() :: #{
    keys => [binary()] | null | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["drag"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_param__drag() :: #{
    path => [beta_computer_action_param__drag_path()] | omit | undefined,
    type => binary() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["keypress"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_param__keypress() :: #{
    keys => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["move"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_param__move() :: #{
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["screenshot"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_param__screenshot() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["scroll"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_param__scroll() :: #{
    scroll_x => integer() | omit | undefined,
    scroll_y => integer() | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["type"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_param__type() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["wait"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_param__wait() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["left", "right", "wheel", "back", "forward"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["click"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_list_param__click() :: #{
    button => binary() | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["double_click"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_list_param__double_click() :: #{
    keys => [binary()] | null | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["drag"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_list_param__drag() :: #{
    path => [beta_computer_action_list_param__drag_path()] | omit | undefined,
    type => binary() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["keypress"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_list_param__keypress() :: #{
    keys => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["move"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_list_param__move() :: #{
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["screenshot"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_list_param__screenshot() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["scroll"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_list_param__scroll() :: #{
    scroll_x => integer() | omit | undefined,
    scroll_y => integer() | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["type"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_list_param__type() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["wait"]. Erlang specs express JSON strings as binary().
-type beta_computer_action_list_param__wait() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_computer_tool_call_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["computer_screenshot"]. Erlang specs express JSON strings as binary().
-type beta_response_computer_tool_call_output_screenshot_param__beta_response_computer_tool_call_output_screenshot_param() :: #{
    type => binary() | omit | undefined,
    file_id => binary() | omit | undefined,
    image_url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__computer_call_output_acknowledged_safety_check() :: #{
    id => binary() | omit | undefined,
    code => binary() | null | omit | undefined,
    message => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__computer_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["search"]. Erlang specs express JSON strings as binary().
-type beta_response_function_web_search_param__action_search() :: #{
    type => binary() | omit | undefined,
    queries => [binary()] | omit | undefined,
    query => binary() | omit | undefined,
    sources => [beta_response_function_web_search_param__action_search_source()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["open_page"]. Erlang specs express JSON strings as binary().
-type beta_response_function_web_search_param__action_open_page() :: #{
    type => binary() | omit | undefined,
    url => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["find_in_page"]. Erlang specs express JSON strings as binary().
-type beta_response_function_web_search_param__action_find_in_page() :: #{
    pattern => binary() | omit | undefined,
    type => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_function_web_search_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_function_tool_call_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_function_tool_call_param__caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_function_tool_call_param__caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input_text"]. Erlang specs express JSON strings as binary().
-type beta_response_input_text_content_param__beta_response_input_text_content_param() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    prompt_cache_breakpoint =>
        beta_response_input_text_content_param__prompt_cache_breakpoint() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input_image"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "high", "auto", "original"]. Erlang specs express JSON strings as binary().
-type beta_response_input_image_content_param__beta_response_input_image_content_param() :: #{
    type => binary() | omit | undefined,
    detail => binary() | null | omit | undefined,
    file_id => binary() | null | omit | undefined,
    image_url => binary() | null | omit | undefined,
    prompt_cache_breakpoint =>
        beta_response_input_image_content_param__prompt_cache_breakpoint()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input_file"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["auto", "low", "high"]. Erlang specs express JSON strings as binary().
-type beta_response_input_file_content_param__beta_response_input_file_content_param() :: #{
    type => binary() | omit | undefined,
    detail => binary() | omit | undefined,
    file_data => binary() | null | omit | undefined,
    file_id => binary() | null | omit | undefined,
    file_url => binary() | null | omit | undefined,
    filename => binary() | null | omit | undefined,
    prompt_cache_breakpoint =>
        beta_response_input_file_content_param__prompt_cache_breakpoint() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__function_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__function_call_output_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__function_call_output_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["encrypted_content"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__agent_message_content_encrypted_content() :: #{
    encrypted_content => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__agent_message_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__multi_agent_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["output_text"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__multi_agent_call_output_output() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    annotations =>
        [
            beta_response_input_item_param__multi_agent_call_output_output_annotation_file_citation()
            | beta_response_input_item_param__multi_agent_call_output_output_annotation_u_r_l_citation()
            | beta_response_input_item_param__multi_agent_call_output_output_annotation_container_file_citation()
        ]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__multi_agent_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__tool_search_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["direct", "programmatic"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["connector_dropbox", "connector_gmail", "connector_googlecalendar", "connector_googledrive", "connector_microsoftteams", "connector_outlookcalendar", "connector_outlookemail", "connector_sharepoint"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["always", "never"]. Erlang specs express JSON strings as binary().
-type beta_response_tool_search_output_item_param_param__tool_mcp() :: #{
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    allowed_tools =>
        [binary()]
        | beta_response_tool_search_output_item_param_param__tool_mcp_allowed_tools_mcp_tool_filter()
        | null
        | omit
        | undefined,
    authorization => binary() | omit | undefined,
    connector_id => binary() | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    headers => #{binary() => binary()} | null | omit | undefined,
    require_approval =>
        beta_response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter()
        | binary()
        | null
        | omit
        | undefined,
    server_description => binary() | omit | undefined,
    server_url => binary() | omit | undefined,
    tunnel_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["code_interpreter"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["direct", "programmatic"]. Erlang specs express JSON strings as binary().
-type beta_response_tool_search_output_item_param_param__tool_code_interpreter() :: #{
    container =>
        binary()
        | beta_response_tool_search_output_item_param_param__tool_code_interpreter_container_code_interpreter_tool_auto()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["programmatic_tool_calling"]. Erlang specs express JSON strings as binary().
-type beta_response_tool_search_output_item_param_param__tool_programmatic_tool_calling() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["image_generation"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["generate", "edit", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["transparent", "opaque", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "medium", "high"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["high", "low"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["gpt-image-1", "gpt-image-1-mini", "gpt-image-2", "gpt-image-2-2026-04-21", "gpt-image-2.5-sunburst", "gpt-image-2.5-sunburst-2026-09-08", "gpt-image-2.5-flare", "gpt-image-2.5-flare-2026-09-08", "gpt-image-2.6-sunburst", "gpt-image-2.6-flare", "gpt-image-1.5", "chatgpt-image-latest"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["auto", "low"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["png", "webp", "jpeg", "gif", "svg"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["low", "medium", "high", "xhigh", "max", "auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["1024x1024", "1024x1536", "1536x1024", "auto"]. Erlang specs express JSON strings as binary().
-type beta_response_tool_search_output_item_param_param__tool_image_generation() :: #{
    type => binary() | omit | undefined,
    action => binary() | omit | undefined,
    background => binary() | omit | undefined,
    complexity => binary() | omit | undefined,
    frame_count => integer() | omit | undefined,
    frame_duration_ms => integer() | omit | undefined,
    input_fidelity => binary() | null | omit | undefined,
    input_image_mask =>
        beta_response_tool_search_output_item_param_param__tool_image_generation_input_image_mask()
        | omit
        | undefined,
    model => binary() | omit | undefined,
    moderation => binary() | omit | undefined,
    output_compression => integer() | omit | undefined,
    output_format => binary() | omit | undefined,
    partial_images => integer() | omit | undefined,
    quality => binary() | omit | undefined,
    size => binary() | omit | undefined,
    svg =>
        beta_response_tool_search_output_item_param_param__tool_image_generation_svg()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["local_shell"]. Erlang specs express JSON strings as binary().
-type beta_response_tool_search_output_item_param_param__tool_local_shell() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["namespace"]. Erlang specs express JSON strings as binary().
-type beta_tool_search_output_namespace_tool_param__beta_tool_search_output_namespace_tool_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    tools =>
        [
            beta_tool_search_output_namespace_tool_param__tool_function()
            | beta_custom_tool_param__beta_custom_tool_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_tool_search_output_item_param_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__additional_tools_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_configuration_update_item_param_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["none", "minimal", "low", "medium", "high", "xhigh", "max"]. Erlang specs express JSON strings as binary().
-type beta_response_configuration_update_item_param_param__reasoning() :: #{
    effort => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_configuration_update_item_param_param__text() :: #{
    format =>
        beta_response_configuration_update_item_param_param__text_format_text()
        | beta_response_format_text_json_schema_config_param__beta_response_format_text_j_s_o_n_schema_config_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["summary_text"]. Erlang specs express JSON strings as binary().
-type beta_response_reasoning_item_param__summary() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_reasoning_item_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["reasoning_text"]. Erlang specs express JSON strings as binary().
-type beta_response_reasoning_item_param__content() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_compaction_item_param_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__image_generation_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__image_generation_call_error() :: #{
    code => binary() | null | omit | undefined,
    message => binary() | omit | undefined,
    param => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    moderation_details =>
        beta_response_input_item_param__image_generation_call_error_moderation_details()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__image_generation_call_svg_usage() :: #{
    input_tokens => integer() | omit | undefined,
    model => binary() | omit | undefined,
    output_tokens => integer() | omit | undefined,
    reasoning_tokens => integer() | omit | undefined,
    total_tokens => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["logs"]. Erlang specs express JSON strings as binary().
-type beta_response_code_interpreter_tool_call_param__output_logs() :: #{
    logs => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["image"]. Erlang specs express JSON strings as binary().
-type beta_response_code_interpreter_tool_call_param__output_image() :: #{
    type => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_code_interpreter_tool_call_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["exec"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__local_shell_call_action() :: #{
    command => [binary()] | omit | undefined,
    env => #{binary() => binary()} | omit | undefined,
    type => binary() | omit | undefined,
    timeout_ms => integer() | null | omit | undefined,
    user => binary() | null | omit | undefined,
    working_directory => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__local_shell_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__local_shell_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__shell_call_action() :: #{
    commands => [binary()] | omit | undefined,
    max_output_length => integer() | null | omit | undefined,
    timeout_ms => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__shell_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__shell_call_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__shell_call_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["local"]. Erlang specs express JSON strings as binary().
-type beta_local_environment_param__beta_local_environment_param() :: #{
    type => binary() | omit | undefined,
    skills => [beta_local_skill_param__beta_local_skill_param()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["container_reference"]. Erlang specs express JSON strings as binary().
-type beta_container_reference_param__beta_container_reference_param() :: #{
    container_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_function_shell_call_output_content_param__beta_response_function_shell_call_output_content_param() :: #{
    outcome =>
        beta_response_function_shell_call_output_content_param__outcome_timeout()
        | beta_response_function_shell_call_output_content_param__outcome_exit()
        | omit
        | undefined,
    stderr => binary() | omit | undefined,
    stdout => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__shell_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__shell_call_output_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__shell_call_output_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["create_file"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__apply_patch_call_operation_create_file() :: #{
    diff => binary() | omit | undefined,
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["delete_file"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__apply_patch_call_operation_delete_file() :: #{
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["update_file"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__apply_patch_call_operation_update_file() :: #{
    diff => binary() | omit | undefined,
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__apply_patch_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__apply_patch_call_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__apply_patch_call_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__apply_patch_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__apply_patch_call_output_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__apply_patch_call_output_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__mcp_list_tools_tool() :: #{
    input_schema => openai_request:named_value() | omit | undefined,
    name => binary() | omit | undefined,
    annotations => openai_request:named_value() | null | omit | undefined,
    description => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__mcp_list_tools_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__mcp_approval_request_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__mcp_approval_response_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__mcp_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_protocol_error"]. Erlang specs express JSON strings as binary().
-type beta_mcp_tool_call_error_param__mcp_protocol_error() :: #{
    code => integer() | omit | undefined,
    message => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["mcp_tool_execution_error"]. Erlang specs express JSON strings as binary().
-type beta_mcp_tool_call_error_param__mcp_tool_execution_error() :: #{
    content => openai_request:named_value() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["http_error"]. Erlang specs express JSON strings as binary().
-type beta_mcp_tool_call_error_param__h_t_t_p_error() :: #{
    code => integer() | omit | undefined,
    message => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_custom_tool_call_output_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_custom_tool_call_output_param__caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_custom_tool_call_output_param__caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_custom_tool_call_param__agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_custom_tool_call_param__caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_custom_tool_call_param__caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__compaction_trigger_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__item_reference_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__program_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_item_param__program_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__message_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__computer_call_output_acknowledged_safety_check() :: #{
    id => binary() | omit | undefined,
    code => binary() | null | omit | undefined,
    message => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__computer_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__function_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__function_call_output_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__function_call_output_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["encrypted_content"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__agent_message_content_encrypted_content() :: #{
    encrypted_content => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__agent_message_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__multi_agent_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["output_text"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__multi_agent_call_output_output() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    annotations =>
        [
            beta_response_input_param__multi_agent_call_output_output_annotation_file_citation()
            | beta_response_input_param__multi_agent_call_output_output_annotation_u_r_l_citation()
            | beta_response_input_param__multi_agent_call_output_output_annotation_container_file_citation()
        ]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__multi_agent_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__tool_search_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__additional_tools_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__image_generation_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__image_generation_call_error() :: #{
    code => binary() | null | omit | undefined,
    message => binary() | omit | undefined,
    param => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    moderation_details =>
        beta_response_input_param__image_generation_call_error_moderation_details()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__image_generation_call_svg_usage() :: #{
    input_tokens => integer() | omit | undefined,
    model => binary() | omit | undefined,
    output_tokens => integer() | omit | undefined,
    reasoning_tokens => integer() | omit | undefined,
    total_tokens => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["exec"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__local_shell_call_action() :: #{
    command => [binary()] | omit | undefined,
    env => #{binary() => binary()} | omit | undefined,
    type => binary() | omit | undefined,
    timeout_ms => integer() | null | omit | undefined,
    user => binary() | null | omit | undefined,
    working_directory => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__local_shell_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__local_shell_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__shell_call_action() :: #{
    commands => [binary()] | omit | undefined,
    max_output_length => integer() | null | omit | undefined,
    timeout_ms => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__shell_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__shell_call_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__shell_call_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__shell_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__shell_call_output_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__shell_call_output_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["create_file"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__apply_patch_call_operation_create_file() :: #{
    diff => binary() | omit | undefined,
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["delete_file"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__apply_patch_call_operation_delete_file() :: #{
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["update_file"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__apply_patch_call_operation_update_file() :: #{
    diff => binary() | omit | undefined,
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__apply_patch_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__apply_patch_call_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__apply_patch_call_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__apply_patch_call_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["direct"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__apply_patch_call_output_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["program"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__apply_patch_call_output_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__mcp_list_tools_tool() :: #{
    input_schema => openai_request:named_value() | omit | undefined,
    name => binary() | omit | undefined,
    annotations => openai_request:named_value() | null | omit | undefined,
    description => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__mcp_list_tools_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__mcp_approval_request_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__mcp_approval_response_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__mcp_call_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__compaction_trigger_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__item_reference_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__program_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_input_param__program_output_agent() :: #{
    agent_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_create_params__moderation_policy() :: #{
    input => response_create_params__moderation_policy_input() | null | omit | undefined,
    output => response_create_params__moderation_policy_output() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["text"]. Erlang specs express JSON strings as binary().
-type beta_response_format_text_config_param__text() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["json_schema"]. Erlang specs express JSON strings as binary().
-type beta_response_format_text_json_schema_config_param__beta_response_format_text_j_s_o_n_schema_config_param() :: #{
    name => binary() | omit | undefined,
    schema => #{binary() => openai_request:named_value()} | omit | undefined,
    type => binary() | omit | undefined,
    description => binary() | omit | undefined,
    strict => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["json_object"]. Erlang specs express JSON strings as binary().
-type beta_response_format_text_config_param__j_s_o_n_object() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["eq", "ne", "gt", "gte", "lt", "lte", "in", "nin"]. Erlang specs express JSON strings as binary().
-type beta_file_search_tool_param__filters_comparison_filter() :: #{
    key => binary() | omit | undefined,
    type => binary() | omit | undefined,
    value => binary() | number() | boolean() | [binary() | number()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["and", "or"]. Erlang specs express JSON strings as binary().
-type beta_file_search_tool_param__filters_compound_filter() :: #{
    filters =>
        [
            beta_file_search_tool_param__filters_compound_filter_filter_comparison_filter()
            | openai_request:named_value()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["auto", "default-2024-11-15"]. Erlang specs express JSON strings as binary().
-type beta_file_search_tool_param__ranking_options() :: #{
    hybrid_search =>
        beta_file_search_tool_param__ranking_options_hybrid_search() | omit | undefined,
    ranker => binary() | omit | undefined,
    score_threshold => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_web_search_tool_param__filters() :: #{
    allowed_domains => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["approximate"]. Erlang specs express JSON strings as binary().
-type beta_web_search_tool_param__user_location() :: #{
    city => binary() | null | omit | undefined,
    country => binary() | null | omit | undefined,
    region => binary() | null | omit | undefined,
    timezone => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_tool_param__mcp_allowed_tools_mcp_tool_filter() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_tool_param__mcp_require_approval_mcp_tool_approval_filter() :: #{
    always =>
        beta_tool_param__mcp_require_approval_mcp_tool_approval_filter_always() | omit | undefined,
    never =>
        beta_tool_param__mcp_require_approval_mcp_tool_approval_filter_never() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["1g", "4g", "16g", "64g"]. Erlang specs express JSON strings as binary().
-type beta_tool_param__code_interpreter_container_code_interpreter_tool_auto() :: #{
    type => binary() | omit | undefined,
    file_ids => [binary()] | omit | undefined,
    memory_limit => binary() | null | omit | undefined,
    network_policy =>
        beta_container_network_policy_disabled_param__beta_container_network_policy_disabled_param()
        | beta_container_network_policy_allowlist_param__beta_container_network_policy_allowlist_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type beta_tool_param__image_generation_input_image_mask() :: #{
    file_id => binary() | omit | undefined,
    image_url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_tool_param__image_generation_svg() :: #{
    model => binary() | omit | undefined,
    reasoning => beta_tool_param__image_generation_svg_reasoning() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["container_auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["1g", "4g", "16g", "64g"]. Erlang specs express JSON strings as binary().
-type beta_container_auto_param__beta_container_auto_param() :: #{
    type => binary() | omit | undefined,
    file_ids => [binary()] | omit | undefined,
    memory_limit => binary() | null | omit | undefined,
    network_policy =>
        beta_container_network_policy_disabled_param__beta_container_network_policy_disabled_param()
        | beta_container_network_policy_allowlist_param__beta_container_network_policy_allowlist_param()
        | omit
        | undefined,
    skills =>
        [
            beta_skill_reference_param__beta_skill_reference_param()
            | beta_inline_skill_param__beta_inline_skill_param()
        ]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["text"]. Erlang specs express JSON strings as binary().
-type beta_custom_tool_param__format_text() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["lark", "regex"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["grammar"]. Erlang specs express JSON strings as binary().
-type beta_custom_tool_param__format_grammar() :: #{
    definition => binary() | omit | undefined,
    syntax => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["function"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["direct", "programmatic"]. Erlang specs express JSON strings as binary().
-type beta_namespace_tool_param__tool_function() :: #{
    async => boolean() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    description => binary() | null | omit | undefined,
    output_schema => #{binary() => openai_request:named_value()} | null | omit | undefined,
    parameters => openai_request:named_value() | null | omit | undefined,
    strict => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["approximate"]. Erlang specs express JSON strings as binary().
-type beta_web_search_preview_tool_param__user_location() :: #{
    type => binary() | omit | undefined,
    city => binary() | null | omit | undefined,
    country => binary() | null | omit | undefined,
    region => binary() | null | omit | undefined,
    timezone => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["explicit"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["30m", "12h"]. Erlang specs express JSON strings as binary().
-type beta_response_input_text_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["explicit"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["30m", "12h"]. Erlang specs express JSON strings as binary().
-type beta_response_input_image_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["explicit"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["30m", "12h"]. Erlang specs express JSON strings as binary().
-type beta_response_input_file_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["file_citation"]. Erlang specs express JSON strings as binary().
-type beta_response_output_text_param__annotation_file_citation() :: #{
    file_id => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    index => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["url_citation"]. Erlang specs express JSON strings as binary().
-type beta_response_output_text_param__annotation_u_r_l_citation() :: #{
    end_index => integer() | omit | undefined,
    start_index => integer() | omit | undefined,
    title => binary() | omit | undefined,
    type => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["container_file_citation"]. Erlang specs express JSON strings as binary().
-type beta_response_output_text_param__annotation_container_file_citation() :: #{
    container_id => binary() | omit | undefined,
    end_index => integer() | omit | undefined,
    file_id => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    start_index => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["file_path"]. Erlang specs express JSON strings as binary().
-type beta_response_output_text_param__annotation_file_path() :: #{
    file_id => binary() | omit | undefined,
    index => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_output_text_param__logprob() :: #{
    token => binary() | omit | undefined,
    bytes => [integer()] | omit | undefined,
    logprob => number() | omit | undefined,
    top_logprobs => [beta_response_output_text_param__logprob_top_logprob()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_computer_action_param__drag_path() :: #{
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_computer_action_list_param__drag_path() :: #{
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["url"]. Erlang specs express JSON strings as binary().
-type beta_response_function_web_search_param__action_search_source() :: #{
    type => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["explicit"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["30m", "12h"]. Erlang specs express JSON strings as binary().
-type beta_response_input_text_content_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["explicit"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["30m", "12h"]. Erlang specs express JSON strings as binary().
-type beta_response_input_image_content_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["explicit"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["30m", "12h"]. Erlang specs express JSON strings as binary().
-type beta_response_input_file_content_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["file_citation"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__multi_agent_call_output_output_annotation_file_citation() :: #{
    file_id => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    index => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["url_citation"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__multi_agent_call_output_output_annotation_u_r_l_citation() :: #{
    end_index => integer() | omit | undefined,
    start_index => integer() | omit | undefined,
    title => binary() | omit | undefined,
    type => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["container_file_citation"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__multi_agent_call_output_output_annotation_container_file_citation() :: #{
    container_id => binary() | omit | undefined,
    end_index => integer() | omit | undefined,
    file_id => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    start_index => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_tool_search_output_item_param_param__tool_mcp_allowed_tools_mcp_tool_filter() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter() :: #{
    always =>
        beta_response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter_always()
        | omit
        | undefined,
    never =>
        beta_response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter_never()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["auto"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["1g", "4g", "16g", "64g"]. Erlang specs express JSON strings as binary().
-type beta_response_tool_search_output_item_param_param__tool_code_interpreter_container_code_interpreter_tool_auto() :: #{
    type => binary() | omit | undefined,
    file_ids => [binary()] | omit | undefined,
    memory_limit => binary() | null | omit | undefined,
    network_policy =>
        beta_container_network_policy_disabled_param__beta_container_network_policy_disabled_param()
        | beta_container_network_policy_allowlist_param__beta_container_network_policy_allowlist_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_tool_search_output_item_param_param__tool_image_generation_input_image_mask() :: #{
    file_id => binary() | omit | undefined,
    image_url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_tool_search_output_item_param_param__tool_image_generation_svg() :: #{
    model => binary() | omit | undefined,
    reasoning =>
        beta_response_tool_search_output_item_param_param__tool_image_generation_svg_reasoning()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["function"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["direct", "programmatic"]. Erlang specs express JSON strings as binary().
-type beta_tool_search_output_namespace_tool_param__tool_function() :: #{
    async => boolean() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    description => binary() | null | omit | undefined,
    output_schema => #{binary() => openai_request:named_value()} | null | omit | undefined,
    parameters => openai_request:named_value() | null | omit | undefined,
    strict => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["text"]. Erlang specs express JSON strings as binary().
-type beta_response_configuration_update_item_param_param__text_format_text() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input", "output", "unknown"]. Erlang specs express JSON strings as binary().
-type beta_response_input_item_param__image_generation_call_error_moderation_details() :: #{
    categories => [binary()] | omit | undefined,
    moderation_stage => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_local_skill_param__beta_local_skill_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    path => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["timeout"]. Erlang specs express JSON strings as binary().
-type beta_response_function_shell_call_output_content_param__outcome_timeout() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["exit"]. Erlang specs express JSON strings as binary().
-type beta_response_function_shell_call_output_content_param__outcome_exit() :: #{
    exit_code => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["file_citation"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__multi_agent_call_output_output_annotation_file_citation() :: #{
    file_id => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    index => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["url_citation"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__multi_agent_call_output_output_annotation_u_r_l_citation() :: #{
    end_index => integer() | omit | undefined,
    start_index => integer() | omit | undefined,
    title => binary() | omit | undefined,
    type => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["container_file_citation"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__multi_agent_call_output_output_annotation_container_file_citation() :: #{
    container_id => binary() | omit | undefined,
    end_index => integer() | omit | undefined,
    file_id => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    start_index => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input", "output", "unknown"]. Erlang specs express JSON strings as binary().
-type beta_response_input_param__image_generation_call_error_moderation_details() :: #{
    categories => [binary()] | omit | undefined,
    moderation_stage => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["score", "block"]. Erlang specs express JSON strings as binary().
-type response_create_params__moderation_policy_input() :: #{
    mode => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["score", "block"]. Erlang specs express JSON strings as binary().
-type response_create_params__moderation_policy_output() :: #{
    mode => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["eq", "ne", "gt", "gte", "lt", "lte", "in", "nin"]. Erlang specs express JSON strings as binary().
-type beta_file_search_tool_param__filters_compound_filter_filter_comparison_filter() :: #{
    key => binary() | omit | undefined,
    type => binary() | omit | undefined,
    value => binary() | number() | boolean() | [binary() | number()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_file_search_tool_param__ranking_options_hybrid_search() :: #{
    embedding_weight => number() | omit | undefined,
    text_weight => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_tool_param__mcp_require_approval_mcp_tool_approval_filter_always() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_tool_param__mcp_require_approval_mcp_tool_approval_filter_never() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["disabled"]. Erlang specs express JSON strings as binary().
-type beta_container_network_policy_disabled_param__beta_container_network_policy_disabled_param() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["allowlist"]. Erlang specs express JSON strings as binary().
-type beta_container_network_policy_allowlist_param__beta_container_network_policy_allowlist_param() :: #{
    allowed_domains => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    domain_secrets =>
        [
            beta_container_network_policy_domain_secret_param__beta_container_network_policy_domain_secret_param()
        ]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["none", "minimal", "low", "medium", "high", "xhigh", "max"]. Erlang specs express JSON strings as binary().
-type beta_tool_param__image_generation_svg_reasoning() :: #{
    effort => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["skill_reference"]. Erlang specs express JSON strings as binary().
-type beta_skill_reference_param__beta_skill_reference_param() :: #{
    skill_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    version => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["inline"]. Erlang specs express JSON strings as binary().
-type beta_inline_skill_param__beta_inline_skill_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    source => beta_inline_skill_source_param__beta_inline_skill_source_param() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_output_text_param__logprob_top_logprob() :: #{
    token => binary() | omit | undefined,
    bytes => [integer()] | omit | undefined,
    logprob => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter_always() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter_never() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["none", "minimal", "low", "medium", "high", "xhigh", "max"]. Erlang specs express JSON strings as binary().
-type beta_response_tool_search_output_item_param_param__tool_image_generation_svg_reasoning() :: #{
    effort => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type beta_container_network_policy_domain_secret_param__beta_container_network_policy_domain_secret_param() :: #{
    domain => binary() | omit | undefined,
    name => binary() | omit | undefined,
    value => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["application/zip"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["base64"]. Erlang specs express JSON strings as binary().
-type beta_inline_skill_source_param__beta_inline_skill_source_param() :: #{
    data => binary() | omit | undefined,
    media_type => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `cancel(Client, ResponseId, Params, #{})`.".
-spec cancel(openai:client(), binary(), cancel_params()) -> openai:result().
cancel(Client, ResponseId, Params) ->
    cancel(Client, ResponseId, Params, #{}).

-doc """
`POST /responses/{response_id}/cancel?beta=true`. Use bearer authentication. In Body mode,
close the handle after use.
""".
-spec cancel(openai:client(), binary(), cancel_params(), options()) -> openai:result().
cancel(Client, ResponseId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/responses/">>, #{id => ResponseId}, <<"/cancel?beta=true">>],
            keys => [betas],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_responses_cancel,
            header_keys => [{betas, <<"OpenAI-Beta">>}],
            page_kind => none,
            beta => false,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Open verified WSS and return after upgrade; caller owns reads and explicit close.".
-spec connect(openai:client(), openai_ws_request:options()) ->
    {ok, openai_beta_responses_connection:connection()} | {error, openai:error()}.
connect(Client, Options) -> openai_beta_responses_connection:connect(Client, Options).

-doc "Equivalent to `compact(Client, Params, #{})`.".
-spec compact(openai:client(), compact_params()) -> openai:result().
compact(Client, Params) ->
    compact(Client, Params, #{}).

-doc """
`POST /responses/compact?beta=true`. Use bearer authentication and supply `model`. In Body
mode, close the handle after use.
""".
-spec compact(openai:client(), compact_params(), options()) -> openai:result().
compact(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/responses/compact?beta=true">>],
            keys => [
                reasoning,
                safety_identifier,
                tools,
                model,
                image,
                input,
                instructions,
                previous_response_id,
                prompt_cache_key,
                prompt_cache_options,
                prompt_cache_retention,
                service_tier,
                betas
            ],
            required => [model],
            schema => <<"openai.types.beta.response_compact_params:ResponseCompactParams">>,
            required_param_sets => [[model]],
            mode => beta_responses_compact,
            header_keys => [{betas, <<"OpenAI-Beta">>}],
            page_kind => none,
            beta => false,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /responses?beta=true`. Use bearer authentication. In Body mode, close the handle after
use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/responses?beta=true">>],
            keys => [
                access_programs,
                background,
                background_options,
                storage_routing,
                context_management,
                conversation,
                image,
                include,
                input,
                instructions,
                max_output_tokens,
                max_tool_calls,
                metadata,
                model,
                moderation,
                multi_agent,
                parallel_tool_calls,
                previous_response_id,
                prompt,
                prompt_cache_key,
                prompt_cache_options,
                prompt_cache_retention,
                reasoning,
                safety_identifier,
                service_tier,
                store,
                stream,
                stream_options,
                temperature,
                text,
                tool_choice,
                tools,
                top_logprobs,
                top_p,
                truncation,
                user,
                betas
            ],
            required => [],
            schema =>
                <<"openai.types.beta.response_create_params:ResponseCreateParamsNonStreaming">>,
            required_param_sets => [[]],
            mode => beta_responses_create,
            header_keys => [{betas, <<"OpenAI-Beta">>}],
            event_mode => beta_response_event,
            page_kind => none,
            beta => false,
            stream => optional,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, ResponseId, Params, #{})`.".
-spec delete(openai:client(), binary(), delete_params()) -> openai:result().
delete(Client, ResponseId, Params) ->
    delete(Client, ResponseId, Params, #{}).

-doc """
`DELETE /responses/{response_id}?beta=true`. Use bearer authentication. In Body mode, close the
handle after use.
""".
-spec delete(openai:client(), binary(), delete_params(), options()) -> openai:result().
delete(Client, ResponseId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/responses/">>, #{id => ResponseId}, <<"?beta=true">>],
            keys => [betas],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => none,
            header_keys => [{betas, <<"OpenAI-Beta">>}],
            page_kind => none,
            beta => false,
            stream => false,
            query_keys => [],
            encoding => json,
            accept => <<"*/*">>
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, ResponseId, Params, #{})`.".
-spec retrieve(openai:client(), binary(), retrieve_params()) -> openai:result().
retrieve(Client, ResponseId, Params) ->
    retrieve(Client, ResponseId, Params, #{}).

-doc """
`GET /responses/{response_id}?beta=true`. Use bearer authentication. In Body mode, close the
handle after use.
""".
-spec retrieve(openai:client(), binary(), retrieve_params(), options()) -> openai:result().
retrieve(Client, ResponseId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/responses/">>, #{id => ResponseId}, <<"?beta=true">>],
            keys => [include, include_obfuscation, starting_after, stream, betas],
            required => [],
            schema =>
                {union, [
                    <<"openai.types.beta.response_retrieve_params:ResponseRetrieveParamsNonStreaming">>,
                    <<"openai.types.beta.response_retrieve_params:ResponseRetrieveParamsStreaming">>
                ]},
            required_param_sets => [[]],
            mode => beta_responses_retrieve,
            header_keys => [{betas, <<"OpenAI-Beta">>}],
            event_mode => beta_response_event,
            page_kind => none,
            beta => false,
            stream => optional,
            query_keys => [include, include_obfuscation, starting_after, stream],
            encoding => json
        },
        Params,
        Options
    ).
