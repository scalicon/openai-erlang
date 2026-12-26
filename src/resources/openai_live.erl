%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_live).

-moduledoc "Operations on live: connect, create. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([connect/2]).
-export([create/2, create/3]).

-export_type([options/0, create_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: session, transport.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `session`, `transport`.
""".
-type create_params() :: #{
    session => media_session_config_param__media_session_config_param() | omit | undefined,
    transport => live_create_params__transport() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type media_session_config_param__media_session_config_param() :: #{
    model => binary() | omit | undefined,
    idle_timeout_s => integer() | omit | undefined,
    speech_eagerness => binary() | omit | undefined,
    wake_policy => map() | omit | undefined,
    audio => media_session_config_param__audio() | omit | undefined,
    client => client_config_param__client_config_param() | omit | undefined,
    delegation =>
        client_delegation_param__client_delegation_param()
        | media_session_config_param__delegation_responses()
        | media_session_config_param__delegation_decisions()
        | null
        | omit
        | undefined,
    input =>
        [
            initial_item_param__developer()
            | initial_item_param__user()
            | initial_item_param__assistant()
        ]
        | omit
        | undefined,
    instructions => binary() | null | omit | undefined,
    safety_identifier => binary() | null | omit | undefined,
    store => boolean() | omit | undefined,
    triggers => [decision_trigger_param__decision_trigger_param()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type live_create_params__transport() :: #{
    sdp => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type media_session_config_param__audio() :: #{
    output => media_session_config_param__audio_output() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type client_config_param__client_config_param() :: #{
    data_channel => data_channel_config_param__data_channel_config_param() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type client_delegation_param__client_delegation_param() :: #{
    type => binary() | omit | undefined,
    acknowledgement_delay_ms => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type media_session_config_param__delegation_responses() :: #{
    responses =>
        responses_delegation_config_param__responses_delegation_config_param() | omit | undefined,
    type => binary() | omit | undefined,
    acknowledgement_delay_ms => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type media_session_config_param__delegation_decisions() :: #{
    decisions =>
        decisions_delegation_config_param__decisions_delegation_config_param() | omit | undefined,
    type => binary() | omit | undefined,
    acknowledgement_delay_ms => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type initial_item_param__developer() :: #{
    content => [initial_item_param__developer_content()] | omit | undefined,
    role => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type initial_item_param__user() :: #{
    content => [initial_item_param__user_content()] | omit | undefined,
    role => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type initial_item_param__assistant() :: #{
    content =>
        [
            initial_item_param__assistant_content_text()
            | initial_item_param__assistant_content_output_text()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_trigger_param__decision_trigger_param() :: #{
    decisions => decision_trigger_param__decisions() | omit | undefined,
    event_type => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type media_session_config_param__audio_output() :: #{
    voice => binary() | custom_voice_param__custom_voice_param() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type data_channel_config_param__data_channel_config_param() :: #{
    allowed_client_events => binary() | [binary()] | omit | undefined,
    allowed_server_events =>
        binary() | [server_event_selector_param__server_event_selector_param()] | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__responses_delegation_config_param() :: #{
    model => binary() | omit | undefined,
    instructions => binary() | null | omit | undefined,
    max_output_tokens => integer() | null | omit | undefined,
    parallel_tool_calls => boolean() | null | omit | undefined,
    reasoning => responses_delegation_config_param__reasoning() | null | omit | undefined,
    service_tier => binary() | null | omit | undefined,
    text => responses_delegation_config_param__text() | null | omit | undefined,
    tool_choice =>
        binary()
        | responses_delegation_config_param__tool_choice_live_function_tool_choice_param()
        | responses_delegation_config_param__tool_choice_live_m_c_p_tool_choice_param()
        | responses_delegation_config_param__tool_choice_file_search()
        | responses_delegation_config_param__tool_choice_web_search()
        | responses_delegation_config_param__tool_choice_web_search_preview()
        | responses_delegation_config_param__tool_choice_image_generation()
        | responses_delegation_config_param__tool_choice_computer()
        | responses_delegation_config_param__tool_choice_code_interpreter()
        | responses_delegation_config_param__tool_choice_programmatic_tool_calling()
        | responses_delegation_config_param__tool_choice_shell()
        | responses_delegation_config_param__tool_choice_custom()
        | responses_delegation_config_param__tool_choice_apply_patch()
        | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param()
        | omit
        | undefined,
    tools =>
        [
            function_tool_param__function_tool_param()
            | responses_delegation_config_param__tool_web_search()
            | responses_delegation_config_param__tool_file_search()
            | responses_delegation_config_param__tool_code_interpreter()
            | responses_delegation_config_param__tool_shell()
            | responses_delegation_config_param__tool_image_generation()
            | responses_delegation_config_param__tool_mcp()
            | responses_delegation_config_param__tool_custom()
            | responses_delegation_config_param__tool_namespace()
            | responses_delegation_config_param__tool_search()
            | responses_delegation_config_param__tool_programmatic_tool_calling()
            | responses_delegation_config_param__tool_computer()
            | responses_delegation_config_param__tool_apply_patch()
        ]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type decisions_delegation_config_param__decisions_delegation_config_param() :: #{
    model => binary() | omit | undefined,
    questions =>
        [
            decision_question_param__choice()
            | decision_question_param__predicate()
            | decision_question_param__score()
        ]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type initial_item_param__developer_content() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type initial_item_param__user_content() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type initial_item_param__assistant_content_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type initial_item_param__assistant_content_output_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_trigger_param__decisions() :: #{
    questions =>
        [
            decision_question_param__choice()
            | decision_question_param__predicate()
            | decision_question_param__score()
        ]
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type custom_voice_param__custom_voice_param() :: #{
    id => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type server_event_selector_param__server_event_selector_param() :: #{
    type => binary() | omit | undefined,
    response_event => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__reasoning() :: #{
    effort => binary() | null | omit | undefined,
    summary => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__text() :: #{
    verbosity => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_function_tool_choice_param() :: #{
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_m_c_p_tool_choice_param() :: #{
    name => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_file_search() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_web_search() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_web_search_preview() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_image_generation() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_computer() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_code_interpreter() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_programmatic_tool_calling() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_shell() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_custom() :: #{
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_apply_patch() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param() :: #{
    tools =>
        [
            responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_live_function_tool_choice_param()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_live_m_c_p_tool_choice_param()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_file_search()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_web_search()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_web_search_preview()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_image_generation()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_computer()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_code_interpreter()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_programmatic_tool_calling()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_shell()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_custom()
            | responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_apply_patch()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    mode => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type function_tool_param__function_tool_param() :: #{
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    description => binary() | null | omit | undefined,
    parameters => #{binary() => openai_request:named_value()} | null | omit | undefined,
    strict => boolean() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_web_search() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_file_search() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_code_interpreter() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_shell() :: #{
    type => binary() | omit | undefined,
    environment =>
        responses_delegation_config_param__tool_shell_environment_container_auto()
        | responses_delegation_config_param__tool_shell_environment_container_reference()
        | responses_delegation_config_param__tool_shell_environment_local()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_image_generation() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_mcp() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_custom() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_namespace() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_search() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_programmatic_tool_calling() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_computer() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_apply_patch() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_param__choice() :: #{
    choices => [decision_choice_option_param__decision_choice_option_param()] | omit | undefined,
    instructions =>
        binary()
        | [
            decision_input_text_param__decision_input_text_param()
            | decision_question_param__choice_instructions_parts_input_image()
            | decision_question_param__choice_instructions_parts_input_j_s_o_n()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_param__predicate() :: #{
    instructions =>
        binary()
        | [
            decision_input_text_param__decision_input_text_param()
            | decision_question_param__predicate_instructions_parts_input_image()
            | decision_question_param__predicate_instructions_parts_input_j_s_o_n()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_param__score() :: #{
    instructions =>
        binary()
        | [
            decision_input_text_param__decision_input_text_param()
            | decision_question_param__score_instructions_parts_input_image()
            | decision_question_param__score_instructions_parts_input_j_s_o_n()
        ]
        | omit
        | undefined,
    levels => [decision_question_param__score_level()] | omit | undefined,
    type => binary() | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_live_function_tool_choice_param() :: #{
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_live_m_c_p_tool_choice_param() :: #{
    name => binary() | omit | undefined,
    server_label => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_file_search() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_web_search() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_web_search_preview() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_image_generation() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_computer() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_code_interpreter() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_programmatic_tool_calling() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_shell() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_custom() :: #{
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_choice_live_allowed_tools_choice_param_tool_apply_patch() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_shell_environment_container_auto() :: #{
    type => binary() | omit | undefined,
    file_ids => [binary()] | null | omit | undefined,
    memory_limit => binary() | null | omit | undefined,
    network_policy =>
        responses_delegation_config_param__tool_shell_environment_container_auto_network_policy_disabled()
        | responses_delegation_config_param__tool_shell_environment_container_auto_network_policy_allowlist()
        | null
        | omit
        | undefined,
    skills =>
        [
            responses_delegation_config_param__tool_shell_environment_container_auto_skill_skill_reference()
            | responses_delegation_config_param__tool_shell_environment_container_auto_skill_inline()
        ]
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_shell_environment_container_reference() :: #{
    container_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_shell_environment_local() :: #{
    type => binary() | omit | undefined,
    skills =>
        [responses_delegation_config_param__tool_shell_environment_local_skill()]
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type decision_choice_option_param__decision_choice_option_param() :: #{
    value => binary() | boolean() | omit | undefined,
    description => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_input_text_param__decision_input_text_param() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_param__choice_instructions_parts_input_image() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    detail => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_param__choice_instructions_parts_input_j_s_o_n() :: #{
    data =>
        #{binary() => openai_request:named_value()}
        | [#{binary() => openai_request:named_value()}]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_param__predicate_instructions_parts_input_image() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    detail => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_param__predicate_instructions_parts_input_j_s_o_n() :: #{
    data =>
        #{binary() => openai_request:named_value()}
        | [#{binary() => openai_request:named_value()}]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_param__score_instructions_parts_input_image() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    detail => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_param__score_instructions_parts_input_j_s_o_n() :: #{
    data =>
        #{binary() => openai_request:named_value()}
        | [#{binary() => openai_request:named_value()}]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_param__score_level() :: #{
    label => binary() | omit | undefined,
    description => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_shell_environment_container_auto_network_policy_disabled() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_shell_environment_container_auto_network_policy_allowlist() :: #{
    allowed_domains => [binary()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_shell_environment_container_auto_skill_skill_reference() :: #{
    skill_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    version => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_shell_environment_container_auto_skill_inline() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    source =>
        responses_delegation_config_param__tool_shell_environment_container_auto_skill_inline_source()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_shell_environment_local_skill() :: #{
    description => binary() | omit | undefined,
    name => binary() | omit | undefined,
    path => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type responses_delegation_config_param__tool_shell_environment_container_auto_skill_inline_source() :: #{
    data => binary() | omit | undefined,
    media_type => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /live/sessions`. Use bearer authentication and supply `session`, `transport`. In Body
mode, close the handle after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/live/sessions">>],
            keys => [session, transport],
            required => [session, transport],
            schema => <<"openai.types.live.live_create_params:LiveCreateParams">>,
            mode => live_create_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Open verified WSS and return after upgrade; caller owns reads and explicit close.".
-spec connect(openai:client(), openai_ws_request:options()) ->
    {ok, openai_live_connection:connection()} | {error, openai:error()}.
connect(Client, Options) -> openai_ws:connect(Client, Options, live).
