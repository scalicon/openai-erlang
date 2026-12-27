# Examples

## Getting started

Start in the checkout root with Erlang/OTP 27 or later and rebar3. For OpenAI requests, set `OPENAI_API_KEY` in your shell and use the default endpoint. Remove any custom `OPENAI_BASE_URL` first. The client reads the key automatically. If you supply it explicitly, convert the environment string to a binary with `list_to_binary(os:getenv("OPENAI_API_KEY"))`. Never print the client or commit credentials.

Real requests may incur charges. Model access, output and request IDs vary. Use a clean working directory for generated media. Run [picture](#picture) before image understanding, [synthesize](#synthesize) before speech recognition and [speech](#speech) before live transcription. Each source includes copyable commands and a sample of actual output where available.

## Example catalogue

| Area | Examples |
|---|---|
| [Top-level examples](#top-level-examples) | [agents_budget_warnings](#agents_budget_warnings), [async_demo](#async_demo), [azure](#azure), [azure_ad](#azure_ad), [background_discounted](#background_discounted), [bedrock](#bedrock), [bedrock_runtime](#bedrock_runtime), [check_job_access](#check_job_access), [check_job_inputs](#check_job_inputs), [demo](#demo), [embedding_queue](#embedding_queue), [flex_queue](#flex_queue), [httpx2_client](#httpx2_client), [image_stream](#image_stream), [module_client](#module_client), [mtls_httpx](#mtls_httpx), [operation_outcomes](#operation_outcomes), [parsing](#parsing), [parsing_stream](#parsing_stream), [parsing_tools](#parsing_tools), [parsing_tools_stream](#parsing_tools_stream), [picture](#picture), [responses_input_tokens](#responses_input_tokens), [responses_queue](#responses_queue), [responses_websocket](#responses_websocket), [retries](#retries), [speech_to_text](#speech_to_text), [stateless_responses](#stateless_responses), [stream_outcomes](#stream_outcomes), [streaming](#streaming), [uploads](#uploads), [x509_workload_identity](#x509_workload_identity) |
| [Responses](#responses) | [background](#background), [background_streaming](#background_streaming), [multi_agent_streaming](#multi_agent_streaming), [multi_agent_websocket](#multi_agent_websocket), [responses_streaming](#responses_streaming), [streaming_tools](#streaming_tools), [structured_outputs](#structured_outputs), [structured_outputs_tools](#structured_outputs_tools), [websocket](#websocket) |
| [Realtime](#realtime) | [azure_realtime](#azure_realtime), [realtime](#interactive-realtime), [speech](#speech) |
| [Live](#live) | [audio_transcript](#audio_transcript) |
| [Browser](#browser) | [read_only](#read_only) |
| [SDK](#sdk) | [embeddings](#embeddings), [image_understanding](#image_understanding), [synthesize](#synthesize), [tool_result](#tool_result) and [local recipes](#local-example-catalogue) |

For the run/0 examples below, set the indicated variables before starting `rebar3 shell` (use `rebar3 as test shell` for embedding_queue) and paste the Erlang block. The [offline transport](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/offline_transport.erl) supplies synthetic responses only for offline examples. Local SDK recipes include their own setup. See also [planned examples](#planned-examples).

## Top-level examples

### agents_budget_warnings

[agents_budget_warnings.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/agents_budget_warnings.erl) · Summarize an existing Agent session and report budget threshold events. Supply OPENAI_API_KEY and OPENAI_AGENT_SESSION_ID for your own budget-enabled session. No output recorded for this external configuration.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/agents_budget_warnings.erl").
agents_budget_warnings:run().
```

### async_demo

[async_demo.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/async_demo.erl) · Consume a Chat stream in the calling Erlang process. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/async_demo.erl").
async_demo:run().
```

### azure

[azure.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/azure.erl) · Compare model routing with a deployment-bound Azure client. Set AZURE_OPENAI_ENDPOINT, OPENAI_API_VERSION, AZURE_OPENAI_API_KEY and AZURE_OPENAI_DEPLOYMENT_NAME. See the two local mock responses in the module.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/azure.erl").
azure:run().
```

### azure_ad

[azure_ad.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/azure_ad.erl) · Compare model routing with a deployment-bound Azure client. Set AZURE_OPENAI_ENDPOINT, OPENAI_API_VERSION, AZURE_OPENAI_AD_TOKEN and AZURE_OPENAI_DEPLOYMENT_NAME. Unset AZURE_OPENAI_API_KEY. See the two local mock responses in the module.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/azure_ad.erl").
azure_ad:run().
```

### background_discounted

[background_discounted.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/background_discounted.erl) · Save the job ID before retrieving the result. Offline. A two-hour window requires explicit consent. The local checkpoint records an unknown submission before sending and is removed after completion. No billing discount is measured.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/background_discounted.erl").
background_discounted:run().
```

### bedrock

[bedrock.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/bedrock.erl) · Send a Responses request to Amazon Bedrock. Configure AWS credentials, AWS_REGION and BEDROCK_RESPONSES_MODEL for Mantle. The module shows local HTTPS fixture output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/bedrock.erl").
bedrock:run().
```

### bedrock_runtime

[bedrock_runtime.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/bedrock_runtime.erl) · Use Bedrock Runtime Chat with bearer or signed authentication. Set BEDROCK_MODEL and AWS_REGION. Use AWS_PROFILE for signing or BEDROCK_AUTH=bearer and AWS_BEARER_TOKEN_BEDROCK. Set BEDROCK_STREAM=1 for streaming. The module shows local HTTPS fixture output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/bedrock_runtime.erl").
bedrock_runtime:run().
```

### check_job_access

[check_job_access.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/check_job_access.erl) · Verify one sample before reading the queue. Requires OPENAI_API_KEY. Optionally set OPENAI_MODEL to an exact model ID. Check the sample usage and type `run` to authorize two more requests. Any other input stops the example.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/check_job_access.erl").
check_job_access:run().
```

### check_job_inputs

[check_job_inputs.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/check_job_inputs.erl) · Check sampling settings, image URLs and a strict schema before submission. Offline. This checks the illustrated gpt-5.1 settings, remote image URLs and the root schema only.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/check_job_inputs.erl").
check_job_inputs:run().
```

### demo

[demo.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/demo.erl) · Read buffered text, stream an answer and inspect the raw request ID. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/demo.erl").
demo:run().
```

### embedding_queue

[embedding_queue.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/embedding_queue.erl) · Share a billing pause across two workers without splitting token arrays. Offline. Start `rebar3 as test shell` to load the local HTTPS fixture. Two clients share one billing pool. The example simulates an operator confirming a billing change.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/embedding_queue.erl").
embedding_queue:run().
```

### flex_queue

[flex_queue.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/flex_queue.erl) · Retry only the busy Flex job without changing tiers. Offline. The ready job runs while the first job waits for its retry window. Both jobs share one deadline.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/flex_queue.erl").
flex_queue:run().
```

### httpx2_client

[httpx2_client.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/httpx2_client.erl) · Use the default Erlang HTTP transport for a Responses request. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/httpx2_client.erl").
httpx2_client:run().
```

### image_stream

[image_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/image_stream.erl) · Save partial images and require a completed sea otter image. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/image_stream.erl").
image_stream:run().
```

### module_client

[module_client.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/module_client.erl) · Send a custom default header on a streaming Chat request. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/module_client.erl").
module_client:run().
```

### mtls_httpx

[mtls_httpx.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/mtls_httpx.erl) · List the number of files on one page over mutual TLS. Set OPENAI_API_KEY, OPENAI_MTLS_CERTIFICATE_CHAIN and OPENAI_MTLS_PRIVATE_KEY for an mTLS-enabled account. No output recorded for this external configuration.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/mtls_httpx.erl").
mtls_httpx:run().
```

### operation_outcomes

[operation_outcomes.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/operation_outcomes.erl) · Count operations, SDK calls and HTTP attempts separately. Offline. Block one job locally, retry a retrieval and leave an uncertain submission unresolved.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/operation_outcomes.erl").
operation_outcomes:run().
```

### parsing

[parsing.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/parsing.erl) · Solve a linear equation with buffered structured Chat output. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/parsing.erl").
parsing:run().
```

### parsing_stream

[parsing_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/parsing_stream.erl) · Solve a linear equation with streamed structured Chat output. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/parsing_stream.erl").
parsing_stream:run().
```

### parsing_tools

[parsing_tools.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/parsing_tools.erl) · Parse a strict order query from buffered Chat output without running SQL. Requires OPENAI_API_KEY and access to the selected model or resource. The model requires reasoning_effort set to none for this tool choice. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/parsing_tools.erl").
parsing_tools:run().
```

### parsing_tools_stream

[parsing_tools_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/parsing_tools_stream.erl) · Stream parallel weather calls and print their arguments. Requires OPENAI_API_KEY and access to the selected model or resource. The model requires reasoning_effort set to none for this tool choice. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/parsing_tools_stream.erl").
parsing_tools_stream:run().
```

### picture

[picture.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/picture.erl) · Generate a pixel art image and save it as picture.png. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/picture.erl").
picture:run().
```

### responses_input_tokens

[responses_input_tokens.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses_input_tokens.erl) · Count input tokens including the strict weather tool. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses_input_tokens.erl").
responses_input_tokens:run().
```

### responses_queue

[responses_queue.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses_queue.erl) · Run two workers within a request and token budget. Offline. Reserve output tokens, block an oversized job and retry only the rate-limited job in the next window.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/responses_queue.erl").
responses_queue:run().
```

### responses_websocket

[responses_websocket.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses_websocket.erl) · Complete two linked turns on one Responses WebSocket lane. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses_websocket.erl").
responses_websocket:run().
```

### retries

[retries.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/retries.erl) · Observe two server-directed waits and the final attempt count. Offline with no credentials. See the source for offline output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/offline_transport.erl").
c("examples/retries.erl").
retries:run().
```

### speech_to_text

[speech_to_text.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/speech_to_text.erl) · Transcribe a recording from disk using its filename and media type. Requires OPENAI_API_KEY. Run synthesize:run/0 to create speech.wav or set OPENAI_AUDIO_FILE to a WAV, MP3, FLAC, M4A or WebM recording. This example does not record from a microphone.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/speech_to_text.erl").
speech_to_text:run().
```

### stateless_responses

[stateless_responses.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/stateless_responses.erl) · Validate both stateless turns and replay the first output in order. Requires OPENAI_API_KEY. Optionally set OPENAI_MODEL. Preserve encrypted reasoning and commentary, remove only created_by and stop if history cannot be replayed.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/stateless_responses.erl").
stateless_responses:run().
```

### stream_outcomes

[stream_outcomes.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/stream_outcomes.erl) · Distinguish completion, timeout, disconnect, failure and user cancellation. Requires OPENAI_API_KEY. To stop an idle reader, call consume(Ref) and send {stop, Ref} to the calling process from another process.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/stream_outcomes.erl").
stream_outcomes:run().
```

### streaming

[streaming.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/streaming.erl) · Read the first Chat chunk manually, then print the remaining chunks as JSON. Requires OPENAI_API_KEY. Each line includes chunk metadata.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/streaming.erl").
streaming:run().
```

### uploads

[uploads.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/uploads.erl) · Upload from disk and memory, verify filename and size, then delete each file. Requires OPENAI_API_KEY. The bundled text sample exercises both paths. Use run(Path, disk) or run(Path, memory) for your own text file. Automatic retries are disabled to avoid duplicate uploads.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/uploads.erl").
uploads:run().
```

### x509_workload_identity

[x509_workload_identity.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/x509_workload_identity.erl) · Choose workload identity or the default environment key. Requires OPENAI_API_KEY and access to the selected model or resource. Output uses key authentication. For OPENAI_AUTH_MODE=x509, unset OPENAI_API_KEY and set OPENAI_MTLS_CERTIFICATE_CHAIN, OPENAI_MTLS_PRIVATE_KEY, OPENAI_IDENTITY_PROVIDER_ID and OPENAI_SERVICE_ACCOUNT_ID. The certificate flow requires separate access. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/x509_workload_identity.erl").
x509_workload_identity:run().
```

## Responses

### background

[background.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/background.erl) · Resume a raw background stream once and delete the stored response. Requires OPENAI_API_KEY. Stop at sequence 10 unless completion comes first. Resume with starting_after. An HTTP 200 can still contain an SSE error.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/background.erl").
background:run().
```

### background_streaming

[background_streaming.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/background_streaming.erl) · Resume a structured background stream once and delete the stored response. Requires OPENAI_API_KEY. The structured helper filters earlier events locally. A recorded retrieval returned a server_error event after the first stream closed at sequence 10.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/background_streaming.erl").
background_streaming:run().
```

### multi_agent_streaming

[multi_agent_streaming.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/multi_agent_streaming.erl) · Compare fictional proposals and label each agent's output. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/multi_agent_streaming.erl").
multi_agent_streaming:run().
```

### multi_agent_websocket

[multi_agent_websocket.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/multi_agent_websocket.erl) · Compare fictional proposals and label each agent's output. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/multi_agent_websocket.erl").
multi_agent_websocket:run().
```

### responses_streaming

[responses_streaming.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/responses_streaming.erl) · Print output text deltas as they arrive, then inspect the completed solution. Requires OPENAI_API_KEY and access to the selected model.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/responses_streaming.erl").
responses_streaming:run().
```

### streaming_tools

[streaming_tools.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/streaming_tools.erl) · Parse a strict order query from streamed Responses output without running SQL. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/streaming_tools.erl").
streaming_tools:run().
```

### structured_outputs

[structured_outputs.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/structured_outputs.erl) · Solve a linear equation with buffered structured Responses output. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/structured_outputs.erl").
structured_outputs:run().
```

### structured_outputs_tools

[structured_outputs_tools.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/structured_outputs_tools.erl) · Parse a strict order query from buffered Responses output without running SQL. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/structured_outputs_tools.erl").
structured_outputs_tools:run().
```

### websocket

[websocket.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/responses/websocket.erl) · Run three linked inventory questions using local tool results on one socket. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/responses/websocket.erl").
websocket:run().
```

## Realtime

### azure_realtime

[azure_realtime.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/realtime/azure_realtime.erl) · Send text to Azure Realtime until you enter q. Set AZURE_OPENAI_ENDPOINT, OPENAI_API_VERSION, AZURE_OPENAI_API_KEY and AZURE_OPENAI_DEPLOYMENT_NAME. Use a Realtime deployment. Type q to quit. The module shows the local WSS reply to `Hello`.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/realtime/azure_realtime.erl").
azure_realtime:run().
```

### Interactive Realtime

[realtime.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/realtime/realtime.erl) · Send text to Realtime until you enter q. Requires OPENAI_API_KEY and access to the selected model or resource. Enter a line and wait for the reply. Example input on separate lines was Say hello. and q. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/realtime/realtime.erl").
realtime:run().
```

### speech

[speech.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/realtime/speech.erl) · Write a mono WAV from Realtime speech without an audio device. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/realtime/speech.erl").
speech:run().
```

## Live

### audio_transcript

[audio_transcript.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/live/audio_transcript.erl) · Send the mono WAV from speech:run/0 to Live and group transcript events. Requires OPENAI_API_KEY and access to the selected model or resource. Run speech first to create realtime.wav. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/live/audio_transcript.erl").
audio_transcript:run().
```

## Browser

### read_only

[read_only.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/browser/read_only.erl) · Answer a visitor question using only three in-memory museum pages. Requires OPENAI_API_KEY and access to the selected model or resource. This uses the bundled reader-site.json with in-memory navigation and real model calls. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/browser/read_only.erl").
read_only:run().
```

## SDK

[API.md](../docs/API.md) covers direct resource operations and common SDK
primitives. [Public helpers](../docs/HELPERS.md) covers structured parsing,
stream accumulation, Page folds, Body file/lifetime adapters, polling and uploads.

Run commands from the **checkout root**, with the repository-supported Erlang/OTP,
`erl`, `erlc` and `rebar3` available. `mkdir -p` creates the working/output
directories before `erlc` writes compiled modules or the commands write files;
it also creates parent directories such as `_checkout/tmp`.
Local HTTPS/WSS fixtures generate test certificates and keys with Erlang/OTP
`public_key`; the commands, or the invoked local example, write the PEM files
needed by the client. **No separate `openssl` command, manually prepared
certificates or real credentials are needed for these fixture scenarios.**
The optional [own-PEM example](#using-your-own-pem-files) is separate and requires
files supplied by you. See [fixture inputs and cleanup](#fixture-inputs-and-cleanup)
for repository-data prerequisites and files left behind.

The local `responses_create` example checks the raw deletion's `call_summary`
for one HTTP send with retries disabled.

These examples use the default `protocols => [http]`. For HTTP/2-only requests,
add `protocols => [http2]` to the Client options; either `[http, http2]` or
`[http2, http]` permits ALPN fallback and shares the same normalized pool identity.
For copies, use `openai:copy(Client, #{protocols => [http, http2]})`. WSS requires
`http`, and trusted HTTP adapters currently require `[http]`; see
[transport selection](../docs/API.md#transport-extensions).

### Local example catalogue

Start with [Client lifecycle](#client-lifecycle): [api_key:run/0](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/api_key.erl) needs no server
or real key. For a first real request use the [README usage](../README.md#usage).
The commands below run from the repository checkout root. Fixture scenarios need
this checkout, its test profile and repository test data; they are not standalone
Hex-package examples or cloud E2E checks. Each section supplies its exact command
and any additional prerequisites. Real endpoints require explicit configuration.

| Task | Module(s) | Local / API | Prerequisites | Run command |
|---|---|---|---|---|
| Run the same Chat prompt across servers and gateways | [local_inference.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/local_inference.erl) | Local HTTP | One configured server or gateway and a loaded chat model | [Run](#local-servers-and-gateways) |
| Local inference | [ollama.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/ollama.erl) | Local HTTP | Ollama and two local models | [Run](#local-ollama) |
| Client configuration (start here) | [api_key.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/api_key.erl), [api_key_provider.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/api_key_provider.erl) | Local; no HTTP | None | [Run](#client-lifecycle) |
| Organization administration | [admin_organization.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/admin_organization.erl) | Local public API fixture | Test profile/Cowboy | [Run](#organization-administration) |
| Platform resources | [platform_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/platform_resources.erl) | Local public API fixture | Test profile/Cowboy | [Run](#platform-resources) |
| Vector stores | [vector_stores.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/vector_stores.erl) | Local public API fixture | Test profile/Cowboy | [Run](#vector-stores) |
| Audio, images and uploads | [audio_media.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/audio_media.erl), [images_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/images_stream.erl), [uploads_chunked.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/uploads_chunked.erl) | Local public API fixture | Test profile/repository media data | [Run](#media-resources) |
| Capture/WAV upload and speech playback | [audio_http_sources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/audio_http_sources.erl) | Local public API/TLS fixture; synthetic audio callbacks | Current checkout/test profile/Cowboy; no device | [Run](#local-audio-http-roundtrip) |
| Structured parsing | [structured_parse.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/structured_parse.erl) | Local public API fixture | Test profile/Cowboy | [Run](#buffered-structured-parsing) |
| Files, Models, Embeddings, Moderations | [basic_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/basic_resources.erl) | Local public API fixture | Test profile/Cowboy | [Run](#basic-resources) |
| Multipart sources | [multipart_upload.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/multipart_upload.erl) | Local public API fixture | Test profile/repository data | [Run](#multipart-upload) |
| Lazy pagination | [pagination.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/pagination.erl) | Local public API fixture | Test profile/Cowboy | [Run](#pagination) |
| HTTP body reads/files | [http_body.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/http_body.erl) | Local public API fixture | Test profile/writable output directory | [Run](#lazy-http-body) |
| Chat and typed streams | [chat_completions.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/chat_completions.erl), [chat_completions_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/chat_completions_stream.erl) | Local public API fixture | Test profile/Cowboy | [Run](#chat-completions) |
| Responses SSE | [responses_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/responses_stream.erl) | Local public API fixture | Test profile/Cowboy | [Run](#responses-sse) |
| Webhook signatures | [webhook_signature.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/webhook_signature.erl) | Local; no HTTP | None | [Run](#local-webhook-verification) |
| Raw WSS | [realtime_raw.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/realtime_raw.erl) | Local public API fixture | Test profile/TLS fixture | [Run](#local-raw-realtime-wss) |
| Typed WSS, Responses lane and transcript display | [websocket_workflows.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/websocket_workflows.erl) | Local public API/TLS fixture; no inference/device | Current checkout/test profile/Cowboy | [Run](#local-typed-websocket-workflows) |
| Credential providers | [providers.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/providers.erl) | Local public API fixture | Test profile/Cowboy | [Run](#local-provider-and-subject-authentication) |
| Azure/legacy Bedrock adapters | [providers:run_clients/2](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/providers.erl) | Local public API fixture | Current checkout/test profile/Cowboy | [Run](#provider-client-adapters) |
| X.509 and Google file flow | [workload_identity.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/workload_identity.erl) | Local constructors/fixture | Test profile; generated test PEMs | [Run](#local-protected-x509-and-google-file-flow) |
| Sequential/concurrent requests | [public_requests.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/public_requests.erl) | Local public API fixture | Test profile/Cowboy | [Run](#sequential-and-concurrent-public-requests) |
| Stored Responses | [responses_create.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/responses_create.erl) | Local public API fixture | Test profile/Cowboy | [Run](#stored-responses-lifecycle) |
| Load your own TLS files (optional) | [api_key.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/api_key.erl) | Local; no HTTP | Client lifecycle build steps and your three PEM paths | [Run](#using-your-own-pem-files) |
| Admin request security | [public_requests.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/public_requests.erl) | Local public API fixture | Test profile/Cowboy | [Run](#local-admin-security) |
| Count, compact, cancel | [response_operations.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/response_operations.erl) | Local public API fixture | Test profile/Cowboy | [Run](#count-compaction-and-background-cancellation) |
| Agents workflows | [agents.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/agents.erl) | Local public API fixture | Test profile and repository reference data | [Run](#agents-workflows) |
| Browser callbacks | [browser_callbacks.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/browser_callbacks.erl) | Local callback driver | No browser or credentials | [Run](#browser-callbacks) |
| Capture and playback | [audio_callbacks.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/audio_callbacks.erl) | Synthetic audio callbacks | No audio device | [Run](#application-audio-callbacks) |

### Local servers and gateways

Follow the [integration guides](../docs/integrations/overview.md) to start a server on the same private Docker network as Erlang. Compile [local_inference.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/local_inference.erl) from the repository root.

```sh
rebar3 compile
mkdir -p _checkout/tmp/local
erlc -Werror -o _checkout/tmp/local examples/sdk/local_inference.erl
erl -pa _checkout/tmp/local _build/default/lib/*/ebin
```

Run only the call for the server you started. Switch routes by changing the URL and model name.

```erlang
% Ollama
local_inference:ask(<<"http://ollama:11434/v1">>, <<"qwen2.5:0.5b">>).

% llama.cpp
local_inference:ask(<<"http://llama:8080/v1">>, <<"local-chat">>).

% LiteLLM with Ollama
local_inference:ask(<<"http://lite:4000/v1">>, <<"local-chat">>).

% Bifrost with Ollama
local_inference:ask(<<"http://bifrost:8080/openai">>, <<"ollama/qwen2.5:0.5b">>).

% vLLM
local_inference:ask(<<"http://vllm:8000/v1">>, <<"local-chat">>).

% LM Studio
local_inference:ask(<<"http://studio:1234/v1">>, <<"local-chat">>).
```

The Chat prompt returned `<<"4">>` on all six routes with Qwen2.5 0.5B. The example uses a placeholder key, disables retries and closes the client even on failure.

### Local Ollama

Start Ollama and [pull the two models](../docs/integrations/ollama.md#prerequisites). The example uses the placeholder `ollama` and defaults to `http://localhost:11434/v1`. For a separate container on the same private network, set `OLLAMA_BASE_URL=http://ollama:11434/v1` before starting Erlang, replacing `ollama` with the server's service name. Use a trusted endpoint because HTTP exposes prompts and responses.

```sh
rebar3 compile
mkdir -p _checkout/tmp/ollama
erlc -Werror -o _checkout/tmp/ollama examples/sdk/ollama.erl
erl -pa _checkout/tmp/ollama _build/default/lib/*/ebin
```

Run these calls in the Erlang shell. Each opens and closes its own client.

```erlang
ollama:models().
ollama:chat().
ollama:stream().
ollama:responses().
ollama:completions().  % Deprecated Legacy Completions
ollama:embeddings().
```

With Ollama 0.40.26 the server listed `all-minilm:22m` and `qwen2.5:0.5b`. Chat, Responses and Legacy Completions returned `<<"4">>`. Streaming printed `4` and returned `ok`. The embedding vector had 384 elements.

### Local typed WebSocket workflows

[websocket_workflows.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/websocket_workflows.erl) uses the public typed Realtime builder, a Responses
session/lane and timed Live display grouper against local Cowboy with generated
OTP TLS certificates. No real credentials, cloud requests, devices or model
inference are used. Requires the current checkout and test profile. All owned
connections, groupers, sessions and fixtures close in `after`; compiled example
BEAM remains under `_checkout/tmp/websocket-example`.

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/websocket-example
erlc -Werror -o _checkout/tmp/websocket-example examples/sdk/websocket_workflows.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/websocket-example -eval '
ok = websocket_workflows:run_local(),
halt().
'
```

See [protocol API](../docs/API.md#typed-websocket-protocols) and
[workflows/lifecycle](../docs/HELPERS.md#websocket-workflows).

### Organization administration

[admin_organization.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/admin_organization.erl) uses fake credentials and controlled
local Cowboy: own Group create/rename/readback/delete/404, next-cursor Pages,
preexisting read-only composite binding and a usage Body parsed after `openai:close/1`
and finally released. It reads no admin key and makes no real grants/org changes.

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/admin-example
erlc -Werror -o _checkout/tmp/admin-example examples/sdk/admin_organization.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/admin-example -eval '
ok = admin_organization:run_local(),
halt().
'
```

### Platform resources

[platform_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/platform_resources.erl) uses public Conversation/Page,
repeated raw parse and Container binary Body APIs against local trusted Cowboy.
It creates no remote objects. Run it with fake credentials:

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/platform-example
erlc -Werror -o _checkout/tmp/platform-example examples/sdk/platform_resources.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/platform-example -eval '
{ok, _} = application:ensure_all_started(cowboy),
MakeResponseStep = fun(ResponseBody) ->
    #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_example">>
            },
            body => ResponseBody
        }
    }
end,
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/conversations/conv-local">> => [
            MakeResponseStep(<<"{\"id\":\"conv-local\",\"metadata\":{}}">>)
        ],
        <<"/v1/conversations/conv-local/items">> => [
            MakeResponseStep(<<"{\"data\":[],\"has_more\":false}">>)
        ],
        <<"/v1/containers/cntr-local/files/file-local/content">> => [
            MakeResponseStep(<<"downloaded bytes">>)
        ]
    }
}),
CAFile = "_checkout/tmp/platform-example/ca.pem",
ok = file:write_file(
    CAFile,
    public_key:pem_encode([
        {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
     || Certificate <- maps:get(cacerts, Fixture)
    ])
),
try
    ok = platform_resources:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture)
end,
halt().
'
```

</details>

### Vector stores

[vector_stores.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/vector_stores.erl) demonstrates a Page, repeated raw parse,
metadata and a search Body retained after `openai:close/1` and released in `after`.
Upload helpers validate parent IDs before opening the source and preserve the
calling process's application messages/monitors. Keep acknowledged File IDs from
upload_summary for manual cleanup after a post-upload error; no rollback is implied.
Run against local Cowboy with fake credentials; it does not create remote objects:

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/vector-example
erlc -Werror -o _checkout/tmp/vector-example examples/sdk/vector_stores.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/vector-example -eval '
{ok, _} = application:ensure_all_started(cowboy),
MakeResponseStep = fun(ResponseBody) ->
    #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => ResponseBody
        }
    }
end,
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/vector_stores">> => [MakeResponseStep(<<"{\"data\":[],\"has_more\":false}">>)],
        <<"/v1/vector_stores/vs-fixture">> => [MakeResponseStep(<<"{\"id\":\"vs-fixture\"}">>)],
        <<"/v1/vector_stores/vs-fixture/search">> => [
            MakeResponseStep(
                <<"{\"data\":[{\"file_id\":\"file-fixture\",\"score\":1.0,\"content\":[{\"type\":\"text\",\"text\":\"violet-17\"}]}]}">>
            )
        ]
    }
}),
CAFile = "_checkout/tmp/vector-example/ca.pem",
ok = file:write_file(
    CAFile,
    public_key:pem_encode([
        {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
     || Certificate <- maps:get(cacerts, Fixture)
    ])
),
try
    ok = vector_stores:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture)
end,
halt().
'
```

</details>

### Media resources

[audio_media.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/audio_media.erl), [images_stream.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/images_stream.erl),
[uploads_chunked.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/uploads_chunked.erl) use only
public resources, a fake key and a local trusted Cowboy fixture. Audio records and voice consent are not fabricated for
real service use. Raw binary parse is repeatable; SSE raw parse shares one cursor;
Body is always released, streams closed, and Client closed after operations.

Run all three locally (no real API requests):

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/media-examples
erlc -Werror -o _checkout/tmp/media-examples examples/sdk/audio_media.erl examples/sdk/images_stream.erl examples/sdk/uploads_chunked.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/media-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
ReadFixture = fun(FixtureName) ->
    {ok, FixtureBytes} = file:read_file(filename:join("test/openai_media_SUITE_data", FixtureName)),
    FixtureBytes
end,
EncodeJSON = fun(JSONValue) -> iolist_to_binary(json:encode(JSONValue)) end,
MakeResponseStep = fun(Method, ResponseBody, Type) ->
    #{
        expect => #{method => Method},
        response => #{status => 200, headers => #{<<"content-type">> => Type}, body => ResponseBody}
    }
end,
MakeJSONStep = fun(Method, JSONValue) ->
    MakeResponseStep(Method, EncodeJSON(JSONValue), <<"application/json">>)
end,
Events = json:decode(ReadFixture("07-image-sse.json")),
SSEBytes = iolist_to_binary([[<<"data: ">>, EncodeJSON(Event), <<"\n\n">>] || Event <- Events]),
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/audio/speech">> => [
            MakeResponseStep(<<"POST">>, ReadFixture("speech.wav"), <<"audio/wav">>)
        ],
        <<"/v1/audio/transcriptions">> => [
            MakeResponseStep(
                <<"POST">>, ReadFixture("03-transcription.json"), <<"application/json">>
            )
        ],
        <<"/v1/images/generations">> => [
            MakeResponseStep(<<"POST">>, SSEBytes, <<"text/event-stream">>)
        ],
        <<"/v1/uploads">> => [MakeJSONStep(<<"POST">>, #{id => <<"upload_local">>})],
        <<"/v1/uploads/upload_local/parts">> => [
            MakeJSONStep(<<"POST">>, #{id => <<"part_local">>})
        ],
        <<"/v1/uploads/upload_local/complete">> => [
            MakeJSONStep(<<"POST">>, #{id => <<"upload_local">>, file => #{id => <<"file_local">>}})
        ],
        <<"/v1/files/file_local">> => [
            MakeJSONStep(<<"DELETE">>, #{id => <<"file_local">>, deleted => true})
        ]
    }
}),
CAFile = "_checkout/tmp/media-examples/fixture-ca.pem",
try
    ok = file:write_file(
        CAFile,
        public_key:pem_encode([
            {list_to_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ])
    ),
    BaseURL = <<(maps:get(url, Fixture))/binary, "v1">>,
    ok = audio_media:run(BaseURL, CAFile),
    ok = images_stream:run(BaseURL, CAFile),
    ok = uploads_chunked:run(BaseURL, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    file:delete(CAFile)
end,
halt().
'
```

</details>

See [API](../docs/API.md#media-resources) and
[contract/mapping](../docs/CONTRACTS.md#resource-specific-behavior). The convenience
chunked helper is covered by public CT; it has no automatic remote cancel on
failure. The low-level example retains IDs for explicit cleanup attempts.

### Buffered structured parsing

[structured_parse.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/structured_parse.erl) shows normal Chat, beta lazy Body
and Responses parsed-raw with explicit schema/application validation, separate
derived values and repeated cached parse. New parsed-raw returns Body: release
it in try/after. It never executes tools. Run this local fake-key example:

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/structured_parse.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
  _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
ReadFixture = fun(FixtureName) ->
    {ok, FixtureBytes} = file:read_file(
        filename:join("test/openai_parsing_SUITE_data", FixtureName)
    ),
    FixtureBytes
end,
MakeResponseStep = fun(ResponseBody) ->
    #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => ResponseBody
        }
    }
end,
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/chat/completions">> => [
            MakeResponseStep(ReadFixture("chat-text.json")),
            MakeResponseStep(ReadFixture("chat-text.json"))
        ],
        <<"/v1/responses">> => [MakeResponseStep(ReadFixture("responses-tool.json"))]
    }
}),
CAFile = <<"_checkout/tmp/structured-example-ca.pem">>,
try
    ok = file:write_file(
        CAFile,
        public_key:pem_encode([
            {list_to_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ])
    ),
    ok = structured_parse:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    file:delete(CAFile)
end,
halt().
'
```

</details>

See [parsing helpers](../docs/HELPERS.md#buffered-structured-parsing) and
[cache/validation contracts](../docs/CONTRACTS.md#structured-parsing).

### Basic resources

[basic_resources.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/basic_resources.erl) runs read-only Models, a tiny embedding,
harmless moderation and an owned Files lifecycle using public resource methods.
It shows explicit native map serialization, repeatable raw parse and a Body file
download. The recipe below uses a fake key and controlled Cowboy only; it is not
a cloud smoke and never deletes a model or submits a batch.

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/basic_resources.erl
OPENAI_CUSTOM_HEADERS='' ERL_CRASH_DUMP_SECONDS=0 erl -noshell -pa _build/test/lib/*/ebin \
  -pa _build/test/lib/openai/test _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
ReadFixture = fun(Name) ->
    {ok, FixtureBytes} = file:read_file(
        filename:join("test/openai_basic_resources_SUITE_data", Name)
    ),
    FixtureBytes
end,
MakeResponseStep = fun(Status, Body) ->
    #{
        response => #{
            status => Status,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_example">>
            },
            body => iolist_to_binary(Body)
        }
    }
end,
FileID = <<"file_fixture">>,
Input =
    <<"{\"custom_id\":\"sdk-smoke\",\"method\":\"POST\",\"url\":\"/v1/embeddings\",\"body\":{\"model\":\"text-embedding-3-small\",\"input\":\"SDK smoke\"}}\n">>,
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/models">> => [MakeResponseStep(200, ReadFixture("models.json"))],
        <<"/v1/models/text-embedding-3-small">> => [
            MakeResponseStep(200, ReadFixture("model.json"))
        ],
        <<"/v1/embeddings">> => [MakeResponseStep(200, ReadFixture("embedding.json"))],
        <<"/v1/moderations">> => [MakeResponseStep(200, ReadFixture("moderation.json"))],
        <<"/v1/files">> => [MakeResponseStep(200, ReadFixture("file.json"))],
        <<"/v1/files/", FileID/binary>> => [
            MakeResponseStep(200, ReadFixture("file.json")),
            MakeResponseStep(
                200, json:encode(#{id => FileID, object => <<"file">>, deleted => true})
            ),
            MakeResponseStep(404, <<"{\"error\":{\"message\":\"missing\"}}">>)
        ],
        <<"/v1/files/", FileID/binary, "/content">> => [MakeResponseStep(200, Input)]
    }
}),
CAFile = <<"_checkout/tmp/basic-example-ca.pem">>,
UploadPath = <<"_checkout/tmp/basic-example.jsonl">>,
try
    ok = file:write_file(
        CAFile,
        public_key:pem_encode([
            {list_to_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ])
    ),
    ok = file:write_file(UploadPath, Input),
    ok = basic_resources:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile, UploadPath),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    file:delete(CAFile),
    file:delete(UploadPath),
    file:delete("_checkout/tmp/basic-download.bin")
end,
halt().
'
```

</details>

### Multipart upload

[multipart_upload.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/multipart_upload.erl) sends an SDK-owned file through
`openai:post/3`, parses the raw JSON twice, then confirms DELETE and GET404.
It also provides `producer/1`, an explicit callback/reset/close alternative.
The example uses a fake key and the local fixture through the generic Client;
it does not assume that an upload purpose permits content downloads.

Run from the repository root on OTP27+:

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/multipart_upload.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _build/test/lib/openai/test _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
MakeResponseStep = fun(Status, Body) ->
    #{
        response => #{
            status => Status,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_example">>
            },
            body => Body
        }
    }
end,
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/files">> => [MakeResponseStep(200, <<"{\"id\":\"file_fixture\",\"bytes\":20}">>)],
        <<"/v1/files/file_fixture">> => [
            MakeResponseStep(200, <<"{\"id\":\"file_fixture\",\"deleted\":true}">>),
            MakeResponseStep(404, <<"{\"error\":{\"message\":\"missing\"}}">>)
        ]
    }
}),
CAFile = <<"_checkout/tmp/multipart-example-ca.pem">>,
InputPath = <<"_checkout/tmp/multipart-example.txt">>,
try
    ok = file:write_file(
        CAFile,
        public_key:pem_encode([
            {list_to_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ])
    ),
    ok = file:write_file(InputPath, <<"SDK multipart smoke\n">>),
    ok = multipart_upload:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile, InputPath),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    file:delete(CAFile),
    file:delete(InputPath)
end,
halt().
'
```

</details>

### Pagination

[pagination.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/pagination.erl) uses public Chat list/next Page calls, an early
item fold and repeated raw parse without HTTP replay. This local example uses
two synthetic pages and a fake key; it does not create or modify stored objects.
Its metadata and items remain ordinary immutable values. No tool/framework is required.

Run from the repository root on OTP 27+:

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/pagination.erl test/openai_https_fixture.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
MakePageStep = fun(CompletionID, HasMore) ->
    #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => iolist_to_binary(
                json:encode(#{
                    <<"object">> => <<"list">>,
                    <<"data">> => [#{<<"id">> => CompletionID}],
                    <<"has_more">> => HasMore
                })
            )
        }
    }
end,
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/chat/completions">> => [
            MakePageStep(<<"first">>, true), MakePageStep(<<"last">>, false)
        ]
    }
}),
CAFile = <<"_checkout/tmp/page-example-ca.pem">>,
try
    ok = file:write_file(
        CAFile,
        public_key:pem_encode([
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ])
    ),
    ok = pagination:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().
'
```

</details>

See [Page API](../docs/API.md#pagination-and-list-resources) and
[pagination rules](../docs/CONTRACTS.md#pagination).

### Lazy HTTP body

[http_body:run/3](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/http_body.erl) shows cached read/parse, line iteration, decoded file writing,
Page values after release and an early byte fold. Only public API, fake key,
local synthetic JSON; no OpenAI calls. Run from the repository root:

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/http_body.erl test/openai_https_fixture.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
MakeResponseStep = fun(Bytes) ->
    #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => Bytes
        }
    }
end,
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/models">> => [
            MakeResponseStep(<<"{\"data\":[]}">>), MakeResponseStep(<<"{\"data\":[]}">>)
        ],
        <<"/v1/chat/completions">> => [MakeResponseStep(<<"{\"data\":[],\"has_more\":false}">>)]
    }
}),
CAFile = "_checkout/tmp/client-examples/body-ca.pem",
ok = file:write_file(
    CAFile,
    public_key:pem_encode(
        [
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ]
    )
),
try
    ok = http_body:run(
        <<(maps:get(url, Fixture))/binary, "v1">>,
        list_to_binary(CAFile),
        "_checkout/tmp/client-examples/body-output.json"
    ),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().
'
```

</details>

See [Body API](../docs/API.md#lazy-http-bodies) and
[ownership/cache rules](../docs/CONTRACTS.md#body-cache-close-and-release).

### Chat Completions

[chat_completions:run/2](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/chat_completions.erl) demonstrates public create/retrieve/update/delete against
a controlled local stored object. This fixture is not evidence that a real
account stores Chat Completions. [chat_completions_stream:run/2](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/chat_completions_stream.erl) demonstrates
raw cursor identity, typed response_format and strict function arguments;
callbacks validate values but no function is executed. The SSE fixtures are
sanitized captures. Both examples use fake keys and close clients/cursors.
The streaming example prints content deltas, partial/final parsed content,
tool arguments with their parsed values, and the final completion map. It maps
the pinned `examples/parsing_stream.py` and `examples/parsing_tools_stream.py`
flow to explicit Erlang schemas and application validators.

Run from the repository root on OTP 27+; no external requests or paid generation:

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/chat_completions.erl examples/sdk/chat_completions_stream.erl
erlc -Werror -o _checkout/tmp/client-examples test/openai_https_fixture.erl
erl -noshell -pa _build/test/lib/*/ebin -pa _build/test/lib/openai/test \
  -pa _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
ReadFixture = fun(Name) ->
    {ok, Bytes} = file:read_file(filename:join("test/openai_chat_SUITE_data", Name)),
    Bytes
end,
BufferedResponseBytes = ReadFixture("buffered.json"),
CompletionID = maps:get(<<"id">>, json:decode(BufferedResponseBytes)),
MakeJSONStep = fun(Body) ->
    #{
        response => #{
            status => 200,
            body => iolist_to_binary(Body),
            headers => #{<<"content-type">> => <<"application/json">>}
        }
    }
end,
MakeSSEStep = fun(Body) ->
    #{
        response => #{
            status => 200,
            body => Body,
            headers => #{<<"content-type">> => <<"text/event-stream">>}
        }
    }
end,
DeletedResponseBytes = json:encode(#{
    <<"id">> => CompletionID, <<"object">> => <<"chat.completion.deleted">>, <<"deleted">> => true
}),
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/chat/completions">> => [
            MakeJSONStep(BufferedResponseBytes),
            MakeSSEStep(ReadFixture("text.sse")),
            MakeSSEStep(ReadFixture("structured.sse")),
            MakeSSEStep(ReadFixture("function.sse"))
        ],
        <<"/v1/chat/completions/", CompletionID/binary>> => [
            MakeJSONStep(BufferedResponseBytes),
            MakeJSONStep(BufferedResponseBytes),
            MakeJSONStep(DeletedResponseBytes)
        ]
    }
}),
CAFile = <<"_checkout/tmp/chat-example-ca.pem">>,
try
    ok = file:write_file(
        CAFile,
        public_key:pem_encode([
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ])
    ),
    BaseURL = <<(maps:get(url, Fixture))/binary, "v1">>,
    ok = chat_completions:run(BaseURL, CAFile),
    ok = chat_completions_stream:run(BaseURL, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().
'
```

</details>

See [Chat API](../docs/API.md#chat-completions) for signatures and result handling,
and [CONTRACTS](../docs/CONTRACTS.md#chat-and-media-streams) for
partial JSON, validation and EOF distinctions.

### Responses SSE

[responses_stream:run/2](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/responses_stream.erl) makes four local public API requests: ordinary helper,
raw stream with repeated parse of the same cursor, typed text_format with an
application validator, and high-level retrieve with starting_after=5. The
fixture supplies a pre-existing stored response and a keepalive preamble; no
stored cloud resource is created. See [API examples](../docs/API.md#raw-streaming).
This command uses a fake key, with no external requests or paid generations:

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/responses_stream.erl
erl -noshell -pa _build/test/lib/*/ebin -pa _build/test/lib/openai/test \
  -pa _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
{ok, TextSSEBytes} = file:read_file("test/openai_sse_SUITE_data/text.sse"),
{ok, TypedSSEBytes} = file:read_file("test/openai_sse_SUITE_data/structured.sse"),
{ok, KeepaliveSSEBytes} = file:read_file("test/openai_sse_SUITE_data/keepalive.sse"),
MakeResponseStep = fun(Body) ->
    #{
        expect => #{method => <<"POST">>},
        response => #{
            status => 200,
            body => Body,
            headers => #{<<"content-type">> => <<"text/event-stream">>}
        }
    }
end,
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/responses">> => [
            MakeResponseStep(TextSSEBytes),
            MakeResponseStep(TextSSEBytes),
            MakeResponseStep(TypedSSEBytes)
        ],
        <<"/v1/responses/fixture-response">> => [
            #{
                expect => #{method => <<"GET">>, query => <<"stream=true">>},
                response => #{
                    status => 200,
                    body => <<KeepaliveSSEBytes/binary, TextSSEBytes/binary>>,
                    headers => #{<<"content-type">> => <<"text/event-stream">>}
                }
            }
        ]
    }
}),
CAFile = <<"_checkout/tmp/sse-example-ca.pem">>,
try
    ok = file:write_file(
        CAFile,
        public_key:pem_encode([
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ])
    ),
    ok = responses_stream:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().
'
```

</details>

Run from the repository root with Erlang/OTP 27+ and rebar3. These examples use
fake keys and only public Client functions. Lifecycle examples make no network
requests; the public request and Responses examples below contact only a local Cowboy fixture.
No environment key is required. Each example closes its Client in `try/after`.

### Local webhook verification

The checkout example also exercises `openai_webhooks:unwrap/3` and retains
original bytes in an immutable Response. It signs synthetic data locally;
no public receiver, real key or authentic
OpenAI delivery is involved. No remote objects are created.

This example signs synthetic bytes and verifies them through the public API,
including an override, tampering and verification after Client close. It makes
no network request and is not evidence of an authentic OpenAI webhook delivery.
In an HTTP receiver, pass the original body bytes and received signature headers.
No JSON parse/re-encode is needed. See [API](../docs/API.md#webhooks).

```sh
rebar3 compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/webhook_signature.erl
erl -noshell -pa _build/default/lib/*/ebin -pa _checkout/tmp/client-examples -s webhook_signature run -s init stop
```

### Local raw Realtime WSS

This uses the existing Cowboy HTTPS/WSS fixture, a fake model/key and its local
CA. It performs raw text/binary echo, including after HTTP Client close, then
closes the Connection. It does not contact OpenAI, parse typed events or generate
content. [Public API](../docs/API.md#realtime-raw-wss),
[example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/realtime_raw.erl).

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/realtime_raw.erl
erl -noshell -pa _build/test/lib/*/ebin -pa _build/test/lib/openai/test \
  -pa _checkout/tmp/client-examples -eval '
{ok, _} = application:ensure_all_started(cowboy),
Fixture = openai_https_fixture:start(),
CAFile = <<"_checkout/tmp/realtime-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
     || Certificate <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = realtime_raw:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().
'
```

</details>

### Local provider and subject authentication

[providers.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/providers.erl) uses supplied Vertex/Bedrock bearer and Bedrock
SigV4 credentials. [workload_identity.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/workload_identity.erl) demonstrates
deferred subject evaluation, explicit shared Auth, cached use, invalidation and
independent Auth/Client close. All credentials, IDs, token responses and API data
below are synthetic. This runs six local GETs and two local token-exchange POSTs;
it does not invoke cloud discovery or contact OpenAI. X.509/native discovery
coverage is not demonstrated by these examples.

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/providers.erl examples/sdk/workload_identity.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
ModelsStep = #{
    response => #{
        status => 200,
        headers => #{<<"content-type">> => <<"application/json">>},
        body => <<"{\"data\":[]}">>
    }
},
TokenStep = #{
    response => #{
        status => 200,
        headers => #{<<"content-type">> => <<"application/json">>},
        body => <<"{\"access_token\":\"fake-openai-token\",\"expires_in\":3600}">>
    }
},
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/models">> => lists:duplicate(6, ModelsStep),
        <<"/oauth/token">> => lists:duplicate(2, TokenStep)
    }
}),
CAFile = <<"_checkout/tmp/client-examples/auth-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
     || Certificate <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    BaseURL = <<(maps:get(url, Fixture))/binary, "v1">>,
    ExchangeURL = <<(maps:get(url, Fixture))/binary, "oauth/token">>,
    ok = providers:run(BaseURL, CAFile),
    ok = workload_identity:run(BaseURL, ExchangeURL, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().
'
```

</details>

### Provider client adapters

This current-checkout example sends two local Responses requests, using
`openai_azure:new/1` and `openai_bedrock:new/1`. It requires the repository test
profile and HTTPS fixture. It does not require cloud credentials or demonstrate
Azure/AWS service access.

The command creates its output directory and test CA PEM before use; the fixture
generates the certificates with Erlang/OTP. The PEM is deleted in `after`;
compiled example BEAM files remain in `_checkout/tmp/provider-client-example`.

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/provider-client-example
erlc -Werror -o _checkout/tmp/provider-client-example examples/sdk/providers.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  _build/test/lib/openai/test _checkout/tmp/provider-client-example -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
ResponseStep = #{
    response => #{
        status => 200,
        headers => #{<<"content-type">> => <<"application/json">>},
        body => <<"{\"id\":\"fixture-response\",\"object\":\"response\",\"output\":[]}">>
    }
},
Fixture = openai_https_fixture:start(#{
    routes => #{<<"/v1/responses">> => [ResponseStep, ResponseStep]}
}),
CAFile = <<"_checkout/tmp/provider-client-example/ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
     || Certificate <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = providers:run_clients(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = file:delete(CAFile),
    ok = openai_https_fixture:stop(Fixture)
end,
ok = application:stop(openai),
halt().
'
```

### Local protected X.509 and Google file flow

This command uses the same Cowboy fixture and controlled CONNECT relay. Eight
HTTP requests stay on loopback: X.509 exchange/API, Google service-account
exchange/API, a shared Google Auth exchange with two independent HTTP clients
and a signed GET from a controlled fake AWS profile.
Certificates and the RSA key are newly generated fake material.
The relay preserves the fixed X.509 auth authority/SNI while routing its TCP
connection locally; peer/hostname and client-certificate verification stay on.
The metadata helper example constructs descriptors only and sends no metadata
request. These are local examples, not authentic cloud evidence.

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/providers.erl examples/sdk/workload_identity.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
FixtureDir = filename:join(
    "_checkout/tmp/client-examples", "auth-" ++ integer_to_list(erlang:system_time(microsecond))
),
ok = filelib:ensure_dir(filename:join(FixtureDir, "placeholder")),
MakeResponseStep = fun(Body) ->
    #{
        response => #{
            status => 200,
            body => Body,
            headers => #{<<"content-type">> => <<"application/json">>}
        }
    }
end,
TokenStep = MakeResponseStep(<<"{\"access_token\":\"fake-access\",\"expires_in\":3600}">>),
X509Fixture = openai_https_fixture:start(#{
    client_auth => true,
    dns_names => ["localhost", "mtls.auth.openai.com"],
    routes => #{
        <<"/oauth/token">> => [TokenStep], <<"/v1/models">> => [MakeResponseStep(<<"{}">>)]
    }
}),
try
    GoogleFixture = openai_https_fixture:start(#{
        routes => #{
            <<"/google/token">> => [TokenStep, TokenStep],
            <<"/v1/models">> => lists:duplicate(4, MakeResponseStep(<<"{}">>))
        }
    }),
    try
        #{port := X509Port} = uri_string:parse(maps:get(url, X509Fixture)),
        ProxyFixture = openai_https_fixture:start(#{
            proxy => #{
                target => maps:get(url, X509Fixture),
                authorities => [
                    <<"mtls.auth.openai.com:443">>,
                    <<"localhost:", (integer_to_binary(X509Port))/binary>>
                ]
            }
        }),
        try
            TLSOptions = maps:get(tls, X509Fixture),
            {KeyType, KeyDER} = proplists:get_value(key, TLSOptions),
            ClientCertFile = filename:join(FixtureDir, "client.pem"),
            ClientKeyFile = filename:join(FixtureDir, "client-key.pem"),
            ok = file:write_file(
                ClientCertFile,
                public_key:pem_encode([
                    {
                        list_to_existing_atom("Certificate"),
                        proplists:get_value(cert, TLSOptions),
                        not_encrypted
                    }
                ])
            ),
            ok = file:write_file(
                ClientKeyFile, public_key:pem_encode([{KeyType, KeyDER, not_encrypted}])
            ),
            ok = workload_identity:run_x509(
                <<(maps:get(url, X509Fixture))/binary, "v1">>,
                #{
                    cacerts => maps:get(cacerts, X509Fixture),
                    certfile => list_to_binary(ClientCertFile),
                    keyfile => list_to_binary(ClientKeyFile)
                },
                #{
                    url => maps:get(url, ProxyFixture),
                    tls => #{cacerts => maps:get(cacerts, ProxyFixture)}
                }
            ),
            CAFile = filename:join(FixtureDir, "google-ca.pem"),
            ok = file:write_file(
                CAFile,
                public_key:pem_encode([
                    {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
                 || Certificate <- maps:get(cacerts, GoogleFixture)
                ])
            ),
            RSAKey = public_key:generate_key({rsa, 2048, 65537}),
            PrivateKeyPEM = public_key:pem_encode([
                public_key:pem_entry_encode(element(1, RSAKey), RSAKey)
            ]),
            ServiceAccountInfo = #{
                <<"type">> => <<"service_account">>,
                <<"client_email">> => <<"fake@example.invalid">>,
                <<"private_key">> => PrivateKeyPEM,
                <<"token_uri">> => <<(maps:get(url, GoogleFixture))/binary, "google/token">>
            },
            ok = providers:run_google(
                <<(maps:get(url, GoogleFixture))/binary, "v1">>,
                list_to_binary(CAFile),
                ServiceAccountInfo
            ),
            ok = providers:run_shared_google(
                <<(maps:get(url, GoogleFixture))/binary, "v1">>,
                list_to_binary(CAFile),
                ServiceAccountInfo
            ),
            PreviousEnvironment = [
                {EnvName, os:getenv(EnvName)}
             || EnvName <- ["AWS_CONFIG_FILE", "AWS_SHARED_CREDENTIALS_FILE"]
            ],
            try
                ConfigFile = filename:join(FixtureDir, "aws-config"),
                SharedFile = filename:join(FixtureDir, "aws-credentials"),
                ok = file:write_file(ConfigFile, <<>>),
                ok = file:write_file(
                    SharedFile,
                    <<"[example]\naws_access_key_id=FAKEACCESS\naws_secret_access_key=fake-secret\n">>
                ),
                true = os:putenv("AWS_CONFIG_FILE", ConfigFile),
                true = os:putenv("AWS_SHARED_CREDENTIALS_FILE", SharedFile),
                ok = providers:run_native_aws(
                    <<(maps:get(url, GoogleFixture))/binary, "v1">>,
                    list_to_binary(CAFile),
                    <<"example">>
                )
            after
                lists:foreach(
                    fun
                        ({EnvName, false}) -> true = os:unsetenv(EnvName);
                        ({EnvName, EnvValue}) -> true = os:putenv(EnvName, EnvValue)
                    end,
                    PreviousEnvironment
                )
            end,
            ok = workload_identity:metadata_descriptors(),
            ok = openai_https_fixture:assert_complete(X509Fixture),
            ok = openai_https_fixture:assert_complete(GoogleFixture)
        after
            ok = openai_https_fixture:stop(ProxyFixture)
        end
    after
        ok = openai_https_fixture:stop(GoogleFixture)
    end
after
    ok = openai_https_fixture:stop(X509Fixture),
    _ = application:stop(openai),
    ok = file:del_dir_r(FixtureDir)
end,
halt().
'
```

</details>

### Client lifecycle

See also [local provider and subject authentication](#local-provider-and-subject-authentication).

```sh
rebar3 compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/api_key.erl examples/sdk/api_key_provider.erl
erl -noshell -pa _build/default/lib/*/ebin -pa _checkout/tmp/client-examples -s api_key run -s init stop
erl -noshell -pa _build/default/lib/*/ebin -pa _checkout/tmp/client-examples -s api_key_provider run -s init stop
```

If rebar3 is available only as a local executable, use `rebar3 compile`.
Compiled examples stay in the ignored directory; dependencies come from the
existing rebar3 build.

- [api_key.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/api_key.erl): supply a ready binary key, derive immutable options, and close
  the shared context through the derived Client; repeated close is safe.
  It also sets a fake admin key and derives a replacement; these are values only,
  without credential evaluation or administration requests.
  Explicit `base_url` overrides environment; the derived URL changes only that
  handle's options, without opening a connection or re-reading URL environment.
  The same example merges `default_headers` and replaces them with
  `set_default_headers`; custom-header environment is read at creation/copy.
  It also supplies `default_query`, merges an override and resets it with
  `set_default_query`; query defaults have no environment variable. The example
  creates/closes handles only; query transmission awaits a public resource API.
  It also configures redirect defaults, certificate-environment selection and a
  fake HTTPS proxy using public options. No proxy listener is needed to run it:
  creation/derivation do not connect. See [TLS settings](../docs/API.md#tls-proxy-and-redirects)
  for local CA and client-certificate PEM configuration.
  It also sets a complete phase `timeout` map, then disables phases in a derived
  handle with an explicit `total_timeout_ms`. These are independent settings;
  the example makes no request and does not demonstrate expiry.
  It also sets `max_retries` and disables retries on the derived handle; actual
  attempt/replay behavior will be demonstrated with a public resource method.
- [api_key_provider.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/api_key_provider.erl): supply a user callback. Creating
  the Client does not evaluate it; this lifecycle-only example makes no request.

### Sequential and concurrent public requests

[public_requests.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/public_requests.erl) makes five GETs against the existing
local models fixture: sequential JSON, same-origin absolute generic/raw plus parse, a fake-key 401,
and two concurrent successful GETs. It prints safe result summaries, waits for
worker termination, and closes the shared Client afterwards, including on error.
There are no real credentials or OpenAI calls. The fixture is test-only.

Run from the project root:

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/public_requests.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
Fixture = openai_https_fixture:start(),
CAFile = <<"_checkout/tmp/public-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
     || Certificate <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = public_requests:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().
'
```

</details>

See the [API reference](../docs/API.md) and [contracts](../docs/CONTRACTS.md).

### Stored Responses lifecycle

[responses_create.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/responses_create.erl) makes a local create, parsed/raw
retrieve and raw delete/parse. Deletion is attempted in after even if retrieval
fails, then Client is closed. A fake key/local CA and sanitized captured bodies
are used; replay is not a new OpenAI generation. The stored ID is never printed.
The example handles a non-JSON successful text result separately: it reports the
fallback without inventing a stored ID. A real create with no usable ID has an
unknown resource outcome; do not automatically repeat it or claim deletion.
`response_operations` similarly requires a model before reading model fields.

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/responses_create.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
{ok, Body} = file:read_file("test/openai_responses_SUITE_data/retrieve.body.json"),
{ok, Ack} = file:read_file("test/openai_responses_SUITE_data/delete.body.json"),
MakeResponseStep = #{
    response => #{
        status => 200,
        body => Body,
        headers => #{
            <<"content-type">> => <<"application/json">>,
            <<"x-request-id">> => <<"local-example-id">>
        }
    }
},
Deleted = #{
    response => #{
        status => 200,
        body => Ack,
        headers => #{<<"content-type">> => <<"application/json">>}
    }
},
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/responses">> => [MakeResponseStep],
        <<"/v1/responses/resp_fixture">> => [MakeResponseStep, MakeResponseStep, Deleted]
    }
}),
CAFile = <<"_checkout/tmp/responses-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
     || Certificate <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = responses_create:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().
'
```

</details>

This command sends nothing to OpenAI. A real store=true POST can be billed and
persists a response: HTTP Client close does not delete it. Streaming and other
resource methods are not demonstrated.

#### Using your own PEM files

This optional configuration-only example does **not** generate certificates.
First perform the build and `erlc` steps in [Client lifecycle](#client-lifecycle),
so `_build/default/lib/*/ebin` and `_checkout/tmp/client-examples/api_key.beam`
are available. The preceding stored-Responses command does not compile `api_key`.
Provide these readable files and export each variable in the shell running `erl`:

| Variable | File you provide |
|---|---|
| `LOCAL_CA_FILE` | PEM CA certificate bundle for `cacertfile` |
| `LOCAL_CLIENT_CERT` | PEM client certificate/chain for `certfile` |
| `LOCAL_CLIENT_KEY` | Matching unencrypted PEM private key for `keyfile`; this example supplies no password |

Use absolute paths or paths relative to the checkout root. Requirements and the
separate encrypted-key password option are described in
[TLS configuration](../docs/API.md#tls-proxy-and-redirects) and
[trust/isolation contracts](../docs/CONTRACTS.md#tls-and-proxy-isolation).
These inputs are user-owned and are neither overwritten nor deleted. They are
not the temporary test PEMs generated by the HTTPS fixture commands above.
With all three variables set, run:

```sh
erl -noshell -pa _build/default/lib/*/ebin -pa _checkout/tmp/client-examples -eval '
ok = api_key:run_tls(
    list_to_binary(os:getenv("LOCAL_CA_FILE")),
    list_to_binary(os:getenv("LOCAL_CLIENT_CERT")),
    list_to_binary(os:getenv("LOCAL_CLIENT_KEY"))
),
halt().
'
```

This loads and validates material and closes the Client. It makes no request;
client-certificate acceptance by a server is covered by the local HTTPS tests.

### Local admin security

The existing [public_requests.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/public_requests.erl) also exports `run_admin/2`:
one generic public GET with explicit admin-only security. Both credentials are
fake; the strict Cowboy scenario verifies the selected Authorization without
printing it. This is not a live admin call, dedicated admin resource or Page API.

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/public_requests.erl examples/sdk/api_key.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/organization/projects">> => [
            #{
                expect => #{
                    method => <<"GET">>,
                    query => <<"limit=1">>,
                    headers => #{<<"authorization">> => <<"Bearer fake-admin-key">>}
                },
                response => #{
                    status => 200,
                    headers => #{<<"content-type">> => <<"application/json">>},
                    body => <<"{\"ok\":true}">>
                }
            }
        ]
    }
}),
CAFile = <<"_checkout/tmp/admin-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
     || Certificate <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = api_key:run(),
    ok = public_requests:run_admin(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().
'
```

</details>

### Count, compaction and background cancellation

[response_operations.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/response_operations.erl) uses public methods with a fake
key/local CA. It counts, parses raw CompactedResponse, creates a local background
Response and requests server cancellation. It prints the actual state, then
attempts deletion in `after` and closes Client. IDs/encrypted content are not
printed. This replay makes no OpenAI calls.

<details>
<summary>Local setup and run command</summary>

```sh
rebar3 as test compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/sdk/response_operations.erl
OPENAI_CUSTOM_HEADERS='' erl -noshell -pa _build/test/lib/*/ebin \
  -pa _checkout/tmp/client-examples -pa _build/test/lib/openai/test -eval '
{ok, _} = application:ensure_all_started(openai),
{ok, _} = application:ensure_all_started(cowboy),
{ok, Count} = file:read_file("test/openai_response_operations_SUITE_data/count.body.json"),
{ok, Compact} = file:read_file("test/openai_response_operations_SUITE_data/compact.body.json"),
{ok, Cancel} = file:read_file("test/openai_response_operations_SUITE_data/cancel.body.json"),
MakeResponseStep = fun(Body) ->
    #{
        response => #{
            status => 200,
            body => Body,
            headers => #{<<"content-type">> => <<"application/json">>}
        }
    }
end,
Fixture = openai_https_fixture:start(#{
    routes => #{
        <<"/v1/responses/input_tokens">> => [MakeResponseStep(Count)],
        <<"/v1/responses/compact">> => [MakeResponseStep(Compact)],
        <<"/v1/responses">> => [MakeResponseStep(Cancel)],
        <<"/v1/responses/resp_fixture/cancel">> => [MakeResponseStep(Cancel)],
        <<"/v1/responses/resp_fixture">> => [MakeResponseStep(<<"ack">>)]
    }
}),
CAFile = <<"_checkout/tmp/operations-example-ca.pem">>,
try
    PEM = public_key:pem_encode([
        {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
     || Certificate <- maps:get(cacerts, Fixture)
    ]),
    ok = file:write_file(CAFile, PEM),
    ok = response_operations:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile),
    ok = openai_https_fixture:assert_complete(Fixture)
after
    ok = openai_https_fixture:stop(Fixture),
    _ = application:stop(openai),
    ok = file:delete(CAFile)
end,
halt().
'
```

</details>

### Fixture inputs and cleanup

Fixture commands require this checkout, the test profile's Cowboy dependencies,
and the repository test helpers on the shown `-pa` paths. In particular,
`openai_https_fixture` comes from [test/openai_https_fixture.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/test/openai_https_fixture.erl);
WSS also uses [openai_wss_fixture_handler](https://github.com/scalicon/openai-erlang/blob/0.2.0/test/openai_wss_fixture_handler.erl),
and the protected X.509 relay uses [openai_connect_fixture](https://github.com/scalicon/openai-erlang/blob/0.2.0/test/openai_connect_fixture.erl).
Where a command compiles a fixture explicitly, it uses that output directory;
otherwise its compiled helpers must be available in `_build/test/lib/openai/test`.
These test modules and data are checkout prerequisites, not part of Hex usage.

The following inputs are already in the repository; retain these directories
when copying a checkout. Other local response/input bytes are created inline by
the commands, including multipart/basic-resource upload files and fake AWS files.

| Scenario | Existing input files |
|---|---|
| Default models fixture (sequential/concurrent requests) | [test/openai_http_SUITE_data](https://github.com/scalicon/openai-erlang/tree/0.2.0/test/openai_http_SUITE_data): `success.body.json`, `invalid-key.body.json`, `fixture-headers.json`; the fixture resolves this directory beside its compiled module |
| Media | [test/openai_media_SUITE_data](https://github.com/scalicon/openai-erlang/tree/0.2.0/test/openai_media_SUITE_data): `speech.wav`, `03-transcription.json`, `07-image-sse.json` |
| Buffered parsing | [test/openai_parsing_SUITE_data](https://github.com/scalicon/openai-erlang/tree/0.2.0/test/openai_parsing_SUITE_data): `chat-text.json`, `responses-tool.json` |
| Basic resources | [test/openai_basic_resources_SUITE_data](https://github.com/scalicon/openai-erlang/tree/0.2.0/test/openai_basic_resources_SUITE_data): `models.json`, `model.json`, `embedding.json`, `moderation.json`, `file.json` |
| Chat | [test/openai_chat_SUITE_data](https://github.com/scalicon/openai-erlang/tree/0.2.0/test/openai_chat_SUITE_data): `buffered.json`, `text.sse`, `structured.sse`, `function.sse` |
| Responses SSE | [test/openai_sse_SUITE_data](https://github.com/scalicon/openai-erlang/tree/0.2.0/test/openai_sse_SUITE_data): `text.sse`, `structured.sse`, `keepalive.sse` |
| Stored Responses | [test/openai_responses_SUITE_data](https://github.com/scalicon/openai-erlang/tree/0.2.0/test/openai_responses_SUITE_data): `retrieve.body.json`, `delete.body.json` |
| Count/compact/cancel | [test/openai_response_operations_SUITE_data](https://github.com/scalicon/openai-erlang/tree/0.2.0/test/openai_response_operations_SUITE_data): `count.body.json`, `compact.body.json`, `cancel.body.json` |

All commands create their output directories before the relevant `erlc` or file
writes. The protected-auth recipe additionally uses `filelib:ensure_dir/1` for
its unique `auth-*` subdirectory before writing PEM/config files. Rebar3 manages
its own `_build` directories. The optional own-PEM command instead requires the
earlier Client lifecycle build and the three existing input files described above.

| Output | Cleanup in the documented commands |
|---|---|
| Example `.beam` files and their `_checkout/tmp/*` output directories | Remain for reuse; no automatic directory cleanup |
| `_checkout/tmp/admin-example/ca.pem`, `platform-example/ca.pem`, `vector-example/ca.pem` | Remain; stopping these fixtures does not delete their exported CA files |
| Other exported fixture CA PEMs | The corresponding `after` blocks call `file:delete/1`, including `media-examples/fixture-ca.pem` and `client-examples/body-ca.pem` |
| `basic-example.jsonl`, `basic-download.bin`, `multipart-example.txt` under `_checkout/tmp` | The corresponding `after` blocks delete the generated upload/download files |
| `_checkout/tmp/client-examples/body-output.json` | Remains as the HTTP Body file-helper result |
| `_checkout/tmp/client-examples/auth-*` | The protected-auth `after` block removes the whole generated directory, including `client.pem`, `client-key.pem`, `google-ca.pem` and fake AWS files; the generated service-account RSA key is held in memory |
| Your own PEM inputs | Remain untouched; the configuration-only example creates no output file |

These describe cleanup statements, not a fresh execution result. Cleanup can
leave files if setup fails before reaching its `after`, cleanup itself fails, or
the VM is interrupted. Compiled `_build` artifacts also remain. Local teardown
does not establish cloud cleanup; these fixture commands create no real API objects.

### Agents workflows

[agents:run_local/0](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/agents.erl) uses the repository HTTPS fixture, fake credentials and saved
offline reference event data. Run from the checkout root after test-profile compile;
no cloud permission or API key is needed. [agents:run/2](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/agents.erl) instead requires a caller-owned
idle Agents session and can submit billable work; it is not run by the local command.
Local close does not delete or cancel remote resources.

```sh
mkdir -p _checkout/examples/agents
rebar3 as test compile
erlc -Werror -o _checkout/examples/agents examples/sdk/agents.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
    _checkout/examples/agents -eval 'ok = agents:run_local(), halt().'
```

Test certificates are generated in memory by the existing fixture; no manual PEM
or OpenSSL step is required. Compiled example BEAM remains in `_checkout/examples/agents`.
See [Agents helper contracts](../docs/HELPERS.md#agents-workflows).

### Browser callbacks

[browser_callbacks:run/0](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/browser_callbacks.erl) is a standalone local callback example. It uses fake
credentials and a synthetic `state/0` callback: no browser, HTTP, script, device
or file transfer runs. Commands are from the checkout root; compiled BEAM stays
in the directory created below. The example closes its toolset and Client and
leaves application shutdown to the embedding caller.

```sh
mkdir -p _checkout/examples/browser-callbacks
rebar3 compile
erlc -Werror -o _checkout/examples/browser-callbacks examples/sdk/browser_callbacks.erl
erl -noshell -pa _build/default/lib/*/ebin _checkout/examples/browser-callbacks \
    -eval 'Output = browser_callbacks:run(), io:format("~p~n", [Output]), halt().'
```

See [Browser callback contracts](../docs/HELPERS.md#browser-callback-toolsets).

### Application audio callbacks

The local module `examples/sdk/audio_callbacks.erl` captures two synthetic PCM16 frames,
encodes WAV and acknowledges padded float32 playback through application callbacks.
It opens no device and makes no HTTP request. Run from the checkout root with the
SDK compiled locally; no credentials or PEM files are needed:

```sh
mkdir -p _checkout/example-beam
rebar3 compile
erlc -Werror -o _checkout/example-beam examples/sdk/audio_callbacks.erl
erl -noshell -pa _build/default/lib/*/ebin _checkout/example-beam \
  -eval 'io:format("~p~n", [audio_callbacks:run()]), halt().'
```

The example releases both handles and the Client. Its compiled BEAM remains in
`_checkout/example-beam`; no audio file is written. These callbacks demonstrate
the [application-driver contract](../docs/API.md#audio-application-drivers),
not native microphone/speaker integration.

### Local audio HTTP roundtrip

[audio_http_sources:run/0](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/audio_http_sources.erl) records two synthetic PCM frames, uploads the WAV tuple
through the public transcription API and plays public speech normal/raw/Body
results through the public audio API. Four HTTPS requests go only to the local
fixture with fake credentials. This needs the checkout and test profile, not a
device, real API key or external service. Test TLS certificates are generated by
Erlang/OTP in memory; no PEM input or OpenSSL preparation is needed.

```sh
mkdir -p _checkout/examples/audio-http
rebar3 as test compile
erlc -Werror -o _checkout/examples/audio-http examples/sdk/audio_http_sources.erl
erl -noshell -pa _build/test/lib/*/ebin _build/test/lib/openai/test \
    _checkout/examples/audio-http \
    -eval 'Result = audio_http_sources:run(), io:format("~p~n", [Result]), ok = application:stop(cowboy), ok = application:stop(openai), halt().'
```

The example closes audio handles, releases its Body and closes the Client and
fixture listener. No audio or PEM file is written; only the compiled example
BEAM remains in `_checkout/examples/audio-http`. These are local integration
results; native microphone/speaker and cloud E2E remain separate.

### embeddings

[embeddings.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/embeddings.erl) · Embed two short inputs and check the vector dimensions. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/embeddings.erl").
embeddings:run().
```

### image_understanding

[image_understanding.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/image_understanding.erl) · Describe the PNG produced by picture:run/0. Requires OPENAI_API_KEY and access to the selected model or resource. Generate picture.png with picture first. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/image_understanding.erl").
image_understanding:run().
```

### synthesize

[synthesize.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/synthesize.erl) · Create a short AI-generated WAV sample for transcription. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/synthesize.erl").
synthesize:run().
```

### tool_result

[tool_result.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/tool_result.erl) · Return a simulated weather observation for the exact requested call ID. Requires OPENAI_API_KEY and access to the selected model or resource. See the source for recorded output.

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/sdk/tool_result.erl").
tool_result:run().
```

## Planned examples

| Python | Erlang module | Purpose | Missing requirement |
|---|---|---|---|
| [browser-use-demo/runner.py](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/examples/browser-use-demo/runner.py) | `browser_use_demo` | Book through a browser UI | Requires a browser driver and the interactive booking application. |
| [computer-desktop/run.py](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/examples/computer-desktop/run.py) | `computer_desktop` | Control a guest desktop | Requires an isolated guest and desktop driver. |
| [responses/client_side_video_understanding/__main__.py](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/examples/responses/client_side_video_understanding/__main__.py) | `client_side_video_understanding` | Extract media for analysis | Requires a source video and local media decoding tools. |
| [realtime/push_to_talk_app.py](https://github.com/openai/openai-python/blob/81c165b9793f72bc6d5f1d55ba318b2adde8a27f/examples/realtime/push_to_talk_app.py) | `push_to_talk_app` | Talk interactively | Requires microphone, playback driver and interactive terminal UI. |
