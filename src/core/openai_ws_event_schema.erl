%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_ws_event_schema).

-moduledoc false.

-export([server/2, client/2, namespaces/0, fields/1]).

-export_type([namespace/0]).

-doc "Protocol family used to select client and server event declarations.".
-type namespace() ::
    realtime | responses | beta_responses | translations | live | live_forks | live_sideband.

-doc "List the protocol namespaces with declared event schemas.".
-spec namespaces() -> nonempty_list(namespace()).
namespaces() ->
    [realtime, responses, beta_responses, translations, live, live_forks, live_sideband].

-doc "Resolve the incoming event schema in the selected namespace.".
-spec server(namespace(), binary()) ->
    raw | {chat, binary()}.
server(realtime, <<"conversation.created">>) ->
    {chat, <<"resource:types.realtime.conversation_created_event:ConversationCreatedEvent">>};
server(realtime, <<"conversation.item.added">>) ->
    {chat, <<"resource:types.realtime.conversation_item_added:ConversationItemAdded">>};
server(realtime, <<"conversation.item.created">>) ->
    {chat,
        <<"resource:types.realtime.conversation_item_created_event:ConversationItemCreatedEvent">>};
server(realtime, <<"conversation.item.deleted">>) ->
    {chat,
        <<"resource:types.realtime.conversation_item_deleted_event:ConversationItemDeletedEvent">>};
server(realtime, <<"conversation.item.done">>) ->
    {chat, <<"resource:types.realtime.conversation_item_done:ConversationItemDone">>};
server(realtime, <<"conversation.item.input_audio_transcription.completed">>) ->
    {chat,
        <<"resource:types.realtime.conversation_item_input_audio_transcription_completed_event:ConversationItemInputAudioTranscriptionCompletedEvent">>};
server(realtime, <<"conversation.item.input_audio_transcription.delta">>) ->
    {chat,
        <<"resource:types.realtime.conversation_item_input_audio_transcription_delta_event:ConversationItemInputAudioTranscriptionDeltaEvent">>};
server(realtime, <<"conversation.item.input_audio_transcription.failed">>) ->
    {chat,
        <<"resource:types.realtime.conversation_item_input_audio_transcription_failed_event:ConversationItemInputAudioTranscriptionFailedEvent">>};
server(realtime, <<"conversation.item.input_audio_transcription.segment">>) ->
    {chat,
        <<"resource:types.realtime.conversation_item_input_audio_transcription_segment:ConversationItemInputAudioTranscriptionSegment">>};
server(realtime, <<"conversation.item.retrieved">>) ->
    {chat, <<"resource:types.realtime.realtime_server_event:ConversationItemRetrieved">>};
server(realtime, <<"conversation.item.truncated">>) ->
    {chat,
        <<"resource:types.realtime.conversation_item_truncated_event:ConversationItemTruncatedEvent">>};
server(realtime, <<"error">>) ->
    {chat, <<"resource:types.realtime.realtime_error_event:RealtimeErrorEvent">>};
server(realtime, <<"input_audio_buffer.cleared">>) ->
    {chat,
        <<"resource:types.realtime.input_audio_buffer_cleared_event:InputAudioBufferClearedEvent">>};
server(realtime, <<"input_audio_buffer.committed">>) ->
    {chat,
        <<"resource:types.realtime.input_audio_buffer_committed_event:InputAudioBufferCommittedEvent">>};
server(realtime, <<"input_audio_buffer.dtmf_event_received">>) ->
    {chat,
        <<"resource:types.realtime.input_audio_buffer_dtmf_event_received_event:InputAudioBufferDtmfEventReceivedEvent">>};
server(realtime, <<"input_audio_buffer.speech_started">>) ->
    {chat,
        <<"resource:types.realtime.input_audio_buffer_speech_started_event:InputAudioBufferSpeechStartedEvent">>};
server(realtime, <<"input_audio_buffer.speech_stopped">>) ->
    {chat,
        <<"resource:types.realtime.input_audio_buffer_speech_stopped_event:InputAudioBufferSpeechStoppedEvent">>};
server(realtime, <<"input_audio_buffer.timeout_triggered">>) ->
    {chat,
        <<"resource:types.realtime.input_audio_buffer_timeout_triggered:InputAudioBufferTimeoutTriggered">>};
server(realtime, <<"mcp_list_tools.completed">>) ->
    {chat, <<"resource:types.realtime.mcp_list_tools_completed:McpListToolsCompleted">>};
server(realtime, <<"mcp_list_tools.failed">>) ->
    {chat, <<"resource:types.realtime.mcp_list_tools_failed:McpListToolsFailed">>};
server(realtime, <<"mcp_list_tools.in_progress">>) ->
    {chat, <<"resource:types.realtime.mcp_list_tools_in_progress:McpListToolsInProgress">>};
server(realtime, <<"output_audio_buffer.cleared">>) ->
    {chat, <<"resource:types.realtime.realtime_server_event:OutputAudioBufferCleared">>};
server(realtime, <<"output_audio_buffer.started">>) ->
    {chat, <<"resource:types.realtime.realtime_server_event:OutputAudioBufferStarted">>};
server(realtime, <<"output_audio_buffer.stopped">>) ->
    {chat, <<"resource:types.realtime.realtime_server_event:OutputAudioBufferStopped">>};
server(realtime, <<"rate_limits.updated">>) ->
    {chat, <<"resource:types.realtime.rate_limits_updated_event:RateLimitsUpdatedEvent">>};
server(realtime, <<"response.content_part.added">>) ->
    {chat,
        <<"resource:types.realtime.response_content_part_added_event:ResponseContentPartAddedEvent">>};
server(realtime, <<"response.content_part.done">>) ->
    {chat,
        <<"resource:types.realtime.response_content_part_done_event:ResponseContentPartDoneEvent">>};
server(realtime, <<"response.created">>) ->
    {chat, <<"resource:types.realtime.response_created_event:ResponseCreatedEvent">>};
server(realtime, <<"response.done">>) ->
    {chat, <<"resource:types.realtime.response_done_event:ResponseDoneEvent">>};
server(realtime, <<"response.function_call_arguments.delta">>) ->
    {chat,
        <<"resource:types.realtime.response_function_call_arguments_delta_event:ResponseFunctionCallArgumentsDeltaEvent">>};
server(realtime, <<"response.function_call_arguments.done">>) ->
    {chat,
        <<"resource:types.realtime.response_function_call_arguments_done_event:ResponseFunctionCallArgumentsDoneEvent">>};
server(realtime, <<"response.mcp_call.completed">>) ->
    {chat, <<"resource:types.realtime.response_mcp_call_completed:ResponseMcpCallCompleted">>};
server(realtime, <<"response.mcp_call.failed">>) ->
    {chat, <<"resource:types.realtime.response_mcp_call_failed:ResponseMcpCallFailed">>};
server(realtime, <<"response.mcp_call.in_progress">>) ->
    {chat, <<"resource:types.realtime.response_mcp_call_in_progress:ResponseMcpCallInProgress">>};
server(realtime, <<"response.mcp_call_arguments.delta">>) ->
    {chat,
        <<"resource:types.realtime.response_mcp_call_arguments_delta:ResponseMcpCallArgumentsDelta">>};
server(realtime, <<"response.mcp_call_arguments.done">>) ->
    {chat,
        <<"resource:types.realtime.response_mcp_call_arguments_done:ResponseMcpCallArgumentsDone">>};
server(realtime, <<"response.output_audio.delta">>) ->
    {chat, <<"resource:types.realtime.response_audio_delta_event:ResponseAudioDeltaEvent">>};
server(realtime, <<"response.output_audio.done">>) ->
    {chat, <<"resource:types.realtime.response_audio_done_event:ResponseAudioDoneEvent">>};
server(realtime, <<"response.output_audio_transcript.delta">>) ->
    {chat,
        <<"resource:types.realtime.response_audio_transcript_delta_event:ResponseAudioTranscriptDeltaEvent">>};
server(realtime, <<"response.output_audio_transcript.done">>) ->
    {chat,
        <<"resource:types.realtime.response_audio_transcript_done_event:ResponseAudioTranscriptDoneEvent">>};
server(realtime, <<"response.output_item.added">>) ->
    {chat,
        <<"resource:types.realtime.response_output_item_added_event:ResponseOutputItemAddedEvent">>};
server(realtime, <<"response.output_item.done">>) ->
    {chat,
        <<"resource:types.realtime.response_output_item_done_event:ResponseOutputItemDoneEvent">>};
server(realtime, <<"response.output_text.delta">>) ->
    {chat, <<"resource:types.realtime.response_text_delta_event:ResponseTextDeltaEvent">>};
server(realtime, <<"response.output_text.done">>) ->
    {chat, <<"resource:types.realtime.response_text_done_event:ResponseTextDoneEvent">>};
server(realtime, <<"session.created">>) ->
    {chat, <<"resource:types.realtime.session_created_event:SessionCreatedEvent">>};
server(realtime, <<"session.updated">>) ->
    {chat, <<"resource:types.realtime.session_updated_event:SessionUpdatedEvent">>};
server(responses, <<"content_part_buffer.created">>) ->
    {chat,
        <<"websocket:types.responses.response_content_part_buffer_created_event:ResponseContentPartBufferCreatedEvent">>};
server(responses, <<"content_part_buffer.appended">>) ->
    {chat,
        <<"websocket:types.responses.response_content_part_buffer_appended_event:ResponseContentPartBufferAppendedEvent">>};
server(responses, <<"content_part_buffer.deleted">>) ->
    {chat,
        <<"websocket:types.responses.response_content_part_buffer_deleted_event:ResponseContentPartBufferDeletedEvent">>};
server(beta_responses, <<"content_part_buffer.created">>) ->
    server(responses, <<"content_part_buffer.created">>);
server(beta_responses, <<"content_part_buffer.appended">>) ->
    server(responses, <<"content_part_buffer.appended">>);
server(beta_responses, <<"content_part_buffer.deleted">>) ->
    server(responses, <<"content_part_buffer.deleted">>);
server(responses, <<"error">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseWsError">>};
server(responses, <<"response.audio.delta">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseAudioWsDelta">>};
server(responses, <<"response.audio.done">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseAudioWsDone">>};
server(responses, <<"response.audio.transcript.delta">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseAudioTranscriptWsDelta">>};
server(responses, <<"response.audio.transcript.done">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseAudioTranscriptWsDone">>};
server(responses, <<"response.code_interpreter_call.completed">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseCodeInterpreterCallWsCompleted">>};
server(responses, <<"response.code_interpreter_call.in_progress">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseCodeInterpreterCallInWsProgress">>};
server(responses, <<"response.code_interpreter_call.interpreting">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseCodeInterpreterCallWsInterpreting">>};
server(responses, <<"response.code_interpreter_call_code.delta">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseCodeInterpreterCallCodeWsDelta">>};
server(responses, <<"response.code_interpreter_call_code.done">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseCodeInterpreterCallCodeWsDone">>};
server(responses, <<"response.compaction.compacting">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseCompactionWsCompacting">>};
server(responses, <<"response.completed">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseWsCompleted">>};
server(responses, <<"response.content_part.added">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseContentPartWsAdded">>};
server(responses, <<"response.content_part.done">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseContentPartWsDone">>};
server(responses, <<"response.created">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseWsCreated">>};
server(responses, <<"response.custom_tool_call_input.delta">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseCustomToolCallInputWsDelta">>};
server(responses, <<"response.custom_tool_call_input.done">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseCustomToolCallInputWsDone">>};
server(responses, <<"response.failed">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseWsFailed">>};
server(responses, <<"response.file_search_call.completed">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseFileSearchCallWsCompleted">>};
server(responses, <<"response.file_search_call.in_progress">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseFileSearchCallInWsProgress">>};
server(responses, <<"response.file_search_call.searching">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseFileSearchCallWsSearching">>};
server(responses, <<"response.function_call_arguments.delta">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseFunctionCallArgumentsWsDelta">>};
server(responses, <<"response.function_call_arguments.done">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseFunctionCallArgumentsWsDone">>};
server(responses, <<"response.image_generation_call.completed">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseImageGenCallWsCompleted">>};
server(responses, <<"response.image_generation_call.generating">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseImageGenCallWsGenerating">>};
server(responses, <<"response.image_generation_call.in_progress">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseImageGenCallInWsProgress">>};
server(responses, <<"response.image_generation_call.partial_image">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseImageGenCallPartialWsImage">>};
server(responses, <<"response.in_progress">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseInWsProgress">>};
server(responses, <<"response.incomplete">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseWsIncomplete">>};
server(responses, <<"response.mcp_call.completed">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseMcpCallWsCompleted">>};
server(responses, <<"response.mcp_call.failed">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseMcpCallWsFailed">>};
server(responses, <<"response.mcp_call.in_progress">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseMcpCallInWsProgress">>};
server(responses, <<"response.mcp_call_arguments.delta">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseMcpCallArgumentsWsDelta">>};
server(responses, <<"response.mcp_call_arguments.done">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseMcpCallArgumentsWsDone">>};
server(responses, <<"response.mcp_list_tools.completed">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseMcpListToolsWsCompleted">>};
server(responses, <<"response.mcp_list_tools.failed">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseMcpListToolsWsFailed">>};
server(responses, <<"response.mcp_list_tools.in_progress">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseMcpListToolsInWsProgress">>};
server(responses, <<"response.output_item.added">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseOutputItemWsAdded">>};
server(responses, <<"response.output_item.done">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseOutputItemWsDone">>};
server(responses, <<"response.output_text.annotation.added">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseOutputTextAnnotationWsAdded">>};
server(responses, <<"response.output_text.delta">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseTextWsDelta">>};
server(responses, <<"response.output_text.done">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseTextWsDone">>};
server(responses, <<"response.queued">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseWsQueued">>};
server(responses, <<"response.reasoning_summary_part.added">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseReasoningSummaryPartWsAdded">>};
server(responses, <<"response.reasoning_summary_part.done">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseReasoningSummaryPartWsDone">>};
server(responses, <<"response.reasoning_summary_text.delta">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseReasoningSummaryTextWsDelta">>};
server(responses, <<"response.reasoning_summary_text.done">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseReasoningSummaryTextWsDone">>};
server(responses, <<"response.reasoning_text.delta">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseReasoningTextWsDelta">>};
server(responses, <<"response.reasoning_text.done">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseReasoningTextWsDone">>};
server(responses, <<"response.refusal.delta">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseRefusalWsDelta">>};
server(responses, <<"response.refusal.done">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseRefusalWsDone">>};
server(responses, <<"response.shell_call_command.added">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseShellCallCommandWsAdded">>};
server(responses, <<"response.shell_call_command.delta">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseShellCallCommandWsDelta">>};
server(responses, <<"response.shell_call_command.done">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseShellCallCommandWsDone">>};
server(responses, <<"response.shell_call_output_content.delta">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseShellCallOutputContentWsDelta">>};
server(responses, <<"response.shell_call_output_content.done">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseShellCallOutputContentWsDone">>};
server(responses, <<"response.steer.accepted">>) ->
    {chat,
        <<"websocket:types.responses.response_steer_accepted_event:ResponseSteerAcceptedEvent">>};
server(responses, <<"response.steer.failed">>) ->
    {chat, <<"websocket:types.responses.response_steer_failed_event:ResponseSteerFailedEvent">>};
server(responses, <<"response.steer.pending">>) ->
    {chat, <<"websocket:types.responses.response_steer_pending_event:ResponseSteerPendingEvent">>};
server(responses, <<"response.web_search_call.completed">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseWebSearchCallWsCompleted">>};
server(responses, <<"response.web_search_call.in_progress">>) ->
    {chat,
        <<"websocket:types.responses.responses_server_event:ResponseWebSearchCallInWsProgress">>};
server(responses, <<"response.web_search_call.searching">>) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseWebSearchCallWsSearching">>};
server(beta_responses, <<"error">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsError">>};
server(beta_responses, <<"response.audio.delta">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseAudioWsDelta">>};
server(beta_responses, <<"response.audio.done">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseAudioWsDone">>};
server(beta_responses, <<"response.audio.transcript.delta">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseAudioTranscriptWsDelta">>};
server(beta_responses, <<"response.audio.transcript.done">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseAudioTranscriptWsDone">>};
server(beta_responses, <<"response.code_interpreter_call.completed">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseCodeInterpreterCallWsCompleted">>};
server(beta_responses, <<"response.code_interpreter_call.in_progress">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseCodeInterpreterCallInWsProgress">>};
server(beta_responses, <<"response.code_interpreter_call.interpreting">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseCodeInterpreterCallWsInterpreting">>};
server(beta_responses, <<"response.code_interpreter_call_code.delta">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseCodeInterpreterCallCodeWsDelta">>};
server(beta_responses, <<"response.code_interpreter_call_code.done">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseCodeInterpreterCallCodeWsDone">>};
server(beta_responses, <<"response.compaction.compacting">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseCompactionWsCompacting">>};
server(beta_responses, <<"response.completed">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsCompleted">>};
server(beta_responses, <<"response.content_part.added">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseContentPartWsAdded">>};
server(beta_responses, <<"response.content_part.done">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseContentPartWsDone">>};
server(beta_responses, <<"response.created">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsCreated">>};
server(beta_responses, <<"response.custom_tool_call_input.delta">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseCustomToolCallInputWsDelta">>};
server(beta_responses, <<"response.custom_tool_call_input.done">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseCustomToolCallInputWsDone">>};
server(beta_responses, <<"response.failed">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsFailed">>};
server(beta_responses, <<"response.file_search_call.completed">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseFileSearchCallWsCompleted">>};
server(beta_responses, <<"response.file_search_call.in_progress">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseFileSearchCallInWsProgress">>};
server(beta_responses, <<"response.file_search_call.searching">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseFileSearchCallWsSearching">>};
server(beta_responses, <<"response.function_call_arguments.delta">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseFunctionCallArgumentsWsDelta">>};
server(beta_responses, <<"response.function_call_arguments.done">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseFunctionCallArgumentsWsDone">>};
server(beta_responses, <<"response.image_generation_call.completed">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseImageGenCallWsCompleted">>};
server(beta_responses, <<"response.image_generation_call.generating">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseImageGenCallWsGenerating">>};
server(beta_responses, <<"response.image_generation_call.in_progress">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseImageGenCallInWsProgress">>};
server(beta_responses, <<"response.image_generation_call.partial_image">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseImageGenCallPartialWsImage">>};
server(beta_responses, <<"response.in_progress">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseInWsProgress">>};
server(beta_responses, <<"response.incomplete">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsIncomplete">>};
server(beta_responses, <<"response.inject.created">>) ->
    {chat,
        <<"websocket:types.beta.beta_response_inject_created_event:BetaResponseInjectCreatedEvent">>};
server(beta_responses, <<"response.inject.failed">>) ->
    {chat,
        <<"websocket:types.beta.beta_response_inject_failed_event:BetaResponseInjectFailedEvent">>};
server(beta_responses, <<"response.mcp_call.completed">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpCallWsCompleted">>};
server(beta_responses, <<"response.mcp_call.failed">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpCallWsFailed">>};
server(beta_responses, <<"response.mcp_call.in_progress">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpCallInWsProgress">>};
server(beta_responses, <<"response.mcp_call_arguments.delta">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpCallArgumentsWsDelta">>};
server(beta_responses, <<"response.mcp_call_arguments.done">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpCallArgumentsWsDone">>};
server(beta_responses, <<"response.mcp_list_tools.completed">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpListToolsWsCompleted">>};
server(beta_responses, <<"response.mcp_list_tools.failed">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpListToolsWsFailed">>};
server(beta_responses, <<"response.mcp_list_tools.in_progress">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpListToolsInWsProgress">>};
server(beta_responses, <<"response.output_item.added">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseOutputItemWsAdded">>};
server(beta_responses, <<"response.output_item.done">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseOutputItemWsDone">>};
server(beta_responses, <<"response.output_text.annotation.added">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseOutputTextAnnotationWsAdded">>};
server(beta_responses, <<"response.output_text.delta">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseTextWsDelta">>};
server(beta_responses, <<"response.output_text.done">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseTextWsDone">>};
server(beta_responses, <<"response.queued">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsQueued">>};
server(beta_responses, <<"response.reasoning_summary_part.added">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningSummaryPartWsAdded">>};
server(beta_responses, <<"response.reasoning_summary_part.done">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningSummaryPartWsDone">>};
server(beta_responses, <<"response.reasoning_summary_text.delta">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningSummaryTextWsDelta">>};
server(beta_responses, <<"response.reasoning_summary_text.done">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningSummaryTextWsDone">>};
server(beta_responses, <<"response.reasoning_text.delta">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningTextWsDelta">>};
server(beta_responses, <<"response.reasoning_text.done">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningTextWsDone">>};
server(beta_responses, <<"response.refusal.delta">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseRefusalWsDelta">>};
server(beta_responses, <<"response.refusal.done">>) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseRefusalWsDone">>};
server(beta_responses, <<"response.shell_call_command.added">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseShellCallCommandWsAdded">>};
server(beta_responses, <<"response.shell_call_command.delta">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseShellCallCommandWsDelta">>};
server(beta_responses, <<"response.shell_call_command.done">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseShellCallCommandWsDone">>};
server(beta_responses, <<"response.shell_call_output_content.delta">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseShellCallOutputContentWsDelta">>};
server(beta_responses, <<"response.shell_call_output_content.done">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseShellCallOutputContentWsDone">>};
server(beta_responses, <<"response.steer.accepted">>) ->
    {chat,
        <<"websocket:types.beta.beta_response_steer_accepted_event:BetaResponseSteerAcceptedEvent">>};
server(beta_responses, <<"response.steer.failed">>) ->
    {chat,
        <<"websocket:types.beta.beta_response_steer_failed_event:BetaResponseSteerFailedEvent">>};
server(beta_responses, <<"response.steer.pending">>) ->
    {chat,
        <<"websocket:types.beta.beta_response_steer_pending_event:BetaResponseSteerPendingEvent">>};
server(beta_responses, <<"response.web_search_call.completed">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseWebSearchCallWsCompleted">>};
server(beta_responses, <<"response.web_search_call.in_progress">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseWebSearchCallInWsProgress">>};
server(beta_responses, <<"response.web_search_call.searching">>) ->
    {chat,
        <<"websocket:types.beta.beta_responses_server_event:BetaResponseWebSearchCallWsSearching">>};
server(translations, <<"error">>) ->
    {chat, <<"resource:types.realtime.realtime_error_event:RealtimeErrorEvent">>};
server(translations, <<"session.closed">>) ->
    {chat,
        <<"resource:types.realtime.realtime_translation_session_closed_event:RealtimeTranslationSessionClosedEvent">>};
server(translations, <<"session.created">>) ->
    {chat,
        <<"resource:types.realtime.realtime_translation_session_created_event:RealtimeTranslationSessionCreatedEvent">>};
server(translations, <<"session.input_transcript.delta">>) ->
    {chat,
        <<"resource:types.realtime.realtime_translation_input_transcript_delta_event:RealtimeTranslationInputTranscriptDeltaEvent">>};
server(translations, <<"session.output_audio.delta">>) ->
    {chat,
        <<"resource:types.realtime.realtime_translation_output_audio_delta_event:RealtimeTranslationOutputAudioDeltaEvent">>};
server(translations, <<"session.output_transcript.delta">>) ->
    {chat,
        <<"resource:types.realtime.realtime_translation_output_transcript_delta_event:RealtimeTranslationOutputTranscriptDeltaEvent">>};
server(translations, <<"session.updated">>) ->
    {chat,
        <<"resource:types.realtime.realtime_translation_session_updated_event:RealtimeTranslationSessionUpdatedEvent">>};
server(live, <<"decision.event">>) ->
    {chat, <<"resource:types.live.decision_event:DecisionEvent">>};
server(live, <<"decision.item.created">>) ->
    {chat, <<"resource:types.live.decision_item_created_event:DecisionItemCreatedEvent">>};
server(live, <<"decision.item.deleted">>) ->
    {chat, <<"resource:types.live.decision_item_deleted_event:DecisionItemDeletedEvent">>};
server(live, <<"error">>) ->
    {chat, <<"resource:types.live.error_event:ErrorEvent">>};
server(live, <<"info">>) ->
    {chat, <<"resource:types.live.info_event:InfoEvent">>};
server(live, <<"response.event">>) ->
    {chat, <<"resource:types.live.response_event:ResponseEvent">>};
server(live, <<"session.closed">>) ->
    {chat, <<"resource:types.live.session_closed_event:SessionClosedEvent">>};
server(live, <<"session.commentary.appended">>) ->
    {chat, <<"resource:types.live.commentary_appended_event:CommentaryAppendedEvent">>};
server(live, <<"session.delegation.created">>) ->
    {chat, <<"resource:types.live.delegation_created_event:DelegationCreatedEvent">>};
server(live, <<"session.input_audio.append">>) ->
    {chat, <<"resource:types.live.server_event:SessionInputAudioAppend">>};
server(live, <<"session.input_audio.muted">>) ->
    {chat, <<"resource:types.live.input_audio_muted_event:InputAudioMutedEvent">>};
server(live, <<"session.input_audio.unmuted">>) ->
    {chat, <<"resource:types.live.input_audio_unmuted_event:InputAudioUnmutedEvent">>};
server(live, <<"session.input_transcript.delta">>) ->
    {chat, <<"resource:types.live.input_transcript_delta_event:InputTranscriptDeltaEvent">>};
server(live, <<"session.instructions.appended">>) ->
    {chat, <<"resource:types.live.instructions_appended_event:InstructionsAppendedEvent">>};
server(live, <<"session.output_audio.delta">>) ->
    {chat, <<"resource:types.live.output_audio_delta_event:OutputAudioDeltaEvent">>};
server(live, <<"session.output_audio.fixture.played">>) ->
    {chat,
        <<"resource:types.live.output_audio_fixture_played_event:OutputAudioFixturePlayedEvent">>};
server(live, <<"session.output_audio.fixture.playing">>) ->
    {chat,
        <<"resource:types.live.output_audio_fixture_playing_event:OutputAudioFixturePlayingEvent">>};
server(live, <<"session.output_transcript.delta">>) ->
    {chat, <<"resource:types.live.output_transcript_delta_event:OutputTranscriptDeltaEvent">>};
server(live, <<"session.started">>) ->
    {chat, <<"resource:types.live.session_started_event:SessionStartedEvent">>};
server(live, <<"session.thinking.appended">>) ->
    {chat, <<"resource:types.live.thinking_appended_event:ThinkingAppendedEvent">>};
server(live, <<"session.updated">>) ->
    {chat, <<"resource:types.live.session_updated_event:SessionUpdatedEvent">>};
server(live, <<"session.usage.updated">>) ->
    {chat, <<"resource:types.live.session_usage_updated_event:SessionUsageUpdatedEvent">>};
server(live, <<"transport.answered">>) ->
    {chat, <<"resource:types.live.server_event:TransportAnswered">>};
server(live, <<"transport.dtmf.received">>) ->
    {chat, <<"resource:types.live.server_event:TransportDtmfReceived">>};
server(live, <<"transport.dtmf.send">>) ->
    {chat, <<"resource:types.live.server_event:TransportDtmfSend">>};
server(live, <<"transport.dtmf.sent">>) ->
    {chat, <<"resource:types.live.server_event:TransportDtmfSent">>};
server(live, <<"transport.failed">>) ->
    {chat, <<"resource:types.live.server_event:TransportFailed">>};
server(live, <<"transport.ringing">>) ->
    {chat, <<"resource:types.live.server_event:TransportRinging">>};
server(live_forks, <<"decision.event">>) ->
    {chat, <<"resource:types.live.decision_event:DecisionEvent">>};
server(live_forks, <<"decision.item.created">>) ->
    {chat, <<"resource:types.live.decision_item_created_event:DecisionItemCreatedEvent">>};
server(live_forks, <<"decision.item.deleted">>) ->
    {chat, <<"resource:types.live.decision_item_deleted_event:DecisionItemDeletedEvent">>};
server(live_forks, <<"error">>) ->
    {chat, <<"resource:types.live.error_event:ErrorEvent">>};
server(live_forks, <<"info">>) ->
    {chat, <<"resource:types.live.info_event:InfoEvent">>};
server(live_forks, <<"response.event">>) ->
    {chat, <<"resource:types.live.response_event:ResponseEvent">>};
server(live_forks, <<"session.closed">>) ->
    {chat, <<"resource:types.live.session_closed_event:SessionClosedEvent">>};
server(live_forks, <<"session.commentary.appended">>) ->
    {chat, <<"resource:types.live.commentary_appended_event:CommentaryAppendedEvent">>};
server(live_forks, <<"session.delegation.created">>) ->
    {chat, <<"resource:types.live.delegation_created_event:DelegationCreatedEvent">>};
server(live_forks, <<"session.input_audio.append">>) ->
    {chat, <<"resource:types.live.fork_server_event:SessionInputAudioAppend">>};
server(live_forks, <<"session.input_audio.muted">>) ->
    {chat, <<"resource:types.live.input_audio_muted_event:InputAudioMutedEvent">>};
server(live_forks, <<"session.input_audio.unmuted">>) ->
    {chat, <<"resource:types.live.input_audio_unmuted_event:InputAudioUnmutedEvent">>};
server(live_forks, <<"session.input_transcript.delta">>) ->
    {chat, <<"resource:types.live.input_transcript_delta_event:InputTranscriptDeltaEvent">>};
server(live_forks, <<"session.instructions.appended">>) ->
    {chat, <<"resource:types.live.instructions_appended_event:InstructionsAppendedEvent">>};
server(live_forks, <<"session.output_audio.delta">>) ->
    {chat, <<"resource:types.live.output_audio_delta_event:OutputAudioDeltaEvent">>};
server(live_forks, <<"session.output_audio.fixture.played">>) ->
    {chat,
        <<"resource:types.live.output_audio_fixture_played_event:OutputAudioFixturePlayedEvent">>};
server(live_forks, <<"session.output_audio.fixture.playing">>) ->
    {chat,
        <<"resource:types.live.output_audio_fixture_playing_event:OutputAudioFixturePlayingEvent">>};
server(live_forks, <<"session.output_transcript.delta">>) ->
    {chat, <<"resource:types.live.output_transcript_delta_event:OutputTranscriptDeltaEvent">>};
server(live_forks, <<"session.started">>) ->
    {chat, <<"resource:types.live.session_started_event:SessionStartedEvent">>};
server(live_forks, <<"session.thinking.appended">>) ->
    {chat, <<"resource:types.live.thinking_appended_event:ThinkingAppendedEvent">>};
server(live_forks, <<"session.updated">>) ->
    {chat, <<"resource:types.live.session_updated_event:SessionUpdatedEvent">>};
server(live_forks, <<"session.usage.updated">>) ->
    {chat, <<"resource:types.live.session_usage_updated_event:SessionUsageUpdatedEvent">>};
server(live_forks, <<"transport.answered">>) ->
    {chat, <<"resource:types.live.fork_server_event:TransportAnswered">>};
server(live_forks, <<"transport.dtmf.received">>) ->
    {chat, <<"resource:types.live.fork_server_event:TransportDtmfReceived">>};
server(live_forks, <<"transport.dtmf.send">>) ->
    {chat, <<"resource:types.live.fork_server_event:TransportDtmfSend">>};
server(live_forks, <<"transport.dtmf.sent">>) ->
    {chat, <<"resource:types.live.fork_server_event:TransportDtmfSent">>};
server(live_forks, <<"transport.failed">>) ->
    {chat, <<"resource:types.live.fork_server_event:TransportFailed">>};
server(live_forks, <<"transport.ringing">>) ->
    {chat, <<"resource:types.live.fork_server_event:TransportRinging">>};
server(live_sideband, <<"decision.event">>) ->
    {chat, <<"resource:types.live.decision_event:DecisionEvent">>};
server(live_sideband, <<"decision.item.created">>) ->
    {chat, <<"resource:types.live.decision_item_created_event:DecisionItemCreatedEvent">>};
server(live_sideband, <<"decision.item.deleted">>) ->
    {chat, <<"resource:types.live.decision_item_deleted_event:DecisionItemDeletedEvent">>};
server(live_sideband, <<"error">>) ->
    {chat, <<"resource:types.live.error_event:ErrorEvent">>};
server(live_sideband, <<"info">>) ->
    {chat, <<"resource:types.live.info_event:InfoEvent">>};
server(live_sideband, <<"response.event">>) ->
    {chat, <<"resource:types.live.response_event:ResponseEvent">>};
server(live_sideband, <<"session.closed">>) ->
    {chat, <<"resource:types.live.session_closed_event:SessionClosedEvent">>};
server(live_sideband, <<"session.commentary.appended">>) ->
    {chat, <<"resource:types.live.commentary_appended_event:CommentaryAppendedEvent">>};
server(live_sideband, <<"session.delegation.created">>) ->
    {chat, <<"resource:types.live.delegation_created_event:DelegationCreatedEvent">>};
server(live_sideband, <<"session.input_audio.append">>) ->
    {chat, <<"resource:types.live.connect_server_event:SessionInputAudioAppend">>};
server(live_sideband, <<"session.input_audio.muted">>) ->
    {chat, <<"resource:types.live.input_audio_muted_event:InputAudioMutedEvent">>};
server(live_sideband, <<"session.input_audio.unmuted">>) ->
    {chat, <<"resource:types.live.input_audio_unmuted_event:InputAudioUnmutedEvent">>};
server(live_sideband, <<"session.input_transcript.delta">>) ->
    {chat, <<"resource:types.live.input_transcript_delta_event:InputTranscriptDeltaEvent">>};
server(live_sideband, <<"session.instructions.appended">>) ->
    {chat, <<"resource:types.live.instructions_appended_event:InstructionsAppendedEvent">>};
server(live_sideband, <<"session.output_audio.delta">>) ->
    {chat, <<"resource:types.live.output_audio_delta_event:OutputAudioDeltaEvent">>};
server(live_sideband, <<"session.output_audio.fixture.played">>) ->
    {chat,
        <<"resource:types.live.output_audio_fixture_played_event:OutputAudioFixturePlayedEvent">>};
server(live_sideband, <<"session.output_audio.fixture.playing">>) ->
    {chat,
        <<"resource:types.live.output_audio_fixture_playing_event:OutputAudioFixturePlayingEvent">>};
server(live_sideband, <<"session.output_transcript.delta">>) ->
    {chat, <<"resource:types.live.output_transcript_delta_event:OutputTranscriptDeltaEvent">>};
server(live_sideband, <<"session.started">>) ->
    {chat, <<"resource:types.live.session_started_event:SessionStartedEvent">>};
server(live_sideband, <<"session.thinking.appended">>) ->
    {chat, <<"resource:types.live.thinking_appended_event:ThinkingAppendedEvent">>};
server(live_sideband, <<"session.updated">>) ->
    {chat, <<"resource:types.live.session_updated_event:SessionUpdatedEvent">>};
server(live_sideband, <<"session.usage.updated">>) ->
    {chat, <<"resource:types.live.session_usage_updated_event:SessionUsageUpdatedEvent">>};
server(live_sideband, <<"transport.answered">>) ->
    {chat, <<"resource:types.live.connect_server_event:TransportAnswered">>};
server(live_sideband, <<"transport.dtmf.received">>) ->
    {chat, <<"resource:types.live.connect_server_event:TransportDtmfReceived">>};
server(live_sideband, <<"transport.dtmf.send">>) ->
    {chat, <<"resource:types.live.connect_server_event:TransportDtmfSend">>};
server(live_sideband, <<"transport.dtmf.sent">>) ->
    {chat, <<"resource:types.live.connect_server_event:TransportDtmfSent">>};
server(live_sideband, <<"transport.failed">>) ->
    {chat, <<"resource:types.live.connect_server_event:TransportFailed">>};
server(live_sideband, <<"transport.ringing">>) ->
    {chat, <<"resource:types.live.connect_server_event:TransportRinging">>};
server(realtime, _) ->
    {chat, <<"resource:types.realtime.conversation_created_event:ConversationCreatedEvent">>};
server(responses, _) ->
    {chat, <<"websocket:types.responses.responses_server_event:ResponseAudioWsDelta">>};
server(beta_responses, _) ->
    {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseAudioWsDelta">>};
server(translations, _) ->
    {chat, <<"resource:types.realtime.realtime_error_event:RealtimeErrorEvent">>};
server(live, _) ->
    {chat, <<"resource:types.live.session_started_event:SessionStartedEvent">>};
server(live_forks, _) ->
    {chat, <<"resource:types.live.session_started_event:SessionStartedEvent">>};
server(live_sideband, _) ->
    {chat, <<"resource:types.live.session_started_event:SessionStartedEvent">>};
server(_, _) ->
    raw.

-doc "Resolve the outgoing event schema in the selected namespace.".
-spec client(namespace(), binary()) -> raw | {union, [binary()]}.
client(realtime, <<"conversation.item.create">>) ->
    {union, [
        <<"openai.types.realtime.conversation_item_create_event_param:ConversationItemCreateEventParam">>
    ]};
client(realtime, <<"conversation.item.delete">>) ->
    {union, [
        <<"openai.types.realtime.conversation_item_delete_event_param:ConversationItemDeleteEventParam">>
    ]};
client(realtime, <<"conversation.item.retrieve">>) ->
    {union, [
        <<"openai.types.realtime.conversation_item_retrieve_event_param:ConversationItemRetrieveEventParam">>
    ]};
client(realtime, <<"conversation.item.truncate">>) ->
    {union, [
        <<"openai.types.realtime.conversation_item_truncate_event_param:ConversationItemTruncateEventParam">>
    ]};
client(realtime, <<"input_audio_buffer.append">>) ->
    {union, [
        <<"openai.types.realtime.input_audio_buffer_append_event_param:InputAudioBufferAppendEventParam">>
    ]};
client(realtime, <<"input_audio_buffer.clear">>) ->
    {union, [
        <<"openai.types.realtime.input_audio_buffer_clear_event_param:InputAudioBufferClearEventParam">>
    ]};
client(realtime, <<"input_audio_buffer.commit">>) ->
    {union, [
        <<"openai.types.realtime.input_audio_buffer_commit_event_param:InputAudioBufferCommitEventParam">>
    ]};
client(realtime, <<"output_audio_buffer.clear">>) ->
    {union, [
        <<"openai.types.realtime.output_audio_buffer_clear_event_param:OutputAudioBufferClearEventParam">>
    ]};
client(realtime, <<"response.cancel">>) ->
    {union, [<<"openai.types.realtime.response_cancel_event_param:ResponseCancelEventParam">>]};
client(realtime, <<"response.create">>) ->
    {union, [<<"openai.types.realtime.response_create_event_param:ResponseCreateEventParam">>]};
client(realtime, <<"session.update">>) ->
    {union, [<<"openai.types.realtime.session_update_event_param:SessionUpdateEventParam">>]};
client(responses, <<"content_part_buffer.create">>) ->
    {union, [
        <<"openai.types.responses.response_content_part_buffer_create_event_param:ResponseContentPartBufferCreateEventParam">>
    ]};
client(responses, <<"content_part_buffer.append">>) ->
    {union, [
        <<"openai.types.responses.response_content_part_buffer_append_event_param:ResponseContentPartBufferAppendEventParam">>
    ]};
client(responses, <<"content_part_buffer.delete">>) ->
    {union, [
        <<"openai.types.responses.response_content_part_buffer_delete_event_param:ResponseContentPartBufferDeleteEventParam">>
    ]};
client(beta_responses, <<"content_part_buffer.create">>) ->
    client(responses, <<"content_part_buffer.create">>);
client(beta_responses, <<"content_part_buffer.append">>) ->
    client(responses, <<"content_part_buffer.append">>);
client(beta_responses, <<"content_part_buffer.delete">>) ->
    client(responses, <<"content_part_buffer.delete">>);
client(responses, <<"response.create">>) ->
    {union, [<<"openai.types.responses.responses_client_event_param:ResponseCreate">>]};
client(responses, <<"response.steer">>) ->
    {union, [<<"openai.types.responses.response_steer_event_param:ResponseSteerEventParam">>]};
client(beta_responses, <<"response.create">>) ->
    {union, [<<"openai.types.beta.beta_responses_client_event_param:ResponseCreate">>]};
client(beta_responses, <<"response.inject">>) ->
    {union, [<<"openai.types.beta.beta_response_inject_event_param:BetaResponseInjectEventParam">>]};
client(beta_responses, <<"response.steer">>) ->
    {union, [<<"openai.types.beta.beta_response_steer_event_param:BetaResponseSteerEventParam">>]};
client(translations, <<"session.close">>) ->
    {union, [
        <<"openai.types.realtime.realtime_translation_session_close_event_param:RealtimeTranslationSessionCloseEventParam">>
    ]};
client(translations, <<"session.input_audio_buffer.append">>) ->
    {union, [
        <<"openai.types.realtime.realtime_translation_input_audio_buffer_append_event_param:RealtimeTranslationInputAudioBufferAppendEventParam">>
    ]};
client(translations, <<"session.update">>) ->
    {union, [
        <<"openai.types.realtime.realtime_translation_session_update_event_param:RealtimeTranslationSessionUpdateEventParam">>
    ]};
client(live, <<"decision.create">>) ->
    {union, [<<"openai.types.live.decision_create_event_param:DecisionCreateEventParam">>]};
client(live, <<"decision.item.create">>) ->
    {union, [<<"openai.types.live.decision_item_create_event_param:DecisionItemCreateEventParam">>]};
client(live, <<"decision.item.delete">>) ->
    {union, [<<"openai.types.live.decision_item_delete_event_param:DecisionItemDeleteEventParam">>]};
client(live, <<"response.create">>) ->
    {union, [<<"openai.types.live.response_create_event_param:ResponseCreateEventParam">>]};
client(live, <<"response.item.create">>) ->
    {union, [<<"openai.types.live.response_item_create_event_param:ResponseItemCreateEventParam">>]};
client(live, <<"session.close">>) ->
    {union, [<<"openai.types.live.session_close_event_param:SessionCloseEventParam">>]};
client(live, <<"session.commentary.append">>) ->
    {union, [<<"openai.types.live.commentary_append_event_param:CommentaryAppendEventParam">>]};
client(live, <<"session.input_audio.append">>) ->
    {union, [<<"openai.types.live.input_audio_append_event_param:InputAudioAppendEventParam">>]};
client(live, <<"session.input_audio.mute">>) ->
    {union, [<<"openai.types.live.input_audio_mute_event_param:InputAudioMuteEventParam">>]};
client(live, <<"session.input_audio.unmute">>) ->
    {union, [<<"openai.types.live.input_audio_unmute_event_param:InputAudioUnmuteEventParam">>]};
client(live, <<"session.instructions.append">>) ->
    {union, [<<"openai.types.live.instructions_append_event_param:InstructionsAppendEventParam">>]};
client(live, <<"session.output_audio.fixture.play">>) ->
    {union, [
        <<"openai.types.live.output_audio_fixture_play_event_param:OutputAudioFixturePlayEventParam">>
    ]};
client(live, <<"session.start">>) ->
    {union, [<<"openai.types.live.session_start_event_param:SessionStartEventParam">>]};
client(live, <<"session.thinking.append">>) ->
    {union, [<<"openai.types.live.thinking_append_event_param:ThinkingAppendEventParam">>]};
client(live, <<"session.update">>) ->
    {union, [<<"openai.types.live.session_update_event_param:SessionUpdateEventParam">>]};
client(live_forks, <<"decision.create">>) ->
    {union, [<<"openai.types.live.decision_create_event_param:DecisionCreateEventParam">>]};
client(live_forks, <<"decision.item.create">>) ->
    {union, [<<"openai.types.live.decision_item_create_event_param:DecisionItemCreateEventParam">>]};
client(live_forks, <<"decision.item.delete">>) ->
    {union, [<<"openai.types.live.decision_item_delete_event_param:DecisionItemDeleteEventParam">>]};
client(live_forks, <<"response.create">>) ->
    {union, [<<"openai.types.live.response_create_event_param:ResponseCreateEventParam">>]};
client(live_forks, <<"response.item.create">>) ->
    {union, [<<"openai.types.live.response_item_create_event_param:ResponseItemCreateEventParam">>]};
client(live_forks, <<"session.close">>) ->
    {union, [<<"openai.types.live.session_close_event_param:SessionCloseEventParam">>]};
client(live_forks, <<"session.commentary.append">>) ->
    {union, [<<"openai.types.live.commentary_append_event_param:CommentaryAppendEventParam">>]};
client(live_forks, <<"session.input_audio.append">>) ->
    {union, [<<"openai.types.live.input_audio_append_event_param:InputAudioAppendEventParam">>]};
client(live_forks, <<"session.input_audio.mute">>) ->
    {union, [<<"openai.types.live.input_audio_mute_event_param:InputAudioMuteEventParam">>]};
client(live_forks, <<"session.input_audio.unmute">>) ->
    {union, [<<"openai.types.live.input_audio_unmute_event_param:InputAudioUnmuteEventParam">>]};
client(live_forks, <<"session.instructions.append">>) ->
    {union, [<<"openai.types.live.instructions_append_event_param:InstructionsAppendEventParam">>]};
client(live_forks, <<"session.output_audio.fixture.play">>) ->
    {union, [
        <<"openai.types.live.output_audio_fixture_play_event_param:OutputAudioFixturePlayEventParam">>
    ]};
client(live_forks, <<"session.start">>) ->
    {union, [<<"openai.types.live.fork_session_start_event_param:ForkSessionStartEventParam">>]};
client(live_forks, <<"session.thinking.append">>) ->
    {union, [<<"openai.types.live.thinking_append_event_param:ThinkingAppendEventParam">>]};
client(live_forks, <<"session.update">>) ->
    {union, [<<"openai.types.live.session_update_event_param:SessionUpdateEventParam">>]};
client(live_sideband, <<"decision.create">>) ->
    {union, [<<"openai.types.live.decision_create_event_param:DecisionCreateEventParam">>]};
client(live_sideband, <<"decision.item.create">>) ->
    {union, [<<"openai.types.live.decision_item_create_event_param:DecisionItemCreateEventParam">>]};
client(live_sideband, <<"decision.item.delete">>) ->
    {union, [<<"openai.types.live.decision_item_delete_event_param:DecisionItemDeleteEventParam">>]};
client(live_sideband, <<"response.create">>) ->
    {union, [<<"openai.types.live.response_create_event_param:ResponseCreateEventParam">>]};
client(live_sideband, <<"response.item.create">>) ->
    {union, [<<"openai.types.live.response_item_create_event_param:ResponseItemCreateEventParam">>]};
client(live_sideband, <<"session.close">>) ->
    {union, [<<"openai.types.live.session_close_event_param:SessionCloseEventParam">>]};
client(live_sideband, <<"session.commentary.append">>) ->
    {union, [<<"openai.types.live.commentary_append_event_param:CommentaryAppendEventParam">>]};
client(live_sideband, <<"session.input_audio.mute">>) ->
    {union, [<<"openai.types.live.input_audio_mute_event_param:InputAudioMuteEventParam">>]};
client(live_sideband, <<"session.input_audio.unmute">>) ->
    {union, [<<"openai.types.live.input_audio_unmute_event_param:InputAudioUnmuteEventParam">>]};
client(live_sideband, <<"session.instructions.append">>) ->
    {union, [<<"openai.types.live.instructions_append_event_param:InstructionsAppendEventParam">>]};
client(live_sideband, <<"session.output_audio.fixture.play">>) ->
    {union, [
        <<"openai.types.live.output_audio_fixture_play_event_param:OutputAudioFixturePlayEventParam">>
    ]};
client(live_sideband, <<"session.thinking.append">>) ->
    {union, [<<"openai.types.live.thinking_append_event_param:ThinkingAppendEventParam">>]};
client(live_sideband, <<"session.update">>) ->
    {union, [<<"openai.types.live.session_update_event_param:SessionUpdateEventParam">>]};
client(live_sideband, <<"transport.dtmf.send">>) ->
    {union, [<<"openai.types.live.connect_client_event_param:TransportDtmfSend">>]};
client(_, _) ->
    raw.

%% Preserve the finite field/shape contract when extending the shared model
%% projector; arbitrary tuples would erase its JSON-key/value guarantees.
-type model_shape() ::
    raw
    | {chat, binary()}
    | {list, model_shape()}
    | {json_object, model_shape()}
    | {json_union, [model_shape()]}.

-type model_field() :: {
    binary(),
    binary(),
    required
    | null
    | {default, binary() | number() | boolean()},
    model_shape()
}.

-doc "Return the declared fields for an event schema.".
-spec fields(binary()) -> [model_field()].
fields(
    <<"websocket:types.beta.beta_response_inject_created_event:BetaResponseInjectCreatedEvent">>
) ->
    [
        {<<"response_id">>, <<"response_id">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_response_inject_failed_event:BetaResponseInjectFailedEvent">>) ->
    [
        {<<"error">>, <<"error">>, required,
            {chat, <<"websocket:types.beta.beta_response_inject_failed_event:Error">>}},
        {<<"input">>, <<"input">>, required,
            {list,
                {json_union, [
                    {chat, <<"resource:types.beta.beta_easy_input_message:BetaEasyInputMessage">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:Message">>},
                    {chat,
                        <<"resource:types.beta.beta_response_output_message:BetaResponseOutputMessage">>},
                    {chat,
                        <<"resource:types.beta.beta_response_file_search_tool_call:BetaResponseFileSearchToolCall">>},
                    {chat,
                        <<"resource:types.beta.beta_response_computer_tool_call:BetaResponseComputerToolCall">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:ComputerCallOutput">>},
                    {chat,
                        <<"resource:types.beta.beta_response_function_web_search:BetaResponseFunctionWebSearch">>},
                    {chat,
                        <<"resource:types.beta.beta_response_function_tool_call:BetaResponseFunctionToolCall">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:FunctionCallOutput">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:AgentMessage">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:MultiAgentCall">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:MultiAgentCallOutput">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:ToolSearchCall">>},
                    {chat,
                        <<"resource:types.beta.beta_response_tool_search_output_item_param:BetaResponseToolSearchOutputItemParam">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:AdditionalTools">>},
                    {chat,
                        <<"resource:types.beta.beta_response_configuration_update_item_param:BetaResponseConfigurationUpdateItemParam">>},
                    {chat,
                        <<"resource:types.beta.beta_response_reasoning_item:BetaResponseReasoningItem">>},
                    {chat,
                        <<"resource:types.beta.beta_response_compaction_item_param:BetaResponseCompactionItemParam">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:ImageGenerationCall">>},
                    {chat,
                        <<"resource:types.beta.beta_response_code_interpreter_tool_call:BetaResponseCodeInterpreterToolCall">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:LocalShellCall">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:LocalShellCallOutput">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:ShellCall">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:ShellCallOutput">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:ApplyPatchCall">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:ApplyPatchCallOutput">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:McpListTools">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:McpApprovalRequest">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:McpApprovalResponse">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:McpCall">>},
                    {chat,
                        <<"resource:types.beta.beta_response_custom_tool_call_output:BetaResponseCustomToolCallOutput">>},
                    {chat,
                        <<"resource:types.beta.beta_response_custom_tool_call:BetaResponseCustomToolCall">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:CompactionTrigger">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:ItemReference">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:Program">>},
                    {chat, <<"resource:types.beta.beta_response_input_item:ProgramOutput">>}
                ]}}},
        {<<"response_id">>, <<"response_id">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_response_inject_failed_event:Error">>) ->
    [{<<"code">>, <<"code">>, required, raw}, {<<"message">>, <<"message">>, required, raw}];
fields(<<"websocket:types.beta.beta_response_input_file_content:BetaResponseInputFileContent">>) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"detail">>, <<"detail">>, null, raw},
        {<<"file_data">>, <<"file_data">>, null, raw},
        {<<"file_id">>, <<"file_id">>, null, raw},
        {<<"file_url">>, <<"file_url">>, null, raw},
        {<<"filename">>, <<"filename">>, null, raw},
        {<<"prompt_cache_breakpoint">>, <<"prompt_cache_breakpoint">>, null,
            {chat,
                <<"websocket:types.beta.beta_response_input_file_content:PromptCacheBreakpoint">>}}
    ];
fields(<<"websocket:types.beta.beta_response_input_file_content:PromptCacheBreakpoint">>) ->
    [{<<"mode">>, <<"mode">>, required, raw}, {<<"ttl">>, <<"ttl">>, null, raw}];
fields(<<"websocket:types.beta.beta_response_input_image_content:BetaResponseInputImageContent">>) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"detail">>, <<"detail">>, null, raw},
        {<<"file_id">>, <<"file_id">>, null, raw},
        {<<"image_url">>, <<"image_url">>, null, raw},
        {<<"prompt_cache_breakpoint">>, <<"prompt_cache_breakpoint">>, null,
            {chat,
                <<"websocket:types.beta.beta_response_input_image_content:PromptCacheBreakpoint">>}}
    ];
fields(<<"websocket:types.beta.beta_response_input_image_content:PromptCacheBreakpoint">>) ->
    [{<<"mode">>, <<"mode">>, required, raw}, {<<"ttl">>, <<"ttl">>, null, raw}];
fields(<<"websocket:types.beta.beta_response_input_text_content:BetaResponseInputTextContent">>) ->
    [
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"prompt_cache_breakpoint">>, <<"prompt_cache_breakpoint">>, null,
            {chat,
                <<"websocket:types.beta.beta_response_input_text_content:PromptCacheBreakpoint">>}}
    ];
fields(<<"websocket:types.beta.beta_response_input_text_content:PromptCacheBreakpoint">>) ->
    [{<<"mode">>, <<"mode">>, required, raw}, {<<"ttl">>, <<"ttl">>, null, raw}];
fields(
    <<"websocket:types.beta.beta_response_steer_accepted_event:BetaResponseSteerAcceptedEvent">>
) ->
    [
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"steer">>, <<"steer">>, required,
            {chat, <<"websocket:types.beta.beta_response_steer_accepted_event:Steer">>}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_response_steer_accepted_event:Steer">>) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"previous_response_id">>, <<"previous_response_id">>, required, raw}
    ];
fields(<<"websocket:types.beta.beta_response_steer_failed_event:BetaResponseSteerFailedEvent">>) ->
    [
        {<<"error">>, <<"error">>, required,
            {chat, <<"websocket:types.beta.beta_response_steer_failed_event:Error">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"steer">>, <<"steer">>, required,
            {chat, <<"websocket:types.beta.beta_response_steer_failed_event:Steer">>}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_response_steer_failed_event:Error">>) ->
    [
        {<<"code">>, <<"code">>, required, {json_union, [raw]}},
        {<<"message">>, <<"message">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(<<"websocket:types.beta.beta_response_steer_failed_event:Steer">>) ->
    [
        {<<"input">>, <<"input">>, required,
            {json_union, [
                raw,
                {list,
                    {json_union, [
                        {chat,
                            <<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListMessage">>},
                        {chat,
                            <<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListFunctionCallOutput">>}
                    ]}}
            ]}},
        {<<"previous_response_id">>, <<"previous_response_id">>, required, raw},
        {<<"id">>, <<"id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListFunctionCallOutput">>
) ->
    [
        {<<"output">>, <<"output">>, required,
            {json_union, [
                raw,
                {list,
                    {json_union, [
                        {chat,
                            <<"websocket:types.beta.beta_response_input_text_content:BetaResponseInputTextContent">>},
                        {chat,
                            <<"websocket:types.beta.beta_response_input_image_content:BetaResponseInputImageContent">>},
                        {chat,
                            <<"websocket:types.beta.beta_response_input_file_content:BetaResponseInputFileContent">>}
                    ]}}
            ]}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"id">>, <<"id">>, null, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListFunctionCallOutputAgent">>}},
        {<<"call_id">>, <<"call_id">>, null, raw},
        {<<"caller">>, <<"caller">>, null,
            {json_union, [
                {chat,
                    <<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListFunctionCallOutputCallerDirect">>},
                {chat,
                    <<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListFunctionCallOutputCallerProgram">>},
                raw
            ]}},
        {<<"name">>, <<"name">>, null, raw},
        {<<"namespace">>, <<"namespace">>, null, raw},
        {<<"status">>, <<"status">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListFunctionCallOutputAgent">>
) ->
    [{<<"agent_name">>, <<"agent_name">>, required, raw}];
fields(
    <<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListFunctionCallOutputCallerDirect">>
) ->
    [{<<"type">>, <<"type">>, required, raw}];
fields(
    <<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListFunctionCallOutputCallerProgram">>
) ->
    [{<<"caller_id">>, <<"caller_id">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListMessage">>) ->
    [
        {<<"content">>, <<"content">>, required,
            {json_union, [
                {list,
                    {json_union, [
                        {chat,
                            <<"websocket:types.beta.beta_response_input_text_content:BetaResponseInputTextContent">>},
                        {chat,
                            <<"websocket:types.beta.beta_response_input_image_content:BetaResponseInputImageContent">>},
                        {chat,
                            <<"websocket:types.beta.beta_response_input_file_content:BetaResponseInputFileContent">>}
                    ]}},
                raw
            ]}},
        {<<"role">>, <<"role">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"id">>, <<"id">>, null, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListMessageAgent">>}},
        {<<"status">>, <<"status">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_response_steer_input:ResponseSteerInputItemListMessageAgent">>) ->
    [{<<"agent_name">>, <<"agent_name">>, required, raw}];
fields(<<"websocket:types.beta.beta_response_steer_pending_event:BetaResponseSteerPendingEvent">>) ->
    [
        {<<"reason">>, <<"reason">>, required, {json_union, [raw]}},
        {<<"required_input">>, <<"required_input">>, required,
            {list,
                {json_union, [
                    {chat,
                        <<"websocket:types.beta.beta_response_steer_required_input:FunctionCallOutput">>},
                    {chat,
                        <<"websocket:types.beta.beta_response_steer_required_input:CustomToolCallOutput">>},
                    {chat,
                        <<"websocket:types.beta.beta_response_steer_required_input:ComputerCallOutput">>},
                    {chat,
                        <<"websocket:types.beta.beta_response_steer_required_input:ShellCallOutput">>},
                    {chat,
                        <<"websocket:types.beta.beta_response_steer_required_input:ApplyPatchCallOutput">>},
                    {chat,
                        <<"websocket:types.beta.beta_response_steer_required_input:ToolSearchOutput">>},
                    {chat,
                        <<"websocket:types.beta.beta_response_steer_required_input:McpApprovalResponse">>}
                ]}}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"steer">>, <<"steer">>, required,
            {chat, <<"websocket:types.beta.beta_response_steer_pending_event:Steer">>}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_response_steer_pending_event:Steer">>) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"previous_response_id">>, <<"previous_response_id">>, required, raw}
    ];
fields(<<"websocket:types.beta.beta_response_steer_required_input:ApplyPatchCallOutput">>) ->
    [{<<"call_id">>, <<"call_id">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.beta.beta_response_steer_required_input:ComputerCallOutput">>) ->
    [{<<"call_id">>, <<"call_id">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.beta.beta_response_steer_required_input:CustomToolCallOutput">>) ->
    [{<<"call_id">>, <<"call_id">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.beta.beta_response_steer_required_input:FunctionCallOutput">>) ->
    [
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(<<"websocket:types.beta.beta_response_steer_required_input:McpApprovalResponse">>) ->
    [
        {<<"approval_request_id">>, <<"approval_request_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(<<"websocket:types.beta.beta_response_steer_required_input:ShellCallOutput">>) ->
    [{<<"call_id">>, <<"call_id">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.beta.beta_response_steer_required_input:ToolSearchOutput">>) ->
    [
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"execution">>, <<"execution">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseAudioTranscriptWsDelta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_audio_transcript_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseAudioTranscriptWsDone">>) ->
    [
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_audio_transcript_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseAudioWsDelta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_audio_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseAudioWsDone">>) ->
    [
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_audio_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseCodeInterpreterCallCodeWsDelta">>
) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_code_interpreter_call_code_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseCodeInterpreterCallCodeWsDone">>
) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_code_interpreter_call_code_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseCodeInterpreterCallInWsProgress">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_code_interpreter_call_in_progress_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseCodeInterpreterCallWsCompleted">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_code_interpreter_call_completed_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseCodeInterpreterCallWsInterpreting">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_code_interpreter_call_interpreting_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseCompactionWsCompacting">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_compaction_compacting_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseContentPartWsAdded">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required,
            {json_union, [
                {chat, <<"resource:types.beta.beta_response_output_text:BetaResponseOutputText">>},
                {chat,
                    <<"resource:types.beta.beta_response_output_refusal:BetaResponseOutputRefusal">>},
                {chat,
                    <<"resource:types.beta.beta_response_content_part_added_event:PartReasoningText">>}
            ]}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_content_part_added_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseContentPartWsDone">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required,
            {json_union, [
                {chat, <<"resource:types.beta.beta_response_output_text:BetaResponseOutputText">>},
                {chat,
                    <<"resource:types.beta.beta_response_output_refusal:BetaResponseOutputRefusal">>},
                {chat,
                    <<"resource:types.beta.beta_response_content_part_done_event:PartReasoningText">>}
            ]}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_content_part_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseCustomToolCallInputWsDelta">>
) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_custom_tool_call_input_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseCustomToolCallInputWsDone">>
) ->
    [
        {<<"input">>, <<"input">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_custom_tool_call_input_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseFileSearchCallInWsProgress">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_file_search_call_in_progress_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseFileSearchCallWsCompleted">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_file_search_call_completed_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseFileSearchCallWsSearching">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_file_search_call_searching_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseFunctionCallArgumentsWsDelta">>
) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_function_call_arguments_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseFunctionCallArgumentsWsDone">>
) ->
    [
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_function_call_arguments_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseImageGenCallInWsProgress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_image_gen_call_in_progress_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseImageGenCallPartialWsImage">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"partial_image_b64">>, <<"partial_image_b64">>, required, raw},
        {<<"partial_image_index">>, <<"partial_image_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_image_gen_call_partial_image_event:Agent">>}},
        {<<"background">>, <<"background">>, null, raw},
        {<<"output_format">>, <<"output_format">>, null, raw},
        {<<"quality">>, <<"quality">>, null, raw},
        {<<"size">>, <<"size">>, null, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseImageGenCallWsCompleted">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_image_gen_call_completed_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseImageGenCallWsGenerating">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_image_gen_call_generating_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseInWsProgress">>) ->
    [
        {<<"response">>, <<"response">>, required,
            {chat, <<"resource:types.beta.beta_response:BetaResponse">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_in_progress_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpCallArgumentsWsDelta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_mcp_call_arguments_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpCallArgumentsWsDone">>) ->
    [
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_mcp_call_arguments_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpCallInWsProgress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_mcp_call_in_progress_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpCallWsCompleted">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_mcp_call_completed_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpCallWsFailed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_mcp_call_failed_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpListToolsInWsProgress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_mcp_list_tools_in_progress_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpListToolsWsCompleted">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_mcp_list_tools_completed_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseMcpListToolsWsFailed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_mcp_list_tools_failed_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseOutputItemWsAdded">>) ->
    [
        {<<"item">>, <<"item">>, required,
            {json_union, [
                {chat,
                    <<"resource:types.beta.beta_response_output_message:BetaResponseOutputMessage">>},
                {chat,
                    <<"resource:types.beta.beta_response_file_search_tool_call:BetaResponseFileSearchToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_function_tool_call:BetaResponseFunctionToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_function_tool_call_output_item:BetaResponseFunctionToolCallOutputItem">>},
                {chat, <<"resource:types.beta.beta_response_output_item:AgentMessage">>},
                {chat, <<"resource:types.beta.beta_response_output_item:MultiAgentCall">>},
                {chat, <<"resource:types.beta.beta_response_output_item:MultiAgentCallOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_function_web_search:BetaResponseFunctionWebSearch">>},
                {chat,
                    <<"resource:types.beta.beta_response_computer_tool_call:BetaResponseComputerToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_computer_tool_call_output_item:BetaResponseComputerToolCallOutputItem">>},
                {chat,
                    <<"resource:types.beta.beta_response_reasoning_item:BetaResponseReasoningItem">>},
                {chat, <<"resource:types.beta.beta_response_output_item:Program">>},
                {chat, <<"resource:types.beta.beta_response_output_item:ProgramOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_tool_search_call:BetaResponseToolSearchCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_tool_search_output_item:BetaResponseToolSearchOutputItem">>},
                {chat, <<"resource:types.beta.beta_response_output_item:AdditionalTools">>},
                {chat,
                    <<"resource:types.beta.beta_response_compaction_item:BetaResponseCompactionItem">>},
                {chat, <<"resource:types.beta.beta_response_output_item:ImageGenerationCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_code_interpreter_tool_call:BetaResponseCodeInterpreterToolCall">>},
                {chat, <<"resource:types.beta.beta_response_output_item:LocalShellCall">>},
                {chat, <<"resource:types.beta.beta_response_output_item:LocalShellCallOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_function_shell_tool_call:BetaResponseFunctionShellToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_function_shell_tool_call_output:BetaResponseFunctionShellToolCallOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_apply_patch_tool_call:BetaResponseApplyPatchToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_apply_patch_tool_call_output:BetaResponseApplyPatchToolCallOutput">>},
                {chat, <<"resource:types.beta.beta_response_output_item:McpCall">>},
                {chat, <<"resource:types.beta.beta_response_output_item:McpListTools">>},
                {chat, <<"resource:types.beta.beta_response_output_item:McpApprovalRequest">>},
                {chat, <<"resource:types.beta.beta_response_output_item:McpApprovalResponse">>},
                {chat,
                    <<"resource:types.beta.beta_response_custom_tool_call:BetaResponseCustomToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_custom_tool_call_output_item:BetaResponseCustomToolCallOutputItem">>},
                {chat,
                    <<"resource:types.beta.beta_response_configuration_update_item:BetaResponseConfigurationUpdateItem">>},
                {chat, <<"resource:types.beta.beta_response_clock_call:BetaResponseClockCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_clock_call_output:BetaResponseClockCallOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_current_time_reminder:BetaResponseCurrentTimeReminder">>},
                {chat,
                    <<"resource:types.beta.beta_response_reasoning_deadline:BetaResponseReasoningDeadline">>},
                {chat,
                    <<"resource:types.beta.beta_response_video_metadata_call:BetaResponseVideoMetadataCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_video_metadata_call_output:BetaResponseVideoMetadataCallOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_video_read_call:BetaResponseVideoReadCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_video_read_call_output:BetaResponseVideoReadCallOutput">>}
            ]}},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_output_item_added_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseOutputItemWsDone">>) ->
    [
        {<<"item">>, <<"item">>, required,
            {json_union, [
                {chat,
                    <<"resource:types.beta.beta_response_output_message:BetaResponseOutputMessage">>},
                {chat,
                    <<"resource:types.beta.beta_response_file_search_tool_call:BetaResponseFileSearchToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_function_tool_call:BetaResponseFunctionToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_function_tool_call_output_item:BetaResponseFunctionToolCallOutputItem">>},
                {chat, <<"resource:types.beta.beta_response_output_item:AgentMessage">>},
                {chat, <<"resource:types.beta.beta_response_output_item:MultiAgentCall">>},
                {chat, <<"resource:types.beta.beta_response_output_item:MultiAgentCallOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_function_web_search:BetaResponseFunctionWebSearch">>},
                {chat,
                    <<"resource:types.beta.beta_response_computer_tool_call:BetaResponseComputerToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_computer_tool_call_output_item:BetaResponseComputerToolCallOutputItem">>},
                {chat,
                    <<"resource:types.beta.beta_response_reasoning_item:BetaResponseReasoningItem">>},
                {chat, <<"resource:types.beta.beta_response_output_item:Program">>},
                {chat, <<"resource:types.beta.beta_response_output_item:ProgramOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_tool_search_call:BetaResponseToolSearchCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_tool_search_output_item:BetaResponseToolSearchOutputItem">>},
                {chat, <<"resource:types.beta.beta_response_output_item:AdditionalTools">>},
                {chat,
                    <<"resource:types.beta.beta_response_compaction_item:BetaResponseCompactionItem">>},
                {chat, <<"resource:types.beta.beta_response_output_item:ImageGenerationCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_code_interpreter_tool_call:BetaResponseCodeInterpreterToolCall">>},
                {chat, <<"resource:types.beta.beta_response_output_item:LocalShellCall">>},
                {chat, <<"resource:types.beta.beta_response_output_item:LocalShellCallOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_function_shell_tool_call:BetaResponseFunctionShellToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_function_shell_tool_call_output:BetaResponseFunctionShellToolCallOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_apply_patch_tool_call:BetaResponseApplyPatchToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_apply_patch_tool_call_output:BetaResponseApplyPatchToolCallOutput">>},
                {chat, <<"resource:types.beta.beta_response_output_item:McpCall">>},
                {chat, <<"resource:types.beta.beta_response_output_item:McpListTools">>},
                {chat, <<"resource:types.beta.beta_response_output_item:McpApprovalRequest">>},
                {chat, <<"resource:types.beta.beta_response_output_item:McpApprovalResponse">>},
                {chat,
                    <<"resource:types.beta.beta_response_custom_tool_call:BetaResponseCustomToolCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_custom_tool_call_output_item:BetaResponseCustomToolCallOutputItem">>},
                {chat,
                    <<"resource:types.beta.beta_response_configuration_update_item:BetaResponseConfigurationUpdateItem">>},
                {chat, <<"resource:types.beta.beta_response_clock_call:BetaResponseClockCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_clock_call_output:BetaResponseClockCallOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_current_time_reminder:BetaResponseCurrentTimeReminder">>},
                {chat,
                    <<"resource:types.beta.beta_response_reasoning_deadline:BetaResponseReasoningDeadline">>},
                {chat,
                    <<"resource:types.beta.beta_response_video_metadata_call:BetaResponseVideoMetadataCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_video_metadata_call_output:BetaResponseVideoMetadataCallOutput">>},
                {chat,
                    <<"resource:types.beta.beta_response_video_read_call:BetaResponseVideoReadCall">>},
                {chat,
                    <<"resource:types.beta.beta_response_video_read_call_output:BetaResponseVideoReadCallOutput">>}
            ]}},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_output_item_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseOutputTextAnnotationWsAdded">>
) ->
    [
        {<<"annotation">>, <<"annotation">>, null,
            {json_union, [
                {chat,
                    <<"resource:types.beta.beta_response_output_text_annotation_added_event:AnnotationFileCitation">>},
                {chat,
                    <<"resource:types.beta.beta_response_output_text_annotation_added_event:AnnotationURLCitation">>},
                {chat,
                    <<"resource:types.beta.beta_response_output_text_annotation_added_event:AnnotationContainerFileCitation">>},
                {chat,
                    <<"resource:types.beta.beta_response_output_text_annotation_added_event:AnnotationFilePath">>},
                raw
            ]}},
        {<<"annotation_index">>, <<"annotation_index">>, required, raw},
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_output_text_annotation_added_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningSummaryPartWsAdded">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required,
            {chat, <<"resource:types.beta.beta_response_reasoning_summary_part_added_event:Part">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_reasoning_summary_part_added_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningSummaryPartWsDone">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required,
            {chat, <<"resource:types.beta.beta_response_reasoning_summary_part_done_event:Part">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_reasoning_summary_part_done_event:Agent">>}},
        {<<"status">>, <<"status">>, null, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningSummaryTextWsDelta">>
) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_reasoning_summary_text_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningSummaryTextWsDone">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_reasoning_summary_text_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningTextWsDelta">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_reasoning_text_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseReasoningTextWsDone">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_reasoning_text_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseRefusalWsDelta">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_refusal_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseRefusalWsDone">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"refusal">>, <<"refusal">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_refusal_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseShellCallCommandWsAdded">>) ->
    [
        {<<"command">>, <<"command">>, required, raw},
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_shell_call_command_added_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseShellCallCommandWsDelta">>) ->
    [
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_shell_call_command_delta_event:Agent">>}},
        {<<"obfuscation">>, <<"obfuscation">>, null, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseShellCallCommandWsDone">>) ->
    [
        {<<"command">>, <<"command">>, required, raw},
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_shell_call_command_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseShellCallOutputContentWsDelta">>
) ->
    [
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required,
            {chat,
                <<"resource:types.beta.beta_response_shell_call_output_content_delta_event:Delta">>}},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_shell_call_output_content_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseShellCallOutputContentWsDone">>
) ->
    [
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output">>, <<"output">>, required,
            {list,
                {chat,
                    <<"resource:types.beta.beta_response_shell_call_output_content_done_event:Output">>}}},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat,
                <<"resource:types.beta.beta_response_shell_call_output_content_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseTextWsDelta">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"logprobs">>, <<"logprobs">>, required,
            {list, {chat, <<"resource:types.beta.beta_response_text_delta_event:Logprob">>}}},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_text_delta_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseTextWsDone">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"logprobs">>, <<"logprobs">>, required,
            {list, {chat, <<"resource:types.beta.beta_response_text_done_event:Logprob">>}}},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_text_done_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseWebSearchCallInWsProgress">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_web_search_call_in_progress_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWebSearchCallWsCompleted">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_web_search_call_completed_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWebSearchCallWsSearching">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_web_search_call_searching_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWsCompleted">>) ->
    [
        {<<"response">>, <<"response">>, required,
            {chat, <<"resource:types.beta.beta_response:BetaResponse">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_completed_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWsCreated">>) ->
    [
        {<<"response">>, <<"response">>, required,
            {chat, <<"resource:types.beta.beta_response:BetaResponse">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_created_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWsError">>) ->
    [
        {<<"error">>, <<"error">>, required,
            {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsErrorError">>}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsErrorAgent">>}},
        {<<"sequence_number">>, <<"sequence_number">>, null, raw},
        {<<"status">>, <<"status">>, null, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWsErrorAgent">>) ->
    [{<<"agent_name">>, <<"agent_name">>, required, raw}];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWsErrorError">>) ->
    [
        {<<"details">>, <<"details">>, null,
            {chat,
                <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsErrorErrorDetails">>}},
        {<<"code">>, <<"code">>, null, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"param">>, <<"param">>, null, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"headers">>, <<"headers">>, null, {json_object, raw}},
        {<<"misalignment">>, <<"misalignment">>, null,
            {chat,
                <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsErrorErrorMisalignment">>}}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWsErrorErrorDetails">>) ->
    [
        {<<"buffer_id">>, <<"buffer_id">>, null, raw},
        {<<"expires_at">>, <<"expires_at">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWsErrorErrorMisalignment">>) ->
    [
        {<<"detailed_explanation">>, <<"detailed_explanation">>, null, raw},
        {<<"error_type">>, <<"error_type">>, null, {json_union, [raw]}},
        {<<"review_target">>, <<"review_target">>, null, raw},
        {<<"steer">>, <<"steer">>, null,
            {chat,
                <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsErrorErrorMisalignmentSteer">>}}
    ];
fields(
    <<"websocket:types.beta.beta_responses_server_event:BetaResponseWsErrorErrorMisalignmentSteer">>
) ->
    [{<<"message">>, <<"message">>, required, raw}];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWsFailed">>) ->
    [
        {<<"response">>, <<"response">>, required,
            {chat, <<"resource:types.beta.beta_response:BetaResponse">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_failed_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWsIncomplete">>) ->
    [
        {<<"response">>, <<"response">>, required,
            {chat, <<"resource:types.beta.beta_response:BetaResponse">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_incomplete_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.beta.beta_responses_server_event:BetaResponseWsQueued">>) ->
    [
        {<<"response">>, <<"response">>, required,
            {chat, <<"resource:types.beta.beta_response:BetaResponse">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"agent">>, <<"agent">>, null,
            {chat, <<"resource:types.beta.beta_response_queued_event:Agent">>}},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.response_content_part_added_event:PartReasoningText">>) ->
    [{<<"text">>, <<"text">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.responses.response_content_part_done_event:PartReasoningText">>) ->
    [{<<"text">>, <<"text">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(
    <<"websocket:types.responses.response_output_text_annotation_added_event:AnnotationContainerFileCitation">>
) ->
    [
        {<<"container_id">>, <<"container_id">>, required, raw},
        {<<"end_index">>, <<"end_index">>, required, raw},
        {<<"file_id">>, <<"file_id">>, required, raw},
        {<<"filename">>, <<"filename">>, required, raw},
        {<<"start_index">>, <<"start_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(
    <<"websocket:types.responses.response_output_text_annotation_added_event:AnnotationFileCitation">>
) ->
    [
        {<<"file_id">>, <<"file_id">>, required, raw},
        {<<"filename">>, <<"filename">>, required, raw},
        {<<"index">>, <<"index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(
    <<"websocket:types.responses.response_output_text_annotation_added_event:AnnotationFilePath">>
) ->
    [
        {<<"file_id">>, <<"file_id">>, required, raw},
        {<<"index">>, <<"index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(
    <<"websocket:types.responses.response_output_text_annotation_added_event:AnnotationURLCitation">>
) ->
    [
        {<<"end_index">>, <<"end_index">>, required, raw},
        {<<"start_index">>, <<"start_index">>, required, raw},
        {<<"title">>, <<"title">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"url">>, <<"url">>, required, raw}
    ];
fields(<<"websocket:types.responses.response_reasoning_summary_part_added_event:Part">>) ->
    [{<<"text">>, <<"text">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.responses.response_reasoning_summary_part_done_event:Part">>) ->
    [{<<"text">>, <<"text">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.responses.response_shell_call_output_content_delta_event:Delta">>) ->
    [{<<"stderr">>, <<"stderr">>, null, raw}, {<<"stdout">>, <<"stdout">>, null, raw}];
fields(<<"websocket:types.responses.response_shell_call_output_content_done_event:Output">>) ->
    [
        {<<"outcome">>, <<"outcome">>, required,
            {json_union, [
                {chat,
                    <<"websocket:types.responses.response_shell_call_output_content_done_event:OutputOutcomeTimeout">>},
                {chat,
                    <<"websocket:types.responses.response_shell_call_output_content_done_event:OutputOutcomeExit">>}
            ]}},
        {<<"stderr">>, <<"stderr">>, required, raw},
        {<<"stdout">>, <<"stdout">>, required, raw},
        {<<"created_by">>, <<"created_by">>, null, raw}
    ];
fields(
    <<"websocket:types.responses.response_shell_call_output_content_done_event:OutputOutcomeExit">>
) ->
    [{<<"exit_code">>, <<"exit_code">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(
    <<"websocket:types.responses.response_shell_call_output_content_done_event:OutputOutcomeTimeout">>
) ->
    [{<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.responses.response_steer_accepted_event:ResponseSteerAcceptedEvent">>) ->
    [
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"steer">>, <<"steer">>, required,
            {chat, <<"websocket:types.responses.response_steer_accepted_event:Steer">>}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.response_steer_accepted_event:Steer">>) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"previous_response_id">>, <<"previous_response_id">>, required, raw}
    ];
fields(<<"websocket:types.responses.response_steer_failed_event:Error">>) ->
    [
        {<<"code">>, <<"code">>, required, {json_union, [raw]}},
        {<<"message">>, <<"message">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(<<"websocket:types.responses.response_steer_failed_event:ResponseSteerFailedEvent">>) ->
    [
        {<<"error">>, <<"error">>, required,
            {chat, <<"websocket:types.responses.response_steer_failed_event:Error">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"steer">>, <<"steer">>, required,
            {chat, <<"websocket:types.responses.response_steer_failed_event:Steer">>}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.response_steer_failed_event:Steer">>) ->
    [
        {<<"input">>, <<"input">>, required,
            {json_union, [
                raw,
                {list,
                    {json_union, [
                        {chat,
                            <<"websocket:types.responses.response_steer_input:ResponseSteerInputItemListMessage">>},
                        {chat,
                            <<"websocket:types.responses.response_steer_input:ResponseSteerInputItemListFunctionCallOutput">>}
                    ]}}
            ]}},
        {<<"previous_response_id">>, <<"previous_response_id">>, required, raw},
        {<<"id">>, <<"id">>, null, raw}
    ];
fields(
    <<"websocket:types.responses.response_steer_input:ResponseSteerInputItemListFunctionCallOutput">>
) ->
    [
        {<<"output">>, <<"output">>, required,
            {json_union, [
                raw,
                {list,
                    {json_union, [
                        {chat,
                            <<"resource:types.responses.response_input_text_content:ResponseInputTextContent">>},
                        {chat,
                            <<"resource:types.responses.response_input_image_content:ResponseInputImageContent">>},
                        {chat,
                            <<"resource:types.responses.response_input_file_content:ResponseInputFileContent">>}
                    ]}}
            ]}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"id">>, <<"id">>, null, raw},
        {<<"call_id">>, <<"call_id">>, null, raw},
        {<<"caller">>, <<"caller">>, null,
            {json_union, [
                {chat,
                    <<"websocket:types.responses.response_steer_input:ResponseSteerInputItemListFunctionCallOutputCallerDirect">>},
                {chat,
                    <<"websocket:types.responses.response_steer_input:ResponseSteerInputItemListFunctionCallOutputCallerProgram">>},
                raw
            ]}},
        {<<"name">>, <<"name">>, null, raw},
        {<<"namespace">>, <<"namespace">>, null, raw},
        {<<"status">>, <<"status">>, null, raw}
    ];
fields(
    <<"websocket:types.responses.response_steer_input:ResponseSteerInputItemListFunctionCallOutputCallerDirect">>
) ->
    [{<<"type">>, <<"type">>, required, raw}];
fields(
    <<"websocket:types.responses.response_steer_input:ResponseSteerInputItemListFunctionCallOutputCallerProgram">>
) ->
    [{<<"caller_id">>, <<"caller_id">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.responses.response_steer_input:ResponseSteerInputItemListMessage">>) ->
    [
        {<<"content">>, <<"content">>, required,
            {json_union, [
                {list,
                    {json_union, [
                        {chat,
                            <<"resource:types.responses.response_input_text_content:ResponseInputTextContent">>},
                        {chat,
                            <<"resource:types.responses.response_input_image_content:ResponseInputImageContent">>},
                        {chat,
                            <<"resource:types.responses.response_input_file_content:ResponseInputFileContent">>}
                    ]}},
                raw
            ]}},
        {<<"role">>, <<"role">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"id">>, <<"id">>, null, raw},
        {<<"status">>, <<"status">>, null, raw}
    ];
fields(<<"websocket:types.responses.response_steer_pending_event:ResponseSteerPendingEvent">>) ->
    [
        {<<"reason">>, <<"reason">>, required, {json_union, [raw]}},
        {<<"required_input">>, <<"required_input">>, required,
            {list,
                {json_union, [
                    {chat,
                        <<"websocket:types.responses.response_steer_required_input:FunctionCallOutput">>},
                    {chat,
                        <<"websocket:types.responses.response_steer_required_input:CustomToolCallOutput">>},
                    {chat,
                        <<"websocket:types.responses.response_steer_required_input:ComputerCallOutput">>},
                    {chat,
                        <<"websocket:types.responses.response_steer_required_input:ShellCallOutput">>},
                    {chat,
                        <<"websocket:types.responses.response_steer_required_input:ApplyPatchCallOutput">>},
                    {chat,
                        <<"websocket:types.responses.response_steer_required_input:ToolSearchOutput">>},
                    {chat,
                        <<"websocket:types.responses.response_steer_required_input:McpApprovalResponse">>}
                ]}}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"steer">>, <<"steer">>, required,
            {chat, <<"websocket:types.responses.response_steer_pending_event:Steer">>}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.response_steer_pending_event:Steer">>) ->
    [
        {<<"id">>, <<"id">>, required, raw},
        {<<"previous_response_id">>, <<"previous_response_id">>, required, raw}
    ];
fields(<<"websocket:types.responses.response_steer_required_input:ApplyPatchCallOutput">>) ->
    [{<<"call_id">>, <<"call_id">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.responses.response_steer_required_input:ComputerCallOutput">>) ->
    [{<<"call_id">>, <<"call_id">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.responses.response_steer_required_input:CustomToolCallOutput">>) ->
    [{<<"call_id">>, <<"call_id">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.responses.response_steer_required_input:FunctionCallOutput">>) ->
    [
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"name">>, <<"name">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(<<"websocket:types.responses.response_steer_required_input:McpApprovalResponse">>) ->
    [
        {<<"approval_request_id">>, <<"approval_request_id">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(<<"websocket:types.responses.response_steer_required_input:ShellCallOutput">>) ->
    [{<<"call_id">>, <<"call_id">>, required, raw}, {<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.responses.response_steer_required_input:ToolSearchOutput">>) ->
    [
        {<<"call_id">>, <<"call_id">>, required, raw},
        {<<"execution">>, <<"execution">>, required, raw},
        {<<"type">>, <<"type">>, required, raw}
    ];
fields(<<"websocket:types.responses.response_text_delta_event:Logprob">>) ->
    [
        {<<"token">>, <<"token">>, required, raw},
        {<<"logprob">>, <<"logprob">>, required, raw},
        {<<"top_logprobs">>, <<"top_logprobs">>, null,
            {list,
                {chat, <<"websocket:types.responses.response_text_delta_event:LogprobTopLogprob">>}}}
    ];
fields(<<"websocket:types.responses.response_text_delta_event:LogprobTopLogprob">>) ->
    [{<<"token">>, <<"token">>, null, raw}, {<<"logprob">>, <<"logprob">>, null, raw}];
fields(<<"websocket:types.responses.response_text_done_event:Logprob">>) ->
    [
        {<<"token">>, <<"token">>, required, raw},
        {<<"logprob">>, <<"logprob">>, required, raw},
        {<<"top_logprobs">>, <<"top_logprobs">>, null,
            {list,
                {chat, <<"websocket:types.responses.response_text_done_event:LogprobTopLogprob">>}}}
    ];
fields(<<"websocket:types.responses.response_text_done_event:LogprobTopLogprob">>) ->
    [{<<"token">>, <<"token">>, null, raw}, {<<"logprob">>, <<"logprob">>, null, raw}];
fields(<<"websocket:types.responses.responses_server_event:ResponseAudioTranscriptWsDelta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseAudioTranscriptWsDone">>) ->
    [
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseAudioWsDelta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseAudioWsDone">>) ->
    [
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.responses.responses_server_event:ResponseCodeInterpreterCallCodeWsDelta">>
) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.responses.responses_server_event:ResponseCodeInterpreterCallCodeWsDone">>
) ->
    [
        {<<"code">>, <<"code">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.responses.responses_server_event:ResponseCodeInterpreterCallInWsProgress">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.responses.responses_server_event:ResponseCodeInterpreterCallWsCompleted">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.responses.responses_server_event:ResponseCodeInterpreterCallWsInterpreting">>
) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseCompactionWsCompacting">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseContentPartWsAdded">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required,
            {json_union, [
                {chat, <<"resource:types.responses.response_output_text:ResponseOutputText">>},
                {chat,
                    <<"resource:types.responses.response_output_refusal:ResponseOutputRefusal">>},
                {chat,
                    <<"websocket:types.responses.response_content_part_added_event:PartReasoningText">>}
            ]}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseContentPartWsDone">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required,
            {json_union, [
                {chat, <<"resource:types.responses.response_output_text:ResponseOutputText">>},
                {chat,
                    <<"resource:types.responses.response_output_refusal:ResponseOutputRefusal">>},
                {chat,
                    <<"websocket:types.responses.response_content_part_done_event:PartReasoningText">>}
            ]}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseCustomToolCallInputWsDelta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseCustomToolCallInputWsDone">>) ->
    [
        {<<"input">>, <<"input">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseFileSearchCallInWsProgress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseFileSearchCallWsCompleted">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseFileSearchCallWsSearching">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseFunctionCallArgumentsWsDelta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseFunctionCallArgumentsWsDone">>) ->
    [
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseImageGenCallInWsProgress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseImageGenCallPartialWsImage">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"partial_image_b64">>, <<"partial_image_b64">>, required, raw},
        {<<"partial_image_index">>, <<"partial_image_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"background">>, <<"background">>, null, raw},
        {<<"output_format">>, <<"output_format">>, null, raw},
        {<<"quality">>, <<"quality">>, null, raw},
        {<<"size">>, <<"size">>, null, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseImageGenCallWsCompleted">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseImageGenCallWsGenerating">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseInWsProgress">>) ->
    [
        {<<"response">>, <<"response">>, required, {chat, <<"types.responses.response:Response">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseMcpCallArgumentsWsDelta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseMcpCallArgumentsWsDone">>) ->
    [
        {<<"arguments">>, <<"arguments">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseMcpCallInWsProgress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseMcpCallWsCompleted">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseMcpCallWsFailed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseMcpListToolsInWsProgress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseMcpListToolsWsCompleted">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseMcpListToolsWsFailed">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseOutputItemWsAdded">>) ->
    [
        {<<"item">>, <<"item">>, required,
            {json_union, [
                {chat,
                    <<"resource:types.responses.response_output_message:ResponseOutputMessage">>},
                {chat,
                    <<"resource:types.responses.response_file_search_tool_call:ResponseFileSearchToolCall">>},
                {chat,
                    <<"resource:types.responses.response_function_tool_call:ResponseFunctionToolCall">>},
                {chat,
                    <<"resource:types.responses.response_function_tool_call_output_item:ResponseFunctionToolCallOutputItem">>},
                {chat,
                    <<"resource:types.responses.response_function_web_search:ResponseFunctionWebSearch">>},
                {chat,
                    <<"resource:types.responses.response_computer_tool_call:ResponseComputerToolCall">>},
                {chat,
                    <<"resource:types.responses.response_computer_tool_call_output_item:ResponseComputerToolCallOutputItem">>},
                {chat,
                    <<"resource:types.responses.response_reasoning_item:ResponseReasoningItem">>},
                {chat, <<"types.responses.response_output_item:Program">>},
                {chat, <<"types.responses.response_output_item:ProgramOutput">>},
                {chat,
                    <<"resource:types.responses.response_tool_search_call:ResponseToolSearchCall">>},
                {chat,
                    <<"resource:types.responses.response_tool_search_output_item:ResponseToolSearchOutputItem">>},
                {chat, <<"types.responses.response_output_item:AdditionalTools">>},
                {chat,
                    <<"resource:types.responses.response_compaction_item:ResponseCompactionItem">>},
                {chat, <<"types.responses.response_output_item:ImageGenerationCall">>},
                {chat,
                    <<"resource:types.responses.response_code_interpreter_tool_call:ResponseCodeInterpreterToolCall">>},
                {chat, <<"types.responses.response_output_item:LocalShellCall">>},
                {chat, <<"types.responses.response_output_item:LocalShellCallOutput">>},
                {chat,
                    <<"resource:types.responses.response_function_shell_tool_call:ResponseFunctionShellToolCall">>},
                {chat,
                    <<"resource:types.responses.response_function_shell_tool_call_output:ResponseFunctionShellToolCallOutput">>},
                {chat,
                    <<"resource:types.responses.response_apply_patch_tool_call:ResponseApplyPatchToolCall">>},
                {chat,
                    <<"resource:types.responses.response_apply_patch_tool_call_output:ResponseApplyPatchToolCallOutput">>},
                {chat, <<"types.responses.response_output_item:McpCall">>},
                {chat, <<"types.responses.response_output_item:McpListTools">>},
                {chat, <<"types.responses.response_output_item:McpApprovalRequest">>},
                {chat, <<"types.responses.response_output_item:McpApprovalResponse">>},
                {chat,
                    <<"resource:types.responses.response_custom_tool_call:ResponseCustomToolCall">>},
                {chat,
                    <<"types.responses.response_custom_tool_call_output_item:ResponseCustomToolCallOutputItem">>},
                {chat,
                    <<"types.responses.response_configuration_update_item:ResponseConfigurationUpdateItem">>},
                {chat, <<"types.responses.response_clock_call:ResponseClockCall">>},
                {chat, <<"types.responses.response_clock_call_output:ResponseClockCallOutput">>},
                {chat,
                    <<"types.responses.response_current_time_reminder:ResponseCurrentTimeReminder">>},
                {chat, <<"types.responses.response_reasoning_deadline:ResponseReasoningDeadline">>},
                {chat,
                    <<"types.responses.response_video_metadata_call:ResponseVideoMetadataCall">>},
                {chat,
                    <<"types.responses.response_video_metadata_call_output:ResponseVideoMetadataCallOutput">>},
                {chat, <<"types.responses.response_video_read_call:ResponseVideoReadCall">>},
                {chat,
                    <<"types.responses.response_video_read_call_output:ResponseVideoReadCallOutput">>}
            ]}},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseOutputItemWsDone">>) ->
    [
        {<<"item">>, <<"item">>, required,
            {json_union, [
                {chat,
                    <<"resource:types.responses.response_output_message:ResponseOutputMessage">>},
                {chat,
                    <<"resource:types.responses.response_file_search_tool_call:ResponseFileSearchToolCall">>},
                {chat,
                    <<"resource:types.responses.response_function_tool_call:ResponseFunctionToolCall">>},
                {chat,
                    <<"resource:types.responses.response_function_tool_call_output_item:ResponseFunctionToolCallOutputItem">>},
                {chat,
                    <<"resource:types.responses.response_function_web_search:ResponseFunctionWebSearch">>},
                {chat,
                    <<"resource:types.responses.response_computer_tool_call:ResponseComputerToolCall">>},
                {chat,
                    <<"resource:types.responses.response_computer_tool_call_output_item:ResponseComputerToolCallOutputItem">>},
                {chat,
                    <<"resource:types.responses.response_reasoning_item:ResponseReasoningItem">>},
                {chat, <<"types.responses.response_output_item:Program">>},
                {chat, <<"types.responses.response_output_item:ProgramOutput">>},
                {chat,
                    <<"resource:types.responses.response_tool_search_call:ResponseToolSearchCall">>},
                {chat,
                    <<"resource:types.responses.response_tool_search_output_item:ResponseToolSearchOutputItem">>},
                {chat, <<"types.responses.response_output_item:AdditionalTools">>},
                {chat,
                    <<"resource:types.responses.response_compaction_item:ResponseCompactionItem">>},
                {chat, <<"types.responses.response_output_item:ImageGenerationCall">>},
                {chat,
                    <<"resource:types.responses.response_code_interpreter_tool_call:ResponseCodeInterpreterToolCall">>},
                {chat, <<"types.responses.response_output_item:LocalShellCall">>},
                {chat, <<"types.responses.response_output_item:LocalShellCallOutput">>},
                {chat,
                    <<"resource:types.responses.response_function_shell_tool_call:ResponseFunctionShellToolCall">>},
                {chat,
                    <<"resource:types.responses.response_function_shell_tool_call_output:ResponseFunctionShellToolCallOutput">>},
                {chat,
                    <<"resource:types.responses.response_apply_patch_tool_call:ResponseApplyPatchToolCall">>},
                {chat,
                    <<"resource:types.responses.response_apply_patch_tool_call_output:ResponseApplyPatchToolCallOutput">>},
                {chat, <<"types.responses.response_output_item:McpCall">>},
                {chat, <<"types.responses.response_output_item:McpListTools">>},
                {chat, <<"types.responses.response_output_item:McpApprovalRequest">>},
                {chat, <<"types.responses.response_output_item:McpApprovalResponse">>},
                {chat,
                    <<"resource:types.responses.response_custom_tool_call:ResponseCustomToolCall">>},
                {chat,
                    <<"types.responses.response_custom_tool_call_output_item:ResponseCustomToolCallOutputItem">>},
                {chat,
                    <<"types.responses.response_configuration_update_item:ResponseConfigurationUpdateItem">>},
                {chat, <<"types.responses.response_clock_call:ResponseClockCall">>},
                {chat, <<"types.responses.response_clock_call_output:ResponseClockCallOutput">>},
                {chat,
                    <<"types.responses.response_current_time_reminder:ResponseCurrentTimeReminder">>},
                {chat, <<"types.responses.response_reasoning_deadline:ResponseReasoningDeadline">>},
                {chat,
                    <<"types.responses.response_video_metadata_call:ResponseVideoMetadataCall">>},
                {chat,
                    <<"types.responses.response_video_metadata_call_output:ResponseVideoMetadataCallOutput">>},
                {chat, <<"types.responses.response_video_read_call:ResponseVideoReadCall">>},
                {chat,
                    <<"types.responses.response_video_read_call_output:ResponseVideoReadCallOutput">>}
            ]}},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseOutputTextAnnotationWsAdded">>) ->
    [
        {<<"annotation">>, <<"annotation">>, null,
            {json_union, [
                {chat,
                    <<"websocket:types.responses.response_output_text_annotation_added_event:AnnotationFileCitation">>},
                {chat,
                    <<"websocket:types.responses.response_output_text_annotation_added_event:AnnotationURLCitation">>},
                {chat,
                    <<"websocket:types.responses.response_output_text_annotation_added_event:AnnotationContainerFileCitation">>},
                {chat,
                    <<"websocket:types.responses.response_output_text_annotation_added_event:AnnotationFilePath">>},
                raw
            ]}},
        {<<"annotation_index">>, <<"annotation_index">>, required, raw},
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseReasoningSummaryPartWsAdded">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required,
            {chat,
                <<"websocket:types.responses.response_reasoning_summary_part_added_event:Part">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseReasoningSummaryPartWsDone">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"part">>, <<"part">>, required,
            {chat, <<"websocket:types.responses.response_reasoning_summary_part_done_event:Part">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"status">>, <<"status">>, null, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseReasoningSummaryTextWsDelta">>) ->
    [
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseReasoningSummaryTextWsDone">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"summary_index">>, <<"summary_index">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseReasoningTextWsDelta">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseReasoningTextWsDone">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseRefusalWsDelta">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseRefusalWsDone">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"refusal">>, <<"refusal">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseShellCallCommandWsAdded">>) ->
    [
        {<<"command">>, <<"command">>, required, raw},
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseShellCallCommandWsDelta">>) ->
    [
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"obfuscation">>, <<"obfuscation">>, null, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseShellCallCommandWsDone">>) ->
    [
        {<<"command">>, <<"command">>, required, raw},
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.responses.responses_server_event:ResponseShellCallOutputContentWsDelta">>
) ->
    [
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required,
            {chat,
                <<"websocket:types.responses.response_shell_call_output_content_delta_event:Delta">>}},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseShellCallOutputContentWsDone">>) ->
    [
        {<<"command_index">>, <<"command_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output">>, <<"output">>, required,
            {list,
                {chat,
                    <<"websocket:types.responses.response_shell_call_output_content_done_event:Output">>}}},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseTextWsDelta">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"delta">>, <<"delta">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"logprobs">>, <<"logprobs">>, required,
            {list, {chat, <<"websocket:types.responses.response_text_delta_event:Logprob">>}}},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseTextWsDone">>) ->
    [
        {<<"content_index">>, <<"content_index">>, required, raw},
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"logprobs">>, <<"logprobs">>, required,
            {list, {chat, <<"websocket:types.responses.response_text_done_event:Logprob">>}}},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"text">>, <<"text">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWebSearchCallInWsProgress">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWebSearchCallWsCompleted">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWebSearchCallWsSearching">>) ->
    [
        {<<"item_id">>, <<"item_id">>, required, raw},
        {<<"output_index">>, <<"output_index">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWsCompleted">>) ->
    [
        {<<"response">>, <<"response">>, required, {chat, <<"types.responses.response:Response">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWsCreated">>) ->
    [
        {<<"response">>, <<"response">>, required, {chat, <<"types.responses.response:Response">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWsError">>) ->
    [
        {<<"error">>, <<"error">>, required,
            {chat, <<"websocket:types.responses.responses_server_event:ResponseWsErrorError">>}},
        {<<"type">>, <<"type">>, required, raw},
        {<<"sequence_number">>, <<"sequence_number">>, null, raw},
        {<<"status">>, <<"status">>, null, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWsErrorError">>) ->
    [
        {<<"details">>, <<"details">>, null,
            {chat,
                <<"websocket:types.responses.responses_server_event:ResponseWsErrorErrorDetails">>}},
        {<<"code">>, <<"code">>, null, raw},
        {<<"message">>, <<"message">>, required, raw},
        {<<"param">>, <<"param">>, null, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"headers">>, <<"headers">>, null, {json_object, raw}},
        {<<"misalignment">>, <<"misalignment">>, null,
            {chat,
                <<"websocket:types.responses.responses_server_event:ResponseWsErrorErrorMisalignment">>}}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWsErrorErrorDetails">>) ->
    [
        {<<"buffer_id">>, <<"buffer_id">>, null, raw},
        {<<"expires_at">>, <<"expires_at">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWsErrorErrorMisalignment">>) ->
    [
        {<<"detailed_explanation">>, <<"detailed_explanation">>, null, raw},
        {<<"error_type">>, <<"error_type">>, null, {json_union, [raw]}},
        {<<"review_target">>, <<"review_target">>, null, raw},
        {<<"steer">>, <<"steer">>, null,
            {chat,
                <<"websocket:types.responses.responses_server_event:ResponseWsErrorErrorMisalignmentSteer">>}}
    ];
fields(
    <<"websocket:types.responses.responses_server_event:ResponseWsErrorErrorMisalignmentSteer">>
) ->
    [{<<"message">>, <<"message">>, required, raw}];
fields(<<"websocket:types.responses.responses_server_event:ResponseWsFailed">>) ->
    [
        {<<"response">>, <<"response">>, required, {chat, <<"types.responses.response:Response">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWsIncomplete">>) ->
    [
        {<<"response">>, <<"response">>, required, {chat, <<"types.responses.response:Response">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(<<"websocket:types.responses.responses_server_event:ResponseWsQueued">>) ->
    [
        {<<"response">>, <<"response">>, required, {chat, <<"types.responses.response:Response">>}},
        {<<"sequence_number">>, <<"sequence_number">>, required, raw},
        {<<"type">>, <<"type">>, required, raw},
        {<<"stream_id">>, <<"stream_id">>, null, raw}
    ];
fields(
    <<"websocket:types.responses.response_content_part_buffer_created_event:ResponseContentPartBufferCreatedEvent">>
) ->
    [{Key, Key, required, raw} || Key <- [<<"buffer_id">>, <<"expires_at">>, <<"type">>]] ++
        [
            {<<"stream_id">>, <<"stream_id">>, null, raw},
            {<<"content">>, <<"content">>, required,
                {chat,
                    <<"websocket:types.responses.response_content_part_buffer_audio:ResponseContentPartBufferAudio">>}}
        ];
fields(
    <<"websocket:types.responses.response_content_part_buffer_appended_event:ResponseContentPartBufferAppendedEvent">>
) ->
    [{Key, Key, required, raw} || Key <- [<<"buffer_id">>, <<"expires_at">>, <<"type">>]] ++
        [{<<"stream_id">>, <<"stream_id">>, null, raw}];
fields(
    <<"websocket:types.responses.response_content_part_buffer_deleted_event:ResponseContentPartBufferDeletedEvent">>
) ->
    [{Key, Key, required, raw} || Key <- [<<"buffer_id">>, <<"type">>]] ++
        [{<<"stream_id">>, <<"stream_id">>, null, raw}];
fields(
    <<"websocket:types.responses.response_content_part_buffer_audio:ResponseContentPartBufferAudio">>
) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"format">>, <<"format">>, required,
            {resource_union,
                [
                    {Name,
                        {chat,
                            <<"websocket:types.responses.response_input_audio_format:EncodedAudioFormatParam">>}}
                 || Name <- [
                        <<"audio/wav">>,
                        <<"audio/mpeg">>,
                        <<"audio/mp4">>,
                        <<"audio/webm">>,
                        <<"audio/ogg">>
                    ]
                ] ++
                    [
                        {<<"audio/pcm">>,
                            {chat,
                                <<"websocket:types.responses.response_input_audio_format:RawAudioFormatParam">>}}
                    ]}}
    ];
fields(<<"websocket:types.responses.response_input_audio_format:EncodedAudioFormatParam">>) ->
    [{<<"type">>, <<"type">>, required, raw}];
fields(<<"websocket:types.responses.response_input_audio_format:RawAudioFormatParam">>) ->
    [
        {<<"type">>, <<"type">>, required, raw},
        {<<"sample_rate">>, <<"sample_rate">>, required, raw}
    ];
fields(_) ->
    [].
