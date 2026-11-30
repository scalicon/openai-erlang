# Pinned Python and Erlang API mapping

This is the public cross-reference for OpenAI Python SDK **3.52.0**, pinned at
[`311924f055110122991cc23b988a1836793551a1`](https://github.com/openai/openai-python/tree/311924f055110122991cc23b988a1836793551a1),
and the implemented Erlang API. It was reconciled against production exports and
resource source at Erlang commit `0c022d56de4e3f47028f824f9dda0ce37f174b57`.
It records implementation, not service availability or a new live test result.
Python signatures below describe the sync resource; AsyncOpenAI uses the same
parameters with `await` and async context/iteration where applicable. Erlang has
one implementation, with tagged results and explicit lifecycle operations.

## Contents

- [Reading the mappings](#reading-the-mappings)
- [Common SDK API](#common-sdk-api)
  - [Client and shared Options](#client-and-shared-options)
  - [Results and lifecycle](#results-and-lifecycle)
  - [Value and iterator operations](#value-and-iterator-operations)
  - [Authentication and local operations](#authentication-and-local-operations)
- [Direct resource API](#direct-resource-api)
- [Organization administration](#organization-administration)
- [Public helpers](#public-helpers)
- [Coverage boundaries](#coverage-boundaries)
- [Maintaining this reference](#maintaining-this-reference)

## Reading the mappings

Dotted positions such as `Params.model` or `Options.extra_headers` in argument
tables identify map keys, not callable Erlang APIs. For example, a supplied
`extra_headers` value can be read with `maps:get(extra_headers, Options)`.
Method references on the Erlang side use `module:function/arity`.

Each resource entry has its own HTTP operation, exact pinned Python declaration,
actual Erlang signatures, parameter placement and paired invocation. The Python
annotations and defaults are reference declarations, not Erlang validation rules.
Examples are templates: bind IDs, Params and Options before using them. They are
not instructions to create or delete existing resources. Paths are relative to
the API base (normally `https://api.openai.com/v1`). Raw ID binaries are escaped
as individual path segments; do not pre-escape them.

| Python value or argument | Erlang mapping |
|---|---|
| `str`, bytes | UTF-8 binary for text; arbitrary binary for transport bytes |
| `bool`, int, float | `boolean()`, `integer()`, `float()`; finite model-specific coercions still apply |
| JSON object/array | Binary-key map/list; no arbitrary Python objects or implicit resource creation |
| `None` in a nullable wire field | `null`, preserved as JSON null |
| `omit`, `not_given`, missing named field | Omit the map key; supported named-field boundaries also accept `omit`/`undefined` |
| Whole-body omission/null | No JSON body at the generic Client boundary; nested null remains null |
| Keyword body/query parameters | Named `Params` map, except documented helper settings and path IDs |
| Multiple path IDs | Typed map such as `#{vector_store_id => VS, file_id => FileID}` with exactly the specified keys |
| `FileTypes`, file-like object | Finite multipart source descriptors; not borrowed arbitrary Python IO objects |

Do not treat omission, explicit null and an empty binary/map/list as synonymous.
In the method tables, `required` means present in the pinned signature; `None`
or `Optional[...]` documents its declared nullable branch. A default `omit` does
not invent a server default. Pinned alternative required groups are listed
separately. Erlang named maps retain the endpoint's local validation, rather
than implementing a general schema validator. Older Responses create/compact/
count/retrieve parameter maps use atom keys; newer finite builders accept known
atom or binary spellings and reject duplicates. Options use atom keys.

## Common SDK API

This category covers Client/auth, value containers, serialization, lifecycle and
raw WSS operations. It is separate from HTTP resource methods and resource
workflows. Its operation overloads are not part of the 160 count below.

### Client and shared Options

Sources: [Erlang Client](../src/openai.erl),
[Client configuration](../src/client/openai_client.erl),
[pinned constructor](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_client.py),
[pinned request pipeline](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_base_client.py).
See [API Options](API.md#options) for all supported option types and defaults,
and [CONTRACTS](CONTRACTS.md) for precedence and security boundaries.

| Purpose | Python | Erlang | Result / difference |
|---|---|---|---|
| Construct | `OpenAI(**options)` / `AsyncOpenAI(**options)` | `openai:new(Options)` | `{ok, Client}` or error; start the application first; no HTTP at construction |
| Derive | `client.copy(**options)`, `client.with_options(**options)` | `openai:copy(Client, Options)`, `openai:with_options(Client, Options)` | Immutable derived handle; shares HTTP context and close, independent ordinary auth caches |
| Closed state | `client.is_closed()` | `openai:is_closed(Client)` | `boolean()` |
| Close | `client.close()` / `await client.close()` | `openai:close(Client)` | Confirms bounded local cleanup; no remote deletion |
| Platform headers | SDK-generated platform headers | `openai:platform_headers()` | Binary header pairs; no Python runtime identity |
| Generic request | `client.request(cast_to, options, ...)` | `openai:request(Client, #{method => get, path => <<"/models">>}, #{response_mode => json})` | `{ok, Value}` or `{error, Error}`; finite casts, not arbitrary Python classes |
| Verbs | `client.get/post/put/patch/delete(path, cast_to=..., options=...)` | `openai:get/post/put/patch/delete(Client, Path, Options)` | Same pipeline; `response_mode` required |
| Generic list | `client.get_api_list(path, model=..., page=..., options=...)` | `openai:get_api_list(Client, Path, Options)` | Finite Page/item descriptors, not arbitrary page classes |

```python
client = OpenAI(api_key=key)
derived = client.with_options(max_retries=0)
result = derived.models.list()
client.close()
```

```erlang
{ok, _} = application:ensure_all_started(openai),
{ok, Client} = openai:new(#{api_key => Key}),
{ok, Derived} = openai:with_options(Client, #{max_retries => 0}),
try openai_models:list(Derived) after openai:close(Client) end.
```

Constructor settings map to `api_key`, `admin_api_key`, `webhook_secret`,
`base_url`, `websocket_base_url`, `organization`, `project`, `data_residency`,
`provider`, `workload_identity`, `default_headers`, `default_query`, `timeout`
and `max_retries`. Supported environment resolution includes `OPENAI_API_KEY`,
`OPENAI_ADMIN_KEY`, `OPENAI_WEBHOOK_SECRET`, `OPENAI_BASE_URL`, organization and
project settings; do not infer an environment variable for every option.
TLS/proxy/trust and connection limits use the documented Erlang Client options,
not an arbitrary `httpx` client or Python SSLContext. Constructor/copy positional
null/empty rules are option-specific; see the linked API rather than applying
one blanket null-clearing rule. `set_default_headers`/`set_default_query` replace
custom defaults, whereas `default_headers`/`default_query` merge them.

| Request setting | Python | Erlang |
|---|---|---|
| Extra headers | `extra_headers` | `Options.extra_headers`: ordered binary pairs; omission marker removes a header |
| Extra query/body | `extra_query`, `extra_body` | Same keys in Options; shallow merge, extras override named fields |
| Timeout | seconds or `httpx.Timeout`, `None` | `timeout`: millisecond duration or finite connect/read/write/pool map; `null` disables that timer |
| Total deadline | No identical constructor setting | Optional `total_timeout_ms`; explicit Erlang extension, no new default |
| Retry count | Client `max_retries` | Client/request `max_retries`; callback refresh and errors follow the shared pipeline |
| Redirects | HTTP client policy | `follow_redirects`; no hidden retries or automatic remote rollback |
| Security | Generated endpoint flags | Generic request `security`; resource methods choose their fixed flags, not URL-name inference |
| Raw helper | `.with_raw_response.method(...)` | `response_mode => {raw, Cast}`; see lifecycle exceptions below |
| Lazy helper | `.with_streaming_response.method(...)` | `response_mode => {body, Cast}`; explicit `release/1` |
| Limits | No identical general limits setting | Optional request-only `body_limits` / `stream_limits`; absent means no additional byte cap |

Generic request uses `headers`, `query`, `json`, `body` and `files` in its request
map; verb helpers put these in their options. JSON and raw body are mutually
exclusive, including GET. GET can send either. Content-Type defaults to
`application/json` for all verbs, and can be overridden or omitted without
regeneration. Header binaries are ready wire bytes, with control-character
validation. Relative/absolute URL, foreign-origin credentials and query merge
rules are in [request serialization](CONTRACTS.md#request-serialization).

### Results and lifecycle

All network methods use `{ok, Value} | {error, openai:error()}` rather than Python
exceptions. Error includes the available HTTP kind/status/headers/request ID,
body and raw_body. The `code` key in the error map preserves JSON-native values (including arrays
and objects); this deliberately differs from Python's string projection.
An absent code stays absent. HTTP classification is independent of code shape.

| Mode | Erlang successful value | Python counterpart / lifecycle |
|---|---|---|
| Normal object model | Immutable `openai_response:response()` | SDK model; finite non-strict construction, not Pydantic validation |
| `json` | JSON-native value, or decoded text on non-JSON fallback | Native JSON/scalar fallback |
| `text` | Decoded UTF-8 binary | `str`; raw wrapper retains original bytes |
| Generic Client `binary` | Immutable Response, bytes via `body/1` | bytes cast adaptation |
| Resource binary (Files/media/SDP) | Content-Encoding-decoded binary | Python binary wrapper adaptation; raw/Body expose metadata/entity bytes |
| `none` | `null` | NoneType cast; errors classified before cast |
| `{raw, Cast}` | Buffered Response; `parse/1` later | Legacy raw helper; unchanged bytes and metadata, repeatable parse, no HTTP |
| `{body, Cast}` | Existing Body handle | Lazy HTTP response; byte/text/line iteration is not SSE |
| Raw semantic SSE | Stream, or raw wrapper whose parse returns that Stream | Same cursor on repeated parse; no rewind or second HTTP |
| High-level semantic SSE | Responses/Chat helper handle | Typed event accumulation and final result helpers |
| Page | Immutable Page with lazy continuation | `SyncPage`, cursor or conversation cursor Page |
| New parsed-raw helpers | Eagerly buffered **Body**, lazy validator | Deliberate mapping for `responses.parse` / `chat.completions.parse`; success cached, failures retryable |

Object-model casts can return JSON-native non-objects or decoded text binary on
their non-strict fallback. Check the result before using Response accessors.
`none` raw/Body retains bytes and metadata even though parse returns null.
Explicit raw mode works independently of the exact-true raw header selection;
do not assume arbitrary header marker values provide a modern wrapper.

`openai_body:close/1` confirms network-driver cleanup while retaining a complete cache and
already received parser buffers. Cached read/parse survives `openai:close/1` until
`openai_body:release/1`. Partial consumption permits no replay, rewind or repeat HTTP.
`openai_body:release/1` closes cursors, frees cache and confirms cache-owner termination;
materialized Response/Page values survive. `openai_stream:close/1` permanently closes its
cursor, including buffered events. Repeated parse never replaces a closed SSE
cursor. Owner death and application shutdown clean up owned local resources.
Use try/after or `openai_body:with/2`; early halt/consumer exceptions still need
final release. No helper automatically deletes remote objects.

```python
raw = client.models.with_raw_response.retrieve(model_id)
model = raw.parse()
again = raw.parse()
```

```erlang
{ok, RawResponse} = openai_models:retrieve(Client, ModelID, #{response_mode => {raw, model}}),
{ok, Model} = openai_response:parse(RawResponse),
{ok, Model} = openai_response:parse(RawResponse),
Metadata = openai_response:metadata(RawResponse).
```

### Value and iterator operations

These value operations start no new HTTP request except explicit Page
continuation/traversal. An unread Body/Stream can still pull I/O from its original
request. Sources: [Response](../src/core/openai_response.erl),
[Body](../src/core/openai_body.erl), [Page](../src/core/openai_page.erl),
[Stream](../src/streaming/openai_stream.erl). Exact exported specs are in these
modules; [API](API.md) has runnable usage patterns.

| Purpose / Python | Erlang public operations | Mapping |
|---|---|---|
| Model `to_dict` / `to_json` | `openai_response:to_map/1,2`, `to_json/1,2` | Options `mode => native \| json` where supported, `exclude_null`, presence/default/extras controls; older Responses descriptors have a narrower option set |
| Model construction | `openai_response:construct/2` | Local finite descriptor construction, no HTTP; not arbitrary classes |
| Request metadata / `_request_id` | `openai_response:metadata/1`, `request_id/1` | Metadata outside API fields |
| Raw content / parse | `openai_response:body/1`, `parse/1` | Original bytes; tagged parsed result |
| Typed derived values | `openai_response:parsed/1` | Paths outside server fields; preserves false/0/empty/null; server extras are not overwritten |
| Responses output text | `openai_response:output_text/1` | Applicable ordinary Response only; compaction/count return invalid_argument |
| Body read/content/text/json/parse | `openai_body:read/1`, `content/1`, `text/1`, `json/1`, `parse/1,2` | Tagged results; full read materializes cache; UTF-8 text output |
| Body status/lifecycle | `openai_body:metadata/1`, `is_closed/1`, `close/1`, `release/1`, `with/2` | Explicit cache release is an Erlang lifetime mapping |
| `iter_bytes`, `iter_raw`, `iter_text`, `iter_lines` | `openai_body:iter_bytes/1,2`, `iter_raw/1,2`, `iter_text/1,2`, `iter_lines/1`; `next/1`, `fold/3` | Pull readers, no per-iterator process; raw is entity bytes, bytes is Content-Encoding-decoded |
| Binary response file helpers | `openai_body:write_to_file/2`, `stream_to_file/3` | File ownership and partial-write errors remain explicit |
| Page data/metadata | `openai_page:items/1`, `metadata/1`, `to_map/1,2`, `to_json/1,2` | Items use the same Response descriptors; raw parse produces Page |
| Page continuation | `openai_page:has_next_page/1`, `next_page_info/1`, `get_next_page/1` | Single/cursor/conversation pagination; preserves request query/options, fetches only when requested |
| Iterating items/pages | `openai_page:fold/3`, `fold_pages/3` | Callback continuation/early halt; no prefetch; advancing after `openai:close/1` fails safely |
| Raw Stream iteration/context close | `openai_stream:next/1`, `fold/3`, `consume/2`, `metadata/1`, `close/1` | Owner-only reads, safe concurrent-read refusal and confirmed cleanup |

Native is the public Erlang mode name; Python's external `mode="python"` remains
only a reference term. `mode => python` and `exclude_none` are rejected, without
aliases. API-name serialization preserves unknown extras, including unknown
enum branches; named-view `schema/schema_` and `async/async_` projections can be
lossy on collisions and are not a lossless server-data view. Finite coercions,
Page truthiness/representation and numeric formatting are not general Python
object emulation. Raw bytes remain separate. Embedding nonfinite markers survive
native/json maps but serialize to null in to_json; Chat's parsed-value JSON mode
has its own established null mapping. Request markers are rejected.

Typed schema descriptors contain a strict wire schema and an application
validator; no built-in JSON Schema/Pydantic validation is implied. Validators
return JSON-native UTF-8 values or safe `validator_failed` errors. The exact
descriptor examples are in [structured parsing](HELPERS.md#buffered-structured-parsing).
Confirmed service keepalive is preserved raw and skipped only by the high-level
Responses helper without changing state; this is an intentional pinned deviation.

### Authentication and local operations

| Python counterpart | Erlang API | Purpose / difference |
|---|---|---|
| `openai.providers.vertex(...)` | `openai_providers:vertex(Options)` | Typed provider descriptor, reused by Client; supplied bearer/native Google subset |
| `openai.providers.bedrock(...)` | `openai_providers:bedrock(Options)` | Typed bearer/SigV4 descriptor; native AWS subset |
| WorkloadIdentityAuth / X509WorkloadIdentity descriptor | `openai_auth:new/1,2` | Explicit shared Auth handle from typed descriptors; lazy exchange, creator owns lifetime; no invented Python X509 Auth class |
| Auth token / invalidation | `openai_auth:get_token/1,2`, `invalidate_token/1,2`, `close/1` | Explicit owned auth lifetime; not every native Google descriptor exposes standalone token operations |
| Subject token provider helpers | `openai_auth:k8s_service_account_token_provider/0,1`, `gcp_id_token_provider/0,1`, `azure_managed_identity_token_provider/0,1` | Typed lazy subject sources, no Python runtime dependency |
| `client.webhooks.verify_signature(payload, headers, secret=..., tolerance=300)` | `openai_webhooks:verify_signature(Client, Payload, Headers)` / `verify_signature(Client, Payload, Headers, Options)` | `ok` or safe error; original signing bytes, seconds tolerance, no HTTP; secret snapshot works after `openai:close/1` |
| `client.realtime.connect(...)` context entry | `openai_realtime:connect(Client, Options)` | `{ok, Connection}` after verified WSS upgrade; raw subset, eager opening |
| Realtime raw send | `openai_realtime_connection:send_raw(Connection, {text, UTF8Binary})` / `{binary, Bytes}` | `ok` confirms transport send, not peer receipt |
| Realtime raw receive | `openai_realtime_connection:recv_bytes/1,2` | Tagged raw messages, owner-only; timeout milliseconds, zero poll/null unlimited |
| Connection close | `openai_realtime_connection:close/1,2` | Open Connection survives `openai:close/1`; closing Connection does not close HTTP Client |

Sources: [providers](../src/core/openai_providers.erl),
[auth](../src/core/openai_auth.erl), [webhooks](../src/resources/openai_webhooks.erl),
[WSS](../src/resources/openai_realtime.erl),
[Connection](../src/resources/openai_realtime_connection.erl).
Pinned counterparts: [provider factories](https://github.com/openai/openai-python/tree/311924f055110122991cc23b988a1836793551a1/src/openai/providers),
[workload auth](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/auth/_workload.py),
[webhooks](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/webhooks/webhooks.py),
[Realtime](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/realtime/realtime.py).

For exact descriptor fields and paired examples see [HTTP providers](API.md#http-providers),
[workload auth](API.md#subject-workload-authentication), [webhooks](API.md#webhooks)
and [Realtime](API.md#realtime-raw-wss). Ordinary copies allocate independent
runtime auth caches lazily, without exchange/callback at copy; shared Auth is
explicit. Executable discovery and MFA remain unsupported before launching a
program or prompting. Callbacks for supplied credentials do not implement native
executable discovery. Metadata HTTP has a narrow source-specific exception, not
a general plaintext/proxy/redirect relaxation. Vertex callbacks use the accepted
sync timing mapping (total/lifecycle cancellation; read timer after callback),
not full pinned async timing parity. Admin-only selection never calls api_key;
admin credentials do not become ordinary bearer fallback.

WSS explicit websocket_base_url has its own pinned credential/header selection,
not the HTTP foreign-origin rule. It supports no arbitrary proxy/mTLS/connection
options, typed event parsing or reconnect. Optional total opening deadline is
separate from the finite opening/send/cleanup budgets. Limits do not bound VM
memory. Owner death/application shutdown terminates Connection.

#### Auth and WSS argument mapping

| Operation | Pinned arguments / defaults | Erlang arguments / defaults |
|---|---|---|
| `providers.vertex` | Keyword project/location/base_url/token_provider/credentials, all None | Same keys in typed factory map, null/undefined optional; text is binary; credential objects become supported descriptors or explicit Auth |
| `providers.bedrock` | endpoint/region/token_provider/access_key_id/secret_access_key/session_token/profile/credential_provider default None; base_url/api_key default NOT_GIVEN | Same typed map keys; `endpoint => mantle \| runtime`, absent versus explicit null retain provider-specific environment selection |
| `WorkloadIdentityAuth` | Required workload_identity, token_exchange_url default OpenAI exchange URL | `openai_auth:new(Identity, Options)`; Identity is a typed map, token_exchange_url belongs in Options; exchange TLS/proxy settings do not configure API transport |
| `x509_workload_identity` | Required identity_provider_id/service_account_id; optional refresh_buffer_seconds=None | `#{type => x509, identity_provider_id => IDP, service_account_id => ServiceAccount}`; optional refresh buffer is seconds; Client/owned Auth TLS supplies certificate, no invented certificate credential accessor |
| `get_token`, `invalidate_token` | `auth.get_token() -> str`, `auth.invalidate_token(token=None) -> None` | Tagged binary token; optional `get_token/2` total_timeout_ms, default null; invalidate null means unconditional, binary means only the matching token |
| Kubernetes subject | token_file_path defaults `/var/run/secrets/kubernetes.io/serviceaccount/token` | `k8s_service_account_token_provider()` or `/1` with binary path; lazy file descriptor, not hidden closure |
| GCP subject | audience defaults `https://api.openai.com/v1`, timeout=10.0 seconds, optional http_client=None | `gcp_id_token_provider(#{audience => Audience, timeout => Milliseconds})`; defaults audience above/10000 ms; no arbitrary injected HTTP client |
| Azure subject | resource defaults `https://management.azure.com/`, object_id/client_id/msi_res_id=None, api_version=`2018-02-01`, timeout=10.0 seconds, http_client=None | Same keys in typed options map, timeout milliseconds default 10000; no arbitrary injected HTTP client |
| Webhook verification | payload original str, headers, optional secret=None, tolerance=300 seconds | Original UTF-8 binary and ordered binary header pairs; the secret option as null/undefined inherits; tolerance integer seconds, negative rejects every timestamp |
| Realtime connect | model/call_id omitted; extra_query/extra_headers; websocket_connection_options; on_reconnecting | Same connect map fields; model/call_id binary or omitted; websocket_connection_options must be empty, on_reconnecting must be null; optional total_timeout_ms inherits Client |
| Raw WSS send/receive/close | `connection.send_raw(str_or_bytes)`, `connection.recv_bytes()`, `connection.close()` | `send_raw(Connection, {text, UTF8Binary} \| {binary, Bytes})`; `recv_bytes/1,2`, `close/1,2`, exact specs below; no typed event transform |

Python Auth's private backend selector is not an Erlang public option. Factory
maps reject unsupported keys rather than accepting arbitrary SDK dependency
objects. Descriptor creation has no network or callback evaluation; token
acquisition is lazy. Creator owns standalone `openai_auth:close/1`; borrowing Clients do not
silently acquire that ownership. The shared transport context owns ordinary
per-copy caches until context close, without eviction/view-release API.

```python
from openai import OpenAI
from openai.providers import vertex
from openai.auth import WorkloadIdentityAuth, k8s_service_account_token_provider

provider = vertex(project=project, location="global", token_provider=token_provider)
client = OpenAI(provider=provider)
subject = k8s_service_account_token_provider(token_path)
auth = WorkloadIdentityAuth(workload_identity={"identity_provider_id": idp,
    "service_account_id": service_account, "provider": subject})
```

```erlang
{ok, Provider} = openai_providers:vertex(#{project => Project, location => <<"global">>,
    token_provider => TokenProvider}),
{ok, Client} = openai:new(#{provider => Provider}),
{ok, Subject} = openai_auth:k8s_service_account_token_provider(TokenPath),
{ok, Auth} = openai_auth:new(#{identity_provider_id => IDP,
    service_account_id => ServiceAccount, provider => Subject}).
```

These are construction examples only. Close the owned Client/Auth in try/after
when using them. Python callback/credential protocols and Erlang typed descriptors
are not the same objects, even when they produce the same authorization bytes.

### SDK operations that can advance I/O

Serialization, Response accessors and loaded `openai_page:items/1` and `openai_page:metadata/1` do not issue
HTTP. `openai_response:parse/1` on an ordinary raw response performs no HTTP; `openai_body:parse/1`
may finish the original body, but never starts a second request. Successful
parsed-raw validation is cached; validation failure is not cached.

| Operation | Base work / possible repetition | Stop / ownership and cleanup |
|---|---|---|
| `openai_body:read/1`, `openai_body:text/1`, `openai_body:json/1`, `openai_body:parse/1,2` and byte/text/line iteration | Pull bytes from the original request, or full cache; no continuation request or replay | EOF, iterator halt/error, limits, timeout or cancellation; `openai_body:close/1` closes I/O while retaining cache, release closes associated cursors and frees cache |
| `openai_body:fold/3`, `openai_body:with/2` and file helpers | Consume original Body incrementally or from cache; write_to_file/stream_to_file do not create remote files | EOF, early halt or callback/file error; fold, with and file helpers finally release; caller owns the local destination, including partial files |
| `openai_stream:next/1`, `openai_stream:fold/3`, `openai_stream:consume/2` | Pull/parse the original response; no new HTTP or reconnect | eos, early halt/error/cancellation; fold/consume always close, including callback exceptions; manual next requires close in try/after |
| `openai_page:get_next_page/1`, `openai_page:fold/3`, `openai_page:fold_pages/3` | Explicit continuation request for each fetched page, preserving query/options; no prefetch | No continuation, callback halt/error or closed Client; loaded values remain immutable; no remote resource deletion |
| `openai_auth:get_token/1,2` | Configured discovery/exchange/refresh only when cache needs it; not an API resource endpoint | Acquisition success/error, configured phase/total deadline or lifecycle cancellation; creator closes explicit Auth, ordinary per-copy caches belong to shared HTTP context |

Low-level next/fold return shapes and release obligations are those in the exact
specs and lifecycle sections above. Reading response bytes is not another HTTP
attempt. Per-request retry policy can resend a base HTTP operation; helper poll
iterations and Page continuation are separate requests, not retries.

### Concrete paired examples

These examples use already bound clients/IDs. They demonstrate argument/type
placement; they are not live evidence. Resource mutation requires an owned ID.

```python
response = client.responses.create(model=model_id, input="Say hello", store=False)
chat = client.chat.completions.create(model=model_id,
    messages=[{"role": "user", "content": "Say hello"}], store=False)
items = client.responses.input_items.list(response_id, limit=2)
```

```erlang
{ok, Response} = openai_responses:create(Client,
    #{model => ModelID, input => <<"Say hello">>, store => false}),
{ok, Chat} = openai_chat_completions:create(Client,
    #{model => ModelID, messages => [#{<<"role">> => <<"user">>,
        <<"content">> => <<"Say hello">>}], store => false}),
{ok, Items} = openai_responses_input_items:list(Client, ResponseID, #{limit => 2}).
```

```python
raw = client.models.with_streaming_response.retrieve(model_id)
with raw as body:
    data = body.read()
    value = body.parse()
```

```erlang
{ok, Body} = openai_models:retrieve(
    Client,
    ModelID,
    #{response_mode => {body, model}}
),
try
    {ok, Bytes} = openai_body:read(Body),
    {ok, Value} = openai_body:parse(Body),
    Metadata = openai_body:metadata(Body)
after
    ok = openai_body:release(Body)
end.
```

Multipart source mapping: `binary()` is an eager byte source; `{path, Path}`
snapshots eagerly, `{file, Path}` opens an SDK-owned lazy file, and
`{producer, Spec}` uses cancellable source callbacks. A part can be
`{FilenameOrNull, Source, ContentTypeOrNull, HeaderPairs}` (the last two fields
are optional tuple suffixes). Ordered parts preserve repeated field names.
Filename/MIME can be explicit; cowlib MIME inference differs from host Python
mimetypes tables. Replay needs a repeatable source or producer reset; a
nonrepeatable producer fails before a second body-preserving send on redirect/auth
replay. This is an intentional reference difference. Source files/workers are
request-owned and confirmed closed on cancellation; successful send is not
evidence of peer receipt/backpressure. [Multipart contract](CONTRACTS.md#multipart-uploads).

```python
file = client.files.create(file=("sample.txt", b"hello", "text/plain"), purpose="user_data")
```

```erlang
{ok, File} = openai_files:create(Client,
    #{file => {<<"sample.txt">>, <<"hello">>, <<"text/plain">>},
      purpose => <<"user_data">>}).
```

```python
ok = client.webhooks.verify_signature(payload, headers, secret=secret)
```

```erlang
ok = openai_webhooks:verify_signature(Client, Payload, HeaderPairs,
    #{secret => Secret}).
```

The webhook payload is the original signing binary, not decoded/re-encoded JSON.
Tolerance is integer seconds, default 300. Secret override null/undefined inherits
the Client snapshot; no callback or network is involved.

```python
with client.realtime.connect(model=model_id) as connection:
    connection.send_raw(message_text)
```

```erlang
{ok, Connection} = openai_realtime:connect(Client, #{model => ModelID}),
try openai_realtime_connection:send_raw(Connection, {text, MessageText})
after openai_realtime_connection:close(Connection) end.
```

Python typed event APIs and raw send are separate concepts; this example sends
ready text only. It does not imply typed event serialization or media support.


### Exact common SDK operation signatures

The following specs supplement the operation tables above. Local operations have
no HTTP path. Body/Stream pulls and Page continuation reuse the originating
request; auth token acquisition can perform its configured exchange. Factory and
verification functions themselves do not send API requests.


#### openai_realtime

[Source and referenced types](../src/resources/openai_realtime.erl).

```erlang
-spec connect(openai:client(), connect_options()) ->
                 {ok, openai_realtime_connection:connection()} |
                 {error, openai:error()}.
```


#### openai_realtime_connection

[Source and referenced types](../src/resources/openai_realtime_connection.erl).

```erlang
-spec send_raw(connection(), message()) -> ok | {error, openai:error()}.
-spec recv_bytes(connection()) ->
                    {ok, binary()} | {error, openai:error()}.
-spec recv_bytes(connection(), openai:duration_ms()) ->
                    {ok, binary()} | {error, openai:error()}.
-spec close(connection()) -> ok | {error, openai:error()}.
-spec close(connection(), close_options()) ->
               ok | {error, openai:error()}.
```


#### openai_webhooks

[Source and referenced types](../src/resources/openai_webhooks.erl).

```erlang
-spec verify_signature(openai:client(), binary(), headers()) -> result().
-spec verify_signature(openai:client(), binary(), headers(), options()) ->
                          result().
```


#### openai

[Source and referenced types](../src/openai.erl).

```erlang
-spec new(options()) -> {ok, client()} | {error, error()}.
-spec with_options(client(), options()) ->
                      {ok, client()} | {error, error()}.
-spec copy(client(), options()) -> {ok, client()} | {error, error()}.
-spec is_closed(client()) -> boolean() | {error, error()}.
-spec close(client()) -> ok | {error, error()}.
-spec platform_headers() -> [{<<_:64, _:_*8>>, binary()}, ...].
-spec get_api_list(client(), binary(), openai_page:options()) ->
                      openai_page:result().
-spec request(client(), request(), request_options()) -> result().
-spec get(client(), binary(), verb_options()) -> result().
-spec post(client(), binary(), verb_options()) -> result().
-spec put(client(), binary(), verb_options()) -> result().
-spec patch(client(), binary(), verb_options()) -> result().
-spec delete(client(), binary(), verb_options()) -> result().
```


#### openai_auth

[Source and referenced types](../src/core/openai_auth.erl).

```erlang
-spec new(identity() | google_identity()) ->
             {ok, auth()} | {error, openai:error()}.
-spec new(identity() | google_identity(), options()) ->
             {ok, auth()} | {error, openai:error()}.
-spec get_token(auth()) -> {ok, binary()} | {error, openai:error()}.
-spec get_token(auth(),
                #{total_timeout_ms => openai_timeout:duration()}) ->
                   {ok, binary()} | {error, openai:error()}.
-spec invalidate_token(auth()) -> ok | {error, openai:error()}.
-spec invalidate_token(auth(), binary() | null) ->
                          ok | {error, openai:error()}.
-spec close(auth()) -> ok | {error, openai:error()}.
-spec k8s_service_account_token_provider() -> {ok, file_provider()}.
-spec k8s_service_account_token_provider(binary()) ->
                                            {ok, file_provider()} |
                                            {error, openai:error()}.
-spec gcp_id_token_provider() ->
                               {ok, subject_provider()} |
                               {error, openai:error()}.
-spec gcp_id_token_provider(map()) ->
                               {ok, subject_provider()} |
                               {error, openai:error()}.
-spec azure_managed_identity_token_provider() ->
                                               {ok, subject_provider()} |
                                               {error, openai:error()}.
-spec azure_managed_identity_token_provider(map()) ->
                                               {ok, subject_provider()} |
                                               {error, openai:error()}.
```


#### openai_providers

[Source and referenced types](../src/core/openai_providers.erl).

```erlang
-spec vertex(vertex_options()) ->
                {ok, provider()} | {error, openai:error()}.
-spec bedrock(bedrock_options()) ->
                 {ok, provider()} | {error, openai:error()}.
```


#### openai_response

[Source and referenced types](../src/core/openai_response.erl).

```erlang
-spec parsed(response()) ->
                {ok,
                 #{values :=
                       [{[binary() | non_neg_integer()],
                         openai_partial_json:value()}]}} |
                {error, openai:error()}.
-spec construct(map(),
                responses | stream_event |
                chat_mode() |
                resource_mode() |
                chat_completion_store_message | response_item) ->
                   {ok, response()} | {error, openai:error()}.
-spec to_map(response()) -> map() | {error, openai:error()}.
-spec to_map(response(), options()) -> map() | {error, openai:error()}.
-spec to_json(response()) -> binary() | {error, openai:error()}.
-spec to_json(response(), json_options()) ->
                 binary() | {error, openai:error()}.
-spec metadata(response()) -> metadata() | {error, openai:error()}.
-spec request_id(response()) ->
                    binary() | undefined | {error, openai:error()}.
-spec body(response()) -> binary() | {error, openai:error()}.
-spec parse(response()) -> result() | {ok, openai_page:page()}.
-spec output_text(response()) -> binary() | {error, openai:error()}.
```


#### openai_body

[Source and referenced types](../src/core/openai_body.erl).

```erlang
-spec read(body()) -> {ok, binary()} | {error, openai:error()}.
-spec text(body()) -> {ok, binary()} | {error, openai:error()}.
-spec json(body()) ->
              {ok, openai_request:json_value()} |
              {error, openai:error()}.
-spec parse(body()) -> {ok, term()} | {error, openai:error()}.
-spec parse(body(), openai_response:mode()) ->
               {ok, term()} | {error, openai:error()}.
-spec content(body()) -> {ok, binary()} | {error, openai:error()}.
-spec metadata(body()) ->
                  openai_response:metadata() | {error, openai:error()}.
-spec is_closed(body()) -> boolean() | {error, openai:error()}.
-spec close(body()) -> ok | {error, openai:error()}.
-spec release(body()) -> ok | {error, openai:error()}.
-spec with(body(), fun((body()) -> term())) -> term().
-spec iter_bytes(body()) -> {ok, reader()} | {error, openai:error()}.
-spec iter_bytes(body(), map()) ->
                    {ok, reader()} | {error, openai:error()}.
-spec iter_raw(body()) -> {ok, reader()} | {error, openai:error()}.
-spec iter_raw(body(), map()) ->
                  {ok, reader()} | {error, openai:error()}.
-spec iter_text(body()) -> {ok, reader()} | {error, openai:error()}.
-spec iter_text(body(), map()) ->
                   {ok, reader()} | {error, openai:error()}.
-spec iter_lines(body()) -> {ok, reader()} | {error, openai:error()}.
-spec next(reader()) ->
              {ok, binary(), reader()} | eos | {error, openai:error()}.
-spec fold(reader(), fun((binary(), term()) -> term()), term()) ->
              {ok, term()} | {error, openai:error()}.
-spec write_to_file(body(), file:name_all()) ->
                       ok | {error, openai:error()}.
-spec stream_to_file(body(), file:name_all(), map()) ->
                        ok | {error, openai:error()}.
```


#### openai_page

[Source and referenced types](../src/core/openai_page.erl).

```erlang
-spec items(page()) ->
               [openai_response:response() | openai_request:json_value()] |
               {error, openai:error()}.
-spec metadata(page()) ->
                  openai_response:metadata() | {error, openai:error()}.
-spec has_next_page(page()) -> boolean() | {error, openai:error()}.
-spec next_page_info(page()) ->
                        null |
                        {params, openai_request:query()} |
                        {error, openai:error()}.
-spec get_next_page(page()) -> result().
-spec fold(page(), fun((term(), term()) -> term()), term()) ->
              {ok, term()} | {error, openai:error()}.
-spec fold_pages(page(), fun((page(), term()) -> term()), term()) ->
                    {ok, term()} | {error, openai:error()}.
-spec to_map(page()) -> map() | {error, openai:error()}.
-spec to_map(page(), openai_response:options()) ->
                map() | {error, openai:error()}.
-spec to_json(page()) -> binary() | {error, openai:error()}.
-spec to_json(page(), openai_response:json_options()) ->
                 binary() | {error, openai:error()}.
```


#### openai_stream

[Source and referenced types](../src/streaming/openai_stream.erl).

```erlang
-spec next(stream()) -> result().
-spec close(stream()) -> ok | {error, openai:error()}.
-spec fold(stream(),
           fun((openai_request:json_value() | openai_response:response(),
                term()) ->
                   term()),
           term()) ->
              {ok, term()} | {error, openai:error()}.
-spec consume(stream(),
              fun((openai_request:json_value() |
                   openai_response:response()) ->
                      term())) ->
                 ok | {error, openai:error()}.
-spec metadata(stream()) ->
                  openai_response:metadata() | {error, openai:error()}.
```


### Page and typed parsing examples

```python
page = client.files.list(limit=2)
items = page.data
if page.has_next_page():
    next_page = page.get_next_page()
```

```erlang
{ok, Page} = openai_files:list(Client, #{limit => 2}),
Items = openai_page:items(Page),
Next = case openai_page:has_next_page(Page) of
    true -> openai_page:get_next_page(Page);
    false -> no_next_page
end.
```

Single Page has no continuation. Cursor and conversation-cursor Pages retain
their originating query/options and compute the next request lazily. Direct
get_next_page has its own no-continuation result; do not replace its rule with
has_next_page truthiness. Loaded items/metadata survive `openai:close/1`; a new HTTP
fetch requires the context to remain open. Page URLs/JSON continuation and
nonstandard data follow the finite Page contract, not arbitrary object repr.

```python
from pydantic import BaseModel

class Flag(BaseModel):
    ok: bool

result = client.chat.completions.parse(model=model_id,
    messages=[{"role": "user", "content": "Return ok=true."}], response_format=Flag)
parsed = result.choices[0].message.parsed
```

```erlang
Schema = #{<<"type">> => <<"object">>,
    <<"properties">> => #{<<"ok">> => #{<<"type">> => <<"boolean">>}},
    <<"required">> => [<<"ok">>], <<"additionalProperties">> => false},
Validate = fun(Bytes) ->
    case json:decode(Bytes) of
        #{<<"ok">> := Bool} = Data when is_boolean(Bool) -> {ok, Data};
        _ -> {error, invalid}
    end
end,
Format = #{name => <<"flag">>, schema => Schema, parse => Validate},
{ok, Result} = openai_chat_completions:parse(Client,
    #{model => ModelID, messages => [#{<<"role">> => <<"user">>,
        <<"content">> => <<"Return ok=true.">>}], response_format => {typed, Format}}),
{ok, #{values := Parsed}} = openai_response:parsed(Result).
```

The Python example uses its external model library. Erlang supplies schema and
validator explicitly, and returns path/value pairs separately from server data;
it does not create a model object or claim automatic schema validation. Original
parsed/output_parsed server extras remain present in serialization. Responses
uses `text_format => Format`; local `output_parser` can override/disable parsing
without changing wire schema. Python class-valued `parse_as` has no identical
Erlang argument. Strict function argument validators also never execute tools.

## Direct resource API

The former **160** count describes resource-facade method groups: **144 direct
HTTP methods + 16 public resource helpers**. It is not a count of unique HTTP
endpoints. A direct method maps to one HTTP operation, although aliases or
different casts can share its method/path. The 16 include the beta Chat parse
alias. Overloads omitting Options and normal/raw/Body modes do not add endpoints
or method groups. Generic SDK operations and the stream/accumulator operations
listed separately below are outside that 160 count. The administrative additions
below bring the current total to303 facade groups (287 direct +16 helpers).

Direct methods below make one base HTTP operation; configured retries/redirects
can create further attempts. List methods return their first Page only; explicit
continuation/traversal is a common SDK operation. Stream body pulls do not open
another endpoint request. Per-entry Python correspondence is to the cited public
resource method, with intentional representation/lifecycle differences stated.

In paired templates, Params contains named wire values; Options contains shared
request settings; raw path IDs remain separate. Required/default/omission/null,
finite schemas and container behavior are described in the common sections.

| Namespace | Methods |
|---|---|
| [audio.speech](#audiospeech) | [create](#audiospeechcreate) |
| [audio.transcriptions](#audiotranscriptions) | [create](#audiotranscriptionscreate) |
| [audio.translations](#audiotranslations) | [create](#audiotranslationscreate) |
| [audio.voice_consents](#audiovoice_consents) | [create](#audiovoice_consentscreate), [retrieve](#audiovoice_consentsretrieve), [update](#audiovoice_consentsupdate), [list](#audiovoice_consentslist), [delete](#audiovoice_consentsdelete) |
| [audio.voices](#audiovoices) | [create](#audiovoicescreate), [delete](#audiovoicesdelete) |
| [batches](#batches) | [create](#batchescreate), [retrieve](#batchesretrieve), [list](#batcheslist), [cancel](#batchescancel) |
| [chat.completions](#chatcompletions) | [create](#chatcompletionscreate), [list](#chatcompletionslist), [retrieve](#chatcompletionsretrieve), [update](#chatcompletionsupdate), [delete](#chatcompletionsdelete) |
| [chat.completions.messages](#chatcompletionsmessages) | [list](#chatcompletionsmessageslist) |
| [completions](#completions) | [create](#completionscreate) |
| [containers](#containers) | [create](#containerscreate), [delete](#containersdelete), [list](#containerslist), [retrieve](#containersretrieve) |
| [containers.files](#containersfiles) | [create](#containersfilescreate), [delete](#containersfilesdelete), [list](#containersfileslist), [retrieve](#containersfilesretrieve) |
| [containers.files.content](#containersfilescontent) | [retrieve](#containersfilescontentretrieve) |
| [content_provenance_checks](#content_provenance_checks) | [create](#content_provenance_checkscreate) |
| [conversations](#conversations) | [create](#conversationscreate), [delete](#conversationsdelete), [retrieve](#conversationsretrieve), [update](#conversationsupdate) |
| [conversations.items](#conversationsitems) | [create](#conversationsitemscreate), [delete](#conversationsitemsdelete), [list](#conversationsitemslist), [retrieve](#conversationsitemsretrieve) |
| [decisions](#decisions) | [create](#decisionscreate) |
| [embeddings](#embeddings) | [create](#embeddingscreate) |
| [evals](#evals) | [create](#evalscreate), [delete](#evalsdelete), [list](#evalslist), [retrieve](#evalsretrieve), [update](#evalsupdate) |
| [evals.runs](#evalsruns) | [cancel](#evalsrunscancel), [create](#evalsrunscreate), [delete](#evalsrunsdelete), [list](#evalsrunslist), [retrieve](#evalsrunsretrieve) |
| [evals.runs.output_items](#evalsrunsoutput_items) | [list](#evalsrunsoutput_itemslist), [retrieve](#evalsrunsoutput_itemsretrieve) |
| [files](#files) | [create](#filescreate), [retrieve](#filesretrieve), [delete](#filesdelete), [list](#fileslist), [content](#filescontent), [retrieve_content](#filesretrieve_content) |
| [fine_tuning.alpha.graders](#fine_tuningalphagraders) | [run](#fine_tuningalphagradersrun), [validate](#fine_tuningalphagradersvalidate) |
| [fine_tuning.checkpoints.permissions](#fine_tuningcheckpointspermissions) | [create](#fine_tuningcheckpointspermissionscreate), [retrieve](#fine_tuningcheckpointspermissionsretrieve), [list](#fine_tuningcheckpointspermissionslist), [delete](#fine_tuningcheckpointspermissionsdelete) |
| [fine_tuning.jobs](#fine_tuningjobs) | [create](#fine_tuningjobscreate), [retrieve](#fine_tuningjobsretrieve), [list](#fine_tuningjobslist), [cancel](#fine_tuningjobscancel), [list_events](#fine_tuningjobslist_events), [pause](#fine_tuningjobspause), [resume](#fine_tuningjobsresume) |
| [fine_tuning.jobs.checkpoints](#fine_tuningjobscheckpoints) | [list](#fine_tuningjobscheckpointslist) |
| [images](#images) | [create_variation](#imagescreate_variation), [edit](#imagesedit), [generate](#imagesgenerate) |
| [live](#live) | [create](#livecreate) |
| [live.sessions](#livesessions) | [accept](#livesessionsaccept), [download_recording](#livesessionsdownload_recording), [fork](#livesessionsfork), [hangup](#livesessionshangup), [refer](#livesessionsrefer), [reject](#livesessionsreject) |
| [models](#models) | [list](#modelslist), [retrieve](#modelsretrieve), [delete](#modelsdelete) |
| [moderations](#moderations) | [create](#moderationscreate) |
| [realtime.calls](#realtimecalls) | [accept](#realtimecallsaccept), [create](#realtimecallscreate), [hangup](#realtimecallshangup), [refer](#realtimecallsrefer), [reject](#realtimecallsreject) |
| [realtime.client_secrets](#realtimeclient_secrets) | [create](#realtimeclient_secretscreate) |
| [realtime.translations.client_secrets](#realtimetranslationsclient_secrets) | [create](#realtimetranslationsclient_secretscreate) |
| [responses](#responses) | [create](#responsescreate), [retrieve](#responsesretrieve), [delete](#responsesdelete), [cancel](#responsescancel), [compact](#responsescompact) |
| [responses.input_items](#responsesinput_items) | [list](#responsesinput_itemslist) |
| [responses.input_tokens](#responsesinput_tokens) | [count](#responsesinput_tokenscount) |
| [safety.alerts](#safetyalerts) | [retrieve](#safetyalertsretrieve) |
| [safety.cases](#safetycases) | [retrieve](#safetycasesretrieve) |
| [skills](#skills) | [create](#skillscreate), [delete](#skillsdelete), [list](#skillslist), [retrieve](#skillsretrieve), [update](#skillsupdate) |
| [skills.content](#skillscontent) | [retrieve](#skillscontentretrieve) |
| [skills.versions](#skillsversions) | [create](#skillsversionscreate), [delete](#skillsversionsdelete), [list](#skillsversionslist), [retrieve](#skillsversionsretrieve) |
| [skills.versions.content](#skillsversionscontent) | [retrieve](#skillsversionscontentretrieve) |
| [uploads](#uploads) | [create](#uploadscreate), [cancel](#uploadscancel), [complete](#uploadscomplete) |
| [uploads.parts](#uploadsparts) | [create](#uploadspartscreate) |
| [vector_stores](#vector_stores) | [create](#vector_storescreate), [retrieve](#vector_storesretrieve), [update](#vector_storesupdate), [list](#vector_storeslist), [delete](#vector_storesdelete), [search](#vector_storessearch) |
| [vector_stores.file_batches](#vector_storesfile_batches) | [create](#vector_storesfile_batchescreate), [retrieve](#vector_storesfile_batchesretrieve), [cancel](#vector_storesfile_batchescancel), [list_files](#vector_storesfile_batcheslist_files) |
| [vector_stores.files](#vector_storesfiles) | [create](#vector_storesfilescreate), [retrieve](#vector_storesfilesretrieve), [update](#vector_storesfilesupdate), [list](#vector_storesfileslist), [delete](#vector_storesfilesdelete), [content](#vector_storesfilescontent) |
| [videos](#videos) | [create](#videoscreate), [retrieve](#videosretrieve), [list](#videoslist), [delete](#videosdelete), [create_character](#videoscreate_character), [download_content](#videosdownload_content), [edit](#videosedit), [extend](#videosextend), [get_character](#videosget_character), [remix](#videosremix) |

### audio.speech

#### audio.speech.create

Create audio.speech using the shared Client pipeline.

**HTTP:** POST `/audio/speech`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/speech.py#L50) · [Erlang source/spec](../src/resources/openai_audio_speech.erl#L39).

```text
client.audio.speech.create(*, input: str, model: Union[str, SpeechModel], voice: speech_create_params.Voice, instructions: str | Omit = omit, response_format: Literal['mp3', 'opus', 'aac', 'flac', 'wav', 'pcm'] | Omit = omit, speed: float | Omit = omit, stream_format: Literal['sse', 'audio'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> _legacy_response.HttpxBinaryResponseContent
```

```erlang
-spec create(openai:client(), create_params()) -> result().
-spec create(openai:client(), create_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `input`: `str` | `required` | `Params.input` |
| `model`: `Union[str, SpeechModel]` | `required` | `Params.model` |
| `voice`: `speech_create_params.Voice` | `required` | `Params.voice` |
| `instructions`: `str \| Omit` | `omit` | `Params.instructions` |
| `response_format`: `Literal['mp3', 'opus', 'aac', 'flac', 'wav', 'pcm'] \| Omit` | `omit` | `Params.response_format; typed helpers use schema + application validator` |
| `speed`: `float \| Omit` | `omit` | `Params.speed` |
| `stream_format`: `Literal['sse', 'audio'] \| Omit` | `omit` | `Params.stream_format` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[input, model, voice]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Binary payload (text modes decode to UTF-8); raw/Body retain metadata and original bytes. Python result: `_legacy_response.HttpxBinaryResponseContent`.

**Modes:** the `response_mode` option: `binary` (default), `{raw, binary}` or `{body, binary}`.

**Mapping / differences:** Direct decoded bytes deliberately replace the Python binary wrapper; metadata/file helpers use raw/Body.

```python
result = client.audio.speech.create(**params, **options)
```

```erlang
Result = openai_audio_speech:create(Client, Params, Options).
```

### audio.transcriptions

#### audio.transcriptions.create

Create audio.transcriptions using the shared Client pipeline.

**HTTP:** POST `/audio/transcriptions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/transcriptions.py#L572) · [Erlang source/spec](../src/resources/openai_audio_transcriptions.erl#L47).

```text
client.audio.transcriptions.create(*, file: FileTypes, model: Union[str, AudioModel], chunking_strategy: Optional[transcription_create_params.ChunkingStrategy] | Omit = omit, include: List[TranscriptionInclude] | Omit = omit, keywords: SequenceNotStr[str] | Omit = omit, known_speaker_names: SequenceNotStr[str] | Omit = omit, known_speaker_references: SequenceNotStr[str] | Omit = omit, language: str | Omit = omit, languages: SequenceNotStr[str] | Omit = omit, prompt: str | Omit = omit, response_format: AudioResponseFormat | Omit = omit, stream: Optional[Literal[False]] | Literal[True] | Omit = omit, temperature: float | Omit = omit, timestamp_granularities: List[Literal['word', 'segment']] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Transcription | TranscriptionVerbose | TranscriptionDiarized | str | Stream[TranscriptionStreamEvent]
```

```erlang
-spec create(openai:client(), create_params()) -> result().
-spec create(openai:client(), create_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file`: `FileTypes` | `required` | `Params.file` |
| `model`: `Union[str, AudioModel]` | `required` | `Params.model` |
| `chunking_strategy`: `Optional[transcription_create_params.ChunkingStrategy] \| Omit` | `omit` | `Params.chunking_strategy` |
| `include`: `List[TranscriptionInclude] \| Omit` | `omit` | `Params.include` |
| `keywords`: `SequenceNotStr[str] \| Omit` | `omit` | `Params.keywords` |
| `known_speaker_names`: `SequenceNotStr[str] \| Omit` | `omit` | `Params.known_speaker_names` |
| `known_speaker_references`: `SequenceNotStr[str] \| Omit` | `omit` | `Params.known_speaker_references` |
| `language`: `str \| Omit` | `omit` | `Params.language` |
| `languages`: `SequenceNotStr[str] \| Omit` | `omit` | `Params.languages` |
| `prompt`: `str \| Omit` | `omit` | `Params.prompt` |
| `response_format`: `AudioResponseFormat \| Omit` | `omit` | `Params.response_format; typed helpers use schema + application validator` |
| `stream`: `Optional[Literal[False]] \| Literal[True] \| Omit` | `omit` | `Params.stream` |
| `temperature`: `float \| Omit` | `omit` | `Params.temperature` |
| `timestamp_granularities`: `List[Literal['word', 'segment']] \| Omit` | `omit` | `Params.timestamp_granularities` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Alternative required groups:** `file` + `model`; `file` + `model` + `stream`.

**Erlang presence groups:** `[[file, model]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `transcription`, subject to non-strict native/text fallback. Python result: `Transcription \| TranscriptionVerbose \| TranscriptionDiarized \| str \| Stream[TranscriptionStreamEvent]`.

**Modes:** the `response_mode` option: `transcription` (default), `{raw, transcription}` or `{body, transcription}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.audio.transcriptions.create(**params, **options)
```

```erlang
Result = openai_audio_transcriptions:create(Client, Params, Options).
```

### audio.translations

#### audio.translations.create

Create audio.translations using the shared Client pipeline.

**HTTP:** POST `/audio/translations`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/translations.py#L137) · [Erlang source/spec](../src/resources/openai_audio_translations.erl#L38).

```text
client.audio.translations.create(*, file: FileTypes, model: Union[str, AudioModel], prompt: str | Omit = omit, response_format: Literal['json', 'text', 'srt', 'verbose_json', 'vtt'] | Omit = omit, temperature: float | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Translation | TranslationVerbose | str
```

```erlang
-spec create(openai:client(), create_params()) -> result().
-spec create(openai:client(), create_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file`: `FileTypes` | `required` | `Params.file` |
| `model`: `Union[str, AudioModel]` | `required` | `Params.model` |
| `prompt`: `str \| Omit` | `omit` | `Params.prompt` |
| `response_format`: `Literal['json', 'text', 'srt', 'verbose_json', 'vtt'] \| Omit` | `omit` | `Params.response_format; typed helpers use schema + application validator` |
| `temperature`: `float \| Omit` | `omit` | `Params.temperature` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[file, model]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `translation`, subject to non-strict native/text fallback. Python result: `Translation \| TranslationVerbose \| str`.

**Modes:** the `response_mode` option: `translation` (default), `{raw, translation}` or `{body, translation}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.audio.translations.create(**params, **options)
```

```erlang
Result = openai_audio_translations:create(Client, Params, Options).
```

### audio.voice_consents

#### audio.voice_consents.create

Create audio.voice_consents using the shared Client pipeline.

**HTTP:** POST `/audio/voice_consents`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/voice_consents.py#L47) · [Erlang source/spec](../src/resources/openai_audio_voice_consents.erl#L53).

```text
client.audio.voice_consents.create(*, language: str, name: str, recording: FileTypes, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VoiceConsent
```

```erlang
-spec create(openai:client(), create_params()) -> result().
-spec create(openai:client(), create_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `language`: `str` | `required` | `Params.language` |
| `name`: `str` | `required` | `Params.name` |
| `recording`: `FileTypes` | `required` | `Params.recording` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[language, name, recording]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `voice_consent`, subject to non-strict native/text fallback. Python result: `VoiceConsent`.

**Modes:** the `response_mode` option: `voice_consent` (default), `{raw, voice_consent}` or `{body, voice_consent}`.

**Mapping / differences:** Required argument groups do not imply consent/access policy validation; real consent/sample prerequisites remain external.

```python
result = client.audio.voice_consents.create(**params, **options)
```

```erlang
Result = openai_audio_voice_consents:create(Client, Params, Options).
```

#### audio.voice_consents.retrieve

Retrieve audio.voice_consents using the shared Client pipeline.

**HTTP:** GET `/audio/voice_consents/{consent_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/voice_consents.py#L108) · [Erlang source/spec](../src/resources/openai_audio_voice_consents.erl#L77).

```text
client.audio.voice_consents.retrieve(consent_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VoiceConsent
```

```erlang
-spec retrieve(openai:client(), binary()) -> result().
-spec retrieve(openai:client(), binary(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `consent_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `voice_consent`, subject to non-strict native/text fallback. Python result: `VoiceConsent`.

**Modes:** the `response_mode` option: `voice_consent` (default), `{raw, voice_consent}` or `{body, voice_consent}`.

**Mapping / differences:** Required argument groups do not imply consent/access policy validation; real consent/sample prerequisites remain external.

```python
result = client.audio.voice_consents.retrieve(consent_id, **options)
```

```erlang
Result = openai_audio_voice_consents:retrieve(Client, ID, Options).
```

#### audio.voice_consents.update

Update audio.voice_consents using the shared Client pipeline.

**HTTP:** POST `/audio/voice_consents/{consent_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/voice_consents.py#L145) · [Erlang source/spec](../src/resources/openai_audio_voice_consents.erl#L101).

```text
client.audio.voice_consents.update(consent_id: str, *, name: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VoiceConsent
```

```erlang
-spec update(openai:client(), binary(), update_params()) -> result().
-spec update(openai:client(), binary(), update_params(), options()) ->
                result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `consent_id`: `str` | `required` | `path ID argument` |
| `name`: `str` | `required` | `Params.name` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[name]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `voice_consent`, subject to non-strict native/text fallback. Python result: `VoiceConsent`.

**Modes:** the `response_mode` option: `voice_consent` (default), `{raw, voice_consent}` or `{body, voice_consent}`.

**Mapping / differences:** Required argument groups do not imply consent/access policy validation; real consent/sample prerequisites remain external.

```python
result = client.audio.voice_consents.update(consent_id, **params, **options)
```

```erlang
Result = openai_audio_voice_consents:update(Client, ID, Params, Options).
```

#### audio.voice_consents.list

List audio.voice_consents using the shared Client pipeline.

**HTTP:** GET `/audio/voice_consents`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/voice_consents.py#L186) · [Erlang source/spec](../src/resources/openai_audio_voice_consents.erl#L125).

```text
client.audio.voice_consents.list(*, after: str | Omit = omit, limit: int | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[VoiceConsent]
```

```erlang
-spec list(openai:client(), list_params()) -> result().
-spec list(openai:client(), list_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `voice_consent`, pagination `cursor`. Python result: `SyncCursorPage[VoiceConsent]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Required argument groups do not imply consent/access policy validation; real consent/sample prerequisites remain external.

```python
result = client.audio.voice_consents.list(**params, **options)
```

```erlang
Result = openai_audio_voice_consents:list(Client, Params, Options).
```

#### audio.voice_consents.delete

Delete audio.voice_consents using the shared Client pipeline.

**HTTP:** DELETE `/audio/voice_consents/{consent_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/voice_consents.py#L239) · [Erlang source/spec](../src/resources/openai_audio_voice_consents.erl#L145).

```text
client.audio.voice_consents.delete(consent_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VoiceConsentDeleted
```

```erlang
-spec delete(openai:client(), binary()) -> result().
-spec delete(openai:client(), binary(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `consent_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `voice_consent_deleted`, subject to non-strict native/text fallback. Python result: `VoiceConsentDeleted`.

**Modes:** the `response_mode` option: `voice_consent_deleted` (default), `{raw, voice_consent_deleted}` or `{body, voice_consent_deleted}`.

**Mapping / differences:** Required argument groups do not imply consent/access policy validation; real consent/sample prerequisites remain external.

```python
result = client.audio.voice_consents.delete(consent_id, **options)
```

```erlang
Result = openai_audio_voice_consents:delete(Client, ID, Options).
```

### audio.voices

#### audio.voices.create

Create audio.voices using the shared Client pipeline.

**HTTP:** POST `/audio/voices`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/voices.py#L148) · [Erlang source/spec](../src/resources/openai_audio_voices.erl#L40).

```text
client.audio.voices.create(*, audio_sample: FileTypes | Omit = omit, consent: str | Omit = omit, name: str, type: Literal['audio_sample'] | Literal['prompt'] | Omit = omit, prompt: str | Omit = omit, model: Union[str, Union[Literal['auto'], Literal['2026-10-08']]] | Omit = omit, script_hint: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Voice
```

```erlang
-spec create(openai:client(), create_params()) -> result().
-spec create(openai:client(), create_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `audio_sample`: `FileTypes \| Omit` | `omit` | `Params.audio_sample` |
| `consent`: `str \| Omit` | `omit` | `Params.consent` |
| `name`: `str` | `required` | `Params.name` |
| `type`: `Literal['audio_sample'] \| Literal['prompt'] \| Omit` | `omit` | `Params.type` |
| `prompt`: `str \| Omit` | `omit` | `Params.prompt` |
| `model`: `Union[str, Union[Literal['auto'], Literal['2026-10-08']]] \| Omit` | `omit` | `Params.model` |
| `script_hint`: `str \| Omit` | `omit` | `Params.script_hint` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Alternative required groups:** `audio_sample` + `consent` + `name`; `name` + `prompt` + `type`.

**Erlang presence groups:** `[[name, audio_sample, consent], [name, prompt, type]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `voice`, subject to non-strict native/text fallback. Python result: `Voice`.

**Modes:** the `response_mode` option: `voice` (default), `{raw, voice}` or `{body, voice}`.

**Mapping / differences:** Required argument groups do not imply consent/access policy validation; real consent/sample prerequisites remain external.

```python
result = client.audio.voices.create(**params, **options)
```

```erlang
Result = openai_audio_voices:create(Client, Params, Options).
```

#### audio.voices.delete

Delete audio.voices using the shared Client pipeline.

**HTTP:** DELETE `/audio/voices/{voice_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/voices.py#L196) · [Erlang source/spec](../src/resources/openai_audio_voices.erl#L64).

```text
client.audio.voices.delete(voice_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VoiceDeleted
```

```erlang
-spec delete(openai:client(), binary()) -> result().
-spec delete(openai:client(), binary(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `voice_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `voice_deleted`, subject to non-strict native/text fallback. Python result: `VoiceDeleted`.

**Modes:** the `response_mode` option: `voice_deleted` (default), `{raw, voice_deleted}` or `{body, voice_deleted}`.

**Mapping / differences:** Required argument groups do not imply consent/access policy validation; real consent/sample prerequisites remain external.

```python
result = client.audio.voices.delete(voice_id, **options)
```

```erlang
Result = openai_audio_voices:delete(Client, ID, Options).
```

### batches

#### batches.create

Create batches using the shared Client pipeline.

**HTTP:** POST `/batches`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/batches.py#L47) · [Erlang source/spec](../src/resources/openai_batches.erl#L35).

```text
client.batches.create(*, completion_window: Literal['24h'], endpoint: Literal['/v1/responses', '/v1/chat/completions', '/v1/embeddings', '/v1/completions', '/v1/moderations', '/v1/images/generations', '/v1/images/edits', '/v1/videos'], input_file_id: str, metadata: Optional[Metadata] | Omit = omit, output_expires_after: batch_create_params.OutputExpiresAfter | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Batch
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `completion_window`: `Literal['24h']` | `required` | `Params.completion_window` |
| `endpoint`: `Literal['/v1/responses', '/v1/chat/completions', '/v1/embeddings', '/v1/completions', '/v1/moderations', '/v1/images/generations', '/v1/images/edits', '/v1/videos']` | `required` | `Params.endpoint` |
| `input_file_id`: `str` | `required` | `Params.input_file_id` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `output_expires_after`: `batch_create_params.OutputExpiresAfter \| Omit` | `omit` | `Params.output_expires_after` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `batch`, subject to non-strict native/text fallback. Python result: `Batch`.

**Modes:** the `response_mode` option: `batch` (default), `{raw, batch}` or `{body, batch}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.batches.create(**params, **options)
```

```erlang
Result = openai_batches:create(Client, Params, Options).
```

#### batches.retrieve

Retrieve batches using the shared Client pipeline.

**HTTP:** GET `/batches/{batch_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/batches.py#L136) · [Erlang source/spec](../src/resources/openai_batches.erl#L58).

```text
client.batches.retrieve(batch_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Batch
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `batch_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `batch`, subject to non-strict native/text fallback. Python result: `Batch`.

**Modes:** the `response_mode` option: `batch` (default), `{raw, batch}` or `{body, batch}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.batches.retrieve(batch_id, **options)
```

```erlang
Result = openai_batches:retrieve(Client, BatchId, Options).
```

#### batches.list

List batches using the shared Client pipeline.

**HTTP:** GET `/batches`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/batches.py#L173) · [Erlang source/spec](../src/resources/openai_batches.erl#L81).

```text
client.batches.list(*, after: str | Omit = omit, limit: int | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[Batch]
```

```erlang
-spec list(openai:client(), list_params()) -> openai_page:result().
-spec list(openai:client(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `batch`, pagination `cursor`. Python result: `SyncCursorPage[Batch]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.batches.list(**params, **options)
```

```erlang
Result = openai_batches:list(Client, Params, Options).
```

#### batches.cancel

Cancel batches using the shared Client pipeline.

**HTTP:** POST `/batches/{batch_id}/cancel`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/batches.py#L226) · [Erlang source/spec](../src/resources/openai_batches.erl#L104).

```text
client.batches.cancel(batch_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Batch
```

```erlang
-spec cancel(openai:client(), binary()) -> openai:result().
-spec cancel(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `batch_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `batch`, subject to non-strict native/text fallback. Python result: `Batch`.

**Modes:** the `response_mode` option: `batch` (default), `{raw, batch}` or `{body, batch}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.batches.cancel(batch_id, **options)
```

```erlang
Result = openai_batches:cancel(Client, BatchId, Options).
```

### chat.completions

#### chat.completions.create

Create chat.completions using the shared Client pipeline.

**HTTP:** POST `/chat/completions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/chat/completions/completions.py#L1563) · [Erlang source/spec](../src/resources/openai_chat_completions.erl#L88).

```text
client.chat.completions.create(*, messages: Iterable[ChatCompletionMessageParam], model: Union[str, ChatModel], audio: Optional[ChatCompletionAudioParam] | Omit = omit, frequency_penalty: Optional[float] | Omit = omit, function_call: completion_create_params.FunctionCall | Omit = omit, functions: Iterable[completion_create_params.Function] | Omit = omit, logit_bias: Optional[Dict[str, int]] | Omit = omit, logprobs: Optional[bool] | Omit = omit, max_completion_tokens: Optional[int] | Omit = omit, max_tokens: Optional[int] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, modalities: Optional[List[Literal['text', 'audio']]] | Omit = omit, moderation: Optional[completion_create_params.Moderation] | Omit = omit, n: Optional[int] | Omit = omit, parallel_tool_calls: bool | Omit = omit, prediction: Optional[ChatCompletionPredictionContentParam] | Omit = omit, presence_penalty: Optional[float] | Omit = omit, prompt_cache_key: Optional[str] | Omit = omit, prompt_cache_options: completion_create_params.PromptCacheOptions | Omit = omit, prompt_cache_retention: Optional[Literal['in_memory', '24h']] | Omit = omit, reasoning_effort: Optional[ReasoningEffort] | Omit = omit, response_format: completion_create_params.ResponseFormat | Omit = omit, safety_identifier: Optional[str] | Omit = omit, seed: Optional[int] | Omit = omit, service_tier: Optional[Literal['auto', 'default', 'flex', 'scale', 'priority', 'fast']] | Omit = omit, stop: Union[str, SequenceNotStr[str], None] | Omit = omit, store: Optional[bool] | Omit = omit, stream: Optional[Literal[False]] | Literal[True] | Omit = omit, stream_options: Optional[ChatCompletionStreamOptionsParam] | Omit = omit, temperature: Optional[float] | Omit = omit, tool_choice: ChatCompletionToolChoiceOptionParam | Omit = omit, tools: Iterable[ChatCompletionToolUnionParam] | Omit = omit, top_logprobs: Optional[int] | Omit = omit, top_p: Optional[float] | Omit = omit, user: str | Omit = omit, verbosity: Optional[Literal['low', 'medium', 'high']] | Omit = omit, web_search_options: completion_create_params.WebSearchOptions | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ChatCompletion | Stream[ChatCompletionChunk]
```

```erlang
-spec create(openai:client(), create_params()) -> result().
-spec create(openai:client(), create_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `messages`: `Iterable[ChatCompletionMessageParam]` | `required` | `Params.messages` |
| `model`: `Union[str, ChatModel]` | `required` | `Params.model` |
| `audio`: `Optional[ChatCompletionAudioParam] \| Omit` | `omit` | `Params.audio` |
| `frequency_penalty`: `Optional[float] \| Omit` | `omit` | `Params.frequency_penalty` |
| `function_call`: `completion_create_params.FunctionCall \| Omit` | `omit` | `Params.function_call` |
| `functions`: `Iterable[completion_create_params.Function] \| Omit` | `omit` | `Params.functions` |
| `logit_bias`: `Optional[Dict[str, int]] \| Omit` | `omit` | `Params.logit_bias` |
| `logprobs`: `Optional[bool] \| Omit` | `omit` | `Params.logprobs` |
| `max_completion_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_completion_tokens` |
| `max_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_tokens` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `modalities`: `Optional[List[Literal['text', 'audio']]] \| Omit` | `omit` | `Params.modalities` |
| `moderation`: `Optional[completion_create_params.Moderation] \| Omit` | `omit` | `Params.moderation` |
| `n`: `Optional[int] \| Omit` | `omit` | `Params.n` |
| `parallel_tool_calls`: `bool \| Omit` | `omit` | `Params.parallel_tool_calls` |
| `prediction`: `Optional[ChatCompletionPredictionContentParam] \| Omit` | `omit` | `Params.prediction` |
| `presence_penalty`: `Optional[float] \| Omit` | `omit` | `Params.presence_penalty` |
| `prompt_cache_key`: `Optional[str] \| Omit` | `omit` | `Params.prompt_cache_key` |
| `prompt_cache_options`: `completion_create_params.PromptCacheOptions \| Omit` | `omit` | `Params.prompt_cache_options` |
| `prompt_cache_retention`: `Optional[Literal['in_memory', '24h']] \| Omit` | `omit` | `Params.prompt_cache_retention` |
| `reasoning_effort`: `Optional[ReasoningEffort] \| Omit` | `omit` | `Params.reasoning_effort` |
| `response_format`: `completion_create_params.ResponseFormat \| Omit` | `omit` | `Params.response_format; typed helpers use schema + application validator` |
| `safety_identifier`: `Optional[str] \| Omit` | `omit` | `Params.safety_identifier` |
| `seed`: `Optional[int] \| Omit` | `omit` | `Params.seed` |
| `service_tier`: `Optional[Literal['auto', 'default', 'flex', 'scale', 'priority', 'fast']] \| Omit` | `omit` | `Params.service_tier` |
| `stop`: `Union[str, SequenceNotStr[str], None] \| Omit` | `omit` | `Params.stop` |
| `store`: `Optional[bool] \| Omit` | `omit` | `Params.store` |
| `stream`: `Optional[Literal[False]] \| Literal[True] \| Omit` | `omit` | `Params.stream` |
| `stream_options`: `Optional[ChatCompletionStreamOptionsParam] \| Omit` | `omit` | `Params.stream_options` |
| `temperature`: `Optional[float] \| Omit` | `omit` | `Params.temperature` |
| `tool_choice`: `ChatCompletionToolChoiceOptionParam \| Omit` | `omit` | `Params.tool_choice` |
| `tools`: `Iterable[ChatCompletionToolUnionParam] \| Omit` | `omit` | `Params.tools` |
| `top_logprobs`: `Optional[int] \| Omit` | `omit` | `Params.top_logprobs` |
| `top_p`: `Optional[float] \| Omit` | `omit` | `Params.top_p` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `verbosity`: `Optional[Literal['low', 'medium', 'high']] \| Omit` | `omit` | `Params.verbosity` |
| `web_search_options`: `completion_create_params.WebSearchOptions \| Omit` | `omit` | `Params.web_search_options` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Alternative required groups:** `messages` + `model`; `messages` + `model` + `stream`.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `chat_completion`, subject to non-strict native/text fallback. Python result: `ChatCompletion \| Stream[ChatCompletionChunk]`.

**Modes:** the `response_mode` option: `chat_completion` (default), `{raw, chat_completion}` or `{body, chat_completion}`. Named `stream => true` selects the semantic SSE cursor; raw parse shares that cursor.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.chat.completions.create(**params, **options)
```

```erlang
Result = openai_chat_completions:create(Client, Params, Options).
```

#### chat.completions.list

List chat.completions using the shared Client pipeline.

**HTTP:** GET `/chat/completions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/chat/completions/completions.py#L1757) · [Erlang source/spec](../src/resources/openai_chat_completions.erl#L101).

```text
client.chat.completions.list(*, after: str | Omit = omit, limit: int | Omit = omit, metadata: Optional[Metadata] | Omit = omit, model: str | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[ChatCompletion]
```

```erlang
-spec list(openai:client(), map()) -> openai_page:result().
-spec list(openai:client(), map(), openai_page:resource_options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `model`: `str \| Omit` | `omit` | `Params.model` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `chat_completion`, pagination `cursor`. Python result: `SyncCursorPage[ChatCompletion]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.chat.completions.list(**params, **options)
```

```erlang
Result = openai_chat_completions:list(Client, Params, Options).
```

#### chat.completions.retrieve

Retrieve chat.completions using the shared Client pipeline.

**HTTP:** GET `/chat/completions/{completion_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/chat/completions/completions.py#L1669) · [Erlang source/spec](../src/resources/openai_chat_completions.erl#L120).

```text
client.chat.completions.retrieve(completion_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ChatCompletion
```

```erlang
-spec retrieve(openai:client(), binary()) -> result().
-spec retrieve(openai:client(), binary(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `completion_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `chat_completion`, subject to non-strict native/text fallback. Python result: `ChatCompletion`.

**Modes:** the `response_mode` option: `chat_completion` (default), `{raw, chat_completion}` or `{body, chat_completion}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.chat.completions.retrieve(completion_id, **options)
```

```erlang
Result = openai_chat_completions:retrieve(Client, ID, Options).
```

#### chat.completions.update

Update chat.completions using the shared Client pipeline.

**HTTP:** POST `/chat/completions/{completion_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/chat/completions/completions.py#L1708) · [Erlang source/spec](../src/resources/openai_chat_completions.erl#L130).

```text
client.chat.completions.update(completion_id: str, *, metadata: Optional[Metadata], extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ChatCompletion
```

```erlang
-spec update(openai:client(), binary(), #{metadata := map() | null}) ->
                result().
-spec update(openai:client(),
             binary(),
             #{metadata := map() | null},
             options()) ->
                result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `completion_id`: `str` | `required` | `path ID argument` |
| `metadata`: `Optional[Metadata]` | `required` | `Params.metadata` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `chat_completion`, subject to non-strict native/text fallback. Python result: `ChatCompletion`.

**Modes:** the `response_mode` option: `chat_completion` (default), `{raw, chat_completion}` or `{body, chat_completion}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.chat.completions.update(completion_id, **params, **options)
```

```erlang
Result = openai_chat_completions:update(Client, ID, Params, Options).
```

#### chat.completions.delete

Delete chat.completions using the shared Client pipeline.

**HTTP:** DELETE `/chat/completions/{completion_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/chat/completions/completions.py#L1823) · [Erlang source/spec](../src/resources/openai_chat_completions.erl#L140).

```text
client.chat.completions.delete(completion_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ChatCompletionDeleted
```

```erlang
-spec delete(openai:client(), binary()) -> result().
-spec delete(openai:client(), binary(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `completion_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `chat_completion_deleted`, subject to non-strict native/text fallback. Python result: `ChatCompletionDeleted`.

**Modes:** the `response_mode` option: `chat_completion_deleted` (default), `{raw, chat_completion_deleted}` or `{body, chat_completion_deleted}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.chat.completions.delete(completion_id, **options)
```

```erlang
Result = openai_chat_completions:delete(Client, ID, Options).
```

### chat.completions.messages

#### chat.completions.messages.list

List chat.completions.messages using the shared Client pipeline.

**HTTP:** GET `/chat/completions/{completion_id}/messages`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/chat/completions/messages.py#L47) · [Erlang source/spec](../src/resources/openai_chat_completions_messages.erl#L17).

```text
client.chat.completions.messages.list(completion_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[ChatCompletionStoreMessage]
```

```erlang
-spec list(openai:client(), binary(), map()) -> openai_page:result().
-spec list(openai:client(),
           binary(),
           map(),
           openai_page:resource_options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `completion_id`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `chat_completion_store_message`, pagination `cursor`. Python result: `SyncCursorPage[ChatCompletionStoreMessage]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.chat.completions.messages.list(completion_id, **params, **options)
```

```erlang
Result = openai_chat_completions_messages:list(Client, ID, Params, Options).
```

### completions

#### completions.create

Create completions using the shared Client pipeline.

**HTTP:** POST `/completions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/completions.py#L527) · [Erlang source/spec](../src/resources/openai_completions.erl#L53).

```text
client.completions.create(*, model: Union[str, Literal['gpt-3.5-turbo-instruct', 'davinci-002', 'babbage-002']], prompt: Union[str, SequenceNotStr[str], Iterable[int], Iterable[Iterable[int]], None], best_of: Optional[int] | Omit = omit, echo: Optional[bool] | Omit = omit, frequency_penalty: Optional[float] | Omit = omit, logit_bias: Optional[Dict[str, int]] | Omit = omit, logprobs: Optional[int] | Omit = omit, max_tokens: Optional[int] | Omit = omit, n: Optional[int] | Omit = omit, presence_penalty: Optional[float] | Omit = omit, seed: Optional[int] | Omit = omit, stop: Union[str, SequenceNotStr[str], None] | Omit = omit, stream: Optional[Literal[False]] | Literal[True] | Omit = omit, stream_options: Optional[ChatCompletionStreamOptionsParam] | Omit = omit, suffix: Optional[str] | Omit = omit, temperature: Optional[float] | Omit = omit, top_p: Optional[float] | Omit = omit, user: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Completion | Stream[Completion]
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `model`: `Union[str, Literal['gpt-3.5-turbo-instruct', 'davinci-002', 'babbage-002']]` | `required` | `Params.model` |
| `prompt`: `Union[str, SequenceNotStr[str], Iterable[int], Iterable[Iterable[int]], None]` | `required` | `Params.prompt` |
| `best_of`: `Optional[int] \| Omit` | `omit` | `Params.best_of` |
| `echo`: `Optional[bool] \| Omit` | `omit` | `Params.echo` |
| `frequency_penalty`: `Optional[float] \| Omit` | `omit` | `Params.frequency_penalty` |
| `logit_bias`: `Optional[Dict[str, int]] \| Omit` | `omit` | `Params.logit_bias` |
| `logprobs`: `Optional[int] \| Omit` | `omit` | `Params.logprobs` |
| `max_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_tokens` |
| `n`: `Optional[int] \| Omit` | `omit` | `Params.n` |
| `presence_penalty`: `Optional[float] \| Omit` | `omit` | `Params.presence_penalty` |
| `seed`: `Optional[int] \| Omit` | `omit` | `Params.seed` |
| `stop`: `Union[str, SequenceNotStr[str], None] \| Omit` | `omit` | `Params.stop` |
| `stream`: `Optional[Literal[False]] \| Literal[True] \| Omit` | `omit` | `Params.stream` |
| `stream_options`: `Optional[ChatCompletionStreamOptionsParam] \| Omit` | `omit` | `Params.stream_options` |
| `suffix`: `Optional[str] \| Omit` | `omit` | `Params.suffix` |
| `temperature`: `Optional[float] \| Omit` | `omit` | `Params.temperature` |
| `top_p`: `Optional[float] \| Omit` | `omit` | `Params.top_p` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Alternative required groups:** `model` + `prompt`; `model` + `prompt` + `stream`.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `completion`, subject to non-strict native/text fallback. Python result: `Completion \| Stream[Completion]`.

**Modes:** the `response_mode` option: `completion` (default), `{raw, completion}` or `{body, completion}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.completions.create(**params, **options)
```

```erlang
Result = openai_completions:create(Client, Params, Options).
```

### containers

#### containers.create

Create containers using the shared Client pipeline.

**HTTP:** POST `/containers`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/containers/containers.py#L58) · [Erlang source/spec](../src/resources/openai_containers.erl#L92).

```text
client.containers.create(*, name: str, expires_after: container_create_params.ExpiresAfter | Omit = omit, file_ids: SequenceNotStr[str] | Omit = omit, memory_limit: Literal['1g', '4g', '16g', '64g'] | Omit = omit, network_policy: container_create_params.NetworkPolicy | Omit = omit, skills: Iterable[container_create_params.Skill] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ContainerCreateResponse
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `name`: `str` | `required` | `Params.name` |
| `expires_after`: `container_create_params.ExpiresAfter \| Omit` | `omit` | `Params.expires_after` |
| `file_ids`: `SequenceNotStr[str] \| Omit` | `omit` | `Params.file_ids` |
| `memory_limit`: `Literal['1g', '4g', '16g', '64g'] \| Omit` | `omit` | `Params.memory_limit` |
| `network_policy`: `container_create_params.NetworkPolicy \| Omit` | `omit` | `Params.network_policy` |
| `skills`: `Iterable[container_create_params.Skill] \| Omit` | `omit` | `Params.skills` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `container_create_response`, subject to non-strict native/text fallback. Python result: `ContainerCreateResponse`.

**Modes:** the `response_mode` option: `container_create_response` (default), `{raw, container_create_response}` or `{body, container_create_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.containers.create(**params, **options)
```

```erlang
Result = openai_containers:create(Client, Params, Options).
```

#### containers.delete

Delete containers using the shared Client pipeline.

**HTTP:** DELETE `/containers/{container_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/containers/containers.py#L220) · [Erlang source/spec](../src/resources/openai_containers.erl#L119).

```text
client.containers.delete(container_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec delete(openai:client(), binary()) -> openai:result().
-spec delete(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `container_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.containers.delete(container_id, **options)
```

```erlang
Result = openai_containers:delete(Client, ContainerId, Options).
```

#### containers.list

List containers using the shared Client pipeline.

**HTTP:** GET `/containers`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/containers/containers.py#L158) · [Erlang source/spec](../src/resources/openai_containers.erl#L145).

```text
client.containers.list(*, after: str | Omit = omit, limit: int | Omit = omit, name: str | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[ContainerListResponse]
```

```erlang
-spec list(openai:client(), list_params()) -> openai_page:result().
-spec list(openai:client(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `name`: `str \| Omit` | `omit` | `Params.name` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `container_list_response`, pagination `cursor`. Python result: `SyncCursorPage[ContainerListResponse]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.containers.list(**params, **options)
```

```erlang
Result = openai_containers:list(Client, Params, Options).
```

#### containers.retrieve

Retrieve containers using the shared Client pipeline.

**HTTP:** GET `/containers/{container_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/containers/containers.py#L121) · [Erlang source/spec](../src/resources/openai_containers.erl#L170).

```text
client.containers.retrieve(container_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ContainerRetrieveResponse
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `container_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `container_retrieve_response`, subject to non-strict native/text fallback. Python result: `ContainerRetrieveResponse`.

**Modes:** the `response_mode` option: `container_retrieve_response` (default), `{raw, container_retrieve_response}` or `{body, container_retrieve_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.containers.retrieve(container_id, **options)
```

```erlang
Result = openai_containers:retrieve(Client, ContainerId, Options).
```

### containers.files

#### containers.files.create

Create containers.files using the shared Client pipeline.

**HTTP:** POST `/containers/{container_id}/files`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/containers/files/files.py#L59) · [Erlang source/spec](../src/resources/openai_containers_files.erl#L37).

```text
client.containers.files.create(container_id: str, *, file: FileTypes | Omit = omit, file_id: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> FileCreateResponse
```

```erlang
-spec create(openai:client(), binary(), create_params()) ->
                openai:result().
-spec create(openai:client(), binary(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `container_id`: `str` | `required` | `path ID argument` |
| `file`: `FileTypes \| Omit` | `omit` | `Params.file` |
| `file_id`: `str \| Omit` | `omit` | `Params.file_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `file_create_response`, subject to non-strict native/text fallback. Python result: `FileCreateResponse`.

**Modes:** the `response_mode` option: `file_create_response` (default), `{raw, file_create_response}` or `{body, file_create_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.containers.files.create(container_id, **params, **options)
```

```erlang
Result = openai_containers_files:create(Client, ContainerId, Params, Options).
```

#### containers.files.delete

Delete containers.files using the shared Client pipeline.

**HTTP:** DELETE `/containers/{container_id}/files/{file_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/containers/files/files.py#L221) · [Erlang source/spec](../src/resources/openai_containers_files.erl#L62).

```text
client.containers.files.delete(file_id: str, *, container_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec delete(openai:client(), delete_ids()) -> openai:result().
-spec delete(openai:client(), delete_ids(), options()) ->
                openai:result().
```

**Composite IDs:** `#{container_id => ContainerId, file_id => FileId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `IDs.file_id` |
| `container_id`: `str` | `required` | `IDs.container_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.containers.files.delete(file_id, container_id=container_id, **options)
```

```erlang
Result = openai_containers_files:delete(Client, #{container_id => ContainerId, file_id => FileId}, Options).
```

#### containers.files.list

List containers.files using the shared Client pipeline.

**HTTP:** GET `/containers/{container_id}/files`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/containers/files/files.py#L160) · [Erlang source/spec](../src/resources/openai_containers_files.erl#L92).

```text
client.containers.files.list(container_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[FileListResponse]
```

```erlang
-spec list(openai:client(), binary(), list_params()) ->
              openai_page:result().
-spec list(openai:client(), binary(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `container_id`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `file_list_response`, pagination `cursor`. Python result: `SyncCursorPage[FileListResponse]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.containers.files.list(container_id, **params, **options)
```

```erlang
Result = openai_containers_files:list(Client, ContainerId, Params, Options).
```

#### containers.files.retrieve

Retrieve containers.files using the shared Client pipeline.

**HTTP:** GET `/containers/{container_id}/files/{file_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/containers/files/files.py#L120) · [Erlang source/spec](../src/resources/openai_containers_files.erl#L117).

```text
client.containers.files.retrieve(file_id: str, *, container_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> FileRetrieveResponse
```

```erlang
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
-spec retrieve(openai:client(), retrieve_ids(), options()) ->
                  openai:result().
```

**Composite IDs:** `#{container_id => ContainerId, file_id => FileId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `IDs.file_id` |
| `container_id`: `str` | `required` | `IDs.container_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `file_retrieve_response`, subject to non-strict native/text fallback. Python result: `FileRetrieveResponse`.

**Modes:** the `response_mode` option: `file_retrieve_response` (default), `{raw, file_retrieve_response}` or `{body, file_retrieve_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.containers.files.retrieve(file_id, container_id=container_id, **options)
```

```erlang
Result = openai_containers_files:retrieve(Client, #{container_id => ContainerId, file_id => FileId}, Options).
```

### containers.files.content

#### containers.files.content.retrieve

Retrieve containers.files.content using the shared Client pipeline.

**HTTP:** GET `/containers/{container_id}/files/{file_id}/content`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/containers/files/content.py#L43) · [Erlang source/spec](../src/resources/openai_containers_files_content.erl#L21).

```text
client.containers.files.content.retrieve(file_id: str, *, container_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> _legacy_response.HttpxBinaryResponseContent
```

```erlang
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
-spec retrieve(openai:client(), retrieve_ids(), options()) ->
                  openai:result().
```

**Composite IDs:** `#{container_id => ContainerId, file_id => FileId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `IDs.file_id` |
| `container_id`: `str` | `required` | `IDs.container_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Binary payload (text modes decode to UTF-8); raw/Body retain metadata and original bytes. Python result: `_legacy_response.HttpxBinaryResponseContent`.

**Modes:** the `response_mode` option: `binary` (default), `{raw, binary}` or `{body, binary}`.

**Mapping / differences:** Direct decoded bytes deliberately replace the Python binary wrapper; metadata/file helpers use raw/Body.

```python
result = client.containers.files.content.retrieve(file_id, container_id=container_id, **options)
```

```erlang
Result = openai_containers_files_content:retrieve(Client, #{container_id => ContainerId, file_id => FileId}, Options).
```

### content_provenance_checks

#### content_provenance_checks.create

Create content_provenance_checks using the shared Client pipeline.

**HTTP:** POST `/content_provenance_checks`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/content_provenance_checks.py#L43) · [Erlang source/spec](../src/resources/openai_content_provenance_checks.erl#L25).

```text
client.content_provenance_checks.create(*, file: FileTypes, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ContentProvenanceCheck
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file`: `FileTypes` | `required` | `Params.file` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `content_provenance_check`, subject to non-strict native/text fallback. Python result: `ContentProvenanceCheck`.

**Modes:** the `response_mode` option: `content_provenance_check` (default), `{raw, content_provenance_check}` or `{body, content_provenance_check}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.content_provenance_checks.create(**params, **options)
```

```erlang
Result = openai_content_provenance_checks:create(Client, Params, Options).
```

### conversations

#### conversations.create

Create conversations using the shared Client pipeline.

**HTTP:** POST `/conversations`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/conversations/conversations.py#L60) · [Erlang source/spec](../src/resources/openai_conversations.erl#L1551).

```text
client.conversations.create(*, items: Optional[Iterable[ResponseInputItemParam]] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Conversation
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `items`: `Optional[Iterable[ResponseInputItemParam]] \| Omit` | `omit` | `Params.items` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `conversation`, subject to non-strict native/text fallback. Python result: `Conversation`.

**Modes:** the `response_mode` option: `conversation` (default), `{raw, conversation}` or `{body, conversation}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.conversations.create(**params, **options)
```

```erlang
Result = openai_conversations:create(Client, Params, Options).
```

#### conversations.delete

Delete conversations using the shared Client pipeline.

**HTTP:** DELETE `/conversations/{conversation_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/conversations/conversations.py#L195) · [Erlang source/spec](../src/resources/openai_conversations.erl#L1577).

```text
client.conversations.delete(conversation_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ConversationDeletedResource
```

```erlang
-spec delete(openai:client(), binary()) -> openai:result().
-spec delete(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `conversation_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `conversation_deleted_resource`, subject to non-strict native/text fallback. Python result: `ConversationDeletedResource`.

**Modes:** the `response_mode` option: `conversation_deleted_resource` (default), `{raw, conversation_deleted_resource}` or `{body, conversation_deleted_resource}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.conversations.delete(conversation_id, **options)
```

```erlang
Result = openai_conversations:delete(Client, ConversationId, Options).
```

#### conversations.retrieve

Retrieve conversations using the shared Client pipeline.

**HTTP:** GET `/conversations/{conversation_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/conversations/conversations.py#L113) · [Erlang source/spec](../src/resources/openai_conversations.erl#L1602).

```text
client.conversations.retrieve(conversation_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Conversation
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `conversation_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `conversation`, subject to non-strict native/text fallback. Python result: `Conversation`.

**Modes:** the `response_mode` option: `conversation` (default), `{raw, conversation}` or `{body, conversation}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.conversations.retrieve(conversation_id, **options)
```

```erlang
Result = openai_conversations:retrieve(Client, ConversationId, Options).
```

#### conversations.update

Update conversations using the shared Client pipeline.

**HTTP:** POST `/conversations/{conversation_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/conversations/conversations.py#L150) · [Erlang source/spec](../src/resources/openai_conversations.erl#L1627).

```text
client.conversations.update(conversation_id: str, *, metadata: Optional[Metadata], extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Conversation
```

```erlang
-spec update(openai:client(), binary(), update_params()) ->
                openai:result().
-spec update(openai:client(), binary(), update_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `conversation_id`: `str` | `required` | `path ID argument` |
| `metadata`: `Optional[Metadata]` | `required` | `Params.metadata` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `conversation`, subject to non-strict native/text fallback. Python result: `Conversation`.

**Modes:** the `response_mode` option: `conversation` (default), `{raw, conversation}` or `{body, conversation}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.conversations.update(conversation_id, **params, **options)
```

```erlang
Result = openai_conversations:update(Client, ConversationId, Params, Options).
```

### conversations.items

#### conversations.items.create

Create conversations.items using the shared Client pipeline.

**HTTP:** POST `/conversations/{conversation_id}/items`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/conversations/items.py#L50) · [Erlang source/spec](../src/resources/openai_conversations_items.erl#L1562).

```text
client.conversations.items.create(conversation_id: str, *, items: Iterable[ResponseInputItemParam], include: List[ResponseIncludable] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ConversationItemList
```

```erlang
-spec create(openai:client(), binary(), create_params()) ->
                openai:result().
-spec create(openai:client(), binary(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `conversation_id`: `str` | `required` | `path ID argument` |
| `items`: `Iterable[ResponseInputItemParam]` | `required` | `Params.items` |
| `include`: `List[ResponseIncludable] \| Omit` | `omit` | `Params.include` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `conversation_item_list`, subject to non-strict native/text fallback. Python result: `ConversationItemList`.

**Modes:** the `response_mode` option: `conversation_item_list` (default), `{raw, conversation_item_list}` or `{body, conversation_item_list}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.conversations.items.create(conversation_id, **params, **options)
```

```erlang
Result = openai_conversations_items:create(Client, ConversationId, Params, Options).
```

#### conversations.items.delete

Delete conversations.items using the shared Client pipeline.

**HTTP:** DELETE `/conversations/{conversation_id}/items/{item_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/conversations/items.py#L228) · [Erlang source/spec](../src/resources/openai_conversations_items.erl#L1587).

```text
client.conversations.items.delete(item_id: str, *, conversation_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Conversation
```

```erlang
-spec delete(openai:client(), delete_ids()) -> openai:result().
-spec delete(openai:client(), delete_ids(), options()) ->
                openai:result().
```

**Composite IDs:** `#{conversation_id => ConversationId, item_id => ItemId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `item_id`: `str` | `required` | `IDs.item_id` |
| `conversation_id`: `str` | `required` | `IDs.conversation_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `conversation`, subject to non-strict native/text fallback. Python result: `Conversation`.

**Modes:** the `response_mode` option: `conversation` (default), `{raw, conversation}` or `{body, conversation}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.conversations.items.delete(item_id, conversation_id=conversation_id, **options)
```

```erlang
Result = openai_conversations_items:delete(Client, #{conversation_id => ConversationId, item_id => ItemId}, Options).
```

#### conversations.items.list

List conversations.items using the shared Client pipeline.

**HTTP:** GET `/conversations/{conversation_id}/items`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/conversations/items.py#L148) · [Erlang source/spec](../src/resources/openai_conversations_items.erl#L1618).

```text
client.conversations.items.list(conversation_id: str, *, after: str | Omit = omit, include: List[ResponseIncludable] | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncConversationCursorPage[ConversationItem]
```

```erlang
-spec list(openai:client(), binary(), list_params()) ->
              openai_page:result().
-spec list(openai:client(), binary(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `conversation_id`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `include`: `List[ResponseIncludable] \| Omit` | `omit` | `Params.include` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `conversation_item`, pagination `conversation_cursor`. Python result: `SyncConversationCursorPage[ConversationItem]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.conversations.items.list(conversation_id, **params, **options)
```

```erlang
Result = openai_conversations_items:list(Client, ConversationId, Params, Options).
```

#### conversations.items.retrieve

Retrieve conversations.items using the shared Client pipeline.

**HTTP:** GET `/conversations/{conversation_id}/items/{item_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/conversations/items.py#L97) · [Erlang source/spec](../src/resources/openai_conversations_items.erl#L1643).

```text
client.conversations.items.retrieve(item_id: str, *, conversation_id: str, include: List[ResponseIncludable] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ConversationItem
```

```erlang
-spec retrieve(openai:client(), retrieve_ids(), retrieve_params()) ->
                  openai:result().
-spec retrieve(openai:client(),
               retrieve_ids(),
               retrieve_params(),
               options()) ->
                  openai:result().
```

**Composite IDs:** `#{conversation_id => ConversationId, item_id => ItemId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `item_id`: `str` | `required` | `IDs.item_id` |
| `conversation_id`: `str` | `required` | `IDs.conversation_id` |
| `include`: `List[ResponseIncludable] \| Omit` | `omit` | `Params.include` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `conversation_item`, subject to non-strict native/text fallback. Python result: `ConversationItem`.

**Modes:** the `response_mode` option: `conversation_item` (default), `{raw, conversation_item}` or `{body, conversation_item}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.conversations.items.retrieve(item_id, conversation_id=conversation_id, **params, **options)
```

```erlang
Result = openai_conversations_items:retrieve(Client, #{conversation_id => ConversationId, item_id => ItemId}, Params, Options).
```

### decisions

#### decisions.create

Create decisions using the shared Client pipeline.

**HTTP:** POST `/decisions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/decisions.py#L42) · [Erlang source/spec](../src/resources/openai_decisions.erl#L258).

```text
client.decisions.create(*, input: Union[str, Iterable[decision_create_params.InputUnionMember1]], model: str, questions: Iterable[decision_create_params.Question], prompt_cache_key: Optional[str] | Omit = omit, prompt_cache_options: Optional[decision_create_params.PromptCacheOptions] | Omit = omit, safety_identifier: Optional[str] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Decision
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `input`: `Union[str, Iterable[decision_create_params.InputUnionMember1]]` | `required` | `Params.input` |
| `model`: `str` | `required` | `Params.model` |
| `questions`: `Iterable[decision_create_params.Question]` | `required` | `Params.questions` |
| `prompt_cache_key`: `Optional[str] \| Omit` | `omit` | `Params.prompt_cache_key` |
| `prompt_cache_options`: `Optional[decision_create_params.PromptCacheOptions] \| Omit` | `omit` | `Params.prompt_cache_options` |
| `safety_identifier`: `Optional[str] \| Omit` | `omit` | `Params.safety_identifier` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `decision`, subject to non-strict native/text fallback. Python result: `Decision`.

**Modes:** the `response_mode` option: `decision` (default), `{raw, decision}` or `{body, decision}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.decisions.create(**params, **options)
```

```erlang
Result = openai_decisions:create(Client, Params, Options).
```

### embeddings

#### embeddings.create

Create embeddings using the shared Client pipeline.

**HTTP:** POST `/embeddings`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/embeddings.py#L49) · [Erlang source/spec](../src/resources/openai_embeddings.erl#L22).

```text
client.embeddings.create(*, input: Union[str, SequenceNotStr[str], Iterable[int], Iterable[Iterable[int]]], model: Union[str, EmbeddingModel], dimensions: int | Omit = omit, encoding_format: Literal['float', 'base64'] | Omit = omit, user: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> CreateEmbeddingResponse
```

```erlang
-spec create(openai:client(), params()) -> result().
-spec create(openai:client(), params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `input`: `Union[str, SequenceNotStr[str], Iterable[int], Iterable[Iterable[int]]]` | `required` | `Params.input` |
| `model`: `Union[str, EmbeddingModel]` | `required` | `Params.model` |
| `dimensions`: `int \| Omit` | `omit` | `Params.dimensions` |
| `encoding_format`: `Literal['float', 'base64'] \| Omit` | `omit` | `Params.encoding_format` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `embedding_response`, subject to non-strict native/text fallback. Python result: `CreateEmbeddingResponse`.

**Modes:** the `response_mode` option: `embedding_response` (default), `{raw, embedding_response}` or `{body, embedding_response}`.

**Mapping / differences:** Omitted encoding_format selects automatic base64 float32 decoding; explicit encoding_format does not. Nonfinite markers have the serialization rules above.

```python
result = client.embeddings.create(**params, **options)
```

```erlang
Result = openai_embeddings:create(Client, Params, Options).
```

### evals

#### evals.create

Create evals using the shared Client pipeline.

**HTTP:** POST `/evals`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/evals.py#L64) · [Erlang source/spec](../src/resources/openai_evals.erl#L236).

```text
client.evals.create(*, data_source_config: eval_create_params.DataSourceConfig, testing_criteria: Iterable[eval_create_params.TestingCriterion], metadata: Optional[Metadata] | Omit = omit, name: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> EvalCreateResponse
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `data_source_config`: `eval_create_params.DataSourceConfig` | `required` | `Params.data_source_config` |
| `testing_criteria`: `Iterable[eval_create_params.TestingCriterion]` | `required` | `Params.testing_criteria` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `name`: `str \| Omit` | `omit` | `Params.name` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `eval_create_response`, subject to non-strict native/text fallback. Python result: `EvalCreateResponse`.

**Modes:** the `response_mode` option: `eval_create_response` (default), `{raw, eval_create_response}` or `{body, eval_create_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.create(**params, **options)
```

```erlang
Result = openai_evals:create(Client, Params, Options).
```

#### evals.delete

Delete evals using the shared Client pipeline.

**HTTP:** DELETE `/evals/{eval_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/evals.py#L283) · [Erlang source/spec](../src/resources/openai_evals.erl#L261).

```text
client.evals.delete(eval_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> EvalDeleteResponse
```

```erlang
-spec delete(openai:client(), binary()) -> openai:result().
-spec delete(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `eval_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `eval_delete_response`, subject to non-strict native/text fallback. Python result: `EvalDeleteResponse`.

**Modes:** the `response_mode` option: `eval_delete_response` (default), `{raw, eval_delete_response}` or `{body, eval_delete_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.delete(eval_id, **options)
```

```erlang
Result = openai_evals:delete(Client, EvalId, Options).
```

#### evals.list

List evals using the shared Client pipeline.

**HTTP:** GET `/evals`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/evals.py#L225) · [Erlang source/spec](../src/resources/openai_evals.erl#L286).

```text
client.evals.list(*, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, order_by: Literal['created_at', 'updated_at'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[EvalListResponse]
```

```erlang
-spec list(openai:client(), list_params()) -> openai_page:result().
-spec list(openai:client(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `order_by`: `Literal['created_at', 'updated_at'] \| Omit` | `omit` | `Params.order_by` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `eval_list_response`, pagination `cursor`. Python result: `SyncCursorPage[EvalListResponse]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.list(**params, **options)
```

```erlang
Result = openai_evals:list(Client, Params, Options).
```

#### evals.retrieve

Retrieve evals using the shared Client pipeline.

**HTTP:** GET `/evals/{eval_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/evals.py#L133) · [Erlang source/spec](../src/resources/openai_evals.erl#L311).

```text
client.evals.retrieve(eval_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> EvalRetrieveResponse
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `eval_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `eval_retrieve_response`, subject to non-strict native/text fallback. Python result: `EvalRetrieveResponse`.

**Modes:** the `response_mode` option: `eval_retrieve_response` (default), `{raw, eval_retrieve_response}` or `{body, eval_retrieve_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.retrieve(eval_id, **options)
```

```erlang
Result = openai_evals:retrieve(Client, EvalId, Options).
```

#### evals.update

Update evals using the shared Client pipeline.

**HTTP:** POST `/evals/{eval_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/evals.py#L170) · [Erlang source/spec](../src/resources/openai_evals.erl#L336).

```text
client.evals.update(eval_id: str, *, metadata: Optional[Metadata] | Omit = omit, name: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> EvalUpdateResponse
```

```erlang
-spec update(openai:client(), binary(), update_params()) ->
                openai:result().
-spec update(openai:client(), binary(), update_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `eval_id`: `str` | `required` | `path ID argument` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `name`: `str \| Omit` | `omit` | `Params.name` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `eval_update_response`, subject to non-strict native/text fallback. Python result: `EvalUpdateResponse`.

**Modes:** the `response_mode` option: `eval_update_response` (default), `{raw, eval_update_response}` or `{body, eval_update_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.update(eval_id, **params, **options)
```

```erlang
Result = openai_evals:update(Client, EvalId, Params, Options).
```

### evals.runs

#### evals.runs.cancel

Cancel evals.runs using the shared Client pipeline.

**HTTP:** POST `/evals/{eval_id}/runs/{run_id}/cancel`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/runs/runs.py#L266) · [Erlang source/spec](../src/resources/openai_evals_runs.erl#L786).

```text
client.evals.runs.cancel(run_id: str, *, eval_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> RunCancelResponse
```

```erlang
-spec cancel(openai:client(), cancel_ids()) -> openai:result().
-spec cancel(openai:client(), cancel_ids(), options()) ->
                openai:result().
```

**Composite IDs:** `#{eval_id => EvalId, run_id => RunId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `run_id`: `str` | `required` | `IDs.run_id` |
| `eval_id`: `str` | `required` | `IDs.eval_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `run_cancel_response`, subject to non-strict native/text fallback. Python result: `RunCancelResponse`.

**Modes:** the `response_mode` option: `run_cancel_response` (default), `{raw, run_cancel_response}` or `{body, run_cancel_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.runs.cancel(run_id, eval_id=eval_id, **options)
```

```erlang
Result = openai_evals_runs:cancel(Client, #{eval_id => EvalId, run_id => RunId}, Options).
```

#### evals.runs.create

Create evals.runs using the shared Client pipeline.

**HTTP:** POST `/evals/{eval_id}/runs`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/runs/runs.py#L64) · [Erlang source/spec](../src/resources/openai_evals_runs.erl#L813).

```text
client.evals.runs.create(eval_id: str, *, data_source: run_create_params.DataSource, metadata: Optional[Metadata] | Omit = omit, name: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> RunCreateResponse
```

```erlang
-spec create(openai:client(), binary(), create_params()) ->
                openai:result().
-spec create(openai:client(), binary(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `eval_id`: `str` | `required` | `path ID argument` |
| `data_source`: `run_create_params.DataSource` | `required` | `Params.data_source` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `name`: `str \| Omit` | `omit` | `Params.name` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `run_create_response`, subject to non-strict native/text fallback. Python result: `RunCreateResponse`.

**Modes:** the `response_mode` option: `run_create_response` (default), `{raw, run_create_response}` or `{body, run_create_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.runs.create(eval_id, **params, **options)
```

```erlang
Result = openai_evals_runs:create(Client, EvalId, Params, Options).
```

#### evals.runs.delete

Delete evals.runs using the shared Client pipeline.

**HTTP:** DELETE `/evals/{eval_id}/runs/{run_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/runs/runs.py#L226) · [Erlang source/spec](../src/resources/openai_evals_runs.erl#L838).

```text
client.evals.runs.delete(run_id: str, *, eval_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> RunDeleteResponse
```

```erlang
-spec delete(openai:client(), delete_ids()) -> openai:result().
-spec delete(openai:client(), delete_ids(), options()) ->
                openai:result().
```

**Composite IDs:** `#{eval_id => EvalId, run_id => RunId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `run_id`: `str` | `required` | `IDs.run_id` |
| `eval_id`: `str` | `required` | `IDs.eval_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `run_delete_response`, subject to non-strict native/text fallback. Python result: `RunDeleteResponse`.

**Modes:** the `response_mode` option: `run_delete_response` (default), `{raw, run_delete_response}` or `{body, run_delete_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.runs.delete(run_id, eval_id=eval_id, **options)
```

```erlang
Result = openai_evals_runs:delete(Client, #{eval_id => EvalId, run_id => RunId}, Options).
```

#### evals.runs.list

List evals.runs using the shared Client pipeline.

**HTTP:** GET `/evals/{eval_id}/runs`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/runs/runs.py#L165) · [Erlang source/spec](../src/resources/openai_evals_runs.erl#L865).

```text
client.evals.runs.list(eval_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, status: Literal['queued', 'in_progress', 'completed', 'canceled', 'failed'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[RunListResponse]
```

```erlang
-spec list(openai:client(), binary(), list_params()) ->
              openai_page:result().
-spec list(openai:client(), binary(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `eval_id`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `status`: `Literal['queued', 'in_progress', 'completed', 'canceled', 'failed'] \| Omit` | `omit` | `Params.status` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `run_list_response`, pagination `cursor`. Python result: `SyncCursorPage[RunListResponse]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.runs.list(eval_id, **params, **options)
```

```erlang
Result = openai_evals_runs:list(Client, EvalId, Params, Options).
```

#### evals.runs.retrieve

Retrieve evals.runs using the shared Client pipeline.

**HTTP:** GET `/evals/{eval_id}/runs/{run_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/runs/runs.py#L125) · [Erlang source/spec](../src/resources/openai_evals_runs.erl#L890).

```text
client.evals.runs.retrieve(run_id: str, *, eval_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> RunRetrieveResponse
```

```erlang
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
-spec retrieve(openai:client(), retrieve_ids(), options()) ->
                  openai:result().
```

**Composite IDs:** `#{eval_id => EvalId, run_id => RunId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `run_id`: `str` | `required` | `IDs.run_id` |
| `eval_id`: `str` | `required` | `IDs.eval_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `run_retrieve_response`, subject to non-strict native/text fallback. Python result: `RunRetrieveResponse`.

**Modes:** the `response_mode` option: `run_retrieve_response` (default), `{raw, run_retrieve_response}` or `{body, run_retrieve_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.runs.retrieve(run_id, eval_id=eval_id, **options)
```

```erlang
Result = openai_evals_runs:retrieve(Client, #{eval_id => EvalId, run_id => RunId}, Options).
```

### evals.runs.output_items

#### evals.runs.output_items.list

List evals.runs.output_items using the shared Client pipeline.

**HTTP:** GET `/evals/{eval_id}/runs/{run_id}/output_items`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/runs/output_items.py#L94) · [Erlang source/spec](../src/resources/openai_evals_runs_output_items.erl#L32).

```text
client.evals.runs.output_items.list(run_id: str, *, eval_id: str, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, status: Literal['fail', 'pass'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[OutputItemListResponse]
```

```erlang
-spec list(openai:client(), list_ids(), list_params()) ->
              openai_page:result().
-spec list(openai:client(), list_ids(), list_params(), options()) ->
              openai_page:result().
```

**Composite IDs:** `#{eval_id => EvalId, run_id => RunId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `run_id`: `str` | `required` | `IDs.run_id` |
| `eval_id`: `str` | `required` | `IDs.eval_id` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `status`: `Literal['fail', 'pass'] \| Omit` | `omit` | `Params.status` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `output_item_list_response`, pagination `cursor`. Python result: `SyncCursorPage[OutputItemListResponse]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.runs.output_items.list(run_id, eval_id=eval_id, **params, **options)
```

```erlang
Result = openai_evals_runs_output_items:list(Client, #{eval_id => EvalId, run_id => RunId}, Params, Options).
```

#### evals.runs.output_items.retrieve

Retrieve evals.runs.output_items using the shared Client pipeline.

**HTTP:** GET `/evals/{eval_id}/runs/{run_id}/output_items/{output_item_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/evals/runs/output_items.py#L46) · [Erlang source/spec](../src/resources/openai_evals_runs_output_items.erl#L63).

```text
client.evals.runs.output_items.retrieve(output_item_id: str, *, eval_id: str, run_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> OutputItemRetrieveResponse
```

```erlang
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
-spec retrieve(openai:client(), retrieve_ids(), options()) ->
                  openai:result().
```

**Composite IDs:** `#{eval_id => EvalId, run_id => RunId, output_item_id => OutputItemId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `output_item_id`: `str` | `required` | `IDs.output_item_id` |
| `eval_id`: `str` | `required` | `IDs.eval_id` |
| `run_id`: `str` | `required` | `IDs.run_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `output_item_retrieve_response`, subject to non-strict native/text fallback. Python result: `OutputItemRetrieveResponse`.

**Modes:** the `response_mode` option: `output_item_retrieve_response` (default), `{raw, output_item_retrieve_response}` or `{body, output_item_retrieve_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.evals.runs.output_items.retrieve(output_item_id, eval_id=eval_id, run_id=run_id, **options)
```

```erlang
Result = openai_evals_runs_output_items:retrieve(Client, #{eval_id => EvalId, run_id => RunId, output_item_id => OutputItemId}, Options).
```

### files

#### files.create

Create files using the shared Client pipeline.

**HTTP:** POST `/files`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/files.py#L63) · [Erlang source/spec](../src/resources/openai_files.erl#L51).

```text
client.files.create(*, file: FileTypes, purpose: FilePurpose, expires_after: file_create_params.ExpiresAfter | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> FileObject
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file`: `FileTypes` | `required` | `Params.file` |
| `purpose`: `FilePurpose` | `required` | `Params.purpose` |
| `expires_after`: `file_create_params.ExpiresAfter \| Omit` | `omit` | `Params.expires_after` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `file_object`, subject to non-strict native/text fallback. Python result: `FileObject`.

**Modes:** the `response_mode` option: `file_object` (default), `{raw, file_object}` or `{body, file_object}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.files.create(**params, **options)
```

```erlang
Result = openai_files:create(Client, Params, Options).
```

#### files.retrieve

Retrieve files using the shared Client pipeline.

**HTTP:** GET `/files/{file_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/files.py#L157) · [Erlang source/spec](../src/resources/openai_files.erl#L107).

```text
client.files.retrieve(file_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> FileObject
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `file_object`, subject to non-strict native/text fallback. Python result: `FileObject`.

**Modes:** the `response_mode` option: `file_object` (default), `{raw, file_object}` or `{body, file_object}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.files.retrieve(file_id, **options)
```

```erlang
Result = openai_files:retrieve(Client, ID, Options).
```

#### files.delete

Delete files using the shared Client pipeline.

**HTTP:** DELETE `/files/{file_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/files.py#L256) · [Erlang source/spec](../src/resources/openai_files.erl#L118).

```text
client.files.delete(file_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> FileDeleted
```

```erlang
-spec delete(openai:client(), binary()) -> openai:result().
-spec delete(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `file_deleted`, subject to non-strict native/text fallback. Python result: `FileDeleted`.

**Modes:** the `response_mode` option: `file_deleted` (default), `{raw, file_deleted}` or `{body, file_deleted}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.files.delete(file_id, **options)
```

```erlang
Result = openai_files:delete(Client, ID, Options).
```

#### files.list

List files using the shared Client pipeline.

**HTTP:** GET `/files`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/files.py#L194) · [Erlang source/spec](../src/resources/openai_files.erl#L129).

```text
client.files.list(*, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, purpose: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[FileObject]
```

```erlang
-spec list(openai:client(), map()) -> openai_page:result().
-spec list(openai:client(), map(), options()) -> openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `purpose`: `str \| Omit` | `omit` | `Params.purpose` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `file_object`, pagination `cursor`. Python result: `SyncCursorPage[FileObject]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.files.list(**params, **options)
```

```erlang
Result = openai_files:list(Client, Params, Options).
```

#### files.content

Read content of files using the shared Client pipeline.

**HTTP:** GET `/files/{file_id}/content`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/files.py#L293) · [Erlang source/spec](../src/resources/openai_files.erl#L149).

```text
client.files.content(file_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> _legacy_response.HttpxBinaryResponseContent
```

```erlang
-spec content(openai:client(), binary()) -> openai:result().
-spec content(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Binary payload (text modes decode to UTF-8); raw/Body retain metadata and original bytes. Python result: `_legacy_response.HttpxBinaryResponseContent`.

**Modes:** the `response_mode` option: `binary` (default), `{raw, binary}` or `{body, binary}`.

**Mapping / differences:** Direct decoded bytes deliberately replace the Python binary wrapper; metadata/file helpers use raw/Body.

```python
result = client.files.content(file_id, **options)
```

```erlang
Result = openai_files:content(Client, ID, Options).
```

#### files.retrieve_content

Retrieve content files using the shared Client pipeline.

**HTTP:** GET `/files/{file_id}/content`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/files.py#L332) · [Erlang source/spec](../src/resources/openai_files.erl#L168).

```text
client.files.retrieve_content(file_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> str
```

```erlang
-spec retrieve_content(openai:client(), binary()) -> openai:result().
-spec retrieve_content(openai:client(), binary(), options()) ->
                          openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Binary payload (text modes decode to UTF-8); raw/Body retain metadata and original bytes. Python result: `str`.

**Modes:** the `response_mode` option: `text` (default), `{raw, text}` or `{body, text}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.files.retrieve_content(file_id, **options)
```

```erlang
Result = openai_files:retrieve_content(Client, ID, Options).
```

### fine_tuning.alpha.graders

#### fine_tuning.alpha.graders.run

Run fine_tuning.alpha.graders using the shared Client pipeline.

**HTTP:** POST `/fine_tuning/alpha/graders/run`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/alpha/graders.py#L43) · [Erlang source/spec](../src/resources/openai_fine_tuning_alpha_graders.erl#L32).

```text
client.fine_tuning.alpha.graders.run(*, grader: grader_run_params.Grader, model_sample: str, item: object | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> GraderRunResponse
```

```erlang
-spec run(openai:client(), run_params()) -> openai:result().
-spec run(openai:client(), run_params(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `grader`: `grader_run_params.Grader` | `required` | `Params.grader` |
| `model_sample`: `str` | `required` | `Params.model_sample` |
| `item`: `object \| Omit` | `omit` | `Params.item` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `grader_run_response`, subject to non-strict native/text fallback. Python result: `GraderRunResponse`.

**Modes:** the `response_mode` option: `grader_run_response` (default), `{raw, grader_run_response}` or `{body, grader_run_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.alpha.graders.run(**params, **options)
```

```erlang
Result = openai_fine_tuning_alpha_graders:run(Client, Params, Options).
```

#### fine_tuning.alpha.graders.validate

Validate fine_tuning.alpha.graders using the shared Client pipeline.

**HTTP:** POST `/fine_tuning/alpha/graders/validate`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/alpha/graders.py#L101) · [Erlang source/spec](../src/resources/openai_fine_tuning_alpha_graders.erl#L55).

```text
client.fine_tuning.alpha.graders.validate(*, grader: grader_validate_params.Grader, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> GraderValidateResponse
```

```erlang
-spec validate(openai:client(), validate_params()) -> openai:result().
-spec validate(openai:client(), validate_params(), options()) ->
                  openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `grader`: `grader_validate_params.Grader` | `required` | `Params.grader` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `grader_validate_response`, subject to non-strict native/text fallback. Python result: `GraderValidateResponse`.

**Modes:** the `response_mode` option: `grader_validate_response` (default), `{raw, grader_validate_response}` or `{body, grader_validate_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.alpha.graders.validate(**params, **options)
```

```erlang
Result = openai_fine_tuning_alpha_graders:validate(Client, Params, Options).
```

### fine_tuning.checkpoints.permissions

#### fine_tuning.checkpoints.permissions.create

Create fine_tuning.checkpoints.permissions using the shared Client pipeline.

**HTTP:** GET `/fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/checkpoints/permissions.py#L53) · [Erlang source/spec](../src/resources/openai_fine_tuning_checkpoints_permissions.erl#L42).

```text
client.fine_tuning.checkpoints.permissions.create(fine_tuned_model_checkpoint: str, *, project_ids: SequenceNotStr[str], extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncPage[PermissionCreateResponse]
```

```erlang
-spec create(openai:client(), binary(), create_params()) ->
                openai_page:result().
-spec create(openai:client(), binary(), create_params(), options()) ->
                openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `fine_tuned_model_checkpoint`: `str` | `required` | `path ID argument` |
| `project_ids`: `SequenceNotStr[str]` | `required` | `Params.project_ids` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `permission_create_response`, pagination `single`. Python result: `SyncPage[PermissionCreateResponse]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.checkpoints.permissions.create(fine_tuned_model_checkpoint, **params, **options)
```

```erlang
Result = openai_fine_tuning_checkpoints_permissions:create(Client, FineTunedModelCheckpoint, Params, Options).
```

#### fine_tuning.checkpoints.permissions.retrieve

Retrieve fine_tuning.checkpoints.permissions using the shared Client pipeline.

**HTTP:** GET `/fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/checkpoints/permissions.py#L106) · [Erlang source/spec](../src/resources/openai_fine_tuning_checkpoints_permissions.erl#L70).

```text
client.fine_tuning.checkpoints.permissions.retrieve(fine_tuned_model_checkpoint: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['ascending', 'descending'] | Omit = omit, project_id: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> PermissionRetrieveResponse
```

```erlang
-spec retrieve(openai:client(), binary(), retrieve_params()) ->
                  openai:result().
-spec retrieve(openai:client(), binary(), retrieve_params(), options()) ->
                  openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `fine_tuned_model_checkpoint`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['ascending', 'descending'] \| Omit` | `omit` | `Params.order` |
| `project_id`: `str \| Omit` | `omit` | `Params.project_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `permission_retrieve_response`, subject to non-strict native/text fallback. Python result: `PermissionRetrieveResponse`.

**Modes:** the `response_mode` option: `permission_retrieve_response` (default), `{raw, permission_retrieve_response}` or `{body, permission_retrieve_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.checkpoints.permissions.retrieve(fine_tuned_model_checkpoint, **params, **options)
```

```erlang
Result = openai_fine_tuning_checkpoints_permissions:retrieve(Client, FineTunedModelCheckpoint, Params, Options).
```

#### fine_tuning.checkpoints.permissions.list

List fine_tuning.checkpoints.permissions using the shared Client pipeline.

**HTTP:** GET `/fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/checkpoints/permissions.py#L173) · [Erlang source/spec](../src/resources/openai_fine_tuning_checkpoints_permissions.erl#L98).

```text
client.fine_tuning.checkpoints.permissions.list(fine_tuned_model_checkpoint: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['ascending', 'descending'] | Omit = omit, project_id: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncConversationCursorPage[PermissionListResponse]
```

```erlang
-spec list(openai:client(), binary(), list_params()) ->
              openai_page:result().
-spec list(openai:client(), binary(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `fine_tuned_model_checkpoint`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['ascending', 'descending'] \| Omit` | `omit` | `Params.order` |
| `project_id`: `str \| Omit` | `omit` | `Params.project_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `permission_list_response`, pagination `conversation_cursor`. Python result: `SyncConversationCursorPage[PermissionListResponse]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.checkpoints.permissions.list(fine_tuned_model_checkpoint, **params, **options)
```

```erlang
Result = openai_fine_tuning_checkpoints_permissions:list(Client, FineTunedModelCheckpoint, Params, Options).
```

#### fine_tuning.checkpoints.permissions.delete

Delete fine_tuning.checkpoints.permissions using the shared Client pipeline.

**HTTP:** DELETE `/fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions/{permission_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/checkpoints/permissions.py#L241) · [Erlang source/spec](../src/resources/openai_fine_tuning_checkpoints_permissions.erl#L126).

```text
client.fine_tuning.checkpoints.permissions.delete(permission_id: str, *, fine_tuned_model_checkpoint: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> PermissionDeleteResponse
```

```erlang
-spec delete(openai:client(), ids()) -> openai:result().
-spec delete(openai:client(), ids(), options()) -> openai:result().
```

**Composite IDs:** `#{fine_tuned_model_checkpoint => FineTunedModelCheckpoint, permission_id => PermissionId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `permission_id`: `str` | `required` | `IDs.permission_id` |
| `fine_tuned_model_checkpoint`: `str` | `required` | `IDs.fine_tuned_model_checkpoint` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `permission_delete_response`, subject to non-strict native/text fallback. Python result: `PermissionDeleteResponse`.

**Modes:** the `response_mode` option: `permission_delete_response` (default), `{raw, permission_delete_response}` or `{body, permission_delete_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.checkpoints.permissions.delete(permission_id, fine_tuned_model_checkpoint=fine_tuned_model_checkpoint, **options)
```

```erlang
Result = openai_fine_tuning_checkpoints_permissions:delete(Client, #{fine_tuned_model_checkpoint => FineTunedModelCheckpoint, permission_id => PermissionId}, Options).
```

### fine_tuning.jobs

#### fine_tuning.jobs.create

Create fine_tuning.jobs using the shared Client pipeline.

**HTTP:** POST `/fine_tuning/jobs`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/jobs/jobs.py#L61) · [Erlang source/spec](../src/resources/openai_fine_tuning_jobs.erl#L54).

```text
client.fine_tuning.jobs.create(*, model: Union[str, Literal['babbage-002', 'davinci-002', 'gpt-3.5-turbo', 'gpt-4o-mini']], training_file: str, hyperparameters: job_create_params.Hyperparameters | Omit = omit, integrations: Optional[Iterable[job_create_params.Integration]] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, method: job_create_params.Method | Omit = omit, seed: Optional[int] | Omit = omit, suffix: Optional[str] | Omit = omit, validation_file: Optional[str] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> FineTuningJob
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `model`: `Union[str, Literal['babbage-002', 'davinci-002', 'gpt-3.5-turbo', 'gpt-4o-mini']]` | `required` | `Params.model` |
| `training_file`: `str` | `required` | `Params.training_file` |
| `hyperparameters`: `job_create_params.Hyperparameters \| Omit` | `omit` | `Params.hyperparameters` |
| `integrations`: `Optional[Iterable[job_create_params.Integration]] \| Omit` | `omit` | `Params.integrations` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `method`: `job_create_params.Method \| Omit` | `omit` | `Params.method` |
| `seed`: `Optional[int] \| Omit` | `omit` | `Params.seed` |
| `suffix`: `Optional[str] \| Omit` | `omit` | `Params.suffix` |
| `validation_file`: `Optional[str] \| Omit` | `omit` | `Params.validation_file` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `fine_tuning_job`, subject to non-strict native/text fallback. Python result: `FineTuningJob`.

**Modes:** the `response_mode` option: `fine_tuning_job` (default), `{raw, fine_tuning_job}` or `{body, fine_tuning_job}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.jobs.create(**params, **options)
```

```erlang
Result = openai_fine_tuning_jobs:create(Client, Params, Options).
```

#### fine_tuning.jobs.retrieve

Retrieve fine_tuning.jobs using the shared Client pipeline.

**HTTP:** GET `/fine_tuning/jobs/{fine_tuning_job_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/jobs/jobs.py#L185) · [Erlang source/spec](../src/resources/openai_fine_tuning_jobs.erl#L87).

```text
client.fine_tuning.jobs.retrieve(fine_tuning_job_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> FineTuningJob
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `fine_tuning_job_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `fine_tuning_job`, subject to non-strict native/text fallback. Python result: `FineTuningJob`.

**Modes:** the `response_mode` option: `fine_tuning_job` (default), `{raw, fine_tuning_job}` or `{body, fine_tuning_job}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.jobs.retrieve(fine_tuning_job_id, **options)
```

```erlang
Result = openai_fine_tuning_jobs:retrieve(Client, FineTuningJobId, Options).
```

#### fine_tuning.jobs.list

List fine_tuning.jobs using the shared Client pipeline.

**HTTP:** GET `/fine_tuning/jobs`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/jobs/jobs.py#L224) · [Erlang source/spec](../src/resources/openai_fine_tuning_jobs.erl#L110).

```text
client.fine_tuning.jobs.list(*, after: str | Omit = omit, limit: int | Omit = omit, metadata: Optional[Dict[str, str]] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[FineTuningJob]
```

```erlang
-spec list(openai:client(), list_params()) -> openai_page:result().
-spec list(openai:client(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `metadata`: `Optional[Dict[str, str]] \| Omit` | `omit` | `Params.metadata` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `fine_tuning_job`, pagination `cursor`. Python result: `SyncCursorPage[FineTuningJob]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.jobs.list(**params, **options)
```

```erlang
Result = openai_fine_tuning_jobs:list(Client, Params, Options).
```

#### fine_tuning.jobs.cancel

Cancel fine_tuning.jobs using the shared Client pipeline.

**HTTP:** POST `/fine_tuning/jobs/{fine_tuning_job_id}/cancel`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/jobs/jobs.py#L282) · [Erlang source/spec](../src/resources/openai_fine_tuning_jobs.erl#L133).

```text
client.fine_tuning.jobs.cancel(fine_tuning_job_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> FineTuningJob
```

```erlang
-spec cancel(openai:client(), binary()) -> openai:result().
-spec cancel(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `fine_tuning_job_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `fine_tuning_job`, subject to non-strict native/text fallback. Python result: `FineTuningJob`.

**Modes:** the `response_mode` option: `fine_tuning_job` (default), `{raw, fine_tuning_job}` or `{body, fine_tuning_job}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.jobs.cancel(fine_tuning_job_id, **options)
```

```erlang
Result = openai_fine_tuning_jobs:cancel(Client, FineTuningJobId, Options).
```

#### fine_tuning.jobs.list_events

List events fine_tuning.jobs using the shared Client pipeline.

**HTTP:** GET `/fine_tuning/jobs/{fine_tuning_job_id}/events`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/jobs/jobs.py#L319) · [Erlang source/spec](../src/resources/openai_fine_tuning_jobs.erl#L157).

```text
client.fine_tuning.jobs.list_events(fine_tuning_job_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[FineTuningJobEvent]
```

```erlang
-spec list_events(openai:client(), binary(), list_events_params()) ->
                     openai_page:result().
-spec list_events(openai:client(),
                  binary(),
                  list_events_params(),
                  options()) ->
                     openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `fine_tuning_job_id`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `fine_tuning_job_event`, pagination `cursor`. Python result: `SyncCursorPage[FineTuningJobEvent]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.jobs.list_events(fine_tuning_job_id, **params, **options)
```

```erlang
Result = openai_fine_tuning_jobs:list_events(Client, FineTuningJobId, Params, Options).
```

#### fine_tuning.jobs.pause

Pause fine_tuning.jobs using the shared Client pipeline.

**HTTP:** POST `/fine_tuning/jobs/{fine_tuning_job_id}/pause`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/jobs/jobs.py#L370) · [Erlang source/spec](../src/resources/openai_fine_tuning_jobs.erl#L180).

```text
client.fine_tuning.jobs.pause(fine_tuning_job_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> FineTuningJob
```

```erlang
-spec pause(openai:client(), binary()) -> openai:result().
-spec pause(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `fine_tuning_job_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `fine_tuning_job`, subject to non-strict native/text fallback. Python result: `FineTuningJob`.

**Modes:** the `response_mode` option: `fine_tuning_job` (default), `{raw, fine_tuning_job}` or `{body, fine_tuning_job}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.jobs.pause(fine_tuning_job_id, **options)
```

```erlang
Result = openai_fine_tuning_jobs:pause(Client, FineTuningJobId, Options).
```

#### fine_tuning.jobs.resume

Resume fine_tuning.jobs using the shared Client pipeline.

**HTTP:** POST `/fine_tuning/jobs/{fine_tuning_job_id}/resume`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/jobs/jobs.py#L407) · [Erlang source/spec](../src/resources/openai_fine_tuning_jobs.erl#L203).

```text
client.fine_tuning.jobs.resume(fine_tuning_job_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> FineTuningJob
```

```erlang
-spec resume(openai:client(), binary()) -> openai:result().
-spec resume(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `fine_tuning_job_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `fine_tuning_job`, subject to non-strict native/text fallback. Python result: `FineTuningJob`.

**Modes:** the `response_mode` option: `fine_tuning_job` (default), `{raw, fine_tuning_job}` or `{body, fine_tuning_job}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.jobs.resume(fine_tuning_job_id, **options)
```

```erlang
Result = openai_fine_tuning_jobs:resume(Client, FineTuningJobId, Options).
```

### fine_tuning.jobs.checkpoints

#### fine_tuning.jobs.checkpoints.list

List fine_tuning.jobs.checkpoints using the shared Client pipeline.

**HTTP:** GET `/fine_tuning/jobs/{fine_tuning_job_id}/checkpoints`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/fine_tuning/jobs/checkpoints.py#L43) · [Erlang source/spec](../src/resources/openai_fine_tuning_jobs_checkpoints.erl#L26).

```text
client.fine_tuning.jobs.checkpoints.list(fine_tuning_job_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[FineTuningJobCheckpoint]
```

```erlang
-spec list(openai:client(), binary(), list_params()) ->
              openai_page:result().
-spec list(openai:client(), binary(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `fine_tuning_job_id`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `fine_tuning_job_checkpoint`, pagination `cursor`. Python result: `SyncCursorPage[FineTuningJobCheckpoint]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.fine_tuning.jobs.checkpoints.list(fine_tuning_job_id, **params, **options)
```

```erlang
Result = openai_fine_tuning_jobs_checkpoints:list(Client, FineTuningJobId, Params, Options).
```

### images

#### images.create_variation

Create an image variation for images using the shared Client pipeline.

**HTTP:** POST `/images/variations`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/images.py#L52) · [Erlang source/spec](../src/resources/openai_images.erl#L89).

```text
client.images.create_variation(*, image: FileTypes, model: Union[str, ImageModel, None] | Omit = omit, n: Optional[int] | Omit = omit, response_format: Optional[Literal['url', 'b64_json']] | Omit = omit, size: Optional[Literal['256x256', '512x512', '1024x1024']] | Omit = omit, user: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ImagesResponse
```

```erlang
-spec create_variation(openai:client(), create_variation_params()) ->
                          result().
-spec create_variation(openai:client(),
                       create_variation_params(),
                       options()) ->
                          result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `image`: `FileTypes` | `required` | `Params.image` |
| `model`: `Union[str, ImageModel, None] \| Omit` | `omit` | `Params.model` |
| `n`: `Optional[int] \| Omit` | `omit` | `Params.n` |
| `response_format`: `Optional[Literal['url', 'b64_json']] \| Omit` | `omit` | `Params.response_format; typed helpers use schema + application validator` |
| `size`: `Optional[Literal['256x256', '512x512', '1024x1024']] \| Omit` | `omit` | `Params.size` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[image]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `images_response`, subject to non-strict native/text fallback. Python result: `ImagesResponse`.

**Modes:** the `response_mode` option: `images_response` (default), `{raw, images_response}` or `{body, images_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.images.create_variation(**params, **options)
```

```erlang
Result = openai_images:create_variation(Client, Params, Options).
```

#### images.edit

Edit images using the shared Client pipeline.

**HTTP:** POST `/images/edits`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/images.py#L689) · [Erlang source/spec](../src/resources/openai_images.erl#L113).

```text
client.images.edit(*, image: Union[FileTypes, SequenceNotStr[FileTypes]], prompt: str, background: Optional[Literal['transparent', 'opaque', 'auto']] | Omit = omit, complexity: Optional[Literal['low', 'medium', 'high']] | Omit = omit, frame_count: Optional[int] | Omit = omit, frame_duration_ms: Optional[int] | Omit = omit, input_fidelity: Optional[Literal['high', 'low']] | Omit = omit, markup: FileTypes | Omit = omit, mask: FileTypes | Omit = omit, model: Union[str, ImageModel, None] | Omit = omit, n: Optional[int] | Omit = omit, output_compression: Optional[int] | Omit = omit, output_format: Optional[Literal['png', 'webp', 'jpeg', 'gif', 'svg']] | Omit = omit, partial_images: Optional[int] | Omit = omit, quality: Optional[Literal['low', 'medium', 'high', 'xhigh', 'max', 'auto', 'standard']] | Omit = omit, response_format: Optional[Literal['url', 'b64_json']] | Omit = omit, safety_identifier: Optional[str] | Omit = omit, size: Union[str, Literal['1024x1024', '1536x1024', '1024x1536', 'auto', '256x256', '512x512'], None] | Omit = omit, stream: Optional[Literal[False]] | Literal[True] | Omit = omit, svg: Optional[image_edit_params.Svg] | Omit = omit, user: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ImagesResponse | Stream[ImageEditStreamEvent]
```

```erlang
-spec edit(openai:client(), edit_params()) -> result().
-spec edit(openai:client(), edit_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `image`: `Union[FileTypes, SequenceNotStr[FileTypes]]` | `required` | `Params.image` |
| `prompt`: `str` | `required` | `Params.prompt` |
| `background`: `Optional[Literal['transparent', 'opaque', 'auto']] \| Omit` | `omit` | `Params.background` |
| `complexity`: `Optional[Literal['low', 'medium', 'high']] \| Omit` | `omit` | `Params.complexity` |
| `frame_count`: `Optional[int] \| Omit` | `omit` | `Params.frame_count` |
| `frame_duration_ms`: `Optional[int] \| Omit` | `omit` | `Params.frame_duration_ms` |
| `input_fidelity`: `Optional[Literal['high', 'low']] \| Omit` | `omit` | `Params.input_fidelity` |
| `markup`: `FileTypes \| Omit` | `omit` | `Params.markup` |
| `mask`: `FileTypes \| Omit` | `omit` | `Params.mask` |
| `model`: `Union[str, ImageModel, None] \| Omit` | `omit` | `Params.model` |
| `n`: `Optional[int] \| Omit` | `omit` | `Params.n` |
| `output_compression`: `Optional[int] \| Omit` | `omit` | `Params.output_compression` |
| `output_format`: `Optional[Literal['png', 'webp', 'jpeg', 'gif', 'svg']] \| Omit` | `omit` | `Params.output_format` |
| `partial_images`: `Optional[int] \| Omit` | `omit` | `Params.partial_images` |
| `quality`: `Optional[Literal['low', 'medium', 'high', 'xhigh', 'max', 'auto', 'standard']] \| Omit` | `omit` | `Params.quality` |
| `response_format`: `Optional[Literal['url', 'b64_json']] \| Omit` | `omit` | `Params.response_format; typed helpers use schema + application validator` |
| `safety_identifier`: `Optional[str] \| Omit` | `omit` | `Params.safety_identifier` |
| `size`: `Union[str, Literal['1024x1024', '1536x1024', '1024x1536', 'auto', '256x256', '512x512'], None] \| Omit` | `omit` | `Params.size` |
| `stream`: `Optional[Literal[False]] \| Literal[True] \| Omit` | `omit` | `Params.stream` |
| `svg`: `Optional[image_edit_params.Svg] \| Omit` | `omit` | `Params.svg` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Alternative required groups:** `image` + `prompt`; `image` + `prompt` + `stream`.

**Erlang presence groups:** `[[image, prompt]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `image_edit`, subject to non-strict native/text fallback. Python result: `ImagesResponse \| Stream[ImageEditStreamEvent]`.

**Modes:** the `response_mode` option: `image_edit` (default), `{raw, image_edit}` or `{body, image_edit}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.images.edit(**params, **options)
```

```erlang
Result = openai_images:edit(Client, Params, Options).
```

#### images.generate

Generate images using the shared Client pipeline.

**HTTP:** POST `/images/generations`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/images.py#L1293) · [Erlang source/spec](../src/resources/openai_images.erl#L159).

```text
client.images.generate(*, prompt: str, background: Optional[Literal['transparent', 'opaque', 'auto']] | Omit = omit, complexity: Optional[Literal['low', 'medium', 'high']] | Omit = omit, frame_count: Optional[int] | Omit = omit, frame_duration_ms: Optional[int] | Omit = omit, model: Union[str, ImageModel, None] | Omit = omit, moderation: Optional[Literal['low', 'auto']] | Omit = omit, n: Optional[int] | Omit = omit, output_compression: Optional[int] | Omit = omit, output_format: Optional[Literal['png', 'webp', 'jpeg', 'gif', 'svg']] | Omit = omit, partial_images: Optional[int] | Omit = omit, quality: Optional[Literal['low', 'medium', 'high', 'xhigh', 'max', 'auto', 'standard', 'hd']] | Omit = omit, response_format: Optional[Literal['url', 'b64_json']] | Omit = omit, safety_identifier: Optional[str] | Omit = omit, size: Union[str, Literal['auto', '1024x1024', '1536x1024', '1024x1536', '256x256', '512x512', '1792x1024', '1024x1792'], None] | Omit = omit, stream: Optional[Literal[False]] | Literal[True] | Omit = omit, style: Optional[Literal['vivid', 'natural']] | Omit = omit, svg: Optional[image_generate_params.Svg] | Omit = omit, user: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ImagesResponse | Stream[ImageGenStreamEvent]
```

```erlang
-spec generate(openai:client(), generate_params()) -> result().
-spec generate(openai:client(), generate_params(), options()) ->
                  result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `prompt`: `str` | `required` | `Params.prompt` |
| `background`: `Optional[Literal['transparent', 'opaque', 'auto']] \| Omit` | `omit` | `Params.background` |
| `complexity`: `Optional[Literal['low', 'medium', 'high']] \| Omit` | `omit` | `Params.complexity` |
| `frame_count`: `Optional[int] \| Omit` | `omit` | `Params.frame_count` |
| `frame_duration_ms`: `Optional[int] \| Omit` | `omit` | `Params.frame_duration_ms` |
| `model`: `Union[str, ImageModel, None] \| Omit` | `omit` | `Params.model` |
| `moderation`: `Optional[Literal['low', 'auto']] \| Omit` | `omit` | `Params.moderation` |
| `n`: `Optional[int] \| Omit` | `omit` | `Params.n` |
| `output_compression`: `Optional[int] \| Omit` | `omit` | `Params.output_compression` |
| `output_format`: `Optional[Literal['png', 'webp', 'jpeg', 'gif', 'svg']] \| Omit` | `omit` | `Params.output_format` |
| `partial_images`: `Optional[int] \| Omit` | `omit` | `Params.partial_images` |
| `quality`: `Optional[Literal['low', 'medium', 'high', 'xhigh', 'max', 'auto', 'standard', 'hd']] \| Omit` | `omit` | `Params.quality` |
| `response_format`: `Optional[Literal['url', 'b64_json']] \| Omit` | `omit` | `Params.response_format; typed helpers use schema + application validator` |
| `safety_identifier`: `Optional[str] \| Omit` | `omit` | `Params.safety_identifier` |
| `size`: `Union[str, Literal['auto', '1024x1024', '1536x1024', '1024x1536', '256x256', '512x512', '1792x1024', '1024x1792'], None] \| Omit` | `omit` | `Params.size` |
| `stream`: `Optional[Literal[False]] \| Literal[True] \| Omit` | `omit` | `Params.stream` |
| `style`: `Optional[Literal['vivid', 'natural']] \| Omit` | `omit` | `Params.style` |
| `svg`: `Optional[image_generate_params.Svg] \| Omit` | `omit` | `Params.svg` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Alternative required groups:** `prompt`; `prompt` + `stream`.

**Erlang presence groups:** `[[prompt]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `images_response`, subject to non-strict native/text fallback. Python result: `ImagesResponse \| Stream[ImageGenStreamEvent]`.

**Modes:** the `response_mode` option: `images_response` (default), `{raw, images_response}` or `{body, images_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.images.generate(**params, **options)
```

```erlang
Result = openai_images:generate(Client, Params, Options).
```

### live

#### live.create

Create live using the shared Client pipeline.

**HTTP:** POST `/live/sessions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/live/live.py#L93) · [Erlang source/spec](../src/resources/openai_live.erl#L599).

```text
client.live.create(*, session: MediaSessionConfigParam, transport: live_create_params.Transport, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> LiveCreateResponse
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `session`: `MediaSessionConfigParam` | `required` | `Params.session` |
| `transport`: `live_create_params.Transport` | `required` | `Params.transport` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `live_create_response`, subject to non-strict native/text fallback. Python result: `LiveCreateResponse`.

**Modes:** the `response_mode` option: `live_create_response` (default), `{raw, live_create_response}` or `{body, live_create_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.live.create(**params, **options)
```

```erlang
Result = openai_live:create(Client, Params, Options).
```

### live.sessions

#### live.sessions.accept

Accept live.sessions using the shared Client pipeline.

**HTTP:** POST `/live/sessions/{session_id}/accept`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/live/sessions.py#L53) · [Erlang source/spec](../src/resources/openai_live_sessions.erl#L943).

```text
client.live.sessions.accept(session_id: str, *, session: session_accept_params.Session, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec accept(openai:client(), binary(), accept_params()) ->
                openai:result().
-spec accept(openai:client(), binary(), accept_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `session_id`: `str` | `required` | `path ID argument` |
| `session`: `session_accept_params.Session` | `required` | `Params.session` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.live.sessions.accept(session_id, **params, **options)
```

```erlang
Result = openai_live_sessions:accept(Client, SessionId, Params, Options).
```

#### live.sessions.download_recording

Download recording live.sessions using the shared Client pipeline.

**HTTP:** GET `/live/sessions/{session_id}/content`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/live/sessions.py#L101) · [Erlang source/spec](../src/resources/openai_live_sessions.erl#L969).

```text
client.live.sessions.download_recording(session_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> _legacy_response.HttpxBinaryResponseContent
```

```erlang
-spec download_recording(openai:client(), binary()) -> openai:result().
-spec download_recording(openai:client(), binary(), options()) ->
                            openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `session_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Binary payload (text modes decode to UTF-8); raw/Body retain metadata and original bytes. Python result: `_legacy_response.HttpxBinaryResponseContent`.

**Modes:** the `response_mode` option: `binary` (default), `{raw, binary}` or `{body, binary}`.

**Mapping / differences:** Direct decoded bytes deliberately replace the Python binary wrapper; metadata/file helpers use raw/Body.

```python
result = client.live.sessions.download_recording(session_id, **options)
```

```erlang
Result = openai_live_sessions:download_recording(Client, SessionId, Options).
```

#### live.sessions.fork

Fork live.sessions using the shared Client pipeline.

**HTTP:** POST `/live/sessions/{session_id}/fork`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/live/sessions.py#L142) · [Erlang source/spec](../src/resources/openai_live_sessions.erl#L995).

```text
client.live.sessions.fork(session_id: str, *, transport: session_fork_params.Transport, session: MediaSessionForkConfigParam | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SessionForkResponse
```

```erlang
-spec fork(openai:client(), binary(), fork_params()) -> openai:result().
-spec fork(openai:client(), binary(), fork_params(), options()) ->
              openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `session_id`: `str` | `required` | `path ID argument` |
| `transport`: `session_fork_params.Transport` | `required` | `Params.transport` |
| `session`: `MediaSessionForkConfigParam \| Omit` | `omit` | `Params.session` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `session_fork_response`, subject to non-strict native/text fallback. Python result: `SessionForkResponse`.

**Modes:** the `response_mode` option: `session_fork_response` (default), `{raw, session_fork_response}` or `{body, session_fork_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.live.sessions.fork(session_id, **params, **options)
```

```erlang
Result = openai_live_sessions:fork(Client, SessionId, Params, Options).
```

#### live.sessions.hangup

Hangup live.sessions using the shared Client pipeline.

**HTTP:** POST `/live/sessions/{session_id}/hangup`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/live/sessions.py#L193) · [Erlang source/spec](../src/resources/openai_live_sessions.erl#L1020).

```text
client.live.sessions.hangup(session_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec hangup(openai:client(), binary()) -> openai:result().
-spec hangup(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `session_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.live.sessions.hangup(session_id, **options)
```

```erlang
Result = openai_live_sessions:hangup(Client, SessionId, Options).
```

#### live.sessions.refer

Refer live.sessions using the shared Client pipeline.

**HTTP:** POST `/live/sessions/{session_id}/refer`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/live/sessions.py#L231) · [Erlang source/spec](../src/resources/openai_live_sessions.erl#L1046).

```text
client.live.sessions.refer(session_id: str, *, target_uri: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec refer(openai:client(), binary(), refer_params()) ->
               openai:result().
-spec refer(openai:client(), binary(), refer_params(), options()) ->
               openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `session_id`: `str` | `required` | `path ID argument` |
| `target_uri`: `str` | `required` | `Params.target_uri` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.live.sessions.refer(session_id, **params, **options)
```

```erlang
Result = openai_live_sessions:refer(Client, SessionId, Params, Options).
```

#### live.sessions.reject

Reject live.sessions using the shared Client pipeline.

**HTTP:** POST `/live/sessions/{session_id}/reject`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/live/sessions.py#L276) · [Erlang source/spec](../src/resources/openai_live_sessions.erl#L1072).

```text
client.live.sessions.reject(session_id: str, *, status_code: int, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec reject(openai:client(), binary(), reject_params()) ->
                openai:result().
-spec reject(openai:client(), binary(), reject_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `session_id`: `str` | `required` | `path ID argument` |
| `status_code`: `int` | `required` | `Params.status_code` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.live.sessions.reject(session_id, **params, **options)
```

```erlang
Result = openai_live_sessions:reject(Client, SessionId, Params, Options).
```

### models

#### models.list

List models using the shared Client pipeline.

**HTTP:** GET `/models`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/models.py#L81) · [Erlang source/spec](../src/resources/openai_models.erl#L23).

```text
client.models.list(*, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncPage[Model]
```

```erlang
-spec list(openai:client()) -> openai_page:result().
-spec list(openai:client(), options()) -> openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `model`, pagination `single`. Python result: `SyncPage[Model]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.models.list(**options)
```

```erlang
Result = openai_models:list(Client, Options).
```

#### models.retrieve

Retrieve models using the shared Client pipeline.

**HTTP:** GET `/models/{model}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/models.py#L43) · [Erlang source/spec](../src/resources/openai_models.erl#L39).

```text
client.models.retrieve(model: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Model
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `model`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `model`, subject to non-strict native/text fallback. Python result: `Model`.

**Modes:** the `response_mode` option: `model` (default), `{raw, model}` or `{body, model}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.models.retrieve(model, **options)
```

```erlang
Result = openai_models:retrieve(Client, ID, Options).
```

#### models.delete

Delete models using the shared Client pipeline.

**HTTP:** DELETE `/models/{model}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/models.py#L108) · [Erlang source/spec](../src/resources/openai_models.erl#L48).

```text
client.models.delete(model: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ModelDeleted
```

```erlang
-spec delete(openai:client(), binary()) -> openai:result().
-spec delete(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `model`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `model_deleted`, subject to non-strict native/text fallback. Python result: `ModelDeleted`.

**Modes:** the `response_mode` option: `model_deleted` (default), `{raw, model_deleted}` or `{body, model_deleted}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.models.delete(model, **options)
```

```erlang
Result = openai_models:delete(Client, ID, Options).
```

### moderations

#### moderations.create

Create moderations using the shared Client pipeline.

**HTTP:** POST `/moderations`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/moderations.py#L48) · [Erlang source/spec](../src/resources/openai_moderations.erl#L26).

```text
client.moderations.create(*, input: Union[str, SequenceNotStr[str], Iterable[ModerationMultiModalInputParam]], model: Union[str, ModerationModel] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ModerationCreateResponse
```

```erlang
-spec create(openai:client(), params()) -> openai:result().
-spec create(openai:client(), params(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `input`: `Union[str, SequenceNotStr[str], Iterable[ModerationMultiModalInputParam]]` | `required` | `Params.input` |
| `model`: `Union[str, ModerationModel] \| Omit` | `omit` | `Params.model` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `moderation_response`, subject to non-strict native/text fallback. Python result: `ModerationCreateResponse`.

**Modes:** the `response_mode` option: `moderation_response` (default), `{raw, moderation_response}` or `{body, moderation_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.moderations.create(**params, **options)
```

```erlang
Result = openai_moderations:create(Client, Params, Options).
```

### realtime.calls

#### realtime.calls.accept

Accept realtime.calls using the shared Client pipeline.

**HTTP:** POST `/realtime/calls/{call_id}/accept`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/realtime/calls.py#L130) · [Erlang source/spec](../src/resources/openai_realtime_calls.erl#L338).

```text
client.realtime.calls.accept(call_id: str, *, type: Literal['realtime'], audio: RealtimeAudioConfigParam | Omit = omit, include: List[Literal['item.input_audio_transcription.logprobs']] | Omit = omit, instructions: str | Omit = omit, max_output_tokens: Union[int, Literal['inf']] | Omit = omit, model: Union[str, Literal['gpt-realtime', 'gpt-realtime-1.5', 'gpt-realtime-2', 'gpt-realtime-2.1', 'gpt-realtime-2.1-mini', 'gpt-realtime-2025-08-28', 'gpt-4o-realtime-preview', 'gpt-4o-realtime-preview-2024-10-01', 'gpt-4o-realtime-preview-2024-12-17', 'gpt-4o-realtime-preview-2025-06-03', 'gpt-4o-mini-realtime-preview', 'gpt-4o-mini-realtime-preview-2024-12-17', 'gpt-realtime-mini', 'gpt-realtime-mini-2025-10-06', 'gpt-realtime-mini-2025-12-15', 'gpt-audio-1.5', 'gpt-audio-mini', 'gpt-audio-mini-2025-10-06', 'gpt-audio-mini-2025-12-15']] | Omit = omit, output_modalities: List[Literal['text', 'audio']] | Omit = omit, parallel_tool_calls: bool | Omit = omit, prompt: Optional[ResponsePromptParam] | Omit = omit, reasoning: RealtimeReasoningParam | Omit = omit, tool_choice: RealtimeToolChoiceConfigParam | Omit = omit, tools: RealtimeToolsConfigParam | Omit = omit, tracing: Optional[RealtimeTracingConfigParam] | Omit = omit, truncation: RealtimeTruncationParam | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec accept(openai:client(), binary(), accept_params()) ->
                openai:result().
-spec accept(openai:client(), binary(), accept_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `call_id`: `str` | `required` | `path ID argument` |
| `type`: `Literal['realtime']` | `required` | `Params.type` |
| `audio`: `RealtimeAudioConfigParam \| Omit` | `omit` | `Params.audio` |
| `include`: `List[Literal['item.input_audio_transcription.logprobs']] \| Omit` | `omit` | `Params.include` |
| `instructions`: `str \| Omit` | `omit` | `Params.instructions` |
| `max_output_tokens`: `Union[int, Literal['inf']] \| Omit` | `omit` | `Params.max_output_tokens` |
| `model`: `Union[str, Literal['gpt-realtime', 'gpt-realtime-1.5', 'gpt-realtime-2', 'gpt-realtime-2.1', 'gpt-realtime-2.1-mini', 'gpt-realtime-2025-08-28', 'gpt-4o-realtime-preview', 'gpt-4o-realtime-preview-2024-10-01', 'gpt-4o-realtime-preview-2024-12-17', 'gpt-4o-realtime-preview-2025-06-03', 'gpt-4o-mini-realtime-preview', 'gpt-4o-mini-realtime-preview-2024-12-17', 'gpt-realtime-mini', 'gpt-realtime-mini-2025-10-06', 'gpt-realtime-mini-2025-12-15', 'gpt-audio-1.5', 'gpt-audio-mini', 'gpt-audio-mini-2025-10-06', 'gpt-audio-mini-2025-12-15']] \| Omit` | `omit` | `Params.model` |
| `output_modalities`: `List[Literal['text', 'audio']] \| Omit` | `omit` | `Params.output_modalities` |
| `parallel_tool_calls`: `bool \| Omit` | `omit` | `Params.parallel_tool_calls` |
| `prompt`: `Optional[ResponsePromptParam] \| Omit` | `omit` | `Params.prompt` |
| `reasoning`: `RealtimeReasoningParam \| Omit` | `omit` | `Params.reasoning` |
| `tool_choice`: `RealtimeToolChoiceConfigParam \| Omit` | `omit` | `Params.tool_choice` |
| `tools`: `RealtimeToolsConfigParam \| Omit` | `omit` | `Params.tools` |
| `tracing`: `Optional[RealtimeTracingConfigParam] \| Omit` | `omit` | `Params.tracing` |
| `truncation`: `RealtimeTruncationParam \| Omit` | `omit` | `Params.truncation` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.realtime.calls.accept(call_id, **params, **options)
```

```erlang
Result = openai_realtime_calls:accept(Client, CallId, Params, Options).
```

#### realtime.calls.create

Create realtime.calls using the shared Client pipeline.

**HTTP:** POST `/realtime/calls`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/realtime/calls.py#L63) · [Erlang source/spec](../src/resources/openai_realtime_calls.erl#L379).

```text
client.realtime.calls.create(*, sdp: str, session: RealtimeSessionCreateRequestParam | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> _legacy_response.HttpxBinaryResponseContent
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `sdp`: `str` | `required` | `Params.sdp` |
| `session`: `RealtimeSessionCreateRequestParam \| Omit` | `omit` | `Params.session` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Binary payload (text modes decode to UTF-8); raw/Body retain metadata and original bytes. Python result: `_legacy_response.HttpxBinaryResponseContent`.

**Modes:** the `response_mode` option: `binary` (default), `{raw, binary}` or `{body, binary}`.

**Mapping / differences:** Direct decoded bytes deliberately replace the Python binary wrapper; metadata/file helpers use raw/Body.

```python
result = client.realtime.calls.create(**params, **options)
```

```erlang
Result = openai_realtime_calls:create(Client, Params, Options).
```

#### realtime.calls.hangup

Hangup realtime.calls using the shared Client pipeline.

**HTTP:** POST `/realtime/calls/{call_id}/hangup`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/realtime/calls.py#L306) · [Erlang source/spec](../src/resources/openai_realtime_calls.erl#L405).

```text
client.realtime.calls.hangup(call_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec hangup(openai:client(), binary()) -> openai:result().
-spec hangup(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `call_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.realtime.calls.hangup(call_id, **options)
```

```erlang
Result = openai_realtime_calls:hangup(Client, CallId, Options).
```

#### realtime.calls.refer

Refer realtime.calls using the shared Client pipeline.

**HTTP:** POST `/realtime/calls/{call_id}/refer`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/realtime/calls.py#L344) · [Erlang source/spec](../src/resources/openai_realtime_calls.erl#L431).

```text
client.realtime.calls.refer(call_id: str, *, target_uri: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec refer(openai:client(), binary(), refer_params()) ->
               openai:result().
-spec refer(openai:client(), binary(), refer_params(), options()) ->
               openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `call_id`: `str` | `required` | `path ID argument` |
| `target_uri`: `str` | `required` | `Params.target_uri` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.realtime.calls.refer(call_id, **params, **options)
```

```erlang
Result = openai_realtime_calls:refer(Client, CallId, Params, Options).
```

#### realtime.calls.reject

Reject realtime.calls using the shared Client pipeline.

**HTTP:** POST `/realtime/calls/{call_id}/reject`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/realtime/calls.py#L387) · [Erlang source/spec](../src/resources/openai_realtime_calls.erl#L457).

```text
client.realtime.calls.reject(call_id: str, *, status_code: int | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec reject(openai:client(), binary(), reject_params()) ->
                openai:result().
-spec reject(openai:client(), binary(), reject_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `call_id`: `str` | `required` | `path ID argument` |
| `status_code`: `int \| Omit` | `omit` | `Params.status_code` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.realtime.calls.reject(call_id, **params, **options)
```

```erlang
Result = openai_realtime_calls:reject(Client, CallId, Params, Options).
```

### realtime.client_secrets

#### realtime.client_secrets.create

Create realtime.client_secrets using the shared Client pipeline.

**HTTP:** POST `/realtime/client_secrets`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/realtime/client_secrets.py#L40) · [Erlang source/spec](../src/resources/openai_realtime_client_secrets.erl#L354).

```text
client.realtime.client_secrets.create(*, expires_after: client_secret_create_params.ExpiresAfter | Omit = omit, session: client_secret_create_params.Session | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ClientSecretCreateResponse
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `expires_after`: `client_secret_create_params.ExpiresAfter \| Omit` | `omit` | `Params.expires_after` |
| `session`: `client_secret_create_params.Session \| Omit` | `omit` | `Params.session` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `client_secret_create_response`, subject to non-strict native/text fallback. Python result: `ClientSecretCreateResponse`.

**Modes:** the `response_mode` option: `client_secret_create_response` (default), `{raw, client_secret_create_response}` or `{body, client_secret_create_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.realtime.client_secrets.create(**params, **options)
```

```erlang
Result = openai_realtime_client_secrets:create(Client, Params, Options).
```

### realtime.translations.client_secrets

#### realtime.translations.client_secrets.create

Create realtime.translations.client_secrets using the shared Client pipeline.

**HTTP:** POST `/realtime/translations/client_secrets`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/realtime/translations/client_secrets.py#L46) · [Erlang source/spec](../src/resources/openai_realtime_translations_client_secrets.erl#L71).

```text
client.realtime.translations.client_secrets.create(*, session: RealtimeTranslationSessionCreateRequestParam, expires_after: client_secret_create_params.ExpiresAfter | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> RealtimeTranslationClientSecretCreateResponse
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `session`: `RealtimeTranslationSessionCreateRequestParam` | `required` | `Params.session` |
| `expires_after`: `client_secret_create_params.ExpiresAfter \| Omit` | `omit` | `Params.expires_after` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `realtime_translation_client_secret_create_response`, subject to non-strict native/text fallback. Python result: `RealtimeTranslationClientSecretCreateResponse`.

**Modes:** the `response_mode` option: `realtime_translation_client_secret_create_response` (default), `{raw, realtime_translation_client_secret_create_response}` or `{body, realtime_translation_client_secret_create_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.realtime.translations.client_secrets.create(**params, **options)
```

```erlang
Result = openai_realtime_translations_client_secrets:create(Client, Params, Options).
```

### responses

#### responses.create

Create responses using the shared Client pipeline.

**HTTP:** POST `/responses`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/responses.py#L1345) · [Erlang source/spec](../src/resources/openai_responses.erl#L194).

```text
client.responses.create(*, access_programs: response_create_params.AccessPrograms | Omit = omit, background: Optional[bool] | Omit = omit, context_management: Optional[Iterable[response_create_params.ContextManagement]] | Omit = omit, conversation: Optional[response_create_params.Conversation] | Omit = omit, image: response_create_params.Image | Omit = omit, include: Optional[List[ResponseIncludable]] | Omit = omit, input: Union[str, ResponseInputParam] | Omit = omit, instructions: Optional[str] | Omit = omit, max_output_tokens: Optional[int] | Omit = omit, max_tool_calls: Optional[int] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, model: ResponsesModel | Omit = omit, moderation: Optional[response_create_params.Moderation] | Omit = omit, parallel_tool_calls: Optional[bool] | Omit = omit, previous_response_id: Optional[str] | Omit = omit, prompt: Optional[ResponsePromptParam] | Omit = omit, prompt_cache_key: Optional[str] | Omit = omit, prompt_cache_options: response_create_params.PromptCacheOptions | Omit = omit, prompt_cache_retention: Optional[Literal['in_memory', '24h']] | Omit = omit, reasoning: Optional[Reasoning] | Omit = omit, safety_identifier: Optional[str] | Omit = omit, service_tier: Optional[ServiceTier] | Omit = omit, store: Optional[bool] | Omit = omit, stream: Optional[Literal[False]] | Literal[True] | Omit = omit, stream_options: Optional[response_create_params.StreamOptions] | Omit = omit, temperature: Optional[float] | Omit = omit, text: ResponseTextConfigParam | Omit = omit, tool_choice: response_create_params.ToolChoice | Omit = omit, tools: Iterable[ToolParam] | Omit = omit, top_logprobs: Optional[int] | Omit = omit, top_p: Optional[float] | Omit = omit, truncation: Optional[Literal['auto', 'disabled']] | Omit = omit, user: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Response | Stream[ResponseStreamEvent]
```

```erlang
-spec create(openai:client(), create_params()) -> result().
-spec create(openai:client(), create_params(), create_options()) ->
                result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `access_programs`: `response_create_params.AccessPrograms \| Omit` | `omit` | `Params.access_programs` |
| `background`: `Optional[bool] \| Omit` | `omit` | `Params.background` |
| `context_management`: `Optional[Iterable[response_create_params.ContextManagement]] \| Omit` | `omit` | `Params.context_management` |
| `conversation`: `Optional[response_create_params.Conversation] \| Omit` | `omit` | `Params.conversation` |
| `image`: `response_create_params.Image \| Omit` | `omit` | `Params.image` |
| `include`: `Optional[List[ResponseIncludable]] \| Omit` | `omit` | `Params.include` |
| `input`: `Union[str, ResponseInputParam] \| Omit` | `omit` | `Params.input` |
| `instructions`: `Optional[str] \| Omit` | `omit` | `Params.instructions` |
| `max_output_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_output_tokens` |
| `max_tool_calls`: `Optional[int] \| Omit` | `omit` | `Params.max_tool_calls` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `model`: `ResponsesModel \| Omit` | `omit` | `Params.model` |
| `moderation`: `Optional[response_create_params.Moderation] \| Omit` | `omit` | `Params.moderation` |
| `parallel_tool_calls`: `Optional[bool] \| Omit` | `omit` | `Params.parallel_tool_calls` |
| `previous_response_id`: `Optional[str] \| Omit` | `omit` | `Params.previous_response_id` |
| `prompt`: `Optional[ResponsePromptParam] \| Omit` | `omit` | `Params.prompt` |
| `prompt_cache_key`: `Optional[str] \| Omit` | `omit` | `Params.prompt_cache_key` |
| `prompt_cache_options`: `response_create_params.PromptCacheOptions \| Omit` | `omit` | `Params.prompt_cache_options` |
| `prompt_cache_retention`: `Optional[Literal['in_memory', '24h']] \| Omit` | `omit` | `Params.prompt_cache_retention` |
| `reasoning`: `Optional[Reasoning] \| Omit` | `omit` | `Params.reasoning` |
| `safety_identifier`: `Optional[str] \| Omit` | `omit` | `Params.safety_identifier` |
| `service_tier`: `Optional[ServiceTier] \| Omit` | `omit` | `Params.service_tier` |
| `store`: `Optional[bool] \| Omit` | `omit` | `Params.store` |
| `stream`: `Optional[Literal[False]] \| Literal[True] \| Omit` | `omit` | `Params.stream` |
| `stream_options`: `Optional[response_create_params.StreamOptions] \| Omit` | `omit` | `Params.stream_options` |
| `temperature`: `Optional[float] \| Omit` | `omit` | `Params.temperature` |
| `text`: `ResponseTextConfigParam \| Omit` | `omit` | `Params.text` |
| `tool_choice`: `response_create_params.ToolChoice \| Omit` | `omit` | `Params.tool_choice` |
| `tools`: `Iterable[ToolParam] \| Omit` | `omit` | `Params.tools` |
| `top_logprobs`: `Optional[int] \| Omit` | `omit` | `Params.top_logprobs` |
| `top_p`: `Optional[float] \| Omit` | `omit` | `Params.top_p` |
| `truncation`: `Optional[Literal['auto', 'disabled']] \| Omit` | `omit` | `Params.truncation` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `responses`, subject to non-strict native/text fallback. Python result: `Response \| Stream[ResponseStreamEvent]`.

**Modes:** the `response_mode` option: `responses` (default), `{raw, responses}` or `{body, responses}`. Named `stream => true` selects the semantic SSE cursor; raw parse shares that cursor.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.responses.create(**params, **options)
```

```erlang
Result = openai_responses:create(Client, Params, Options).
```

#### responses.retrieve

Retrieve responses using the shared Client pipeline.

**HTTP:** GET `/responses/{response_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/responses.py#L1589) · [Erlang source/spec](../src/resources/openai_responses.erl#L233).

```text
client.responses.retrieve(response_id: str, *, include: List[ResponseIncludable] | Omit = omit, include_obfuscation: bool | Omit = omit, starting_after: int | Omit = omit, stream: Literal[False] | Literal[True] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Response | Stream[ResponseStreamEvent]
```

```erlang
-spec retrieve(openai:client(), binary()) -> result().
-spec retrieve(openai:client(), binary(), retrieve_params()) -> result().
-spec retrieve(openai:client(),
               binary(),
               retrieve_params(),
               create_options()) ->
                  result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `response_id`: `str` | `required` | `path ID argument` |
| `include`: `List[ResponseIncludable] \| Omit` | `omit` | `Params.include` |
| `include_obfuscation`: `bool \| Omit` | `omit` | `Params.include_obfuscation` |
| `starting_after`: `int \| Omit` | `omit` | `Params.starting_after` |
| `stream`: `Literal[False] \| Literal[True] \| Omit` | `omit` | `Params.stream` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `responses`, subject to non-strict native/text fallback. Python result: `Response \| Stream[ResponseStreamEvent]`.

**Modes:** the `response_mode` option: `responses` (default), `{raw, responses}` or `{body, responses}`. Named `stream => true` selects the semantic SSE cursor; raw parse shares that cursor.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.responses.retrieve(response_id, **params, **options)
```

```erlang
Result = openai_responses:retrieve(Client, ID, Params, Options).
```

#### responses.delete

Delete responses using the shared Client pipeline.

**HTTP:** DELETE `/responses/{response_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/responses.py#L1629) · [Erlang source/spec](../src/resources/openai_responses.erl#L255).

```text
client.responses.delete(response_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> None
```

```erlang
-spec delete(openai:client(), binary()) -> delete_result().
-spec delete(openai:client(), binary(), delete_options()) ->
                delete_result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `response_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. `null`; raw/Body parse also returns null without discarding their bytes/metadata. Python result: `None`.

**Modes:** the `response_mode` option: `none` (default), `{raw, none}` or `{body, none}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.responses.delete(response_id, **options)
```

```erlang
Result = openai_responses:delete(Client, ID, Options).
```

#### responses.cancel

Cancel responses using the shared Client pipeline.

**HTTP:** POST `/responses/{response_id}/cancel`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/responses.py#L1667) · [Erlang source/spec](../src/resources/openai_responses.erl#L276).

```text
client.responses.cancel(response_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Response
```

```erlang
-spec cancel(openai:client(), binary()) -> result().
-spec cancel(openai:client(), binary(), create_options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `response_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `responses`, subject to non-strict native/text fallback. Python result: `Response`.

**Modes:** the `response_mode` option: `responses` (default), `{raw, responses}` or `{body, responses}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.responses.cancel(response_id, **options)
```

```erlang
Result = openai_responses:cancel(Client, ID, Options).
```

#### responses.compact

Compact responses using the shared Client pipeline.

**HTTP:** POST `/responses/compact`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/responses.py#L1707) · [Erlang source/spec](../src/resources/openai_responses.erl#L298).

```text
client.responses.compact(*, model: Union[Literal['gpt-6-astra', 'gpt-6.1-sol', 'gpt-6.1-terra', 'gpt-6-sol', 'gpt-6-luna', 'gpt-5.6-sol', 'gpt-5.6-terra', 'gpt-5.6-luna', 'gpt-5.5', 'gpt-5.5-2026-04-23', 'gpt-5.4', 'gpt-5.4-mini', 'gpt-5.4-nano', 'gpt-5.4-mini-2026-03-17', 'gpt-5.4-nano-2026-03-17', 'gpt-5.3-chat-latest', 'gpt-5.2', 'gpt-5.2-2025-12-11', 'gpt-5.2-chat-latest', 'gpt-5.2-pro', 'gpt-5.2-pro-2025-12-11', 'gpt-5.1', 'gpt-5.1-2025-11-13', 'gpt-5.1-codex', 'gpt-5.1-mini', 'gpt-5.1-chat-latest', 'gpt-5', 'gpt-5-mini', 'gpt-5-nano', 'gpt-5-2025-08-07', 'gpt-5-mini-2025-08-07', 'gpt-5-nano-2025-08-07', 'gpt-5-chat-latest', 'gpt-4.1', 'gpt-4.1-mini', 'gpt-4.1-nano', 'gpt-4.1-2025-04-14', 'gpt-4.1-mini-2025-04-14', 'gpt-4.1-nano-2025-04-14', 'o4-mini', 'o4-mini-2025-04-16', 'o3', 'o3-2025-04-16', 'o3-mini', 'o3-mini-2025-01-31', 'o1', 'o1-2024-12-17', 'o1-preview', 'o1-preview-2024-09-12', 'o1-mini', 'o1-mini-2024-09-12', 'gpt-4o', 'gpt-4o-2024-11-20', 'gpt-4o-2024-08-06', 'gpt-4o-2024-05-13', 'gpt-audio-mini', 'gpt-audio-mini-2025-12-15', 'gpt-4o-audio-preview', 'gpt-4o-audio-preview-2024-10-01', 'gpt-4o-audio-preview-2024-12-17', 'gpt-4o-audio-preview-2025-06-03', 'gpt-4o-mini-audio-preview', 'gpt-4o-mini-audio-preview-2024-12-17', 'gpt-4o-search-preview', 'gpt-4o-mini-search-preview', 'gpt-4o-search-preview-2025-03-11', 'gpt-4o-mini-search-preview-2025-03-11', 'chatgpt-4o-latest', 'codex-mini-latest', 'gpt-4o-mini', 'gpt-4o-mini-2024-07-18', 'gpt-4-turbo', 'gpt-4-turbo-2024-04-09', 'gpt-4-0125-preview', 'gpt-4-turbo-preview', 'gpt-4-1106-preview', 'gpt-4-vision-preview', 'gpt-4', 'gpt-4-0314', 'gpt-4-0613', 'gpt-4-32k', 'gpt-4-32k-0314', 'gpt-4-32k-0613', 'gpt-3.5-turbo', 'gpt-3.5-turbo-16k', 'gpt-3.5-turbo-0301', 'gpt-3.5-turbo-0613', 'gpt-3.5-turbo-1106', 'gpt-3.5-turbo-0125', 'gpt-3.5-turbo-16k-0613', 'o1-pro', 'o1-pro-2025-03-19', 'o3-pro', 'o3-pro-2025-06-10', 'o3-deep-research', 'o3-deep-research-2025-06-26', 'o4-mini-deep-research', 'o4-mini-deep-research-2025-06-26', 'computer-use-preview', 'computer-use-preview-2025-03-11', 'gpt-5.5-pro', 'gpt-5.5-pro-2026-04-23', 'gpt-5-codex', 'gpt-5-pro', 'gpt-5-pro-2025-10-06', 'gpt-5.1-codex-max', 'gpt-daybreak-blue-latest', 'gpt-daybreak-red-latest', 'gpt-5.6-cyber', 'gpt-6-cyber', 'gpt-rosalind-research', 'gpt-6-rosalind'], str, None], image: response_compact_params.Image | Omit = omit, input: Union[str, Iterable[ResponseInputItemParam], None] | Omit = omit, instructions: Optional[str] | Omit = omit, previous_response_id: Optional[str] | Omit = omit, prompt_cache_key: Optional[str] | Omit = omit, prompt_cache_options: Optional[response_compact_params.PromptCacheOptions] | Omit = omit, prompt_cache_retention: Optional[Literal['in_memory', '24h']] | Omit = omit, service_tier: Optional[Literal['auto', 'default', 'fast', 'flex', 'priority']] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> CompactedResponse
```

```erlang
-spec compact(openai:client(), compact_params()) -> result().
-spec compact(openai:client(), compact_params(), compact_options()) ->
                 result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `model`: `Union[Literal['gpt-6-astra', 'gpt-6.1-sol', 'gpt-6.1-terra', 'gpt-6-sol', 'gpt-6-luna', 'gpt-5.6-sol', 'gpt-5.6-terra', 'gpt-5.6-luna', 'gpt-5.5', 'gpt-5.5-2026-04-23', 'gpt-5.4', 'gpt-5.4-mini', 'gpt-5.4-nano', 'gpt-5.4-mini-2026-03-17', 'gpt-5.4-nano-2026-03-17', 'gpt-5.3-chat-latest', 'gpt-5.2', 'gpt-5.2-2025-12-11', 'gpt-5.2-chat-latest', 'gpt-5.2-pro', 'gpt-5.2-pro-2025-12-11', 'gpt-5.1', 'gpt-5.1-2025-11-13', 'gpt-5.1-codex', 'gpt-5.1-mini', 'gpt-5.1-chat-latest', 'gpt-5', 'gpt-5-mini', 'gpt-5-nano', 'gpt-5-2025-08-07', 'gpt-5-mini-2025-08-07', 'gpt-5-nano-2025-08-07', 'gpt-5-chat-latest', 'gpt-4.1', 'gpt-4.1-mini', 'gpt-4.1-nano', 'gpt-4.1-2025-04-14', 'gpt-4.1-mini-2025-04-14', 'gpt-4.1-nano-2025-04-14', 'o4-mini', 'o4-mini-2025-04-16', 'o3', 'o3-2025-04-16', 'o3-mini', 'o3-mini-2025-01-31', 'o1', 'o1-2024-12-17', 'o1-preview', 'o1-preview-2024-09-12', 'o1-mini', 'o1-mini-2024-09-12', 'gpt-4o', 'gpt-4o-2024-11-20', 'gpt-4o-2024-08-06', 'gpt-4o-2024-05-13', 'gpt-audio-mini', 'gpt-audio-mini-2025-12-15', 'gpt-4o-audio-preview', 'gpt-4o-audio-preview-2024-10-01', 'gpt-4o-audio-preview-2024-12-17', 'gpt-4o-audio-preview-2025-06-03', 'gpt-4o-mini-audio-preview', 'gpt-4o-mini-audio-preview-2024-12-17', 'gpt-4o-search-preview', 'gpt-4o-mini-search-preview', 'gpt-4o-search-preview-2025-03-11', 'gpt-4o-mini-search-preview-2025-03-11', 'chatgpt-4o-latest', 'codex-mini-latest', 'gpt-4o-mini', 'gpt-4o-mini-2024-07-18', 'gpt-4-turbo', 'gpt-4-turbo-2024-04-09', 'gpt-4-0125-preview', 'gpt-4-turbo-preview', 'gpt-4-1106-preview', 'gpt-4-vision-preview', 'gpt-4', 'gpt-4-0314', 'gpt-4-0613', 'gpt-4-32k', 'gpt-4-32k-0314', 'gpt-4-32k-0613', 'gpt-3.5-turbo', 'gpt-3.5-turbo-16k', 'gpt-3.5-turbo-0301', 'gpt-3.5-turbo-0613', 'gpt-3.5-turbo-1106', 'gpt-3.5-turbo-0125', 'gpt-3.5-turbo-16k-0613', 'o1-pro', 'o1-pro-2025-03-19', 'o3-pro', 'o3-pro-2025-06-10', 'o3-deep-research', 'o3-deep-research-2025-06-26', 'o4-mini-deep-research', 'o4-mini-deep-research-2025-06-26', 'computer-use-preview', 'computer-use-preview-2025-03-11', 'gpt-5.5-pro', 'gpt-5.5-pro-2026-04-23', 'gpt-5-codex', 'gpt-5-pro', 'gpt-5-pro-2025-10-06', 'gpt-5.1-codex-max', 'gpt-daybreak-blue-latest', 'gpt-daybreak-red-latest', 'gpt-5.6-cyber', 'gpt-6-cyber', 'gpt-rosalind-research', 'gpt-6-rosalind'], str, None]` | `required` | `Params.model` |
| `image`: `response_compact_params.Image \| Omit` | `omit` | `Params.image` |
| `input`: `Union[str, Iterable[ResponseInputItemParam], None] \| Omit` | `omit` | `Params.input` |
| `instructions`: `Optional[str] \| Omit` | `omit` | `Params.instructions` |
| `previous_response_id`: `Optional[str] \| Omit` | `omit` | `Params.previous_response_id` |
| `prompt_cache_key`: `Optional[str] \| Omit` | `omit` | `Params.prompt_cache_key` |
| `prompt_cache_options`: `Optional[response_compact_params.PromptCacheOptions] \| Omit` | `omit` | `Params.prompt_cache_options` |
| `prompt_cache_retention`: `Optional[Literal['in_memory', '24h']] \| Omit` | `omit` | `Params.prompt_cache_retention` |
| `service_tier`: `Optional[Literal['auto', 'default', 'fast', 'flex', 'priority']] \| Omit` | `omit` | `Params.service_tier` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `compaction`, subject to non-strict native/text fallback. Python result: `CompactedResponse`.

**Modes:** the `response_mode` option: `compaction` (default), `{raw, compaction}` or `{body, compaction}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.responses.compact(**params, **options)
```

```erlang
Result = openai_responses:compact(Client, Params, Options).
```

### responses.input_items

#### responses.input_items.list

List responses.input_items using the shared Client pipeline.

**HTTP:** GET `/responses/{response_id}/input_items`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/input_items.py#L47) · [Erlang source/spec](../src/resources/openai_responses_input_items.erl#L17).

```text
client.responses.input_items.list(response_id: str, *, after: str | Omit = omit, include: List[ResponseIncludable] | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[ResponseItem]
```

```erlang
-spec list(openai:client(), binary(), map()) -> openai_page:result().
-spec list(openai:client(),
           binary(),
           map(),
           openai_page:resource_options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `response_id`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `include`: `List[ResponseIncludable] \| Omit` | `omit` | `Params.include` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `response_item`, pagination `cursor`. Python result: `SyncCursorPage[ResponseItem]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.responses.input_items.list(response_id, **params, **options)
```

```erlang
Result = openai_responses_input_items:list(Client, ID, Params, Options).
```

### responses.input_tokens

#### responses.input_tokens.count

Count input tokens for responses.input_tokens using the shared Client pipeline.

**HTTP:** POST `/responses/input_tokens`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/input_tokens.py#L48) · [Erlang source/spec](../src/resources/openai_responses_input_tokens.erl#L57).

```text
client.responses.input_tokens.count(*, conversation: Optional[input_token_count_params.Conversation] | Omit = omit, input: Union[str, Iterable[ResponseInputItemParam], None] | Omit = omit, instructions: Optional[str] | Omit = omit, model: Optional[str] | Omit = omit, parallel_tool_calls: Optional[bool] | Omit = omit, personality: Union[str, Literal['friendly', 'pragmatic']] | Omit = omit, previous_response_id: Optional[str] | Omit = omit, reasoning: Optional[Reasoning] | Omit = omit, text: Optional[input_token_count_params.Text] | Omit = omit, tool_choice: Optional[input_token_count_params.ToolChoice] | Omit = omit, tools: Optional[Iterable[ToolParam]] | Omit = omit, truncation: Literal['auto', 'disabled'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> InputTokenCountResponse
```

```erlang
-spec count(openai:client(), count_params()) ->
               openai_responses:result().
-spec count(openai:client(), count_params(), count_options()) ->
               openai_responses:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `conversation`: `Optional[input_token_count_params.Conversation] \| Omit` | `omit` | `Params.conversation` |
| `input`: `Union[str, Iterable[ResponseInputItemParam], None] \| Omit` | `omit` | `Params.input` |
| `instructions`: `Optional[str] \| Omit` | `omit` | `Params.instructions` |
| `model`: `Optional[str] \| Omit` | `omit` | `Params.model` |
| `parallel_tool_calls`: `Optional[bool] \| Omit` | `omit` | `Params.parallel_tool_calls` |
| `personality`: `Union[str, Literal['friendly', 'pragmatic']] \| Omit` | `omit` | `Params.personality` |
| `previous_response_id`: `Optional[str] \| Omit` | `omit` | `Params.previous_response_id` |
| `reasoning`: `Optional[Reasoning] \| Omit` | `omit` | `Params.reasoning` |
| `text`: `Optional[input_token_count_params.Text] \| Omit` | `omit` | `Params.text` |
| `tool_choice`: `Optional[input_token_count_params.ToolChoice] \| Omit` | `omit` | `Params.tool_choice` |
| `tools`: `Optional[Iterable[ToolParam]] \| Omit` | `omit` | `Params.tools` |
| `truncation`: `Literal['auto', 'disabled'] \| Omit` | `omit` | `Params.truncation` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `input_token_count`, subject to non-strict native/text fallback. Python result: `InputTokenCountResponse`.

**Modes:** the `response_mode` option: `input_token_count` (default), `{raw, input_token_count}` or `{body, input_token_count}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.responses.input_tokens.count(**params, **options)
```

```erlang
Result = openai_responses_input_tokens:count(Client, Params, Options).
```

### safety.alerts

#### safety.alerts.retrieve

Retrieve safety.alerts using the shared Client pipeline.

**HTTP:** GET `/safety/alerts/{id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/safety/alerts.py#L39) · [Erlang source/spec](../src/resources/openai_safety_alerts.erl#L19).

```text
client.safety.alerts.retrieve(id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SafetyAlert
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `safety_alert`, subject to non-strict native/text fallback. Python result: `SafetyAlert`.

**Modes:** the `response_mode` option: `safety_alert` (default), `{raw, safety_alert}` or `{body, safety_alert}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.safety.alerts.retrieve(id, **options)
```

```erlang
Result = openai_safety_alerts:retrieve(Client, ID, Options).
```

### safety.cases

#### safety.cases.retrieve

Retrieve safety.cases using the shared Client pipeline.

**HTTP:** GET `/safety/cases/{id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/safety/cases.py#L39) · [Erlang source/spec](../src/resources/openai_safety_cases.erl#L19).

```text
client.safety.cases.retrieve(id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SafetyCase
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `safety_case`, subject to non-strict native/text fallback. Python result: `SafetyCase`.

**Modes:** the `response_mode` option: `safety_case` (default), `{raw, safety_case}` or `{body, safety_case}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.safety.cases.retrieve(id, **options)
```

```erlang
Result = openai_safety_cases:retrieve(Client, ID, Options).
```

### skills

#### skills.create

Create skills using the shared Client pipeline.

**HTTP:** POST `/skills`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/skills.py#L80) · [Erlang source/spec](../src/resources/openai_skills.erl#L43).

```text
client.skills.create(*, files: Union[SequenceNotStr[FileTypes], FileTypes] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Skill
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `files`: `Union[SequenceNotStr[FileTypes], FileTypes] \| Omit` | `omit` | `Params.files` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `skill`, subject to non-strict native/text fallback. Python result: `Skill`.

**Modes:** the `response_mode` option: `skill` (default), `{raw, skill}` or `{body, skill}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.skills.create(**params, **options)
```

```erlang
Result = openai_skills:create(Client, Params, Options).
```

#### skills.delete

Delete skills using the shared Client pipeline.

**HTTP:** DELETE `/skills/{skill_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/skills.py#L257) · [Erlang source/spec](../src/resources/openai_skills.erl#L68).

```text
client.skills.delete(skill_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> DeletedSkill
```

```erlang
-spec delete(openai:client(), binary()) -> openai:result().
-spec delete(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `skill_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `deleted_skill`, subject to non-strict native/text fallback. Python result: `DeletedSkill`.

**Modes:** the `response_mode` option: `deleted_skill` (default), `{raw, deleted_skill}` or `{body, deleted_skill}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.skills.delete(skill_id, **options)
```

```erlang
Result = openai_skills:delete(Client, SkillId, Options).
```

#### skills.list

List skills using the shared Client pipeline.

**HTTP:** GET `/skills`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/skills.py#L204) · [Erlang source/spec](../src/resources/openai_skills.erl#L93).

```text
client.skills.list(*, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[Skill]
```

```erlang
-spec list(openai:client(), list_params()) -> openai_page:result().
-spec list(openai:client(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `skill`, pagination `cursor`. Python result: `SyncCursorPage[Skill]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.skills.list(**params, **options)
```

```erlang
Result = openai_skills:list(Client, Params, Options).
```

#### skills.retrieve

Retrieve skills using the shared Client pipeline.

**HTTP:** GET `/skills/{skill_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/skills.py#L126) · [Erlang source/spec](../src/resources/openai_skills.erl#L118).

```text
client.skills.retrieve(skill_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Skill
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `skill_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `skill`, subject to non-strict native/text fallback. Python result: `Skill`.

**Modes:** the `response_mode` option: `skill` (default), `{raw, skill}` or `{body, skill}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.skills.retrieve(skill_id, **options)
```

```erlang
Result = openai_skills:retrieve(Client, SkillId, Options).
```

#### skills.update

Update skills using the shared Client pipeline.

**HTTP:** POST `/skills/{skill_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/skills.py#L163) · [Erlang source/spec](../src/resources/openai_skills.erl#L143).

```text
client.skills.update(skill_id: str, *, default_version: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Skill
```

```erlang
-spec update(openai:client(), binary(), update_params()) ->
                openai:result().
-spec update(openai:client(), binary(), update_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `skill_id`: `str` | `required` | `path ID argument` |
| `default_version`: `str` | `required` | `Params.default_version` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `skill`, subject to non-strict native/text fallback. Python result: `Skill`.

**Modes:** the `response_mode` option: `skill` (default), `{raw, skill}` or `{body, skill}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.skills.update(skill_id, **params, **options)
```

```erlang
Result = openai_skills:update(Client, SkillId, Params, Options).
```

### skills.content

#### skills.content.retrieve

Retrieve skills.content using the shared Client pipeline.

**HTTP:** GET `/skills/{skill_id}/content`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/content.py#L43) · [Erlang source/spec](../src/resources/openai_skills_content.erl#L19).

```text
client.skills.content.retrieve(skill_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> _legacy_response.HttpxBinaryResponseContent
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `skill_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Binary payload (text modes decode to UTF-8); raw/Body retain metadata and original bytes. Python result: `_legacy_response.HttpxBinaryResponseContent`.

**Modes:** the `response_mode` option: `binary` (default), `{raw, binary}` or `{body, binary}`.

**Mapping / differences:** Direct decoded bytes deliberately replace the Python binary wrapper; metadata/file helpers use raw/Body.

```python
result = client.skills.content.retrieve(skill_id, **options)
```

```erlang
Result = openai_skills_content:retrieve(Client, SkillId, Options).
```

### skills.versions

#### skills.versions.create

Create skills.versions using the shared Client pipeline.

**HTTP:** POST `/skills/{skill_id}/versions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/versions/versions.py#L68) · [Erlang source/spec](../src/resources/openai_skills_versions.erl#L35).

```text
client.skills.versions.create(skill_id: str, *, default: bool | Omit = omit, files: Union[SequenceNotStr[FileTypes], FileTypes] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SkillVersion
```

```erlang
-spec create(openai:client(), binary(), create_params()) ->
                openai:result().
-spec create(openai:client(), binary(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `skill_id`: `str` | `required` | `path ID argument` |
| `default`: `bool \| Omit` | `omit` | `Params.default` |
| `files`: `Union[SequenceNotStr[FileTypes], FileTypes] \| Omit` | `omit` | `Params.files` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `skill_version`, subject to non-strict native/text fallback. Python result: `SkillVersion`.

**Modes:** the `response_mode` option: `skill_version` (default), `{raw, skill_version}` or `{body, skill_version}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.skills.versions.create(skill_id, **params, **options)
```

```erlang
Result = openai_skills_versions:create(Client, SkillId, Params, Options).
```

#### skills.versions.delete

Delete skills.versions using the shared Client pipeline.

**HTTP:** DELETE `/skills/{skill_id}/versions/{version}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/versions/versions.py#L223) · [Erlang source/spec](../src/resources/openai_skills_versions.erl#L60).

```text
client.skills.versions.delete(version: str, *, skill_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> DeletedSkillVersion
```

```erlang
-spec delete(openai:client(), delete_ids()) -> openai:result().
-spec delete(openai:client(), delete_ids(), options()) ->
                openai:result().
```

**Composite IDs:** `#{skill_id => SkillId, version => Version}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `version`: `str` | `required` | `IDs.version` |
| `skill_id`: `str` | `required` | `IDs.skill_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `deleted_skill_version`, subject to non-strict native/text fallback. Python result: `DeletedSkillVersion`.

**Modes:** the `response_mode` option: `deleted_skill_version` (default), `{raw, deleted_skill_version}` or `{body, deleted_skill_version}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.skills.versions.delete(version, skill_id=skill_id, **options)
```

```erlang
Result = openai_skills_versions:delete(Client, #{skill_id => SkillId, version => Version}, Options).
```

#### skills.versions.list

List skills.versions using the shared Client pipeline.

**HTTP:** GET `/skills/{skill_id}/versions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/versions/versions.py#L168) · [Erlang source/spec](../src/resources/openai_skills_versions.erl#L89).

```text
client.skills.versions.list(skill_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[SkillVersion]
```

```erlang
-spec list(openai:client(), binary(), list_params()) ->
              openai_page:result().
-spec list(openai:client(), binary(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `skill_id`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `skill_version`, pagination `cursor`. Python result: `SyncCursorPage[SkillVersion]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.skills.versions.list(skill_id, **params, **options)
```

```erlang
Result = openai_skills_versions:list(Client, SkillId, Params, Options).
```

#### skills.versions.retrieve

Retrieve skills.versions using the shared Client pipeline.

**HTTP:** GET `/skills/{skill_id}/versions/{version}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/versions/versions.py#L126) · [Erlang source/spec](../src/resources/openai_skills_versions.erl#L114).

```text
client.skills.versions.retrieve(version: str, *, skill_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SkillVersion
```

```erlang
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
-spec retrieve(openai:client(), retrieve_ids(), options()) ->
                  openai:result().
```

**Composite IDs:** `#{skill_id => SkillId, version => Version}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `version`: `str` | `required` | `IDs.version` |
| `skill_id`: `str` | `required` | `IDs.skill_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `skill_version`, subject to non-strict native/text fallback. Python result: `SkillVersion`.

**Modes:** the `response_mode` option: `skill_version` (default), `{raw, skill_version}` or `{body, skill_version}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.skills.versions.retrieve(version, skill_id=skill_id, **options)
```

```erlang
Result = openai_skills_versions:retrieve(Client, #{skill_id => SkillId, version => Version}, Options).
```

### skills.versions.content

#### skills.versions.content.retrieve

Retrieve skills.versions.content using the shared Client pipeline.

**HTTP:** GET `/skills/{skill_id}/versions/{version}/content`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/skills/versions/content.py#L43) · [Erlang source/spec](../src/resources/openai_skills_versions_content.erl#L21).

```text
client.skills.versions.content.retrieve(version: str, *, skill_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> _legacy_response.HttpxBinaryResponseContent
```

```erlang
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
-spec retrieve(openai:client(), retrieve_ids(), options()) ->
                  openai:result().
```

**Composite IDs:** `#{skill_id => SkillId, version => Version}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `version`: `str` | `required` | `IDs.version` |
| `skill_id`: `str` | `required` | `IDs.skill_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Binary payload (text modes decode to UTF-8); raw/Body retain metadata and original bytes. Python result: `_legacy_response.HttpxBinaryResponseContent`.

**Modes:** the `response_mode` option: `binary` (default), `{raw, binary}` or `{body, binary}`.

**Mapping / differences:** Direct decoded bytes deliberately replace the Python binary wrapper; metadata/file helpers use raw/Body.

```python
result = client.skills.versions.content.retrieve(version, skill_id=skill_id, **options)
```

```erlang
Result = openai_skills_versions_content:retrieve(Client, #{skill_id => SkillId, version => Version}, Options).
```

### uploads

#### uploads.create

Create uploads using the shared Client pipeline.

**HTTP:** POST `/uploads`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/uploads/uploads.py#L125) · [Erlang source/spec](../src/resources/openai_uploads.erl#L68).

```text
client.uploads.create(*, bytes: int, filename: str, mime_type: str, purpose: FilePurpose, expires_after: upload_create_params.ExpiresAfter | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Upload
```

```erlang
-spec create(openai:client(), create_params()) -> result().
-spec create(openai:client(), create_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `bytes`: `int` | `required` | `Params.bytes` |
| `filename`: `str` | `required` | `Params.filename` |
| `mime_type`: `str` | `required` | `Params.mime_type` |
| `purpose`: `FilePurpose` | `required` | `Params.purpose` |
| `expires_after`: `upload_create_params.ExpiresAfter \| Omit` | `omit` | `Params.expires_after` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[bytes, filename, mime_type, purpose]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `upload`, subject to non-strict native/text fallback. Python result: `Upload`.

**Modes:** the `response_mode` option: `upload` (default), `{raw, upload}` or `{body, upload}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.uploads.create(**params, **options)
```

```erlang
Result = openai_uploads:create(Client, Params, Options).
```

#### uploads.cancel

Cancel uploads using the shared Client pipeline.

**HTTP:** POST `/uploads/{upload_id}/cancel`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/uploads/uploads.py#L211) · [Erlang source/spec](../src/resources/openai_uploads.erl#L92).

```text
client.uploads.cancel(upload_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Upload
```

```erlang
-spec cancel(openai:client(), binary()) -> result().
-spec cancel(openai:client(), binary(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `upload_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `upload`, subject to non-strict native/text fallback. Python result: `Upload`.

**Modes:** the `response_mode` option: `upload` (default), `{raw, upload}` or `{body, upload}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.uploads.cancel(upload_id, **options)
```

```erlang
Result = openai_uploads:cancel(Client, ID, Options).
```

#### uploads.complete

Complete uploads using the shared Client pipeline.

**HTTP:** POST `/uploads/{upload_id}/complete`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/uploads/uploads.py#L251) · [Erlang source/spec](../src/resources/openai_uploads.erl#L116).

```text
client.uploads.complete(upload_id: str, *, part_ids: SequenceNotStr[str], md5: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Upload
```

```erlang
-spec complete(openai:client(), binary(), complete_params()) -> result().
-spec complete(openai:client(), binary(), complete_params(), options()) ->
                  result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `upload_id`: `str` | `required` | `path ID argument` |
| `part_ids`: `SequenceNotStr[str]` | `required` | `Params.part_ids` |
| `md5`: `str \| Omit` | `omit` | `Params.md5` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[part_ids]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `upload`, subject to non-strict native/text fallback. Python result: `Upload`.

**Modes:** the `response_mode` option: `upload` (default), `{raw, upload}` or `{body, upload}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.uploads.complete(upload_id, **params, **options)
```

```erlang
Result = openai_uploads:complete(Client, ID, Params, Options).
```

### uploads.parts

#### uploads.parts.create

Create uploads.parts using the shared Client pipeline.

**HTTP:** POST `/uploads/{upload_id}/parts`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/uploads/parts.py#L45) · [Erlang source/spec](../src/resources/openai_uploads_parts.erl#L33).

```text
client.uploads.parts.create(upload_id: str, *, data: FileTypes, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> UploadPart
```

```erlang
-spec create(openai:client(), binary(), create_params()) -> result().
-spec create(openai:client(), binary(), create_params(), options()) ->
                result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `upload_id`: `str` | `required` | `path ID argument` |
| `data`: `FileTypes` | `required` | `Params.data` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[data]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `upload_part`, subject to non-strict native/text fallback. Python result: `UploadPart`.

**Modes:** the `response_mode` option: `upload_part` (default), `{raw, upload_part}` or `{body, upload_part}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.uploads.parts.create(upload_id, **params, **options)
```

```erlang
Result = openai_uploads_parts:create(Client, ID, Params, Options).
```

### vector_stores

#### vector_stores.create

Create vector_stores using the shared Client pipeline.

**HTTP:** POST `/vector_stores`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/vector_stores.py#L78) · [Erlang source/spec](../src/resources/openai_vector_stores.erl#L61).

```text
client.vector_stores.create(*, chunking_strategy: FileChunkingStrategyParam | Omit = omit, description: str | Omit = omit, expires_after: vector_store_create_params.ExpiresAfter | Omit = omit, file_ids: SequenceNotStr[str] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, name: str | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStore
```

```erlang
-spec create(openai:client(), create_params()) -> openai:result().
-spec create(openai:client(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `chunking_strategy`: `FileChunkingStrategyParam \| Omit` | `omit` | `Params.chunking_strategy` |
| `description`: `str \| Omit` | `omit` | `Params.description` |
| `expires_after`: `vector_store_create_params.ExpiresAfter \| Omit` | `omit` | `Params.expires_after` |
| `file_ids`: `SequenceNotStr[str] \| Omit` | `omit` | `Params.file_ids` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `name`: `str \| Omit` | `omit` | `Params.name` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store`, subject to non-strict native/text fallback. Python result: `VectorStore`.

**Modes:** the `response_mode` option: `vector_store` (default), `{raw, vector_store}` or `{body, vector_store}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.create(**params, **options)
```

```erlang
Result = openai_vector_stores:create(Client, Params, Options).
```

#### vector_stores.retrieve

Retrieve vector_stores using the shared Client pipeline.

**HTTP:** GET `/vector_stores/{vector_store_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/vector_stores.py#L151) · [Erlang source/spec](../src/resources/openai_vector_stores.erl#L84).

```text
client.vector_stores.retrieve(vector_store_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStore
```

```erlang
-spec retrieve(openai:client(), binary()) -> openai:result().
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store`, subject to non-strict native/text fallback. Python result: `VectorStore`.

**Modes:** the `response_mode` option: `vector_store` (default), `{raw, vector_store}` or `{body, vector_store}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.retrieve(vector_store_id, **options)
```

```erlang
Result = openai_vector_stores:retrieve(Client, VectorStoreId, Options).
```

#### vector_stores.update

Update vector_stores using the shared Client pipeline.

**HTTP:** POST `/vector_stores/{vector_store_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/vector_stores.py#L189) · [Erlang source/spec](../src/resources/openai_vector_stores.erl#L107).

```text
client.vector_stores.update(vector_store_id: str, *, expires_after: Optional[vector_store_update_params.ExpiresAfter] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, name: Optional[str] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStore
```

```erlang
-spec update(openai:client(), binary(), update_params()) ->
                openai:result().
-spec update(openai:client(), binary(), update_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `expires_after`: `Optional[vector_store_update_params.ExpiresAfter] \| Omit` | `omit` | `Params.expires_after` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `name`: `Optional[str] \| Omit` | `omit` | `Params.name` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store`, subject to non-strict native/text fallback. Python result: `VectorStore`.

**Modes:** the `response_mode` option: `vector_store` (default), `{raw, vector_store}` or `{body, vector_store}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.update(vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores:update(Client, VectorStoreId, Params, Options).
```

#### vector_stores.list

List vector_stores using the shared Client pipeline.

**HTTP:** GET `/vector_stores`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/vector_stores.py#L249) · [Erlang source/spec](../src/resources/openai_vector_stores.erl#L130).

```text
client.vector_stores.list(*, after: str | Omit = omit, before: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[VectorStore]
```

```erlang
-spec list(openai:client(), list_params()) -> openai_page:result().
-spec list(openai:client(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `before`: `str \| Omit` | `omit` | `Params.before` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `vector_store`, pagination `cursor`. Python result: `SyncCursorPage[VectorStore]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.list(**params, **options)
```

```erlang
Result = openai_vector_stores:list(Client, Params, Options).
```

#### vector_stores.delete

Delete vector_stores using the shared Client pipeline.

**HTTP:** DELETE `/vector_stores/{vector_store_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/vector_stores.py#L315) · [Erlang source/spec](../src/resources/openai_vector_stores.erl#L153).

```text
client.vector_stores.delete(vector_store_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStoreDeleted
```

```erlang
-spec delete(openai:client(), binary()) -> openai:result().
-spec delete(openai:client(), binary(), options()) -> openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_deleted`, subject to non-strict native/text fallback. Python result: `VectorStoreDeleted`.

**Modes:** the `response_mode` option: `vector_store_deleted` (default), `{raw, vector_store_deleted}` or `{body, vector_store_deleted}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.delete(vector_store_id, **options)
```

```erlang
Result = openai_vector_stores:delete(Client, VectorStoreId, Options).
```

#### vector_stores.search

Search vector_stores using the shared Client pipeline.

**HTTP:** GET `/vector_stores/{vector_store_id}/search`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/vector_stores.py#L353) · [Erlang source/spec](../src/resources/openai_vector_stores.erl#L176).

```text
client.vector_stores.search(vector_store_id: str, *, query: Union[str, SequenceNotStr[str]], filters: vector_store_search_params.Filters | Omit = omit, max_num_results: int | Omit = omit, ranking_options: vector_store_search_params.RankingOptions | Omit = omit, rewrite_query: bool | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncPage[VectorStoreSearchResponse]
```

```erlang
-spec search(openai:client(), binary(), search_params()) ->
                openai_page:result().
-spec search(openai:client(), binary(), search_params(), options()) ->
                openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `query`: `Union[str, SequenceNotStr[str]]` | `required` | `Params.query` |
| `filters`: `vector_store_search_params.Filters \| Omit` | `omit` | `Params.filters` |
| `max_num_results`: `int \| Omit` | `omit` | `Params.max_num_results` |
| `ranking_options`: `vector_store_search_params.RankingOptions \| Omit` | `omit` | `Params.ranking_options` |
| `rewrite_query`: `bool \| Omit` | `omit` | `Params.rewrite_query` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `vector_store_search_response`, pagination `single`. Python result: `SyncPage[VectorStoreSearchResponse]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.search(vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores:search(Client, VectorStoreId, Params, Options).
```

### vector_stores.file_batches

#### vector_stores.file_batches.create

Create vector_stores.file_batches using the shared Client pipeline.

**HTTP:** POST `/vector_stores/{vector_store_id}/file_batches`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/file_batches.py#L65) · [Erlang source/spec](../src/resources/openai_vector_stores_file_batches.erl#L93).

```text
client.vector_stores.file_batches.create(vector_store_id: str, *, attributes: Optional[Dict[str, Union[str, float, bool]]] | Omit = omit, chunking_strategy: FileChunkingStrategyParam | Omit = omit, file_ids: SequenceNotStr[str] | Omit = omit, files: Iterable[file_batch_create_params.File] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStoreFileBatch
```

```erlang
-spec create(openai:client(), binary(), create_params()) ->
                openai:result().
-spec create(openai:client(), binary(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `attributes`: `Optional[Dict[str, Union[str, float, bool]]] \| Omit` | `omit` | `Params.attributes` |
| `chunking_strategy`: `FileChunkingStrategyParam \| Omit` | `omit` | `Params.chunking_strategy` |
| `file_ids`: `SequenceNotStr[str] \| Omit` | `omit` | `Params.file_ids` |
| `files`: `Iterable[file_batch_create_params.File] \| Omit` | `omit` | `Params.files` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file_batch`, subject to non-strict native/text fallback. Python result: `VectorStoreFileBatch`.

**Modes:** the `response_mode` option: `vector_store_file_batch` (default), `{raw, vector_store_file_batch}` or `{body, vector_store_file_batch}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.file_batches.create(vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores_file_batches:create(Client, VectorStoreId, Params, Options).
```

#### vector_stores.file_batches.retrieve

Retrieve vector_stores.file_batches using the shared Client pipeline.

**HTTP:** GET `/vector_stores/{vector_store_id}/file_batches/{batch_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/file_batches.py#L139) · [Erlang source/spec](../src/resources/openai_vector_stores_file_batches.erl#L117).

```text
client.vector_stores.file_batches.retrieve(batch_id: str, *, vector_store_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStoreFileBatch
```

```erlang
-spec retrieve(openai:client(), ids()) -> openai:result().
-spec retrieve(openai:client(), ids(), options()) -> openai:result().
```

**Composite IDs:** `#{vector_store_id => VectorStoreId, batch_id => BatchId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `batch_id`: `str` | `required` | `IDs.batch_id` |
| `vector_store_id`: `str` | `required` | `IDs.vector_store_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file_batch`, subject to non-strict native/text fallback. Python result: `VectorStoreFileBatch`.

**Modes:** the `response_mode` option: `vector_store_file_batch` (default), `{raw, vector_store_file_batch}` or `{body, vector_store_file_batch}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.file_batches.retrieve(batch_id, vector_store_id=vector_store_id, **options)
```

```erlang
Result = openai_vector_stores_file_batches:retrieve(Client, #{vector_store_id => VectorStoreId, batch_id => BatchId}, Options).
```

#### vector_stores.file_batches.cancel

Cancel vector_stores.file_batches using the shared Client pipeline.

**HTTP:** POST `/vector_stores/{vector_store_id}/file_batches/{batch_id}/cancel`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/file_batches.py#L184) · [Erlang source/spec](../src/resources/openai_vector_stores_file_batches.erl#L149).

```text
client.vector_stores.file_batches.cancel(batch_id: str, *, vector_store_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStoreFileBatch
```

```erlang
-spec cancel(openai:client(), ids()) -> openai:result().
-spec cancel(openai:client(), ids(), options()) -> openai:result().
```

**Composite IDs:** `#{vector_store_id => VectorStoreId, batch_id => BatchId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `batch_id`: `str` | `required` | `IDs.batch_id` |
| `vector_store_id`: `str` | `required` | `IDs.vector_store_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file_batch`, subject to non-strict native/text fallback. Python result: `VectorStoreFileBatch`.

**Modes:** the `response_mode` option: `vector_store_file_batch` (default), `{raw, vector_store_file_batch}` or `{body, vector_store_file_batch}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.file_batches.cancel(batch_id, vector_store_id=vector_store_id, **options)
```

```erlang
Result = openai_vector_stores_file_batches:cancel(Client, #{vector_store_id => VectorStoreId, batch_id => BatchId}, Options).
```

#### vector_stores.file_batches.list_files

List files vector_stores.file_batches using the shared Client pipeline.

**HTTP:** GET `/vector_stores/{vector_store_id}/file_batches/{batch_id}/files`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/file_batches.py#L231) · [Erlang source/spec](../src/resources/openai_vector_stores_file_batches.erl#L182).

```text
client.vector_stores.file_batches.list_files(batch_id: str, *, vector_store_id: str, after: str | Omit = omit, before: str | Omit = omit, filter: Literal['in_progress', 'completed', 'failed', 'cancelled'] | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[VectorStoreFile]
```

```erlang
-spec list_files(openai:client(), ids(), list_files_params()) ->
                    openai_page:result().
-spec list_files(openai:client(), ids(), list_files_params(), options()) ->
                    openai_page:result().
```

**Composite IDs:** `#{vector_store_id => VectorStoreId, batch_id => BatchId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `batch_id`: `str` | `required` | `IDs.batch_id` |
| `vector_store_id`: `str` | `required` | `IDs.vector_store_id` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `before`: `str \| Omit` | `omit` | `Params.before` |
| `filter`: `Literal['in_progress', 'completed', 'failed', 'cancelled'] \| Omit` | `omit` | `Params.filter` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `vector_store_file`, pagination `cursor`. Python result: `SyncCursorPage[VectorStoreFile]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.file_batches.list_files(batch_id, vector_store_id=vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores_file_batches:list_files(Client, #{vector_store_id => VectorStoreId, batch_id => BatchId}, Params, Options).
```

### vector_stores.files

#### vector_stores.files.create

Create vector_stores.files using the shared Client pipeline.

**HTTP:** POST `/vector_stores/{vector_store_id}/files`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/files.py#L58) · [Erlang source/spec](../src/resources/openai_vector_stores_files.erl#L149).

```text
client.vector_stores.files.create(vector_store_id: str, *, file_id: str, attributes: Optional[Dict[str, Union[str, float, bool]]] | Omit = omit, chunking_strategy: FileChunkingStrategyParam | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStoreFile
```

```erlang
-spec create(openai:client(), binary(), create_params()) ->
                openai:result().
-spec create(openai:client(), binary(), create_params(), options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `file_id`: `str` | `required` | `Params.file_id` |
| `attributes`: `Optional[Dict[str, Union[str, float, bool]]] \| Omit` | `omit` | `Params.attributes` |
| `chunking_strategy`: `FileChunkingStrategyParam \| Omit` | `omit` | `Params.chunking_strategy` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file`, subject to non-strict native/text fallback. Python result: `VectorStoreFile`.

**Modes:** the `response_mode` option: `vector_store_file` (default), `{raw, vector_store_file}` or `{body, vector_store_file}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.files.create(vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores_files:create(Client, VectorStoreId, Params, Options).
```

#### vector_stores.files.retrieve

Retrieve vector_stores.files using the shared Client pipeline.

**HTTP:** GET `/vector_stores/{vector_store_id}/files/{file_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/files.py#L124) · [Erlang source/spec](../src/resources/openai_vector_stores_files.erl#L172).

```text
client.vector_stores.files.retrieve(file_id: str, *, vector_store_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStoreFile
```

```erlang
-spec retrieve(openai:client(), ids()) -> openai:result().
-spec retrieve(openai:client(), ids(), options()) -> openai:result().
```

**Composite IDs:** `#{vector_store_id => VectorStoreId, file_id => FileId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `IDs.file_id` |
| `vector_store_id`: `str` | `required` | `IDs.vector_store_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file`, subject to non-strict native/text fallback. Python result: `VectorStoreFile`.

**Modes:** the `response_mode` option: `vector_store_file` (default), `{raw, vector_store_file}` or `{body, vector_store_file}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.files.retrieve(file_id, vector_store_id=vector_store_id, **options)
```

```erlang
Result = openai_vector_stores_files:retrieve(Client, #{vector_store_id => VectorStoreId, file_id => FileId}, Options).
```

#### vector_stores.files.update

Update vector_stores.files using the shared Client pipeline.

**HTTP:** POST `/vector_stores/{vector_store_id}/files/{file_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/files.py#L167) · [Erlang source/spec](../src/resources/openai_vector_stores_files.erl#L199).

```text
client.vector_stores.files.update(file_id: str, *, vector_store_id: str, attributes: Optional[Dict[str, Union[str, float, bool]]], extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStoreFile
```

```erlang
-spec update(openai:client(), ids(), update_params()) -> openai:result().
-spec update(openai:client(), ids(), update_params(), options()) ->
                openai:result().
```

**Composite IDs:** `#{vector_store_id => VectorStoreId, file_id => FileId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `IDs.file_id` |
| `vector_store_id`: `str` | `required` | `IDs.vector_store_id` |
| `attributes`: `Optional[Dict[str, Union[str, float, bool]]]` | `required` | `Params.attributes` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file`, subject to non-strict native/text fallback. Python result: `VectorStoreFile`.

**Modes:** the `response_mode` option: `vector_store_file` (default), `{raw, vector_store_file}` or `{body, vector_store_file}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.files.update(file_id, vector_store_id=vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores_files:update(Client, #{vector_store_id => VectorStoreId, file_id => FileId}, Params, Options).
```

#### vector_stores.files.list

List vector_stores.files using the shared Client pipeline.

**HTTP:** GET `/vector_stores/{vector_store_id}/files`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/files.py#L218) · [Erlang source/spec](../src/resources/openai_vector_stores_files.erl#L226).

```text
client.vector_stores.files.list(vector_store_id: str, *, after: str | Omit = omit, before: str | Omit = omit, filter: Literal['in_progress', 'completed', 'failed', 'cancelled'] | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncCursorPage[VectorStoreFile]
```

```erlang
-spec list(openai:client(), binary(), list_params()) ->
              openai_page:result().
-spec list(openai:client(), binary(), list_params(), options()) ->
              openai_page:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `before`: `str \| Omit` | `omit` | `Params.before` |
| `filter`: `Literal['in_progress', 'completed', 'failed', 'cancelled'] \| Omit` | `omit` | `Params.filter` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `vector_store_file`, pagination `cursor`. Python result: `SyncCursorPage[VectorStoreFile]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.files.list(vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores_files:list(Client, VectorStoreId, Params, Options).
```

#### vector_stores.files.delete

Delete vector_stores.files using the shared Client pipeline.

**HTTP:** DELETE `/vector_stores/{vector_store_id}/files/{file_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/files.py#L290) · [Erlang source/spec](../src/resources/openai_vector_stores_files.erl#L249).

```text
client.vector_stores.files.delete(file_id: str, *, vector_store_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStoreFileDeleted
```

```erlang
-spec delete(openai:client(), ids()) -> openai:result().
-spec delete(openai:client(), ids(), options()) -> openai:result().
```

**Composite IDs:** `#{vector_store_id => VectorStoreId, file_id => FileId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `IDs.file_id` |
| `vector_store_id`: `str` | `required` | `IDs.vector_store_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file_deleted`, subject to non-strict native/text fallback. Python result: `VectorStoreFileDeleted`.

**Modes:** the `response_mode` option: `vector_store_file_deleted` (default), `{raw, vector_store_file_deleted}` or `{body, vector_store_file_deleted}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.files.delete(file_id, vector_store_id=vector_store_id, **options)
```

```erlang
Result = openai_vector_stores_files:delete(Client, #{vector_store_id => VectorStoreId, file_id => FileId}, Options).
```

#### vector_stores.files.content

Read content of vector_stores.files using the shared Client pipeline.

**HTTP:** GET `/vector_stores/{vector_store_id}/files/{file_id}/content`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/files.py#L337) · [Erlang source/spec](../src/resources/openai_vector_stores_files.erl#L276).

```text
client.vector_stores.files.content(file_id: str, *, vector_store_id: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncPage[FileContentResponse]
```

```erlang
-spec content(openai:client(), ids()) -> openai_page:result().
-spec content(openai:client(), ids(), options()) -> openai_page:result().
```

**Composite IDs:** `#{vector_store_id => VectorStoreId, file_id => FileId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `IDs.file_id` |
| `vector_store_id`: `str` | `required` | `IDs.vector_store_id` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `file_content_response`, pagination `single`. Python result: `SyncPage[FileContentResponse]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.vector_stores.files.content(file_id, vector_store_id=vector_store_id, **options)
```

```erlang
Result = openai_vector_stores_files:content(Client, #{vector_store_id => VectorStoreId, file_id => FileId}, Options).
```

### videos

#### videos.create

Create videos using the shared Client pipeline.

**HTTP:** POST `/videos`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L70) · [Erlang source/spec](../src/resources/openai_videos.erl#L133).

```text
client.videos.create(*, prompt: str, input_reference: video_create_params.InputReference | Omit = omit, model: VideoModelParam | Omit = omit, seconds: VideoSeconds | Omit = omit, size: VideoSize | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Video
```

```erlang
-spec create(openai:client(), create_params()) -> result().
-spec create(openai:client(), create_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `prompt`: `str` | `required` | `Params.prompt` |
| `input_reference`: `video_create_params.InputReference \| Omit` | `omit` | `Params.input_reference` |
| `model`: `VideoModelParam \| Omit` | `omit` | `Params.model` |
| `seconds`: `VideoSeconds \| Omit` | `omit` | `Params.seconds` |
| `size`: `VideoSize \| Omit` | `omit` | `Params.size` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[prompt]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `video`, subject to non-strict native/text fallback. Python result: `Video`.

**Modes:** the `response_mode` option: `video` (default), `{raw, video}` or `{body, video}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.videos.create(**params, **options)
```

```erlang
Result = openai_videos:create(Client, Params, Options).
```

#### videos.retrieve

Retrieve videos using the shared Client pipeline.

**HTTP:** GET `/videos/{video_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L139) · [Erlang source/spec](../src/resources/openai_videos.erl#L157).

```text
client.videos.retrieve(video_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Video
```

```erlang
-spec retrieve(openai:client(), binary()) -> result().
-spec retrieve(openai:client(), binary(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `video_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `video`, subject to non-strict native/text fallback. Python result: `Video`.

**Modes:** the `response_mode` option: `video` (default), `{raw, video}` or `{body, video}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.videos.retrieve(video_id, **options)
```

```erlang
Result = openai_videos:retrieve(Client, ID, Options).
```

#### videos.list

List videos using the shared Client pipeline.

**HTTP:** GET `/videos`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L177) · [Erlang source/spec](../src/resources/openai_videos.erl#L181).

```text
client.videos.list(*, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> SyncConversationCursorPage[Video]
```

```erlang
-spec list(openai:client(), list_params()) -> result().
-spec list(openai:client(), list_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `after`: `str \| Omit` | `omit` | `Params.after` |
| `limit`: `int \| Omit` | `omit` | `Params.limit` |
| `order`: `Literal['asc', 'desc'] \| Omit` | `omit` | `Params.order` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Page; item cast `video`, pagination `conversation_cursor`. Python result: `SyncConversationCursorPage[Video]`.

**Modes:** the `response_mode` option: `page` (default), `{raw, page}` or `{body, page}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.videos.list(**params, **options)
```

```erlang
Result = openai_videos:list(Client, Params, Options).
```

#### videos.delete

Delete videos using the shared Client pipeline.

**HTTP:** DELETE `/videos/{video_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L231) · [Erlang source/spec](../src/resources/openai_videos.erl#L199).

```text
client.videos.delete(video_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VideoDeleteResponse
```

```erlang
-spec delete(openai:client(), binary()) -> result().
-spec delete(openai:client(), binary(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `video_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `video_delete_response`, subject to non-strict native/text fallback. Python result: `VideoDeleteResponse`.

**Modes:** the `response_mode` option: `video_delete_response` (default), `{raw, video_delete_response}` or `{body, video_delete_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.videos.delete(video_id, **options)
```

```erlang
Result = openai_videos:delete(Client, ID, Options).
```

#### videos.create_character

Create character videos using the shared Client pipeline.

**HTTP:** POST `/videos/characters`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L269) · [Erlang source/spec](../src/resources/openai_videos.erl#L223).

```text
client.videos.create_character(*, name: str, video: FileTypes, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VideoCreateCharacterResponse
```

```erlang
-spec create_character(openai:client(), create_character_params()) ->
                          result().
-spec create_character(openai:client(),
                       create_character_params(),
                       options()) ->
                          result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `name`: `str` | `required` | `Params.name` |
| `video`: `FileTypes` | `required` | `Params.video` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[name, video]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `video_create_character_response`, subject to non-strict native/text fallback. Python result: `VideoCreateCharacterResponse`.

**Modes:** the `response_mode` option: `video_create_character_response` (default), `{raw, video_create_character_response}` or `{body, video_create_character_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.videos.create_character(**params, **options)
```

```erlang
Result = openai_videos:create_character(Client, Params, Options).
```

#### videos.download_content

Download content videos using the shared Client pipeline.

**HTTP:** GET `/videos/{video_id}/content`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L324) · [Erlang source/spec](../src/resources/openai_videos.erl#L247).

```text
client.videos.download_content(video_id: str, *, variant: Literal['video', 'thumbnail', 'spritesheet'] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> _legacy_response.HttpxBinaryResponseContent
```

```erlang
-spec download_content(openai:client(), binary()) -> result().
-spec download_content(openai:client(), binary(), download_options()) ->
                          result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `video_id`: `str` | `required` | `path ID argument` |
| `variant`: `Literal['video', 'thumbnail', 'spritesheet'] \| Omit` | `omit` | `Options.variant` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Binary payload (text modes decode to UTF-8); raw/Body retain metadata and original bytes. Python result: `_legacy_response.HttpxBinaryResponseContent`.

**Modes:** the `response_mode` option: `binary` (default), `{raw, binary}` or `{body, binary}`.

**Mapping / differences:** Direct decoded bytes deliberately replace the Python binary wrapper; metadata/file helpers use raw/Body.

```python
result = client.videos.download_content(video_id, **params, **options)
```

```erlang
Result = openai_videos:download_content(Client, ID, Options).
```

#### videos.edit

Edit videos using the shared Client pipeline.

**HTTP:** POST `/videos/edits`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L369) · [Erlang source/spec](../src/resources/openai_videos.erl#L273).

```text
client.videos.edit(*, prompt: str, video: video_edit_params.Video, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Video
```

```erlang
-spec edit(openai:client(), edit_params()) -> result().
-spec edit(openai:client(), edit_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `prompt`: `str` | `required` | `Params.prompt` |
| `video`: `video_edit_params.Video` | `required` | `Params.video` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[prompt, video]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `video`, subject to non-strict native/text fallback. Python result: `Video`.

**Modes:** the `response_mode` option: `video` (default), `{raw, video}` or `{body, video}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.videos.edit(**params, **options)
```

```erlang
Result = openai_videos:edit(Client, Params, Options).
```

#### videos.extend

Extend videos using the shared Client pipeline.

**HTTP:** POST `/videos/extensions`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L425) · [Erlang source/spec](../src/resources/openai_videos.erl#L297).

```text
client.videos.extend(*, prompt: str, seconds: VideoSeconds, video: video_extend_params.Video, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Video
```

```erlang
-spec extend(openai:client(), extend_params()) -> result().
-spec extend(openai:client(), extend_params(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `prompt`: `str` | `required` | `Params.prompt` |
| `seconds`: `VideoSeconds` | `required` | `Params.seconds` |
| `video`: `video_extend_params.Video` | `required` | `Params.video` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[prompt, seconds, video]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `video`, subject to non-strict native/text fallback. Python result: `Video`.

**Modes:** the `response_mode` option: `video` (default), `{raw, video}` or `{body, video}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.videos.extend(**params, **options)
```

```erlang
Result = openai_videos:extend(Client, Params, Options).
```

#### videos.get_character

Get character videos using the shared Client pipeline.

**HTTP:** GET `/videos/characters/{character_id}`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L485) · [Erlang source/spec](../src/resources/openai_videos.erl#L321).

```text
client.videos.get_character(character_id: str, *, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VideoGetCharacterResponse
```

```erlang
-spec get_character(openai:client(), binary()) -> result().
-spec get_character(openai:client(), binary(), options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `character_id`: `str` | `required` | `path ID argument` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `video_get_character_response`, subject to non-strict native/text fallback. Python result: `VideoGetCharacterResponse`.

**Modes:** the `response_mode` option: `video_get_character_response` (default), `{raw, video_get_character_response}` or `{body, video_get_character_response}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.videos.get_character(character_id, **options)
```

```erlang
Result = openai_videos:get_character(Client, ID, Options).
```

#### videos.remix

Remix videos using the shared Client pipeline.

**HTTP:** POST `/videos/{video_id}/remix`

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L523) · [Erlang source/spec](../src/resources/openai_videos.erl#L345).

```text
client.videos.remix(video_id: str, *, prompt: str, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Video
```

```erlang
-spec remix(openai:client(), binary(), remix_params()) -> result().
-spec remix(openai:client(), binary(), remix_params(), options()) ->
               result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `video_id`: `str` | `required` | `path ID argument` |
| `prompt`: `str` | `required` | `Params.prompt` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Erlang presence groups:** `[[prompt]]`. Presence is not server policy validation.

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `video`, subject to non-strict native/text fallback. Python result: `Video`.

**Modes:** the `response_mode` option: `video` (default), `{raw, video}` or `{body, video}`.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.videos.remix(video_id, **params, **options)
```

```erlang
Result = openai_videos:remix(Client, ID, Params, Options).
```

## Organization administration

These143 new direct methods/35 namespaces bring the earlier144 direct methods
to **287 direct methods +16 resource helpers =303 facade method groups**. Overloads/
raw/Body are not endpoints. This addition follows current source/specs; the base
catalog keeps its earlier provenance and separately deferred corrections.
All methods use admin security through existing mechanisms. Sync/async Python
share parameter declarations; AsyncOpenAI adds await/async context. Erlang has
one implementation and no Python objects/runtime dependency.

Shared `extra_headers/extra_query/extra_body/timeout` map to Options. Convert
Python timeout seconds to Erlang milliseconds. Options default to #{} and each
method's finite cast/Page. Omit/NotGiven map to omission (omit/undefined where
supported); explicit None maps to null where declared, without type coercions
or policy validation added for requests. Path IDs and Params are separate;
compound IDs use exact named maps. Nested typed maps and arbitrary JSON/extras
keep the common omission/presence contract and existing serialization adaptations.
Results are tagged; model text fallback, raw repeated parse, Page continuation,
Body close/release and values after close use the common mapping above.

Paired examples use **upstream test placeholders**, not real resources/credentials
or live authorization. Page wrappers cast to page; non-page models use the stated
cast. This catalog records implementation, not positive cloud availability.

### `admin.organization.admin_api_keys.create`

Create an organization admin API key. `POST /organization/admin_api_keys`.

Python: `client.admin.organization.admin_api_keys.create(*, name: str, expires_in_seconds: int | Omit = omit, **options) -> AdminAPIKeyCreateResponse`.

Erlang: `openai_admin_organization_admin_api_keys:create(Client, Params)` / `openai_admin_organization_admin_api_keys:create(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`name`|`str`|required; `Params.name`. Exported specs give Erlang field types.|
|`expires_in_seconds`|`int \| Omit`|omit; `Params.expires_in_seconds`. Exported specs give Erlang field types.|

Default result/cast: `admin_admin_api_keys_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.admin_api_keys.create(name='New Admin Key')
```

```erlang
{ok,Value} = openai_admin_organization_admin_api_keys:create(Client, #{<<"name">> => <<"New Admin Key">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/admin_api_keys.py#L46) · [Erlang source/spec](../src/resources/openai_admin_organization_admin_api_keys.erl).

### `admin.organization.admin_api_keys.delete`

Delete an organization admin API key. `DELETE /organization/admin_api_keys/{key_id}`.

Python: `client.admin.organization.admin_api_keys.delete(key_id: str, **options) -> AdminAPIKeyDeleteResponse`.

Erlang: `openai_admin_organization_admin_api_keys:delete(Client, ID)` / `openai_admin_organization_admin_api_keys:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`key_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_admin_api_keys_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.admin_api_keys.delete(key_id='key_id')
```

```erlang
{ok,Value} = openai_admin_organization_admin_api_keys:delete(Client, <<"key_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/admin_api_keys.py#L183) · [Erlang source/spec](../src/resources/openai_admin_organization_admin_api_keys.erl).

### `admin.organization.admin_api_keys.list`

List organization API keys. `GET /organization/admin_api_keys`.

Python: `client.admin.organization.admin_api_keys.list(*, after: Optional[str] | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncCursorPage[AdminAPIKey]`.

Erlang: `openai_admin_organization_admin_api_keys:list(Client, Params)` / `openai_admin_organization_admin_api_keys:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`Optional[str] \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.admin_api_keys.list()
```

```erlang
{ok,Value} = openai_admin_organization_admin_api_keys:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/admin_api_keys.py#L131) · [Erlang source/spec](../src/resources/openai_admin_organization_admin_api_keys.erl).

### `admin.organization.admin_api_keys.retrieve`

Retrieve a single organization API key. `GET /organization/admin_api_keys/{key_id}`.

Python: `client.admin.organization.admin_api_keys.retrieve(key_id: str, **options) -> AdminAPIKey`.

Erlang: `openai_admin_organization_admin_api_keys:retrieve(Client, ID)` / `openai_admin_organization_admin_api_keys:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`key_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_admin_api_keys_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.admin_api_keys.retrieve(key_id='key_id')
```

```erlang
{ok,Value} = openai_admin_organization_admin_api_keys:retrieve(Client, <<"key_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/admin_api_keys.py#L92) · [Erlang source/spec](../src/resources/openai_admin_organization_admin_api_keys.erl).

### `admin.organization.audit_logs.list`

List user actions and configuration changes within this organization.. `GET /organization/audit_logs`.

Python: `client.admin.organization.audit_logs.list(*, actor_emails: SequenceNotStr[str] | Omit = omit, actor_ids: SequenceNotStr[str] | Omit = omit, after: str | Omit = omit, before: str | Omit = omit, effective_at: audit_log_list_params.EffectiveAt | Omit = omit, event_types: List[Literal['api_key.created', 'api_key.updated', 'api_key.deleted', 'certificate.created', 'certificate.updated', 'certificate.deleted', 'certificates.activated', 'certificates.deactivated', 'checkpoint.permission.created', 'checkpoint.permission.deleted', 'external_key.registered', 'external_key.removed', 'external_storage.registered', 'external_storage.removed', 'group.created', 'group.updated', 'group.deleted', 'invite.sent', 'invite.accepted', 'invite.deleted', 'ip_allowlist.created', 'ip_allowlist.updated', 'ip_allowlist.deleted', 'ip_allowlist.config.activated', 'ip_allowlist.config.deactivated', 'login.succeeded', 'login.failed', 'logout.succeeded', 'logout.failed', 'organization.updated', 'project.created', 'project.updated', 'project.archived', 'project.deleted', 'rate_limit.updated', 'rate_limit.deleted', 'resource.deleted', 'tunnel.created', 'tunnel.updated', 'tunnel.deleted', 'workload_identity_provider.created', 'workload_identity_provider.updated', 'workload_identity_provider.deleted', 'workload_identity_provider_mapping.created', 'workload_identity_provider_mapping.updated', 'workload_identity_provider_mapping.deleted', 'role.created', 'role.updated', 'role.deleted', 'role.assignment.created', 'role.assignment.deleted', 'role.bound_to_resource', 'role.unbound_from_resource', 'scim.enabled', 'scim.disabled', 'service_account.created', 'service_account.updated', 'service_account.deleted', 'user.added', 'user.updated', 'user.deleted', 'tenant.metadata.updated', 'tenant.microsoft_entra_mapping.upserted', 'tenant.microsoft_entra_mapping.deleted', 'tenant.workload_identity.provider.created', 'tenant.workload_identity.provider.updated', 'tenant.workload_identity.provider.archived', 'tenant.workload_identity.mapping.created', 'tenant.workload_identity.mapping.updated', 'tenant.workload_identity.mapping.archived', 'tenant.workload_identity.binding.created', 'tenant.workload_identity.principal.provisioned', 'tenant.workload_identity.access_token.issued', 'tenant.admin_api_key.created', 'tenant.admin_api_key.updated', 'tenant.admin_api_key.deleted', 'tenant.project_api_key.created', 'tenant.trusted_access.business_verification.started', 'tenant.trusted_access.application.submitted', 'tenant.chatgpt_access_token.revoked', 'tenant.migration.completed', 'tenant.sso.migrated', 'tenant.domains.migrated', 'tenant.sso_connection.created', 'tenant.sso_connection.updated', 'tenant.sso_connection.deleted', 'tenant.sso_connection.setup.started', 'tenant.policy.created', 'tenant.policy.updated', 'tenant.policy.deleted', 'tenant.policy.attached', 'tenant.policy.detached', 'tenant.principal_authentication_policy.resolved', 'tenant.scim.setup.started', 'tenant.scim.deletion.requested', 'tenant.scim.directory.created', 'tenant.product_access_policy.updated', 'tenant.resource_share_grant.created', 'tenant.resource_share_grant.updated', 'tenant.resource_share_grant.accepted', 'tenant.resource_share_grant.declined', 'tenant.resource_share_grant.revoked', 'tenant.resource_share_grant.deleted', 'tenant.service_account.updated', 'tenant.service_account.deleted', 'tenant.service_account.token.revoked', 'tenant.billing.overage_limit.updated', 'tenant.billing.alerts.updated', 'tenant.billing.info.updated', 'tenant.usage_limit.workspace.updated', 'tenant.usage_limit.group.updated', 'tenant.usage_limit.user.updated', 'tenant.usage_limit.increase_request.updated', 'tenant.usage_limit.increase_request.resolved', 'tenant.group.created', 'tenant.group.updated', 'tenant.group.deleted', 'tenant.group.member.added', 'tenant.group.member.removed', 'tenant.migration_rollout.status.updated', 'tenant.migration_rollout.tier.updated', 'tenant.role.metadata.updated', 'tenant.custom_role.created', 'tenant.custom_role.updated', 'tenant.custom_role.deleted', 'tenant.role_assignment.created', 'tenant.role_assignment.deleted', 'tenant.resource_role_assignment.created', 'tenant.resource_role_assignment.deleted', 'tenant.resource_access.updated', 'tenant.resource_access.deleted', 'tenant.ads_account.onboarding.redemption', 'tenant.session_policy.created', 'tenant.session_policy.updated', 'tenant.session_policy.deleted', 'tenant.session_revocation.started', 'tenant.third_party_app_policy.updated', 'tenant.user.added', 'tenant.user.updated', 'tenant.user.removed', 'tenant.user.looked_up', 'tenant.user.invited', 'tenant.membership.revoked', 'tenant.api_organization_invite.upserted', 'tenant.api_organization_invite.deleted', 'tenant.chatgpt_workspace_invite.upserted', 'tenant.membership.accepted', 'tenant.membership.declined', 'tenant.workspace_invite_email_settings.updated']] | Omit = omit, limit: int | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, resource_ids: SequenceNotStr[str] | Omit = omit, tenant_only: bool | Omit = omit, **options) -> SyncConversationCursorPage[AuditLogListResponse]`.

Erlang: `openai_admin_organization_audit_logs:list(Client, Params)` / `openai_admin_organization_audit_logs:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`actor_emails`|`SequenceNotStr[str] \| Omit`|omit; `Params.actor_emails`. Exported specs give Erlang field types.|
|`actor_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.actor_ids`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`before`|`str \| Omit`|omit; `Params.before`. Exported specs give Erlang field types.|
|`effective_at`|`audit_log_list_params.EffectiveAt \| Omit`|omit; `Params.effective_at`. Exported specs give Erlang field types.|
|`event_types`|`List[Literal['api_key.created', 'api_key.updated', 'api_key.deleted', 'certificate.created', 'certificate.updated', 'certificate.deleted', 'certificates.activated', 'certificates.deactivated', 'checkpoint.permission.created', 'checkpoint.permission.deleted', 'external_key.registered', 'external_key.removed', 'external_storage.registered', 'external_storage.removed', 'group.created', 'group.updated', 'group.deleted', 'invite.sent', 'invite.accepted', 'invite.deleted', 'ip_allowlist.created', 'ip_allowlist.updated', 'ip_allowlist.deleted', 'ip_allowlist.config.activated', 'ip_allowlist.config.deactivated', 'login.succeeded', 'login.failed', 'logout.succeeded', 'logout.failed', 'organization.updated', 'project.created', 'project.updated', 'project.archived', 'project.deleted', 'rate_limit.updated', 'rate_limit.deleted', 'resource.deleted', 'tunnel.created', 'tunnel.updated', 'tunnel.deleted', 'workload_identity_provider.created', 'workload_identity_provider.updated', 'workload_identity_provider.deleted', 'workload_identity_provider_mapping.created', 'workload_identity_provider_mapping.updated', 'workload_identity_provider_mapping.deleted', 'role.created', 'role.updated', 'role.deleted', 'role.assignment.created', 'role.assignment.deleted', 'role.bound_to_resource', 'role.unbound_from_resource', 'scim.enabled', 'scim.disabled', 'service_account.created', 'service_account.updated', 'service_account.deleted', 'user.added', 'user.updated', 'user.deleted', 'tenant.metadata.updated', 'tenant.microsoft_entra_mapping.upserted', 'tenant.microsoft_entra_mapping.deleted', 'tenant.workload_identity.provider.created', 'tenant.workload_identity.provider.updated', 'tenant.workload_identity.provider.archived', 'tenant.workload_identity.mapping.created', 'tenant.workload_identity.mapping.updated', 'tenant.workload_identity.mapping.archived', 'tenant.workload_identity.binding.created', 'tenant.workload_identity.principal.provisioned', 'tenant.workload_identity.access_token.issued', 'tenant.admin_api_key.created', 'tenant.admin_api_key.updated', 'tenant.admin_api_key.deleted', 'tenant.project_api_key.created', 'tenant.trusted_access.business_verification.started', 'tenant.trusted_access.application.submitted', 'tenant.chatgpt_access_token.revoked', 'tenant.migration.completed', 'tenant.sso.migrated', 'tenant.domains.migrated', 'tenant.sso_connection.created', 'tenant.sso_connection.updated', 'tenant.sso_connection.deleted', 'tenant.sso_connection.setup.started', 'tenant.policy.created', 'tenant.policy.updated', 'tenant.policy.deleted', 'tenant.policy.attached', 'tenant.policy.detached', 'tenant.principal_authentication_policy.resolved', 'tenant.scim.setup.started', 'tenant.scim.deletion.requested', 'tenant.scim.directory.created', 'tenant.product_access_policy.updated', 'tenant.resource_share_grant.created', 'tenant.resource_share_grant.updated', 'tenant.resource_share_grant.accepted', 'tenant.resource_share_grant.declined', 'tenant.resource_share_grant.revoked', 'tenant.resource_share_grant.deleted', 'tenant.service_account.updated', 'tenant.service_account.deleted', 'tenant.service_account.token.revoked', 'tenant.billing.overage_limit.updated', 'tenant.billing.alerts.updated', 'tenant.billing.info.updated', 'tenant.usage_limit.workspace.updated', 'tenant.usage_limit.group.updated', 'tenant.usage_limit.user.updated', 'tenant.usage_limit.increase_request.updated', 'tenant.usage_limit.increase_request.resolved', 'tenant.group.created', 'tenant.group.updated', 'tenant.group.deleted', 'tenant.group.member.added', 'tenant.group.member.removed', 'tenant.migration_rollout.status.updated', 'tenant.migration_rollout.tier.updated', 'tenant.role.metadata.updated', 'tenant.custom_role.created', 'tenant.custom_role.updated', 'tenant.custom_role.deleted', 'tenant.role_assignment.created', 'tenant.role_assignment.deleted', 'tenant.resource_role_assignment.created', 'tenant.resource_role_assignment.deleted', 'tenant.resource_access.updated', 'tenant.resource_access.deleted', 'tenant.ads_account.onboarding.redemption', 'tenant.session_policy.created', 'tenant.session_policy.updated', 'tenant.session_policy.deleted', 'tenant.session_revocation.started', 'tenant.third_party_app_policy.updated', 'tenant.user.added', 'tenant.user.updated', 'tenant.user.removed', 'tenant.user.looked_up', 'tenant.user.invited', 'tenant.membership.revoked', 'tenant.api_organization_invite.upserted', 'tenant.api_organization_invite.deleted', 'tenant.chatgpt_workspace_invite.upserted', 'tenant.membership.accepted', 'tenant.membership.declined', 'tenant.workspace_invite_email_settings.updated']] \| Omit`|omit; `Params.event_types`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|
|`resource_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.resource_ids`. Exported specs give Erlang field types.|
|`tenant_only`|`bool \| Omit`|omit; `Params.tenant_only`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.audit_logs.list()
```

```erlang
{ok,Value} = openai_admin_organization_audit_logs:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/audit_logs.py#L46) · [Erlang source/spec](../src/resources/openai_admin_organization_audit_logs.erl).

### `admin.organization.certificates.activate`

Activate certificates at the organization level.. `POST /organization/certificates/activate`.

Python: `client.admin.organization.certificates.activate(*, certificate_ids: SequenceNotStr[str], **options) -> SyncPage[CertificateActivateResponse]`.

Erlang: `openai_admin_organization_certificates:activate(Client, Params)` / `openai_admin_organization_certificates:activate(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`certificate_ids`|`SequenceNotStr[str]`|required; `Params.certificate_ids`. Exported specs give Erlang field types.|

Default result/cast: `page (single)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.certificates.activate(certificate_ids=['cert_abc'])
```

```erlang
{ok,Value} = openai_admin_organization_certificates:activate(Client, #{<<"certificate_ids">> => [<<"cert_abc">>]}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/certificates.py#L288) · [Erlang source/spec](../src/resources/openai_admin_organization_certificates.erl).

### `admin.organization.certificates.create`

Upload a certificate to the organization.. `POST /organization/certificates`.

Python: `client.admin.organization.certificates.create(*, certificate: str, name: str | Omit = omit, **options) -> Certificate`.

Erlang: `openai_admin_organization_certificates:create(Client, Params)` / `openai_admin_organization_certificates:create(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`certificate`|`str`|required; `Params.certificate`. Exported specs give Erlang field types.|
|`name`|`str \| Omit`|omit; `Params.name`. Exported specs give Erlang field types.|

Default result/cast: `admin_certificates_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.certificates.create(certificate='certificate')
```

```erlang
{ok,Value} = openai_admin_organization_certificates:create(Client, #{<<"certificate">> => <<"certificate">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/certificates.py#L55) · [Erlang source/spec](../src/resources/openai_admin_organization_certificates.erl).

### `admin.organization.certificates.deactivate`

Deactivate certificates at the organization level.. `POST /organization/certificates/deactivate`.

Python: `client.admin.organization.certificates.deactivate(*, certificate_ids: SequenceNotStr[str], **options) -> SyncPage[CertificateDeactivateResponse]`.

Erlang: `openai_admin_organization_certificates:deactivate(Client, Params)` / `openai_admin_organization_certificates:deactivate(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`certificate_ids`|`SequenceNotStr[str]`|required; `Params.certificate_ids`. Exported specs give Erlang field types.|

Default result/cast: `page (single)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.certificates.deactivate(certificate_ids=['cert_abc'])
```

```erlang
{ok,Value} = openai_admin_organization_certificates:deactivate(Client, #{<<"certificate_ids">> => [<<"cert_abc">>]}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/certificates.py#L330) · [Erlang source/spec](../src/resources/openai_admin_organization_certificates.erl).

### `admin.organization.certificates.delete`

Delete a certificate from the organization.. `DELETE /organization/certificates/{certificate_id}`.

Python: `client.admin.organization.certificates.delete(certificate_id: str, **options) -> CertificateDeleteResponse`.

Erlang: `openai_admin_organization_certificates:delete(Client, ID)` / `openai_admin_organization_certificates:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`certificate_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_certificates_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.certificates.delete(certificate_id='certificate_id')
```

```erlang
{ok,Value} = openai_admin_organization_certificates:delete(Client, <<"certificate_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/certificates.py#L249) · [Erlang source/spec](../src/resources/openai_admin_organization_certificates.erl).

### `admin.organization.certificates.list`

List uploaded certificates for this organization.. `GET /organization/certificates`.

Python: `client.admin.organization.certificates.list(*, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncConversationCursorPage[CertificateListResponse]`.

Erlang: `openai_admin_organization_certificates:list(Client, Params)` / `openai_admin_organization_certificates:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.certificates.list()
```

```erlang
{ok,Value} = openai_admin_organization_certificates:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/certificates.py#L192) · [Erlang source/spec](../src/resources/openai_admin_organization_certificates.erl).

### `admin.organization.certificates.retrieve`

Get a certificate that has been uploaded to the organization.. `GET /organization/certificates/{certificate_id}`.

Python: `client.admin.organization.certificates.retrieve(certificate_id: str, *, include: List[Literal['content']] | Omit = omit, **options) -> Certificate`.

Erlang: `openai_admin_organization_certificates:retrieve(Client, ID, Params)` / `openai_admin_organization_certificates:retrieve(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`certificate_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`include`|`List[Literal['content']] \| Omit`|omit; `Params.include`. Exported specs give Erlang field types.|

Default result/cast: `admin_certificates_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.certificates.retrieve(certificate_id='certificate_id')
```

```erlang
{ok,Value} = openai_admin_organization_certificates:retrieve(Client, <<"certificate_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/certificates.py#L106) · [Erlang source/spec](../src/resources/openai_admin_organization_certificates.erl).

### `admin.organization.certificates.update`

Modify a certificate.. `POST /organization/certificates/{certificate_id}`.

Python: `client.admin.organization.certificates.update(certificate_id: str, *, name: str | Omit = omit, **options) -> Certificate`.

Erlang: `openai_admin_organization_certificates:update(Client, ID, Params)` / `openai_admin_organization_certificates:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`certificate_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`name`|`str \| Omit`|omit; `Params.name`. Exported specs give Erlang field types.|

Default result/cast: `admin_certificates_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.certificates.update(certificate_id='certificate_id')
```

```erlang
{ok,Value} = openai_admin_organization_certificates:update(Client, <<"certificate_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/certificates.py#L150) · [Erlang source/spec](../src/resources/openai_admin_organization_certificates.erl).

### `admin.organization.data_retention.retrieve`

Retrieves organization data retention controls.. `GET /organization/data_retention`.

Python: `client.admin.organization.data_retention.retrieve(**options) -> OrganizationDataRetention`.

Erlang: `openai_admin_organization_data_retention:retrieve(Client)` / `openai_admin_organization_data_retention:retrieve(Client, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|none|—|Shared Options only.|

Default result/cast: `admin_data_retention_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.data_retention.retrieve()
```

```erlang
{ok,Value} = openai_admin_organization_data_retention:retrieve(Client).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/data_retention.py#L42) · [Erlang source/spec](../src/resources/openai_admin_organization_data_retention.erl).

### `admin.organization.data_retention.update`

Updates organization data retention controls.. `POST /organization/data_retention`.

Python: `client.admin.organization.data_retention.update(*, retention_type: Literal['zero_data_retention', 'modified_abuse_monitoring', 'enhanced_zero_data_retention', 'enhanced_modified_abuse_monitoring'], **options) -> OrganizationDataRetention`.

Erlang: `openai_admin_organization_data_retention:update(Client, Params)` / `openai_admin_organization_data_retention:update(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`retention_type`|`Literal['zero_data_retention', 'modified_abuse_monitoring', 'enhanced_zero_data_retention', 'enhanced_modified_abuse_monitoring']`|required; `Params.retention_type`. Exported specs give Erlang field types.|

Default result/cast: `admin_data_retention_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.data_retention.update(retention_type='zero_data_retention')
```

```erlang
{ok,Value} = openai_admin_organization_data_retention:update(Client, #{<<"retention_type">> => <<"zero_data_retention">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/data_retention.py#L65) · [Erlang source/spec](../src/resources/openai_admin_organization_data_retention.erl).

### `admin.organization.external_keys.create`

. `POST /organization/external_keys`.

Python: `client.admin.organization.external_keys.create(*, external_id: str | Omit = omit, kms_arn: str | Omit = omit, name: str, role_arn: str | Omit = omit, type: Literal['aws'] | Literal['gcp'] | Literal['azure'] | Literal['oci'], purpose: Union[Literal['ekm'], Literal['psp_decryption']] | Omit = omit, audience: str | Omit = omit, kms_key_location: str | Omit = omit, kms_key_name: str | Omit = omit, kms_key_ring_name: str | Omit = omit, kms_project_id: str | Omit = omit, workload_identity_pool_id: str | Omit = omit, workload_identity_project_number: str | Omit = omit, workload_identity_provider_id: str | Omit = omit, kms_key_version: str | Omit = omit, key_name: str | Omit = omit, tenant_id: str | Omit = omit, vault_uri: str | Omit = omit, key_version: str | Omit = omit, key_ocid: str | Omit = omit, region: str | Omit = omit, vault_ocid: str | Omit = omit, key_version_ocid: str | Omit = omit, **options) -> ExternalKey`.

Erlang: `openai_admin_organization_external_keys:create(Client, Params)` / `openai_admin_organization_external_keys:create(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`external_id`|`str \| Omit`|omit; `Params.external_id`. Exported specs give Erlang field types.|
|`kms_arn`|`str \| Omit`|omit; `Params.kms_arn`. Exported specs give Erlang field types.|
|`name`|`str`|required; `Params.name`. Exported specs give Erlang field types.|
|`role_arn`|`str \| Omit`|omit; `Params.role_arn`. Exported specs give Erlang field types.|
|`type`|`Literal['aws'] \| Literal['gcp'] \| Literal['azure'] \| Literal['oci']`|required; `Params.type`. Exported specs give Erlang field types.|
|`purpose`|`Union[Literal['ekm'], Literal['psp_decryption']] \| Omit`|omit; `Params.purpose`. Exported specs give Erlang field types.|
|`audience`|`str \| Omit`|omit; `Params.audience`. Exported specs give Erlang field types.|
|`kms_key_location`|`str \| Omit`|omit; `Params.kms_key_location`. Exported specs give Erlang field types.|
|`kms_key_name`|`str \| Omit`|omit; `Params.kms_key_name`. Exported specs give Erlang field types.|
|`kms_key_ring_name`|`str \| Omit`|omit; `Params.kms_key_ring_name`. Exported specs give Erlang field types.|
|`kms_project_id`|`str \| Omit`|omit; `Params.kms_project_id`. Exported specs give Erlang field types.|
|`workload_identity_pool_id`|`str \| Omit`|omit; `Params.workload_identity_pool_id`. Exported specs give Erlang field types.|
|`workload_identity_project_number`|`str \| Omit`|omit; `Params.workload_identity_project_number`. Exported specs give Erlang field types.|
|`workload_identity_provider_id`|`str \| Omit`|omit; `Params.workload_identity_provider_id`. Exported specs give Erlang field types.|
|`kms_key_version`|`str \| Omit`|omit; `Params.kms_key_version`. Exported specs give Erlang field types.|
|`key_name`|`str \| Omit`|omit; `Params.key_name`. Exported specs give Erlang field types.|
|`tenant_id`|`str \| Omit`|omit; `Params.tenant_id`. Exported specs give Erlang field types.|
|`vault_uri`|`str \| Omit`|omit; `Params.vault_uri`. Exported specs give Erlang field types.|
|`key_version`|`str \| Omit`|omit; `Params.key_version`. Exported specs give Erlang field types.|
|`key_ocid`|`str \| Omit`|omit; `Params.key_ocid`. Exported specs give Erlang field types.|
|`region`|`str \| Omit`|omit; `Params.region`. Exported specs give Erlang field types.|
|`vault_ocid`|`str \| Omit`|omit; `Params.vault_ocid`. Exported specs give Erlang field types.|
|`key_version_ocid`|`str \| Omit`|omit; `Params.key_version_ocid`. Exported specs give Erlang field types.|

Default result/cast: `admin_external_keys_create`. Admin-only; no implicit remote workflow. Alternative required groups: external_id + kms_arn + name + role_arn + type; audience + kms_key_location + kms_key_name + kms_key_ring_name + kms_project_id + name + type + workload_identity_pool_id + workload_identity_project_number + workload_identity_provider_id; key_name + name + tenant_id + type + vault_uri; key_ocid + name + region + type + vault_ocid. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.external_keys.create(external_id='external_id', kms_arn='kms_arn', name='name', role_arn='arn:aws:iam::123456789012:role/example-role', type='aws')
```

```erlang
{ok,Value} = openai_admin_organization_external_keys:create(Client, #{<<"external_id">> => <<"external_id">>, <<"kms_arn">> => <<"kms_arn">>, <<"name">> => <<"name">>, <<"role_arn">> => <<"arn:aws:iam::123456789012:role/example-role">>, <<"type">> => <<"aws">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/external_keys.py#L249) · [Erlang source/spec](../src/resources/openai_admin_organization_external_keys.erl).

### `admin.organization.external_keys.delete`

Delete an external key config for the user's organization. `DELETE /organization/external_keys/{external_key_id}`.

Python: `client.admin.organization.external_keys.delete(external_key_id: str, **options) -> ExternalKey`.

Erlang: `openai_admin_organization_external_keys:delete(Client, ID)` / `openai_admin_organization_external_keys:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`external_key_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_external_keys_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.external_keys.delete(external_key_id='external_key_id')
```

```erlang
{ok,Value} = openai_admin_organization_external_keys:delete(Client, <<"external_key_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/external_keys.py#L409) · [Erlang source/spec](../src/resources/openai_admin_organization_external_keys.erl).

### `admin.organization.external_keys.list`

List the external key configs registered on the user's organization. `GET /organization/external_keys`.

Python: `client.admin.organization.external_keys.list(*, after: Optional[str] | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, purpose: Literal['ekm', 'psp_decryption'] | Omit = omit, **options) -> SyncCursorPage[ExternalKey]`.

Erlang: `openai_admin_organization_external_keys:list(Client, Params)` / `openai_admin_organization_external_keys:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`Optional[str] \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|
|`purpose`|`Literal['ekm', 'psp_decryption'] \| Omit`|omit; `Params.purpose`. Exported specs give Erlang field types.|

Default result/cast: `page (cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.external_keys.list()
```

```erlang
{ok,Value} = openai_admin_organization_external_keys:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/external_keys.py#L359) · [Erlang source/spec](../src/resources/openai_admin_organization_external_keys.erl).

### `admin.organization.external_keys.retrieve`

Retrieve a stored external key registration for the user's organization.. `GET /organization/external_keys/{external_key_id}`.

Python: `client.admin.organization.external_keys.retrieve(external_key_id: str, **options) -> ExternalKey`.

Erlang: `openai_admin_organization_external_keys:retrieve(Client, ID)` / `openai_admin_organization_external_keys:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`external_key_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_external_keys_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.external_keys.retrieve(external_key_id='external_key_id')
```

```erlang
{ok,Value} = openai_admin_organization_external_keys:retrieve(Client, <<"external_key_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/external_keys.py#L322) · [Erlang source/spec](../src/resources/openai_admin_organization_external_keys.erl).

### `admin.organization.external_keys.validate`

Validate an external key config for the user's organization. `POST /organization/external_keys/{external_key_id}/validate`.

Python: `client.admin.organization.external_keys.validate(external_key_id: str, **options) -> ExternalKeyValidateResponse`.

Erlang: `openai_admin_organization_external_keys:validate(Client, ID)` / `openai_admin_organization_external_keys:validate(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`external_key_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_external_keys_validate`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.external_keys.validate(external_key_id='external_key_id')
```

```erlang
{ok,Value} = openai_admin_organization_external_keys:validate(Client, <<"external_key_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/external_keys.py#L446) · [Erlang source/spec](../src/resources/openai_admin_organization_external_keys.erl).

### `admin.organization.external_storage.create`

Register one customer-managed external storage configuration.. `POST /organization/external_storage`.

Python: `client.admin.organization.external_storage.create(*, project_id: str, provider: external_storage_create_params.Provider, **options) -> ExternalStorageConfiguration`.

Erlang: `openai_admin_organization_external_storage:create(Client, Params)` / `openai_admin_organization_external_storage:create(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `Params.project_id`. Exported specs give Erlang field types.|
|`provider`|`external_storage_create_params.Provider`|required; `Params.provider`. Exported specs give Erlang field types.|

Default result/cast: `admin_external_storage_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.external_storage.create(project_id='proj_123', provider={'bucket': 'bucket', 'role_arn': 'role_arn', 'type': 'aws'})
```

```erlang
{ok,Value} = openai_admin_organization_external_storage:create(Client, #{<<"project_id">> => <<"proj_123">>, <<"provider">> => #{<<"bucket">> => <<"bucket">>, <<"role_arn">> => <<"role_arn">>, <<"type">> => <<"aws">>}}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/external_storage.py#L48) · [Erlang source/spec](../src/resources/openai_admin_organization_external_storage.erl).

### `admin.organization.external_storage.delete`

Disconnect a customer-managed external storage configuration.. `DELETE /organization/external_storage/{external_storage_id}`.

Python: `client.admin.organization.external_storage.delete(external_storage_id: str, **options) -> ExternalStorageDeleted`.

Erlang: `openai_admin_organization_external_storage:delete(Client, ID)` / `openai_admin_organization_external_storage:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`external_storage_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_external_storage_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.external_storage.delete(external_storage_id='extstorage_123')
```

```erlang
{ok,Value} = openai_admin_organization_external_storage:delete(Client, <<"extstorage_123">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/external_storage.py#L182) · [Erlang source/spec](../src/resources/openai_admin_organization_external_storage.erl).

### `admin.organization.external_storage.list`

List the organization's customer-managed external storage configurations.. `GET /organization/external_storage`.

Python: `client.admin.organization.external_storage.list(*, after: Optional[str] | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, project_id: Optional[str] | Omit = omit, **options) -> SyncCursorPage[ExternalStorageConfiguration]`.

Erlang: `openai_admin_organization_external_storage:list(Client, Params)` / `openai_admin_organization_external_storage:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`Optional[str] \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|
|`project_id`|`Optional[str] \| Omit`|omit; `Params.project_id`. Exported specs give Erlang field types.|

Default result/cast: `page (cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.external_storage.list()
```

```erlang
{ok,Value} = openai_admin_organization_external_storage:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/external_storage.py#L132) · [Erlang source/spec](../src/resources/openai_admin_organization_external_storage.erl).

### `admin.organization.external_storage.retrieve`

Get one customer-managed external storage configuration.. `GET /organization/external_storage/{external_storage_id}`.

Python: `client.admin.organization.external_storage.retrieve(external_storage_id: str, **options) -> ExternalStorageConfiguration`.

Erlang: `openai_admin_organization_external_storage:retrieve(Client, ID)` / `openai_admin_organization_external_storage:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`external_storage_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_external_storage_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.external_storage.retrieve(external_storage_id='extstorage_123')
```

```erlang
{ok,Value} = openai_admin_organization_external_storage:retrieve(Client, <<"extstorage_123">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/external_storage.py#L91) · [Erlang source/spec](../src/resources/openai_admin_organization_external_storage.erl).

### `admin.organization.external_storage.validate`

Validate one customer-managed external storage configuration.. `POST /organization/external_storage/{external_storage_id}/validate`.

Python: `client.admin.organization.external_storage.validate(external_storage_id: str, **options) -> ExternalStorageConfiguration`.

Erlang: `openai_admin_organization_external_storage:validate(Client, ID)` / `openai_admin_organization_external_storage:validate(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`external_storage_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_external_storage_validate`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.external_storage.validate(external_storage_id='extstorage_123')
```

```erlang
{ok,Value} = openai_admin_organization_external_storage:validate(Client, <<"extstorage_123">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/external_storage.py#L227) · [Erlang source/spec](../src/resources/openai_admin_organization_external_storage.erl).

### `admin.organization.groups.create`

Creates a new group in the organization.. `POST /organization/groups`.

Python: `client.admin.organization.groups.create(*, name: str, **options) -> Group`.

Erlang: `openai_admin_organization_groups:create(Client, Params)` / `openai_admin_organization_groups:create(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`name`|`str`|required; `Params.name`. Exported specs give Erlang field types.|

Default result/cast: `admin_groups_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.create(name='x')
```

```erlang
{ok,Value} = openai_admin_organization_groups:create(Client, #{<<"name">> => <<"x">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/groups.py#L69) · [Erlang source/spec](../src/resources/openai_admin_organization_groups.erl).

### `admin.organization.groups.delete`

Deletes a group from the organization.. `DELETE /organization/groups/{group_id}`.

Python: `client.admin.organization.groups.delete(group_id: str, **options) -> GroupDeleteResponse`.

Erlang: `openai_admin_organization_groups:delete(Client, ID)` / `openai_admin_organization_groups:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_groups_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.delete(group_id='group_id')
```

```erlang
{ok,Value} = openai_admin_organization_groups:delete(Client, <<"group_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/groups.py#L241) · [Erlang source/spec](../src/resources/openai_admin_organization_groups.erl).

### `admin.organization.groups.list`

Lists all groups in the organization.. `GET /organization/groups`.

Python: `client.admin.organization.groups.list(*, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncNextCursorPage[Group]`.

Erlang: `openai_admin_organization_groups:list(Client, Params)` / `openai_admin_organization_groups:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (next_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.list()
```

```erlang
{ok,Value} = openai_admin_organization_groups:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/groups.py#L185) · [Erlang source/spec](../src/resources/openai_admin_organization_groups.erl).

### `admin.organization.groups.retrieve`

Retrieves a group.. `GET /organization/groups/{group_id}`.

Python: `client.admin.organization.groups.retrieve(group_id: str, **options) -> Group`.

Erlang: `openai_admin_organization_groups:retrieve(Client, ID)` / `openai_admin_organization_groups:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_groups_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.retrieve(group_id='group_id')
```

```erlang
{ok,Value} = openai_admin_organization_groups:retrieve(Client, <<"group_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/groups.py#L107) · [Erlang source/spec](../src/resources/openai_admin_organization_groups.erl).

### `admin.organization.groups.update`

Updates a group's information.. `POST /organization/groups/{group_id}`.

Python: `client.admin.organization.groups.update(group_id: str, *, name: str, **options) -> GroupUpdateResponse`.

Erlang: `openai_admin_organization_groups:update(Client, ID, Params)` / `openai_admin_organization_groups:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`name`|`str`|required; `Params.name`. Exported specs give Erlang field types.|

Default result/cast: `admin_groups_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.update(group_id='group_id', name='x')
```

```erlang
{ok,Value} = openai_admin_organization_groups:update(Client, <<"group_id">>, #{<<"name">> => <<"x">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/groups.py#L144) · [Erlang source/spec](../src/resources/openai_admin_organization_groups.erl).

### `admin.organization.groups.roles.create`

Assigns an organization role to a group within the organization.. `POST /organization/groups/{group_id}/roles`.

Python: `client.admin.organization.groups.roles.create(group_id: str, *, role_id: str, **options) -> RoleCreateResponse`.

Erlang: `openai_admin_organization_groups_roles:create(Client, ID, Params)` / `openai_admin_organization_groups_roles:create(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`role_id`|`str`|required; `Params.role_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_groups_roles_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.roles.create(group_id='group_id', role_id='role_id')
```

```erlang
{ok,Value} = openai_admin_organization_groups_roles:create(Client, <<"group_id">>, #{<<"role_id">> => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/roles.py#L46) · [Erlang source/spec](../src/resources/openai_admin_organization_groups_roles.erl).

### `admin.organization.groups.roles.delete`

Unassigns an organization role from a group within the organization.. `DELETE /organization/groups/{group_id}/roles/{role_id}`.

Python: `client.admin.organization.groups.roles.delete(role_id: str, *, group_id: str, **options) -> RoleDeleteResponse`.

Erlang: `openai_admin_organization_groups_roles:delete(Client, IDs)` / `openai_admin_organization_groups_roles:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`group_id`|`str`|required; `IDs.group_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_groups_roles_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.roles.delete(role_id='role_id', group_id='group_id')
```

```erlang
{ok,Value} = openai_admin_organization_groups_roles:delete(Client, #{group_id => <<"group_id">>, role_id => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/roles.py#L183) · [Erlang source/spec](../src/resources/openai_admin_organization_groups_roles.erl).

### `admin.organization.groups.roles.list`

Lists the organization roles assigned to a group within the organization.. `GET /organization/groups/{group_id}/roles`.

Python: `client.admin.organization.groups.roles.list(group_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncNextCursorPage[RoleListResponse]`.

Erlang: `openai_admin_organization_groups_roles:list(Client, ID, Params)` / `openai_admin_organization_groups_roles:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (next_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.roles.list(group_id='group_id')
```

```erlang
{ok,Value} = openai_admin_organization_groups_roles:list(Client, <<"group_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/roles.py#L127) · [Erlang source/spec](../src/resources/openai_admin_organization_groups_roles.erl).

### `admin.organization.groups.roles.retrieve`

Retrieves an organization role assigned to a group.. `GET /organization/groups/{group_id}/roles/{role_id}`.

Python: `client.admin.organization.groups.roles.retrieve(role_id: str, *, group_id: str, **options) -> RoleRetrieveResponse`.

Erlang: `openai_admin_organization_groups_roles:retrieve(Client, IDs)` / `openai_admin_organization_groups_roles:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`group_id`|`str`|required; `IDs.group_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_groups_roles_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.roles.retrieve(role_id='role_id', group_id='group_id')
```

```erlang
{ok,Value} = openai_admin_organization_groups_roles:retrieve(Client, #{group_id => <<"group_id">>, role_id => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/roles.py#L87) · [Erlang source/spec](../src/resources/openai_admin_organization_groups_roles.erl).

### `admin.organization.groups.users.create`

Adds a user to a group.. `POST /organization/groups/{group_id}/users`.

Python: `client.admin.organization.groups.users.create(group_id: str, *, user_id: str, **options) -> UserCreateResponse`.

Erlang: `openai_admin_organization_groups_users:create(Client, ID, Params)` / `openai_admin_organization_groups_users:create(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`user_id`|`str`|required; `Params.user_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_groups_users_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.users.create(group_id='group_id', user_id='user_id')
```

```erlang
{ok,Value} = openai_admin_organization_groups_users:create(Client, <<"group_id">>, #{<<"user_id">> => <<"user_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/users.py#L46) · [Erlang source/spec](../src/resources/openai_admin_organization_groups_users.erl).

### `admin.organization.groups.users.delete`

Removes a user from a group.. `DELETE /organization/groups/{group_id}/users/{user_id}`.

Python: `client.admin.organization.groups.users.delete(user_id: str, *, group_id: str, **options) -> UserDeleteResponse`.

Erlang: `openai_admin_organization_groups_users:delete(Client, IDs)` / `openai_admin_organization_groups_users:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|
|`group_id`|`str`|required; `IDs.group_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_groups_users_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.users.delete(user_id='user_id', group_id='group_id')
```

```erlang
{ok,Value} = openai_admin_organization_groups_users:delete(Client, #{group_id => <<"group_id">>, user_id => <<"user_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/users.py#L184) · [Erlang source/spec](../src/resources/openai_admin_organization_groups_users.erl).

### `admin.organization.groups.users.list`

Lists the users assigned to a group.. `GET /organization/groups/{group_id}/users`.

Python: `client.admin.organization.groups.users.list(group_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncNextCursorPage[OrganizationGroupUser]`.

Erlang: `openai_admin_organization_groups_users:list(Client, ID, Params)` / `openai_admin_organization_groups_users:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (next_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.users.list(group_id='group_id')
```

```erlang
{ok,Value} = openai_admin_organization_groups_users:list(Client, <<"group_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/users.py#L127) · [Erlang source/spec](../src/resources/openai_admin_organization_groups_users.erl).

### `admin.organization.groups.users.retrieve`

Retrieves a user in a group.. `GET /organization/groups/{group_id}/users/{user_id}`.

Python: `client.admin.organization.groups.users.retrieve(user_id: str, *, group_id: str, **options) -> UserRetrieveResponse`.

Erlang: `openai_admin_organization_groups_users:retrieve(Client, IDs)` / `openai_admin_organization_groups_users:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|
|`group_id`|`str`|required; `IDs.group_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_groups_users_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.groups.users.retrieve(user_id='user_id', group_id='group_id')
```

```erlang
{ok,Value} = openai_admin_organization_groups_users:retrieve(Client, #{group_id => <<"group_id">>, user_id => <<"user_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/groups/users.py#L87) · [Erlang source/spec](../src/resources/openai_admin_organization_groups_users.erl).

### `admin.organization.invites.create`

Create an invite for a user to the organization.. `POST /organization/invites`.

Python: `client.admin.organization.invites.create(*, email: str, role: Literal['reader', 'owner'], projects: Iterable[invite_create_params.Project] | Omit = omit, **options) -> Invite`.

Erlang: `openai_admin_organization_invites:create(Client, Params)` / `openai_admin_organization_invites:create(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`email`|`str`|required; `Params.email`. Exported specs give Erlang field types.|
|`role`|`Literal['reader', 'owner']`|required; `Params.role`. Exported specs give Erlang field types.|
|`projects`|`Iterable[invite_create_params.Project] \| Omit`|omit; `Params.projects`. Exported specs give Erlang field types.|

Default result/cast: `admin_invites_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.invites.create(email='email', role='reader')
```

```erlang
{ok,Value} = openai_admin_organization_invites:create(Client, #{<<"email">> => <<"email">>, <<"role">> => <<"reader">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/invites.py#L45) · [Erlang source/spec](../src/resources/openai_admin_organization_invites.erl).

### `admin.organization.invites.delete`

Delete an invite.. `DELETE /organization/invites/{invite_id}`.

Python: `client.admin.organization.invites.delete(invite_id: str, **options) -> InviteDeleteResponse`.

Erlang: `openai_admin_organization_invites:delete(Client, ID)` / `openai_admin_organization_invites:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`invite_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_invites_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.invites.delete(invite_id='invite_id')
```

```erlang
{ok,Value} = openai_admin_organization_invites:delete(Client, <<"invite_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/invites.py#L190) · [Erlang source/spec](../src/resources/openai_admin_organization_invites.erl).

### `admin.organization.invites.list`

Returns a list of invites in the organization.. `GET /organization/invites`.

Python: `client.admin.organization.invites.list(*, after: str | Omit = omit, limit: int | Omit = omit, **options) -> SyncConversationCursorPage[Invite]`.

Erlang: `openai_admin_organization_invites:list(Client, Params)` / `openai_admin_organization_invites:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.invites.list()
```

```erlang
{ok,Value} = openai_admin_organization_invites:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/invites.py#L138) · [Erlang source/spec](../src/resources/openai_admin_organization_invites.erl).

### `admin.organization.invites.retrieve`

Retrieves an invite.. `GET /organization/invites/{invite_id}`.

Python: `client.admin.organization.invites.retrieve(invite_id: str, **options) -> Invite`.

Erlang: `openai_admin_organization_invites:retrieve(Client, ID)` / `openai_admin_organization_invites:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`invite_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_invites_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.invites.retrieve(invite_id='invite_id')
```

```erlang
{ok,Value} = openai_admin_organization_invites:retrieve(Client, <<"invite_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/invites.py#L101) · [Erlang source/spec](../src/resources/openai_admin_organization_invites.erl).

### `admin.organization.projects.archive`

Archives a project in the organization.. `POST /organization/projects/{project_id}/archive`.

Python: `client.admin.organization.projects.archive(project_id: str, **options) -> Project`.

Erlang: `openai_admin_organization_projects:archive(Client, ID)` / `openai_admin_organization_projects:archive(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_archive`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.archive(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects:archive(Client, <<"project_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/projects.py#L420) · [Erlang source/spec](../src/resources/openai_admin_organization_projects.erl).

### `admin.organization.projects.create`

Create a new project in the organization.. `POST /organization/projects`.

Python: `client.admin.organization.projects.create(*, name: str, external_key_id: Optional[str] | Omit = omit, geography: Optional[str] | Omit = omit, residency: Optional[ProjectResidency] | Omit = omit, **options) -> Project`.

Erlang: `openai_admin_organization_projects:create(Client, Params)` / `openai_admin_organization_projects:create(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`name`|`str`|required; `Params.name`. Exported specs give Erlang field types.|
|`external_key_id`|`Optional[str] \| Omit`|omit; `Params.external_key_id`. Exported specs give Erlang field types.|
|`geography`|`Optional[str] \| Omit`|omit; `Params.geography`. Exported specs give Erlang field types.|
|`residency`|`Optional[ProjectResidency] \| Omit`|omit; `Params.residency`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.create(name='name')
```

```erlang
{ok,Value} = openai_admin_organization_projects:create(Client, #{<<"name">> => <<"name">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/projects.py#L205) · [Erlang source/spec](../src/resources/openai_admin_organization_projects.erl).

### `admin.organization.projects.list`

Returns a list of projects.. `GET /organization/projects`.

Python: `client.admin.organization.projects.list(*, after: str | Omit = omit, include_archived: bool | Omit = omit, limit: int | Omit = omit, **options) -> SyncConversationCursorPage[Project]`.

Erlang: `openai_admin_organization_projects:list(Client, Params)` / `openai_admin_organization_projects:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`include_archived`|`bool \| Omit`|omit; `Params.include_archived`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.list()
```

```erlang
{ok,Value} = openai_admin_organization_projects:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/projects.py#L362) · [Erlang source/spec](../src/resources/openai_admin_organization_projects.erl).

### `admin.organization.projects.retrieve`

Retrieves a project.. `GET /organization/projects/{project_id}`.

Python: `client.admin.organization.projects.retrieve(project_id: str, **options) -> Project`.

Erlang: `openai_admin_organization_projects:retrieve(Client, ID)` / `openai_admin_organization_projects:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.retrieve(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects:retrieve(Client, <<"project_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/projects.py#L270) · [Erlang source/spec](../src/resources/openai_admin_organization_projects.erl).

### `admin.organization.projects.update`

Modifies a project in the organization.. `POST /organization/projects/{project_id}`.

Python: `client.admin.organization.projects.update(project_id: str, *, external_key_id: Optional[str] | Omit = omit, geography: Optional[str] | Omit = omit, name: Optional[str] | Omit = omit, **options) -> Project`.

Erlang: `openai_admin_organization_projects:update(Client, ID, Params)` / `openai_admin_organization_projects:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`external_key_id`|`Optional[str] \| Omit`|omit; `Params.external_key_id`. Exported specs give Erlang field types.|
|`geography`|`Optional[str] \| Omit`|omit; `Params.geography`. Exported specs give Erlang field types.|
|`name`|`Optional[str] \| Omit`|omit; `Params.name`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.update(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects:update(Client, <<"project_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/projects.py#L307) · [Erlang source/spec](../src/resources/openai_admin_organization_projects.erl).

### `admin.organization.projects.api_keys.delete`

Deletes an API key from the project, including keys owned by service accounts.. `DELETE /organization/projects/{project_id}/api_keys/{api_key_id}`.

Python: `client.admin.organization.projects.api_keys.delete(api_key_id: str, *, project_id: str, **options) -> APIKeyDeleteResponse`.

Erlang: `openai_admin_organization_projects_api_keys:delete(Client, IDs)` / `openai_admin_organization_projects_api_keys:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`api_key_id`|`str`|required; `IDs.api_key_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_api_keys_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.api_keys.delete(api_key_id='api_key_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_api_keys:delete(Client, #{project_id => <<"project_id">>, api_key_id => <<"api_key_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/api_keys.py#L232) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_api_keys.erl).

### `admin.organization.projects.api_keys.list`

Returns a list of API keys in the project.. `GET /organization/projects/{project_id}/api_keys`.

Python: `client.admin.organization.projects.api_keys.list(project_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, owner_project_access: Literal['active', 'inactive', 'any'] | Omit = omit, **options) -> SyncConversationCursorPage[ProjectAPIKey]`.

Erlang: `openai_admin_organization_projects_api_keys:list(Client, ID, Params)` / `openai_admin_organization_projects_api_keys:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`owner_project_access`|`Literal['active', 'inactive', 'any'] \| Omit`|omit; `Params.owner_project_access`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.api_keys.list(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_api_keys:list(Client, <<"project_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/api_keys.py#L169) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_api_keys.erl).

### `admin.organization.projects.api_keys.retrieve`

Retrieves an API key in the project.. `GET /organization/projects/{project_id}/api_keys/{api_key_id}`.

Python: `client.admin.organization.projects.api_keys.retrieve(api_key_id: str, *, project_id: str, **options) -> ProjectAPIKey`.

Erlang: `openai_admin_organization_projects_api_keys:retrieve(Client, IDs)` / `openai_admin_organization_projects_api_keys:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`api_key_id`|`str`|required; `IDs.api_key_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_api_keys_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.api_keys.retrieve(api_key_id='api_key_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_api_keys:retrieve(Client, #{project_id => <<"project_id">>, api_key_id => <<"api_key_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/api_keys.py#L44) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_api_keys.erl).

### `admin.organization.projects.api_keys.update`

Updates the scopes and/or expiration of an existing API key in the project,. `POST /organization/projects/{project_id}/api_keys/{api_key_id}`.

Python: `client.admin.organization.projects.api_keys.update(api_key_id: str, *, project_id: str, expires_in_seconds: int | Omit = omit, scopes: SequenceNotStr[str] | Omit = omit, **options) -> ProjectAPIKey`.

Erlang: `openai_admin_organization_projects_api_keys:update(Client, IDs, Params)` / `openai_admin_organization_projects_api_keys:update(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`api_key_id`|`str`|required; `IDs.api_key_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`expires_in_seconds`|`int \| Omit`|omit; `Params.expires_in_seconds`. Exported specs give Erlang field types.|
|`scopes`|`SequenceNotStr[str] \| Omit`|omit; `Params.scopes`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_api_keys_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.api_keys.update(api_key_id='api_key_id', project_id='project_id', scopes=['api.all.read'])
```

```erlang
{ok,Value} = openai_admin_organization_projects_api_keys:update(Client, #{project_id => <<"project_id">>, api_key_id => <<"api_key_id">>}, #{<<"scopes">> => [<<"api.all.read">>]}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/api_keys.py#L88) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_api_keys.erl).

### `admin.organization.projects.certificates.activate`

Activate certificates at the project level.. `POST /organization/projects/{project_id}/certificates/activate`.

Python: `client.admin.organization.projects.certificates.activate(project_id: str, *, certificate_ids: SequenceNotStr[str], **options) -> SyncPage[CertificateActivateResponse]`.

Erlang: `openai_admin_organization_projects_certificates:activate(Client, ID, Params)` / `openai_admin_organization_projects_certificates:activate(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`certificate_ids`|`SequenceNotStr[str]`|required; `Params.certificate_ids`. Exported specs give Erlang field types.|

Default result/cast: `page (single)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.certificates.activate(project_id='project_id', certificate_ids=['cert_abc'])
```

```erlang
{ok,Value} = openai_admin_organization_projects_certificates:activate(Client, <<"project_id">>, #{<<"certificate_ids">> => [<<"cert_abc">>]}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/certificates.py#L109) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_certificates.erl).

### `admin.organization.projects.certificates.deactivate`

Deactivate certificates at the project level.. `POST /organization/projects/{project_id}/certificates/deactivate`.

Python: `client.admin.organization.projects.certificates.deactivate(project_id: str, *, certificate_ids: SequenceNotStr[str], **options) -> SyncPage[CertificateDeactivateResponse]`.

Erlang: `openai_admin_organization_projects_certificates:deactivate(Client, ID, Params)` / `openai_admin_organization_projects_certificates:deactivate(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`certificate_ids`|`SequenceNotStr[str]`|required; `Params.certificate_ids`. Exported specs give Erlang field types.|

Default result/cast: `page (single)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.certificates.deactivate(project_id='project_id', certificate_ids=['cert_abc'])
```

```erlang
{ok,Value} = openai_admin_organization_projects_certificates:deactivate(Client, <<"project_id">>, #{<<"certificate_ids">> => [<<"cert_abc">>]}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/certificates.py#L154) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_certificates.erl).

### `admin.organization.projects.certificates.list`

List certificates for this project.. `GET /organization/projects/{project_id}/certificates`.

Python: `client.admin.organization.projects.certificates.list(project_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncConversationCursorPage[CertificateListResponse]`.

Erlang: `openai_admin_organization_projects_certificates:list(Client, ID, Params)` / `openai_admin_organization_projects_certificates:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.certificates.list(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_certificates:list(Client, <<"project_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/certificates.py#L49) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_certificates.erl).

### `admin.organization.projects.data_retention.retrieve`

Retrieves project data retention controls.. `GET /organization/projects/{project_id}/data_retention`.

Python: `client.admin.organization.projects.data_retention.retrieve(project_id: str, **options) -> ProjectDataRetention`.

Erlang: `openai_admin_organization_projects_data_retention:retrieve(Client, ID)` / `openai_admin_organization_projects_data_retention:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_data_retention_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.data_retention.retrieve(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_data_retention:retrieve(Client, <<"project_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/data_retention.py#L42) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_data_retention.erl).

### `admin.organization.projects.data_retention.update`

Updates project data retention controls.. `POST /organization/projects/{project_id}/data_retention`.

Python: `client.admin.organization.projects.data_retention.update(project_id: str, *, retention_type: Literal['organization_default', 'none', 'zero_data_retention', 'modified_abuse_monitoring', 'enhanced_zero_data_retention', 'enhanced_modified_abuse_monitoring'], **options) -> ProjectDataRetention`.

Erlang: `openai_admin_organization_projects_data_retention:update(Client, ID, Params)` / `openai_admin_organization_projects_data_retention:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`retention_type`|`Literal['organization_default', 'none', 'zero_data_retention', 'modified_abuse_monitoring', 'enhanced_zero_data_retention', 'enhanced_modified_abuse_monitoring']`|required; `Params.retention_type`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_data_retention_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.data_retention.update(project_id='project_id', retention_type='organization_default')
```

```erlang
{ok,Value} = openai_admin_organization_projects_data_retention:update(Client, <<"project_id">>, #{<<"retention_type">> => <<"organization_default">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/data_retention.py#L79) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_data_retention.erl).

### `admin.organization.projects.groups.create`

Grants a group access to a project.. `POST /organization/projects/{project_id}/groups`.

Python: `client.admin.organization.projects.groups.create(project_id: str, *, group_id: str, role: str, **options) -> ProjectGroup`.

Erlang: `openai_admin_organization_projects_groups:create(Client, ID, Params)` / `openai_admin_organization_projects_groups:create(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`group_id`|`str`|required; `Params.group_id`. Exported specs give Erlang field types.|
|`role`|`str`|required; `Params.role`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_groups_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.groups.create(project_id='project_id', group_id='group_id', role='role')
```

```erlang
{ok,Value} = openai_admin_organization_projects_groups:create(Client, <<"project_id">>, #{<<"group_id">> => <<"group_id">>, <<"role">> => <<"role">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/groups/groups.py#L56) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_groups.erl).

### `admin.organization.projects.groups.delete`

Revokes a group's access to a project.. `DELETE /organization/projects/{project_id}/groups/{group_id}`.

Python: `client.admin.organization.projects.groups.delete(group_id: str, *, project_id: str, **options) -> GroupDeleteResponse`.

Erlang: `openai_admin_organization_projects_groups:delete(Client, IDs)` / `openai_admin_organization_projects_groups:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `IDs.group_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_groups_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.groups.delete(group_id='group_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_groups:delete(Client, #{project_id => <<"project_id">>, group_id => <<"group_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/groups/groups.py#L208) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_groups.erl).

### `admin.organization.projects.groups.list`

Lists the groups that have access to a project.. `GET /organization/projects/{project_id}/groups`.

Python: `client.admin.organization.projects.groups.list(project_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncNextCursorPage[ProjectGroup]`.

Erlang: `openai_admin_organization_projects_groups:list(Client, ID, Params)` / `openai_admin_organization_projects_groups:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (next_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.groups.list(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_groups:list(Client, <<"project_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/groups/groups.py#L152) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_groups.erl).

### `admin.organization.projects.groups.retrieve`

Retrieves a project's group.. `GET /organization/projects/{project_id}/groups/{group_id}`.

Python: `client.admin.organization.projects.groups.retrieve(group_id: str, *, project_id: str, group_type: Literal['group', 'tenant_group'] | Omit = omit, **options) -> ProjectGroup`.

Erlang: `openai_admin_organization_projects_groups:retrieve(Client, IDs, Params)` / `openai_admin_organization_projects_groups:retrieve(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `IDs.group_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`group_type`|`Literal['group', 'tenant_group'] \| Omit`|omit; `Params.group_type`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_groups_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.groups.retrieve(group_id='group_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_groups:retrieve(Client, #{project_id => <<"project_id">>, group_id => <<"group_id">>}, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/groups/groups.py#L106) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_groups.erl).

### `admin.organization.projects.groups.roles.create`

Assigns a project role to a group within a project.. `POST /projects/{project_id}/groups/{group_id}/roles`.

Python: `client.admin.organization.projects.groups.roles.create(group_id: str, *, project_id: str, role_id: str, **options) -> RoleCreateResponse`.

Erlang: `openai_admin_organization_projects_groups_roles:create(Client, IDs, Params)` / `openai_admin_organization_projects_groups_roles:create(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `IDs.group_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`role_id`|`str`|required; `Params.role_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_groups_roles_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.groups.roles.create(group_id='group_id', project_id='project_id', role_id='role_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_groups_roles:create(Client, #{project_id => <<"project_id">>, group_id => <<"group_id">>}, #{<<"role_id">> => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/groups/roles.py#L46) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_groups_roles.erl).

### `admin.organization.projects.groups.roles.delete`

Unassigns a project role from a group within a project.. `DELETE /projects/{project_id}/groups/{group_id}/roles/{role_id}`.

Python: `client.admin.organization.projects.groups.roles.delete(role_id: str, *, project_id: str, group_id: str, **options) -> RoleDeleteResponse`.

Erlang: `openai_admin_organization_projects_groups_roles:delete(Client, IDs)` / `openai_admin_organization_projects_groups_roles:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`group_id`|`str`|required; `IDs.group_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_groups_roles_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.groups.roles.delete(role_id='role_id', project_id='project_id', group_id='group_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_groups_roles:delete(Client, #{project_id => <<"project_id">>, group_id => <<"group_id">>, role_id => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/groups/roles.py#L197) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_groups_roles.erl).

### `admin.organization.projects.groups.roles.list`

Lists the project roles assigned to a group within a project.. `GET /projects/{project_id}/groups/{group_id}/roles`.

Python: `client.admin.organization.projects.groups.roles.list(group_id: str, *, project_id: str, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncNextCursorPage[RoleListResponse]`.

Erlang: `openai_admin_organization_projects_groups_roles:list(Client, IDs, Params)` / `openai_admin_organization_projects_groups_roles:list(Client, IDs, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`group_id`|`str`|required; `IDs.group_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (next_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.groups.roles.list(group_id='group_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_groups_roles:list(Client, #{project_id => <<"project_id">>, group_id => <<"group_id">>}, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/groups/roles.py#L138) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_groups_roles.erl).

### `admin.organization.projects.groups.roles.retrieve`

Retrieves a project role assigned to a group.. `GET /projects/{project_id}/groups/{group_id}/roles/{role_id}`.

Python: `client.admin.organization.projects.groups.roles.retrieve(role_id: str, *, project_id: str, group_id: str, **options) -> RoleRetrieveResponse`.

Erlang: `openai_admin_organization_projects_groups_roles:retrieve(Client, IDs)` / `openai_admin_organization_projects_groups_roles:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`group_id`|`str`|required; `IDs.group_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_groups_roles_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.groups.roles.retrieve(role_id='role_id', project_id='project_id', group_id='group_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_groups_roles:retrieve(Client, #{project_id => <<"project_id">>, group_id => <<"group_id">>, role_id => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/groups/roles.py#L90) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_groups_roles.erl).

### `admin.organization.projects.hosted_tool_permissions.retrieve`

Returns hosted tool permissions for a project.. `GET /organization/projects/{project_id}/hosted_tool_permissions`.

Python: `client.admin.organization.projects.hosted_tool_permissions.retrieve(project_id: str, **options) -> ProjectHostedToolPermissions`.

Erlang: `openai_admin_organization_projects_hosted_tool_permissions:retrieve(Client, ID)` / `openai_admin_organization_projects_hosted_tool_permissions:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_hosted_tool_permissions_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.hosted_tool_permissions.retrieve(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_hosted_tool_permissions:retrieve(Client, <<"project_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/hosted_tool_permissions.py#L42) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_hosted_tool_permissions.erl).

### `admin.organization.projects.hosted_tool_permissions.update`

Updates hosted tool permissions for a project.. `POST /organization/projects/{project_id}/hosted_tool_permissions`.

Python: `client.admin.organization.projects.hosted_tool_permissions.update(project_id: str, *, code_interpreter: Optional[hosted_tool_permission_update_params.CodeInterpreter] | Omit = omit, file_search: Optional[hosted_tool_permission_update_params.FileSearch] | Omit = omit, image_generation: Optional[hosted_tool_permission_update_params.ImageGeneration] | Omit = omit, mcp: Optional[hosted_tool_permission_update_params.Mcp] | Omit = omit, web_search: Optional[hosted_tool_permission_update_params.WebSearch] | Omit = omit, **options) -> ProjectHostedToolPermissions`.

Erlang: `openai_admin_organization_projects_hosted_tool_permissions:update(Client, ID, Params)` / `openai_admin_organization_projects_hosted_tool_permissions:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`code_interpreter`|`Optional[hosted_tool_permission_update_params.CodeInterpreter] \| Omit`|omit; `Params.code_interpreter`. Exported specs give Erlang field types.|
|`file_search`|`Optional[hosted_tool_permission_update_params.FileSearch] \| Omit`|omit; `Params.file_search`. Exported specs give Erlang field types.|
|`image_generation`|`Optional[hosted_tool_permission_update_params.ImageGeneration] \| Omit`|omit; `Params.image_generation`. Exported specs give Erlang field types.|
|`mcp`|`Optional[hosted_tool_permission_update_params.Mcp] \| Omit`|omit; `Params.mcp`. Exported specs give Erlang field types.|
|`web_search`|`Optional[hosted_tool_permission_update_params.WebSearch] \| Omit`|omit; `Params.web_search`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_hosted_tool_permissions_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.hosted_tool_permissions.update(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_hosted_tool_permissions:update(Client, <<"project_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/hosted_tool_permissions.py#L79) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_hosted_tool_permissions.erl).

### `admin.organization.projects.model_permissions.delete`

Deletes model permissions for a project.. `DELETE /organization/projects/{project_id}/model_permissions`.

Python: `client.admin.organization.projects.model_permissions.delete(project_id: str, **options) -> ProjectModelPermissionsDeleted`.

Erlang: `openai_admin_organization_projects_model_permissions:delete(Client, ID)` / `openai_admin_organization_projects_model_permissions:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_model_permissions_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.model_permissions.delete(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_model_permissions:delete(Client, <<"project_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/model_permissions.py#L130) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_model_permissions.erl).

### `admin.organization.projects.model_permissions.retrieve`

Returns model permissions for a project.. `GET /organization/projects/{project_id}/model_permissions`.

Python: `client.admin.organization.projects.model_permissions.retrieve(project_id: str, **options) -> ProjectModelPermissions`.

Erlang: `openai_admin_organization_projects_model_permissions:retrieve(Client, ID)` / `openai_admin_organization_projects_model_permissions:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_model_permissions_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.model_permissions.retrieve(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_model_permissions:retrieve(Client, <<"project_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/model_permissions.py#L43) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_model_permissions.erl).

### `admin.organization.projects.model_permissions.update`

Updates model permissions for a project.. `POST /organization/projects/{project_id}/model_permissions`.

Python: `client.admin.organization.projects.model_permissions.update(project_id: str, *, mode: Literal['allow_list', 'deny_list'], model_ids: SequenceNotStr[str], **options) -> ProjectModelPermissions`.

Erlang: `openai_admin_organization_projects_model_permissions:update(Client, ID, Params)` / `openai_admin_organization_projects_model_permissions:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`mode`|`Literal['allow_list', 'deny_list']`|required; `Params.mode`. Exported specs give Erlang field types.|
|`model_ids`|`SequenceNotStr[str]`|required; `Params.model_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_model_permissions_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.model_permissions.update(project_id='project_id', mode='allow_list', model_ids=['string'])
```

```erlang
{ok,Value} = openai_admin_organization_projects_model_permissions:update(Client, <<"project_id">>, #{<<"mode">> => <<"allow_list">>, <<"model_ids">> => [<<"string">>]}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/model_permissions.py#L80) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_model_permissions.erl).

### `admin.organization.projects.rate_limits.list_rate_limits`

Returns the rate limits per model for a project.. `GET /organization/projects/{project_id}/rate_limits`.

Python: `client.admin.organization.projects.rate_limits.list_rate_limits(project_id: str, *, after: str | Omit = omit, before: str | Omit = omit, limit: int | Omit = omit, **options) -> SyncConversationCursorPage[ProjectRateLimit]`.

Erlang: `openai_admin_organization_projects_rate_limits:list_rate_limits(Client, ID, Params)` / `openai_admin_organization_projects_rate_limits:list_rate_limits(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`before`|`str \| Omit`|omit; `Params.before`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.rate_limits.list_rate_limits(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_rate_limits:list_rate_limits(Client, <<"project_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/rate_limits.py#L44) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_rate_limits.erl).

### `admin.organization.projects.rate_limits.update_rate_limit`

Updates a project rate limit.. `POST /organization/projects/{project_id}/rate_limits/{rate_limit_id}`.

Python: `client.admin.organization.projects.rate_limits.update_rate_limit(rate_limit_id: str, *, project_id: str, batch_1_day_max_input_tokens: int | Omit = omit, max_audio_megabytes_per_1_minute: int | Omit = omit, max_images_per_1_minute: int | Omit = omit, max_requests_per_1_day: int | Omit = omit, max_requests_per_1_minute: int | Omit = omit, max_tokens_per_1_minute: int | Omit = omit, **options) -> ProjectRateLimit`.

Erlang: `openai_admin_organization_projects_rate_limits:update_rate_limit(Client, IDs, Params)` / `openai_admin_organization_projects_rate_limits:update_rate_limit(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`rate_limit_id`|`str`|required; `IDs.rate_limit_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`batch_1_day_max_input_tokens`|`int \| Omit`|omit; `Params.batch_1_day_max_input_tokens`. Exported specs give Erlang field types.|
|`max_audio_megabytes_per_1_minute`|`int \| Omit`|omit; `Params.max_audio_megabytes_per_1_minute`. Exported specs give Erlang field types.|
|`max_images_per_1_minute`|`int \| Omit`|omit; `Params.max_images_per_1_minute`. Exported specs give Erlang field types.|
|`max_requests_per_1_day`|`int \| Omit`|omit; `Params.max_requests_per_1_day`. Exported specs give Erlang field types.|
|`max_requests_per_1_minute`|`int \| Omit`|omit; `Params.max_requests_per_1_minute`. Exported specs give Erlang field types.|
|`max_tokens_per_1_minute`|`int \| Omit`|omit; `Params.max_tokens_per_1_minute`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_rate_limits_update_rate_limit`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.rate_limits.update_rate_limit(rate_limit_id='rate_limit_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_rate_limits:update_rate_limit(Client, #{project_id => <<"project_id">>, rate_limit_id => <<"rate_limit_id">>}, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/rate_limits.py#L105) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_rate_limits.erl).

### `admin.organization.projects.roles.create`

Creates a custom role for a project.. `POST /projects/{project_id}/roles`.

Python: `client.admin.organization.projects.roles.create(project_id: str, *, permissions: SequenceNotStr[str], role_name: str, description: Optional[str] | Omit = omit, **options) -> Role`.

Erlang: `openai_admin_organization_projects_roles:create(Client, ID, Params)` / `openai_admin_organization_projects_roles:create(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`permissions`|`SequenceNotStr[str]`|required; `Params.permissions`. Exported specs give Erlang field types.|
|`role_name`|`str`|required; `Params.role_name`. Exported specs give Erlang field types.|
|`description`|`Optional[str] \| Omit`|omit; `Params.description`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_roles_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.roles.create(project_id='project_id', permissions=['string'], role_name='role_name')
```

```erlang
{ok,Value} = openai_admin_organization_projects_roles:create(Client, <<"project_id">>, #{<<"permissions">> => [<<"string">>], <<"role_name">> => <<"role_name">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/roles.py#L45) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_roles.erl).

### `admin.organization.projects.roles.delete`

Deletes a custom role from a project.. `DELETE /projects/{project_id}/roles/{role_id}`.

Python: `client.admin.organization.projects.roles.delete(role_id: str, *, project_id: str, **options) -> RoleDeleteResponse`.

Erlang: `openai_admin_organization_projects_roles:delete(Client, IDs)` / `openai_admin_organization_projects_roles:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_roles_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.roles.delete(role_id='role_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_roles:delete(Client, #{project_id => <<"project_id">>, role_id => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/roles.py#L253) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_roles.erl).

### `admin.organization.projects.roles.list`

Lists the roles configured for a project.. `GET /projects/{project_id}/roles`.

Python: `client.admin.organization.projects.roles.list(project_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncNextCursorPage[Role]`.

Erlang: `openai_admin_organization_projects_roles:list(Client, ID, Params)` / `openai_admin_organization_projects_roles:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (next_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.roles.list(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_roles:list(Client, <<"project_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/roles.py#L196) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_roles.erl).

### `admin.organization.projects.roles.retrieve`

Retrieves a project role.. `GET /projects/{project_id}/roles/{role_id}`.

Python: `client.admin.organization.projects.roles.retrieve(role_id: str, *, project_id: str, **options) -> Role`.

Erlang: `openai_admin_organization_projects_roles:retrieve(Client, IDs)` / `openai_admin_organization_projects_roles:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_roles_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.roles.retrieve(role_id='role_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_roles:retrieve(Client, #{project_id => <<"project_id">>, role_id => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/roles.py#L99) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_roles.erl).

### `admin.organization.projects.roles.update`

Updates an existing project role.. `POST /projects/{project_id}/roles/{role_id}`.

Python: `client.admin.organization.projects.roles.update(role_id: str, *, project_id: str, description: Optional[str] | Omit = omit, permissions: Optional[SequenceNotStr[str]] | Omit = omit, role_name: Optional[str] | Omit = omit, **options) -> Role`.

Erlang: `openai_admin_organization_projects_roles:update(Client, IDs, Params)` / `openai_admin_organization_projects_roles:update(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`description`|`Optional[str] \| Omit`|omit; `Params.description`. Exported specs give Erlang field types.|
|`permissions`|`Optional[SequenceNotStr[str]] \| Omit`|omit; `Params.permissions`. Exported specs give Erlang field types.|
|`role_name`|`Optional[str] \| Omit`|omit; `Params.role_name`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_roles_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.roles.update(role_id='role_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_roles:update(Client, #{project_id => <<"project_id">>, role_id => <<"role_id">>}, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/roles.py#L139) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_roles.erl).

### `admin.organization.projects.service_accounts.create`

Creates a new service account in the project.. `POST /organization/projects/{project_id}/service_accounts`.

Python: `client.admin.organization.projects.service_accounts.create(project_id: str, *, name: str, create_service_account_only: Optional[bool] | Omit = omit, expires_in_seconds: Optional[int] | Omit = omit, **options) -> ServiceAccountCreateResponse`.

Erlang: `openai_admin_organization_projects_service_accounts:create(Client, ID, Params)` / `openai_admin_organization_projects_service_accounts:create(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`name`|`str`|required; `Params.name`. Exported specs give Erlang field types.|
|`create_service_account_only`|`Optional[bool] \| Omit`|omit; `Params.create_service_account_only`. Exported specs give Erlang field types.|
|`expires_in_seconds`|`Optional[int] \| Omit`|omit; `Params.expires_in_seconds`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_service_accounts_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.service_accounts.create(project_id='project_id', name='name')
```

```erlang
{ok,Value} = openai_admin_organization_projects_service_accounts:create(Client, <<"project_id">>, #{<<"name">> => <<"name">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/service_accounts/service_accounts.py#L62) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_service_accounts.erl).

### `admin.organization.projects.service_accounts.delete`

Deletes a service account from the project.. `DELETE /organization/projects/{project_id}/service_accounts/{service_account_id}`.

Python: `client.admin.organization.projects.service_accounts.delete(service_account_id: str, *, project_id: str, **options) -> ServiceAccountDeleteResponse`.

Erlang: `openai_admin_organization_projects_service_accounts:delete(Client, IDs)` / `openai_admin_organization_projects_service_accounts:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`service_account_id`|`str`|required; `IDs.service_account_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_service_accounts_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.service_accounts.delete(service_account_id='service_account_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_service_accounts:delete(Client, #{project_id => <<"project_id">>, service_account_id => <<"service_account_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/service_accounts/service_accounts.py#L278) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_service_accounts.erl).

### `admin.organization.projects.service_accounts.list`

Returns a list of service accounts in the project.. `GET /organization/projects/{project_id}/service_accounts`.

Python: `client.admin.organization.projects.service_accounts.list(project_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, **options) -> SyncConversationCursorPage[ProjectServiceAccount]`.

Erlang: `openai_admin_organization_projects_service_accounts:list(Client, ID, Params)` / `openai_admin_organization_projects_service_accounts:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.service_accounts.list(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_service_accounts:list(Client, <<"project_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/service_accounts/service_accounts.py#L223) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_service_accounts.erl).

### `admin.organization.projects.service_accounts.retrieve`

Retrieves a service account in the project.. `GET /organization/projects/{project_id}/service_accounts/{service_account_id}`.

Python: `client.admin.organization.projects.service_accounts.retrieve(service_account_id: str, *, project_id: str, **options) -> ProjectServiceAccount`.

Erlang: `openai_admin_organization_projects_service_accounts:retrieve(Client, IDs)` / `openai_admin_organization_projects_service_accounts:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`service_account_id`|`str`|required; `IDs.service_account_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_service_accounts_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.service_accounts.retrieve(service_account_id='service_account_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_service_accounts:retrieve(Client, #{project_id => <<"project_id">>, service_account_id => <<"service_account_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/service_accounts/service_accounts.py#L122) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_service_accounts.erl).

### `admin.organization.projects.service_accounts.update`

Updates a service account in the project.. `POST /organization/projects/{project_id}/service_accounts/{service_account_id}`.

Python: `client.admin.organization.projects.service_accounts.update(service_account_id: str, *, project_id: str, name: str | Omit = omit, role: Literal['member', 'owner'] | Omit = omit, **options) -> ProjectServiceAccount`.

Erlang: `openai_admin_organization_projects_service_accounts:update(Client, IDs, Params)` / `openai_admin_organization_projects_service_accounts:update(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`service_account_id`|`str`|required; `IDs.service_account_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`name`|`str \| Omit`|omit; `Params.name`. Exported specs give Erlang field types.|
|`role`|`Literal['member', 'owner'] \| Omit`|omit; `Params.role`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_service_accounts_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.service_accounts.update(service_account_id='service_account_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_service_accounts:update(Client, #{project_id => <<"project_id">>, service_account_id => <<"service_account_id">>}, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/service_accounts/service_accounts.py#L166) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_service_accounts.erl).

### `admin.organization.projects.service_accounts.api_keys.create`

Creates an API key for a service account in the project.. `POST /organization/projects/{project_id}/service_accounts/{service_account_id}/api_keys`.

Python: `client.admin.organization.projects.service_accounts.api_keys.create(service_account_id: str, *, project_id: str, expires_in_seconds: Optional[int] | Omit = omit, name: str | Omit = omit, scopes: SequenceNotStr[str] | Omit = omit, **options) -> APIKeyCreateResponse`.

Erlang: `openai_admin_organization_projects_service_accounts_api_keys:create(Client, IDs, Params)` / `openai_admin_organization_projects_service_accounts_api_keys:create(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`service_account_id`|`str`|required; `IDs.service_account_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`expires_in_seconds`|`Optional[int] \| Omit`|omit; `Params.expires_in_seconds`. Exported specs give Erlang field types.|
|`name`|`str \| Omit`|omit; `Params.name`. Exported specs give Erlang field types.|
|`scopes`|`SequenceNotStr[str] \| Omit`|omit; `Params.scopes`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_service_accounts_api_keys_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.service_accounts.api_keys.create(service_account_id='service_account_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_service_accounts_api_keys:create(Client, #{project_id => <<"project_id">>, service_account_id => <<"service_account_id">>}, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/service_accounts/api_keys.py#L42) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_service_accounts_api_keys.erl).

### `admin.organization.projects.service_tier_settings.retrieve`

Retrieve the configured default and enabled service tiers for a project.. `GET /organization/projects/{project_id}/service_tier_settings`.

Python: `client.admin.organization.projects.service_tier_settings.retrieve(project_id: str, **options) -> ProjectServiceTierSettings`.

Erlang: `openai_admin_organization_projects_service_tier_settings:retrieve(Client, ID)` / `openai_admin_organization_projects_service_tier_settings:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_service_tier_settings_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.service_tier_settings.retrieve(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_service_tier_settings:retrieve(Client, <<"project_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/service_tier_settings.py#L44) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_service_tier_settings.erl).

### `admin.organization.projects.service_tier_settings.update`

Update the default or enabled service tiers atomically.. `POST /organization/projects/{project_id}/service_tier_settings`.

Python: `client.admin.organization.projects.service_tier_settings.update(project_id: str, *, default: Literal['standard', 'fast', 'scale'] | Omit = omit, enabled_tiers: Union[Literal['all'], Iterable[ProjectOptionalServiceTier]] | Omit = omit, **options) -> ProjectServiceTierSettings`.

Erlang: `openai_admin_organization_projects_service_tier_settings:update(Client, ID, Params)` / `openai_admin_organization_projects_service_tier_settings:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`default`|`Literal['standard', 'fast', 'scale'] \| Omit`|omit; `Params.default`. Exported specs give Erlang field types.|
|`enabled_tiers`|`Union[Literal['all'], Iterable[ProjectOptionalServiceTier]] \| Omit`|omit; `Params.enabled_tiers`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_service_tier_settings_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.service_tier_settings.update(project_id='project_id', default='standard')
```

```erlang
{ok,Value} = openai_admin_organization_projects_service_tier_settings:update(Client, <<"project_id">>, #{<<"default">> => <<"standard">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/service_tier_settings.py#L83) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_service_tier_settings.erl).

### `admin.organization.projects.spend_alerts.create`

Creates a project spend alert.. `POST /organization/projects/{project_id}/spend_alerts`.

Python: `client.admin.organization.projects.spend_alerts.create(project_id: str, *, currency: Literal['USD'], interval: Literal['month'], notification_channel: spend_alert_create_params.NotificationChannel, threshold_amount: int, **options) -> ProjectSpendAlert`.

Erlang: `openai_admin_organization_projects_spend_alerts:create(Client, ID, Params)` / `openai_admin_organization_projects_spend_alerts:create(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`currency`|`Literal['USD']`|required; `Params.currency`. Exported specs give Erlang field types.|
|`interval`|`Literal['month']`|required; `Params.interval`. Exported specs give Erlang field types.|
|`notification_channel`|`spend_alert_create_params.NotificationChannel`|required; `Params.notification_channel`. Exported specs give Erlang field types.|
|`threshold_amount`|`int`|required; `Params.threshold_amount`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_spend_alerts_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.spend_alerts.create(project_id='project_id', currency='USD', interval='month', notification_channel={'recipients': ['string'], 'type': 'email'}, threshold_amount=0)
```

```erlang
{ok,Value} = openai_admin_organization_projects_spend_alerts:create(Client, <<"project_id">>, #{<<"currency">> => <<"USD">>, <<"interval">> => <<"month">>, <<"notification_channel">> => #{<<"recipients">> => [<<"string">>], <<"type">> => <<"email">>}, <<"threshold_amount">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/spend_alerts.py#L48) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_spend_alerts.erl).

### `admin.organization.projects.spend_alerts.delete`

Deletes a project spend alert.. `DELETE /organization/projects/{project_id}/spend_alerts/{alert_id}`.

Python: `client.admin.organization.projects.spend_alerts.delete(alert_id: str, *, project_id: str, **options) -> ProjectSpendAlertDeleted`.

Erlang: `openai_admin_organization_projects_spend_alerts:delete(Client, IDs)` / `openai_admin_organization_projects_spend_alerts:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`alert_id`|`str`|required; `IDs.alert_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_spend_alerts_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.spend_alerts.delete(alert_id='alert_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_spend_alerts:delete(Client, #{project_id => <<"project_id">>, alert_id => <<"alert_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/spend_alerts.py#L273) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_spend_alerts.erl).

### `admin.organization.projects.spend_alerts.list`

Lists project spend alerts.. `GET /organization/projects/{project_id}/spend_alerts`.

Python: `client.admin.organization.projects.spend_alerts.list(project_id: str, *, after: str | Omit = omit, before: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncConversationCursorPage[ProjectSpendAlert]`.

Erlang: `openai_admin_organization_projects_spend_alerts:list(Client, ID, Params)` / `openai_admin_organization_projects_spend_alerts:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`before`|`str \| Omit`|omit; `Params.before`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.spend_alerts.list(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_spend_alerts:list(Client, <<"project_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/spend_alerts.py#L211) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_spend_alerts.erl).

### `admin.organization.projects.spend_alerts.retrieve`

Retrieves a project spend alert.. `GET /organization/projects/{project_id}/spend_alerts/{alert_id}`.

Python: `client.admin.organization.projects.spend_alerts.retrieve(alert_id: str, *, project_id: str, **options) -> ProjectSpendAlert`.

Erlang: `openai_admin_organization_projects_spend_alerts:retrieve(Client, IDs)` / `openai_admin_organization_projects_spend_alerts:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`alert_id`|`str`|required; `IDs.alert_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_spend_alerts_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.spend_alerts.retrieve(alert_id='alert_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_spend_alerts:retrieve(Client, #{project_id => <<"project_id">>, alert_id => <<"alert_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/spend_alerts.py#L106) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_spend_alerts.erl).

### `admin.organization.projects.spend_alerts.update`

Updates a project spend alert.. `POST /organization/projects/{project_id}/spend_alerts/{alert_id}`.

Python: `client.admin.organization.projects.spend_alerts.update(alert_id: str, *, project_id: str, currency: Literal['USD'], interval: Literal['month'], notification_channel: spend_alert_update_params.NotificationChannel, threshold_amount: int, **options) -> ProjectSpendAlert`.

Erlang: `openai_admin_organization_projects_spend_alerts:update(Client, IDs, Params)` / `openai_admin_organization_projects_spend_alerts:update(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`alert_id`|`str`|required; `IDs.alert_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`currency`|`Literal['USD']`|required; `Params.currency`. Exported specs give Erlang field types.|
|`interval`|`Literal['month']`|required; `Params.interval`. Exported specs give Erlang field types.|
|`notification_channel`|`spend_alert_update_params.NotificationChannel`|required; `Params.notification_channel`. Exported specs give Erlang field types.|
|`threshold_amount`|`int`|required; `Params.threshold_amount`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_spend_alerts_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.spend_alerts.update(alert_id='alert_id', project_id='project_id', currency='USD', interval='month', notification_channel={'recipients': ['string'], 'type': 'email'}, threshold_amount=0)
```

```erlang
{ok,Value} = openai_admin_organization_projects_spend_alerts:update(Client, #{project_id => <<"project_id">>, alert_id => <<"alert_id">>}, #{<<"currency">> => <<"USD">>, <<"interval">> => <<"month">>, <<"notification_channel">> => #{<<"recipients">> => [<<"string">>], <<"type">> => <<"email">>}, <<"threshold_amount">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/spend_alerts.py#L148) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_spend_alerts.erl).

### `admin.organization.projects.spend_limit.delete`

Delete a project's hard spend limit.. `DELETE /organization/projects/{project_id}/spend_limit`.

Python: `client.admin.organization.projects.spend_limit.delete(project_id: str, **options) -> ProjectSpendLimitDeleted`.

Erlang: `openai_admin_organization_projects_spend_limit:delete(Client, ID)` / `openai_admin_organization_projects_spend_limit:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_spend_limit_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.spend_limit.delete(project_id='proj_123')
```

```erlang
{ok,Value} = openai_admin_organization_projects_spend_limit:delete(Client, <<"proj_123">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/spend_limit.py#L135) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_spend_limit.erl).

### `admin.organization.projects.spend_limit.retrieve`

Get a project's hard spend limit.. `GET /organization/projects/{project_id}/spend_limit`.

Python: `client.admin.organization.projects.spend_limit.retrieve(project_id: str, **options) -> ProjectSpendLimit`.

Erlang: `openai_admin_organization_projects_spend_limit:retrieve(Client, ID)` / `openai_admin_organization_projects_spend_limit:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_spend_limit_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.spend_limit.retrieve(project_id='proj_123')
```

```erlang
{ok,Value} = openai_admin_organization_projects_spend_limit:retrieve(Client, <<"proj_123">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/spend_limit.py#L43) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_spend_limit.erl).

### `admin.organization.projects.spend_limit.update`

Create or replace a project's hard spend limit.. `POST /organization/projects/{project_id}/spend_limit`.

Python: `client.admin.organization.projects.spend_limit.update(project_id: str, *, currency: Literal['USD'], interval: Literal['month'], threshold_amount: int, **options) -> ProjectSpendLimit`.

Erlang: `openai_admin_organization_projects_spend_limit:update(Client, ID, Params)` / `openai_admin_organization_projects_spend_limit:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`currency`|`Literal['USD']`|required; `Params.currency`. Exported specs give Erlang field types.|
|`interval`|`Literal['month']`|required; `Params.interval`. Exported specs give Erlang field types.|
|`threshold_amount`|`int`|required; `Params.threshold_amount`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_spend_limit_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.spend_limit.update(project_id='proj_123', currency='USD', interval='month', threshold_amount=1)
```

```erlang
{ok,Value} = openai_admin_organization_projects_spend_limit:update(Client, <<"proj_123">>, #{<<"currency">> => <<"USD">>, <<"interval">> => <<"month">>, <<"threshold_amount">> => 1}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/spend_limit.py#L80) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_spend_limit.erl).

### `admin.organization.projects.users.create`

Adds a user to the project.. `POST /organization/projects/{project_id}/users`.

Python: `client.admin.organization.projects.users.create(project_id: str, *, role: str, email: Optional[str] | Omit = omit, user_id: Optional[str] | Omit = omit, **options) -> ProjectUser`.

Erlang: `openai_admin_organization_projects_users:create(Client, ID, Params)` / `openai_admin_organization_projects_users:create(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`role`|`str`|required; `Params.role`. Exported specs give Erlang field types.|
|`email`|`Optional[str] \| Omit`|omit; `Params.email`. Exported specs give Erlang field types.|
|`user_id`|`Optional[str] \| Omit`|omit; `Params.user_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_users_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.users.create(project_id='project_id', role='role')
```

```erlang
{ok,Value} = openai_admin_organization_projects_users:create(Client, <<"project_id">>, #{<<"role">> => <<"role">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/users/users.py#L56) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_users.erl).

### `admin.organization.projects.users.delete`

Deletes a user from the project.. `DELETE /organization/projects/{project_id}/users/{user_id}`.

Python: `client.admin.organization.projects.users.delete(user_id: str, *, project_id: str, **options) -> UserDeleteResponse`.

Erlang: `openai_admin_organization_projects_users:delete(Client, IDs)` / `openai_admin_organization_projects_users:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_users_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.users.delete(user_id='user_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_users:delete(Client, #{project_id => <<"project_id">>, user_id => <<"user_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/users/users.py#L255) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_users.erl).

### `admin.organization.projects.users.list`

Returns a list of users in the project.. `GET /organization/projects/{project_id}/users`.

Python: `client.admin.organization.projects.users.list(project_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, **options) -> SyncConversationCursorPage[ProjectUser]`.

Erlang: `openai_admin_organization_projects_users:list(Client, ID, Params)` / `openai_admin_organization_projects_users:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`project_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.users.list(project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_users:list(Client, <<"project_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/users/users.py#L200) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_users.erl).

### `admin.organization.projects.users.retrieve`

Retrieves a user in the project.. `GET /organization/projects/{project_id}/users/{user_id}`.

Python: `client.admin.organization.projects.users.retrieve(user_id: str, *, project_id: str, **options) -> ProjectUser`.

Erlang: `openai_admin_organization_projects_users:retrieve(Client, IDs)` / `openai_admin_organization_projects_users:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_users_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.users.retrieve(user_id='user_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_users:retrieve(Client, #{project_id => <<"project_id">>, user_id => <<"user_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/users/users.py#L112) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_users.erl).

### `admin.organization.projects.users.update`

Modifies a user's role in the project.. `POST /organization/projects/{project_id}/users/{user_id}`.

Python: `client.admin.organization.projects.users.update(user_id: str, *, project_id: str, role: Optional[str] | Omit = omit, **options) -> ProjectUser`.

Erlang: `openai_admin_organization_projects_users:update(Client, IDs, Params)` / `openai_admin_organization_projects_users:update(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`role`|`Optional[str] \| Omit`|omit; `Params.role`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_users_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.users.update(user_id='user_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_users:update(Client, #{project_id => <<"project_id">>, user_id => <<"user_id">>}, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/users/users.py#L154) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_users.erl).

### `admin.organization.projects.users.roles.create`

Assigns a project role to a user within a project.. `POST /projects/{project_id}/users/{user_id}/roles`.

Python: `client.admin.organization.projects.users.roles.create(user_id: str, *, project_id: str, role_id: str, **options) -> RoleCreateResponse`.

Erlang: `openai_admin_organization_projects_users_roles:create(Client, IDs, Params)` / `openai_admin_organization_projects_users_roles:create(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`role_id`|`str`|required; `Params.role_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_users_roles_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.users.roles.create(user_id='user_id', project_id='project_id', role_id='role_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_users_roles:create(Client, #{project_id => <<"project_id">>, user_id => <<"user_id">>}, #{<<"role_id">> => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/users/roles.py#L46) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_users_roles.erl).

### `admin.organization.projects.users.roles.delete`

Unassigns a project role from a user within a project.. `DELETE /projects/{project_id}/users/{user_id}/roles/{role_id}`.

Python: `client.admin.organization.projects.users.roles.delete(role_id: str, *, project_id: str, user_id: str, **options) -> RoleDeleteResponse`.

Erlang: `openai_admin_organization_projects_users_roles:delete(Client, IDs)` / `openai_admin_organization_projects_users_roles:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_users_roles_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.users.roles.delete(role_id='role_id', project_id='project_id', user_id='user_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_users_roles:delete(Client, #{project_id => <<"project_id">>, user_id => <<"user_id">>, role_id => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/users/roles.py#L197) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_users_roles.erl).

### `admin.organization.projects.users.roles.list`

Lists the project roles assigned to a user within a project.. `GET /projects/{project_id}/users/{user_id}/roles`.

Python: `client.admin.organization.projects.users.roles.list(user_id: str, *, project_id: str, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncNextCursorPage[RoleListResponse]`.

Erlang: `openai_admin_organization_projects_users_roles:list(Client, IDs, Params)` / `openai_admin_organization_projects_users_roles:list(Client, IDs, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (next_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.users.roles.list(user_id='user_id', project_id='project_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_users_roles:list(Client, #{project_id => <<"project_id">>, user_id => <<"user_id">>}, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/users/roles.py#L138) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_users_roles.erl).

### `admin.organization.projects.users.roles.retrieve`

Retrieves a project role assigned to a user.. `GET /projects/{project_id}/users/{user_id}/roles/{role_id}`.

Python: `client.admin.organization.projects.users.roles.retrieve(role_id: str, *, project_id: str, user_id: str, **options) -> RoleRetrieveResponse`.

Erlang: `openai_admin_organization_projects_users_roles:retrieve(Client, IDs)` / `openai_admin_organization_projects_users_roles:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `IDs.project_id`. Exported specs give Erlang field types.|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_projects_users_roles_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.projects.users.roles.retrieve(role_id='role_id', project_id='project_id', user_id='user_id')
```

```erlang
{ok,Value} = openai_admin_organization_projects_users_roles:retrieve(Client, #{project_id => <<"project_id">>, user_id => <<"user_id">>, role_id => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/projects/users/roles.py#L90) · [Erlang source/spec](../src/resources/openai_admin_organization_projects_users_roles.erl).

### `admin.organization.roles.create`

Creates a custom role for the organization.. `POST /organization/roles`.

Python: `client.admin.organization.roles.create(*, permissions: SequenceNotStr[str], role_name: str, description: Optional[str] | Omit = omit, **options) -> Role`.

Erlang: `openai_admin_organization_roles:create(Client, Params)` / `openai_admin_organization_roles:create(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`permissions`|`SequenceNotStr[str]`|required; `Params.permissions`. Exported specs give Erlang field types.|
|`role_name`|`str`|required; `Params.role_name`. Exported specs give Erlang field types.|
|`description`|`Optional[str] \| Omit`|omit; `Params.description`. Exported specs give Erlang field types.|

Default result/cast: `admin_roles_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.roles.create(permissions=['string'], role_name='role_name')
```

```erlang
{ok,Value} = openai_admin_organization_roles:create(Client, #{<<"permissions">> => [<<"string">>], <<"role_name">> => <<"role_name">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/roles.py#L45) · [Erlang source/spec](../src/resources/openai_admin_organization_roles.erl).

### `admin.organization.roles.delete`

Deletes a custom role from the organization.. `DELETE /organization/roles/{role_id}`.

Python: `client.admin.organization.roles.delete(role_id: str, **options) -> RoleDeleteResponse`.

Erlang: `openai_admin_organization_roles:delete(Client, ID)` / `openai_admin_organization_roles:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_roles_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.roles.delete(role_id='role_id')
```

```erlang
{ok,Value} = openai_admin_organization_roles:delete(Client, <<"role_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/roles.py#L240) · [Erlang source/spec](../src/resources/openai_admin_organization_roles.erl).

### `admin.organization.roles.list`

Lists the roles configured for the organization.. `GET /organization/roles`.

Python: `client.admin.organization.roles.list(*, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncNextCursorPage[Role]`.

Erlang: `openai_admin_organization_roles:list(Client, Params)` / `openai_admin_organization_roles:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (next_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.roles.list()
```

```erlang
{ok,Value} = openai_admin_organization_roles:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/roles.py#L187) · [Erlang source/spec](../src/resources/openai_admin_organization_roles.erl).

### `admin.organization.roles.retrieve`

Retrieves an organization role.. `GET /organization/roles/{role_id}`.

Python: `client.admin.organization.roles.retrieve(role_id: str, **options) -> Role`.

Erlang: `openai_admin_organization_roles:retrieve(Client, ID)` / `openai_admin_organization_roles:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_roles_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.roles.retrieve(role_id='role_id')
```

```erlang
{ok,Value} = openai_admin_organization_roles:retrieve(Client, <<"role_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/roles.py#L96) · [Erlang source/spec](../src/resources/openai_admin_organization_roles.erl).

### `admin.organization.roles.update`

Updates an existing organization role.. `POST /organization/roles/{role_id}`.

Python: `client.admin.organization.roles.update(role_id: str, *, description: Optional[str] | Omit = omit, permissions: Optional[SequenceNotStr[str]] | Omit = omit, role_name: Optional[str] | Omit = omit, **options) -> Role`.

Erlang: `openai_admin_organization_roles:update(Client, ID, Params)` / `openai_admin_organization_roles:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`description`|`Optional[str] \| Omit`|omit; `Params.description`. Exported specs give Erlang field types.|
|`permissions`|`Optional[SequenceNotStr[str]] \| Omit`|omit; `Params.permissions`. Exported specs give Erlang field types.|
|`role_name`|`Optional[str] \| Omit`|omit; `Params.role_name`. Exported specs give Erlang field types.|

Default result/cast: `admin_roles_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.roles.update(role_id='role_id')
```

```erlang
{ok,Value} = openai_admin_organization_roles:update(Client, <<"role_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/roles.py#L133) · [Erlang source/spec](../src/resources/openai_admin_organization_roles.erl).

### `admin.organization.spend_alerts.create`

Creates an organization spend alert.. `POST /organization/spend_alerts`.

Python: `client.admin.organization.spend_alerts.create(*, currency: Literal['USD'], interval: Literal['month'], notification_channel: spend_alert_create_params.NotificationChannel, threshold_amount: int, **options) -> OrganizationSpendAlert`.

Erlang: `openai_admin_organization_spend_alerts:create(Client, Params)` / `openai_admin_organization_spend_alerts:create(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`currency`|`Literal['USD']`|required; `Params.currency`. Exported specs give Erlang field types.|
|`interval`|`Literal['month']`|required; `Params.interval`. Exported specs give Erlang field types.|
|`notification_channel`|`spend_alert_create_params.NotificationChannel`|required; `Params.notification_channel`. Exported specs give Erlang field types.|
|`threshold_amount`|`int`|required; `Params.threshold_amount`. Exported specs give Erlang field types.|

Default result/cast: `admin_spend_alerts_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.spend_alerts.create(currency='USD', interval='month', notification_channel={'recipients': ['string'], 'type': 'email'}, threshold_amount=0)
```

```erlang
{ok,Value} = openai_admin_organization_spend_alerts:create(Client, #{<<"currency">> => <<"USD">>, <<"interval">> => <<"month">>, <<"notification_channel">> => #{<<"recipients">> => [<<"string">>], <<"type">> => <<"email">>}, <<"threshold_amount">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/spend_alerts.py#L44) · [Erlang source/spec](../src/resources/openai_admin_organization_spend_alerts.erl).

### `admin.organization.spend_alerts.delete`

Deletes an organization spend alert.. `DELETE /organization/spend_alerts/{alert_id}`.

Python: `client.admin.organization.spend_alerts.delete(alert_id: str, **options) -> OrganizationSpendAlertDeleted`.

Erlang: `openai_admin_organization_spend_alerts:delete(Client, ID)` / `openai_admin_organization_spend_alerts:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`alert_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_spend_alerts_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.spend_alerts.delete(alert_id='alert_id')
```

```erlang
{ok,Value} = openai_admin_organization_spend_alerts:delete(Client, <<"alert_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/spend_alerts.py#L253) · [Erlang source/spec](../src/resources/openai_admin_organization_spend_alerts.erl).

### `admin.organization.spend_alerts.list`

Lists organization spend alerts.. `GET /organization/spend_alerts`.

Python: `client.admin.organization.spend_alerts.list(*, after: str | Omit = omit, before: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncConversationCursorPage[OrganizationSpendAlert]`.

Erlang: `openai_admin_organization_spend_alerts:list(Client, Params)` / `openai_admin_organization_spend_alerts:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`before`|`str \| Omit`|omit; `Params.before`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.spend_alerts.list()
```

```erlang
{ok,Value} = openai_admin_organization_spend_alerts:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/spend_alerts.py#L194) · [Erlang source/spec](../src/resources/openai_admin_organization_spend_alerts.erl).

### `admin.organization.spend_alerts.retrieve`

Retrieves an organization spend alert.. `GET /organization/spend_alerts/{alert_id}`.

Python: `client.admin.organization.spend_alerts.retrieve(alert_id: str, **options) -> OrganizationSpendAlert`.

Erlang: `openai_admin_organization_spend_alerts:retrieve(Client, ID)` / `openai_admin_organization_spend_alerts:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`alert_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_spend_alerts_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.spend_alerts.retrieve(alert_id='alert_id')
```

```erlang
{ok,Value} = openai_admin_organization_spend_alerts:retrieve(Client, <<"alert_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/spend_alerts.py#L99) · [Erlang source/spec](../src/resources/openai_admin_organization_spend_alerts.erl).

### `admin.organization.spend_alerts.update`

Updates an organization spend alert.. `POST /organization/spend_alerts/{alert_id}`.

Python: `client.admin.organization.spend_alerts.update(alert_id: str, *, currency: Literal['USD'], interval: Literal['month'], notification_channel: spend_alert_update_params.NotificationChannel, threshold_amount: int, **options) -> OrganizationSpendAlert`.

Erlang: `openai_admin_organization_spend_alerts:update(Client, ID, Params)` / `openai_admin_organization_spend_alerts:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`alert_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`currency`|`Literal['USD']`|required; `Params.currency`. Exported specs give Erlang field types.|
|`interval`|`Literal['month']`|required; `Params.interval`. Exported specs give Erlang field types.|
|`notification_channel`|`spend_alert_update_params.NotificationChannel`|required; `Params.notification_channel`. Exported specs give Erlang field types.|
|`threshold_amount`|`int`|required; `Params.threshold_amount`. Exported specs give Erlang field types.|

Default result/cast: `admin_spend_alerts_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.spend_alerts.update(alert_id='alert_id', currency='USD', interval='month', notification_channel={'recipients': ['string'], 'type': 'email'}, threshold_amount=0)
```

```erlang
{ok,Value} = openai_admin_organization_spend_alerts:update(Client, <<"alert_id">>, #{<<"currency">> => <<"USD">>, <<"interval">> => <<"month">>, <<"notification_channel">> => #{<<"recipients">> => [<<"string">>], <<"type">> => <<"email">>}, <<"threshold_amount">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/spend_alerts.py#L136) · [Erlang source/spec](../src/resources/openai_admin_organization_spend_alerts.erl).

### `admin.organization.spend_limit.delete`

Delete the organization's hard spend limit.. `DELETE /organization/spend_limit`.

Python: `client.admin.organization.spend_limit.delete(**options) -> OrganizationSpendLimitDeleted`.

Erlang: `openai_admin_organization_spend_limit:delete(Client)` / `openai_admin_organization_spend_limit:delete(Client, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|none|—|Shared Options only.|

Default result/cast: `admin_spend_limit_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.spend_limit.delete()
```

```erlang
{ok,Value} = openai_admin_organization_spend_limit:delete(Client).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/spend_limit.py#L118) · [Erlang source/spec](../src/resources/openai_admin_organization_spend_limit.erl).

### `admin.organization.spend_limit.retrieve`

Get the organization's hard spend limit.. `GET /organization/spend_limit`.

Python: `client.admin.organization.spend_limit.retrieve(**options) -> OrganizationSpendLimit`.

Erlang: `openai_admin_organization_spend_limit:retrieve(Client)` / `openai_admin_organization_spend_limit:retrieve(Client, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|none|—|Shared Options only.|

Default result/cast: `admin_spend_limit_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.spend_limit.retrieve()
```

```erlang
{ok,Value} = openai_admin_organization_spend_limit:retrieve(Client).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/spend_limit.py#L43) · [Erlang source/spec](../src/resources/openai_admin_organization_spend_limit.erl).

### `admin.organization.spend_limit.update`

Create or replace the organization's hard spend limit.. `POST /organization/spend_limit`.

Python: `client.admin.organization.spend_limit.update(*, currency: Literal['USD'], interval: Literal['month'], threshold_amount: int, **options) -> OrganizationSpendLimit`.

Erlang: `openai_admin_organization_spend_limit:update(Client, Params)` / `openai_admin_organization_spend_limit:update(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`currency`|`Literal['USD']`|required; `Params.currency`. Exported specs give Erlang field types.|
|`interval`|`Literal['month']`|required; `Params.interval`. Exported specs give Erlang field types.|
|`threshold_amount`|`int`|required; `Params.threshold_amount`. Exported specs give Erlang field types.|

Default result/cast: `admin_spend_limit_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.spend_limit.update(currency='USD', interval='month', threshold_amount=1)
```

```erlang
{ok,Value} = openai_admin_organization_spend_limit:update(Client, #{<<"currency">> => <<"USD">>, <<"interval">> => <<"month">>, <<"threshold_amount">> => 1}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/spend_limit.py#L66) · [Erlang source/spec](../src/resources/openai_admin_organization_spend_limit.erl).

### `admin.organization.usage.audio_speeches`

Get audio speeches usage details for the organization.. `GET /organization/usage/audio_speeches`.

Python: `client.admin.organization.usage.audio_speeches(*, start_time: int, api_key_ids: SequenceNotStr[str] | Omit = omit, bucket_width: Literal['1m', '1h', '1d'] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id', 'user_id', 'api_key_id', 'model']] | Omit = omit, limit: int | Omit = omit, models: SequenceNotStr[str] | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, user_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageAudioSpeechesResponse`.

Erlang: `openai_admin_organization_usage:audio_speeches(Client, Params)` / `openai_admin_organization_usage:audio_speeches(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`api_key_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.api_key_ids`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1m', '1h', '1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id', 'user_id', 'api_key_id', 'model']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`models`|`SequenceNotStr[str] \| Omit`|omit; `Params.models`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|
|`user_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.user_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_audio_speeches`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.audio_speeches(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:audio_speeches(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L67) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.audio_transcriptions`

Get audio transcriptions usage details for the organization.. `GET /organization/usage/audio_transcriptions`.

Python: `client.admin.organization.usage.audio_transcriptions(*, start_time: int, api_key_ids: SequenceNotStr[str] | Omit = omit, bucket_width: Literal['1m', '1h', '1d'] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id', 'user_id', 'api_key_id', 'model']] | Omit = omit, limit: int | Omit = omit, models: SequenceNotStr[str] | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, user_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageAudioTranscriptionsResponse`.

Erlang: `openai_admin_organization_usage:audio_transcriptions(Client, Params)` / `openai_admin_organization_usage:audio_transcriptions(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`api_key_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.api_key_ids`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1m', '1h', '1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id', 'user_id', 'api_key_id', 'model']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`models`|`SequenceNotStr[str] \| Omit`|omit; `Params.models`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|
|`user_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.user_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_audio_transcriptions`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.audio_transcriptions(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:audio_transcriptions(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L153) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.code_interpreter_sessions`

Get code interpreter sessions usage details for the organization.. `GET /organization/usage/code_interpreter_sessions`.

Python: `client.admin.organization.usage.code_interpreter_sessions(*, start_time: int, bucket_width: Literal['1m', '1h', '1d'] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id']] | Omit = omit, limit: int | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageCodeInterpreterSessionsResponse`.

Erlang: `openai_admin_organization_usage:code_interpreter_sessions(Client, Params)` / `openai_admin_organization_usage:code_interpreter_sessions(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1m', '1h', '1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_code_interpreter_sessions`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.code_interpreter_sessions(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:code_interpreter_sessions(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L239) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.completions`

Get completions usage details for the organization.. `GET /organization/usage/completions`.

Python: `client.admin.organization.usage.completions(*, start_time: int, api_key_ids: SequenceNotStr[str] | Omit = omit, batch: bool | Omit = omit, bucket_width: Literal['1m', '1h', '1d'] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id', 'user_id', 'api_key_id', 'model', 'batch', 'service_tier', 'api_source']] | Omit = omit, limit: int | Omit = omit, models: SequenceNotStr[str] | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, user_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageCompletionsResponse`.

Erlang: `openai_admin_organization_usage:completions(Client, Params)` / `openai_admin_organization_usage:completions(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`api_key_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.api_key_ids`. Exported specs give Erlang field types.|
|`batch`|`bool \| Omit`|omit; `Params.batch`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1m', '1h', '1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id', 'user_id', 'api_key_id', 'model', 'batch', 'service_tier', 'api_source']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`models`|`SequenceNotStr[str] \| Omit`|omit; `Params.models`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|
|`user_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.user_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_completions`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.completions(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:completions(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L313) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.costs`

Get costs details for the organization.. `GET /organization/costs`.

Python: `client.admin.organization.usage.costs(*, start_time: int, api_key_ids: SequenceNotStr[str] | Omit = omit, bucket_width: Literal['1d'] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id', 'user_id', 'line_item', 'api_key_id', 'api_source']] | Omit = omit, limit: int | Omit = omit, line_items: SequenceNotStr[str] | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageCostsResponse`.

Erlang: `openai_admin_organization_usage:costs(Client, Params)` / `openai_admin_organization_usage:costs(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`api_key_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.api_key_ids`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id', 'user_id', 'line_item', 'api_key_id', 'api_source']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`line_items`|`SequenceNotStr[str] \| Omit`|omit; `Params.line_items`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_costs`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.costs(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:costs(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L408) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.decisions`

Get Decisions API usage details for the organization.. `GET /organization/usage/decisions`.

Python: `client.admin.organization.usage.decisions(*, start_time: int, api_key_ids: Optional[SequenceNotStr[str]] | Omit = omit, batch: Optional[bool] | Omit = omit, bucket_width: Optional[Literal['1m', '1h', '1d']] | Omit = omit, end_time: Optional[int] | Omit = omit, group_by: Optional[List[Literal['project_id', 'user_id', 'api_key_id', 'model', 'batch', 'service_tier', 'api_source']]] | Omit = omit, limit: Optional[int] | Omit = omit, models: Optional[SequenceNotStr[str]] | Omit = omit, page: Optional[str] | Omit = omit, project_ids: Optional[SequenceNotStr[str]] | Omit = omit, user_ids: Optional[SequenceNotStr[str]] | Omit = omit, **options) -> UsageDecisionsResponse`.

Erlang: `openai_admin_organization_usage:decisions(Client, Params)` / `openai_admin_organization_usage:decisions(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`api_key_ids`|`Optional[SequenceNotStr[str]] \| Omit`|omit; `Params.api_key_ids`. Exported specs give Erlang field types.|
|`batch`|`Optional[bool] \| Omit`|omit; `Params.batch`. Exported specs give Erlang field types.|
|`bucket_width`|`Optional[Literal['1m', '1h', '1d']] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`Optional[int] \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`Optional[List[Literal['project_id', 'user_id', 'api_key_id', 'model', 'batch', 'service_tier', 'api_source']]] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`Optional[int] \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`models`|`Optional[SequenceNotStr[str]] \| Omit`|omit; `Params.models`. Exported specs give Erlang field types.|
|`page`|`Optional[str] \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`Optional[SequenceNotStr[str]] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|
|`user_ids`|`Optional[SequenceNotStr[str]] \| Omit`|omit; `Params.user_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_decisions`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.decisions(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:decisions(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L493) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.embeddings`

Get embeddings usage details for the organization.. `GET /organization/usage/embeddings`.

Python: `client.admin.organization.usage.embeddings(*, start_time: int, api_key_ids: SequenceNotStr[str] | Omit = omit, bucket_width: Literal['1m', '1h', '1d'] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id', 'user_id', 'api_key_id', 'model']] | Omit = omit, limit: int | Omit = omit, models: SequenceNotStr[str] | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, user_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageEmbeddingsResponse`.

Erlang: `openai_admin_organization_usage:embeddings(Client, Params)` / `openai_admin_organization_usage:embeddings(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`api_key_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.api_key_ids`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1m', '1h', '1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id', 'user_id', 'api_key_id', 'model']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`models`|`SequenceNotStr[str] \| Omit`|omit; `Params.models`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|
|`user_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.user_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_embeddings`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.embeddings(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:embeddings(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L590) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.file_search_calls`

Get file search calls usage details for the organization.. `GET /organization/usage/file_search_calls`.

Python: `client.admin.organization.usage.file_search_calls(*, start_time: int, api_key_ids: SequenceNotStr[str] | Omit = omit, bucket_width: Literal['1m', '1h', '1d'] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id', 'user_id', 'api_key_id', 'vector_store_id']] | Omit = omit, limit: int | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, user_ids: SequenceNotStr[str] | Omit = omit, vector_store_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageFileSearchCallsResponse`.

Erlang: `openai_admin_organization_usage:file_search_calls(Client, Params)` / `openai_admin_organization_usage:file_search_calls(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`api_key_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.api_key_ids`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1m', '1h', '1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id', 'user_id', 'api_key_id', 'vector_store_id']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|
|`user_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.user_ids`. Exported specs give Erlang field types.|
|`vector_store_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.vector_store_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_file_search_calls`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.file_search_calls(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:file_search_calls(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L676) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.images`

Get images usage details for the organization.. `GET /organization/usage/images`.

Python: `client.admin.organization.usage.images(*, start_time: int, api_key_ids: SequenceNotStr[str] | Omit = omit, bucket_width: Literal['1m', '1h', '1d'] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id', 'user_id', 'api_key_id', 'model', 'size', 'source']] | Omit = omit, limit: int | Omit = omit, models: SequenceNotStr[str] | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, sizes: List[Literal['256x256', '512x512', '1024x1024', '1792x1792', '1024x1792']] | Omit = omit, sources: List[Literal['image.generation', 'image.edit', 'image.variation']] | Omit = omit, user_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageImagesResponse`.

Erlang: `openai_admin_organization_usage:images(Client, Params)` / `openai_admin_organization_usage:images(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`api_key_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.api_key_ids`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1m', '1h', '1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id', 'user_id', 'api_key_id', 'model', 'size', 'source']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`models`|`SequenceNotStr[str] \| Omit`|omit; `Params.models`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|
|`sizes`|`List[Literal['256x256', '512x512', '1024x1024', '1792x1792', '1024x1792']] \| Omit`|omit; `Params.sizes`. Exported specs give Erlang field types.|
|`sources`|`List[Literal['image.generation', 'image.edit', 'image.variation']] \| Omit`|omit; `Params.sources`. Exported specs give Erlang field types.|
|`user_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.user_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_images`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.images(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:images(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L763) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.moderations`

Get moderations usage details for the organization.. `GET /organization/usage/moderations`.

Python: `client.admin.organization.usage.moderations(*, start_time: int, api_key_ids: SequenceNotStr[str] | Omit = omit, bucket_width: Literal['1m', '1h', '1d'] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id', 'user_id', 'api_key_id', 'model']] | Omit = omit, limit: int | Omit = omit, models: SequenceNotStr[str] | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, user_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageModerationsResponse`.

Erlang: `openai_admin_organization_usage:moderations(Client, Params)` / `openai_admin_organization_usage:moderations(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`api_key_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.api_key_ids`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1m', '1h', '1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id', 'user_id', 'api_key_id', 'model']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`models`|`SequenceNotStr[str] \| Omit`|omit; `Params.models`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|
|`user_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.user_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_moderations`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.moderations(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:moderations(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L860) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.vector_stores`

Get vector stores usage details for the organization.. `GET /organization/usage/vector_stores`.

Python: `client.admin.organization.usage.vector_stores(*, start_time: int, bucket_width: Literal['1m', '1h', '1d'] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id']] | Omit = omit, limit: int | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageVectorStoresResponse`.

Erlang: `openai_admin_organization_usage:vector_stores(Client, Params)` / `openai_admin_organization_usage:vector_stores(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1m', '1h', '1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_vector_stores`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.vector_stores(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:vector_stores(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L946) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.usage.web_search_calls`

Get web search calls usage details for the organization.. `GET /organization/usage/web_search_calls`.

Python: `client.admin.organization.usage.web_search_calls(*, start_time: int, api_key_ids: SequenceNotStr[str] | Omit = omit, bucket_width: Literal['1m', '1h', '1d'] | Omit = omit, context_levels: List[Literal['low', 'medium', 'high']] | Omit = omit, end_time: int | Omit = omit, group_by: List[Literal['project_id', 'user_id', 'api_key_id', 'model', 'context_level', 'api_source']] | Omit = omit, limit: int | Omit = omit, models: SequenceNotStr[str] | Omit = omit, page: str | Omit = omit, project_ids: SequenceNotStr[str] | Omit = omit, user_ids: SequenceNotStr[str] | Omit = omit, **options) -> UsageWebSearchCallsResponse`.

Erlang: `openai_admin_organization_usage:web_search_calls(Client, Params)` / `openai_admin_organization_usage:web_search_calls(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`start_time`|`int`|required; `Params.start_time`. Exported specs give Erlang field types.|
|`api_key_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.api_key_ids`. Exported specs give Erlang field types.|
|`bucket_width`|`Literal['1m', '1h', '1d'] \| Omit`|omit; `Params.bucket_width`. Exported specs give Erlang field types.|
|`context_levels`|`List[Literal['low', 'medium', 'high']] \| Omit`|omit; `Params.context_levels`. Exported specs give Erlang field types.|
|`end_time`|`int \| Omit`|omit; `Params.end_time`. Exported specs give Erlang field types.|
|`group_by`|`List[Literal['project_id', 'user_id', 'api_key_id', 'model', 'context_level', 'api_source']] \| Omit`|omit; `Params.group_by`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`models`|`SequenceNotStr[str] \| Omit`|omit; `Params.models`. Exported specs give Erlang field types.|
|`page`|`str \| Omit`|omit; `Params.page`. Exported specs give Erlang field types.|
|`project_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.project_ids`. Exported specs give Erlang field types.|
|`user_ids`|`SequenceNotStr[str] \| Omit`|omit; `Params.user_ids`. Exported specs give Erlang field types.|

Default result/cast: `admin_usage_web_search_calls`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.usage.web_search_calls(start_time=0)
```

```erlang
{ok,Value} = openai_admin_organization_usage:web_search_calls(Client, #{<<"start_time">> => 0}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/usage.py#L1020) · [Erlang source/spec](../src/resources/openai_admin_organization_usage.erl).

### `admin.organization.users.delete`

Deletes a user from the organization.. `DELETE /organization/users/{user_id}`.

Python: `client.admin.organization.users.delete(user_id: str, **options) -> UserDeleteResponse`.

Erlang: `openai_admin_organization_users:delete(Client, ID)` / `openai_admin_organization_users:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_users_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.users.delete(user_id='user_id')
```

```erlang
{ok,Value} = openai_admin_organization_users:delete(Client, <<"user_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/users/users.py#L207) · [Erlang source/spec](../src/resources/openai_admin_organization_users.erl).

### `admin.organization.users.list`

Lists all of the users in the organization.. `GET /organization/users`.

Python: `client.admin.organization.users.list(*, after: str | Omit = omit, emails: SequenceNotStr[str] | Omit = omit, limit: int | Omit = omit, **options) -> SyncConversationCursorPage[OrganizationUser]`.

Erlang: `openai_admin_organization_users:list(Client, Params)` / `openai_admin_organization_users:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`emails`|`SequenceNotStr[str] \| Omit`|omit; `Params.emails`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|

Default result/cast: `page (conversation_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.users.list()
```

```erlang
{ok,Value} = openai_admin_organization_users:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/users/users.py#L151) · [Erlang source/spec](../src/resources/openai_admin_organization_users.erl).

### `admin.organization.users.retrieve`

Retrieves a user by their identifier.. `GET /organization/users/{user_id}`.

Python: `client.admin.organization.users.retrieve(user_id: str, **options) -> OrganizationUser`.

Erlang: `openai_admin_organization_users:retrieve(Client, ID)` / `openai_admin_organization_users:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_users_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.users.retrieve(user_id='user_id')
```

```erlang
{ok,Value} = openai_admin_organization_users:retrieve(Client, <<"user_id">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/users/users.py#L56) · [Erlang source/spec](../src/resources/openai_admin_organization_users.erl).

### `admin.organization.users.update`

Modifies a user's role in the organization.. `POST /organization/users/{user_id}`.

Python: `client.admin.organization.users.update(user_id: str, *, developer_persona: Optional[str] | Omit = omit, role: Optional[str] | Omit = omit, role_id: Optional[str] | Omit = omit, technical_level: Optional[str] | Omit = omit, **options) -> OrganizationUser`.

Erlang: `openai_admin_organization_users:update(Client, ID, Params)` / `openai_admin_organization_users:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`developer_persona`|`Optional[str] \| Omit`|omit; `Params.developer_persona`. Exported specs give Erlang field types.|
|`role`|`Optional[str] \| Omit`|omit; `Params.role`. Exported specs give Erlang field types.|
|`role_id`|`Optional[str] \| Omit`|omit; `Params.role_id`. Exported specs give Erlang field types.|
|`technical_level`|`Optional[str] \| Omit`|omit; `Params.technical_level`. Exported specs give Erlang field types.|

Default result/cast: `admin_users_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.users.update(user_id='user_id')
```

```erlang
{ok,Value} = openai_admin_organization_users:update(Client, <<"user_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/users/users.py#L93) · [Erlang source/spec](../src/resources/openai_admin_organization_users.erl).

### `admin.organization.users.roles.create`

Assigns an organization role to a user within the organization.. `POST /organization/users/{user_id}/roles`.

Python: `client.admin.organization.users.roles.create(user_id: str, *, role_id: str, **options) -> RoleCreateResponse`.

Erlang: `openai_admin_organization_users_roles:create(Client, ID, Params)` / `openai_admin_organization_users_roles:create(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`role_id`|`str`|required; `Params.role_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_users_roles_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.users.roles.create(user_id='user_id', role_id='role_id')
```

```erlang
{ok,Value} = openai_admin_organization_users_roles:create(Client, <<"user_id">>, #{<<"role_id">> => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/users/roles.py#L46) · [Erlang source/spec](../src/resources/openai_admin_organization_users_roles.erl).

### `admin.organization.users.roles.delete`

Unassigns an organization role from a user within the organization.. `DELETE /organization/users/{user_id}/roles/{role_id}`.

Python: `client.admin.organization.users.roles.delete(role_id: str, *, user_id: str, **options) -> RoleDeleteResponse`.

Erlang: `openai_admin_organization_users_roles:delete(Client, IDs)` / `openai_admin_organization_users_roles:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_users_roles_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.users.roles.delete(role_id='role_id', user_id='user_id')
```

```erlang
{ok,Value} = openai_admin_organization_users_roles:delete(Client, #{user_id => <<"user_id">>, role_id => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/users/roles.py#L183) · [Erlang source/spec](../src/resources/openai_admin_organization_users_roles.erl).

### `admin.organization.users.roles.list`

Lists the organization roles assigned to a user within the organization.. `GET /organization/users/{user_id}/roles`.

Python: `client.admin.organization.users.roles.list(user_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncNextCursorPage[RoleListResponse]`.

Erlang: `openai_admin_organization_users_roles:list(Client, ID, Params)` / `openai_admin_organization_users_roles:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`user_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (next_cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.users.roles.list(user_id='user_id')
```

```erlang
{ok,Value} = openai_admin_organization_users_roles:list(Client, <<"user_id">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/users/roles.py#L127) · [Erlang source/spec](../src/resources/openai_admin_organization_users_roles.erl).

### `admin.organization.users.roles.retrieve`

Retrieves an organization role assigned to a user.. `GET /organization/users/{user_id}/roles/{role_id}`.

Python: `client.admin.organization.users.roles.retrieve(role_id: str, *, user_id: str, **options) -> RoleRetrieveResponse`.

Erlang: `openai_admin_organization_users_roles:retrieve(Client, IDs)` / `openai_admin_organization_users_roles:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`role_id`|`str`|required; `IDs.role_id`. Exported specs give Erlang field types.|
|`user_id`|`str`|required; `IDs.user_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_users_roles_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.users.roles.retrieve(role_id='role_id', user_id='user_id')
```

```erlang
{ok,Value} = openai_admin_organization_users_roles:retrieve(Client, #{user_id => <<"user_id">>, role_id => <<"role_id">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/users/roles.py#L87) · [Erlang source/spec](../src/resources/openai_admin_organization_users_roles.erl).

### `admin.organization.workload_identity_providers.create`

Register an OIDC provider for keyless project service-account authentication.. `POST /organization/workload_identity_providers`.

Python: `client.admin.organization.workload_identity_providers.create(*, audience: str, issuer: str, name: str, type: Literal['oidc'], attribute_transformations: Iterable[workload_identity_provider_create_params.AttributeTransformation] | Omit = omit, description: str | Omit = omit, enabled: bool | Omit = omit, verification: workload_identity_provider_create_params.Verification | Omit = omit, **options) -> WorkloadIdentityProvider`.

Erlang: `openai_admin_organization_workload_identity_providers:create(Client, Params)` / `openai_admin_organization_workload_identity_providers:create(Client, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`audience`|`str`|required; `Params.audience`. Exported specs give Erlang field types.|
|`issuer`|`str`|required; `Params.issuer`. Exported specs give Erlang field types.|
|`name`|`str`|required; `Params.name`. Exported specs give Erlang field types.|
|`type`|`Literal['oidc']`|required; `Params.type`. Exported specs give Erlang field types.|
|`attribute_transformations`|`Iterable[workload_identity_provider_create_params.AttributeTransformation] \| Omit`|omit; `Params.attribute_transformations`. Exported specs give Erlang field types.|
|`description`|`str \| Omit`|omit; `Params.description`. Exported specs give Erlang field types.|
|`enabled`|`bool \| Omit`|omit; `Params.enabled`. Exported specs give Erlang field types.|
|`verification`|`workload_identity_provider_create_params.Verification \| Omit`|omit; `Params.verification`. Exported specs give Erlang field types.|

Default result/cast: `admin_workload_identity_providers_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.workload_identity_providers.create(audience='x', issuer='x', name='x', type='oidc')
```

```erlang
{ok,Value} = openai_admin_organization_workload_identity_providers:create(Client, #{<<"audience">> => <<"x">>, <<"issuer">> => <<"x">>, <<"name">> => <<"x">>, <<"type">> => <<"oidc">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/workload_identity_providers/workload_identity_providers.py#L61) · [Erlang source/spec](../src/resources/openai_admin_organization_workload_identity_providers.erl).

### `admin.organization.workload_identity_providers.delete`

Delete a provider after deleting all its federation rules.. `DELETE /organization/workload_identity_providers/{workload_identity_provider_id}`.

Python: `client.admin.organization.workload_identity_providers.delete(workload_identity_provider_id: str, **options) -> WorkloadIdentityProviderDeleted`.

Erlang: `openai_admin_organization_workload_identity_providers:delete(Client, ID)` / `openai_admin_organization_workload_identity_providers:delete(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`workload_identity_provider_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_workload_identity_providers_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.workload_identity_providers.delete(workload_identity_provider_id='x')
```

```erlang
{ok,Value} = openai_admin_organization_workload_identity_providers:delete(Client, <<"x">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/workload_identity_providers/workload_identity_providers.py#L267) · [Erlang source/spec](../src/resources/openai_admin_organization_workload_identity_providers.erl).

### `admin.organization.workload_identity_providers.list`

List OIDC providers in the authenticated Admin API key's organization.. `GET /organization/workload_identity_providers`.

Python: `client.admin.organization.workload_identity_providers.list(*, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, **options) -> SyncCursorPage[WorkloadIdentityProvider]`.

Erlang: `openai_admin_organization_workload_identity_providers:list(Client, Params)` / `openai_admin_organization_workload_identity_providers:list(Client, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|

Default result/cast: `page (cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.workload_identity_providers.list()
```

```erlang
{ok,Value} = openai_admin_organization_workload_identity_providers:list(Client, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/workload_identity_providers/workload_identity_providers.py#L221) · [Erlang source/spec](../src/resources/openai_admin_organization_workload_identity_providers.erl).

### `admin.organization.workload_identity_providers.retrieve`

Retrieve an OIDC provider in the authenticated organization.. `GET /organization/workload_identity_providers/{workload_identity_provider_id}`.

Python: `client.admin.organization.workload_identity_providers.retrieve(workload_identity_provider_id: str, **options) -> WorkloadIdentityProvider`.

Erlang: `openai_admin_organization_workload_identity_providers:retrieve(Client, ID)` / `openai_admin_organization_workload_identity_providers:retrieve(Client, ID, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`workload_identity_provider_id`|`str`|required; `ID`. Exported specs give Erlang field types.|

Default result/cast: `admin_workload_identity_providers_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.workload_identity_providers.retrieve(workload_identity_provider_id='x')
```

```erlang
{ok,Value} = openai_admin_organization_workload_identity_providers:retrieve(Client, <<"x">>).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/workload_identity_providers/workload_identity_providers.py#L117) · [Erlang source/spec](../src/resources/openai_admin_organization_workload_identity_providers.erl).

### `admin.organization.workload_identity_providers.update`

Update supplied provider fields, preserving omitted fields.. `POST /organization/workload_identity_providers/{workload_identity_provider_id}`.

Python: `client.admin.organization.workload_identity_providers.update(workload_identity_provider_id: str, *, attribute_transformations: Iterable[workload_identity_provider_update_params.AttributeTransformation] | Omit = omit, audience: str | Omit = omit, description: Optional[str] | Omit = omit, enabled: bool | Omit = omit, issuer: str | Omit = omit, name: str | Omit = omit, verification: workload_identity_provider_update_params.Verification | Omit = omit, **options) -> WorkloadIdentityProvider`.

Erlang: `openai_admin_organization_workload_identity_providers:update(Client, ID, Params)` / `openai_admin_organization_workload_identity_providers:update(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`workload_identity_provider_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`attribute_transformations`|`Iterable[workload_identity_provider_update_params.AttributeTransformation] \| Omit`|omit; `Params.attribute_transformations`. Exported specs give Erlang field types.|
|`audience`|`str \| Omit`|omit; `Params.audience`. Exported specs give Erlang field types.|
|`description`|`Optional[str] \| Omit`|omit; `Params.description`. Exported specs give Erlang field types.|
|`enabled`|`bool \| Omit`|omit; `Params.enabled`. Exported specs give Erlang field types.|
|`issuer`|`str \| Omit`|omit; `Params.issuer`. Exported specs give Erlang field types.|
|`name`|`str \| Omit`|omit; `Params.name`. Exported specs give Erlang field types.|
|`verification`|`workload_identity_provider_update_params.Verification \| Omit`|omit; `Params.verification`. Exported specs give Erlang field types.|

Default result/cast: `admin_workload_identity_providers_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.workload_identity_providers.update(workload_identity_provider_id='x')
```

```erlang
{ok,Value} = openai_admin_organization_workload_identity_providers:update(Client, <<"x">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/workload_identity_providers/workload_identity_providers.py#L159) · [Erlang source/spec](../src/resources/openai_admin_organization_workload_identity_providers.erl).

### `admin.organization.workload_identity_providers.federation_rules.create`

Bind verified token attributes to an existing project service account.. `POST /organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules`.

Python: `client.admin.organization.workload_identity_providers.federation_rules.create(workload_identity_provider_id: str, *, attribute_matchers: Dict[str, Union[str, bool, Union[int, float]]], project_id: str, service_account_id: str, description: str | Omit = omit, enabled: bool | Omit = omit, name: str | Omit = omit, permissions: federation_rule_create_params.Permissions | Omit = omit, **options) -> FederationRule`.

Erlang: `openai_admin_organization_workload_identity_providers_federation_rules:create(Client, ID, Params)` / `openai_admin_organization_workload_identity_providers_federation_rules:create(Client, ID, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`workload_identity_provider_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`attribute_matchers`|`Dict[str, Union[str, bool, Union[int, float]]]`|required; `Params.attribute_matchers`. Exported specs give Erlang field types.|
|`project_id`|`str`|required; `Params.project_id`. Exported specs give Erlang field types.|
|`service_account_id`|`str`|required; `Params.service_account_id`. Exported specs give Erlang field types.|
|`description`|`str \| Omit`|omit; `Params.description`. Exported specs give Erlang field types.|
|`enabled`|`bool \| Omit`|omit; `Params.enabled`. Exported specs give Erlang field types.|
|`name`|`str \| Omit`|omit; `Params.name`. Exported specs give Erlang field types.|
|`permissions`|`federation_rule_create_params.Permissions \| Omit`|omit; `Params.permissions`. Exported specs give Erlang field types.|

Default result/cast: `admin_workload_identity_providers_federation_rules_create`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.workload_identity_providers.federation_rules.create(workload_identity_provider_id='x', attribute_matchers={'foo': 'string'}, project_id='x', service_account_id='x')
```

```erlang
{ok,Value} = openai_admin_organization_workload_identity_providers_federation_rules:create(Client, <<"x">>, #{<<"attribute_matchers">> => #{<<"foo">> => <<"string">>}, <<"project_id">> => <<"x">>, <<"service_account_id">> => <<"x">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/workload_identity_providers/federation_rules.py#L49) · [Erlang source/spec](../src/resources/openai_admin_organization_workload_identity_providers_federation_rules.erl).

### `admin.organization.workload_identity_providers.federation_rules.delete`

Delete a federation rule to a project service account.. `DELETE /organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules/{workload_identity_federation_rule_id}`.

Python: `client.admin.organization.workload_identity_providers.federation_rules.delete(workload_identity_federation_rule_id: str, *, workload_identity_provider_id: str, **options) -> FederationRuleDeleted`.

Erlang: `openai_admin_organization_workload_identity_providers_federation_rules:delete(Client, IDs)` / `openai_admin_organization_workload_identity_providers_federation_rules:delete(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`workload_identity_federation_rule_id`|`str`|required; `IDs.workload_identity_federation_rule_id`. Exported specs give Erlang field types.|
|`workload_identity_provider_id`|`str`|required; `IDs.workload_identity_provider_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_workload_identity_providers_federation_rules_delete`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.workload_identity_providers.federation_rules.delete(workload_identity_federation_rule_id='x', workload_identity_provider_id='x')
```

```erlang
{ok,Value} = openai_admin_organization_workload_identity_providers_federation_rules:delete(Client, #{workload_identity_provider_id => <<"x">>, workload_identity_federation_rule_id => <<"x">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/workload_identity_providers/federation_rules.py#L277) · [Erlang source/spec](../src/resources/openai_admin_organization_workload_identity_providers_federation_rules.erl).

### `admin.organization.workload_identity_providers.federation_rules.list`

List the provider's federation rules to project service accounts.. `GET /organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules`.

Python: `client.admin.organization.workload_identity_providers.federation_rules.list(workload_identity_provider_id: str, *, after: str | Omit = omit, limit: int | Omit = omit, order: Literal['asc', 'desc'] | Omit = omit, service_account_id: str | Omit = omit, **options) -> SyncCursorPage[FederationRule]`.

Erlang: `openai_admin_organization_workload_identity_providers_federation_rules:list(Client, ID, Params)` / `openai_admin_organization_workload_identity_providers_federation_rules:list(Client, ID, Params, Options)` → `{ok,Page | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`workload_identity_provider_id`|`str`|required; `ID`. Exported specs give Erlang field types.|
|`after`|`str \| Omit`|omit; `Params.after`. Exported specs give Erlang field types.|
|`limit`|`int \| Omit`|omit; `Params.limit`. Exported specs give Erlang field types.|
|`order`|`Literal['asc', 'desc'] \| Omit`|omit; `Params.order`. Exported specs give Erlang field types.|
|`service_account_id`|`str \| Omit`|omit; `Params.service_account_id`. Exported specs give Erlang field types.|

Default result/cast: `page (cursor)`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.workload_identity_providers.federation_rules.list(workload_identity_provider_id='x')
```

```erlang
{ok,Value} = openai_admin_organization_workload_identity_providers_federation_rules:list(Client, <<"x">>, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/workload_identity_providers/federation_rules.py#L221) · [Erlang source/spec](../src/resources/openai_admin_organization_workload_identity_providers_federation_rules.erl).

### `admin.organization.workload_identity_providers.federation_rules.retrieve`

Retrieve a federation rule owned by the authenticated organization and provider.. `GET /organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules/{workload_identity_federation_rule_id}`.

Python: `client.admin.organization.workload_identity_providers.federation_rules.retrieve(workload_identity_federation_rule_id: str, *, workload_identity_provider_id: str, **options) -> FederationRule`.

Erlang: `openai_admin_organization_workload_identity_providers_federation_rules:retrieve(Client, IDs)` / `openai_admin_organization_workload_identity_providers_federation_rules:retrieve(Client, IDs, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`workload_identity_federation_rule_id`|`str`|required; `IDs.workload_identity_federation_rule_id`. Exported specs give Erlang field types.|
|`workload_identity_provider_id`|`str`|required; `IDs.workload_identity_provider_id`. Exported specs give Erlang field types.|

Default result/cast: `admin_workload_identity_providers_federation_rules_retrieve`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.workload_identity_providers.federation_rules.retrieve(workload_identity_federation_rule_id='x', workload_identity_provider_id='x')
```

```erlang
{ok,Value} = openai_admin_organization_workload_identity_providers_federation_rules:retrieve(Client, #{workload_identity_provider_id => <<"x">>, workload_identity_federation_rule_id => <<"x">>}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/workload_identity_providers/federation_rules.py#L110) · [Erlang source/spec](../src/resources/openai_admin_organization_workload_identity_providers_federation_rules.erl).

### `admin.organization.workload_identity_providers.federation_rules.update`

Update supplied matcher, permission, metadata, or enabled fields.. `POST /organization/workload_identity_providers/{workload_identity_provider_id}/federation_rules/{workload_identity_federation_rule_id}`.

Python: `client.admin.organization.workload_identity_providers.federation_rules.update(workload_identity_federation_rule_id: str, *, workload_identity_provider_id: str, attribute_matchers: Dict[str, Union[str, bool, Union[int, float]]] | Omit = omit, description: Optional[str] | Omit = omit, enabled: bool | Omit = omit, name: Optional[str] | Omit = omit, permissions: federation_rule_update_params.Permissions | Omit = omit, **options) -> FederationRule`.

Erlang: `openai_admin_organization_workload_identity_providers_federation_rules:update(Client, IDs, Params)` / `openai_admin_organization_workload_identity_providers_federation_rules:update(Client, IDs, Params, Options)` → `{ok,Response | binary() | RawResponse | Body}` or `{error,Error}`.

| Argument | Reference type | Presence/default and Erlang position |
|---|---|---|
|`workload_identity_federation_rule_id`|`str`|required; `IDs.workload_identity_federation_rule_id`. Exported specs give Erlang field types.|
|`workload_identity_provider_id`|`str`|required; `IDs.workload_identity_provider_id`. Exported specs give Erlang field types.|
|`attribute_matchers`|`Dict[str, Union[str, bool, Union[int, float]]] \| Omit`|omit; `Params.attribute_matchers`. Exported specs give Erlang field types.|
|`description`|`Optional[str] \| Omit`|omit; `Params.description`. Exported specs give Erlang field types.|
|`enabled`|`bool \| Omit`|omit; `Params.enabled`. Exported specs give Erlang field types.|
|`name`|`Optional[str] \| Omit`|omit; `Params.name`. Exported specs give Erlang field types.|
|`permissions`|`federation_rule_update_params.Permissions \| Omit`|omit; `Params.permissions`. Exported specs give Erlang field types.|

Default result/cast: `admin_workload_identity_providers_federation_rules_update`. Admin-only; no implicit remote workflow. Shared lifecycle/serialization differences apply; no built-in cloud/policy validation.

```python
value = client.admin.organization.workload_identity_providers.federation_rules.update(workload_identity_federation_rule_id='x', workload_identity_provider_id='x')
```

```erlang
{ok,Value} = openai_admin_organization_workload_identity_providers_federation_rules:update(Client, #{workload_identity_provider_id => <<"x">>, workload_identity_federation_rule_id => <<"x">>}, #{}).
```

[Pinned source](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/admin/organization/workload_identity_providers/federation_rules.py#L158) · [Erlang source/spec](../src/resources/openai_admin_organization_workload_identity_providers_federation_rules.erl).

## Public helpers

See the [helper usage reference](HELPERS.md) for request composition, stopping,
Options restrictions and local/remote ownership. Direct resource operations and
common primitives remain in [API.md](API.md); basic parse/pull accessors are not
resource workflows solely because of their names.

### Resource helpers (16 of the 160 groups)

These compose the direct methods above or add local parsing/accumulation. Their
full signatures, parameters and paired examples follow; they are not extra
endpoints. Every HTTP operation inherits its own Client/request timeout/retry
policy. Poll loops/workflows do not add automatic remote rollback or hidden
inference. Source links identify the public facade; its internal implementation
functions are not additional public APIs.

| Namespace | Methods |
|---|---|
| [beta.chat.completions](#betachatcompletions-helpers) | [parse](#betachatcompletionsparse) |
| [chat.completions](#chatcompletions-helpers) | [parse](#chatcompletionsparse), [stream](#chatcompletionsstream) |
| [files](#files-helpers) | [wait_for_processing](#fileswait_for_processing) |
| [responses](#responses-helpers) | [parse](#responsesparse), [stream](#responsesstream) |
| [uploads](#uploads-helpers) | [upload_file_chunked](#uploadsupload_file_chunked) |
| [vector_stores.file_batches](#vector_storesfile_batches-helpers) | [poll](#vector_storesfile_batchespoll), [create_and_poll](#vector_storesfile_batchescreate_and_poll), [upload_and_poll](#vector_storesfile_batchesupload_and_poll) |
| [vector_stores.files](#vector_storesfiles-helpers) | [poll](#vector_storesfilespoll), [create_and_poll](#vector_storesfilescreate_and_poll), [upload](#vector_storesfilesupload), [upload_and_poll](#vector_storesfilesupload_and_poll) |
| [videos](#videos-helpers) | [create_and_poll](#videoscreate_and_poll), [poll](#videospoll) |

### beta.chat.completions helpers

#### beta.chat.completions.parse

Create and validate beta.chat.completions using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/chat/completions`, same parsing implementation as chat.completions.parse; beta is an alias, not another endpoint.
- **Repeated requests:** One base request; no parse-time repeat HTTP. Normal validation happens before return; parsed-raw buffers before return, validates lazily, caches success only.
- **Stop:** Return parsed result or HTTP/validation error.
- **Ownership/cleanup:** Normal immutable result needs no release; parsed-raw/Body must be released. Validators do not execute tools.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/chat/completions`.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/chat/completions/completions.py#L91) · [Erlang source/spec](../src/resources/openai_beta_chat_completions.erl#L16).

```text
client.beta.chat.completions.parse(*, messages: Iterable[ChatCompletionMessageParam], model: Union[str, ChatModel], audio: Optional[ChatCompletionAudioParam] | Omit = omit, response_format: type[ResponseFormatT] | Omit = omit, frequency_penalty: Optional[float] | Omit = omit, function_call: completion_create_params.FunctionCall | Omit = omit, functions: Iterable[completion_create_params.Function] | Omit = omit, logit_bias: Optional[Dict[str, int]] | Omit = omit, logprobs: Optional[bool] | Omit = omit, max_completion_tokens: Optional[int] | Omit = omit, max_tokens: Optional[int] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, modalities: Optional[List[Literal['text', 'audio']]] | Omit = omit, moderation: Optional[completion_create_params.Moderation] | Omit = omit, n: Optional[int] | Omit = omit, parallel_tool_calls: bool | Omit = omit, prediction: Optional[ChatCompletionPredictionContentParam] | Omit = omit, presence_penalty: Optional[float] | Omit = omit, prompt_cache_key: Optional[str] | Omit = omit, prompt_cache_options: completion_create_params.PromptCacheOptions | Omit = omit, prompt_cache_retention: Optional[Literal['in_memory', '24h']] | Omit = omit, reasoning_effort: Optional[ReasoningEffort] | Omit = omit, safety_identifier: Optional[str] | Omit = omit, seed: Optional[int] | Omit = omit, service_tier: Optional[Literal['auto', 'default', 'flex', 'scale', 'priority', 'fast']] | Omit = omit, stop: Union[str, SequenceNotStr[str], None] | Omit = omit, store: Optional[bool] | Omit = omit, stream_options: Optional[ChatCompletionStreamOptionsParam] | Omit = omit, temperature: Optional[float] | Omit = omit, tool_choice: ChatCompletionToolChoiceOptionParam | Omit = omit, tools: Iterable[ChatCompletionToolUnionParam] | Omit = omit, top_logprobs: Optional[int] | Omit = omit, top_p: Optional[float] | Omit = omit, user: str | Omit = omit, verbosity: Optional[Literal['low', 'medium', 'high']] | Omit = omit, web_search_options: completion_create_params.WebSearchOptions | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ParsedChatCompletion[ResponseFormatT]
```

```erlang
-spec parse(openai:client(), openai_chat_completions:parse_params()) ->
               openai_parsing:result().
-spec parse(openai:client(),
            openai_chat_completions:parse_params(),
            openai_chat_completions:parse_options()) ->
               openai_parsing:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `messages`: `Iterable[ChatCompletionMessageParam]` | `required` | `Params.messages` |
| `model`: `Union[str, ChatModel]` | `required` | `Params.model` |
| `audio`: `Optional[ChatCompletionAudioParam] \| Omit` | `omit` | `Params.audio` |
| `response_format`: `type[ResponseFormatT] \| Omit` | `omit` | `Params.response_format; typed helpers use schema + application validator` |
| `frequency_penalty`: `Optional[float] \| Omit` | `omit` | `Params.frequency_penalty` |
| `function_call`: `completion_create_params.FunctionCall \| Omit` | `omit` | `Params.function_call` |
| `functions`: `Iterable[completion_create_params.Function] \| Omit` | `omit` | `Params.functions` |
| `logit_bias`: `Optional[Dict[str, int]] \| Omit` | `omit` | `Params.logit_bias` |
| `logprobs`: `Optional[bool] \| Omit` | `omit` | `Params.logprobs` |
| `max_completion_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_completion_tokens` |
| `max_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_tokens` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `modalities`: `Optional[List[Literal['text', 'audio']]] \| Omit` | `omit` | `Params.modalities` |
| `moderation`: `Optional[completion_create_params.Moderation] \| Omit` | `omit` | `Params.moderation` |
| `n`: `Optional[int] \| Omit` | `omit` | `Params.n` |
| `parallel_tool_calls`: `bool \| Omit` | `omit` | `Params.parallel_tool_calls` |
| `prediction`: `Optional[ChatCompletionPredictionContentParam] \| Omit` | `omit` | `Params.prediction` |
| `presence_penalty`: `Optional[float] \| Omit` | `omit` | `Params.presence_penalty` |
| `prompt_cache_key`: `Optional[str] \| Omit` | `omit` | `Params.prompt_cache_key` |
| `prompt_cache_options`: `completion_create_params.PromptCacheOptions \| Omit` | `omit` | `Params.prompt_cache_options` |
| `prompt_cache_retention`: `Optional[Literal['in_memory', '24h']] \| Omit` | `omit` | `Params.prompt_cache_retention` |
| `reasoning_effort`: `Optional[ReasoningEffort] \| Omit` | `omit` | `Params.reasoning_effort` |
| `safety_identifier`: `Optional[str] \| Omit` | `omit` | `Params.safety_identifier` |
| `seed`: `Optional[int] \| Omit` | `omit` | `Params.seed` |
| `service_tier`: `Optional[Literal['auto', 'default', 'flex', 'scale', 'priority', 'fast']] \| Omit` | `omit` | `Params.service_tier` |
| `stop`: `Union[str, SequenceNotStr[str], None] \| Omit` | `omit` | `Params.stop` |
| `store`: `Optional[bool] \| Omit` | `omit` | `Params.store` |
| `stream_options`: `Optional[ChatCompletionStreamOptionsParam] \| Omit` | `omit` | `Params.stream_options` |
| `temperature`: `Optional[float] \| Omit` | `omit` | `Params.temperature` |
| `tool_choice`: `ChatCompletionToolChoiceOptionParam \| Omit` | `omit` | `Params.tool_choice` |
| `tools`: `Iterable[ChatCompletionToolUnionParam] \| Omit` | `omit` | `Params.tools` |
| `top_logprobs`: `Optional[int] \| Omit` | `omit` | `Params.top_logprobs` |
| `top_p`: `Optional[float] \| Omit` | `omit` | `Params.top_p` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `verbosity`: `Optional[Literal['low', 'medium', 'high']] \| Omit` | `omit` | `Params.verbosity` |
| `web_search_options`: `completion_create_params.WebSearchOptions \| Omit` | `omit` | `Params.web_search_options` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `parsed_chat_completion`, subject to non-strict native/text fallback. Python result: `ParsedChatCompletion[ResponseFormatT]`.

**Modes:** the `response_mode` option: `parsed_chat_completion` (default), `{raw, parsed_chat_completion}` or `{body, parsed_chat_completion}`. Parsed-raw returns buffered Body, not an older raw Response.

**Mapping / differences:** Erlang schema + application validator replaces Python model-class parsing; parsed-raw uses buffered Body and lazy cached successful parse.

```python
result = client.beta.chat.completions.parse(**params, **options)
```

```erlang
Result = openai_beta_chat_completions:parse(Client, Params, Options).
```

### chat.completions helpers

#### chat.completions.parse

Create and validate chat.completions using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/chat/completions`, then local schema/application-validator parsing.
- **Repeated requests:** One base request; repeated successful parsed-raw parse uses cached value, failed validation can be retried locally without HTTP.
- **Stop:** Return parsed completion or safe HTTP/parser/validator error.
- **Ownership/cleanup:** Caller releases parsed-raw/Body in try/after; materialized values survive release; no stored-object deletion.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/chat/completions`.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/chat/completions/completions.py#L91) · [Erlang source/spec](../src/resources/openai_chat_completions.erl#L52).

```text
client.chat.completions.parse(*, messages: Iterable[ChatCompletionMessageParam], model: Union[str, ChatModel], audio: Optional[ChatCompletionAudioParam] | Omit = omit, response_format: type[ResponseFormatT] | Omit = omit, frequency_penalty: Optional[float] | Omit = omit, function_call: completion_create_params.FunctionCall | Omit = omit, functions: Iterable[completion_create_params.Function] | Omit = omit, logit_bias: Optional[Dict[str, int]] | Omit = omit, logprobs: Optional[bool] | Omit = omit, max_completion_tokens: Optional[int] | Omit = omit, max_tokens: Optional[int] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, modalities: Optional[List[Literal['text', 'audio']]] | Omit = omit, moderation: Optional[completion_create_params.Moderation] | Omit = omit, n: Optional[int] | Omit = omit, parallel_tool_calls: bool | Omit = omit, prediction: Optional[ChatCompletionPredictionContentParam] | Omit = omit, presence_penalty: Optional[float] | Omit = omit, prompt_cache_key: Optional[str] | Omit = omit, prompt_cache_options: completion_create_params.PromptCacheOptions | Omit = omit, prompt_cache_retention: Optional[Literal['in_memory', '24h']] | Omit = omit, reasoning_effort: Optional[ReasoningEffort] | Omit = omit, safety_identifier: Optional[str] | Omit = omit, seed: Optional[int] | Omit = omit, service_tier: Optional[Literal['auto', 'default', 'flex', 'scale', 'priority', 'fast']] | Omit = omit, stop: Union[str, SequenceNotStr[str], None] | Omit = omit, store: Optional[bool] | Omit = omit, stream_options: Optional[ChatCompletionStreamOptionsParam] | Omit = omit, temperature: Optional[float] | Omit = omit, tool_choice: ChatCompletionToolChoiceOptionParam | Omit = omit, tools: Iterable[ChatCompletionToolUnionParam] | Omit = omit, top_logprobs: Optional[int] | Omit = omit, top_p: Optional[float] | Omit = omit, user: str | Omit = omit, verbosity: Optional[Literal['low', 'medium', 'high']] | Omit = omit, web_search_options: completion_create_params.WebSearchOptions | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ParsedChatCompletion[ResponseFormatT]
```

```erlang
-spec parse(openai:client(), parse_params()) -> openai_parsing:result().
-spec parse(openai:client(), parse_params(), parse_options()) ->
               openai_parsing:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `messages`: `Iterable[ChatCompletionMessageParam]` | `required` | `Params.messages` |
| `model`: `Union[str, ChatModel]` | `required` | `Params.model` |
| `audio`: `Optional[ChatCompletionAudioParam] \| Omit` | `omit` | `Params.audio` |
| `response_format`: `type[ResponseFormatT] \| Omit` | `omit` | `Params.response_format; typed helpers use schema + application validator` |
| `frequency_penalty`: `Optional[float] \| Omit` | `omit` | `Params.frequency_penalty` |
| `function_call`: `completion_create_params.FunctionCall \| Omit` | `omit` | `Params.function_call` |
| `functions`: `Iterable[completion_create_params.Function] \| Omit` | `omit` | `Params.functions` |
| `logit_bias`: `Optional[Dict[str, int]] \| Omit` | `omit` | `Params.logit_bias` |
| `logprobs`: `Optional[bool] \| Omit` | `omit` | `Params.logprobs` |
| `max_completion_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_completion_tokens` |
| `max_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_tokens` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `modalities`: `Optional[List[Literal['text', 'audio']]] \| Omit` | `omit` | `Params.modalities` |
| `moderation`: `Optional[completion_create_params.Moderation] \| Omit` | `omit` | `Params.moderation` |
| `n`: `Optional[int] \| Omit` | `omit` | `Params.n` |
| `parallel_tool_calls`: `bool \| Omit` | `omit` | `Params.parallel_tool_calls` |
| `prediction`: `Optional[ChatCompletionPredictionContentParam] \| Omit` | `omit` | `Params.prediction` |
| `presence_penalty`: `Optional[float] \| Omit` | `omit` | `Params.presence_penalty` |
| `prompt_cache_key`: `Optional[str] \| Omit` | `omit` | `Params.prompt_cache_key` |
| `prompt_cache_options`: `completion_create_params.PromptCacheOptions \| Omit` | `omit` | `Params.prompt_cache_options` |
| `prompt_cache_retention`: `Optional[Literal['in_memory', '24h']] \| Omit` | `omit` | `Params.prompt_cache_retention` |
| `reasoning_effort`: `Optional[ReasoningEffort] \| Omit` | `omit` | `Params.reasoning_effort` |
| `safety_identifier`: `Optional[str] \| Omit` | `omit` | `Params.safety_identifier` |
| `seed`: `Optional[int] \| Omit` | `omit` | `Params.seed` |
| `service_tier`: `Optional[Literal['auto', 'default', 'flex', 'scale', 'priority', 'fast']] \| Omit` | `omit` | `Params.service_tier` |
| `stop`: `Union[str, SequenceNotStr[str], None] \| Omit` | `omit` | `Params.stop` |
| `store`: `Optional[bool] \| Omit` | `omit` | `Params.store` |
| `stream_options`: `Optional[ChatCompletionStreamOptionsParam] \| Omit` | `omit` | `Params.stream_options` |
| `temperature`: `Optional[float] \| Omit` | `omit` | `Params.temperature` |
| `tool_choice`: `ChatCompletionToolChoiceOptionParam \| Omit` | `omit` | `Params.tool_choice` |
| `tools`: `Iterable[ChatCompletionToolUnionParam] \| Omit` | `omit` | `Params.tools` |
| `top_logprobs`: `Optional[int] \| Omit` | `omit` | `Params.top_logprobs` |
| `top_p`: `Optional[float] \| Omit` | `omit` | `Params.top_p` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `verbosity`: `Optional[Literal['low', 'medium', 'high']] \| Omit` | `omit` | `Params.verbosity` |
| `web_search_options`: `completion_create_params.WebSearchOptions \| Omit` | `omit` | `Params.web_search_options` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `parsed_chat_completion`, subject to non-strict native/text fallback. Python result: `ParsedChatCompletion[ResponseFormatT]`.

**Modes:** the `response_mode` option: `parsed_chat_completion` (default), `{raw, parsed_chat_completion}` or `{body, parsed_chat_completion}`. Parsed-raw returns buffered Body, not an older raw Response.

**Mapping / differences:** Erlang schema + application validator replaces Python model-class parsing; parsed-raw uses buffered Body and lazy cached successful parse.

```python
result = client.chat.completions.parse(**params, **options)
```

```erlang
Result = openai_chat_completions:parse(Client, Params, Options).
```

#### chat.completions.stream

Open a high-level stream for chat.completions using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/chat/completions` with streaming, then local Chat accumulator on the existing Stream.
- **Repeated requests:** One opening request; next/until_done/final helpers pull the same cursor, never reconnect or replay.
- **Stop:** eos/EOF or transport/decode/processing error, limits, timeout, explicit close or lifecycle cancellation; final helper parses accumulated snapshot.
- **Ownership/cleanup:** Owner owns cursor; close in try/after; errors/consumer exceptions use existing confirmed cleanup; no tool execution or automatic remote deletion.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/chat/completions`.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/chat/completions/completions.py#L220) · [Erlang source/spec](../src/resources/openai_chat_completions.erl#L151).

```text
client.chat.completions.stream(*, messages: Iterable[ChatCompletionMessageParam], model: Union[str, ChatModel], audio: Optional[ChatCompletionAudioParam] | Omit = omit, response_format: completion_create_params.ResponseFormat | type[ResponseFormatT] | Omit = omit, frequency_penalty: Optional[float] | Omit = omit, function_call: completion_create_params.FunctionCall | Omit = omit, functions: Iterable[completion_create_params.Function] | Omit = omit, logit_bias: Optional[Dict[str, int]] | Omit = omit, logprobs: Optional[bool] | Omit = omit, max_completion_tokens: Optional[int] | Omit = omit, max_tokens: Optional[int] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, modalities: Optional[List[Literal['text', 'audio']]] | Omit = omit, moderation: Optional[completion_create_params.Moderation] | Omit = omit, n: Optional[int] | Omit = omit, parallel_tool_calls: bool | Omit = omit, prediction: Optional[ChatCompletionPredictionContentParam] | Omit = omit, presence_penalty: Optional[float] | Omit = omit, prompt_cache_key: Optional[str] | Omit = omit, prompt_cache_options: completion_create_params.PromptCacheOptions | Omit = omit, prompt_cache_retention: Optional[Literal['in_memory', '24h']] | Omit = omit, reasoning_effort: Optional[ReasoningEffort] | Omit = omit, safety_identifier: Optional[str] | Omit = omit, seed: Optional[int] | Omit = omit, service_tier: Optional[Literal['auto', 'default', 'flex', 'scale', 'priority', 'fast']] | Omit = omit, stop: Union[str, SequenceNotStr[str], None] | Omit = omit, store: Optional[bool] | Omit = omit, stream_options: Optional[ChatCompletionStreamOptionsParam] | Omit = omit, temperature: Optional[float] | Omit = omit, tool_choice: ChatCompletionToolChoiceOptionParam | Omit = omit, tools: Iterable[ChatCompletionToolUnionParam] | Omit = omit, top_logprobs: Optional[int] | Omit = omit, top_p: Optional[float] | Omit = omit, user: str | Omit = omit, verbosity: Optional[Literal['low', 'medium', 'high']] | Omit = omit, web_search_options: completion_create_params.WebSearchOptions | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ChatCompletionStreamManager[ResponseFormatT]
```

```erlang
-spec stream(openai:client(), map()) ->
                {ok, openai_stream:stream()} | {error, openai:error()}.
-spec stream(openai:client(), map(), options()) ->
                {ok, openai_stream:stream()} | {error, openai:error()}.
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `messages`: `Iterable[ChatCompletionMessageParam]` | `required` | `Params.messages` |
| `model`: `Union[str, ChatModel]` | `required` | `Params.model` |
| `audio`: `Optional[ChatCompletionAudioParam] \| Omit` | `omit` | `Params.audio` |
| `response_format`: `completion_create_params.ResponseFormat \| type[ResponseFormatT] \| Omit` | `omit` | `Params.response_format; typed helpers use schema + application validator` |
| `frequency_penalty`: `Optional[float] \| Omit` | `omit` | `Params.frequency_penalty` |
| `function_call`: `completion_create_params.FunctionCall \| Omit` | `omit` | `Params.function_call` |
| `functions`: `Iterable[completion_create_params.Function] \| Omit` | `omit` | `Params.functions` |
| `logit_bias`: `Optional[Dict[str, int]] \| Omit` | `omit` | `Params.logit_bias` |
| `logprobs`: `Optional[bool] \| Omit` | `omit` | `Params.logprobs` |
| `max_completion_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_completion_tokens` |
| `max_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_tokens` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `modalities`: `Optional[List[Literal['text', 'audio']]] \| Omit` | `omit` | `Params.modalities` |
| `moderation`: `Optional[completion_create_params.Moderation] \| Omit` | `omit` | `Params.moderation` |
| `n`: `Optional[int] \| Omit` | `omit` | `Params.n` |
| `parallel_tool_calls`: `bool \| Omit` | `omit` | `Params.parallel_tool_calls` |
| `prediction`: `Optional[ChatCompletionPredictionContentParam] \| Omit` | `omit` | `Params.prediction` |
| `presence_penalty`: `Optional[float] \| Omit` | `omit` | `Params.presence_penalty` |
| `prompt_cache_key`: `Optional[str] \| Omit` | `omit` | `Params.prompt_cache_key` |
| `prompt_cache_options`: `completion_create_params.PromptCacheOptions \| Omit` | `omit` | `Params.prompt_cache_options` |
| `prompt_cache_retention`: `Optional[Literal['in_memory', '24h']] \| Omit` | `omit` | `Params.prompt_cache_retention` |
| `reasoning_effort`: `Optional[ReasoningEffort] \| Omit` | `omit` | `Params.reasoning_effort` |
| `safety_identifier`: `Optional[str] \| Omit` | `omit` | `Params.safety_identifier` |
| `seed`: `Optional[int] \| Omit` | `omit` | `Params.seed` |
| `service_tier`: `Optional[Literal['auto', 'default', 'flex', 'scale', 'priority', 'fast']] \| Omit` | `omit` | `Params.service_tier` |
| `stop`: `Union[str, SequenceNotStr[str], None] \| Omit` | `omit` | `Params.stop` |
| `store`: `Optional[bool] \| Omit` | `omit` | `Params.store` |
| `stream_options`: `Optional[ChatCompletionStreamOptionsParam] \| Omit` | `omit` | `Params.stream_options` |
| `temperature`: `Optional[float] \| Omit` | `omit` | `Params.temperature` |
| `tool_choice`: `ChatCompletionToolChoiceOptionParam \| Omit` | `omit` | `Params.tool_choice` |
| `tools`: `Iterable[ChatCompletionToolUnionParam] \| Omit` | `omit` | `Params.tools` |
| `top_logprobs`: `Optional[int] \| Omit` | `omit` | `Params.top_logprobs` |
| `top_p`: `Optional[float] \| Omit` | `omit` | `Params.top_p` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `verbosity`: `Optional[Literal['low', 'medium', 'high']] \| Omit` | `omit` | `Params.verbosity` |
| `web_search_options`: `completion_create_params.WebSearchOptions \| Omit` | `omit` | `Params.web_search_options` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. high-level Chat Stream; see the helper lifecycle above. Python result: `ChatCompletionStreamManager[ResponseFormatT]`.

**Modes:** High-level helper cursor. Use create/retrieve with stream=true for raw event streams.

**Mapping / differences:** Pull cursor, no ready-event queue; typed descriptors/validators replace Python model classes. Raw and high-level stream APIs are distinct.

```python
result = client.chat.completions.stream(**params, **options)
```

```erlang
Result = openai_chat_completions:stream(Client, Params, Options).
```

### files helpers

#### files.wait_for_processing

Wait for file processing of files using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** GET `/files/{file_id}` immediately and on subsequent wait iterations.
- **Repeated requests:** Repeated GET after poll_interval_ms (default 5000); max_wait_ms defaults 1800000. It does not impose a new in-flight HTTP deadline.
- **Stop:** processed/error/deleted returns the File value, not a claim of successful processing; HTTP error/invalid response/Client close stops; elapsed wait is checked after subsequent GET according to the pinned ordering.
- **Ownership/cleanup:** Caller owns existing File; helper finally removes its coordinator monitor; each GET uses shared request cleanup; it never deletes the File.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** Repeated GET `/files/{file_id}`; terminal processing status or explicit wait expiry.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/files.py#L369) · [Erlang source/spec](../src/resources/openai_files.erl#L236).

```text
client.files.wait_for_processing(id: str, *, poll_interval: float = 5.0, max_wait_seconds: float = 30 * 60) -> FileObject
```

```erlang
-spec wait_for_processing(openai:client(), binary()) -> openai:result().
-spec wait_for_processing(openai:client(), binary(), poll_options()) ->
                             openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `id`: `str` | `required` | `path ID argument` |
| `poll_interval`: `float` | `5.0` | `Options.poll_interval_ms (milliseconds; default 5000)` |
| `max_wait_seconds`: `float` | `30 * 60` | `Options.max_wait_ms (milliseconds)` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `file_object`, subject to non-strict native/text fallback. Python result: `FileObject`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Polling delays are milliseconds. Server/default delay does not become a user custom-interval header; no hidden total HTTP deadline. Batch max_wait_ms is optional Erlang extension.

```python
result = client.files.wait_for_processing(id, **params, **options)
```

```erlang
Result = openai_files:wait_for_processing(Client, ID, Options).
```

### responses helpers

#### responses.parse

Create and validate responses using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/responses`, then local text/function parsing.
- **Repeated requests:** One base request, no repeat HTTP during parse; successful parsed-raw parse cached, errors not cached.
- **Stop:** Return parsed Response or safe HTTP/parser/validator error; this is buffered parsing, not typed SSE parse.
- **Ownership/cleanup:** Parsed-raw is buffered Body and requires release; ordinary Response is immutable; no remote cleanup for store=false, caller owns any stored Response.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/responses`.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/responses.py#L219) · [Erlang source/spec](../src/resources/openai_responses.erl#L73).

```text
client.responses.parse(*, text_format: type | Omit = omit, parse_as: type | None | Omit = omit, access_programs: response_create_params.AccessPrograms | Omit = omit, background: Optional[bool] | Omit = omit, context_management: Optional[Iterable[response_create_params.ContextManagement]] | Omit = omit, conversation: Optional[response_create_params.Conversation] | Omit = omit, image: response_create_params.Image | Omit = omit, include: Optional[List[ResponseIncludable]] | Omit = omit, input: Union[str, ResponseInputParam] | Omit = omit, instructions: Optional[str] | Omit = omit, max_output_tokens: Optional[int] | Omit = omit, max_tool_calls: Optional[int] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, model: ResponsesModel | Omit = omit, moderation: Optional[response_create_params.Moderation] | Omit = omit, parallel_tool_calls: Optional[bool] | Omit = omit, previous_response_id: Optional[str] | Omit = omit, prompt: Optional[ResponsePromptParam] | Omit = omit, prompt_cache_key: Optional[str] | Omit = omit, prompt_cache_options: response_create_params.PromptCacheOptions | Omit = omit, prompt_cache_retention: Optional[Literal['in_memory', '24h']] | Omit = omit, reasoning: Optional[Reasoning] | Omit = omit, safety_identifier: Optional[str] | Omit = omit, service_tier: Optional[ServiceTier] | Omit = omit, store: Optional[bool] | Omit = omit, stream: Optional[Literal[False]] | Literal[True] | Omit = omit, stream_options: Optional[response_create_params.StreamOptions] | Omit = omit, temperature: Optional[float] | Omit = omit, text: ResponseTextConfigParam | Omit = omit, tool_choice: response_create_params.ToolChoice | Omit = omit, tools: Iterable[ParseableToolParam] | Omit = omit, top_logprobs: Optional[int] | Omit = omit, top_p: Optional[float] | Omit = omit, truncation: Optional[Literal['auto', 'disabled']] | Omit = omit, user: str | Omit = omit, verbosity: Optional[Literal['low', 'medium', 'high']] | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ParsedResponse[Any]
```

```erlang
-spec parse(openai:client(), parse_params()) -> openai_parsing:result().
-spec parse(openai:client(), parse_params(), parse_options()) ->
               openai_parsing:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `text_format`: `type \| Omit` | `omit` | `Params.text_format; typed helpers use schema + application validator` |
| `parse_as`: `type \| None \| Omit` | `omit` | No class-valued Erlang key; use local `Params.output_parser` callback instead |
| `access_programs`: `response_create_params.AccessPrograms \| Omit` | `omit` | `Params.access_programs` |
| `background`: `Optional[bool] \| Omit` | `omit` | `Params.background` |
| `context_management`: `Optional[Iterable[response_create_params.ContextManagement]] \| Omit` | `omit` | `Params.context_management` |
| `conversation`: `Optional[response_create_params.Conversation] \| Omit` | `omit` | `Params.conversation` |
| `image`: `response_create_params.Image \| Omit` | `omit` | `Params.image` |
| `include`: `Optional[List[ResponseIncludable]] \| Omit` | `omit` | `Params.include` |
| `input`: `Union[str, ResponseInputParam] \| Omit` | `omit` | `Params.input` |
| `instructions`: `Optional[str] \| Omit` | `omit` | `Params.instructions` |
| `max_output_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_output_tokens` |
| `max_tool_calls`: `Optional[int] \| Omit` | `omit` | `Params.max_tool_calls` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `model`: `ResponsesModel \| Omit` | `omit` | `Params.model` |
| `moderation`: `Optional[response_create_params.Moderation] \| Omit` | `omit` | `Params.moderation` |
| `parallel_tool_calls`: `Optional[bool] \| Omit` | `omit` | `Params.parallel_tool_calls` |
| `previous_response_id`: `Optional[str] \| Omit` | `omit` | `Params.previous_response_id` |
| `prompt`: `Optional[ResponsePromptParam] \| Omit` | `omit` | `Params.prompt` |
| `prompt_cache_key`: `Optional[str] \| Omit` | `omit` | `Params.prompt_cache_key` |
| `prompt_cache_options`: `response_create_params.PromptCacheOptions \| Omit` | `omit` | `Params.prompt_cache_options` |
| `prompt_cache_retention`: `Optional[Literal['in_memory', '24h']] \| Omit` | `omit` | `Params.prompt_cache_retention` |
| `reasoning`: `Optional[Reasoning] \| Omit` | `omit` | `Params.reasoning` |
| `safety_identifier`: `Optional[str] \| Omit` | `omit` | `Params.safety_identifier` |
| `service_tier`: `Optional[ServiceTier] \| Omit` | `omit` | `Params.service_tier` |
| `store`: `Optional[bool] \| Omit` | `omit` | `Params.store` |
| `stream`: `Optional[Literal[False]] \| Literal[True] \| Omit` | `omit` | `Params.stream` |
| `stream_options`: `Optional[response_create_params.StreamOptions] \| Omit` | `omit` | `Params.stream_options` |
| `temperature`: `Optional[float] \| Omit` | `omit` | `Params.temperature` |
| `text`: `ResponseTextConfigParam \| Omit` | `omit` | `Params.text` |
| `tool_choice`: `response_create_params.ToolChoice \| Omit` | `omit` | `Params.tool_choice` |
| `tools`: `Iterable[ParseableToolParam] \| Omit` | `omit` | `Params.tools` |
| `top_logprobs`: `Optional[int] \| Omit` | `omit` | `Params.top_logprobs` |
| `top_p`: `Optional[float] \| Omit` | `omit` | `Params.top_p` |
| `truncation`: `Optional[Literal['auto', 'disabled']] \| Omit` | `omit` | `Params.truncation` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `verbosity`: `Optional[Literal['low', 'medium', 'high']] \| Omit` | `omit` | `Params.verbosity` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `parsed_responses`, subject to non-strict native/text fallback. Python result: `ParsedResponse[Any]`.

**Modes:** the `response_mode` option: `parsed_responses` (default) or `{raw, parsed_responses}`. The latter returns buffered Body; no `openai_responses:parse/2,3` Body/SSE mode.

**Mapping / differences:** Erlang schema + application validator replaces Python model-class parsing; parsed-raw uses buffered Body and lazy cached successful parse.

```python
result = client.responses.parse(**params, **options)
```

```erlang
Result = openai_responses:parse(Client, Params, Options).
```

#### responses.stream

Open a high-level stream for responses using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/responses`, or GET `/responses/{response_id}` for Params.response_id; local Responses accumulator.
- **Repeated requests:** One opening request; repeated reads use same cursor; helper starting_after filters locally after accumulation, unlike raw retrieve query semantics.
- **Stop:** eos/EOF or error/limit/timeout/cancellation; failed/incomplete are delivered then eos; get_final_response requires response.completed.
- **Ownership/cleanup:** Owner closes Stream; cleanup confirms request resources; no automatic deletion of a newly stored Response; keepalive adaptation is separate from pinned parity.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/responses`, or GET `/responses/{response_id}` when opening an existing response stream.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/responses.py#L367) · [Erlang source/spec](../src/resources/openai_responses.erl#L210).

```text
client.responses.stream(*, response_id: str | Omit = omit, input: Union[str, ResponseInputParam] | Omit = omit, model: ResponsesModel | Omit = omit, access_programs: response_create_params.AccessPrograms | Omit = omit, background: Optional[bool] | Omit = omit, context_management: Optional[Iterable[response_create_params.ContextManagement]] | Omit = omit, text_format: type[TextFormatT] | Omit = omit, tools: Iterable[ParseableToolParam] | Omit = omit, conversation: Optional[response_create_params.Conversation] | Omit = omit, image: response_create_params.Image | Omit = omit, include: Optional[List[ResponseIncludable]] | Omit = omit, instructions: Optional[str] | Omit = omit, max_output_tokens: Optional[int] | Omit = omit, max_tool_calls: Optional[int] | Omit = omit, metadata: Optional[Metadata] | Omit = omit, parallel_tool_calls: Optional[bool] | Omit = omit, moderation: Optional[response_create_params.Moderation] | Omit = omit, previous_response_id: Optional[str] | Omit = omit, prompt: Optional[ResponsePromptParam] | Omit = omit, prompt_cache_key: Optional[str] | Omit = omit, prompt_cache_options: response_create_params.PromptCacheOptions | Omit = omit, prompt_cache_retention: Optional[Literal['in_memory', '24h']] | Omit = omit, reasoning: Optional[Reasoning] | Omit = omit, safety_identifier: Optional[str] | Omit = omit, service_tier: Optional[ServiceTier] | Omit = omit, store: Optional[bool] | Omit = omit, stream_options: Optional[response_create_params.StreamOptions] | Omit = omit, temperature: Optional[float] | Omit = omit, text: ResponseTextConfigParam | Omit = omit, tool_choice: response_create_params.ToolChoice | Omit = omit, top_logprobs: Optional[int] | Omit = omit, top_p: Optional[float] | Omit = omit, truncation: Optional[Literal['auto', 'disabled']] | Omit = omit, user: str | Omit = omit, starting_after: int | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> ResponseStreamManager[TextFormatT]
```

```erlang
-spec stream(openai:client(), map()) ->
                {ok, openai_stream:stream()} | {error, openai:error()}.
-spec stream(openai:client(), map(), map()) ->
                {ok, openai_stream:stream()} | {error, openai:error()}.
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `response_id`: `str \| Omit` | `omit` | `Params.response_id` selects retrieve instead of create |
| `input`: `Union[str, ResponseInputParam] \| Omit` | `omit` | `Params.input` |
| `model`: `ResponsesModel \| Omit` | `omit` | `Params.model` |
| `access_programs`: `response_create_params.AccessPrograms \| Omit` | `omit` | `Params.access_programs` |
| `background`: `Optional[bool] \| Omit` | `omit` | `Params.background` |
| `context_management`: `Optional[Iterable[response_create_params.ContextManagement]] \| Omit` | `omit` | `Params.context_management` |
| `text_format`: `type[TextFormatT] \| Omit` | `omit` | `Params.text_format; typed helpers use schema + application validator` |
| `tools`: `Iterable[ParseableToolParam] \| Omit` | `omit` | `Params.tools` |
| `conversation`: `Optional[response_create_params.Conversation] \| Omit` | `omit` | `Params.conversation` |
| `image`: `response_create_params.Image \| Omit` | `omit` | `Params.image` |
| `include`: `Optional[List[ResponseIncludable]] \| Omit` | `omit` | `Params.include` |
| `instructions`: `Optional[str] \| Omit` | `omit` | `Params.instructions` |
| `max_output_tokens`: `Optional[int] \| Omit` | `omit` | `Params.max_output_tokens` |
| `max_tool_calls`: `Optional[int] \| Omit` | `omit` | `Params.max_tool_calls` |
| `metadata`: `Optional[Metadata] \| Omit` | `omit` | `Params.metadata` |
| `parallel_tool_calls`: `Optional[bool] \| Omit` | `omit` | `Params.parallel_tool_calls` |
| `moderation`: `Optional[response_create_params.Moderation] \| Omit` | `omit` | `Params.moderation` |
| `previous_response_id`: `Optional[str] \| Omit` | `omit` | `Params.previous_response_id` |
| `prompt`: `Optional[ResponsePromptParam] \| Omit` | `omit` | `Params.prompt` |
| `prompt_cache_key`: `Optional[str] \| Omit` | `omit` | `Params.prompt_cache_key` |
| `prompt_cache_options`: `response_create_params.PromptCacheOptions \| Omit` | `omit` | `Params.prompt_cache_options` |
| `prompt_cache_retention`: `Optional[Literal['in_memory', '24h']] \| Omit` | `omit` | `Params.prompt_cache_retention` |
| `reasoning`: `Optional[Reasoning] \| Omit` | `omit` | `Params.reasoning` |
| `safety_identifier`: `Optional[str] \| Omit` | `omit` | `Params.safety_identifier` |
| `service_tier`: `Optional[ServiceTier] \| Omit` | `omit` | `Params.service_tier` |
| `store`: `Optional[bool] \| Omit` | `omit` | `Params.store` |
| `stream_options`: `Optional[response_create_params.StreamOptions] \| Omit` | `omit` | `Params.stream_options` |
| `temperature`: `Optional[float] \| Omit` | `omit` | `Params.temperature` |
| `text`: `ResponseTextConfigParam \| Omit` | `omit` | `Params.text` |
| `tool_choice`: `response_create_params.ToolChoice \| Omit` | `omit` | `Params.tool_choice` |
| `top_logprobs`: `Optional[int] \| Omit` | `omit` | `Params.top_logprobs` |
| `top_p`: `Optional[float] \| Omit` | `omit` | `Params.top_p` |
| `truncation`: `Optional[Literal['auto', 'disabled']] \| Omit` | `omit` | `Params.truncation` |
| `user`: `str \| Omit` | `omit` | `Params.user` |
| `starting_after`: `int \| Omit` | `omit` | `Params.starting_after` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. high-level Responses Stream; see the helper lifecycle above. Python result: `ResponseStreamManager[TextFormatT]`.

**Modes:** High-level helper cursor. Use create/retrieve with stream=true for raw event streams.

**Mapping / differences:** Pull cursor, no ready-event queue; typed descriptors/validators replace Python model classes. Raw and high-level stream APIs are distinct.

```python
result = client.responses.stream(response_id=response_id, **params, **options)
```

```erlang
Result = openai_responses:stream(Client, Params, Options).
```

### uploads helpers

#### uploads.upload_file_chunked

Upload sequential file chunks for uploads using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/uploads`, sequential POST `/uploads/{upload_id}/parts`, then POST `/uploads/{upload_id}/complete`.
- **Repeated requests:** One part request per chunk until source EOF; default part_size is 67108864 bytes. Per-call retry policy is distinct from chunk iteration.
- **Stop:** Source EOF/empty chunk ends part submission (part_size=0 also submits no parts); negative size consumes the remainder for binary sources, while lazy files accept -1 for that behavior. Creation/source/part/completion error or lifecycle interruption stops the workflow; no automatic restart.
- **Ownership/cleanup:** SDK closes its opened local source in finally. Remote Upload can remain on failure: no automatic cancel/rollback and no vector-upload upload_summary guarantee; caller owns remote cleanup.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/uploads`, sequential POST `/uploads/{upload_id}/parts`, then POST `/uploads/{upload_id}/complete`; failure/cancellation cleanup follows the helper contract.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/uploads/uploads.py#L91) · [Erlang source/spec](../src/resources/openai_uploads.erl#L140).

```text
client.uploads.upload_file_chunked(*, file: os.PathLike[str] | bytes, mime_type: str, purpose: FilePurpose, filename: str | None = None, bytes: int | None = None, part_size: int | None = None, md5: str | Omit = omit) -> Upload
```

```erlang
-spec upload_file_chunked(openai:client(), chunked_params()) -> result().
-spec upload_file_chunked(openai:client(), chunked_params(), options()) ->
                             result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file`: `os.PathLike[str] \| bytes` | `required` | `Params.file` |
| `mime_type`: `str` | `required` | `Params.mime_type` |
| `purpose`: `FilePurpose` | `required` | `Params.purpose` |
| `filename`: `str \| None` | `None` | `Params.filename` |
| `bytes`: `int \| None` | `None` | `Params.bytes` |
| `part_size`: `int \| None` | `None` | `Params.part_size` |
| `md5`: `str \| Omit` | `omit` | `Params.md5` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `upload`, subject to non-strict native/text fallback. Python result: `Upload`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Common tagged results, finite descriptors, omission/null and serialization differences above apply; no extra endpoint-specific conversion is implied.

```python
result = client.uploads.upload_file_chunked(**params)
```

```erlang
Result = openai_uploads:upload_file_chunked(Client, Params, Options).
```

### vector_stores.file_batches helpers

#### vector_stores.file_batches.poll

Poll vector_stores.file_batches using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** GET `/vector_stores/{vector_store_id}/file_batches/{batch_id}`.
- **Repeated requests:** Repeat while file_counts.in_progress is positive/truthy in the finite descriptor contract; same interval policy as file poll. Optional max_wait_ms is Erlang extension, default unbounded.
- **Stop:** Zero in_progress returns batch even with failed file counts; malformed response/error/Client close/deadline stops.
- **Ownership/cleanup:** Only observes existing batch; monitor/request cleanup is local; no automatic batch cancellation, detach or File deletion.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** Repeated GET `/vector_stores/{vector_store_id}/file_batches/{batch_id}`.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/file_batches.py#L360) · [Erlang source/spec](../src/resources/openai_vector_stores_file_batches.erl#L44).

```text
client.vector_stores.file_batches.poll(batch_id: str, *, vector_store_id: str, poll_interval_ms: int | Omit = omit) -> VectorStoreFileBatch
```

```erlang
-spec poll(openai:client(), ids()) -> openai:result().
-spec poll(openai:client(), ids(), poll_options()) -> openai:result().
```

**Composite IDs:** `#{vector_store_id => VectorStoreId, batch_id => BatchId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `batch_id`: `str` | `required` | `IDs.batch_id` |
| `vector_store_id`: `str` | `required` | `IDs.vector_store_id` |
| `poll_interval_ms`: `int \| Omit` | `omit` | `Options.poll_interval_ms` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file_batch`, subject to non-strict native/text fallback. Python result: `VectorStoreFileBatch`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Polling delays are milliseconds. Server/default delay does not become a user custom-interval header; no hidden total HTTP deadline. Batch max_wait_ms is optional Erlang extension.

```python
result = client.vector_stores.file_batches.poll(batch_id, vector_store_id=vector_store_id, **options)
```

```erlang
Result = openai_vector_stores_file_batches:poll(Client, #{vector_store_id => VectorStoreId, batch_id => BatchId}, Options).
```

#### vector_stores.file_batches.create_and_poll

Create and poll vector_stores.file_batches using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/vector_stores/{vector_store_id}/file_batches`, then file_batches.poll using returned batch ID.
- **Repeated requests:** One create then repeated scoped GET under batch poll rules; optional max_wait_ms is explicit extension.
- **Stop:** Create error/invalid ID stops; otherwise zero in_progress or polling error/deadline/Client close.
- **Ownership/cleanup:** Caller owns batch/attachments and input Files; no remote rollback; local request/monitor cleanup only.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/vector_stores/{vector_store_id}/file_batches`, then repeated scoped batch GET.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/file_batches.py#L310) · [Erlang source/spec](../src/resources/openai_vector_stores_file_batches.erl#L56).

```text
client.vector_stores.file_batches.create_and_poll(vector_store_id: str, *, attributes: Optional[Dict[str, Union[str, float, bool]]] | Omit = omit, chunking_strategy: FileChunkingStrategyParam | Omit = omit, file_ids: SequenceNotStr[str] | Omit = omit, files: Iterable[file_batch_create_params.File] | Omit = omit, poll_interval_ms: int | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStoreFileBatch
```

```erlang
-spec create_and_poll(openai:client(), binary(), create_params()) ->
                         openai:result().
-spec create_and_poll(openai:client(),
                      binary(),
                      create_params(),
                      create_poll_options()) ->
                         openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `attributes`: `Optional[Dict[str, Union[str, float, bool]]] \| Omit` | `omit` | `Params.attributes` |
| `chunking_strategy`: `FileChunkingStrategyParam \| Omit` | `omit` | `Params.chunking_strategy` |
| `file_ids`: `SequenceNotStr[str] \| Omit` | `omit` | `Params.file_ids` |
| `files`: `Iterable[file_batch_create_params.File] \| Omit` | `omit` | `Params.files` |
| `poll_interval_ms`: `int \| Omit` | `omit` | `Options.poll_interval_ms` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file_batch`, subject to non-strict native/text fallback. Python result: `VectorStoreFileBatch`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Polling delays are milliseconds. Server/default delay does not become a user custom-interval header; no hidden total HTTP deadline. Batch max_wait_ms is optional Erlang extension.

```python
result = client.vector_stores.file_batches.create_and_poll(vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores_file_batches:create_and_poll(Client, VS, Params, Options).
```

#### vector_stores.file_batches.upload_and_poll

Upload, attach and poll vector_stores.file_batches using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/files` for supplied sources, POST scoped file-batch with uploaded/existing File IDs, then file_batches.poll.
- **Repeated requests:** At most one upload workflow per source (max_concurrency default 5), then one batch create and repeated GET. Ordinary upload error finishes queue; cancellation/`openai:close/1` admits no new uploads.
- **Stop:** Any upload failure prevents batch creation; active workers finish/cancel with bounded cleanup; otherwise batch completion or poll error/deadline stops.
- **Ownership/cleanup:** Caller owns confirmed File IDs/attachments/batch. Error upload_summary preserves original error, confirmed IDs, unknown/not-started inputs and local_cleanup; no remote rollback. Existing input Files are not transferred/deleted.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/files` for sources, POST scoped `/vector_stores/{vector_store_id}/file_batches`, then scoped batch GET; no remote rollback.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/file_batches.py#L339) · [Erlang source/spec](../src/resources/openai_vector_stores_file_batches.erl#L66).

```text
client.vector_stores.file_batches.upload_and_poll(vector_store_id: str, *, files: Iterable[FileTypes], max_concurrency: int = 5, file_ids: SequenceNotStr[str] = [], poll_interval_ms: int | Omit = omit, chunking_strategy: FileChunkingStrategyParam | Omit = omit) -> VectorStoreFileBatch
```

```erlang
-spec upload_and_poll(openai:client(), binary(), upload_params()) ->
                         openai:result().
-spec upload_and_poll(openai:client(),
                      binary(),
                      upload_params(),
                      bulk_options()) ->
                         openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `files`: `Iterable[FileTypes]` | `required` | `Params.files` |
| `max_concurrency`: `int` | `5` | `Options.max_concurrency` |
| `file_ids`: `SequenceNotStr[str]` | `[]` | `Params.file_ids` |
| `poll_interval_ms`: `int \| Omit` | `omit` | `Options.poll_interval_ms` |
| `chunking_strategy`: `FileChunkingStrategyParam \| Omit` | `omit` | `Params.chunking_strategy` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file_batch`, subject to non-strict native/text fallback. Python result: `VectorStoreFileBatch`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Polling delays are milliseconds. Server/default delay does not become a user custom-interval header; no hidden total HTTP deadline. Batch max_wait_ms is optional Erlang extension. Upload failure preserves the original error and confirmed File IDs/unknown outcomes/local cleanup status; no remote rollback. Parent IDs are validated before credentials/source opening.

```python
result = client.vector_stores.file_batches.upload_and_poll(vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores_file_batches:upload_and_poll(Client, VS, Params, Options).
```

### vector_stores.files helpers

#### vector_stores.files.poll

Poll vector_stores.files using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** GET `/vector_stores/{vector_store_id}/files/{file_id}`.
- **Repeated requests:** Repeated GET while status=in_progress; explicit poll_interval_ms, otherwise first server hint then 1000 ms; optional max_wait_ms, no default wait cap.
- **Stop:** Any other status returns value (including failure), invalid shape/HTTP error/Client close/deadline stops. Wait deadline is not a new in-flight HTTP timeout.
- **Ownership/cleanup:** Only observes existing attachment; removes helper monitor in finally; no detach/File deletion.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** Repeated GET `/vector_stores/{vector_store_id}/files/{file_id}`.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/files.py#L448) · [Erlang source/spec](../src/resources/openai_vector_stores_files.erl#L72).

```text
client.vector_stores.files.poll(file_id: str, *, vector_store_id: str, poll_interval_ms: int | Omit = omit, max_wait_seconds: float | Omit = omit) -> VectorStoreFile
```

```erlang
-spec poll(openai:client(), ids()) -> openai:result().
-spec poll(openai:client(), ids(), poll_options()) -> openai:result().
```

**Composite IDs:** `#{vector_store_id => VectorStoreId, file_id => FileId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `IDs.file_id` |
| `vector_store_id`: `str` | `required` | `IDs.vector_store_id` |
| `poll_interval_ms`: `int \| Omit` | `omit` | `Options.poll_interval_ms` |
| `max_wait_seconds`: `float \| Omit` | `omit` | `Options.max_wait_ms (milliseconds)` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file`, subject to non-strict native/text fallback. Python result: `VectorStoreFile`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Polling delays are milliseconds. Server/default delay does not become a user custom-interval header; no hidden total HTTP deadline. Batch max_wait_ms is optional Erlang extension.

```python
result = client.vector_stores.files.poll(file_id, vector_store_id=vector_store_id, **options)
```

```erlang
Result = openai_vector_stores_files:poll(Client, #{vector_store_id => VectorStoreId, file_id => FileId}, Options).
```

#### vector_stores.files.create_and_poll

Create and poll vector_stores.files using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/vector_stores/{vector_store_id}/files` using IDs.file_id, then files.poll on the scoped attachment.
- **Repeated requests:** One attach request followed by repeated GET under files.poll rules; creation request overrides do not become poll settings.
- **Stop:** Attach error stops before polling; otherwise terminal attachment or poll error/deadline/Client close.
- **Ownership/cleanup:** Caller owns existing File and new attachment; no rollback/detach on poll error; local requests and monitor cleaned up.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/vector_stores/{vector_store_id}/files`, then repeated scoped file GET.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/files.py#L383) · [Erlang source/spec](../src/resources/openai_vector_stores_files.erl#L84).

```text
client.vector_stores.files.create_and_poll(file_id: str, *, vector_store_id: str, attributes: Optional[Dict[str, Union[str, float, bool]]] | Omit = omit, poll_interval_ms: int | Omit = omit, max_wait_seconds: float | Omit = omit, chunking_strategy: FileChunkingStrategyParam | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> VectorStoreFile
```

```erlang
-spec create_and_poll(openai:client(), ids(), create_poll_params()) ->
                         openai:result().
-spec create_and_poll(openai:client(),
                      ids(),
                      create_poll_params(),
                      create_poll_options()) ->
                         openai:result().
```

**Composite IDs:** `#{vector_store_id => VectorStoreId, file_id => FileId}`.

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `file_id`: `str` | `required` | `IDs.file_id` |
| `vector_store_id`: `str` | `required` | `IDs.vector_store_id` |
| `attributes`: `Optional[Dict[str, Union[str, float, bool]]] \| Omit` | `omit` | `Params.attributes` |
| `poll_interval_ms`: `int \| Omit` | `omit` | `Options.poll_interval_ms` |
| `max_wait_seconds`: `float \| Omit` | `omit` | `Options.max_wait_ms (milliseconds)` |
| `chunking_strategy`: `FileChunkingStrategyParam \| Omit` | `omit` | `Params.chunking_strategy` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file`, subject to non-strict native/text fallback. Python result: `VectorStoreFile`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Polling delays are milliseconds. Server/default delay does not become a user custom-interval header; no hidden total HTTP deadline. Batch max_wait_ms is optional Erlang extension.

```python
result = client.vector_stores.files.create_and_poll(file_id, vector_store_id=vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores_files:create_and_poll(Client, #{vector_store_id => VectorStoreId, file_id => FileId}, Params, Options).
```

#### vector_stores.files.upload

Upload and attach vector_stores.files using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/files` (purpose=assistants), then POST `/vector_stores/{vector_store_id}/files`.
- **Repeated requests:** One File upload and one attach; no polling.
- **Stop:** Source/upload/attach error or cancellation stops; parent ID validated before source opening/credentials.
- **Ownership/cleanup:** SDK closes local source/worker. Caller owns confirmed new File/attachment; error upload_summary preserves known IDs/outcomes and local cleanup, no remote rollback.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/files`, then POST `/vector_stores/{vector_store_id}/files`; no remote rollback.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/files.py#L412) · [Erlang source/spec](../src/resources/openai_vector_stores_files.erl#L104).

```text
client.vector_stores.files.upload(*, vector_store_id: str, file: FileTypes, chunking_strategy: FileChunkingStrategyParam | Omit = omit) -> VectorStoreFile
```

```erlang
-spec upload(openai:client(), binary(), upload_params()) ->
                openai:result().
-spec upload(openai:client(),
             binary(),
             upload_params(),
             upload_options()) ->
                openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `file`: `FileTypes` | `required` | `Params.file` |
| `chunking_strategy`: `FileChunkingStrategyParam \| Omit` | `omit` | `Params.chunking_strategy` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file`, subject to non-strict native/text fallback. Python result: `VectorStoreFile`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Upload failure preserves the original error and confirmed File IDs/unknown outcomes/local cleanup status; no remote rollback. Parent IDs are validated before credentials/source opening.

```python
result = client.vector_stores.files.upload(vector_store_id=vector_store_id, **params)
```

```erlang
Result = openai_vector_stores_files:upload(Client, VS, Params, Options).
```

#### vector_stores.files.upload_and_poll

Upload, attach and poll vector_stores.files using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** files.upload, then files.poll on its confirmed scoped File ID.
- **Repeated requests:** Upload + attach, followed by repeated GET while in_progress.
- **Stop:** Upload/attach error prevents polling; terminal status or poll error/deadline/Client close stops.
- **Ownership/cleanup:** Caller owns uploaded File/attachment; upload_summary retains partial success/unknown outcomes, local cleanup separate; no remote rollback.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** Upload File, attach to VectorStore, then repeated scoped file GET; no remote rollback.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/vector_stores/files.py#L427) · [Erlang source/spec](../src/resources/openai_vector_stores_files.erl#L116).

```text
client.vector_stores.files.upload_and_poll(*, vector_store_id: str, file: FileTypes, attributes: Optional[Dict[str, Union[str, float, bool]]] | Omit = omit, poll_interval_ms: int | Omit = omit, max_wait_seconds: float | Omit = omit, chunking_strategy: FileChunkingStrategyParam | Omit = omit) -> VectorStoreFile
```

```erlang
-spec upload_and_poll(openai:client(), binary(), upload_poll_params()) ->
                         openai:result().
-spec upload_and_poll(openai:client(),
                      binary(),
                      upload_poll_params(),
                      poll_options()) ->
                         openai:result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `vector_store_id`: `str` | `required` | `path ID argument` |
| `file`: `FileTypes` | `required` | `Params.file` |
| `attributes`: `Optional[Dict[str, Union[str, float, bool]]] \| Omit` | `omit` | `Params.attributes` |
| `poll_interval_ms`: `int \| Omit` | `omit` | `Options.poll_interval_ms` |
| `max_wait_seconds`: `float \| Omit` | `omit` | `Options.max_wait_ms (milliseconds)` |
| `chunking_strategy`: `FileChunkingStrategyParam \| Omit` | `omit` | `Params.chunking_strategy` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `vector_store_file`, subject to non-strict native/text fallback. Python result: `VectorStoreFile`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Polling delays are milliseconds. Server/default delay does not become a user custom-interval header; no hidden total HTTP deadline. Batch max_wait_ms is optional Erlang extension. Upload failure preserves the original error and confirmed File IDs/unknown outcomes/local cleanup status; no remote rollback. Parent IDs are validated before credentials/source opening.

```python
result = client.vector_stores.files.upload_and_poll(vector_store_id=vector_store_id, **params, **options)
```

```erlang
Result = openai_vector_stores_files:upload_and_poll(Client, VS, Params, Options).
```

### videos helpers

#### videos.create_and_poll

Create and poll videos using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** POST `/videos`, then videos.poll using the returned ID.
- **Repeated requests:** One create followed by repeated GET; Params.poll_interval_ms controls delay (not an Options key here). Creation overrides do not propagate into polling requests.
- **Stop:** Create error/invalid ID stops; otherwise videos.poll terminal status/error/Client close.
- **Ownership/cleanup:** Caller owns new Video even if poll fails; helper closes local create sources and poll monitor; no remote deletion/rollback.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** POST `/videos`, then repeated GET `/videos/{video_id}`.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L565) · [Erlang source/spec](../src/resources/openai_videos.erl#L369).

```text
client.videos.create_and_poll(*, prompt: str, input_reference: video_create_params.InputReference | Omit = omit, model: VideoModelParam | Omit = omit, seconds: VideoSeconds | Omit = omit, size: VideoSize | Omit = omit, poll_interval_ms: int | Omit = omit, extra_headers: Headers | None = None, extra_query: Query | None = None, extra_body: Body | None = None, timeout: float | httpx2.Timeout | None | NotGiven = not_given) -> Video
```

```erlang
-spec create_and_poll(openai:client(), create_poll_params()) -> result().
-spec create_and_poll(openai:client(), create_poll_params(), options()) ->
                         result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `prompt`: `str` | `required` | `Params.prompt` |
| `input_reference`: `video_create_params.InputReference \| Omit` | `omit` | `Params.input_reference` |
| `model`: `VideoModelParam \| Omit` | `omit` | `Params.model` |
| `seconds`: `VideoSeconds \| Omit` | `omit` | `Params.seconds` |
| `size`: `VideoSize \| Omit` | `omit` | `Params.size` |
| `poll_interval_ms`: `int \| Omit` | `omit` | `Params.poll_interval_ms` |
| `extra_headers`: `Headers \| None` | `None` | `Options.extra_headers` |
| `extra_query`: `Query \| None` | `None` | `Options.extra_query` |
| `extra_body`: `Body \| None` | `None` | `Options.extra_body` |
| `timeout`: `float \| httpx2.Timeout \| None \| NotGiven` | `not_given` | `Options.timeout` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `video`, subject to non-strict native/text fallback. Python result: `Video`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Polling delays are milliseconds. Server/default delay does not become a user custom-interval header; no hidden total HTTP deadline. Batch max_wait_ms is optional Erlang extension.

```python
result = client.videos.create_and_poll(**params, **options)
```

```erlang
Result = openai_videos:create_and_poll(Client, Params, Options).
```

#### videos.poll

Poll videos using the shared Client pipeline.

**Helper execution contract:**

- **Base operations:** GET `/videos/{video_id}` immediately.
- **Repeated requests:** Repeat for queued/in_progress; supplied interval, otherwise first server hint then 1000 ms. No implicit workflow deadline; only explicitly supplied interval gets custom header.
- **Stop:** Any other status returns value, including failed/unknown; HTTP error or Client close stops.
- **Ownership/cleanup:** Observes an existing Video; monitor removed in finally, per-request cleanup retained; no automatic video delete/cancel.
- **Python relationship:** Public pinned helper with the same name; this is a workflow/parsing correspondence, not a separate HTTP endpoint. Accepted Erlang differences remain stated below.

**HTTP composition:** Repeated GET `/videos/{video_id}`.

[Pinned Python](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py#L598) · [Erlang source/spec](../src/resources/openai_videos.erl#L405).

```text
client.videos.poll(video_id: str, *, poll_interval_ms: int | Omit = omit) -> Video
```

```erlang
-spec poll(openai:client(), binary()) -> result().
-spec poll(openai:client(), binary(), poll_options()) -> result().
```

| Python argument / type | Required / reference default | Erlang placement |
|---|---|---|
| `video_id`: `str` | `required` | `path ID argument` |
| `poll_interval_ms`: `int \| Omit` | `omit` | `Options.poll_interval_ms` |

**Result:** `{ok, Value} | {error, Error}`. Immutable Response with cast `video`, subject to non-strict native/text fallback. Python result: `Video`.

**Modes:** Default helper result only; helper-specific Options do not accept arbitrary raw/Body casts.

**Mapping / differences:** Polling delays are milliseconds. Server/default delay does not become a user custom-interval header; no hidden total HTTP deadline. Batch max_wait_ms is optional Erlang extension.

```python
result = client.videos.poll(video_id, **options)
```

```erlang
Result = openai_videos:poll(Client, ID, Options).
```

### Stream helpers and pure accumulators (outside the 160 count)

These are **11 public operations** across the two helper modules, counted once
per name. None opens a new HTTP request; the resource stream function owns the
opening operation above. This is distinct from common raw Stream/Body/Page APIs.

| Public helper | Python relationship | Base operations / repetition / stopping | Ownership and cleanup |
|---|---|---|---|
| openai_responses_stream:next/1 | Public iterator protocol, adapted to tagged result | Pull same Responses Stream and accumulate events until one deliverable event/eos/error; confirmed keepalive alone is skipped without completion | Existing owner cursor; errors/limits use request cleanup; close explicitly after use |
| openai_responses_stream:until_done/1 | Public until_done helper | Repeat next until eos/error, no new request; failed/incomplete do not imply completed | Does not delete stored Response; close Stream in finally |
| openai_responses_stream:get_final_response/1 | Public get_final_response helper | Drain same cursor; return completed final Response, safe error if completion missing; no polling/reconnect | Immutable result survives local close; caller closes cursor |
| openai_responses_stream:close/1 | Public stream context/close mapping | End cursor and confirm local cleanup; no DELETE | Owner/lifecycle cleanup, no further buffered delivery after close |
| openai_chat_completions_stream:next/1 | Public iterator protocol, adapted | Pull same Chat Stream; local chunk accumulator/validators; stop at event/eos/error | Existing cursor; no tool execution; errors/limits clean up |
| openai_chat_completions_stream:until_done/1 | Public until_done helper | Drain same cursor to eos/error; no new request | Caller closes Stream in finally |
| openai_chat_completions_stream:get_final_completion/1 | Public final helper for Stream; pure-state overload is Erlang extension | Drain Stream then parse snapshot, or parse supplied state immediately; pure state is not proof of EOF | Immutable output, no I/O for state; cursor input still needs close |
| openai_chat_completions_stream:current_completion_snapshot/1 | Public snapshot property adapted to a function; state input is extension | Inspect current state without reading/draining; error if absent | Immutable value; does not acquire/close resources |
| openai_chat_completions_stream:close/1 | Public stream context/close mapping | Close existing cursor; no remote operation | Confirmed cursor/request cleanup |
| openai_chat_completions_stream:new/2 | **No direct public Python counterpart**; inspired by internal state implementation | Construct pure accumulator from format/tools; no HTTP, validation setup can fail | Caller owns immutable state; no process/file/close obligation |
| openai_chat_completions_stream:handle_chunk/2 | **No direct public Python counterpart**; pure Erlang API | One local chunk transition returns new state/events or safe error; caller decides how many chunks to apply | No transport or remote ownership; previously validated tools remain unchanged by unrelated deltas |

For every cursor-consuming helper: EOF, errors, optional limits, timeout and
lifecycle cancellation remain distinct from response completion. A successful
drain does not promise a completed final model. No high-level cursor filtering
or keepalive adaptation is claimed to be identical raw wire behavior in Python.

#### openai_responses_stream

[Source and referenced types](../src/streaming/openai_responses_stream.erl).

```erlang
-spec until_done(openai_stream:stream()) -> ok | {error, openai:error()}.
-spec get_final_response(openai_stream:stream()) ->
                            {ok, openai_response:response()} |
                            {error, openai:error()}.
-spec close(openai_stream:stream()) -> ok | {error, openai:error()}.
-spec next(openai_stream:stream()) -> openai_stream:result().
```



#### openai_chat_completions_stream

[Source and referenced types](../src/streaming/openai_chat_completions_stream.erl).

```erlang
-spec new(response_format(), [map()]) ->
             {ok, state()} | {error, openai:error()}.
-spec next(openai_stream:stream()) -> openai_stream:result().
-spec until_done(openai_stream:stream()) ->
                    {ok, openai_stream:stream()} |
                    {error, openai:error()}.
-spec current_completion_snapshot(state() | openai_stream:stream()) ->
                                     {ok, openai_response:response()} |
                                     {error, openai:error()}.
-spec get_final_completion(state() | openai_stream:stream()) ->
                              {ok, openai_response:response()} |
                              {error, openai:error()}.
-spec close(openai_stream:stream()) -> ok | {error, openai:error()}.
-spec handle_chunk(state(), map()) ->
                      {ok, state(), [map()]} | {error, openai:error()}.
```


## Coverage boundaries

The inventory covers implemented resource exports, not the complete pinned SDK
or every nested model transformation. Internal exported dispatch/build/parser
callbacks are not public equivalents: request_resource/request_media, prepare,
prepare_body/prepare_create, decode_response, raw cursor plumbing, actor callbacks,
Auth source/borrowed integration and provider authorization dispatch are excluded.
Helper-opening integration plumbing is excluded, even when exported for dispatch.
Only the public resource stream functions and documented helper operations are
listed above; an export alone does not establish public API status.

Remaining boundaries include full schema namespaces/unions (notably Chat and
Responses), arbitrary Python-object casts/validators, optional br/zstd decoding,
arbitrary codec registries, typed Realtime event methods/reconnect, webhook unwrap
and event schemas, native executable/MFA discovery, provider/workload WSS and
unimplemented resource namespaces below. Gzip/deflate and the supported finite
HTTP text charsets use existing decoding; unknown content coding follows the
pinned branch, unsupported explicit charsets fail safely. See CAP-0041's public
[decoding boundary](CONTRACTS.md#buffered-decoding-and-raw-selection).

Implementation does not establish positive cloud behavior for retired endpoints,
custom voices without consent/access, `openai_models:delete/2,3` without an owned fine-tuned
model, WebRTC/SIP prerequisites, provider/admin credentials or Support-gated
stored Chat/vector attributes. Local fixtures/reference tests and live evidence
remain separate. HTTP SDP signaling is implemented; no WebRTC media engine is.

Pinned resource methods absent from this Erlang resource inventory:

- `beta.agents`: `create`, `delete`, `list`, `retrieve`, `update`.
- `beta.agents.automations`: `create`, `delete`, `list`, `pause`, `resume`, `retrieve`, `update`.
- `beta.agents.automations.invocations`: `create`, `list`, `retrieve`.
- `beta.agents.environments`: `create`, `list`, `retrieve`.
- `beta.agents.environments.files`: `create`, `list`, `prepare`, `prepare_directory`, `upload`.
- `beta.agents.environments.templates`: `create`, `delete`, `list`, `retrieve`, `update`.
- `beta.agents.sessions`: `create`, `delete`, `list`, `retrieve`, `stream`, `update`.
- `beta.agents.sessions.artifacts`: `content`, `delete`, `for_result`, `list`, `retrieve`.
- `beta.agents.sessions.events`: `create`, `stream`.
- `beta.agents.sessions.items`: `list`.
- `beta.agents.sessions.subagents`: `list`, `retrieve`.
- `beta.agents.sessions.subagents.items`: `list`.
- `beta.agents.sessions.subagents.turns`: `list`, `retrieve`.
- `beta.agents.sessions.subagents.turns.items`: `list`.
- `beta.agents.sessions.traces`: `list`.
- `beta.agents.sessions.turns`: `list`, `retrieve`.
- `beta.agents.sessions.turns.items`: `list`.
- `beta.agents.vaults`: `create`, `delete`, `list`, `retrieve`, `update`.
- `beta.agents.vaults.credentials`: `create`, `delete`, `list`, `retrieve`, `update`.
- `beta.assistants`: `create`, `delete`, `list`, `retrieve`, `update`.
- `beta.chatkit.sessions`: `cancel`, `create`.
- `beta.chatkit.threads`: `delete`, `list`, `list_items`, `retrieve`.
- `beta.realtime`: `connect`.
- `beta.realtime.sessions`: `create`.
- `beta.realtime.transcription_sessions`: `create`.
- `beta.responses`: `cancel`, `compact`, `connect`, `create`, `delete`, `retrieve`.
- `beta.responses.input_items`: `list`.
- `beta.responses.input_tokens`: `count`.
- `beta.threads`: `create`, `create_and_run`, `create_and_run_poll`, `create_and_run_stream`, `delete`, `retrieve`, `update`.
- `beta.threads.messages`: `create`, `delete`, `list`, `retrieve`, `update`.
- `beta.threads.runs`: `cancel`, `create`, `create_and_poll`, `create_and_stream`, `list`, `poll`, `retrieve`, `stream`, `submit_tool_outputs`, `submit_tool_outputs_and_poll`, `submit_tool_outputs_stream`, `update`.
- `beta.threads.runs.steps`: `list`, `retrieve`.
- `live`: `connect`.
- `live.forks`: `connect`.
- `live.sideband`: `connect`.
- `realtime.translations`: `connect`.
- `responses`: `connect`.
- `webhooks`: `create`, `delete`, `list`, `retrieve`, `rotate_secret`, `test`, `unwrap`, `update`.
- `webhooks.event_types`: `list`.

## Maintaining this reference

Every API implementation portion must update this file alongside API/CONTRACTS:
method exports, exact signatures and IDs, presence/null/defaults, mode results,
intentional deviations and examples. Keep HTTP paths and wire field names intact.
Reconcile against the pinned source, not the latest Python release. Do not turn
historical tests into fresh PASS evidence or treat unavailable live scenarios as
missing implementation. After stage 5, perform the planned full completeness
reconciliation; this inventory alone is not a claim of complete SDK parity.

