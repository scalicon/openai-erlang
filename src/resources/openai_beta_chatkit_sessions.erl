%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_chatkit_sessions).

-moduledoc "Finite beta.chatkit.sessions resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([cancel/2, cancel/3, create/2, create/3]).

-export_type([options/0, create_params/0]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: user, workflow.
-type create_params() :: #{
    user => binary() | omit | undefined,
    workflow => chat_session_workflow_param__chat_session_workflow_param() | omit | undefined,
    chatkit_configuration =>
        chat_session_chatkit_configuration_param__chat_session_chat_kit_configuration_param()
        | omit
        | undefined,
    expires_after =>
        chat_session_expires_after_param__chat_session_expires_after_param() | omit | undefined,
    rate_limits =>
        chat_session_rate_limits_param__chat_session_rate_limits_param() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type chat_session_workflow_param__chat_session_workflow_param() :: #{
    id => binary() | omit | undefined,
    state_variables =>
        #{binary() => binary() | integer() | boolean() | number()} | omit | undefined,
    tracing => chat_session_workflow_param__tracing() | omit | undefined,
    version => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type chat_session_chatkit_configuration_param__chat_session_chat_kit_configuration_param() :: #{
    automatic_thread_titling =>
        chat_session_chatkit_configuration_param__automatic_thread_titling() | omit | undefined,
    file_upload => chat_session_chatkit_configuration_param__file_upload() | omit | undefined,
    history => chat_session_chatkit_configuration_param__history() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["created_at"]. Erlang specs express JSON strings as binary().
-type chat_session_expires_after_param__chat_session_expires_after_param() :: #{
    anchor => binary() | omit | undefined,
    seconds => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type chat_session_rate_limits_param__chat_session_rate_limits_param() :: #{
    max_requests_per_1_minute => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type chat_session_workflow_param__tracing() :: #{
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type chat_session_chatkit_configuration_param__automatic_thread_titling() :: #{
    enabled => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type chat_session_chatkit_configuration_param__file_upload() :: #{
    enabled => boolean() | omit | undefined,
    max_file_size => integer() | omit | undefined,
    max_files => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type chat_session_chatkit_configuration_param__history() :: #{
    enabled => boolean() | omit | undefined,
    recent_threads => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec cancel(openai:client(), binary()) -> openai:result().
cancel(Client, SessionId) ->
    cancel(Client, SessionId, #{}).

-doc "POST /chatkit/sessions/{session_id}/cancel; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec cancel(openai:client(), binary(), options()) -> openai:result().
cancel(Client, SessionId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/chatkit/sessions/">>, #{id => SessionId}, <<"/cancel">>],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_chatkit_sessions_cancel,
            page_kind => none,
            beta => <<"chatkit_beta=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "POST /chatkit/sessions; required Params user, workflow; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/chatkit/sessions">>],
            keys => [user, workflow, chatkit_configuration, expires_after, rate_limits],
            required => [user, workflow],
            schema => <<"openai.types.beta.chatkit.session_create_params:SessionCreateParams">>,
            required_param_sets => [[user, workflow]],
            mode => beta_chatkit_sessions_create,
            page_kind => none,
            beta => <<"chatkit_beta=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).
