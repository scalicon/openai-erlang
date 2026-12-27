# Release notes

## 0.2.0

### API and client changes

The SDK adds Agents sessions and artifacts, Browser and Computer callbacks, ChatKit, webhook subscriptions and signed event parsing. Stable Realtime and Responses WebSocket helpers support typed events, deferred connections and independent response lanes. Responses runners execute only registered handlers. Audio playback accepts buffered responses and borrowed HTTP bodies through application drivers.

Azure and Bedrock clients reuse the resource APIs. Transport options include configurable pool limits, cookies, HTTP/2, HTTP CONNECT, environment proxy selection, request observers and trusted HTTP adapters. Gun moves from 2.8.0 to 2.9.0 and Cowlib from 2.22.0 to 2.24.0. Connection retirement respects HTTP/2 draining. WebSocket queues bound pending frames, and rejected local sends preserve the previous result. Billing workers share billing state while retaining their own borrowed clients.

Dedicated clients can use direct HTTP/1.1 for [local Ollama inference](integrations/ollama.md) and compatible gateways. HTTPS remains the default. Plaintext requires an explicit endpoint and key, with same-origin requests and redirects.

The Python reference is now [v3.76.1](https://github.com/openai/openai-python/tree/81c165b9793f72bc6d5f1d55ba318b2adde8a27f). The reference update adds 41 HTTP operations and aligns request and response schemas with the bundled OpenAPI specification. New resources cover organization webhooks, health alerts and rules, text watermarking, Agent history and memory stores, and outcome evaluations.

Responses parsing follows tool selection in input history. Clock and video items are supported in response models. Webhook verification rejects secrets that decode to an empty key.

HTTP Clients can observe retries and completed calls. A derived Client can bound rate-limit waits with a shared deadline. Embeddings workers can pause after billing errors and resume after explicit application confirmation.

Responses WebSocket connections support content part buffers. Token pagination can continue through an empty page when the server supplies both a positive continuation flag and a next token.

### Local inference and examples

The [integration matrix](integrations/overview.md#tested-configurations) covers Ollama, llama.cpp, LiteLLM, Bifrost, vLLM and LM Studio. Tests exercised model listing, Chat Completions, streaming, Responses, Legacy Completions, embeddings and tool calling with the documented models and routes. Check each guide before switching models or assuming support for other endpoints.

The [examples](../examples/README.md) include real OpenAI requests, structured outputs, image and audio workflows, interactive Realtime, browser callbacks and multi-agent streaming. Existing Erlang-specific modules moved to `examples/sdk/`. Update source paths in scripts that compile these modules. The [guides](README.md) and HexDocs cover setup, resource ownership, production settings and integrations.

### Compatibility

Review compiler deprecation warnings when building with warnings as errors. Webhook verification now rejects an empty decoded signing key. Background stream resumption can return an SSE error even after HTTP 200. Both the Python and Erlang examples encountered this on separate requests. Check the terminal event before using the result. Native device drivers and third-party platform credentials are not bundled.

### Deprecated APIs

The 14 operations below retain their 0.1.0 signatures and public types, including the checkpoint permissions `retrieve/3,4` alias. All 30 exported arities carry Erlang deprecation attributes. Calls still target their original routes without runtime warnings or automatic redirects. See [Deprecated APIs](API.md#deprecated-apis).

| Deprecated endpoint | Retained Erlang functions |
|---|---|
| `POST /completions` | `openai_completions:create/2,3` |
| `POST /fine_tuning/alpha/graders/run` | `openai_fine_tuning_alpha_graders:run/2,3` |
| `POST /fine_tuning/alpha/graders/validate` | `openai_fine_tuning_alpha_graders:validate/2,3` |
| `GET /fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions` | `openai_fine_tuning_checkpoints_permissions:list/3,4`, `retrieve/3,4` |
| `POST /fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions` | `openai_fine_tuning_checkpoints_permissions:create/3,4` |
| `DELETE /fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions/{permission_id}` | `openai_fine_tuning_checkpoints_permissions:delete/2,3` |
| `POST /fine_tuning/jobs` | `openai_fine_tuning_jobs:create/2,3` |
| `GET /fine_tuning/jobs` | `openai_fine_tuning_jobs:list/2,3` |
| `GET /fine_tuning/jobs/{fine_tuning_job_id}` | `openai_fine_tuning_jobs:retrieve/2,3` |
| `POST /fine_tuning/jobs/{fine_tuning_job_id}/cancel` | `openai_fine_tuning_jobs:cancel/2,3` |
| `POST /fine_tuning/jobs/{fine_tuning_job_id}/pause` | `openai_fine_tuning_jobs:pause/2,3` |
| `POST /fine_tuning/jobs/{fine_tuning_job_id}/resume` | `openai_fine_tuning_jobs:resume/2,3` |
| `GET /fine_tuning/jobs/{fine_tuning_job_id}/checkpoints` | `openai_fine_tuning_jobs_checkpoints:list/3,4` |
| `GET /fine_tuning/jobs/{fine_tuning_job_id}/events` | `openai_fine_tuning_jobs:list_events/3,4` |

Deprecation is recorded in the [OpenAPI bundled with Python v3.76.1](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/api_reference/openapi.transformed.yml). For legacy Completions, upstream recommends [migration to Responses](https://developers.openai.com/api/docs/guides/migrate-to-responses); `suffix` has no direct equivalent. For self-serve fine-tuning, consult the [official deprecation notice](https://developers.openai.com/api/docs/deprecations#update-to-openais-self-serve-fine-tuning). The SDK does not invent substitute fine-tuning endpoints or promise service availability. Responses, Chat Completions, Batches, Vector Stores, shared usage models and passive webhook event schemas remain supported.

## 0.1.0

OpenAI Erlang SDK is an unofficial library from **Scalicon (SCALICON INC.)** for Erlang/OTP applications using the OpenAI API.

### Main features

- **Responses and Chat Completions:** request/response APIs, stored-resource operations, conversation input and output access, plus the legacy Completions resource. Availability and mode support are documented per method.
- **Streaming and parsing:** SSE event streams, response accumulators, structured parsing with schema descriptors and application validators, and tool-call arguments/results interfaces. Tool calls are exposed to the application; the SDK does not execute tools automatically or provide built-in Pydantic validation.
- **Basic resources:** Models, Embeddings, Moderations and Files, including decoded binary content and optional raw/Body access where supported.
- **Media and uploads:** speech generation, audio transcription, custom voices and voice consents, image generation and editing, multipart sources, and chunked Upload workflows.
- **Batch and retrieval workflows:** Batches, fine-tuning, Vector Stores, file batches, search, and explicit polling/upload helpers.
- **Platform resources:** Containers and their files, Conversations and items, Decisions, Skills and versions, content-provenance checks, grader interfaces, Live/session operations, Realtime client secrets and Safety resources.
- **Organization administration:** organization/project resources, users, groups, roles, credentials, settings and usage endpoints through the documented resource methods. Access depends on credentials and permissions.
- **Realtime and webhooks:** raw Realtime WebSocket connections, HTTP SDP signaling and call-control operations, and verification of webhook signatures against the original payload bytes. No media engine is included.
- **Shared SDK facilities:** immutable Client configuration, API-key callbacks, admin authentication, supported AWS/Google HTTP providers and workload identity flows, phase timeouts, retries, lazy pagination, metadata and serialization. Response is an immutable buffered value and does not need closing. Body and Stream are resource handles with ownership and cleanup rules. Public helpers compose parsing, polling, upload and iteration workflows.

See the [API reference](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/API/), [public helpers](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/HELPERS/), [Python/Erlang mapping](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/PYTHON-ERLANG-API-MAPPING/) and [runnable examples](https://scalicon.github.io/openai-erlang/sdk/0.1.0/examples/) for supported methods and usage.

### Installation and requirements

Erlang/OTP **27 or later** is required, including the built-in `json` module. The configured CI matrix covers **OTP 27, 28 and 29**.

The Hex package name is **`openai_erlang`**; the OTP application is **`openai`** and the module prefix is **`openai`**. See [installation](https://scalicon.github.io/openai-erlang/sdk/0.1.0/#installation) for rebar3, Erlang.mk and Mix configuration.

### Compatibility and verification

The behavioral reference is the official OpenAI Python SDK **3.52.0**, pinned to [`311924f055110122991cc23b988a1836793551a1`](https://github.com/openai/openai-python/tree/311924f055110122991cc23b988a1836793551a1). Verification combines local integration tests, comparisons against that reference, and live end-to-end requests through the public Erlang API. Live comparisons use curl and the Python SDK where applicable; offline comparisons also process the same captured responses. These checks have distinct coverage and do not establish positive live verification of every method, mode or provider.

Speech generation and audio transcriptions have been checked live. This does not establish positive live coverage of all custom voice/consent methods or a complete Realtime voice conversation.

See [Compatibility](https://scalicon.github.io/openai-erlang/sdk/0.1.0/#compatibility) and [contracts](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/CONTRACTS/#reference-scope-and-openapi-differences) for intentional differences and the limits of the OpenAPI comparison.

### Significant limitations

- **Fixed HTTP-context capacity:** each shared HTTP context admits up to 8 ordinary requests and tracks up to 8 connection entries (`MAX_LEASES = 8`). Exhaustion returns `capacity_exceeded`; there is no waiting queue. Body/Stream handles can retain request admission while they own network resources; a completed cache or cursor alone does not retain it after confirmed network cleanup. Idle connections still count toward the separate connection-entry budget. This is not a limit of eight chats or eight Clients across an application. See [HTTP context capacity](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/CONTRACTS/#http-context-capacity) for sharing, cleanup and connection-reuse rules.
- **Shared Client lifetime:** `openai:copy/2` and `openai:with_options/2` share their originating HTTP context. Closing one of these handles closes that shared context. Use `openai:new/1` for an independent context; see [lifetime and ownership](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/CONTRACTS/#lifetime-ownership-and-cleanup).
- **Buffered-body boundaries:** legacy buffered normal/raw paths, including Responses create and generic buffered list Pages, retain an internal **1 MiB** body/decoder limit. Explicit `body_limits` do not behave identically on every path. Supported Body paths allow progressive reads without a default aggregate byte cap; full read/parse still materializes the body. Media paths can use Body internally. See [bytes and limits](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/CONTRACTS/#bytes-decoding-and-limits) rather than assuming one limit for all modes.
- **Realtime scope:** raw WSS has no typed event models/helpers or automatic reconnect. HTTP signaling does not provide a WebRTC media engine or a complete typed Realtime/WebRTC/SIP workflow. See [raw WSS](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/API/#realtime-raw-wss) and [platform operations](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/API/#platform-resources).
- **Webhook scope:** signature verification is available; `unwrap` and typed webhook event models are not. See [webhooks](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/API/#webhooks).
- **Authentication and providers:** executable AWS `credential_process` and Google executable sources, AWS AssumeRole with MFA, and automatic provider/ workload authentication for WebSocket connections are not implemented. Application credential callbacks, ordinary AssumeRole and the documented Kubernetes/Azure/GCP workload identity flows are separate supported facilities. A dedicated Azure OpenAI client with deployment/API-version routing is absent. See [authentication](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/CONTRACTS/#authentication) and [Azure OpenAI](https://scalicon.github.io/openai-erlang/sdk/0.1.0/#microsoft-azure-openai).
- **Service coverage:** implementation and local tests do not guarantee account access or positive live coverage. Some operations require administrative scopes, cloud infrastructure, consent recordings or an available service. See [remaining limitations](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/CONTRACTS/#remaining-limitations).

### 0.1.0 scope — deprecated API exclusion

The first release excludes 24 HTTP operations marked `deprecated: true` in the OpenAI OpenAPI specification reviewed on 2026-12-01:

- Audio translations: create (1 operation).
- Evals, Eval Runs and Run output items (12 operations).
- Image variations: create_variation (1 operation).
- Videos/Sora (10 operations), plus the dependent poll and create_and_poll helpers.

These APIs are excluded from the scope of the first public release, not breaking changes relative to a previously published version. Complete reproduction of deprecated parts of the pinned Python SDK is not a goal of this release. No replacement or request redirection is introduced.

Speech, audio transcriptions, image editing/generation, legacy completions and Files content remain in scope. This scope decision does not resolve unrelated service-availability or live-verification limitations.

### Documentation and contributions

Start with the [README](https://scalicon.github.io/openai-erlang/sdk/0.1.0/) and [examples guide](https://scalicon.github.io/openai-erlang/sdk/0.1.0/examples/), then consult the [API](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/API/), [helpers](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/HELPERS/), [contracts](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/CONTRACTS/) and [mapping](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/PYTHON-ERLANG-API-MAPPING/).

Scalicon welcomes bug reports and community contributions. Read the [contribution guide](https://scalicon.github.io/openai-erlang/sdk/0.1.0/docs/CONTRIBUTING/) and use [GitHub Issues](https://github.com/scalicon/openai-erlang/issues) to report bugs or request features. Scalicon is committed to reviewing issues and pull requests and merging suitable contributions.
