%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_decisions).

-moduledoc "Operations on decisions: create. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([create/2, create/3]).

-export_type([options/0, create_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: input, model, questions.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `input`, `model`, `questions`, `prompt_cache_key`.
""".
-type create_params() :: #{
    input =>
        binary()
        | [
            decision_create_params__input_union_member1_decision_input_user_message()
            | decision_create_params__input_union_member1_decision_input_developer_message()
            | decision_create_params__input_union_member1_decision_input_system_message()
            | decision_create_params__input_union_member1_decision_input_assistant_message()
            | decision_create_params__input_union_member1_decision_input_function_call()
            | decision_create_params__input_union_member1_decision_input_function_call_output()
            | decision_create_params__input_union_member1_decision_input_custom_tool_call()
            | decision_create_params__input_union_member1_decision_input_custom_tool_call_output()
        ]
        | omit
        | undefined,
    model => binary() | omit | undefined,
    questions =>
        [
            decision_create_params__question_question_param_predicate()
            | decision_create_params__question_question_param_choice()
            | decision_create_params__question_question_param_score()
        ]
        | omit
        | undefined,
    prompt_cache_key => binary() | null | omit | undefined,
    prompt_cache_options =>
        decision_create_params__prompt_cache_options() | null | omit | undefined,
    safety_identifier => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__input_union_member1_decision_input_user_message() :: #{
    content =>
        binary()
        | [
            decision_input_text_param__decision_input_text_param()
            | decision_input_image_param__decision_input_image_param()
            | decision_input_json__decision_input_j_s_o_n()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__input_union_member1_decision_input_developer_message() :: #{
    content =>
        binary() | [decision_input_text_param__decision_input_text_param()] | omit | undefined,
    role => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__input_union_member1_decision_input_system_message() :: #{
    content =>
        binary() | [decision_input_text_param__decision_input_text_param()] | omit | undefined,
    role => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__input_union_member1_decision_input_assistant_message() :: #{
    content =>
        binary()
        | [
            decision_create_params__input_decision_input_assistant_message_content_decision_input_assistant_content_part_decision_input_output_text()
            | decision_create_params__input_decision_input_assistant_message_content_decision_input_assistant_content_part_decision_input_refusal()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    phase => binary() | null | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__input_union_member1_decision_input_function_call() :: #{
    arguments => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    namespace => binary() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__input_union_member1_decision_input_function_call_output() :: #{
    call_id => binary() | omit | undefined,
    output =>
        binary()
        | [
            decision_input_text_param__decision_input_text_param()
            | decision_input_image_param__decision_input_image_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__input_union_member1_decision_input_custom_tool_call() :: #{
    call_id => binary() | omit | undefined,
    input => binary() | omit | undefined,
    name => binary() | omit | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    namespace => binary() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__input_union_member1_decision_input_custom_tool_call_output() :: #{
    call_id => binary() | omit | undefined,
    output =>
        binary()
        | [
            decision_input_text_param__decision_input_text_param()
            | decision_input_image_param__decision_input_image_param()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    id => binary() | null | omit | undefined,
    status => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__question_question_param_predicate() :: #{
    instructions =>
        binary()
        | [
            decision_question_input_text__decision_question_input_text()
            | decision_question_input_image__decision_question_input_image()
            | decision_input_json__decision_input_j_s_o_n()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__question_question_param_choice() :: #{
    choices =>
        [decision_create_params__question_question_param_choice_choice()] | omit | undefined,
    instructions =>
        binary()
        | [
            decision_question_input_text__decision_question_input_text()
            | decision_question_input_image__decision_question_input_image()
            | decision_input_json__decision_input_j_s_o_n()
        ]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__question_question_param_score() :: #{
    instructions =>
        binary()
        | [
            decision_question_input_text__decision_question_input_text()
            | decision_question_input_image__decision_question_input_image()
            | decision_input_json__decision_input_j_s_o_n()
        ]
        | omit
        | undefined,
    levels => [decision_create_params__question_question_param_score_level()] | omit | undefined,
    type => binary() | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__prompt_cache_options() :: #{
    mode => binary() | null | omit | undefined,
    ttl => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_input_text_param__decision_input_text_param() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    prompt_cache_breakpoint =>
        decision_prompt_cache_breakpoint_param__decision_prompt_cache_breakpoint_param()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type decision_input_image_param__decision_input_image_param() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    detail => binary() | null | omit | undefined,
    prompt_cache_breakpoint =>
        decision_prompt_cache_breakpoint_param__decision_prompt_cache_breakpoint_param()
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
-type decision_input_json__decision_input_j_s_o_n() :: #{
    data =>
        #{binary() => openai_request:named_value() | null}
        | [#{binary() => openai_request:named_value() | null}]
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__input_decision_input_assistant_message_content_decision_input_assistant_content_part_decision_input_output_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__input_decision_input_assistant_message_content_decision_input_assistant_content_part_decision_input_refusal() :: #{
    refusal => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_input_text__decision_question_input_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_question_input_image__decision_question_input_image() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    detail => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__question_question_param_choice_choice() :: #{
    value => binary() | boolean() | omit | undefined,
    description => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_create_params__question_question_param_score_level() :: #{
    label => binary() | omit | undefined,
    description => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type decision_prompt_cache_breakpoint_param__decision_prompt_cache_breakpoint_param() :: #{
    mode => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /decisions`. Use bearer authentication and supply `input`, `model`, `questions`. In Body
mode, close the handle after use.
""".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/decisions">>],
            keys => [
                input,
                model,
                questions,
                prompt_cache_key,
                prompt_cache_options,
                safety_identifier
            ],
            required => [input, model, questions],
            schema => <<"openai.types.decision_create_params:DecisionCreateParams">>,
            mode => decision,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
