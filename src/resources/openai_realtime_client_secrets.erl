%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_realtime_client_secrets).

-moduledoc "Operations on realtime.client_secrets: create. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([create/2, create/3]).

-export_type([options/0, create_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `expires_after`, `session`.
""".
-type create_params() :: #{
    expires_after => client_secret_create_params__expires_after() | omit | undefined,
    session =>
        realtime_session_create_request_param__realtime_session_create_request_param()
        | realtime_transcription_session_create_request_param__realtime_transcription_session_create_request_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type client_secret_create_params__expires_after() :: #{
    anchor => binary() | omit | undefined,
    seconds => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_session_create_request_param__realtime_session_create_request_param() :: #{
    type => binary() | omit | undefined,
    audio => realtime_audio_config_param__realtime_audio_config_param() | omit | undefined,
    include => [binary()] | omit | undefined,
    instructions => binary() | omit | undefined,
    max_output_tokens => integer() | binary() | omit | undefined,
    model => binary() | omit | undefined,
    output_modalities => [binary()] | omit | undefined,
    parallel_tool_calls => boolean() | omit | undefined,
    prompt => response_prompt_param__response_prompt_param() | null | omit | undefined,
    reasoning => realtime_reasoning_param__realtime_reasoning_param() | omit | undefined,
    tool_choice =>
        binary()
        | tool_choice_function_param__tool_choice_function_param()
        | tool_choice_mcp_param__tool_choice_mcp_param()
        | omit
        | undefined,
    tools =>
        [
            realtime_function_tool_param__realtime_function_tool_param()
            | realtime_tools_config_param__mcp()
        ]
        | omit
        | undefined,
    tracing =>
        binary() | realtime_tracing_config_param__tracing_configuration() | null | omit | undefined,
    truncation =>
        binary()
        | realtime_truncation_retention_ratio_param__realtime_truncation_retention_ratio_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_transcription_session_create_request_param__realtime_transcription_session_create_request_param() :: #{
    type => binary() | omit | undefined,
    audio =>
        realtime_transcription_session_audio_param__realtime_transcription_session_audio_param()
        | omit
        | undefined,
    include => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_audio_config_param__realtime_audio_config_param() :: #{
    input =>
        realtime_audio_config_input_param__realtime_audio_config_input_param() | omit | undefined,
    output =>
        realtime_audio_config_output_param__realtime_audio_config_output_param() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type response_prompt_param__response_prompt_param() :: #{
    id => binary() | omit | undefined,
    variables =>
        #{
            binary() =>
                binary()
                | response_input_text_param__response_input_text_param()
                | response_input_image_param__response_input_image_param()
                | response_input_file_param__response_input_file_param()
        }
        | null
        | omit
        | undefined,
    version => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_reasoning_param__realtime_reasoning_param() :: #{
    effort => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_choice_function_param__tool_choice_function_param() :: #{
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type tool_choice_mcp_param__tool_choice_mcp_param() :: #{
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    name => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_function_tool_param__realtime_function_tool_param() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    parameters => openai_request:named_value() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_tools_config_param__mcp() :: #{
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    allowed_callers => [binary()] | null | omit | undefined,
    allowed_tools =>
        [binary()]
        | realtime_tools_config_param__mcp_allowed_tools_mcp_tool_filter()
        | null
        | omit
        | undefined,
    authorization => binary() | omit | undefined,
    connector_id => binary() | omit | undefined,
    defer_loading => boolean() | omit | undefined,
    headers => #{binary() => binary()} | null | omit | undefined,
    require_approval =>
        realtime_tools_config_param__mcp_require_approval_mcp_tool_approval_filter()
        | binary()
        | null
        | omit
        | undefined,
    server_description => binary() | omit | undefined,
    server_url => binary() | omit | undefined,
    tunnel_id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_tracing_config_param__tracing_configuration() :: #{
    group_id => binary() | omit | undefined,
    metadata => openai_request:named_value() | omit | undefined,
    workflow_name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_truncation_retention_ratio_param__realtime_truncation_retention_ratio_param() :: #{
    retention_ratio => number() | omit | undefined,
    type => binary() | omit | undefined,
    token_limits => realtime_truncation_retention_ratio_param__token_limits() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_transcription_session_audio_param__realtime_transcription_session_audio_param() :: #{
    input =>
        realtime_transcription_session_audio_input_param__realtime_transcription_session_audio_input_param()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_audio_config_input_param__realtime_audio_config_input_param() :: #{
    format =>
        realtime_audio_formats_param__audio_p_c_m()
        | realtime_audio_formats_param__audio_p_c_m_u()
        | realtime_audio_formats_param__audio_p_c_m_a()
        | omit
        | undefined,
    noise_reduction => realtime_audio_config_input_param__noise_reduction() | omit | undefined,
    transcription => audio_transcription_param__audio_transcription_param() | omit | undefined,
    turn_detection =>
        realtime_audio_input_turn_detection_param__server_vad()
        | realtime_audio_input_turn_detection_param__semantic_vad()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_audio_config_output_param__realtime_audio_config_output_param() :: #{
    format =>
        realtime_audio_formats_param__audio_p_c_m()
        | realtime_audio_formats_param__audio_p_c_m_u()
        | realtime_audio_formats_param__audio_p_c_m_a()
        | omit
        | undefined,
    speed => number() | omit | undefined,
    voice => binary() | realtime_audio_config_output_param__voice_i_d() | omit | undefined,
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
-type realtime_tools_config_param__mcp_allowed_tools_mcp_tool_filter() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_tools_config_param__mcp_require_approval_mcp_tool_approval_filter() :: #{
    always =>
        realtime_tools_config_param__mcp_require_approval_mcp_tool_approval_filter_always()
        | omit
        | undefined,
    never =>
        realtime_tools_config_param__mcp_require_approval_mcp_tool_approval_filter_never()
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_truncation_retention_ratio_param__token_limits() :: #{
    post_instructions => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_transcription_session_audio_input_param__realtime_transcription_session_audio_input_param() :: #{
    format =>
        realtime_audio_formats_param__audio_p_c_m()
        | realtime_audio_formats_param__audio_p_c_m_u()
        | realtime_audio_formats_param__audio_p_c_m_a()
        | omit
        | undefined,
    noise_reduction =>
        realtime_transcription_session_audio_input_param__noise_reduction() | omit | undefined,
    transcription => audio_transcription_param__audio_transcription_param() | omit | undefined,
    turn_detection =>
        realtime_transcription_session_audio_input_turn_detection_param__server_vad()
        | realtime_transcription_session_audio_input_turn_detection_param__semantic_vad()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_audio_formats_param__audio_p_c_m() :: #{
    rate => 24000 | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_audio_formats_param__audio_p_c_m_u() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_audio_formats_param__audio_p_c_m_a() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_audio_config_input_param__noise_reduction() :: #{
    strength => number() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type audio_transcription_param__audio_transcription_param() :: #{
    delay => binary() | omit | undefined,
    keywords => [binary()] | omit | undefined,
    language => binary() | omit | undefined,
    languages => [binary()] | omit | undefined,
    model => binary() | omit | undefined,
    prompt => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_audio_input_turn_detection_param__server_vad() :: #{
    type => binary() | omit | undefined,
    create_response => boolean() | omit | undefined,
    idle_timeout_ms => integer() | null | omit | undefined,
    interrupt_response => boolean() | omit | undefined,
    prefix_padding_ms => integer() | omit | undefined,
    silence_duration_ms => integer() | omit | undefined,
    threshold => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_audio_input_turn_detection_param__semantic_vad() :: #{
    type => binary() | omit | undefined,
    create_response => boolean() | omit | undefined,
    eagerness => binary() | omit | undefined,
    interrupt_response => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_audio_config_output_param__voice_i_d() :: #{
    id => binary() | omit | undefined,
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
-type realtime_tools_config_param__mcp_require_approval_mcp_tool_approval_filter_always() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_tools_config_param__mcp_require_approval_mcp_tool_approval_filter_never() :: #{
    read_only => boolean() | omit | undefined,
    tool_names => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_transcription_session_audio_input_param__noise_reduction() :: #{
    strength => number() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_transcription_session_audio_input_turn_detection_param__server_vad() :: #{
    type => binary() | omit | undefined,
    create_response => boolean() | omit | undefined,
    idle_timeout_ms => integer() | null | omit | undefined,
    interrupt_response => boolean() | omit | undefined,
    prefix_padding_ms => integer() | omit | undefined,
    silence_duration_ms => integer() | omit | undefined,
    threshold => number() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type realtime_transcription_session_audio_input_turn_detection_param__semantic_vad() :: #{
    type => binary() | omit | undefined,
    create_response => boolean() | omit | undefined,
    eagerness => binary() | omit | undefined,
    interrupt_response => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /realtime/client_secrets`. Use bearer authentication. In Body mode, close the handle
after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/realtime/client_secrets">>],
            keys => [expires_after, session],
            required => [],
            schema =>
                <<"openai.types.realtime.client_secret_create_params:ClientSecretCreateParams">>,
            mode => client_secret_create_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
