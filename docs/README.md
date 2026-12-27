# OpenAI Erlang SDK documentation

Follow the [Quickstart](first-steps/quickstart.md) for your first request. Use the [API reference](API.md) for signatures and the [examples](../examples/README.md) for complete programs.

Try [Chat Completions](../examples/README.md#demo), [Responses](../examples/README.md#responses), [Realtime](../examples/README.md#interactive-realtime) or [Live transcription](../examples/README.md#audio_transcript). For local fixtures and Erlang-specific workflows, see the [SDK examples](../examples/README.md#sdk).

Place function examples in your own Erlang module and export the functions you call from the shell. When an example takes a `Client`, pass an open client and close it after you finish using it.

## First steps

- [Quickstart](first-steps/quickstart.md)
- [Authentication](first-steps/credentials.md)

## Core concepts

- [Text generation](core-concepts/text.md)
- [Prompt engineering](core-concepts/prompting.md)
- [Reasoning](core-concepts/reasoning.md)
- [Prompt caching](core-concepts/caching.md)
- [Structured outputs](core-concepts/structured.md)
- [Embeddings](core-concepts/embeddings.md)

## Responses API

- [Responses overview](responses/overview.md)
- [Response lifecycle](responses/lifecycle.md)
- [Streaming responses](responses/streaming.md)
- [WebSocket mode](responses/websocket.md)
- [Response runners](responses/runners.md)

## Tools

- [Tools overview](tools/overview.md)
- [Function calling](tools/function-calling.md)
- [Web search](tools/search.md)
- [Remote MCP servers](tools/mcp.md)
- [Computer use and browser tools](tools/computer.md)
- [Code interpreter and containers](tools/containers.md)
- [Skills](tools/skills.md)

## Agents

- [Agents API overview](agents/overview.md)
- [Sessions and events](agents/sessions.md)
- [Environments and artifacts](agents/environments.md)
- [Memory and automation](agents/memory-and-automation.md)
- [Decisions](agents/decisions.md)
- [ChatKit](agents/chatkit.md)

## Images and video

- [Image and video inputs](images-and-video/vision.md)
- [Image generation and editing](images-and-video/image-generation.md)

## Audio and voice

- [Speech and transcription](audio-and-voice/speech.md)
- [Custom voices](audio-and-voice/voices.md)
- [Audio callbacks](audio-and-voice/audio-callbacks.md)

## Realtime API

- [Realtime sessions](realtime/overview.md)
- [Calls and client secrets](realtime/calls.md)
- [Transcription and translation](realtime/translation.md)

## Live API

- [Live sessions](live/overview.md)
- [Delegation and sideband](live/delegation.md)

## Files and retrieval

- [Files and uploads](files-and-retrieval/files.md)
- [Vector stores and file search](files-and-retrieval/retrieval.md)

## Context management

- [Conversation state](context-management/conversation-state.md)
- [Token counting and compaction](context-management/compaction.md)

## Batch processing

- [Batch jobs](batch/batch.md)

## Evaluation and safety

- [Session evaluation](evaluation-and-safety/evaluation.md)
- [Moderation and safety](evaluation-and-safety/safety.md)

## Webhooks

- [Verify and unwrap](webhooks/verify-and-unwrap.md)
- [Subscriptions and rotation](webhooks/subscriptions.md)

## Chat Completions

- [Chat Completions overview](chat-completions/overview.md)
- [Streaming and parsing](chat-completions/streaming.md)

## Administration

- [Organizations and projects](administration/overview.md)
- [Governance and usage](administration/governance.md)

## Cloud providers

- [Azure OpenAI](providers/azure.md)
- [Amazon Bedrock](providers/bedrock.md)
- [Google Cloud](providers/vertex.md)
- [Workload identity](providers/workload.md)

## Integrations

- [Integrations overview](integrations/overview.md)
- [Bifrost](integrations/bifrost.md)
- [Ollama](integrations/ollama.md)
- [llama.cpp](integrations/llama-cpp.md)
- [LiteLLM](integrations/litellm.md)
- [vLLM](integrations/vllm.md)
- [LM Studio](integrations/lm-studio.md)

## Production

- [Error handling](production/errors.md)
- [Retries and timeouts](production/retries.md)
- [Rate limits](production/rate-limits.md)
- [Connection management](production/connections.md)
- [Secure transport](production/transport.md)

## Erlang SDK

- [Requests and response values](sdk/requests-and-values.md)
- [Lazy bodies and cleanup](sdk/bodies.md)
- [Pagination](sdk/pagination.md)
- [Helpers](HELPERS.md)
- [Contracts](CONTRACTS.md)
- [Transport](TRANSPORT.md)

## Deprecated APIs

- [Legacy Completions](deprecated/completions.md)
- [Fine-tuning](deprecated/fine-tuning.md)

## Examples

- [Runnable examples](../examples/README.md)

## Project

- [Contributing](CONTRIBUTING.md)
- [Release notes](RELEASE_NOTES.md)

## Reference

- [SDK API reference](API.md)
- [Python → Erlang mapping](PYTHON-ERLANG-API-MAPPING.md)
