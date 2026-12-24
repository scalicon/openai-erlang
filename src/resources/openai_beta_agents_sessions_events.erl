%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_sessions_events).

-moduledoc "Finite beta.agents.sessions.events resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/3, create/4, stream/3, stream/4]).

-export_type([options/0, create_params/0, stream_params/0]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: events.
-type create_params() :: #{
    events =>
        [
            set_outcome_event()
            | clear_outcome_event()
            | agent_session_input_param__session_input_param_agent_session_input_mcp_approval_request_result()
            | agent_session_input_param__session_input_param_agent_session_input_computer_use_approval_request_result()
            | agent_session_input_param__session_input_param_agent_session_input_message()
            | agent_session_input_param__session_input_param_agent_session_input_cancel()
            | agent_session_input_param__session_input_param_agent_session_input_tool_result()
        ]
        | omit
        | undefined,
    idempotency_key => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type set_outcome_event() :: #{
    type => binary() | omit | undefined,
    outcome =>
        #{
            input =>
                binary()
                | [#{atom() | binary() => openai_request:named_value()}]
                | omit
                | undefined,
            max_iterations => integer() | omit | undefined,
            model => binary() | omit | undefined,
            binary() => openai_request:named_value()
        }
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.

-type clear_outcome_event() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

%% Required across atom/binary spellings: none.
-type stream_params() :: #{
    include_obfuscation => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["agent.session.input.mcp_approval_request_result"]. Erlang specs express JSON strings as binary().
-type agent_session_input_param__session_input_param_agent_session_input_mcp_approval_request_result() :: #{
    request_id => binary() | omit | undefined,
    response =>
        agent_session_input_param__session_input_param_agent_session_input_mcp_approval_request_result_response()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["agent.session.input.computer_use_approval_request_result"]. Erlang specs express JSON strings as binary().
-type agent_session_input_param__session_input_param_agent_session_input_computer_use_approval_request_result() :: #{
    request_id => binary() | omit | undefined,
    response =>
        agent_browser_authentication_submit_param_param__agent_browser_authentication_submit_param_param()
        | agent_browser_authentication_cancel_param_param__agent_browser_authentication_cancel_param_param()
        | agent_browser_origin_access_param_param__agent_browser_origin_access_param_param()
        | omit
        | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["agent.session.input.message"]. Erlang specs express JSON strings as binary().
-type agent_session_input_param__session_input_param_agent_session_input_message() :: #{
    input =>
        [agent_session_input_message_param__agent_session_input_message_param()] | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["agent.session.input.cancel"]. Erlang specs express JSON strings as binary().
-type agent_session_input_param__session_input_param_agent_session_input_cancel() :: #{
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["agent.session.input.tool_result"]. Erlang specs express JSON strings as binary().
-type agent_session_input_param__session_input_param_agent_session_input_tool_result() :: #{
    call_id => binary() | omit | undefined,
    success => boolean() | omit | undefined,
    turn_id => binary() | omit | undefined,
    type => binary() | omit | undefined,
    error => binary() | null | omit | undefined,
    output =>
        binary()
        | [
            input_content_param__input_content_param_input_text()
            | input_content_param__input_content_param_input_image()
        ]
        | null
        | omit
        | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["approve", "deny", "cancel"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["mcp_tool_call"]. Erlang specs express JSON strings as binary().
-type agent_session_input_param__session_input_param_agent_session_input_mcp_approval_request_result_response() :: #{
    decision => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["submit"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["browser_authentication"]. Erlang specs express JSON strings as binary().
-type agent_browser_authentication_submit_param_param__agent_browser_authentication_submit_param_param() :: #{
    action => binary() | omit | undefined,
    fields => [agent_browser_authentication_submit_param_param__field()] | omit | undefined,
    type => binary() | omit | undefined,
    selected_option => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["cancel"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["browser_authentication"]. Erlang specs express JSON strings as binary().
-type agent_browser_authentication_cancel_param_param__agent_browser_authentication_cancel_param_param() :: #{
    action => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["approve", "deny", "cancel"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["browser_origin_access"]. Erlang specs express JSON strings as binary().
-type agent_browser_origin_access_param_param__agent_browser_origin_access_param_param() :: #{
    decision => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["user"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["message"]. Erlang specs express JSON strings as binary().
-type agent_session_input_message_param__agent_session_input_message_param() :: #{
    content =>
        [
            input_content_param__input_content_param_input_text()
            | input_content_param__input_content_param_input_image()
        ]
        | omit
        | undefined,
    role => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input_text"]. Erlang specs express JSON strings as binary().
-type input_content_param__input_content_param_input_text() :: #{
    text => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["input_image"]. Erlang specs express JSON strings as binary().
-type input_content_param__input_content_param_input_image() :: #{
    image_url => binary() | omit | undefined,
    type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type agent_browser_authentication_submit_param_param__field() :: #{
    field_id => binary() | omit | undefined,
    value => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, SessionId, Params) ->
    create(Client, SessionId, Params, #{}).

-doc "POST /agents/sessions/{session_id}/events; required Params events; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, SessionId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/agents/sessions/">>, #{id => SessionId}, <<"/events">>],
            keys => [events, idempotency_key],
            required => [events],
            schema => <<"openai.types.beta.agents.sessions.event_create_params:EventCreateParams">>,
            required_param_sets => [[events]],
            mode => none,
            header_keys => [{idempotency_key, <<"Idempotency-Key">>}],
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json,
            accept => <<"*/*">>
        },
        Params,
        Options
    ).

-spec stream(openai:client(), binary(), stream_params()) -> openai:result().
stream(Client, SessionId, Params) ->
    stream(Client, SessionId, Params, #{}).

-doc "GET /agents/sessions/{session_id}/events; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec stream(openai:client(), binary(), stream_params(), options()) -> openai:result().
stream(Client, SessionId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents/sessions/">>, #{id => SessionId}, <<"/events">>],
            keys => [include_obfuscation],
            required => [],
            schema => <<"openai.types.beta.agents.sessions.event_stream_params:EventStreamParams">>,
            required_param_sets => [[]],
            mode => beta_agents_sessions_events_stream,
            event_mode => beta_agent_event,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => always,
            query_keys => [include_obfuscation],
            encoding => json,
            accept => <<"text/event-stream">>
        },
        Params,
        Options
    ).
