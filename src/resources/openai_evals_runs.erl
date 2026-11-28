%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(openai_evals_runs).

-moduledoc "Finite evals.runs resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([
    cancel/2, cancel/3,
    create/3, create/4,
    delete/2, delete/3,
    list/3, list/4,
    retrieve/2, retrieve/3
]).

-export_type([options/0, cancel_ids/0, create_params/0, delete_ids/0, list_params/0, retrieve_ids/0]).

-type options() :: openai_request:resource_options().

-type cancel_ids() :: #{eval_id := binary(), run_id := binary()}.
%% Required across atom/binary spellings: data_source.
-type create_params() :: #{
    data_source =>
        create_eval_jsonl_run_data_source_param__create_eval_j_s_o_n_l_run_data_source_param()
        | create_eval_completions_run_data_source_param__create_eval_completions_run_data_source_param()
        | run_create_params__data_source_create_eval_responses_run_data_source()
        | omit
        | undefined,
    metadata => #{binary() => binary()} | null | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type delete_ids() :: #{eval_id := binary(), run_id := binary()}.
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type retrieve_ids() :: #{eval_id := binary(), run_id := binary()}.
-type create_eval_jsonl_run_data_source_param__create_eval_j_s_o_n_l_run_data_source_param() :: #{
    source =>
        create_eval_jsonl_run_data_source_param__source_file_content()
        | create_eval_jsonl_run_data_source_param__source_file_i_d()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_completions_run_data_source_param__create_eval_completions_run_data_source_param() :: #{
    source =>
        create_eval_completions_run_data_source_param__source_file_content()
        | create_eval_completions_run_data_source_param__source_file_i_d()
        | create_eval_completions_run_data_source_param__source_stored_completions()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    input_messages =>
        create_eval_completions_run_data_source_param__input_messages_template()
        | create_eval_completions_run_data_source_param__input_messages_item_reference()
        | omit
        | undefined,
    model => binary() | omit | undefined,
    sampling_params =>
        create_eval_completions_run_data_source_param__sampling_params() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source() :: #{
    source =>
        run_create_params__data_source_create_eval_responses_run_data_source_source_file_content()
        | run_create_params__data_source_create_eval_responses_run_data_source_source_file_i_d()
        | run_create_params__data_source_create_eval_responses_run_data_source_source_responses()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    input_messages =>
        run_create_params__data_source_create_eval_responses_run_data_source_input_messages_template()
        | run_create_params__data_source_create_eval_responses_run_data_source_input_messages_item_reference()
        | omit
        | undefined,
    model => binary() | omit | undefined,
    sampling_params =>
        run_create_params__data_source_create_eval_responses_run_data_source_sampling_params()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_jsonl_run_data_source_param__source_file_content() :: #{
    content =>
        [create_eval_jsonl_run_data_source_param__source_file_content_content()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_jsonl_run_data_source_param__source_file_i_d() :: #{
    id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_completions_run_data_source_param__source_file_content() :: #{
    content =>
        [create_eval_completions_run_data_source_param__source_file_content_content()]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_completions_run_data_source_param__source_file_i_d() :: #{
    id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_completions_run_data_source_param__source_stored_completions() :: #{
    type => binary() | omit | undefined,
    created_after => integer() | null | omit | undefined,
    created_before => integer() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    metadata => #{binary() => binary()} | null | omit | undefined,
    model => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_completions_run_data_source_param__input_messages_template() :: #{
    template =>
        [
            easy_input_message_param__easy_input_message_param()
            | create_eval_completions_run_data_source_param__input_messages_template_template_eval_item()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_completions_run_data_source_param__input_messages_item_reference() :: #{
    item_reference => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_completions_run_data_source_param__sampling_params() :: #{
    max_completion_tokens => integer() | omit | undefined,
    reasoning_effort => binary() | null | omit | undefined,
    response_format =>
        response_format_text__response_format_text()
        | response_format_json_schema__response_format_j_s_o_n_schema()
        | response_format_json_object__response_format_j_s_o_n_object()
        | omit
        | undefined,
    seed => integer() | omit | undefined,
    temperature => number() | omit | undefined,
    tools =>
        [chat_completion_function_tool_param__chat_completion_function_tool_param()]
        | omit
        | undefined,
    top_p => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_source_file_content() :: #{
    content =>
        [
            run_create_params__data_source_create_eval_responses_run_data_source_source_file_content_content()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_source_file_i_d() :: #{
    id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_source_responses() :: #{
    type => binary() | omit | undefined,
    created_after => integer() | null | omit | undefined,
    created_before => integer() | null | omit | undefined,
    instructions_search => binary() | null | omit | undefined,
    metadata => openai_request:named_value() | null | omit | undefined,
    model => binary() | null | omit | undefined,
    reasoning_effort => binary() | null | omit | undefined,
    temperature => number() | null | omit | undefined,
    tools => [binary()] | null | omit | undefined,
    top_p => number() | null | omit | undefined,
    users => [binary()] | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_input_messages_template() :: #{
    template =>
        [
            run_create_params__data_source_create_eval_responses_run_data_source_input_messages_template_template_chat_message()
            | run_create_params__data_source_create_eval_responses_run_data_source_input_messages_template_template_eval_item()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_input_messages_item_reference() :: #{
    item_reference => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_sampling_params() :: #{
    max_completion_tokens => integer() | omit | undefined,
    reasoning_effort => binary() | null | omit | undefined,
    seed => integer() | omit | undefined,
    temperature => number() | omit | undefined,
    text =>
        run_create_params__data_source_create_eval_responses_run_data_source_sampling_params_text()
        | omit
        | undefined,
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
    top_p => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_jsonl_run_data_source_param__source_file_content_content() :: #{
    item => #{binary() => openai_request:named_value()} | omit | undefined,
    sample => #{binary() => openai_request:named_value()} | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_completions_run_data_source_param__source_file_content_content() :: #{
    item => #{binary() => openai_request:named_value()} | omit | undefined,
    sample => #{binary() => openai_request:named_value()} | omit | undefined,
    binary() => openai_request:named_value()
}.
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
-type create_eval_completions_run_data_source_param__input_messages_template_template_eval_item() :: #{
    content =>
        binary()
        | response_input_text_param__response_input_text_param()
        | create_eval_completions_run_data_source_param__input_messages_template_template_eval_item_content_output_text()
        | create_eval_completions_run_data_source_param__input_messages_template_template_eval_item_content_input_image()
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
-type response_format_text__response_format_text() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_format_json_schema__response_format_j_s_o_n_schema() :: #{
    json_schema => response_format_json_schema__j_s_o_n_schema() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_format_json_object__response_format_j_s_o_n_object() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type chat_completion_function_tool_param__chat_completion_function_tool_param() :: #{
    function => function_definition__function_definition() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_source_file_content_content() :: #{
    item => #{binary() => openai_request:named_value()} | omit | undefined,
    sample => #{binary() => openai_request:named_value()} | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_input_messages_template_template_chat_message() :: #{
    content => binary() | omit | undefined,
    role => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_input_messages_template_template_eval_item() :: #{
    content =>
        binary()
        | response_input_text_param__response_input_text_param()
        | run_create_params__data_source_create_eval_responses_run_data_source_input_messages_template_template_eval_item_content_output_text()
        | run_create_params__data_source_create_eval_responses_run_data_source_input_messages_template_template_eval_item_content_input_image()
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
-type run_create_params__data_source_create_eval_responses_run_data_source_sampling_params_text() :: #{
    format =>
        response_format_text__response_format_text()
        | response_format_text_json_schema_config_param__response_format_text_j_s_o_n_schema_config_param()
        | response_format_json_object__response_format_j_s_o_n_object()
        | omit
        | undefined,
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
-type create_eval_completions_run_data_source_param__input_messages_template_template_eval_item_content_output_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type create_eval_completions_run_data_source_param__input_messages_template_template_eval_item_content_input_image() :: #{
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
-type response_format_json_schema__j_s_o_n_schema() :: #{
    name => binary() | omit | undefined,
    description => binary() | omit | undefined,
    schema => #{binary() => openai_request:named_value()} | omit | undefined,
    strict => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type function_definition__function_definition() :: #{
    name => binary() | omit | undefined,
    description => binary() | omit | undefined,
    parameters => #{binary() => openai_request:named_value()} | omit | undefined,
    strict => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_input_messages_template_template_eval_item_content_output_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type run_create_params__data_source_create_eval_responses_run_data_source_input_messages_template_template_eval_item_content_input_image() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    detail => binary() | omit | undefined,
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
-type web_search_preview_tool_param__user_location() :: #{
    type => binary() | omit | undefined,
    city => binary() | null | omit | undefined,
    country => binary() | null | omit | undefined,
    region => binary() | null | omit | undefined,
    timezone => binary() | null | omit | undefined,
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
-type response_input_audio_param__input_audio() :: #{
    data => binary() | omit | undefined,
    format => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type file_search_tool_param__ranking_options_hybrid_search() :: #{
    embedding_weight => number() | omit | undefined,
    text_weight => number() | omit | undefined,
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
-type tool_param__image_generation_svg_reasoning() :: #{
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
-type local_skill_param__local_skill_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    path => binary() | omit | undefined,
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

-spec cancel(openai:client(), cancel_ids()) -> openai:result().
cancel(Client, IDs) ->
    cancel(Client, IDs, #{}).

-doc "POST /evals/{eval_id}/runs/{run_id}/cancel; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec cancel(openai:client(), cancel_ids(), options()) -> openai:result().
cancel(Client, #{eval_id := EvalId, run_id := RunId} = IDs, Options) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/evals/">>, #{id => EvalId}, <<"/runs/">>, #{id => RunId}, <<"/cancel">>],
            keys => [],
            required => [],
            schema => raw,
            mode => run_cancel_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
cancel(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, EvalId, Params) ->
    create(Client, EvalId, Params, #{}).

-doc "POST /evals/{eval_id}/runs; required Params data_source; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, EvalId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/evals/">>, #{id => EvalId}, <<"/runs">>],
            keys => [data_source, metadata, name],
            required => [data_source],
            schema => <<"openai.types.evals.run_create_params:RunCreateParams">>,
            mode => run_create_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-spec delete(openai:client(), delete_ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc "DELETE /evals/{eval_id}/runs/{run_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec delete(openai:client(), delete_ids(), options()) -> openai:result().
delete(Client, #{eval_id := EvalId, run_id := RunId} = IDs, Options) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/evals/">>, #{id => EvalId}, <<"/runs/">>, #{id => RunId}],
            keys => [],
            required => [],
            schema => raw,
            mode => run_delete_response,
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

-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, EvalId, Params) ->
    list(Client, EvalId, Params, #{}).

-doc "GET /evals/{eval_id}/runs; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, EvalId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/evals/">>, #{id => EvalId}, <<"/runs">>],
            keys => ['after', limit, order, status],
            required => [],
            schema => <<"openai.types.evals.run_list_params:RunListParams">>,
            mode => run_list_response,
            page_kind => cursor,
            beta => false,
            query_keys => ['after', limit, order, status],
            encoding => json
        },
        Params,
        Options
    ).

-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /evals/{eval_id}/runs/{run_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(Client, #{eval_id := EvalId, run_id := RunId} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/evals/">>, #{id => EvalId}, <<"/runs/">>, #{id => RunId}],
            keys => [],
            required => [],
            schema => raw,
            mode => run_retrieve_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
