%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_conversations_items).

-moduledoc "Operations on conversations.items: create, delete, list, retrieve. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([create/3, create/4, delete/2, delete/3, list/3, list/4, retrieve/3, retrieve/4]).

-export_type([
    options/0, create_params/0, delete_ids/0, list_params/0, retrieve_params/0, retrieve_ids/0
]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: items.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `items`, `include`.
""".
-type create_params() :: #{
    items =>
        [
            easy_input_message_param__easy_input_message_param()
            | response_input_item_param__message()
            | response_output_message_param__response_output_message_param()
            | response_file_search_tool_call_param__response_file_search_tool_call_param()
            | response_computer_tool_call_param__response_computer_tool_call_param()
            | response_input_item_param__computer_call_output()
            | response_function_web_search_param__response_function_web_search_param()
            | response_function_tool_call_param__response_function_tool_call_param()
            | response_input_item_param__function_call_output()
            | response_input_item_param__tool_search_call()
            | response_tool_search_output_item_param_param__response_tool_search_output_item_param_param()
            | response_input_item_param__additional_tools()
            | response_configuration_update_item_param_param__response_configuration_update_item_param_param()
            | response_reasoning_item_param__response_reasoning_item_param()
            | response_compaction_item_param_param__response_compaction_item_param_param()
            | response_input_item_param__image_generation_call()
            | response_code_interpreter_tool_call_param__response_code_interpreter_tool_call_param()
            | response_input_item_param__local_shell_call()
            | response_input_item_param__local_shell_call_output()
            | response_input_item_param__shell_call()
            | response_input_item_param__shell_call_output()
            | response_input_item_param__apply_patch_call()
            | response_input_item_param__apply_patch_call_output()
            | response_input_item_param__mcp_list_tools()
            | response_input_item_param__mcp_approval_request()
            | response_input_item_param__mcp_approval_response()
            | response_input_item_param__mcp_call()
            | response_custom_tool_call_output_param__response_custom_tool_call_output_param()
            | response_custom_tool_call_param__response_custom_tool_call_param()
            | response_input_item_param__compaction_trigger()
            | response_input_item_param__item_reference()
            | response_input_item_param__program()
            | response_input_item_param__program_output()
        ]
        | omit
        | undefined,
    include => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for delete.".
-type delete_ids() :: #{conversation_id := binary(), item_id := binary()}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`include`, `limit`, `order`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    include => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the retrieve operation, separate from transport settings. Supported keys
include `include`.
""".
-type retrieve_params() :: #{
    include => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{conversation_id := binary(), item_id := binary()}.
-type easy_input_message_param__easy_input_message_param() :: #{
    content =>
        binary()
        | [
            response_input_text_param__response_input_text_param()
            | response_input_image_param__response_input_image_param()
            | response_input_file_param__response_input_file_param()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    phase => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__message() :: #{
    content =>
        [
            response_input_text_param__response_input_text_param()
            | response_input_image_param__response_input_image_param()
            | response_input_file_param__response_input_file_param()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_output_message_param__response_output_message_param() :: #{
    id => binary() | omit | undefined,
    content =>
        [
            response_output_text_param__response_output_text_param()
            | response_output_refusal_param__response_output_refusal_param()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    phase => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_file_search_tool_call_param__response_file_search_tool_call_param() :: #{
    id => binary() | omit | undefined,
    queries => [binary()] | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    results => [response_file_search_tool_call_param__result()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__response_computer_tool_call_param() :: #{
    id => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    pending_safety_checks =>
        [response_computer_tool_call_param__pending_safety_check()] | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    action =>
        response_computer_tool_call_param__action_click()
        | response_computer_tool_call_param__action_double_click()
        | response_computer_tool_call_param__action_drag()
        | response_computer_tool_call_param__action_keypress()
        | response_computer_tool_call_param__action_move()
        | response_computer_tool_call_param__action_screenshot()
        | response_computer_tool_call_param__action_scroll()
        | response_computer_tool_call_param__action_type()
        | response_computer_tool_call_param__action_wait()
        | omit
        | undefined,
    actions =>
        [
            computer_action_list_param__click()
            | computer_action_list_param__double_click()
            | computer_action_list_param__drag()
            | computer_action_list_param__keypress()
            | computer_action_list_param__move()
            | computer_action_list_param__screenshot()
            | computer_action_list_param__scroll()
            | computer_action_list_param__type()
            | computer_action_list_param__wait()
        ]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__computer_call_output() :: #{
    call_id => binary() | omit | undefined,
    output =>
        response_computer_tool_call_output_screenshot_param__response_computer_tool_call_output_screenshot_param()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    acknowledged_safety_checks =>
        [response_input_item_param__computer_call_output_acknowledged_safety_check()]
        | null
        | omit
        | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_web_search_param__response_function_web_search_param() :: #{
    id => binary() | omit | undefined,
    action =>
        response_function_web_search_param__action_search()
        | response_function_web_search_param__action_open_page()
        | response_function_web_search_param__action_find()
        | omit
        | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_tool_call_param__response_function_tool_call_param() :: #{
    async => boolean() | omit | undefined,
    arguments => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | omit | undefined,
    caller =>
        response_function_tool_call_param__caller_direct()
        | response_function_tool_call_param__caller_program()
        | null
        | omit
        | undefined,
    namespace => binary() | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__function_call_output() :: #{
    output =>
        binary()
        | [
            response_input_text_content_param__response_input_text_content_param()
            | response_input_image_content_param__response_input_image_content_param()
            | response_input_file_content_param__response_input_file_content_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    call_id => binary() | null | omit | undefined,
    caller =>
        response_input_item_param__function_call_output_caller_direct()
        | response_input_item_param__function_call_output_caller_program()
        | null
        | omit
        | undefined,
    name => binary() | null | omit | undefined,
    namespace => binary() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__tool_search_call() :: #{
    arguments => openai_request:named_value() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    call_id => binary() | null | omit | undefined,
    execution => binary() | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__response_tool_search_output_item_param_param() :: #{
    tools =>
        [
            function_tool_param__function_tool_param()
            | file_search_tool_param__file_search_tool_param()
            | computer_tool_param__computer_tool_param()
            | computer_use_preview_tool_param__computer_use_preview_tool_param()
            | web_search_tool_param__web_search_tool_param()
            | response_tool_search_output_item_param_param__tool_mcp()
            | response_tool_search_output_item_param_param__tool_code_interpreter()
            | response_tool_search_output_item_param_param__tool_programmatic_tool_calling()
            | response_tool_search_output_item_param_param__tool_image_generation()
            | response_tool_search_output_item_param_param__tool_local_shell()
            | function_shell_tool_param__function_shell_tool_param()
            | custom_tool_param__custom_tool_param()
            | tool_search_output_namespace_tool_param__tool_search_output_namespace_tool_param()
            | tool_search_tool_param__tool_search_tool_param()
            | web_search_preview_tool_param__web_search_preview_tool_param()
            | apply_patch_tool_param__apply_patch_tool_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    call_id => binary() | null | omit | undefined,
    execution => binary() | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__additional_tools() :: #{
    role => binary() | omit | undefined,
    tools =>
        [
            function_tool_param__function_tool_param()
            | file_search_tool_param__file_search_tool_param()
            | computer_tool_param__computer_tool_param()
            | computer_use_preview_tool_param__computer_use_preview_tool_param()
            | web_search_tool_param__web_search_tool_param()
            | tool_param__mcp()
            | tool_param__code_interpreter()
            | tool_param__programmatic_tool_calling()
            | tool_param__image_generation()
            | tool_param__local_shell()
            | function_shell_tool_param__function_shell_tool_param()
            | custom_tool_param__custom_tool_param()
            | namespace_tool_param__namespace_tool_param()
            | tool_search_tool_param__tool_search_tool_param()
            | web_search_preview_tool_param__web_search_preview_tool_param()
            | apply_patch_tool_param__apply_patch_tool_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_configuration_update_item_param_param__response_configuration_update_item_param_param() :: #{
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    reasoning => response_configuration_update_item_param_param__reasoning() | omit | undefined,
    text => response_configuration_update_item_param_param__text() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_reasoning_item_param__response_reasoning_item_param() :: #{
    id => binary() | omit | undefined,
    summary => [response_reasoning_item_param__summary()] | omit | undefined,
    type => binary() | omit | undefined,
    content => [response_reasoning_item_param__content()] | omit | undefined,
    encrypted_content => binary() | null | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_compaction_item_param_param__response_compaction_item_param_param() :: #{
    encrypted_content => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__image_generation_call() :: #{
    id => binary() | omit | undefined,
    result => binary() | null | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    action => binary() | null | omit | undefined,
    background => binary() | null | omit | undefined,
    error => response_input_item_param__image_generation_call_error() | omit | undefined,
    output_format => binary() | null | omit | undefined,
    quality => binary() | null | omit | undefined,
    revised_prompt => binary() | null | omit | undefined,
    size => binary() | null | omit | undefined,
    svg_usage => response_input_item_param__image_generation_call_svg_usage() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_code_interpreter_tool_call_param__response_code_interpreter_tool_call_param() :: #{
    id => binary() | omit | undefined,
    code => binary() | null | omit | undefined,
    container_id => binary() | omit | undefined,
    outputs =>
        [
            response_code_interpreter_tool_call_param__output_logs()
            | response_code_interpreter_tool_call_param__output_image()
        ]
        | null
        | omit
        | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__local_shell_call() :: #{
    id => binary() | omit | undefined,
    action => response_input_item_param__local_shell_call_action() | omit | undefined,
    call_id => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__local_shell_call_output() :: #{
    id => binary() | omit | undefined,
    output => binary() | omit | undefined,
    type => binary() | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__shell_call() :: #{
    action => response_input_item_param__shell_call_action() | omit | undefined,
    call_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    caller =>
        response_input_item_param__shell_call_caller_direct()
        | response_input_item_param__shell_call_caller_program()
        | null
        | omit
        | undefined,
    environment =>
        local_environment_param__local_environment_param()
        | container_reference_param__container_reference_param()
        | null
        | omit
        | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__shell_call_output() :: #{
    call_id => binary() | omit | undefined,
    output =>
        [
            response_function_shell_call_output_content_param__response_function_shell_call_output_content_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    caller =>
        response_input_item_param__shell_call_output_caller_direct()
        | response_input_item_param__shell_call_output_caller_program()
        | null
        | omit
        | undefined,
    max_output_length => integer() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__apply_patch_call() :: #{
    call_id => binary() | omit | undefined,
    operation =>
        response_input_item_param__apply_patch_call_operation_create_file()
        | response_input_item_param__apply_patch_call_operation_delete_file()
        | response_input_item_param__apply_patch_call_operation_update_file()
        | omit
        | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    caller =>
        response_input_item_param__apply_patch_call_caller_direct()
        | response_input_item_param__apply_patch_call_caller_program()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__apply_patch_call_output() :: #{
    call_id => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    caller =>
        response_input_item_param__apply_patch_call_output_caller_direct()
        | response_input_item_param__apply_patch_call_output_caller_program()
        | null
        | omit
        | undefined,
    output => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__mcp_list_tools() :: #{
    id => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    tools => [response_input_item_param__mcp_list_tools_tool()] | omit | undefined,
    type => binary() | omit | undefined,
    error => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__mcp_approval_request() :: #{
    id => binary() | omit | undefined,
    arguments => binary() | omit | undefined,
    name => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__mcp_approval_response() :: #{
    approval_request_id => binary() | omit | undefined,
    approve => boolean() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    reason => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__mcp_call() :: #{
    id => binary() | omit | undefined,
    arguments => binary() | omit | undefined,
    name => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    approval_request_id => binary() | null | omit | undefined,
    error =>
        mcp_tool_call_error_param__mcp_protocol_error()
        | mcp_tool_call_error_param__mcp_tool_execution_error()
        | mcp_tool_call_error_param__h_t_t_p_error()
        | null
        | omit
        | undefined,
    output => binary() | null | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_custom_tool_call_output_param__response_custom_tool_call_output_param() :: #{
    call_id => binary() | omit | undefined,
    output =>
        binary()
        | [
            response_input_text_param__response_input_text_param()
            | response_input_image_param__response_input_image_param()
            | response_input_file_param__response_input_file_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | omit | undefined,
    caller =>
        response_custom_tool_call_output_param__caller_direct()
        | response_custom_tool_call_output_param__caller_program()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type response_custom_tool_call_param__response_custom_tool_call_param() :: #{
    async => boolean() | omit | undefined,
    call_id => binary() | omit | undefined,
    input => binary() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | omit | undefined,
    caller =>
        response_custom_tool_call_param__caller_direct()
        | response_custom_tool_call_param__caller_program()
        | null
        | omit
        | undefined,
    namespace => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__compaction_trigger() :: #{
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__item_reference() :: #{
    id => binary() | omit | undefined,
    type => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__program() :: #{
    id => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    code => binary() | omit | undefined,
    fingerprint => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__program_output() :: #{
    id => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    result => binary() | omit | undefined,
    status => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_text_param__response_input_text_param() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    prompt_cache_breakpoint =>
        response_input_text_param__prompt_cache_breakpoint() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_image_param__response_input_image_param() :: #{
    detail => binary() | omit | undefined,
    type => binary() | omit | undefined,
    file_id => binary() | null | omit | undefined,
    image_url => binary() | null | omit | undefined,
    prompt_cache_breakpoint =>
        response_input_image_param__prompt_cache_breakpoint() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_file_param__response_input_file_param() :: #{
    type => binary() | omit | undefined,
    detail => binary() | omit | undefined,
    file_data => binary() | omit | undefined,
    file_id => binary() | null | omit | undefined,
    file_url => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    prompt_cache_breakpoint =>
        response_input_file_param__prompt_cache_breakpoint() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_output_text_param__response_output_text_param() :: #{
    annotations =>
        [
            response_output_text_param__annotation_file_citation()
            | response_output_text_param__annotation_u_r_l_citation()
            | response_output_text_param__annotation_container_file_citation()
            | response_output_text_param__annotation_file_path()
        ]
        | omit
        | undefined,
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    logprobs => [response_output_text_param__logprob()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_output_refusal_param__response_output_refusal_param() :: #{
    refusal => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_file_search_tool_call_param__result() :: #{
    attributes => #{binary() => binary() | number() | boolean()} | null | omit | undefined,
    file_id => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    score => number() | omit | undefined,
    text => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__pending_safety_check() :: #{
    id => binary() | omit | undefined,
    code => binary() | null | omit | undefined,
    message => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__action_click() :: #{
    button => binary() | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__action_double_click() :: #{
    keys => [binary()] | null | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__action_drag() :: #{
    path => [response_computer_tool_call_param__action_drag_path()] | omit | undefined,
    type => binary() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__action_keypress() :: #{
    keys => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__action_move() :: #{
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__action_screenshot() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__action_scroll() :: #{
    scroll_x => integer() | omit | undefined,
    scroll_y => integer() | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__action_type() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__action_wait() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_action_list_param__click() :: #{
    button => binary() | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_action_list_param__double_click() :: #{
    keys => [binary()] | null | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_action_list_param__drag() :: #{
    path => [computer_action_list_param__drag_path()] | omit | undefined,
    type => binary() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_action_list_param__keypress() :: #{
    keys => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_action_list_param__move() :: #{
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_action_list_param__screenshot() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_action_list_param__scroll() :: #{
    scroll_x => integer() | omit | undefined,
    scroll_y => integer() | omit | undefined,
    type => binary() | omit | undefined,
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    keys => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_action_list_param__type() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_action_list_param__wait() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_output_screenshot_param__response_computer_tool_call_output_screenshot_param() :: #{
    type => binary() | omit | undefined,
    file_id => binary() | omit | undefined,
    image_url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__computer_call_output_acknowledged_safety_check() :: #{
    id => binary() | omit | undefined,
    code => binary() | null | omit | undefined,
    message => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_web_search_param__action_search() :: #{
    type => binary() | omit | undefined,
    queries => [binary()] | omit | undefined,
    query => binary() | omit | undefined,
    sources => [response_function_web_search_param__action_search_source()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_web_search_param__action_open_page() :: #{
    type => binary() | omit | undefined,
    url => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_web_search_param__action_find() :: #{
    pattern => binary() | omit | undefined,
    type => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_tool_call_param__caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_tool_call_param__caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_text_content_param__response_input_text_content_param() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    prompt_cache_breakpoint =>
        response_input_text_content_param__prompt_cache_breakpoint() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_image_content_param__response_input_image_content_param() :: #{
    type => binary() | omit | undefined,
    detail => binary() | null | omit | undefined,
    file_id => binary() | null | omit | undefined,
    image_url => binary() | null | omit | undefined,
    prompt_cache_breakpoint =>
        response_input_image_content_param__prompt_cache_breakpoint() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_file_content_param__response_input_file_content_param() :: #{
    type => binary() | omit | undefined,
    detail => binary() | omit | undefined,
    file_data => binary() | null | omit | undefined,
    file_id => binary() | null | omit | undefined,
    file_url => binary() | null | omit | undefined,
    filename => binary() | null | omit | undefined,
    prompt_cache_breakpoint =>
        response_input_file_content_param__prompt_cache_breakpoint() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__function_call_output_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__function_call_output_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type function_tool_param__function_tool_param() :: #{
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
-type file_search_tool_param__file_search_tool_param() :: #{
    type => binary() | omit | undefined,
    vector_store_ids => [binary()] | omit | undefined,
    filters =>
        comparison_filter__comparison_filter()
        | compound_filter__compound_filter()
        | null
        | omit
        | undefined,
    max_num_results => integer() | omit | undefined,
    ranking_options => file_search_tool_param__ranking_options() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_tool_param__computer_tool_param() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_use_preview_tool_param__computer_use_preview_tool_param() :: #{
    display_height => integer() | omit | undefined,
    display_width => integer() | omit | undefined,
    environment => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type web_search_tool_param__web_search_tool_param() :: #{
    type => binary() | omit | undefined,
    external_web_access => boolean() | omit | undefined,
    filters => web_search_tool_param__filters() | null | omit | undefined,
    search_context_size => binary() | omit | undefined,
    user_location => web_search_tool_param__user_location() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_mcp() :: #{
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    allowed_tools =>
        [binary()]
        | response_tool_search_output_item_param_param__tool_mcp_allowed_tools_mcp_tool_filter()
        | null
        | omit
        | undefined,
    authorization => binary() | omit | undefined,
    connector_id => binary() | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    headers => #{binary() => binary()} | null | omit | undefined,
    require_approval =>
        response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter()
        | binary()
        | null
        | omit
        | undefined,
    server_description => binary() | omit | undefined,
    server_url => binary() | omit | undefined,
    tunnel_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_code_interpreter() :: #{
    container =>
        binary()
        | response_tool_search_output_item_param_param__tool_code_interpreter_container_code_interpreter_tool_auto()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_programmatic_tool_calling() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_image_generation() :: #{
    type => binary() | omit | undefined,
    action => binary() | omit | undefined,
    background => binary() | omit | undefined,
    complexity => binary() | omit | undefined,
    frame_count => integer() | omit | undefined,
    frame_duration_ms => integer() | omit | undefined,
    input_fidelity => binary() | null | omit | undefined,
    input_image_mask =>
        response_tool_search_output_item_param_param__tool_image_generation_input_image_mask()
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
        response_tool_search_output_item_param_param__tool_image_generation_svg()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_local_shell() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type function_shell_tool_param__function_shell_tool_param() :: #{
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    environment =>
        container_auto_param__container_auto_param()
        | local_environment_param__local_environment_param()
        | container_reference_param__container_reference_param()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type custom_tool_param__custom_tool_param() :: #{
    async => boolean() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    description => binary() | omit | undefined,
    format =>
        custom_tool_input_format__text() | custom_tool_input_format__grammar() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_search_output_namespace_tool_param__tool_search_output_namespace_tool_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    tools =>
        [
            tool_search_output_namespace_tool_param__tool_function()
            | custom_tool_param__custom_tool_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_search_tool_param__tool_search_tool_param() :: #{
    type => binary() | omit | undefined,
    description => binary() | null | omit | undefined,
    execution => binary() | omit | undefined,
    parameters => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type web_search_preview_tool_param__web_search_preview_tool_param() :: #{
    type => binary() | omit | undefined,
    search_content_types => [binary()] | omit | undefined,
    search_context_size => binary() | omit | undefined,
    user_location => web_search_preview_tool_param__user_location() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type apply_patch_tool_param__apply_patch_tool_param() :: #{
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__mcp() :: #{
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    allowed_tools =>
        [binary()] | tool_param__mcp_allowed_tools_mcp_tool_filter() | null | omit | undefined,
    authorization => binary() | omit | undefined,
    connector_id => binary() | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    headers => #{binary() => binary()} | null | omit | undefined,
    require_approval =>
        tool_param__mcp_require_approval_mcp_tool_approval_filter()
        | binary()
        | null
        | omit
        | undefined,
    server_description => binary() | omit | undefined,
    server_url => binary() | omit | undefined,
    tunnel_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__code_interpreter() :: #{
    container =>
        binary()
        | tool_param__code_interpreter_container_code_interpreter_tool_auto()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__programmatic_tool_calling() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__image_generation() :: #{
    type => binary() | omit | undefined,
    action => binary() | omit | undefined,
    background => binary() | omit | undefined,
    complexity => binary() | omit | undefined,
    frame_count => integer() | omit | undefined,
    frame_duration_ms => integer() | omit | undefined,
    input_fidelity => binary() | null | omit | undefined,
    input_image_mask => tool_param__image_generation_input_image_mask() | omit | undefined,
    model => binary() | omit | undefined,
    moderation => binary() | omit | undefined,
    output_compression => integer() | omit | undefined,
    output_format => binary() | omit | undefined,
    partial_images => integer() | omit | undefined,
    quality => binary() | omit | undefined,
    size => binary() | omit | undefined,
    svg => tool_param__image_generation_svg() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__local_shell() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type namespace_tool_param__namespace_tool_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    tools =>
        [namespace_tool_param__tool_function() | custom_tool_param__custom_tool_param()]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_configuration_update_item_param_param__reasoning() :: #{
    effort => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_configuration_update_item_param_param__text() :: #{
    format =>
        response_format_text__response_format_text()
        | response_format_text_json_schema_config_param__response_format_text_j_s_o_n_schema_config_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type response_reasoning_item_param__summary() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_reasoning_item_param__content() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__image_generation_call_error() :: #{
    code => binary() | null | omit | undefined,
    message => binary() | omit | undefined,
    param => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    moderation_details =>
        response_input_item_param__image_generation_call_error_moderation_details()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__image_generation_call_svg_usage() :: #{
    input_tokens => integer() | omit | undefined,
    model => binary() | omit | undefined,
    output_tokens => integer() | omit | undefined,
    reasoning_tokens => integer() | omit | undefined,
    total_tokens => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_code_interpreter_tool_call_param__output_logs() :: #{
    logs => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_code_interpreter_tool_call_param__output_image() :: #{
    type => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__local_shell_call_action() :: #{
    command => [binary()] | omit | undefined,
    env => #{binary() => binary()} | omit | undefined,
    type => binary() | omit | undefined,
    timeout_ms => integer() | null | omit | undefined,
    user => binary() | null | omit | undefined,
    working_directory => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__shell_call_action() :: #{
    commands => [binary()] | omit | undefined,
    max_output_length => integer() | null | omit | undefined,
    timeout_ms => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__shell_call_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__shell_call_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type local_environment_param__local_environment_param() :: #{
    type => binary() | omit | undefined,
    skills => [local_skill_param__local_skill_param()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type container_reference_param__container_reference_param() :: #{
    container_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_shell_call_output_content_param__response_function_shell_call_output_content_param() :: #{
    outcome =>
        response_function_shell_call_output_content_param__outcome_timeout()
        | response_function_shell_call_output_content_param__outcome_exit()
        | omit
        | undefined,
    stderr => binary() | omit | undefined,
    stdout => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__shell_call_output_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__shell_call_output_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__apply_patch_call_operation_create_file() :: #{
    diff => binary() | omit | undefined,
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__apply_patch_call_operation_delete_file() :: #{
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__apply_patch_call_operation_update_file() :: #{
    diff => binary() | omit | undefined,
    path => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__apply_patch_call_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__apply_patch_call_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__apply_patch_call_output_caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__apply_patch_call_output_caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__mcp_list_tools_tool() :: #{
    input_schema => openai_request:named_value() | omit | undefined,
    name => binary() | omit | undefined,
    annotations => openai_request:named_value() | null | omit | undefined,
    description => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type mcp_tool_call_error_param__mcp_protocol_error() :: #{
    code => integer() | omit | undefined,
    message => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type mcp_tool_call_error_param__mcp_tool_execution_error() :: #{
    content => openai_request:named_value() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type mcp_tool_call_error_param__h_t_t_p_error() :: #{
    code => integer() | omit | undefined,
    message => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_custom_tool_call_output_param__caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_custom_tool_call_output_param__caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_custom_tool_call_param__caller_direct() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_custom_tool_call_param__caller_program() :: #{
    caller_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_text_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_image_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_file_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_output_text_param__annotation_file_citation() :: #{
    file_id => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    index => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_output_text_param__annotation_u_r_l_citation() :: #{
    end_index => integer() | omit | undefined,
    start_index => integer() | omit | undefined,
    title => binary() | omit | undefined,
    type => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_output_text_param__annotation_container_file_citation() :: #{
    container_id => binary() | omit | undefined,
    end_index => integer() | omit | undefined,
    file_id => binary() | omit | undefined,
    filename => binary() | omit | undefined,
    start_index => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_output_text_param__annotation_file_path() :: #{
    file_id => binary() | omit | undefined,
    index => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_output_text_param__logprob() :: #{
    token => binary() | omit | undefined,
    bytes => [integer()] | omit | undefined,
    logprob => number() | omit | undefined,
    top_logprobs => [response_output_text_param__logprob_top_logprob()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_computer_tool_call_param__action_drag_path() :: #{
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type computer_action_list_param__drag_path() :: #{
    x => integer() | omit | undefined,
    y => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_web_search_param__action_search_source() :: #{
    type => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_text_content_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_image_content_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_file_content_param__prompt_cache_breakpoint() :: #{
    mode => binary() | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type comparison_filter__comparison_filter() :: #{
    key => binary() | omit | undefined,
    type => binary() | omit | undefined,
    value => binary() | number() | boolean() | [binary() | number()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type compound_filter__compound_filter() :: #{
    filters =>
        [comparison_filter__comparison_filter() | openai_request:named_value()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type file_search_tool_param__ranking_options() :: #{
    hybrid_search => file_search_tool_param__ranking_options_hybrid_search() | omit | undefined,
    ranker => binary() | omit | undefined,
    score_threshold => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type web_search_tool_param__filters() :: #{
    allowed_domains => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type web_search_tool_param__user_location() :: #{
    city => binary() | null | omit | undefined,
    country => binary() | null | omit | undefined,
    region => binary() | null | omit | undefined,
    timezone => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_mcp_allowed_tools_mcp_tool_filter() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter() :: #{
    always =>
        response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter_always()
        | omit
        | undefined,
    never =>
        response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter_never()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_code_interpreter_container_code_interpreter_tool_auto() :: #{
    type => binary() | omit | undefined,
    file_ids => [binary()] | omit | undefined,
    memory_limit => binary() | null | omit | undefined,
    network_policy =>
        container_network_policy_disabled_param__container_network_policy_disabled_param()
        | container_network_policy_allowlist_param__container_network_policy_allowlist_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_image_generation_input_image_mask() :: #{
    file_id => binary() | omit | undefined,
    image_url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_image_generation_svg() :: #{
    model => binary() | omit | undefined,
    reasoning =>
        response_tool_search_output_item_param_param__tool_image_generation_svg_reasoning()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type container_auto_param__container_auto_param() :: #{
    type => binary() | omit | undefined,
    file_ids => [binary()] | omit | undefined,
    memory_limit => binary() | null | omit | undefined,
    network_policy =>
        container_network_policy_disabled_param__container_network_policy_disabled_param()
        | container_network_policy_allowlist_param__container_network_policy_allowlist_param()
        | omit
        | undefined,
    skills =>
        [skill_reference_param__skill_reference_param() | inline_skill_param__inline_skill_param()]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type custom_tool_input_format__text() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type custom_tool_input_format__grammar() :: #{
    definition => binary() | omit | undefined,
    syntax => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_search_output_namespace_tool_param__tool_function() :: #{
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
-type web_search_preview_tool_param__user_location() :: #{
    type => binary() | omit | undefined,
    city => binary() | null | omit | undefined,
    country => binary() | null | omit | undefined,
    region => binary() | null | omit | undefined,
    timezone => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__mcp_allowed_tools_mcp_tool_filter() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__mcp_require_approval_mcp_tool_approval_filter() :: #{
    always =>
        tool_param__mcp_require_approval_mcp_tool_approval_filter_always() | omit | undefined,
    never => tool_param__mcp_require_approval_mcp_tool_approval_filter_never() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__code_interpreter_container_code_interpreter_tool_auto() :: #{
    type => binary() | omit | undefined,
    file_ids => [binary()] | omit | undefined,
    memory_limit => binary() | null | omit | undefined,
    network_policy =>
        container_network_policy_disabled_param__container_network_policy_disabled_param()
        | container_network_policy_allowlist_param__container_network_policy_allowlist_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__image_generation_input_image_mask() :: #{
    file_id => binary() | omit | undefined,
    image_url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__image_generation_svg() :: #{
    model => binary() | omit | undefined,
    reasoning => tool_param__image_generation_svg_reasoning() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type namespace_tool_param__tool_function() :: #{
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
-type response_format_text__response_format_text() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_format_text_json_schema_config_param__response_format_text_j_s_o_n_schema_config_param() :: #{
    name => binary() | omit | undefined,
    schema => #{binary() => openai_request:named_value()} | omit | undefined,
    type => binary() | omit | undefined,
    description => binary() | omit | undefined,
    strict => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_input_item_param__image_generation_call_error_moderation_details() :: #{
    categories => [binary()] | omit | undefined,
    moderation_stage => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type local_skill_param__local_skill_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    path => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_shell_call_output_content_param__outcome_timeout() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_function_shell_call_output_content_param__outcome_exit() :: #{
    exit_code => integer() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_output_text_param__logprob_top_logprob() :: #{
    token => binary() | omit | undefined,
    bytes => [integer()] | omit | undefined,
    logprob => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type file_search_tool_param__ranking_options_hybrid_search() :: #{
    embedding_weight => number() | omit | undefined,
    text_weight => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter_always() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_mcp_require_approval_mcp_tool_approval_filter_never() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type container_network_policy_disabled_param__container_network_policy_disabled_param() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type container_network_policy_allowlist_param__container_network_policy_allowlist_param() :: #{
    allowed_domains => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    domain_secrets =>
        [
            container_network_policy_domain_secret_param__container_network_policy_domain_secret_param()
        ]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type response_tool_search_output_item_param_param__tool_image_generation_svg_reasoning() :: #{
    effort => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type skill_reference_param__skill_reference_param() :: #{
    skill_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    version => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type inline_skill_param__inline_skill_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    source => inline_skill_source_param__inline_skill_source_param() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__mcp_require_approval_mcp_tool_approval_filter_always() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__mcp_require_approval_mcp_tool_approval_filter_never() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_param__image_generation_svg_reasoning() :: #{
    effort => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type container_network_policy_domain_secret_param__container_network_policy_domain_secret_param() :: #{
    domain => binary() | omit | undefined,
    name => binary() | omit | undefined,
    value => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type inline_skill_source_param__inline_skill_source_param() :: #{
    data => binary() | omit | undefined,
    media_type => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, ConversationId, Params, #{})`.".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, ConversationId, Params) ->
    create(Client, ConversationId, Params, #{}).

-doc """
`POST /conversations/{conversation_id}/items`. Use bearer authentication and supply `items`. In
Body mode, close the handle after use.
""".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, ConversationId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/conversations/">>, #{id => ConversationId}, <<"/items">>],
            keys => [items, include],
            required => [items],
            schema => <<"openai.types.conversations.item_create_params:ItemCreateParams">>,
            mode => conversation_item_list,
            page_kind => none,
            beta => false,
            query_keys => [include],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, IDs, #{})`.".
-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc """
`DELETE /conversations/{conversation_id}/items/{item_id}`. Use bearer authentication. In Body
mode, close the handle after use.
""".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{conversation_id := ConversationId, item_id := ItemId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [
                <<"/conversations/">>, #{id => ConversationId}, <<"/items/">>, #{id => ItemId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => conversation,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
delete(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-doc "Equivalent to `list(Client, ConversationId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, ConversationId, Params) ->
    list(Client, ConversationId, Params, #{}).

-doc """
`GET /conversations/{conversation_id}/items`. Use bearer authentication. Fetch one page without
prefetching subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, ConversationId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/conversations/">>, #{id => ConversationId}, <<"/items">>],
            keys => ['after', include, limit, order],
            required => [],
            schema => <<"openai.types.conversations.item_list_params:ItemListParams">>,
            mode => conversation_item,
            page_kind => conversation_cursor,
            beta => false,
            query_keys => ['after', include, limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, IDs, Params, #{})`.".
-spec retrieve(openai:client(), retrieve_ids(), retrieve_params()) -> openai:result().
retrieve(Client, IDs, Params) ->
    retrieve(Client, IDs, Params, #{}).

-doc """
`GET /conversations/{conversation_id}/items/{item_id}`. Use bearer authentication. In Body
mode, close the handle after use.
""".
-spec retrieve(openai:client(), retrieve_ids(), retrieve_params(), options()) -> openai:result().
retrieve(
    Client, #{conversation_id := ConversationId, item_id := ItemId} = IDs, Params, Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/conversations/">>, #{id => ConversationId}, <<"/items/">>, #{id => ItemId}
            ],
            keys => [include],
            required => [],
            schema => <<"openai.types.conversations.item_retrieve_params:ItemRetrieveParams">>,
            mode => conversation_item,
            page_kind => none,
            beta => false,
            query_keys => [include],
            encoding => json
        },
        Params,
        Options
    );
retrieve(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
