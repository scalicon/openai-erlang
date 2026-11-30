# Public contracts

The [pinned Python → Erlang API mapping](PYTHON-ERLANG-API-MAPPING.md) is the
canonical method/signature/parameter cross-reference. Tables here explain shared
contracts and intentional differences; implemented methods and explicit gaps are
reconciled in that reference. Neither table implies complete pinned SDK parity.

Usage references: [direct resource and common SDK APIs](API.md) and
[public helpers](HELPERS.md) for composed parsing, polling, uploads, traversal
and lifetime workflows. These do not imply positive live coverage of every mode.

Client lifecycle, Client/Responses/Chat requests and streaming helpers, Response/error values,
local webhook verification and direct/raw Realtime WSS are implemented in the
subsets below. Immutable Pages and explicit lazy pagination are implemented;
lazy HTTP body wrappers are implemented. Typed Realtime events remain future interfaces.
Reference:
OpenAI Python SDK **v3.52.0**, commit `311924f055110122991cc23b988a1836793551a1`.
Python counterparts follow pinned source; the Realtime WS close target below
also follows confirmed reference behavior. Full behavioral parity is not verified.
Future interfaces in the table are not instructions to create empty modules.

Implemented Client, Response, Page, Stream and Connection are opaque handles/values; their PID/map
representation is private. Error is a public, extensible map. Exported Erlang
types and specs accompany implementation, rather than empty declarations.
Error `kind` is an atom and `message` is a UTF-8 binary. Page-specific
`next_page_info` uses the tagged values described under [Pagination](#pagination).

## Platform resources

Completions, Containers/files/content, provenance checks, Conversations/items,
Decisions, Evals/runs/output items, Live sessions, Realtime calls/client secrets,
translation client secrets, Safety alerts/cases and Skills/versions/content use
the existing Client/request/Response/Page/Body/Stream machinery. The signatures
and finite casts are listed in [API](API.md#platform-resources).

| Reference behavior | Erlang mapping |
|---|---|
| Buffered model result | Immutable Response; original JSON and extras retained; existing serialization rules apply |
| NoneType successful cast | `null`, even for non-JSON or empty successful bodies; raw bytes/metadata retained independently |
| Legacy binary wrapper | Default decoded binary; metadata/entity bytes through existing raw or Body; no new wrapper |
| Cursor list | Existing immutable Page; lazy explicit continuation preserves query/options |
| Completion `stream=true` | Existing Stream of Completion Responses; raw/Body repeated parse returns the same cursor |
| Resource raw / streaming-response wrappers | `{raw, Cast}` / `{body, Cast}`, with existing close/release ownership |
| HTTP SDP signaling | Raw SDP if session omitted; multipart for explicit null/present session; no WebRTC engine |

All methods select bearer credentials explicitly; admin credentials never become
a fallback. Required named parameters, duplicate atom/binary spellings and path
identifiers validate before credentials or opening sources. Null is distinct
from omission; no additional model-specific server policy or defaults are imposed.
Extra body/query/header precedence follows the shared builder. File/files parts
use the existing finite multipart source descriptors. Computed SDP Content-Type
overrides caller Content-Type; caller Accept can override/omit the default.
Model casts retain the existing non-strict text fallback; HTTP errors classify
before any successful-body cast. The declared new schema graphs do not imply
full Pydantic serialization parity for malformed server scalar values: the
existing boolean/integer JSON projection boundary is unchanged.
These platform models share the Response container, not the Responses resource's
output semantics: `output_text/1` is not a generic accessor for them.

Finite request descriptors cover the reachable declared nested unions, lists and
configuration/event graphs for these resources, including Live/Realtime types.
They serialize JSON; they are not built-in JSON Schema validators or typed event
dispatchers. Response descriptors use the same non-strict construction and
serialization layer, isolated from descriptors of previously accepted resources.
No WSS typed-event engine, media transport, automatic tool execution, implicit
polling, remote rollback or automatic child cleanup is added.

Applications own remote objects. Conversation items must be deleted explicitly
before their parent. Eval runs must be cancelled when necessary and deleted
before the Eval; parent deletion is not treated as proof of child deletion.
Skill parent deletion may cascade versions; deleting a default version requires
changing the default first. Delete acknowledgement and subsequent GET404 are
distinct observations; neither proves physical erasure of stored data.
Issued secrets must be kept private; issuance does not start a session and no
unsupported revoke operation is invented.

## Buffered structured parsing

Chat/beta parse and Responses parse reuse the public Client pipeline, immutable
Response and existing Body owner. No new transport, schema-validation dependency,
object framework or tool execution. Schemas are application-supplied; the binary
input callback owns validation. No automatic scalar coercion for Pydantic.

| Pinned counterpart | Erlang mapping / intentional difference |
|---|---|
| `chat.completions.parse`, `beta.chat.completions.parse` | `openai_chat_completions:parse/2,3`, beta alias; typed response_format descriptor |
| `responses.parse(text_format=...,parse_as=...)` | `openai_responses:parse/2,3`, manual text_format and local output_parser function/null/undefined |
| Class-derived schema/validation | Explicit name/schema/parse descriptor and application validation |
| Parsed model members | Separate `openai_response:parsed/1` path/value list; never overwrite extras |
| Legacy raw parsed helper | New parsed-raw only: eager bytes in Body, lazy success cache, explicit release |
| Chat lazy parsed wrappers | `{body,parsed_chat_completion}`, same Body lifecycle; beta delegates |

Params/extras/header/query retain existing builder semantics. Generated
Chat's X-Stainless-Helper-Method can be overridden/omitted by request headers;
`openai_responses:parse/2,3` generates no such header, following pinned source/probes. Parser
context uses original Params, independently from shallow extra_body wire overrides.
Chat sends stream=false and accepts strict function input tools only (strict must
be exactly true). Optional root tool `parse` callbacks are stripped from the wire;
otherwise matching strict arguments decode JSON. Responses matches namespaces and
deferred self-namespace. Other JSON unions pass through without model conversion.

Responses text_format conflicts with text.format even if null. output_parser is
local only: absent/undefined inherits descriptor parse, null disables text parsing.
Effective extra_body.input participates in latest relevant configuration_update:
plain-text reset disables inferred parsing; explicit parser plus reset is invalid;
changed schema requires explicit parser or null. Only final_answer and absent/null
phases parse; commentary/unknown phases stay unparsed. Incomplete/failed buffered
status does not impose Stream's completed-only rule. Responses stream=true keeps
the pinned buffered post-parser selection: it sends the flag but creates no
semantic Stream; an SSE/non-model envelope returns safe invalid_response.

Chat checks every choice for length/content_filter (existing finish error kinds).
Those finish errors retain the available immutable completion for explicit inspection;
its data is never inserted into the diagnostic message.
Refusal/empty content does not invoke content validation. HTTP errors classify
first; local errors do not retry HTTP. Malformed envelopes -> invalid_response;
callback error/exception/bad return/non-JSON value -> validator_failed, without
logging private reasons/payload/headers. Only finite JSON-native results and
existing parsed nonfinite markers are supported, not arbitrary objects.
String binaries and object keys must be complete valid UTF-8, recursively through
arrays and objects. Invalid/overlong/surrogate/truncated sequences are rejected
without including private callback data in diagnostics. This does not constrain
raw binary transport or change the three agreed nonfinite markers.

Derived results are an opaque immutable Response component outside API data and
metadata. `parsed/1` returns `{ok,#{values=>[{Path,Value}]}}`, in wire order;
paths identify original content/text/arguments slots using zero-based positions.
Applicable unparsed slots contain null. False/0/empty/null callback values survive.
Ordinary non-parsed Response returns an empty values list. Existing to_map/to_json
retains source parsed/output_parsed/parsed_arguments extras; no derived keys are
injected or source fields removed. Custom/unknown output calls remain, unlike the
pinned Chat parser's dropping of custom calls. This is an intentional difference
from Python parsed-model serialization. Computed first-truthy output_parsed remains
unimplemented; it is not a first-non-null getter or an original server extra.

New parsed-raw returns Body, not immutable raw Response. Complete bytes are
buffered and network cleanup confirmed before return; validation is lazy in the
requesting consumer. Success caches; failure preserves bytes and retries only on
explicit parse. read/text/json do not validate; alternate casts are unsupported.
The owner stays responsive while callbacks run. close invalidates in-flight cache
commit; release closes remaining I/O and confirms cache-owner DOWN. Reentrant
parse returns concurrent_read; foreign parse retains Body's existing not_owner.
No new callback timer or forced termination of arbitrary caller code. Full cache
and successful results survive `openai_body:close/1`/`openai:close/1` until release; materialized
Response/derived values survive release. Partial consumption never enables replay.
Owner/application death frees resources. Always release in try/after. Older raw
and Body contracts stay unchanged; these differences apply only to new helpers.
An exact `true` raw request marker on a normal parse call selects the same new
Body-backed parsed-raw mapping, without a second HTTP request. Explicit raw/Body
helpers force their canonical marker like the reference wrappers; other modern
raw-marker modes retain the existing explicit unsupported-option boundary.
Both explicit parsed-raw and header-selected parsed-raw honor request raw_bytes
and decoded_bytes limits before publishing a cache, including Content-Encoding
decoding. Header selection uses the already buffered legacy HTTP result; explicit
parsed-raw can reject during network consumption. Limits are not a VM-memory cap.
No validator runs on overflow, no truncated body is presented as complete, and
no additional default cap is introduced. `openai_body:text/1` racing release returns text
from already obtained bytes/metadata or a safe closed error, never badmap.

## Lazy HTTP body lifecycle

Python `resource.with_streaming_response.method(...)` context entry maps to the
existing resource method with Options `response_mode=>{body,OriginalMode}`.
There is no separate async SDK or deferred manager factory. Header entry uses
the existing Client/auth/retry/redirect/timeout/request driver; ordinary HTTP
body reads do not use SSE framing. Resource errors are classified before a
successful Body is returned. Retryable intermediate status responses close
without reading; the final non-2xx response is fully read/decoded/classified.
Once successful headers have been delivered, body read/decode failures never
replay the request. None consumes bytes and returns null without destroying
metadata/raw data. Page parse retains the accepted continuation setup/options.

| Python | Erlang |
|---|---|
| `APIResponse.read/text/json/parse` | `openai_body:read/1`, `openai_body:text/1`, `openai_body:json/1`, `openai_body:parse/1,2` return safe result tuples; finite SDK casts only |
| `iter_bytes/iter_text/iter_lines`, underlying `iter_raw` | explicit Reader and `next/1`, no iterator process or prefetch queue |
| Response context exit / `close` | `openai_body:close/1` confirms network-driver cleanup, preserves complete cache and parser buffers |
| Generator/Stream close | `openai_stream:close/1` conclusively closes cursor; next is closed even with buffered events |
| Python object lifetime/GC | explicit `openai_body:release/1`, owner/application death; temporary cache owner, no registry/eviction |
| `stream_to_file` | decoded bytes, write/truncate, no missing-parent creation; partial file remains on error |

Full read caches decoded bytes separately from original entity bytes (after
HTTP transfer framing, before Content-Encoding). Repeated read/text/json/parse
and cache iteration work after `openai_body:close/1` and `openai:close/1`, until release.
Partial byte/text/raw iteration does not cache all data or enable replay.
Streaming Readers carry a continuation generation: use the returned NextReader;
an older Reader cannot replay buffered bytes. After `openai_body:close/1` an active Reader
may drain its already received buffers, but cannot perform another network read.
Raw iteration is consumed after a full read even though decoded bytes/text/lines
can replay the cache, matching HTTPX. Original bytes remain stored separately;
this does not invent replay for the underlying raw iterator. Page parsing retains
its original post-parser; alternate casts are explicitly unsupported instead of
pretending to parse a Page as bytes/dict (the pinned post-parser raises there).
Body read/parse/iterator pulls use the agreed creating-owner mapping; metadata,
cached-only content and close/release do not require that owner. Immutable
materialized models/pages are independently shareable.
Calling full read/ordinary parse after streamed consumption returns
`stream_consumed`; closing unread I/O returns `closed`. None/model/Page parse
uses existing descriptors, non-strict fallbacks and metadata separation.

Semantic SSE parse is lazy and caches one cursor. `openai_body:close/1` permits only
already received parser buffers to drain: packed next events can still yield;
a split next transport read cannot perform new I/O and fails. An unread closed
body fails closed. `openai_stream:close/1` explicitly discards cursor availability and
confirms its process DOWN; repeated `openai_body:parse/1` retains that same closed cursor.
A cursor actor is needed only for semantic SSE so its DOWN is independent of
cache lifetime; byte/text/line iterators have no actor. `openai_body:release/1` closes any
remaining I/O/cursor, frees cache and confirms cache-owner DOWN. Materialized
immutable Response/Page values survive release. Owner/application shutdown
cleans associated actors; `openai:close/1` closes its network context, not completed
cache. Existing finite cleanup budgets remain separate from request timeouts;
a cleanup timeout is never proof of cleanup. In particular `openai:close/1` can
report pending termination at its existing budget boundary; monitor-confirmed
completion is separate evidence.

`openai_body:with/2`, `fold/3`, and file helpers finally release, including
early halt or consumer exceptions. A Python break alone does not exit an outer
response context; the Erlang finally-release helpers make final ownership
explicit. Use try/after release when handling a Body manually. No implicit
TTL, cache eviction or global registry replaces explicit ownership.
The current Body helper implementation matches `ok = release(Body)` in `after`:
a returned cleanup error raises a `badmatch` that can replace the result or
original exception. See [helper cleanup failures](HELPERS.md#iteration-and-lifetime-helpers).

Optional request body_limits has raw_bytes/decoded_bytes/line_bytes. Missing,
undefined or null is unbounded; zero permits zero bytes. Raw/decoded counts are
cumulative per body. Invalid keys/types or negative limits return invalid_argument
before credentials or HTTP, including parsed-raw selected by header. Parsed entry
points use the same Body limit validation as explicit Body modes. Counts are
before/after Content-Encoding respectively; line budget
counts returned UTF-8 line bytes excluding delimiters. No hidden buffered1MiB,
five-layer decoder cap, SSE event cap or new timeout defaults apply to lazy
body reads. Full materialization is deliberate; incremental buffers and Gun
flow credits do not bound total VM memory. Overflow is body_too_large, is not
retried and must not present an incomplete HTTP error body as complete.

Content decoding reuses identity/gzip/deflate, reverse chains, raw-deflate
fallback and pinned ignore-unknown coding. Advertise gzip/deflate only; br/zstd
remain unsupported/unadvertised under CAP-0041. Incremental text supports the
existing OTP UTF-8/ASCII/Latin-1/UTF-16/UTF-32 aliases/replacement and split
multibyte/BOM handling. Explicit unsupported charset remains unsupported_option
instead of Python's unknown-charset UTF-8 fallback; no Python codec registry or
non-text codecs. JSON bytes use their encoding/BOM, not Content-Type charset.
Known text codecs emit complete characters immediately; only incomplete BOMs
or multibyte sequences wait for more bytes. Non-JSON text fallback decodes the
original content bytes with the HTTP charset, without prior JSON transcoding.
Text chunks count characters; lines use splitlines separators/CRLF/EOF rules.
Successful JSON/Page parsing detects JSON byte encoding/BOM independently of
the text charset. Final HTTP error bodies instead follow response.text charset
decoding before JSON classification; original raw_body bytes remain separate.
Existing buffered caps, CONNECT blocked-write and direct TLS cleanup research
remain separate; lazy-body coverage does not prove those guarantees.

## Supported Client lifecycle

Start the `openai` application before `new/1`. Only the following atom keys
are supported; binary keys and all unknown keys are rejected:

| Option | Current validation/default |
|---|---|
| `provider` | Vertex/Bedrock factory definition; current supported modes and native-discovery limits are [below](#http-provider-and-subject-authentication). |
| `workload_identity` | Subject/X.509 identity or explicit workload Auth; no API-key environment fallback. Shared Google credential Auth belongs to provider credentials, not this option. |
| `api_key` | UTF-8 binary without NUL/CR/LF, callback, null or undefined. Absent/null/undefined at construction reads OPENAI_API_KEY; explicit empty does not. Empty/absent regular credentials require an admin credential. Copy null/empty inherits the effective key/callback. Invalid values never fall back. |
| `admin_api_key` | UTF-8 binary without NUL/CR/LF, including empty; absent/null/undefined reads OPENAI_ADMIN_KEY at construction. Copy rules and per-request security are below. No callable admin provider. |
| `webhook_secret` | UTF-8 binary, including empty; absent/null/undefined reads OPENAI_WEBHOOK_SECRET at construction. Only used for local webhook verification; not an API credential. |
| `websocket_base_url` | HTTPS/WSS binary (query allowed), empty, null/undefined; no dedicated environment source. Copy and Realtime route semantics are below. |
| `base_url` | Absolute HTTPS URL with nonempty host and valid port. Absent/null/undefined at construction reads OPENAI_BASE_URL or the standard URL. Null/empty/undefined copy inherits; constructor empty still violates HTTPS URL policy. Userinfo/query/fragment remain rejected. |
| `data_residency` | Seven named HTTP regions as binaries, or absent/`undefined`/`null` for no selection; details below. Explicit region conflicts with explicit `base_url`, including `null`. |
| `organization` | UTF-8 binary without NUL/CR/LF (empty allowed), `null` or `omit`; absent/`undefined` means no argument. Construction and copy have distinct rules below. |
| `project` | Same value types and construction/copy rules as organization, independently using `OPENAI_PROJECT_ID` and OpenAI-Project. |
| `default_headers` | Ordered binary header pairs, including supported omission markers. Constructor defaults and immutable copy merge; environment behavior follows pinned Python. |
| `set_default_headers` | Replacement of custom defaults, only in `with_options`; mutually exclusive with `default_headers`. |
| `default_query` | Binary-key map, shallow constructor/copy defaults. Logical request values override whole same-named defaults before HTTP encoding. |
| `set_default_query` | Whole-map replacement, only in `with_options`; mutually exclusive with `default_query`. No new environment source. |
| `timeout` | Nonnegative integer milliseconds, `null`, or a complete connect/read/write/pool map; default connect 5000, other phases 600000. Pool waiting is not implemented. |
| `total_timeout_ms` | Nonnegative integer milliseconds or `null`; default `null` disables this separate operation deadline. |
| `max_retries` | Nonnegative integer, default 2; booleans and `null` rejected. |
| `follow_redirects` | Boolean, default `true`; at most 20 hops. |
| `tls` | Typed CA/client-certificate settings with mandatory peer/hostname verification; details in the transport contract below. |
| `trust_env` | Boolean, default `true`; controls certificate environment, not full proxy-environment support. |
| `proxy` | `null` (default direct), HTTPS URL or typed HTTPS CONNECT proxy map; HTTP/SOCKS proxies remain unsupported. |

These base_url restrictions, including rejecting its query string, are limitations of
this implementation, **not Python SDK behavior**. Values are configuration only;
connection leases are internal; public buffered requests use these settings.
Other options and undocumented `null`/`omit` positions are rejected explicitly.
`undefined` in supported overrides preserves the inherited value. Environment
for API key/base URL is not re-read by `with_options`. `OPENAI_CUSTOM_HEADERS`
is re-read at construction and copy, with inherited/explicit pairs overlaid
before the final case-insensitive request merge. See [request serialization](#request-serialization)
for formats, precedence and removal, including Authorization. The full SDK/platform
header catalog is outside the implemented subset.

A credential callback is evaluated only for a Bearer-authenticated request,
before opening a connection, never during `new` or `with_options`. It runs in
a temporary linked, monitored worker so the driver can enforce an enabled total
deadline and handle cancellation. Phase timeouts do not bound user code.
Cleanup waits for worker `DOWN`; callback
failure returns `credential_provider_failed` without sending the request or
falling back to environment. Errors expose no callback reason, stack or value.
Binary keys do not create a credential worker. User-created processes inside
callbacks are outside this cleanup guarantee.

Python accepts a synchronous zero-argument callable (an awaitable-returning
callable for AsyncOpenAI) and refreshes it for each Bearer attempt. Erlang uses
the same callback mechanism for both mappings, keeping immutable handles;
no public property of the last computed key is provided. Each retry attempt
evaluates the callback again; redirect hops within an attempt do not.

Client contexts are independent of their creators and are not automatically
restarted after failure. Derived handles keep immutable overrides and share the
original context's lifecycle. Static API keys are ordinary binaries; avoid logging full
handles/configuration. Controlled SDK diagnostics redact sensitive data, but
arbitrary printing or VM introspection does not hide credentials.

Client creation performs no network work. Startup has no hard overall deadline;
a suspended supervisor can delay it. A call racing application shutdown may
return an immediately closed handle or a normalized unavailable error. Forgotten
live contexts require explicit close or application shutdown.

For a live HTTP context, successful close confirms cleanup of all its owned HTTP
resources and coordinator termination. An independent Realtime Connection is
outside that guarantee. An already dead context returns idempotent no-op
`ok`, without confirming historical cleanup. Concurrent close is safe; old
handles never revive after application restart. An acceptance timeout reports
`phase => acceptance, close_state => unconfirmed` and does not prove acceptance
or cancellation. After acceptance, timeout reports
`phase => termination, close_state => closing`; cleanup continues independently
of the caller, and new work is rejected. Failure during active close is normalized
rather than treated as proof of cleanup. Application shutdown initiates cleanup;
its return alone is not a per-resource cleanup acknowledgement.

### HTTP client and transport configuration

The SDK owns its Gun HTTP context. Passing a ready HTTP client through
`http_client` is unsupported at construction and copy, including `null`/`undefined`;
the result is `unsupported_option`. Unlike Python OpenAI's injected HTTPX client,
there is no caller-supplied or replacement transport instance.
Gun is the only runtime transport.

Derived handles share lifecycle and connection reuse. Those behaviors cover only
that part of the Python contract; they are not an equivalent of HTTP-client
injection or full HTTPX configuration. Explicit close/application shutdown follow
the lifecycle guarantees above, without Python object-finalization semantics.
Typed TLS, HTTPS proxy and redirect options cover the implemented transport
subset described [below](#https-transport-settings); [timeout settings](#http-timeouts)
cover the documented phase/total subset. Configurable capacity limits, HTTP/SOCKS
proxy and environment routing, cookies and custom hooks/transports remain gaps.
Fixed internal capacity does not establish parity for them.

### Organization

`null` represents Python `None`; `undefined` represents an absent argument.
At construction, absent/`undefined`/`null` reads `OPENAI_ORG_ID`; an unset variable
means no organization header. An explicit binary wins without reading environment,
including `<<>>`, which sends an empty header. Constructor `omit` suppresses the
generated header without environment fallback. Invalid explicit or environment
values fail with `invalid_argument` without revealing their contents.

Copy follows the pinned Python `organization or inherited_organization`, then
constructor fallback: absent/`undefined`/`null`/`omit`/`<<>>` inherits the effective
organization. A nonempty binary replaces it. Inherited `null` (including absence)
reads the current environment again; inherited empty binary or `omit` stays as is.
Thus `omit` is not a general organization-clearing operation. Derived handles are
immutable and do not change the original or siblings. Python's mutable property
is not exposed.

Header assembly preserves Python's exact-case dictionary positions: custom
headers, generated `OpenAI-Organization`, then custom headers again. Updating an
exact name preserves its position. Consequently canonical `OpenAI-Organization`
custom headers override the generated value, whereas a differently cased custom
name can be overridden (or removed) by the later canonical generated entry.
This also applies to custom headers originating in `OPENAI_CUSTOM_HEADERS`.
Only the final wire merge is case-insensitive. Request headers override that
result regardless of casing, and request `omit` removes it. A canonical custom
`omit` likewise removes it. Provider-specific HTTP credential/account isolation is
[below](#http-provider-and-subject-authentication); WebSocket organization behavior
is outside this contract's implemented HTTP subset.

### Project

`project` accepts a UTF-8 binary without NUL/CR/LF, including `<<>>`, or `null`/
`omit`; `undefined` means an absent argument. Construction reads `OPENAI_PROJECT_ID`
only for absent/`undefined`/`null`. An unset variable means no generated project
header; an empty environment value or explicit empty binary sends an empty header.
An explicit binary or constructor `omit` bypasses environment. Invalid values fail
with `invalid_argument` without echoing their contents.

Copy follows pinned Python `project or inherited_project`, then constructor
fallback: absent/`undefined`/`null`/`omit`/`<<>>` inherits; a nonempty binary replaces.
Inherited absence/`null` re-reads the project environment; inherited empty binary
or `omit` remains unchanged. Thus neither `null` nor copy `omit` clears a project.
Organization and project resolve independently; changing one does not replace
the other, and original/sibling handles are immutable.

Both headers share Python's dictionary assembly order: custom headers, generated
OpenAI-Organization, generated OpenAI-Project, then custom headers again. Exact-case
updates preserve positions; final wire merge is case-insensitive. The organization
casing rules above therefore also apply to project, including suppression of a
differently cased custom header by a later generated `omit`. Request overrides and
removal apply last. A custom canonical OpenAI-Project may override/remove the
generated value without changing the Client option itself.

Erlang uses binary values and immutable handles rather than Python strings and
mutable client properties. NUL/CR/LF rejection is eager header-safety validation.
Provider-specific HTTP behavior is [below](#http-provider-and-subject-authentication).
Provider/workload WebSocket behavior remains outside this HTTP subset.
Local tests verify formation/precedence of both headers; live application of project
or organization by OpenAI has not been verified.

### HTTP data residency

This option selects an HTTP destination; it does not assert geographic storage,
processing location or compliance. Supported binary values map as follows:

| Value | HTTP base URL |
|---|---|
| `<<"global">>` | `https://api.openai.com/v1` |
| `<<"us">>` | `https://us.api.openai.com/v1` |
| `<<"eu">>` | `https://eu.api.openai.com/v1` |
| `<<"ae">>` | `https://ae.api.openai.com/v1` |
| `<<"au">>` | `https://au.api.openai.com/v1` |
| `<<"in">>` | `https://in.api.openai.com/v1` |
| `<<"jp">>` | `https://jp.api.openai.com/v1` |

A region replaces an inherited HTTP URL and takes precedence over OPENAI_BASE_URL,
even if the environment value is invalid. It adds no residency header/query/body
field and does not change credentials. Construction without a region uses normal
base-URL fallback; copy without a region retains the effective URL without reading
URL environment again. `null` data_residency means Python `None`: no new selection,
not a reset to global. `undefined` means an absent argument. `omit`, unknown/case-
mismatched region names and non-binary region values fail with `invalid_argument`.

With a non-null region, base-URL presence is checked before options normalization:

| `base_url` input at construction/copy | Result with a region |
|---|---|
| Absent | Select regional URL |
| `undefined` | Select regional URL; Erlang adaptation of absent/Python NotGiven |
| `null` | Conflict, as Python explicitly supplied None conflicts |
| Explicit URL | Conflict, even if equal to the selected endpoint |

Without a region, base_url null follows normal constructor fallback/copy inheritance,
as Python None does. Its explicit presence still conflicts with an explicit region
before normalization. Errors never echo supplied option values.

Chaining a different region replaces the URL again. A subsequent copy with only
an explicit base_url replaces the selected endpoint; original/sibling handles stay
unchanged. The current implementation resolves residency to effective HTTP URL,
without retaining a separate region property/process. URL joining adds a missing
slash as usual; it does not promise Python URL-object representation identity.
There is no mutable setter or new environment variable for residency.

The implemented direct/raw Realtime subset also resolves WebSocket routing from
the effective Client configuration; see [Realtime WSS](#direct-raw-realtime-wss).
X.509 supports global/us/eu mTLS transitions. Provider/workload WSS remains a future gate.
Local mappings/build-request/CT checks and a global-endpoint live request do not
constitute regional delivery or storage evidence.

### Transport status

Buffered HTTPS and sequential HTTP/1.1 reuse are implemented internally, with
cancellation, phase timeouts, optional operation deadlines and bounded cleanup.
The internal transport preserves HTTP status, headers and body, including 401.
The implemented Error layer classifies status errors for public Client requests
and Responses methods, including `authentication_error` for 401, before response
casting or raw parsing. See [Error values](API.md#error-values).

Chat Completions create/retrieve/update/delete and raw/derived-event SSE are
implemented through the same pipeline; see [Chat contracts](#chat-completions-and-streaming-helpers).

Buffered Responses `create`, `retrieve`, `delete`, `cancel`, `compact` and
`input_tokens.count` are available through the public resource modules, including
their buffered raw-response modes. They reuse the Client request pipeline,
Response/error layer, retries and timeouts; see [Responses](API.md#responses).

Models, Embeddings, Moderations and Files methods also use that pipeline, with
their model/raw/lazy HTTP Body modes; see [basic resources](#basic-resource-contracts).
Audio, Images, Uploads and Videos use the same mechanisms; see
[media mappings and service-availability boundaries](#media-resource-contracts).

Current internal limits per HTTP context are 8 registered requests and 8 connections
(including pending, busy, idle and closing connections). Exhaustion returns
`capacity_exceeded` without a waiting queue. Request and connection capacity remain
occupied until their cleanup is confirmed; unrelated requests remain usable.
The buffered accumulated response body limit is 1 MiB, checked against actual bytes.
Exceeding it returns `body_too_large` and excludes that connection from reuse.
These fixed internal limits are not Python SDK limits or public options.
Gun flow credits count messages, not bytes: a received chunk and in-flight data
may exceed the remaining body budget. This does not bound total VM memory,
pre-admission callers/drivers or SDK streaming buffers.
Responses SSE and gzip/deflate content decoding are implemented below.
Chat list/messages and Responses input-items pagination reuse that same pipeline.
Typed Realtime events and HTTP/2 remain
unimplemented. Other HTTP resource
methods and the full nested schema graph are not provided by the buffered subset.
Public Client and buffered Responses examples are available in
[examples](../examples/README.md). Local webhook signature verification is
[implemented separately](#webhook-secret-and-local-signature-verification);
it does not send an HTTP request or implement `unwrap` or webhook event models.
Stable Realtime direct/raw WSS is implemented as described
[below](#direct-raw-realtime-wss); other WS namespaces/reconnect are not.

### Responses SSE

Raw create/retrieve `stream=true` and the high-level helper share the existing
Client driver, admission, credentials, redirects and opening retries. Once a
cursor is returned, failures never replay it. Raw parse returns the SAME cursor,
without request/rewind; the SDK does not record a full SSE body and `body/1`
rejects that wrapper. This is distinct from a lazy HTTP body wrapper.

Owner-only single-reader pulls, close by any holder; owner death, Client close
and application shutdown cancel active I/O with bounded cleanup. Natural
exhaustion confirms release of I/O/admission; the retained cursor/driver state
ends on close/owner/Client/application cleanup, without holding a connection
lease. Returned immutable Response values survive close.

There is no parsed-event queue; one Gun credit permits a data message. Consume
the unparsed/decoded tail before granting more credit. This bounds delivery
count, not bytes/VM memory. No default line/event/snapshot cap; optional
`stream_limits` count UTF-8 line bytes excluding terminators and retained event
field/data bytes. `snapshot_bytes` checks each retained JSON view independently:
the current snapshot, parsed final Response, and the ordered collection of
completed items. The bound includes user-parsed values and API extras, excludes
SDK metadata, and is checked before retaining the new state. It is not a sum of
duplicate representations or a limit on the Erlang heap/VM. These optional
limits are an Erlang contract, not Python options or Python parity.
Zero rejects nonempty values. Overflow reports `stream_limit_exceeded` and
cleans I/O, never fabricating completion. Read timing applies while waiting for
network data, not consumer idle time with flow paused. Optional total deadline
includes active-operation idle time; cleanup budget is separate. Natural I/O
completion disarms operation timers. Existing direct/CONNECT write limits remain.

CR/LF/CRLF, multiline data, comments, persistent IDs and retry fields follow the
pinned decoder. Incremental HTTP content decoding precedes strict UTF-8 framing.
Unknown coding labels are ignored; gzip/deflate use shared OTP zlib, reversed
supported chains (maximum five) and raw-deflate fallback. Only gzip/deflate are
advertised. Optional br/zstd are not decoded; forcing them may fail subsequent
JSON/UTF-8 parsing. Decode output is pumped incrementally, not capped by its
chunk quantum. Buffered raw/decoded bytes retain the existing 1 MiB policy.
Original entity bytes remain separate from decoded model/error data.

failed/incomplete are events then `eos` on normal exhaustion. `until_done`
drains; `get_final_response` requires a genuine completed event, otherwise
`response_not_completed`. EOF validates UTF-8 in the last buffered line, including
a split multibyte sequence, but drops an unfinished event without dispatching it.
Invalid/incomplete UTF-8 returns safe `invalid_response` instead of Python's
UnicodeDecodeError. Transport/decode/
protocol errors remain distinct and are observed once; later next is exhausted.
The final getter drains first: new errors propagate, while already-observed
errors do not erase an existing completed cache. Completed alone does not stop
reading before EOF/`[DONE]`. Python sync close is the mapping; async HTTP/1.1
background draining for reuse is not emulated.

Application schema/validator replace Python type generation/Pydantic validation;
the SDK does not validate arbitrary schemas. Parse final-answer/null/missing
phase, never commentary/future phase. Strict function arguments use matched
name/namespace JSON parsing; typed tools may supply a local validator independently
of the wire strict flag, matching Python's typed-tool branch. It is never
sent or executed as a function call. Validator code runs in the consumer and may
block that caller, but another holder can close the independent transport loop.
Failures hide reason/stack/text. Raw roots pass through; the four high-level
wrappers rebuild pinned fields and drop extras. Nested schema audit, optional
codecs and lazy integrations remain separate from root event support.

With helper `starting_after`, every delivered domain event must have an integer
`sequence_number`; missing/null/other types return safe `invalid_response` through
the same cleanup path, never an escaping badkey. Numbers are not renumbered.
Pinned Python raises TypeError for several malformed cases but its non-strict
comparison also accepts floats/bools; this typed protocol validation rejects
those rather than claiming identical coercion. Without filtering, unknown events
retain the existing forward-compatible delivery behavior.

### Request serialization

Public Client methods expose this existing serializer; request shapes and modes
are listed in [API](API.md#client-request-methods). Implemented buffered resource
methods reuse it; unsupported resource/streaming modes remain future work.

The internal builder distinguishes raw identifiers from assembled paths: raw
segments escape `/` and `%`; assembled paths retain valid percent escapes and
reject literal/percent-encoded dot-segments. HTTP query rules follow below.

JSON data uses binary keys/text and compact UTF-8 encoding. An absent whole JSON
body, `undefined`, `omit` or whole-body `null` sends no JSON body; nested `null`
is encoded. Sentinels inside arbitrary JSON maps/arrays are errors, not pruning
instructions. Raw binary and a present JSON body are mutually exclusive for
every verb, including GET. GET supports either raw or structured body.
All methods start with Content-Type application/json even without a body or with raw bytes;
Client/request headers may override or omit it. Omission does not regenerate it.
JSON object key order is not Python insertion order.

Client header defaults use ordered binary name/value pairs. Invalid names,
NUL/CR/LF in values and malformed pairs return `invalid_argument` without echoing
their contents. `with_options(default_headers)` merges by exact, case-sensitive
name, preserving the position of replaced keys as Python dictionaries do.
`set_default_headers` replaces custom defaults, not generated SDK headers; `[]`
clears those inherited custom pairs. Passing both with non-null, non-`undefined` values
fails with `invalid_argument`. Original and sibling handles remain unchanged.

Custom header binaries are ready bytes, including non-UTF-8, not Python Unicode
strings. This byte-domain adaptation preserves the existing Erlang wire behavior.
Direct HTTPX Headers accepts bytes, but pinned SDK header rebuilding through
multi_items converts them to strings and rejects non-ASCII on re-encoding; do not
claim SDK bytes-wire parity from the HTTPX constructor alone. Credential and
organization/project validation remain separate. Whole default_headers/default_query
null supplies no constructor defaults and inherits on copy; set_default_* null
also inherits. Use empty list/map replacements to clear inherited values.

Only the final wire merge is case-insensitive. For example, existing `X-Foo: first`
followed by `x-foo: last` still sends `last` after replacing `X-Foo` alone.
Request headers override Client/generated defaults; `omit` removes a header and
`undefined` inherits. Removal markers survive until final merge; removed defaults
are not regenerated. Organization/project generated-header positioning is
described in their respective sections above.

`OPENAI_CUSTOM_HEADERS` is read at `new/1` and again at every `with_options/2`,
not per request. Lines split on LF; lines without a colon are ignored. The first
colon separates name/value, both stripped of surrounding whitespace. Repeated
exact names replace earlier values in place. Environment pairs are overlaid by
explicit/inherited pairs with the same exact-case dictionary rules. A copy keeps
old matching inherited values but can pick up new environment keys; replacement
with `[]` allows current environment values to apply. Invalid/forbidden environment
headers fail with safe `invalid_argument`.

Consequently an empty `with_options(Client, #{})` inherits effective configuration
but can change it through this header re-read or fallback for absent/null
organization/project. It may fail if the current environment is invalid. API key
and base URL are inherited without reading their environment again.

Generated Bearer Authorization participates in this same merge, before Client/
environment/request headers. Mixed-case values cannot produce duplicate final
Authorization headers. Request `omit` explicitly allows its absence; `undefined`
inherits and is not explicit omission. Client-only `omit` that leaves no final
Authorization returns `missing_credentials` without sending an HTTP request:
pinned Python raises TypeError in this case. A later request override can restore
Authorization, or a request `omit` can explicitly allow it to remain absent.
Construction requires a regular or admin credential; an admin-only Client is
valid but does not make its admin key a fallback for Bearer-only resources.

For each Bearer attempt the callback is evaluated once even with override/removal.
The resolved key is a generated default; explicit Client/request authorization
still follows the merge rules. Callback failure returns `credential_provider_failed`
before opening a connection or sending the request, without environment fallback,
exception reason/stack or returned values in diagnostics. No mutable last-key
property is exposed. A new retry starts with the original effective configuration
and re-evaluates the callback, including after a foreign-origin redirect chain.
Credentials stripped within that chain stay stripped for its remaining hops.

Host, Content-Length, Transfer-Encoding and Connection remain reserved. An absolute
HTTPS request URL normally matches the scheme, case-insensitive host and
effective port of the effective Client base_url. Missing port equals 443; DNS
is not consulted and different host spellings/ports are not treated as aliases.
Derived/residency options determine this effective origin, not the original
coordinator's base URL. A direct foreign origin requires explicit final request
Authorization omission; otherwise it is rejected with `invalid_argument` before
calling a credential callback or checking out a connection. An override value,
Client-only omission or omission followed by a request override does not qualify.
This is an intentional security difference: Python sends Bearer to direct
absolute foreign URLs too. An allowed request omit still evaluates the callback
and callback failure still prevents sending, without environment fallback.

Direct foreign requests do not inherit Client custom/generated headers, including
organization/project. Explicit request headers remain caller-controlled. Target
client certificates are removed for a foreign destination, including redirects;
CA verification remains active. A separately configured proxy certificate belongs
only to that proxy. These security differences avoid implicit forwarding of
account credentials; Python preserves more headers. They do not implement the
separate X.509 token authentication protocol.

An absolute URL uses its own path without a base-path prefix; an empty path means
`/`. Relative paths retain the existing base-path join. Unicode path text is URI-
encoded, existing percent escapes remain intact, and literal/percent-encoded
dot-segments are rejected as before. Userinfo and fragment remain rejected.
Embedded query is preserved as raw URI bytes if effective structured query is
empty after omission. Otherwise URL parameters become a Mapping (the first value
of repeated URL keys wins), effective defaults/request query override it, and the
result is encoded. `omit` is removed before this URL merge: omitting the only
structured key does not erase a same-named URL parameter; `null` participates in
the merge and vanishes during encoding. This matches the selected Python source.
For a signed URL requiring byte preservation, clear inherited query and add no
structured query. Do not infer an anonymous mode or automatic signature repair.
Structured arrays/bracket and explicit repeated-pair rules remain as documented.
Scheme-relative URLs and
non-HTTPS URLs are not accepted by the HTTP request pipeline.

These URL restrictions are not full Python URL parity. Pinned Python accepts more
URL components and normalizes some literal dot-segments; these behaviors are not
adopted here. Files content downloads use the explicit resource methods described
below; generic signed URL support alone does not establish a resource contract.
An explicit Client base_url still chooses the trusted HTTPS destination, including
when a derived handle inherits credentials; it is not an arbitrary-URL policy.
Redirects follow by default, matching the SDK wrapper (not bare HTTPX's default),
with at most 20 hops. Explicit false returns original 3xx status/headers/body.
Relative Location resolves against the current URL; 301 POST, 302 except HEAD/QUERY,
and 303 except HEAD become GET without a body; 307/308 retain method/body. Headers
are derived from the previous wire request: credentials/default query are not
rebuilt and the callback is not reevaluated per hop. Cross-origin Authorization
is removed and is not restored on a later return to the original origin.
Foreign hops also remove account headers and inherited Client custom header names.
This is stricter than Python's retention of custom/account headers. HTTPS downgrade
or an unsupported Location returns `invalid_redirect`; exceeding the hop budget
returns `too_many_redirects`. Redirects share the optional original overall deadline and
cancellation/cleanup. They are not transport-failure retries or hidden replay.
Cross-origin hops release the previous connection after confirmed cleanup before
acquiring the next one, so a redirect chain does not fill the context's idle slots.
Cookie storage/Set-Cookie/redirect cookies are not implemented; no cookie parity
is claimed. HTTP/SOCKS proxy and provider/WSS integration remain future
capabilities. Non-GET requests default to Content-Type application/json; the SDK/platform header
catalog is incomplete. Query merge/encoding rules follow below.

### Buffered decoding and raw selection

Buffered parsing follows pinned non-strict response behavior. For a Content-Type
whose media value ends in `json`, decode JSON; malformed JSON returns
`invalid_response`. On other or missing Content-Type, JSON mode returns text;
model modes try JSON first and otherwise return text. JSON objects become model
values in a model mode; scalars/arrays remain JSON-native in this subset. Model
methods can therefore succeed without a model wrapper. This does not implement
all Pydantic loose conversions for nested models.

Text mode returns a decoded UTF-8 binary, not an opaque response. Supported OTP
codecs are UTF-8 (including UTF-8-SIG), ISO-8859-1/latin1, ASCII, UTF-16 and UTF-32
with generic BOM selection or explicit LE/BE. Standard Python aliases for these
families are recognized; casing, hyphens and underscores are normalized for
charset lookup only. Invalid/truncated sequences use replacement characters;
generic UTF-16/32 without a required BOM is invalid. Without a charset parameter,
UTF-8 is used. Every explicitly supplied unsupported charset, including unknown
labels and non-text codec names, returns safe `unsupported_option` even for an
empty body. This is narrower than Python/HTTPX, which can fall back to UTF-8 for
unknown labels and has a broader codec set. Only the supported HTTP text decoders
and their aliases are retained; no Python codec registry or non-text codecs are
emulated. Charset coverage and optional br/zstd decompression remain incomplete; shared incremental gzip/deflate decoding is implemented.

Binary/raw wrappers keep the original received bytes and metadata. Raw parse
uses the same decoding rules and is repeatable after Client close; text parse
returns binary. `body/1` never changes its meaning to decoded text. Decoded text
size is not a total VM memory guarantee; HTTP input limits remain as documented.

The exact request marker `X-Stainless-Raw-Response: true` selects a buffered raw
wrapper. Other nonempty values select Python's modern response path; that
capability is explicitly unsupported here, including lazy behavior. Empty/absent
marker does not enable it. Explicit raw mode remains supported. Raw helpers
insert the canonical marker into ordered request headers: replace the exact
canonical spelling in place, otherwise append. Final case-insensitive merge
still determines which spelling wins. A canonical omit is replaced by true;
canonical omit followed by lowercase false leaves false and is unsupported.
Client/environment/request priorities and safe HTTP errors before cast remain
unchanged. Raw bytes do not imply HTTPX decoded-content or full wrapper parity.

### Public Client requests

`copy/2` is exactly `with_options/2`: supported option validation, immutable
overrides, environment re-read rules and shared HTTP lifecycle are unchanged.
Closing either handle closes that context. Python exposes `with_options` as an
alias of `copy`; this mapping does not enable unsupported provider or HTTP-client
injection options. Supported websocket_base_url uses the same immutable copy.
`is_closed/1` observes coordinator status: running is false;
closing or dead is true, including stale handles after application restart.
It neither admits another operation atomically nor confirms historical cleanup.
Malformed handles and unexpected/unconfirmed queries return normalized errors.
Existing close ACK/cleanup/DOWN/timeout guarantees above remain unchanged.

All public request/verb methods use one buffered HTTP pipeline. They validate
shape/mode/options before credential evaluation or checkout, create an internal
request reference, inherit effective Client settings and classify the final HTTP
result only after retry policy finishes. Request timeout/retry overrides retain
their existing precedence; a total deadline is not reset across attempts/hops.
Transport errors pass through normalized; raw HTTP transport remains internal
and unchanged in its status-result contract. There is no second network driver,
async client implementation or resource-specific model parser in this facade.

Required `response_mode` adapts Python's required `cast_to` to the existing finite
mode set. `json` returns JSON-native data directly. `responses` returns the audited
ordinary model value, with the documented non-strict native/text fallbacks.
`text` returns decoded UTF-8 binary. Generic Client `binary` retains an opaque
buffered Response with bytes/metadata; binary resource methods return decoded
bytes directly, with metadata/entity bytes available through raw/Body.
Raw wraps any supported mode without
parsing successful data, retaining bytes/status/headers/request ID; `parse/1`
later returns that mode's existing result (decoded binary for text, a Response
for generic Client binary).
Raw still classifies non-2xx responses immediately after retry exhaustion.
Malformed successful JSON is not retried. An empty success body needs text,
binary/raw or none mode; finite NoneType is supported, while arbitrary casts/coercion and automatic
optional codecs are not supported. Full schema audit remains separate.

Public request input uses atom method and binary path, with query/headers/json/raw
body or explicit upload source. Verb helpers fix method and pass the same fields in their options.
Python body maps to Erlang json, Python content to body; multipart uses ordered files pairs.
Existing positional omission/null/GET semantics are unchanged; unsupported request fields
and arbitrary iterators fail explicitly. Responses SSE uses the same pipeline. URL/TLS/auth/redirect
restrictions remain those already documented, including explicit Authorization
omission for a direct foreign origin. No public cancellation/async framework is
introduced; owner/Client shutdown still use the existing monitored driver lifecycle.

Concurrent callers use independent Erlang processes with one shared Client or
immutable derived handles. Network waits and response processing stay outside
the coordinator. A caller must join its workers before closing the shared Client
when it wants their results; close during requests instead triggers existing cleanup.
Returned Response values are process-free and remain usable after close.

### Client platform headers

`platform_headers/0` is a pure read-only helper returning six ordered binary pairs,
adapting Python's instance method/dictionary. It needs no Client or new process.
Defaults identify this library, never Python:

| Header | Erlang default |
|---|---|
| X-Stainless-Lang | `erlang` |
| X-Stainless-Package-Version | Loaded application's actual version; `unknown` if not loaded |
| X-Stainless-OS | VM OS mapped to MacOS/Linux/Windows/FreeBSD/OpenBSD, otherwise Unknown |
| X-Stainless-Arch | x64/arm64/arm/x32, otherwise `other:` plus the VM machine name |
| X-Stainless-Runtime | `Erlang/OTP` |
| X-Stainless-Runtime-Version | VM OTP release (major release, not a fabricated Python or full patch version) |

Requests additionally generate `User-Agent: OpenAI/Erlang <package-version>` and
`X-Stainless-Async: false`. The latter describes synchronous-returning functions;
it does not prohibit concurrent processes. Python sync uses false, while Python
async uses `async:<library>`: the single Erlang mechanism deliberately does not
imitate either Python runtime/library identity.

Defaults merge with Client headers using case-sensitive dictionary positions,
then existing case-insensitive wire merging with request overrides/removals.
Client configuration ordering/casing and omission markers are preserved until
that final merge. Ordinary SDK metadata is separate from account/custom headers
for foreign-origin isolation. Once a redirect strips a custom override, it is
not regenerated during that chain. Effective read timeout is emitted in seconds
as `x-stainless-read-timeout` for non-null read settings; null generates no value.
Like retry-count, this late generated header overwrites Client defaults, but an
explicit request value/omit takes precedence. Request undefined inherits.
Remaining backend-default differences, compression and full Python header/type
parity are not implied by implementing these fields.
In particular, omitting User-Agent removes it on the Erlang wire; Python's SDK
omission is followed by HTTPX adding its own backend User-Agent. This observed
backend difference is not hidden as identical wire behavior.

### HTTP timeouts

Client and request phase timeout values use integer milliseconds, adapting Python
seconds/Timeout objects. Defaults are connect 5000 and read/write/pool 600000.
A scalar sets every phase; a map requires exactly all four fields and replaces
the entire timeout value. `null` disables phases; absent/`undefined` inherits.
Request overrides win over immutable derived Client settings, then original
Client settings. Invalid values return safe `invalid_argument` errors; no timeout
environment variable is read. There is no injected HTTP-client configuration.

`total_timeout_ms` is an independent Erlang extension, disabled (`null`) by default.
When enabled, its monotonic deadline starts on entry to the operation, including
preparation, admission, credentials, all redirect hops and response reading.
Chunks and redirects never reset it. `timeout => null` leaves an explicitly
inherited total cap intact; set `total_timeout_ms => null` to disable that too.
The internal `timeout_ms` spelling remains an explicit alias of total timeout for
existing tooling/tests. Both total spellings together are rejected, even with
`undefined`; absent legacy options no longer impose the former 5000ms total cap.

DNS resolution, TCP connect and each TLS handshake receive their own connect
budget starting at that operation. Proxy TLS and target TLS are separate operations.
CONNECT request sending uses write and its response waiting uses read; target
readiness still requires `gun_tunnel_up`. Reuse skips completed connection phases.
The former overall 30000ms checkout cap is not applied to HTTP phase settings.

Read waiting begins after transport send, then resets on actual observable response
progress (response start, headers and nonempty body data), not service messages.
It does not cap the sum of body transfer time. Gun does not expose every partial
header/chunk-framing socket read: this is a progress timer at the Gun event/data
boundary, not a claim of identical raw-socket read timing to HTTPX. Total, when
enabled, still limits the whole transfer.

Direct write timing spans Gun's real transport send start/return, not the
return of asynchronous `gun:request`. A completion event alone does not certify
send success: subsequent Gun errors still fail the operation. It never proves
remote application receipt or draining an inet driver buffer. The controlled
regression suspends the TLS sender and observes Gun blocked inside transport send.
It confirms the write timeout result and worker/Gun termination without resuming
that sender. Full TLS-child/socket cleanup with the sender still suspended is
not established: the no-resume experiment left resources alive, and test teardown
resumes the sender and explicitly closes the test connection before confirming
receiver/sender/server termination. Assertion unwind follows the same teardown:
any still-owned test leases are cancelled through the SDK before TLS close.
These assisted steps follow the runtime timeout/worker/Gun assertions and do not
prove autonomous cleanup. This is a timer/worker
termination check, not proof of autonomous cleanup of a blocked send or
peer-induced TCP backpressure. That cleanup coverage remains unverified and is
tracked as separate direct-TLS cleanup research, not part of the HTTPS CONNECT
write-timeout investigation. An artificially suspended OTP process does not
establish how cleanup behaves under real transport backpressure.
Timeout cancels the operation and excludes the
connection from reuse. HTTPS CONNECT write limitations are documented below.
Pool has no waiting queue in this implementation: its configured field is
inapplicable, and `capacity_exceeded` is not `PoolTimeout` or a phase timeout.

Zero expires on entering its phase; a ready reused connection skips connect.
Credential callbacks precede transport phases, so only an enabled total deadline
limits a hung callback. With all timers disabled a request may wait indefinitely,
but cancel, owner death, Client close and application shutdown still trigger
monitor-confirmed cleanup. Cleanup has its own finite 2000ms budget; expiry yields
`cleanup_timeout` and does not prove that resources terminated. Timeout errors have
`kind => timeout` and `phase => connect | read | write | total`; credentials and
arbitrary callback/peer state are not included. Phase timeouts can be retried as
described below; a total deadline is never retried or renewed.

### HTTP retries

`max_retries` defaults to 2 additional attempts. Client construction and immutable
copy accept a nonnegative integer, with absent/`undefined` inheriting; request
overrides take precedence. `0` disables retries. `null`, negatives, floats and
booleans return safe `invalid_argument`. Python technically accepts bool as an
integer; rejecting Erlang booleans is an explicit type adaptation. No retry
environment variable is read. The same mechanism serves sync/async mappings.

Buffered HTTP errors retry by default for 408, 409, 429 and 500–599. An exact
`x-should-retry: true` permits other error statuses (including a non-followed 3xx);
`false` suppresses retries. Successful 2xx responses are not retried. Header names
are case-insensitive; these hint values are case-sensitive. Before the hint,
a finite parsed server delay greater than 120 seconds vetoes a retry.

`Retry-After-ms` has priority over numeric `Retry-After`, then an HTTP date.
A successfully parsed zero, negative or nonfinite numeric value selects backoff
without falling through to a lower-priority header. Invalid numeric values may
fall through. Positive numeric overflow is an excessive delay and vetoes retry;
literal `inf`/`nan` instead select backoff. Positive finite delays up to and including
120 seconds are honored without jitter. Dates use wall time; waiting uses a
monotonic clock. Otherwise delay is `min(500 * 2^retry_index, 8000)` milliseconds,
reduced by uniformly sampled 0–25% jitter, starting at index zero. The final delay
is rounded upwards to a whole millisecond, an Erlang timing adaptation.

Connection failures and connect/read/write timeouts are retryable. Python
`TooManyRedirects` is a request error and retries the entire original operation;
the exhausted Erlang result retains `too_many_redirects`. Callback failures,
validation/security errors, cancellation, Client close, total deadline, capacity
refusal, body limit and unconfirmed cleanup do not start another attempt.
Malformed model/JSON classification happens above the raw transport and is not a
transport retry. HTTP status results stay raw; exhaustion returns the last HTTP
response unchanged, or the last transport error, without an exhaustion wrapper.

Each attempt starts with the original prepared request and effective Client
configuration, not the previous redirect's request. Binary/raw and prepared JSON
bodies are replayable unchanged; upload sources follow the explicit replay rules below.
All methods may retry, including POST. Replayability does not imply exactly-once
execution. Pinned Python configures no automatic idempotency header; neither does
this SDK. An explicitly supplied `Idempotency-Key` is preserved across attempts,
subject to the same redirect header isolation as other custom headers.

`x-stainless-retry-count` is zero-based per attempt and unchanged across its hops.
Like Python, it is added after Client defaults; only explicit request headers can
override or omit it. Request `undefined` inherits the generated count. This does
not implement the remaining SDK/platform header catalog.

The preceding connection must be checked in or destructively released with
confirmation before backoff. A complete reusable error response may reuse its
connection; an incomplete/failed response cannot. Backoff holds request admission
capacity, not a busy connection. It uses the driver's receive timeout, so cancel,
owner death, Client/application shutdown and the optional total deadline remain
active. Phase timers restart for actual transport phases of the next attempt;
the total deadline covers attempts, redirects, callbacks, cleanup and backoff.
Cleanup keeps its separate finite budget and expiry never proves cleanup.

Read timing remains at Gun event/data boundaries; pool timeout is inapplicable
without a queue. HTTPS CONNECT write parity and full direct blocked-write TLS
cleanup remain unverified under the existing research gates. Retry support does
not establish either property or streaming replay/backpressure guarantees.

### Multipart uploads

The generic Client pipeline accepts finite source/part descriptors, documented in
[API](API.md#multipart-and-upload-sources). HTTP body uploads are independent of
SSE/download Body cursors. No new transport, registry or runtime dependency is used.

| Pinned Python | Erlang mapping |
|---|---|
| bytes | Binary source, unchanged bytes; bare part filename defaults to upload |
| PathLike, eagerly read by `_files.py` | `{path, Path}` snapshots bytes in the cancellable source worker before credentials/network |
| Binary file-like, borrowed by HTTPX | `{file, Path}` is SDK-owned and streamed from the opened file; `{producer, Spec}` provides explicit callback ownership. No borrowed opaque IO handle is accepted |
| Optional filename/MIME/part headers | Binary/null tuple fields and ordered binary headers; filename escaping, repeated file pairs, CRLF and boundaries follow the finite reference vectors |
| Platform-extensible mimetypes inference | Existing cowlib table, with explicit MIME/header override. This is deterministic Erlang mapping, not parity with every host's Python registry |
| Iterable content | Explicit producer open/next/close and optional reset/length; arbitrary iterable objects are not emulated |

Binary source data is never transcoded. Names/filenames are UTF-8; form-parameter
escaping follows HTTPX, including quotes, backslash and its control-character
rules. MIME inference omits Content-Type when filename is null/empty; otherwise
unknown extensions use application/octet-stream. Explicit per-part Content-Type
takes precedence over tuple MIME. Header values retain bytes and reject forbidden
controls. Existing request framing-header protection remains in effect.
For example, the checked cowlib2.22.0 table infers application/octet-stream for
`.md`, while the pinned Python environment infers text/markdown. Supply an explicit
MIME to avoid dependence on either table; no Python codec/MIME registry is emulated.

Content-Type marker selection occurs after Client/environment/request header
merge. A multipart marker without boundary delegates a generated boundary;
explicit boundary is retained. The ordinary `json` map becomes form fields only
when the effective SDK Content-Type selects multipart, matching the reference
builder. The marker also forces multipart without files, including an empty form;
raw `body` plus that selector is rejected, as pinned Python rejects content+multipart.
An ordinary API-key callback can be evaluated before that rejection; no source is opened.
Arrays become bracketed repeated fields; the pinned serializer's replacement of
an initial empty repeated value is retained. Without that marker, files
still encode as multipart but do not silently turn an unrelated JSON body into
form data; an explicit non-multipart Content-Type is not rewritten. Omitted
Content-Type is supplied by the multipart transport encoder. Maps have Erlang map
order, not Python insertion order; ordered file pairs preserve order/repetition.
Internal per-endpoint encoded text/JSON parts shallow-merge extras, retain nested
JSON and explicit null, remove omit/undefined, and use a raw alternative only for
the sole eligible field with no existing files. Files consumes this encoder;
other resource-specific bindings remain separate.

The worker opens sources for one logical request, not Client construction/copy.
Owned files are closed on terminal paths. It retains the same descriptor across
attempts; it does not silently reopen a replaced path. Seekable multipart files
start at zero. A producer reset promises identical bytes; the SDK does not snapshot
caller mutations or recreate one-shot external effects. Reset runs after confirmed
network cleanup and before new credentials, checkout or headers. All sources must
be replayable before any reset; failure stops retry and preserves the prior HTTP
status. Binary/path snapshots replay their prepared bytes. Body-changing redirects
drop the source body; body-preserving redirects reuse it after reset.

**Agreed difference:** a non-replayable producer is not resent on a body-preserving
redirect or workload auth replay; `body_not_replayable` and cleanup replace a second
send. HTTPX can rerender an exhausted non-seekable multipart part on redirect; its
retry rewind guard is a different path. On retry exhaustion/non-replayable retry,
the last HTTP status remains available. Credential refresh, original-attempt input,
redirect isolation and user Idempotency-Key retain existing pipeline rules.

An unknown-length source uses chunked HTTP/1 framing; known aggregate length uses
Content-Length. The source worker pulls operational chunks up to64KiB, validates
declared length and does not enqueue the next chunk until `gun:stream_info/2` from
the same sender has passed the preceding `gun:data/4` cast. For the existing
HTTP/1 direct TLS and HTTPS CONNECT paths this orders Gun's transport send boundary;
it is **not peer receipt**, an HTTP/2 guarantee or a VM memory cap. OS/TLS buffers
remain. Source reads/callbacks are governed by total deadline and lifecycle; write
phase applies while sending, read phase after request completion. No new timeout
default/hidden upload cap is introduced. SigV4 sources require replayability for an
incremental prehash/reset; no unsigned fallback is used.

Cancellation/owner or Client/application shutdown stops further work and uses the
existing finite cleanup budget. Successful cleanup requires source close/worker
DOWN and network cleanup acknowledgements. A blocked/failed close returns
cleanup_timeout; killing a callback worker is not proof that arbitrary external
resources created by that callback were released. SDK-owned OTP file descriptors
belong to the worker; caller-owned captured resources remain caller responsibility.
Source/read/reset failures use safe errors and are not transport retries. Optional
HTTP response limits, CAP-0039 CONNECT integration and CAP-0040 direct TLS cleanup
verification retain their separate boundaries; this API does not close those tasks.

### HTTPS transport settings

Client `tls` is an Erlang mapping of the relevant SSLContext functionality, not
HTTP-client injection or arbitrary OTP SSL options. Verification is always peer
and hostname verification, unlike Python's optional `verify=False`. Explicit CA
bytes/file/directory win over `SSL_CERT_FILE`, then `SSL_CERT_DIR`; certificate
environment is read only when constructing or explicitly replacing TLS settings
with `trust_env=true`. Empty copies inherit the snapshot. Default system trust
is loaded lazily by the worker from OTP's CA store; Python's selected backend may
use platform truststore/OpenSSL instead. A CA directory loads OpenSSL-style
`subject_hash.N` PEM entries with matching subject hashes in deterministic order;
unhashed files are ignored. Loading is eager rather than OpenSSL's lazy lookup.
It must yield valid certificates.

Certificate/key PEM material is loaded before coordinator initialization and
stored as immutable TLS values. Client cert/key/password configure transport
mTLS only, not token exchange, workload/provider identity or special mTLS API
endpoint selection. Changing TLS settings derives a separate connection identity;
mutating a PEM file does not mutate already loaded handles. API keys are still
per-request values and are not connection identity.

An explicit HTTPS proxy has its own TLS trust/client certificate settings and
CONNECT headers/auth. The worker owns Gun throughout proxy TLS, CONNECT and
target TLS; `gun_up` for a proxy is not target readiness. A correlated
`gun_tunnel_up` is required before granting a lease; the tunnel route is retained
for later requests. Reuse is confined to one context, target origin and effective
target/proxy TLS/auth configuration. Proxy auth goes only to CONNECT; OpenAI auth
goes only inside target TLS. There is no direct fallback or automatic reconnect.

Close/cancel/startup failure retain the established monitor-based cleanup and
bounded escalation. A pending CONNECT may require escalation and exceed close's
confirmation budget: timeout still means closing, not confirmed cleanup. Gun and
its tunnel processes must terminate before cleanup is claimed. HTTP/SOCKS proxies,
proxy environment/NO_PROXY, cookies, SDK WSS and provider/workload WSS integration are
not implemented by this HTTPS proxy subset. Cookie handling will need its own
request/redirect lifecycle tests; dropping explicit Cookie on a redirect does not
constitute a cookie jar.

SDK write timeout, cancellation and confirmed cleanup during a blocked send
through HTTPS CONNECT require integration validation, including finite and
disabled write timeouts. Direct blocked-write TLS cleanup is tracked separately.

### HTTP query defaults and encoding

Query values are UTF-8 binaries, integers, finite floats, booleans, `null`, lists
and nested binary-key maps. Client query defaults accept maps, as Python's
Mapping contract does. Merge is shallow: an overridden nested value replaces
the whole inherited value, without retaining its old children. The same applies
when request query overrides a Client default. `set_default_query` replaces all
defaults; `#{}` clears them. Combining `default_query` and `set_default_query`
with non-`undefined` values returns `invalid_argument`. No query environment
variable is read.

Logical values merge before encoding. At a top-level query key, `omit` removes
the inherited value; `null` replaces it and disappears during encoding. Empty
maps/lists also emit no parameters, while empty strings remain. `undefined`
preserves an inherited value in merge positions as an Erlang adaptation.
Replacement discards the inherited map, so undefined entries in a replacement
simply emit nothing. Nested nulls are omitted; nested sentinels are errors,
without recursive sentinel pruning.

HTTP arrays encode as `tag[]=a&tag[]=b`, matching pinned OpenAI/AsyncOpenAI;
nested maps use bracket names too. Explicit ordered request pairs may repeat
scalar keys as `tag=a&tag=b`. They preserve their order and repetitions after
removing same-named defaults. Unoverridden defaults precede those pairs.
Python Mapping represents repeated values with arrays, not duplicate logical
keys. Consequently, duplicate request keys containing any `omit` or `undefined`
are rejected with `invalid_argument`, rather than guessing a merge rule.
Maps use deterministic binary-key order, not Python insertion order.
WebSocket query rules are separate and unchanged. Embedded HTTP request query
follows the raw-preservation and structured-merge rules described above.

### Buffered Responses create

`openai_responses:create/2,3` binds the pinned Python generated `Responses.create`
signature to the existing public POST pipeline. It adds no transport or process.
The two supported modes are ordinary `responses` (default) and `{raw, responses}`.
The complete named body-parameter list is in `openai_responses:create_params()`;
accepting a parameter does not imply a complete nested model descriptor.

Params use known atom keys. A binary spelling, or both atom/binary spellings, is
invalid rather than an implicit alias. Extra body dictionaries use binary keys;
atom keys there are invalid, including collisions with binary keys. Unknown named
atom parameters/options are unsupported; unknown API fields can be supplied
explicitly through `extra_body`. Nested API data keys/text remain binaries and
external data never creates atoms. Model IDs are open binaries.

As in the pinned method, all named arguments are optional locally, including
model/input. The SDK does not insert model, store, max_output_tokens or other
server defaults and does not validate server-required fields/ranges. Known atom
names are converted to their API names. Missing, `undefined` and `omit` remove a
named argument. Explicit null is preserved, including `stream => null`, which
selects buffered processing. `undefined` is the Erlang absent-value adaptation.

`extra_body` is a shallow, later merge over the prepared named body: a nested
object replaces that entire named object; top-level `omit` removes the named
field; `undefined` contributes no override; explicit field null survives. Whole
extra_body null/undefined means no extra mapping. Extra headers/query have the
existing request-over-Client precedence, ordered binary pairs and query encoding.
Whole extra_headers/extra_query null/undefined supplies no request override.
Do not pre-collapse header casing or query repetition in the resource layer.

Omission is supported at explicit SDK TypedDict boundaries, never by a global
recursive filter. The following table defines the conversion boundary; each
remaining union is either JSON pass-through or explicitly rejected:

| Parameter/branch | Buffered behavior |
|---|---|
| `input` binary | Send UTF-8 text unchanged. |
| `input` message objects with role/content or type=message | TypedDict omission on that message; content strings unchanged, content input_text objects receive TypedDict omission. No message defaults are inserted. |
| Other input items/content variants: image/audio/file, previous output/refusal, reasoning, function/custom/computer/search/code/shell/MCP/compaction/program/item-reference variants | JSON-native pass-through without model-specific transforms. No tool execution, file loading, Base64 conversion or iterable conversion. Sentinels inside these opaque branches are invalid JSON arguments. |
| `text` and its `format` object | TypedDict omission; API `schema` remains `schema` on requests. The schema dictionary is user JSON, not a TypedDict to prune or a validation instruction for the SDK. Unknown format tags remain JSON data. |
| `reasoning`, `access_programs`, `prompt`, `prompt_cache_options`, `stream_options` | TypedDict omission at that object boundary; prompt.variables remains arbitrary user JSON. |
| `context_management`, `conversation` string/object union, `image`, `moderation`, `include`, `tool_choice` string/object union, all `tools` variants, input_text.prompt_cache_breakpoint | JSON-native pass-through without nested model-specific transforms. Nested sentinels are rejected rather than silently pruned. |
| `metadata`, schema/variables dictionaries, unknown extra-body fields | Arbitrary JSON preserved, including nested nulls and array order. No recursive omission or atom-key aliases. |
| Python datetime/BaseModel/file/generator values, non-JSON atoms or nested SDK sentinels outside the boundaries above | Explicit safe invalid_argument; no Python-object coercion/validation framework. |
| Named `stream=true` | Pull SSE cursor; raw parse shares it without HTTP/rewind. Later extra_body/query change wire values, not return mode, following Python. Lazy Body uses its separately documented lifecycle; arbitrary casts remain unsupported. |

These are representation checks, not a claim of Python strict validation or a
complete union audit. Each uncovered branch above is allowed only as JSON; its
model-specific omission/coercion/advanced serialization remains unsupported.

Both modes classify final non-2xx results after retries; raw mode does not suppress
HTTP errors. Successful HTTP with the response’s `<<"status">>` field failed/incomplete stays a
successful Response value, preserving its error/incomplete_details fields.
Original raw_body and the selected body key in the error map remain distinct. Retryable POST does
not imply exactly-once generation; a lost response can hide a completed action.

The raw value is already fully buffered: metadata/status/headers/request_id/body
are available immediately, parse is repeatable and performs no I/O. Parsed values
keep the same originating metadata. Client close does not invalidate either value.
Unlike Python's buffered LegacyAPIResponse object, it has no close/is_closed or
mutable HTTP request object; there is no remaining lease to release. The existing
response_mode selects raw behavior without reproducing a private Python control
header. This is separate from with_streaming_response and create(stream=True).

Ordinary descriptors additionally cover ResponseUsage, its input/output/cache-write
details, ResponseError code/message/param/type, IncompleteDetails and Reasoning.
ResponseError.misalignment and other tool/annotation/logprob/output unions remain
opaque; default serialization preserves their JSON. Advanced serialization that
needs their unavailable descriptors returns unsupported_option. Unknown response
fields remain data; metadata never becomes API JSON. Structured-output parsing,
schema validation and the rest of the nested namespace remain separate from implemented SSE event roots.

Remaining response branches `access_programs`, non-string `instructions`,
`conversation`, `image`, `input_transformations`, `moderation`, `prompt`,
`prompt_cache_diagnostics`, `prompt_cache_options`, `tool_usage`, `tool_choice`,
`tools`, annotations/logprobs/misalignment and unrecognized output/content/format
variants are JSON pass-through under default serialization. Their model-specific
aliases/defaults/exclusions are not implemented; a requested traversal requiring
those descriptors fails explicitly. Scalar/null/empty-list branches need no
unavailable model traversal. HTTP bytes and unknown fields are retained.

### Stored Response retrieve and delete

Buffered retrieve uses GET `/responses/{ID}` and existing Response/error modes;
delete uses DELETE with the finite Python NoneType cast. ID is a nonempty UTF-8
binary, escaped once with the existing path-segment encoder. Slash, percent and
Unicode are data, not path syntax. Literal dot-segments are rejected; raw `%2e`
becomes `%252e`, rather than being mistaken for a pre-encoded path. No invented
ID-prefix/server-range validation is added. Invalid representations fail before
callback/network and errors do not append the ID or credentials.

Retrieve named query contains include/include_obfuscation/starting_after/stream;
defaults are absent. Named omission precedes the extra-query merge; extra `omit`
is a tombstone retained through the Client merge, so it cannot revive defaults.
Query null participates in merging then disappears in encoding. undefined means
an absent override in Erlang; it is not a promise to duplicate explicit Python
NotGiven objects inside an arbitrary Mapping. Maps use deterministic key order;
ordered extra pairs preserve repetitions/order, with existing sentinel-ambiguity
checks. No new query encoder or transport is involved. JSON-native extra_body is
sent as the optional GET JSON body when supplied; the common Content-Type default
can be overridden or omitted. Unlike create's named-body merge, delete's extra_body has
no named body to merge: its JSON dictionary is not recursively or top-level pruned.
Unsupported nested SDK sentinel values are errors.

Buffered false/null/absent, pull SSE true and explicit lazy Body modes are
supported. Structured query retains its existing
precedence; streaming retrieve sends the effective query to the server.
Buffered retrieve reuses the existing selected descriptors/opaque union boundaries;
it does not complete the Responses schema namespace or validate arbitrary tools.

Delete's generated `Accept: */*` is combined with user extra_headers using the
existing case-sensitive dictionary positions, before final case-insensitive wire
merging. Client Content-Type overrides remain below request overrides. DELETE
without body has SDK default Content-Type application/json, as Python does;
omission can remove this default, including on other non-GET raw/empty requests.
When Accept is removed from the SDK DELETE headers, the final builder supplies
`*/*`, matching HTTPX's backend fallback. Other methods' backend defaults are not
silently changed or declared fully equivalent. Authorization removal is unaffected.

`none` returns `{ok,null}` for any successful status without decoding its body;
`{raw,none}` retains the exact bytes/metadata and parse returns `{ok,null}`.
This is Python cast/parse semantics, not a claim about the server acknowledgement
schema. Empty204, JSON ack, non-JSON and non-UTF-8 success bodies share this cast.
Error classification occurs first, including raw mode. Generic Client requests
also accept these two finite modes; arbitrary casts remain unsupported.
No Response process, registry or deletion-specific HTTP lifecycle is added.
Raw body/metadata and repeated parsing remain available after Client close.

Client close releases HTTP resources, not stored server objects. Code that creates
a stored object must arrange its separate server cleanup, including when retrieval
fails; successful local close is not proof of deletion. An unconfirmed server
delete remains unconfirmed, regardless of its parsed null representation. NoneType
raw HTTP data is explicit untrusted data and is not appended to diagnostics.

## Public handles and operations

Implemented primitives/resource operations are listed in [API](API.md), and
composed public workflows in [HELPERS](HELPERS.md).
Typed Connection operations below remain target contracts; the current
Realtime subset exposes connect/send_raw/recv_bytes/close, not typed recv/send.

| Contract | Erlang signatures and return variants | Python counterpart | Ownership and lifecycle | Status |
|---|---|---|---|---|
| Client creation | `openai:new(Options) -> {ok, Client} \| {error, Error}` | `OpenAI(...)` | Local validation and a new coordinator/context; no DNS/TCP/TLS until needed. Independent clients have independent lifetimes. Creator death does not close Client. | Implemented subset |
| Client overrides | `openai:with_options(Client, Options) -> {ok, Derived} \| {error, Error}` | `client.copy(...)` / `client.with_options(...)` | Immutable overrides, same coordinator/context, no connection or new coordinator. Precedence: request overrides → derived overrides → client defaults. Chaining inherits the parent's effective overrides. | Implemented subset |
| Client close | `openai:close(Client) -> ok \| {error, Error}` | `client.close()` / context exit | Any process holding an original/derived handle may close their shared HTTP context, including cleanup of its owned HTTP resources. An already-open Realtime Connection remains usable. Repeated close is safe. Independent clients and the Gun application remain running. | Implemented subset |
| Stream | `openai_stream:next(Stream) -> {ok, Event} \| eos \| {error, Error}`; `close(Stream) -> ok \| {error, Error}` | `next(stream)` / iteration; `stream.close()` | Stable process-backed handle, owned by the opening consumer. Owner-only reads, one active reader. Natural completion releases the request/lease; unparsed tail and final snapshot remain until drained/closed as applicable. Repeated exhausted reads return `eos`, without another request. Close has a 2000 ms operation/cleanup budget and confirms driver DOWN; an already dead cursor is a no-op, not retrospective proof of successful cleanup. | Implemented subset |
| Connection opening | `openai_realtime:connect(Client, Options) -> {ok, Connection} \| {error, Error}` | Resource `connect(...)` manager, followed by context entry | Returns after successful WSS connection. A separate driver owns session state; the opening consumer owns reads. Only methods present in the corresponding Python resource are promised. | Implemented subset |
| Raw Connection operations | `openai_realtime_connection:send_raw(Connection, Message) -> ok \| {error, Error}`; `recv_bytes(Connection[, TimeoutMs]) -> {ok, binary()} \| {error, Error}` | `connection.send(str/bytes)` / `recv_bytes()` | Explicit text/binary messages; owner-only receives. No typed event parsing. See direct Realtime contract for budgets/limits. | Implemented subset |
| Typed Connection operations | Protocol module: `send(Connection, Event) -> ok \| {error, Error}`; `recv(Connection) -> {ok, Event} \| {error, Error}`; `parse_event(Data) -> {ok, Event} \| {error, Error}` | `connection.send/recv/parse_event` | Any holder may send; only owner may read. `recv` and `recv_bytes` share one queue/reader and consume complete application messages, not frames. `parse_event/1` is pure and does not consume the queue. | Planned / not implemented |
| Connection close | `openai_realtime_connection:close(Connection) -> ok \| {error, Error}`; `openai_realtime_connection:close(Connection, #{code => Code, reason => Reason}) -> ok \| {error, Error}` | `connection.close(code=1000, reason="")` | Any holder may close this session. Defaults: code `1000`, reason `<<>>`. Preserve peer close code/reason separately from requested close options; do not manufacture a received normal close when no close message arrived. | Implemented subset |
| Page | `openai_page:items/1`, `has_next_page/1`, `next_page_info/1`, `get_next_page/1`, `fold/3`, `fold_pages/3` | Page items, continuation, iteration | Immutable value without process, owner restriction or close. Loaded data survives Client close; next HTTP retains the originating effective context/options. No prefetch. No continuation gives `no_next_page`. See [Pagination](#pagination). | Implemented finite page kinds |
| Error | Operation failure: `{error, Error}`; required map fields: `kind`, `message` | `APIError`, status/connection/timeout/validation exceptions | Value without owner or lifecycle. Preserve available `status`, `request_id`, `headers`, `body`, `type`, `code`, `param`, `cause`. Keep non-JSON error bodies. Absent optional fields are omitted; explicit API null remains `null`. | Implemented subset |

## Pagination

`openai_page` is an immutable value, with no process, ownership restriction,
prefetch or new limits. Python sync/async Page classes map to the same Erlang
mechanism. Explicit `fold/3` and `fold_pages/3` replace Python iteration/async
iteration. They visit the current page first, fetch only after continuing, and
stop before another request on `{halt, Acc}`. Consumer exceptions propagate;
there is no active request retained while a consumer callback runs. Values are
reusable: traversing the same Page twice can fetch subsequent pages twice.

| `page_kind` | Pinned continuation rule |
|---|---|
| `single` | No continuation |
| `cursor` | Last model item's non-null `id` becomes `after`; empty binary remains a candidate. JSON maps in `item_mode=json` do not implement Python's attribute protocol |
| `conversation_cursor` | Truthy `last_id` becomes `after` |
| `next_cursor` | Truthy `next` becomes `after` |
| `token` | Truthy `next` becomes `page` |

All kinds stop iteration on falsy `data`. For the four cursor kinds,
construction converts supported non-strict `has_more` booleans as pinned:
booleans, numeric 0/1 and case-insensitive `0/1`, `false/true`, `f/t`, `off/on`,
`n/y`, `no/yes` strings. Invalid values remain unchanged; whitespace is not
trimmed. Predicates and serialization use this same effective value; raw HTTP
bytes remain original. The four cursor kinds stop on effective `has_more=false`.
Direct `next_page_info`/`get_next_page` consult the
continuation rule, independently of `has_more`: an explicit direct call may
fetch even when iteration has stopped. No info maps Python RuntimeError to
`{error, #{kind => no_next_page, ...}}`, without network traffic.

`PageInfo` maps to `null | {params, Query} | {url, Binary} | {json, Map}`.
Params shallow-merge over the retained query; URL query overwrites same-named
request params (the first repeated URL value wins, as `dict(QueryParams)` in
the reference). This URL-specific conversion also collapses retained repeated
values/arrays to their first value, drops empty arrays, converts null/bare keys
to empty strings and uses HTTPX-style scalar strings. Nested JSON-native values
use the shared finite Python-style string projection, with deterministic Erlang
object-key order. JSON info shallow-merges mapping bodies only. Existing URL,
query, security and body validation still applies. Params continuation retains
unrelated ordered-pair repetitions. Each fetch uses the originating effective Client and
request configuration, with a fresh per-operation timeout/retry budget and
credential evaluation; it does not call `copy` or re-read environment.

Following a raw page selects ordinary Page mode and removes a truthy canonical
request `X-Stainless-Raw-Response` header as pinned. Case-sensitive intermediate
header behavior is preserved: Client-default raw markers remain effective and
can return another legacy Raw wrapper. Parse that wrapper explicitly. Folds
expect ordinary subsequent Pages and return a safe error for this raw-marker
edge rather than pretending to have iterated. Lazy HTTP body wrappers are separate.
Raw parsing is repeatable without HTTP; metadata/bytes remain separate from API
data. Loaded items, serialization and metadata survive Client close; next HTTP
requires the originating live context. Page is not a Stream cursor.

Non-strict JSON-native page data follows tested reference iteration: missing,
null and other falsy values produce no items; strings yield Unicode character
binaries; objects yield their binary keys. Object traversal uses deterministic
Erlang map order rather than Python insertion order. Truthy non-iterable values
map TypeError to `invalid_response`. Serialization and continuation use the
original data, not the iteration view. No arbitrary Python object/class emulation
or built-in Pydantic validator is provided.

List item descriptors include ChatCompletionStoreMessage/content_parts and the
current ResponseItem union (30 top-level variants plus reachable nested models).
They use the common presence/default/alias/extras serialization, including
non-strict checked-union versus unchecked-construction selection. The finite
list-model descriptors check required fields, enums, scalar/container types and
nested alternatives to select that path, rather than guessing from presence
alone. A rejected check selects loose construction; it does not reject the
response. Checked coercions and loose alias/extras follow their separate
reference paths; original extras and raw bytes are retained. These internal
checks control output projection, not server-side or application schema validation.
Within these finite scalar unions, a matching original JSON kind takes priority
over an earlier coercible alternative: file-search attribute booleans stay boolean,
while an integer in a float alternative becomes a float. Container positions use
the same choice; unsupported values follow loose construction. Python and JSON
serialization can differ for non-strict containers (for example, a filter value
`[2, null]` retains its integer in native mode but projects it to a float in JSON
mode). `ComparisonFilter | Any` can retain a raw JSON object when the model needs
lax conversions; model-only exclusion rules do not prune that raw object.
These rules do not reorder the declared union alternatives or change raw bytes.
The broader Responses/Chat schema namespaces and lazy body modes remain separate.

## Basic resource contracts

These finite resources reuse Client transport/security/timeout/retry, immutable
Response/Page and request-owned Body/source workers. No cloud SDK, model process,
parallel lifecycle, arbitrary cast/iterator emulation or runtime dependency is added.
Public [signatures and examples](API.md#basic-resources) use one Erlang Client for
the reference's synchronous/asynchronous resource APIs.

| Pinned Python resource behavior | Erlang mapping |
|---|---|
| Embeddings.create → CreateEmbeddingResponse | openai_embeddings:create/2,3; embedding_response and raw/Body modes |
| Models.retrieve/delete → Model/ModelDeleted | openai_models:retrieve/2,3 and delete/2,3; model/model_deleted modes |
| Models.list → SyncPage/AsyncPage<Model> | openai_models:list/1,2; single immutable Page, no cursor or prefetch |
| Moderations.create → ModerationCreateResponse | openai_moderations:create/2,3; moderation_response modes |
| Files.create/retrieve/delete → FileObject/FileDeleted | openai_files:create/2,3, retrieve/2,3, delete/2,3; file_object/file_deleted modes |
| Files.list → CursorPage<FileObject> | openai_files:list/2,3, explicit lazy continuation; effective query/options retained |
| Files.content legacy binary object | openai_files:content/2,3 returns decoded binary; raw/Body supply metadata/byte/text/line/file helpers without a foreign object |
| Files.retrieve_content deprecated str cast | openai_files:retrieve_content/2,3 returns decoded UTF-8 binary; text and raw/Body modes |
| Files.wait_for_processing | openai_files:wait_for_processing/2,3, calling-process receive loop and existing Client monitor |

Create parameter names, optional values, extras and method-specific headers follow
the pinned resource source. All requests select bearer_auth=true only; admin
credentials are not a fallback. IDs are nonempty raw binaries escaped once.
Atom/binary duplicate parameter names are rejected. Missing required arguments
are local errors, but supplied model/input values are not subjected to invented
server validation/defaults. Optional named omission/undefined removes the argument;
null stays explicit. Additional wire values belong in extras, with existing
header/query/JSON precedence. An explicit extra JSON body can be sent with GET;
the common Content-Type override/omission rules apply.
No model is trained/deleted or batch submitted merely by constructing a request.

The finite schema graph covers Embedding/Usage/CreateEmbeddingResponse;
FileObject/FileDeleted/FilePurpose/FileContent/ExpiresAfter/list params;
Model/ModelDeleted; ModerationCreateResponse/Moderation/Categories/CategoryScores/
CategoryAppliedInputTypes plus text/image_url input objects. Category slash/hyphen
aliases, missing vs null/defaults/extras and supported exclusion options apply in
both map modes and JSON serialization. Direct model casts use loose construction;
they do not select a union's checked validation branch. Unmatched scalar/container
values retain reference non-strict behavior; finite nested model lists are
constructed where the reference does so. This is not application/Pydantic schema
validation. New model descriptors do not support output_text. FileChunkingStrategy
belongs to Vector Stores bindings, not a `openai_files:create/2,3` option.

### Embedding post-parsing

Omitted encoding_format (including omission/undefined) sends base64. Its post-parser
decodes string vectors to native-endian IEEE float32 values, matching the reference's
array/NumPy branch without requiring either dependency. Numeric vectors are left
alone. Explicit float/base64/null does not auto-decode, even for empty or malformed
embedding values. Automatic empty/null data and malformed encoded buffers return
safe invalid_response, retaining raw bytes/metadata where available. The original
named argument determines post-parsing even if extra_body changes the wire format.
Automatic base64 decoding ignores non-alphabet ASCII bytes, requires complete
final padding and stops at completed padding: `AAAAAA=` is invalid, whereas
`AAAAAA==garbage` decodes to one zero float. Non-ASCII input is rejected. These
are reference decoder rules, not additional validation of explicit encoding_format.
The finite mode/context travels through buffered, raw and lazy Body parsing;
repeat parse is cached/pure and never repeats HTTP or rewinds a stream.

Decoded NaN/+Infinity/-Infinity use json_nan/json_positive_infinity/
json_negative_infinity markers. For this descriptor **both native and json maps
preserve markers**, while to_json emits null, matching the tested numeric-model
projection. Chat parsed-value JSON projection is unchanged and still converts
its markers to null. Requests reject these atoms; encoded source bytes never
change. Decoder failures never append encoded data to diagnostics.

### File content and processing wait

`openai_files:create/2,3` extracts the named file source before merging extra_body into form
data. An extra_body.file field can therefore coexist with the extracted file part;
it does not replace that source. Structured expires_after becomes bracketed form
fields; no retention default is injected. The multipart Content-Type marker is
overridden by extra_headers before the existing merge/encoder. Source ownership,
replay/reset and cleanup follow [multipart](#multipart-uploads).

`openai_files:content/2,3` defaults Accept to application/binary, then applies user overrides.
`openai_files:retrieve_content/2,3` keeps the ordinary Accept default and its text cast.
Content returns bytes after Content-Encoding decoding. The existing raw container
keeps original entity bytes separately and parse returns decoded bytes; Body read
and byte/text/line/file helpers use the existing incremental decoder/cache rules.
This deliberately maps the reference legacy binary wrapper to Erlang bytes plus
existing raw/Body APIs, not another foreign-object abstraction. Content permission
depends on the service; successful upload does not establish successful download.
Existing buffered context limits and CAP-0041 decoder constraints remain; use an
explicit Body mode for progressive reads, without introducing a hidden new cap.

Polling options are milliseconds: poll_interval_ms=5000, max_wait_ms=1800000,
nonnegative integers including zero. Monotonic time starts before initial retrieve;
processed/error/deleted initial states return immediately, including error/deleted
as FileObject values. Otherwise receive-wait, retrieve, then check elapsed > max_wait.
A terminal subsequent response can still time out at this check. Retrieval errors
propagate first. The helper wait is **not a new HTTP deadline** and may be exceeded
by an in-flight retrieve using its normal phase/total/retry configuration.
Exhaustion maps to timeout with phase=file_processing and a constant safe message.
Client close/crash/application shutdown interrupts waiting; caller death and active
HTTP resources follow existing lifecycle cleanup. No persistent polling process,
sleep primitive, iteration limit or hidden polling query is added.

Counterparts: pinned [resources](https://github.com/openai/openai-python/tree/311924f055110122991cc23b988a1836793551a1/src/openai/resources),
[embedding parser](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_parsing/_embeddings.py),
[file processing helper](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_files.py).

## Values, presence and serialization

Buffered Response value helpers and HTTP error classification are implemented
above the raw transport; buffered Responses create/retrieve/delete, cancel,
compact and input-token count, plus the documented Chat methods/helpers, are implemented.
Models/Embeddings/Moderations/Files, media, Batches/fine-tuning/Vector Stores and
the [platform resources](API.md#platform-resources) are also implemented.
Unimplemented namespaces are listed in the [mapping](PYTHON-ERLANG-API-MAPPING.md#coverage-boundaries).
Model adaptation uses the internal parser and returns immutable values
through these public resources. It does not create a process or change HTTP cleanup/reuse behavior.

An ordinary model-based Response is an opaque immutable **value**, without a
process. It retains API data, field-presence information, applicable model
descriptors and separate metadata. JSON objects decode to maps with binary keys,
text to UTF-8 binaries, arrays to lists, booleans to `true`/`false`, null to
`null`, and numbers to integers/floats. No atoms are created from external data.
Unknown fields are retained. JSON-native values, including date strings kept as
binaries, are an **Erlang adaptation**: Python `to_dict()` defaults to
`mode="python"` and can return objects such as `datetime`; types are not identical.

The public Erlang selector for supported Chat/Page/basic-resource map projections
is `mode => native` (default) or `mode => json`. `mode => python` is rejected with
unsupported_option and is not an alias. Renaming the selector changes no projection:
external reference fixtures retain their original names and are compared through
an explicit test mapping. to_json selects JSON output and accepts no mode option.
The older ordinary Responses subset keeps its existing supported-option boundary;
this naming change does not silently add a previously unsupported projection.

| Input/presence | Meaning | JSON and inherited options |
|---|---|---|
| Missing map key | No value was supplied/received | Absent from decoded data/default serialization; in an override, retain the inherited value. Use `maps:find/2` to distinguish missing from null. |
| `null` | Explicit JSON null in API data | Encode as `null` where the field permits it. SDK control options follow their Python counterpart, not a universal deletion rule. |
| `undefined` | Explicit not-given sentinel in supported SDK positions | Equivalent to leaving that input unset; do not encode it or replace an inherited value. |
| `omit` | Explicit omission in supported SDK params/options/merge positions | Remove the selected field/header/query entry after applying overrides; do not restore the inherited value or encode the sentinel. |

Sentinel handling is restricted to explicitly supported SDK positions. Do not
recursively delete `undefined`/`omit` from arbitrary user dictionaries or arrays,
or shorten arrays. An unsupported sentinel position produces an explicit error.
Input SDK params accept documented atom keys and binary JSON keys; reject atom/
binary spellings of the same wire key rather than silently overwriting. Only
JSON booleans/null and documented SDK sentinels are special atom values.

Header/query merge and replacement follow [header serialization](#request-serialization)
and [query rules](#http-query-defaults-and-encoding). Supported `omit` removal must
survive the full effective-options merge; dropping a tombstone early must not
revive a default. Not every nullable Python option permits clearing an inherited value.

| Helper/accessor | Success/error signature | Contract | Status |
|---|---|---|---|
| Python `to_dict` | `openai_response:to_map(Response) -> map() \| {error, Error}`; `to_map(Response, Options) -> map() \| {error, Error}` | Model-based JSON-object data only; binary keys, including model-name aliases. Does not wrap arrays/scalars/binary/text into artificial maps. | Implemented subset |
| Python `to_json` | `openai_response:to_json(Response) -> binary() \| {error, Error}`; `to_json(Response, Options) -> binary() \| {error, Error}` | UTF-8 JSON binary, with the same data/exclusion rules as `to_map`. | Implemented subset |
| Top-level request ID | `openai_response:request_id(Response) -> binary() \| undefined \| {error, Error}` | Also accepts generic buffered binary and raw response wrappers (including raw text); direct text binaries have no metadata accessor. Missing header returns `undefined`. | Implemented subset |
| Response metadata | `openai_response:metadata(Response) -> map() \| {error, Error}` | Available HTTP `status`, `headers`, and `request_id` (binary or `undefined`); separate from API data. | Implemented subset |
| Buffered body | `openai_response:body(Response) -> binary() \| {error, Error}` | Bytes retained by a Response/raw wrapper; no implicit JSON encoding or streaming-body consumption. Direct text/resource-binary results are already binaries. | Implemented subset |
| Raw parsing | `openai_response:parse(RawResponse) -> {ok, Parsed} \| {error, Error}` | Parsed type follows the endpoint; preserve originating metadata when the result is a response wrapper. No new request. | Implemented subset |
| Page metadata | `openai_page:metadata(Page) -> map() \| {error, Error}` | Metadata of this page's HTTP response, separate from API data; no network access. | Implemented |
| Stream metadata | `openai_stream:metadata(Stream) -> map() \| {error, Error}` | Non-consuming HTTP metadata query by any holder; remains available after natural completion while the stream handle lives, even after the network request/lease is released. Return a closed error after explicit close or owner/client cleanup. | Implemented subset |

Successful data/metadata accessors return their value directly; `parse/1` uses
the explicit `{ok, Parsed}` result shown above. Invalid handles/options,
wrong value kinds or unavailable serialization capabilities
return `{error, Error}`; unsupported options are never silently ignored. Loaded
Response and loaded Page values remain usable after Client close; Stream metadata requires
its existing process and survives natural completion/network request release.
Only explicit close or owner/client cleanup ends that availability. No new
response process or model framework is implied.

Both serialization helpers default to `use_api_names => true`,
`exclude_unset => true`, `exclude_defaults => false`, `exclude_null => false`,
matching the Python helpers. `use_api_names => false` uses known model field
names, still as binaries. `exclude_unset => false` permits known missing-field
defaults to be included, without changing stored presence. In the non-strict
constructed-model subset, missing required fields materialize as null with
that option too; they remain absent with the default `exclude_unset=true`.
`exclude_defaults`
compares with declared model defaults, even for explicitly supplied values.
`exclude_null` excludes null model fields according to model serialization rules;
it is not a global filter on arbitrary dictionary entries or array elements.
The former public name `exclude_none` is rejected with unsupported_option by both
Response and Page serializers; it is not an alias. External reference fixtures
retain their original option names and tests translate this selector explicitly.
Unknown fields survive unless an applicable, supported exclusion rule says
otherwise. Known descriptor aliases and extra-field collisions follow the
pinned model's serialization precedence described below.

Descriptors/defaults/aliases are added **with their resource implementations**.
Do not build the full schema catalog here, guess defaults from values, or claim
Pydantic completeness. If a requested capability needs unavailable descriptors,
return an explicit error. Python-object serialization mode and Pydantic-specific
`warnings` are unsupported; JSON-native serialization is the Erlang contract.
`to_json` defaults to `indent => 2`, as Python does; `indent => compact` adapts
Python `indent=None`, and non-negative integer indentation is supported by the
contract. JSON key order and byte-for-byte formatting parity are not promised.

The implemented descriptors cover ordinary `Response` field presence/null
defaults, `ResponseOutputMessage`, `ResponseOutputText`, `ResponseOutputRefusal`,
`ResponseTextConfig`, and its text/JSON-object/JSON-schema format configs.
The JSON-schema config maps API `schema` to model `schema_`; the schema dictionary
itself remains user data. The wire alias establishes field presence. A lone
`schema_` does not establish that field. When both names occur, `schema_` is an
extra: it remains alongside `schema` with use_api_names=true and wins the name
collision with use_api_names=false. Extra nulls follow exclude_null independently
of the field. This is format-configuration serialization, not
structured-output parsing or JSON Schema validation. Unknown fields remain data.
Default/API-name output retains literal unknown model-name keys even when loose
construction selects a different descriptor path: for example, a function call
with an unknown status keeps incoming `async_=false`. This is an intentional
extras-retention difference from the pinned model projection. Existing wire-field
construction, scalar coercion, defaults and explicit exclusions are unchanged.
`use_api_names=false` remains a potentially **lossy** projection: collisions can
overwrite distinct input values, and the checked/loose branches can omit extras.
For example, `{schema:SchemaValue,schema_:ExtraSchemaValue}` can become only `{schema_:ExtraSchemaValue}`; an unknown-status
function call can replace an extra `async_` value with the projected `async` value.
Those named-view rules are unchanged here; raw bytes and metadata stay separate.
Other nested model branches (including tools, annotations, logprobs and misalignment)
are preserved as JSON-native values with default serialization. If a non-default
serialization capability needs their unavailable descriptors, it explicitly
returns `unsupported_option`. Empty lists have no nested models to transform.
This subset does not claim Python loose coercion/strict-validation or complete
Pydantic behavior. Object model values retain descriptors; non-object JSON remains
JSON-native in the non-strict subset. Malformed expected data returns
`invalid_response` with available HTTP metadata/original bytes. Buffered raw parse
retains its selected mode, never sends a request and is repeatable.

`output_text` follows the pinned Response property: only `output` entries whose
type is `message`, then content whose type is `output_text`, contribute their
non-null text, in original order and with no separator. No matches gives `<<>>`.
Malformed selected text/messages return `invalid_response`, adapting Python
attribute/join failures to an error value rather than silently collecting text.

Metadata uses case-insensitive `x-request-id` lookup and preserves repeated
headers as a list of binary name/value pairs. It never enters `to_map`/`to_json`.
Top-level HTTP Response and Page values receive request metadata; nested objects
do not inherit request IDs. A similarly named field in the API body remains
ordinary API data. Each fetched Page has its own metadata. Stream metadata stays
outside event payloads; do not inject request IDs into every event. Endpoint
final-response wrappers may retain the originating stream metadata separately.

Text mode returns decoded UTF-8 binary. Generic Client binary mode retains an
opaque Response with payload bytes through `body/1`; binary resource methods
return decoded bytes directly. Raw and Body provide metadata and original entity
bytes independently of these successful parsed values.
Raw response values separate status/headers from the unchanged body bytes;
parse explicitly rather than treating raw status/headers as JSON model fields.
JSON arrays/scalars remain their JSON-native types where an endpoint returns
them. Streaming HTTP binary parts remain distinct from buffered bodies and SSE
events; no new streaming mechanism is defined here.

Error is not a serialized response model. Absent optional fields are absent map
keys: no invented HTTP status/headers/body on a failure without a response.
Explicit nulls in received API fields/body remain `null`; a non-JSON error body
remains binary. Keep available `status`, `request_id`, `headers`, `body`,
`type`, `code`, `param`, `cause` and WSS close details. Error `kind` is a controlled
SDK atom; external error names/values never become atoms. This preserves a
missing/null distinction that Python optional attributes may collapse to `None`.

HTTP error classification unwraps a JSON `error` field as Python does; otherwise
the decoded JSON or trimmed non-JSON binary is `body`. The Erlang extension
`raw_body` always keeps the exact original bytes, including surrounding whitespace.
Non-UTF-8 error bytes remain binary. `code` retains its decoded JSON value:
strings are binaries, numbers integers/floats, booleans atoms, arrays lists,
objects binary-key maps, and null stays null. Missing code remains absent.
For example, `{"x":[true,null]}` becomes `#{<<"x">> => [true,null]}`.
This is an explicit Erlang difference from pinned Python's `str(code)` projection
for non-null values. There is no ordered second JSON decode or repr formatter
in HTTP error classification. Body/raw_body, status, headers, request_id and
HTTP kind do not change because of code shape. The finite internal formatter
used for Page continuation values is separate and retains its existing contract;
this change does not alter Page query coercion or claim full Error parity.
Safe `message` contains only the HTTP status, never appended API body, headers,
credentials or callback diagnostics. The data fields are available explicitly;
the SDK does not automatically log them. Timeout/connection/cancellation/provider
failures without a response do not acquire invented status/headers/body fields.

Given an existing model Response, the implemented value helpers can be used as
below. For obtaining a Response through a public resource method, see
[Responses](API.md#responses) and the [runnable examples](../examples/README.md).

```erlang
Data = openai_response:to_map(Response),
error = maps:find(<<"missing_field">>, Data),
{ok, null} = maps:find(<<"nullable_field">>, Data),
Json = openai_response:to_json(Response, #{indent => compact}),
RequestId = openai_response:request_id(Response).
```

## Cleanup and terminal outcomes

**Direct raw Realtime WS lifecycle.** Closing an original or derived
Client closes their shared HTTP lifecycle but does not close an already-open
Realtime Connection. That Connection remains usable until separately closed or
terminated. `openai_realtime_connection:close/1,2` closes only that Connection, leaving the Client
HTTP lifecycle unchanged. This follows the confirmed sync Realtime reference
behavior; other WS namespaces require their own verification.

Client may be shared between processes and is not implicitly linked to its
creator. Callers must explicitly close contexts they no longer need, usually
with `try ... after`. Supervision is not garbage collection for forgotten live
contexts. Application shutdown initiates cleanup of **all** its contexts,
including forgotten live ones: reject new work, cancel pending/active operations,
close owned connections and release timers, monitors and retained snapshots.
Stopping one Client does not stop the application or unrelated clients.

Close uses cancellation with a finite deadline, not graceful draining by default.
For a live Client, `ok` confirms completed cleanup of its owned HTTP resources and coordinator
termination. The already-dead Client no-op above is the explicit exception:
its `ok` makes no historical cleanup claim. `{error, #{kind => timeout, ...}}`
does not: the context/resource remains closing and unavailable for new work,
while cleanup continues. Repeated close may wait for that cleanup and returns
`ok` once complete. A caller timeout does not reopen or abandon the resource.
Application shutdown also has a finite shutdown budget; forced termination is
not confirmation of completed graceful cleanup. Numeric deadlines and concrete
supervision mechanics must be verified in the relevant foundation task.

Any holder may close a Stream or Connection, including while its owner is
waiting for data. Stream owner death and Client close initiate Stream cleanup,
including naturally completed Stream processes retaining snapshots. Closing
one Stream cancels only its request, not neighboring requests on a shared
HTTP connection.

Realtime Connection owner death initiates cleanup of that Connection. SDK
application shutdown initiates cleanup of all SDK-managed Realtime Connections,
including those whose originating HTTP Client is already closed. These are
separate guarantees from Client close, implemented and tested for the direct raw
Realtime subset described below. Other WS namespaces remain outside this scope.

Owner-only reads are an **Erlang adaptation**, not a Python ownership guarantee.
A non-owner read returns `kind => not_owner`; competing reads return
`kind => concurrent_read`. Ownership transfer is not promised. Operational
failures and access after close are normalized, never raw `noproc`/Gun exits.
After close, reads return `kind => closed`; the snapshot is no longer accessible.

For HTTP streams, close acceptance is the boundary: subsequent reads, metadata
and protocol state operations return `closed` while cleanup is still pending.
They cannot replace the close caller or mutate retained protocol state. Reader
and close waiters are separate; another close caller joins the existing cleanup
without restarting its budget. Successful close still requires cleanup
confirmation and driver DOWN, including when close overtakes natural EOF/checkin.

Stream cursor exhaustion and resource completion are distinct. Deliver events
in endpoint-defined order; failed/incomplete remain events and normal exhaustion
then returns `eos`. Transport/decode errors are reported separately before the
cursor is exhausted. Retain genuine completed final results until cleanup;
partial snapshots never satisfy `get_final_response`. No helper issues a second
request. The high-level accumulator requires `response.created` before domain
events. One explicit compatibility adaptation permits the confirmed service
heartbeat before or after it: an exact two-field JSON object with string
`type=keepalive` and a nonnegative integer `sequence_number`, with SSE event name
absent or `keepalive`. Raw preserves the event. The high-level helper consumes it
without changing Response state, sequence numbers or cursor filtering. This
differs from pinned Python, which raises before created and exposes the heartbeat
after created. Domain-bearing/extra-field variants, mismatched event names,
unknown types and malformed JSON retain their ordinary delivery/error behavior.
Heartbeat-only EOF cannot provide a completed Response. Heartbeat traffic does
not disable total deadlines or lifecycle cancellation, and adds no new timer.

For WebSocket reads, keep these outcomes distinct:

- Normal close: `{error, Error}` with `kind => closed` and
  `ws_close => #{code => Code, reason => Reason}` when peer details are available.
  It is a terminal outcome, not a transport failure or Stream `eos`.
- Abnormal close/transport failure: `kind => connection_error` with its cause and any
  available `ws_close` details; do not relabel it as normal closure.
- A protocol/API error event: `{ok, Event}` carrying that event; it is not
  automatically a transport failure or a reason to close the session.

Compare Python iterator and individual `recv` behavior separately: iteration
may apply recovery/reconnect policy that a single read does not. Do not replay
an already consumed stream/conversation merely because transport reconnects.

## Reference differences and remaining verification

Python returns objects/`None` and raises exceptions; Erlang uses the tuples above,
`ok`, and Stream `eos`. Python `get_next_page()` without continuation raises
`RuntimeError`; Erlang returns the explicit `no_next_page` error. Python context
entry becomes explicit `connect`; context exit becomes explicit close. Erlang
`parse_event/1` has no Connection argument because its module selects the protocol.

Realtime Client close and Connection close have the separate target lifecycles
above. Other WS namespaces, async behavior and iterator/reconnect behavior still
require their own reference verification. Owner monitoring, application-shutdown
cleanup and cross-process access rules are Erlang lifecycle requirements needing
implementation tests, not claims of Python parity.

Pinned source counterparts:
[client copy](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_client.py),
[shared HTTP client](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_client_auth.py),
[client close and pages](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_base_client.py),
[Stream](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_streaming.py),
[Responses Connection](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/responses.py),
[WebSocket close](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_websocket_connection.py),
[errors](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_exceptions.py),
[model serialization/presence](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_models.py),
[sentinels](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_types.py),
[raw response parsing](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_response.py),
[model regression tests](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/tests/test_models.py).

## Buffered cancel, compaction and input token count

These resources reuse the Client pipeline, HTTP errors, retries, timeout and
local lifecycle. `cancel` is POST on the escaped Response ID's `/cancel` path:
server-side background cancellation, separate from local HTTP cancellation.
Completion can win the race; preserve the actual returned state/error rather
than equating HTTP 200 with `status=cancelled`. No automatic polling, replacement
generation or deletion follows cancellation.

`compaction` selects a distinct CompactedResponse descriptor: `id`, `created_at`,
`object`, `output`, `usage`, and optional `image` default null. Image describes
`context_compression`. Compaction items describe `id`, `type`, opaque binary
`encrypted_content`, and optional `created_by` default null. Existing usage and
assistant-message/content descriptors are reused only for matching variants.
Other retained input/output unions remain JSON-native; encrypted output is not
decoded, shortened or reordered. Standalone compaction is stateless; its ID is
not treated as an ordinary stored Response to retrieve/delete. No named `store`
or output-cap parameter is invented.

`input_token_count` selects InputTokenCountResponse: `input_tokens` and `object`.
It is distinct from the nested usage-details descriptor and receives no ordinary
Response defaults. Counting generates no answer or stored Response ID. All count
parameters are optional in the pinned SDK. Compact instead requires the `model`
argument, accepting explicit null. No model/input default is inserted locally;
server eligibility is not inferred from types.

Both models use the existing opaque immutable container. `to_map/1,2`,
`to_json/1,2`, `body/1`, `metadata/1`, `request_id/1` retain their return/error
contracts. Serialization defaults exclude unset and keep explicit null; known
nullable defaults are inserted only with `exclude_unset=false`. Unknown fields
are retained; metadata never enters API JSON. Root names are API names; reused
descriptors keep their aliases. `output_text/1` returns `invalid_argument` for
either model. Raw `{raw,compaction}` and `{raw,input_token_count}` preserve bytes
and metadata; repeatable `parse/1` performs no HTTP and returns the corresponding
model, also after Client close. Serialization requires a parsed model. Errors
are classified before cast; unsupported modes/options fail explicitly.

Nine compact and twelve count named bindings do not imply full nested-union
support. Typed input-message/input-text, reasoning, text-format and prompt-cache
positions reuse the audited subset; compact additionally handles typed image
omission. Other input/tool/conversation variants pass through as JSON-native,
without Python model-specific conversion. Sentinels there are rejected, not
recursively removed. Erlang lists replace Python iterables; text/keys are
binaries. Named missing/omit/undefined are absent (undefined is an Erlang absent
argument adaptation); ordinary JSON preserves null. Extra body overrides/removes
fields shallowly, without bypassing required argument presence; headers/query
retain existing precedence. Schema-based exclusions on opaque unaudited branches
return `unsupported_option` rather than silently pretending to serialize them.
Lazy HTTP bodies and semantic streaming remain unsupported.

A POST without JSON or raw body retains the pinned SDK's generated
`Content-Type: application/json`, subject to Client/request override or omission.
Omitted SDK Accept gets POST's HTTPX-compatible backend default `*/*`.
Existing GET Content-Type removal and raw-body rules are unchanged.

Counterparts: pinned Python
[cancel/compact](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/responses.py#L1667),
[count](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/responses/input_tokens.py#L48),
[CompactedResponse](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/types/responses/compacted_response.py),
[compaction item](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/types/responses/response_compaction_item.py),
[count model](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/types/responses/input_token_count_response.py).

## Chat Completions and streaming helpers

The public Chat resource implements create, stored retrieve, metadata update
and delete, list/messages, a high-level stream helper and explicit lazy HTTP bodies.
Buffered public `parse` is implemented as described above. ChatCompletionDeleted remains a model,
not a Responses NoneType cast. All methods classify HTTP errors before casting;
non-strict non-JSON success can return decoded binary as for other models.

Named create parameters and extras follow the pinned Chat resource. Both atom
and binary spellings are accepted at the named-parameter boundary, with a
duplicate rejected. Request TypedDict positions omit `omit`/`undefined` and
retain explicit null; arbitrary user JSON, including schemas and metadata, is
passed through and must be JSON-encodable. Body extras override named fields
shallowly; extra headers/query use existing request precedence. The named stream
flag selects response handling before extra-body overlay, as in the reference;
inconsistent extra-body stream overrides are not a new implicit mode selector.
Generated tools/response formats are never inferred from application functions.

Finite descriptors cover ChatCompletion, ChatCompletionDeleted, chunks, parsed
snapshots and the eleven Chat derived event shapes, including their nested
choice/message/tool/logprob/usage/audio/annotation models. Unknown fields remain
extras; presence, aliases, defaults and non-strict nested construction follow
the covered descriptors. Python `model_fields_set` maps to immutable presence
metadata; `to_map`/`to_json` do not leak transport metadata into API data. This is
not full namespace schema closure. List/messages and lazy HTTP body integration
are implemented separately; buffered parse does not close the broader schema namespace.

Chat streaming reuses the owner-only pull cursor, incremental SSE/content
decoders, admission, phase/total timeouts, cancellation and bounded cleanup.
Raw parse always returns the same cursor. No ready-event queue or mandatory
stream byte cap is added. Derived intents belong only to the current chunk;
partial snapshots and final values honor optional snapshot limits. These limits
are Erlang extensions, not a bound on all VM memory. Existing no-retry-after-open
and shared Client close guarantees apply unchanged.

The pure Chat accumulator merges indexed choices/tool calls, content/refusal
and logprobs incrementally, retaining usage-only chunks. Derived chunk events
precede content/tool/logprob deltas and done events in reference order. It does
not reuse the Responses accumulator, sequence filtering or completed-only final
rule. Valid EOF may yield the available Chat snapshot; empty input and malformed
JSON/UTF-8 produce safe errors. EOF and a returned snapshot do not assert a
server finish reason. Length/content-filter error behavior follows the pinned
typed/plain distinctions; the error map’s `completion` key, when present, is an immutable value.

Partial JSON parsing is pure Erlang and tested against identical prefixes with
the pinned jiter version. Automatically parsed NaN/Infinity/-Infinity map to
`json_nan`/`json_positive_infinity`/`json_negative_infinity`. Python serialization
mode retains these markers; JSON mode and to_json emit null. Raw content and
tool argument bytes remain unchanged. These markers are rejected in requests.
This narrow mapping does not emulate arbitrary Python objects.

Typed response_format provides a name, explicit strict schema and application
parse callback. Progressive parsed snapshots are partial JSON, not schema
validation; final content invokes the application validator unless refused.
Strict function arguments use the same partial/final JSON distinction. Optional
tool parse callbacks run in the consumer and are stripped from the wire. Partial
argument updates apply only to tools addressed by the current delta;
other tools retain their previously validated parsed values. Safe
validator errors do not include callback reasons, raw payloads or credentials.
No automatic function execution or built-in Pydantic validation is provided.

High-level helpers cannot wrap an independently requested legacy raw-header
response: that inconsistent opening is closed and rejected explicitly. Explicit
resource raw mode remains supported. Opened streams/snapshots survive as values
according to the existing Stream/Response contracts; close is still required to
release retained cursor resources, including on consumer exceptions.

## Admin credentials and request security

`admin_api_key` is an ordinary binary, separate from `api_key`, not an auth
provider or transport identity. A Client with only an admin credential is valid;
creation/derivation never invokes callbacks or connects. At construction,
absent/undefined/null maps to Python None and reads `OPENAI_ADMIN_KEY`. An
explicit binary wins without reading it, including an empty binary. Copy uses
`given or inherited`: absent, undefined, null or empty inherit the effective
admin value. If that result is null, the environment is read again; inherited
empty stays empty. Immutable Erlang handles replace Python's mutable attribute.
`omit` and callable admin values are unsupported. Eager UTF-8/NUL/CR/LF checks
are the existing Erlang validation adaptation, without echoing invalid values.

An absent regular API-key environment permits admin-only construction. An empty
regular environment is likewise treated as absent when an admin credential is
available; without admin the existing invalid-empty environment error remains.
Explicit invalid regular keys still fail without fallback. Copy never re-reads
the regular API-key environment. Both credentials live in the existing base
config/handle overrides, without registry, closures or extra processes.
Controlled status output redacts both; arbitrary handle/config printing does not.

Public generic request/verb options accept `openai:security()`: an atom-key map
with only optional booleans `bearer_auth` and `admin_api_key_auth`. Absence means
both true, matching pinned FinalRequestOptions; an explicit map replaces those
defaults, and missing flags mean false. With both enabled, a nonempty regular key
takes precedence, then admin is used if the regular key is absent/empty.
Admin-only never uses or evaluates the regular key/provider; bearer-only never
falls back to admin. No authentication method is inferred from URL spelling.
All implemented Responses resources select bearer-only and reject a caller's
security override, so an admin-only Client cannot silently send admin to them.

Bearer callbacks retain the existing monitored worker/deadline/cancel/cleanup
mechanism and run once per attempt, also when request headers override/omit
Authorization. Admin-only/disabled Bearer flags skip that worker entirely.
A returned empty binary is not a provider exception: it permits admin fallback
only if enabled, otherwise final auth validation gives `missing_credentials`
unless headers provide authentication or explicitly omit it. Exceptions/exits,
invalid return types and unsafe text give `credential_provider_failed`, without
reason/stack/value exposure or fallback. Retries re-read the original effective
credentials and re-evaluate only the enabled Bearer provider; redirects reuse
the prior wire and do not refresh either credential.

Generated auth goes through the existing exact-case Client/header dictionary
merge and final case-insensitive wire merge. There is one final Authorization
or none. Headers override generated credentials. Missing final Authorization is
allowed only with explicit per-request Authorization omit; Client-only omission
without a request exemption is a local `missing_credentials` error. Local refusal
happens before connection checkout and is not retried as a transport failure.
Admin credentials obey the same foreign-target explicit omission, redirect
stripping (including A→B→A) and certificate isolation as existing account auth.
Connections remain keyed by origin/TLS settings, not either credential.

Provider ownership and subject/X.509 workload auth have separate rules below;
provider/workload WebSocket integration is not implemented by these two flags.
Generic JSON admin requests
are not a dedicated admin resource/Page API or proof of real admin privileges.
Counterparts: [constructor/copy/auth selection](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_client_auth.py),
[admin header](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_client.py#L551),
[finite security/defaults](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_models.py#L945),
[sync/async auth tests](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/tests/test_client.py#L552).

## Webhook secret and local signature verification

`webhook_secret` is a plain UTF-8 binary or null, separate from API/admin
credentials. Constructor absent/undefined/null reads `OPENAI_WEBHOOK_SECRET`;
an explicit binary, including empty, takes precedence. Copy/with_options uses
Python's given-or-inherited rule: absent/undefined/null/empty inherits, and an
effective null re-reads environment. An inherited empty binary stays empty.
Callable secrets and `omit` are invalid. A secret alone does not admit a Client
without API/admin credentials. No mutable Python-style Client property is exposed.

Each opaque Client contains an immutable snapshot of its effective webhook secret.
Copies replace/inherit that value independently, without registering derived values
in the coordinator. Local verification uses the snapshot after HTTP context close;
it does not check HTTP availability or invoke API-key
callbacks. There is no additional process or registry. Controlled SDK diagnostics
and `format_status` redact secrets; arbitrary printing of a handle is not protected.

`openai_webhooks:verify_signature/3,4` uses the original UTF-8 binary body, never
decoded/re-encoded JSON. Header input is ordered binary pairs; required names
`webhook-signature`, `webhook-timestamp`, `webhook-id` are case-insensitive, with
the first matching pair used. Headers are incoming verification data, not the
outbound header-merge API. An explicit helper secret (including empty) overrides
the Client; absent/null/undefined inherits. Tolerance is an integer in **seconds**,
default 300, not the millisecond HTTP timeout option. Zero allows the current
second only; negative tolerance rejects all timestamps. With integer Unix seconds
`Now`, accept timestamps in the inclusive interval `[Now-tolerance, Now+tolerance]`.
Leading zeroes, signs, whitespace and decimal underscores are parsed numerically;
the **original timestamp text** remains in the signing string.

The signed bytes are `webhook-id ++ "." ++ original-timestamp ++ "." ++ original-body`.
An ordinary secret is UTF-8 bytes; a `whsec_` prefix selects Python-compatible
permissive Base64 decoding of its suffix, including ignored non-alphabet ASCII
characters and surplus padding. Malformed encoding is an input error. Compute
HMAC-SHA256 and Base64-encode the digest. Split the signature header on whitespace;
remove a leading `v1,` from each candidate, retaining bare/other-version candidates
for comparison as Python does. Compare in order, stopping at the first match.
ASCII candidates of equal public length use `crypto:hash_equals/2` for constant-time
content comparison; unequal lengths cannot match. A non-ASCII candidate reached
before a match is an input error, matching Python's `compare_digest` restriction.

Success is `ok` (Python returns None). Invalid timestamp text, replay-window failure
and mismatch return `{error, #{kind => invalid_webhook_signature, ...}}`.
Missing secret/header, malformed secret, invalid UTF-8, wrong types, non-map or
unknown options return `invalid_argument`. This normalizes Python's ValueError,
TypeError, UnicodeDecodeError and Base64 exceptions into safe Erlang results.
Error messages never contain payload, headers, secret or exception details.
UTF-8 binaries/ordered header pairs and immutable handles are Erlang adaptations;
there is no JSON model construction, `unwrap`, event schema or HTTP receiver here.
Synthetic signatures prove local behavior, not authentic OpenAI delivery.

Counterparts: [shared algorithm](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_webhooks.py),
[sync/async helper](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/webhooks/webhooks.py#L484),
[constructor/copy](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_client_auth.py),
[signature tests](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/tests/lib/test_webhook_signature.py).

## Direct raw Realtime WSS

The implemented resource is stable `OpenAI/AsyncOpenAI.realtime.connect`, mapped
to `openai_realtime:connect/2` and the raw `openai_realtime_connection` functions
in [API](API.md#realtime-raw-wss). Connect performs manager entry immediately,
returns after upgrade, and requires a live Client config snapshot. No public
manager/pre-entry send queue, typed event parsing or nested helpers are provided.
Opening from an already-closed HTTP Client is an Erlang restriction; Python's
independent WS path does not use HTTP `is_closed` for admission.

`websocket_base_url` has no dedicated environment variable. Null/absent/undefined
derives WS routing from effective HTTP base_url, including its ordinary environment
and residency rules. Construction preserves empty binary; its resulting relative
Realtime target is resolved against HTTP base. Copy uses given-or-inherited:
null/undefined/empty inherits; nonempty replaces WS routing independently of HTTP.
A non-null region conflicts with explicit non-null WS URL, including empty,
before normalization. Regional copy clears inherited WS override; all seven
regions derive from the regional HTTP base, without mutating original handles.

Explicit HTTPS/WSS selects its own origin/path/query; HTTPS becomes WSS. Strip
trailing path slashes, append `/realtime` before query, retain valid escapes and
reject literal/encoded dot segments. Nonempty relative URLs, HTTP/WS, userinfo
and fragments are explicit Erlang URL restrictions. No HTTP foreign-URL policy
is applied to this separately configured endpoint: it is a user-selected credential
destination, not a server-provided redirect. Handshake redirects are not followed;
the original non-upgrade status/body goes through the HTTP Error layer, without replay.

WS query defaults are shallow logical values encoded with the HTTP encoder;
the selected URL query then overrides encoded keys, preserving repeated values.
Connection extra_query retires whole same-named logical defaults before encoding
and overrides URL values. Per-call null becomes blank and arrays use repeated keys;
default arrays still use brackets. Nested dictionaries use the existing encoder;
there is no recursive dictionary merge. Explicit ordered pairs preserve order and
repetitions; ambiguous mixed repetitions with omit/undefined reject. Maps have
deterministic Erlang key order, not Python insertion order. Undefined inherits in
supported positions; omission does not recursively delete arbitrary data.

Credentials are Bearer-only, independent of URL spelling. Binary API keys create
no credential worker. Callback executes once at actual opening before Gun startup,
including Authorization override/omit; no callback at new/copy. Its safe monitored
evaluation is shared with HTTP. Exception/exit/invalid return stops opening with
credential_provider_failed, without reason/stack/value or environment/admin fallback.
As pinned Realtime does, empty callback/admin-only Client may reach the endpoint
without Authorization: admin key is never automatically selected. Explicit Client
or extra Authorization can override/remove generated Bearer. Merge auth, generated
platform/account/custom defaults, then connection headers with final case-insensitive
precedence and omission; preserve intermediate dictionary positions. One final
Authorization or none, never two. Erlang platform metadata identifies Erlang/OTP,
not Python. Handshake credentials/config are discarded from the driver after upgrade.

An independent temporary root driver owns the session, bounded queues and waiters.
The existing dedicated connection worker owns Gun and monitors the driver; HTTP
coordinator supplies config only and neither stores WS leases nor handles payload.
After admission, HTTP Client close/coordinator death does not close the Connection.
`openai_realtime_connection:close/1,2` does not close HTTP or neighboring sessions. Opening caller owns
reads/lifecycle; other holders may send/close. Owner death cancels opening/active
resources; application shutdown covers WS root children even after HTTP close.
Before a handle is returned, cancel means terminating the opening owner process.
Gun registration occurs before networking; provider/worker/Gun completion is
confirmed by matching monitors, never EXIT alone.

The network opening budget is 10000ms from immediately before worker/Gun startup,
after callback; it covers DNS/TCP/TLS/upgrade together, without resetting on progress.
Optional total_timeout_ms starts at connect invocation and includes elapsed config,
startup, callback and network time; null disables total. Supervisor startup queue
waiting cannot be preempted by that budget. Effective Client configuration lookup
retains its existing 1000ms control-call budget. Worker init acknowledgement/registration
have 2000ms budgets. Callback without total may wait indefinitely, but owner death
and app shutdown still kill and monitor its temporary worker. HTTP phase timeouts
and max_retries are not WS timing/reconnect policy.

Send admission/transport acknowledgement has a fixed 10000ms budget, including
queued time. One application send is in flight; only matching Gun/stream/Connection
and current pending send can complete it. Gun send-end means transport send returned
ok, not peer receipt. Timeout/error interrupts pending sends and closes this session
without retry; bytes might already have been sent. A 12000ms caller guard bounds an
unresponsive send driver and aborts it, without claiming confirmed cleanup. Receive
has no timeout by default; optional milliseconds/null/zero are Erlang extensions.
The driver owns the absolute timeout decision, removes the waiter, and leaves
undelivered data queued; no independent caller receive timeout drops late replies.

Close defaults code1000/empty UTF8 reason, accepts valid client codes and at most
123 reason bytes. Its peer handshake budget is10000ms, followed by separate2000ms
cleanup with escalation; shutdown skips the peer wait. Waiting send/recv/connect
operations get safe failures. Active close success requires actual worker/Gun DOWN
and caller-observed marked driver DOWN. Unexpected unmarked failure is not success;
already-dead close is a safe no-op without historical cleanup proof. Timeout does
not prove cleanup; the resource stays closing and unavailable. A bounded caller
close acceptance timeout reports unconfirmed state. Peer code/reason remain separate
untrusted fields in the error map’s `ws_close` key, never automatically included in diagnostic message.

Temporary fixed limits (not Python/VM limits): one application message1MiB;
incoming queue16 messages/1MiB; admitted outgoing queue8 messages/1MiB, including
in-flight work. Oversized outgoing data returns body_too_large, full outgoing
admission returns capacity_exceeded, without closing the Connection. Completed/
failed/dead queued callers release capacity; no new admission while closing.
Incoming message overflow returns body_too_large, incoming queue overflow
capacity_exceeded: close transport, fail pending operations, retain previously
accepted bounded bytes for owner reads, then return terminal error until explicit
close. No truncation or silent successful drop. Gun's own size rejection is mapped
without inventing a received peer close code. Flow credits are replenished on
consumption and during closing; one socket read/in-flight data may overshoot the
remaining queue budget. Neither parser/mailbox/transient calls nor whole VM memory
are bounded by these numbers.

Python SDK defaults incoming max_size=None and compression=None; native
websockets15.0.1 has a16-frame receive high-water mark and async write_limit32KiB.
Realtime max_queue_size=1MiB controls unsent outgoing bytes, not receive buffering.
Our finite budgets are explicit restrictions, not identical native buffering.
Current native websocket_connection_options must be empty; compression/extensions/
subprotocol overrides, proxy and transport mTLS reject explicitly before callback/
network. Verified CA/hostname settings remain mandatory. Gun handles ping/pong and
message assembly; heartbeat/pong-timeout parity and fragmentation matrix are not
verified. No custom framing, event parsing, iterator, reconnect, conversation replay,
cookies/provider/workload/X.509 integration or other WS namespace is implied.
CONNECT write and real blocked-TLS cleanup limitations remain the existing research
gates; a suspended Gun-dispatch test does not prove real TCP backpressure cleanup.

Counterparts: [Realtime resource/Connection](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/realtime/realtime.py),
[raw send/close](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_websocket_connection.py),
[WS query](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_base_client.py#L577),
[native options](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/types/websocket_connection_options.py),
[raw-byte contract tests](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/tests/lib/test_realtime_websocket_contract.py).

## HTTP provider and subject authentication

Provider factories are immutable definitions, not processes, plugins or credential
registries. They capture routing/source selection without invoking callbacks or
network discovery. Vertex project/location use truthy explicit values then
`GOOGLE_CLOUD_PROJECT`/`GOOGLE_CLOUD_LOCATION` at factory time; an explicit HTTPS
root bypasses those fields. The global host differs from regional hosts. Vertex
owns Authorization, rejects final account/project/api-key headers, confines
authentication to its configured origin and disables redirect following.
Its callback must return a nonempty printable ASCII bearer token without spaces.
The current Erlang callback is bounded by total deadline/cancellation, following
the synchronous reference path. Pinned async Vertex additionally applies the
request read timeout to supplied-token evaluation; that timing mapping remains
unimplemented. No full async provider timeout parity is claimed.

Bedrock distinguishes Mantle and Runtime endpoints/partitions. Supplied binary
bearer, token callback and explicit AWS modes are mutually exclusive. An absent
factory `api_key` may select `AWS_BEARER_TOKEN_BEDROCK`; explicit `null` suppresses
that fallback. Selection is captured by the factory; a selected environment
bearer is read again per attempt. Empty explicit credentials are invalid.
The factory's own `base_url` absence reads `AWS_BEDROCK_BASE_URL`, while `null`
suppresses it. Region resolves explicit → AWS region environment → selected
profile. Profile resolution may read files at Client construction/copy, but
credentials/callback/exchange remain lazy. Canonical endpoint family/region
conflicts fail locally.

Providers reject top-level API/admin credentials, workload identity and routing
overrides; they do not inherit account-key, organization/project or custom-header
environment. Explicit Client headers still participate in normal merging.
Changing provider clears inherited custom/account defaults; same-provider copy
inherits them. After final header merging, custom Authorization must be absent
before provider preparation. A provider can restore Authorization after omission:
omission does not turn provider auth off. Provider auth is provider-owned rather
than an admin-key fallback chosen by generic request security flags.

SigV4 signs the final buffered method/URL/query/headers/body, including SDK attempt
headers, with a frozen credential snapshot and fresh UTC date on every attempt.
The AWS signing headers are replaced, not accumulated. Normalization, payload
hash and scope follow the locked signer vectors; session credentials are supported.
SigV4 disables redirect following and rejects an explicit request to enable it.
Supplied AWS callbacks are interruptible one-shot workers, not cached closures;
ordinary binary bearer/static AWS paths allocate no credential callback worker.

The native AWS implementation currently covers normal environment credentials,
static shared/config profiles and profile-based region selection. Explicit
profile skips top-level environment credentials. Static credentials remain cached
within one view; ordinary copy starts independent lazy state. Expiring environment
credentials retain that selected source on refresh, with 15-minute advisory and
10-minute mandatory windows: advisory failure may retain an unexpired snapshot;
mandatory failure propagates. No idle timer, eviction or implicit chain reselection
is introduced. Role/web-identity/SSO sources retain their selected configuration
and credential snapshots. Configured unsupported MFA/executable branches reject
instead of silently choosing lower-priority credentials.

Implemented native AWS modes include legacy EC2/boto files, ordinary AssumeRole/
source-profile chains, web identity, legacy/session SSO with OIDC refresh,
Login cache/DPoP refresh and ECS/IMDS. Source files support quoted profiles,
indented values and nested service dictionaries without flattening them into
credentials. Native STS/SSO/Login use their own retry policy: legacy defaults
five attempts, standard three, configurable by native AWS settings; these are
not OpenAI API retries. Standard retries retain the per-client quota. Native
service endpoint/environment overrides, STS regional/legacy signing region,
common partition suffixes and FIPS/dual-stack settings are separate from the
provider's API endpoint. Advanced/experimental retry and configuration surface
is not complete: adaptive and AWS_NEW_RETRIES_2026 fail explicitly. Interactive
MFA is not implemented: a configured mfa_serial returns unsupported_option
before STS and never opens a terminal prompt. This is not full botocore parity.
An MFA callback mapping is reserved for later implementation: its required live
AssumeRole validation has no authorized credentials, role or MFA device available.
In the pinned refresher, even the first failed refresh consumes that refresher's
single invocation; a newly constructed runtime has a fresh refresher. No such
callback option is currently exposed by this SDK.
Programs are never launched. Botocore's `credential_process`
uses argv plus `communicate()` without a communication timeout; Google executable
credentials use `subprocess.run` with a source-defined timeout (noninteractive
default 30 seconds, range 5–120 seconds). Python timeout cleanup kills/waits for
the direct child; neither source establishes a general descendant-tree guarantee.
Bounded cancellation/owner/context-shutdown cleanup is an additional Erlang SDK
requirement. OTP port DOWN alone does not prove OS-child exit. The SDK remains Erlang/OTP-only: no own C helper, NIF or native controller is
part of this scope. No numeric-PID signalling is used as a cleanup proof; these modes
return `unsupported_option` before process launch. The normal public HTTPS-only
policy is unchanged for public requests. Internal ECS/IMDS and basic GCE ADC
use the same narrow metadata exception as the Azure/GCP subject helpers below.
ECS defaults to2-second attempts (three attempts), IMDS to1 second (one attempt),
with source environment settings for IMDS. IMDSv2 obtains its token before role
and credential retrieval; configured v1 disablement prevents fallback. API
credentials and certificates never enter these requests. This does not establish
full native compatibility. IMDS expiry extension uses the source15-minute
window plus120–600-second jitter; ECS expiry is not extended. Empty/invalid JSON
metadata responses retry within the source attempt budget. Source-specific
credentials never fall through to API bearer authentication.

Google file descriptors use binary-keyed JSON configuration loaded lazily from
`file`, or supplied as `info`, plus separate typed `tls`/`trust_env`/HTTPS `proxy`.
Explicit credentials select that source without ADC. Default file discovery uses
`GOOGLE_APPLICATION_CREDENTIALS`, then the Cloud SDK ADC file and basic GCE
metadata. GCE checks metadata-flavor, obtains account information and a scoped
token; no project/region is inferred from API success. GCE metadata supports
none/default/strict mTLS selection with its own certificate paths. Default mode
can fall back to approved HTTP metadata after TLS/HTTP failure; strict cannot.
Agent Identity certificate discovery and certificate-chain POST use the source
opt-out rules and SPIFFE trust-domain check. Startup polling is restricted to
the well-known credential directory and remains cancellable in the auth job. Each ordinary copy selects independent
state. Loaded credential configuration and refreshed refresh_token stay in that
view; source files are not re-read on each cached request. Google file loading
retains a validated source selection when its first remote refresh fails;
an ordinary copy performs its own discovery. Default ADC external-account loading
can make the reference Resource Manager project lookup, using the file quota
project before the environment override is applied to API requests. A finite
explicit file/info descriptor constructs credentials directly and does not make
that default-loader lookup. Nested impersonation source tokens are cached within
their owning view, separately from the resulting impersonated token.
Google file loading
requests the cloud-platform scope, with IAM source scopes for impersonation.
Quota project snapshots `GOOGLE_CLOUD_QUOTA_PROJECT` before the file value at
initial discovery and is sent
as x-goog-user-project when nonempty. Expiry absent/null means no expiry; refresh
threshold is225 seconds. Accepted zero expiry is used by the current call and
refreshes on the next lookup. Native-token headers are not subjected to the
stricter user-supplied Vertex callback token rule.

Current Google file flows cover authorized-user OAuth refresh, RS256
service-account assertions, external-account file/HTTPS text/JSON subjects and
STS, external authorized-user refresh, service-account impersonation and ES256
GDCH. GDCH format1/key ID are required; no audience is invented and its CA file
configures that exchange. Nondefault-universe service accounts use self-signed
scoped JWTs. External subjects include AWS environment/IMDS signing, approved
Azure/GCP plaintext metadata, file/HTTPS and certificate sources. Workforce
userProject applies only without Basic client authentication. Explicit/env/
context/home/GKE certificate discovery uses a frozen certificate/key snapshot;
API client certificates are never borrowed. Google OAuth requests use the
reference three-attempt retry conditions and jitter; external STS remains a
single request. Token-usage metrics preserve the source credential type without
pretending the runtime is Python. Arbitrary Credentials subclasses, delegated/
nonblocking object transformations and every optional source-library setting
are not represented by the finite file/info descriptor API.
Explicitly shared Google Auth uses the same standalone context engine; its
descriptor is already scoped for Vertex. Passing that Auth is an opt-in sharing
extension, not default shared state or an emulation of arbitrary Python
Credentials subclasses. Native token access is internal, and that Auth kind
cannot become an OpenAI workload identity. Ordinary file/info descriptors still
have independent lazy caches on copy. Executables reject before launch. These positive file flows
do not establish complete google-auth parity. Google HTTPS exchanges reuse the
HTTP redirect mechanism with the Requests30-hop bound, retain HTTPS verification
and reject HTTPS downgrade; metadata never follows redirects.

Waiting for an already-running native Google refresh uses the request's pool
timeout as the credential-lock budget, bounded by the total deadline. This is
distinct from HTTP pooling, which has no queue. The refresh that acquired the
lock uses its HTTP connect/read budgets. A supplied Vertex callback currently
follows synchronous Python timing: cancellation/total deadline can interrupt it,
but no hidden read timer starts at callback entry. Pinned asynchronous Python
applies read timeout to that callback. The single Erlang implementation
explicitly follows sync timing, including read=0: the callback can complete
before HTTP read timeout. This is the accepted mapping, not full async timing
parity. Supplied callbacks do not implement native executable discovery.

Azure subject metadata is fixed to169.254.169.254:80 and
/metadata/identity/oauth2/token; GCP subject metadata uses the fixed identity path
on metadata.google.internal/169.254.169.254:80. Connections go directly to the
approved IP, with no DNS-based retargeting, proxy, API/admin credentials, account
headers, cookies or API certificates. Only source metadata headers/query are
sent. Unknown endpoint/port/path overrides are rejected. Source budgets are
independent milliseconds (default10000, null disables them); the API waiter still
honors cancellation/death/total deadline and tracked cleanup. Reduced metadata
configurability and no proxy/redirects are explicit security adaptations. This
exception does not enable arbitrary public HTTP URLs.

Subject identity uses a user callback (`jwt` or `id`) or lazy Kubernetes JWT file
descriptor. A refresh reads the subject, sends the reference JSON grant to a
separate HTTPS exchange endpoint and caches the access token/monotonic expiry.
Default buffer is 1200 seconds; refresh delay is
`max(expires_in - min(buffer, expires_in / 2), 0)`. Booleans follow the pinned
subject numeric-expiry behavior; nonpositive expiry is unusable. Nonfinite JSON
numbers are not accepted by stdlib JSON. Timing is represented in milliseconds.
Neither API credentials/custom headers nor API TLS client certificates are
borrowed for a subject exchange. It has its own trust/settings and 10-second
HTTP phases, no redirects or subject-exchange retries; API total deadline still
bounds its caller. Proxy-environment/NO_PROXY support remains incomplete as for
the existing Gun transport; explicit HTTPS proxy settings are separate.

Every ordinary identity `copy`/`with_options` receives a fresh view reference.
Allocation occurs on first use; idle entries contain only cache/source/error
data, with no idle process/port/connection/timer. Used view data stays until shared
HTTP context close, even if its immutable handle is dropped. This accepted
lifetime adaptation has no eviction or eight-view bound and is not a VM memory
guarantee. Same-view callers share one refresh. Waiting caller death/deadline
detaches that caller; the last waiter cancels the job. A replacement refresh
waits for job DOWN and its tracked auth HTTP resources to finish cleanup.
Private auth I/O shares the existing driver/worker registry but not public request
admission slots; it must not become a ninth request blocked behind eight API
callers awaiting credentials. API payloads remain in their request drivers.

An explicit `openai_auth` is an opt-in shared object with its own temporary root
context and deterministic close. Borrowing Clients do not own it; closing either
side does not close the other. Its constructor is lazy, creation/copy do not run
subject code, and creator death alone does not close the context. Application
shutdown cancels its jobs and I/O. Active close uses the existing cleanup marker
only after resources terminate; dead-context close is a no-op without historical
cleanup proof. No second async SDK/helper process hierarchy is created.
Auth close waits up to two seconds for confirmed cleanup after close acceptance;
ordinary Client close retains its existing one-second cleanup wait. A timeout
is not successful cleanup confirmation.

Only auth actually selected for a request can trigger subject acquisition or auth
401 replay. Explicit final Authorization and request omission bypass exchange;
Client-only omission with no request exemption fails before subject evaluation.
Admin-only security uses the admin key without the subject. An authenticated 401
conditionally invalidates the token actually used, confirms prior resource cleanup,
then replays the original buffered request once within that SDK attempt.
If the replay also returns 401, its rejected token is conditionally invalidated
without a third auth-driven send; the next independent request obtains a fresh token.
Ordinary retries remain separately bounded and reuse original effective config/total deadline.
A stale 401 must not discard a newer token. Raw transport status/results remain
unchanged; public error classification remains at the Client/resource layer.

The confirmed pinned edge `copy(api_key="")` from a subject-identity Client
disables workload authentication and sends the literal `Bearer workload-identity-auth`.
That compatibility transition alone creates the placeholder value. It is never an
internal exchange credential, ordinary workload key or validation bypass. The
original Client is unchanged; no subject callback/exchange occurs for that copy.

Callback failures are safe errors without original reason/stack/value. OAuth
400/401/403 expose `kind=oauth_error`, status, explicit `body`/`raw_body` and
`oauth_error` code when present. Their message is generic, unlike Python's optional
`error_description` projection, so response text is not automatically diagnostic.
These fields are data for deliberate inspection, not automatic log content.
Protected X.509 uses the fixed https://mtls.auth.openai.com/oauth/token URL and
the API Client's verified TLS/client-certificate transport, stripped of API
credentials/headers/query. It sends the x509 token type without subject_token.
Exchange phases use min(request phase,10000), with disabled phases capped at10000.
Exchange retries are min(Client max_retries,2), independent of request retry
override; hints allow zero and up to120 seconds, without jitter. Terminal OAuth
400/401/403 do not retry and expose a safe error-only body plus explicit original
raw bytes. Access token/type/positive finite expiry are checked. Proactive
transient refresh failure may retain an unexpired token and retry refresh after
500ms; terminal failure or expired tokens cannot use that fallback.

X.509 API requests remain at the effective configured origin, validate Host and
reject API-key/proxy credential headers, including underscore spellings. Explicit
Authorization/removal bypasses exchange but not these checks; redirects are off.
Ambient Authorization is filtered on X.509 construction/transition; explicit
Client/request overrides remain. Default URL/residency provenance is retained
across immutable copies, so mode changes remap default/global/us/eu endpoints
without rewriting explicitly configured roots. Client certificates never become
foreign-origin credentials. Provider/workload Realtime integration remains
unimplemented by these HTTP modes.

Counterparts: [provider preparation](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_client_auth.py),
[subject cache/exchange](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/auth/_workload.py),
[AWS adapter](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_bedrock_auth.py),
[locked native dependencies](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/uv.lock).

## Media resource contracts

The media methods target pinned Python3.52.0 at
311924f055110122991cc23b988a1836793551a1. No Python runtime, object framework,
new transport, cache registry or dependency is required. Public
[signatures and examples](API.md#media-resources) use the existing Client,
immutable Response/Page, raw wrappers, Body and Stream.

| Pinned Python API | Erlang mapping |
|---|---|
| `audio.speech.create` | `openai_audio_speech:create/2,3` |
| `audio.transcriptions.create` | `openai_audio_transcriptions:create/2,3` |
| `audio.translations.create` | `openai_audio_translations:create/2,3` |
| `audio.voice_consents.create/retrieve/update/delete/list` | `openai_audio_voice_consents:create/2,3`, `retrieve/2,3`, `update/3,4`, `delete/2,3`, `list/2,3` |
| `audio.voices.create/delete` | `openai_audio_voices:create/2,3`, `delete/2,3` |
| `images.generate/edit/create_variation` | `openai_images:generate/2,3`, `edit/2,3`, `create_variation/2,3` |
| `uploads.create/complete/cancel/upload_file_chunked` | `openai_uploads:create/2,3`, `complete/3,4`, `cancel/2,3`, `upload_file_chunked/2,3` |
| `uploads.parts.create` | `openai_uploads_parts:create/3,4` |
| `videos.create/retrieve/list/delete` | `openai_videos:create/2,3`, `retrieve/2,3`, `list/2,3`, `delete/2,3` |
| `videos.download_content/create_character/get_character` | `openai_videos:download_content/2,3`, `create_character/2,3`, `get_character/2,3` |
| `videos.edit/extend/remix/create_and_poll/poll` | `openai_videos:edit/2,3`, `extend/2,3`, `remix/3,4`, `create_and_poll/2,3`, `poll/2,3` |
| ordinary method `.with_raw_response` | `{raw,Mode}`; immutable raw Response, including status/headers/request_id and repeatable parse |
| ordinary method `.with_streaming_response` | `{body,Mode}`; existing lazy HTTP Body, explicit close/release |

The27 wire methods have separate normal/raw/Body entry paths. The3 orchestration
helpers compose resource calls, not new endpoint/wrapper methods. Orchestration
helpers do not accept a response_mode override; use individual resource
methods for raw/Body ownership. Semantic media streams have no snapshot accumulator:
stream_limits line/event budgets apply, while snapshot_bytes has no retained view
to constrain. These settings are not a bound on total VM memory. Speech and video
content use the agreed decoded binary result rather than a legacy HTTPX wrapper;
the raw container retains original entity bytes independently of decoded parse.
Buffered media wire results internally materialize using the existing temporary Body owner,
then confirms its release/DOWN. This avoids imposing the legacy buffered1MiB
transport/decoder cap on media; it does not remove global non-media limits or close
their separate limits/pool gap. Media list methods retain the existing Page binary
pipeline and its generic buffered limitations under CAP-0042; this change does not
claim removal of those limits. Optional body_limits on materialized media wire
results apply without a hidden media
cap, including normal and header-selected raw. Explicit Body values retain the
established cache/close/release lifecycle. No process exists per event or Page.

All named params follow the pinned resource signatures. API models enforce only
the same finite request construction boundary as existing resources, not a new
client-side service model-policy validator. No model/voice/quality/duration default
is inserted. Finite nested atom-key descriptors become wire keys; conflicting
atom/binary spellings fail before credentials/HTTP. Extra body values override
named values, extra query overrides named query, headers retain override/omit rules.
Typed references remain JSON/form fields; file fields use existing finite sources,
MIME inference, repeated fields and replay policy. No media URL is fetched locally.
Credentials are selected by bearer-only security, never by URL spelling; ordinary
admin credentials are not a fallback. Retries/callback refresh/cancellation/TLS/
redirect handling remain in the shared pipeline. Non-replayable sources are not
resent through body-preserving redirects or auth replay.

Audio format selection follows
[the pinned resource helper](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/audio/transcriptions.py):
default/json base model, verbose model, transcription diarized model, or decoded
UTF-8 text for text/srt/vtt. Resource identity selects buffered media materialization
without extending the accepted casts; generic Client text requests retain their existing path.
These audio formats' normal/raw/header-selected raw/Body paths enforce the supplied raw and
decoded byte limits, with no inherited media1MiB cap. Voice creation requires
name/audio_sample/consent or name/prompt/type before credentials and HTTP, matching
the pinned required-argument groups; null is supplied, omit/undefined are absent.
This presence check adds no enum or account policy validation. Unknown formats use
the base-model non-strict fallback; diagnostics never include private audio/payloads. Translation has no
diarized model or semantic stream. Speech `stream_format=sse` remains binary or
Body byte/text/line data: its pinned resource casts to legacy binary and does not
construct a typed speech event stream. Transcription stream=true uses finite
segment/delta/done models; images use separate generate/edit partial/completed
models. These reuse the raw pull SSE reader, not Responses/Chat accumulators.
Repeated raw/Body parse shares the cursor, including its closed/consumed state.
Unknown events/extras are retained. Non-map JSON events use the pinned non-strict
scalar fallback. Malformed JSON/UTF-8/transport errors remain errors with cleanup.
No optional br/zstd support, codec registry, event queues or hidden byte caps are
added; existing CAP-0041 decoding limitations remain.

Response descriptors cover Transcription/Verbose/Diarized and nested language/
segment/word/logprob/usage, Translation/Verbose, VoiceConsent/Deleted, Voice/Deleted,
ImagesResponse/Image, image generation/edit event unions and usage details, Upload/
UploadPart/File and Video/create-error/delete/character result graphs. Defaults,
presence, aliases/extras and native/json serialization reuse existing finite model
rules. API-name serialization retains unknown extras; named-view collision and
coercion/float formatting decisions remain as documented, not silently simplified.
Base64 output is preserved as a wire string; no automatic image decoder or player.
Media models do not acquire Response output_text/parsed/computed properties.

[Chunked upload](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_uploads.py)
uses sequential parts with default67108864 bytes, caller-specified part_size,
ordered completion IDs and optional MD5. In-memory bytes require filename/declared
size before HTTP; file paths infer basename/stat size, explicit metadata wins.
The `{file,Path}` helper input is lazy like the reference path; `{path,Path}`
retains the SDK's eager snapshot meaning. In-memory data is already immutable.
Empty input or zero part_size completes with no parts; negative size on bytes
reads remaining bytes (pinned probe), without a new safety cap. Owned file handles
close in finally; a failed part does not complete. The helper does not automatically
cancel an already-created remote Upload or retry the workflow. Use explicit
low-level ownership for guaranteed cleanup attempts, and record unknown outcomes.
No local close or TTL assumption proves remote cleanup. A completed Upload's File
has separate deletion ownership. Unsupported source shapes fail safely.

[Video polling](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/resources/videos.py)
retrieves immediately with X-Stainless-Poll-Helper; an explicit interval adds
X-Stainless-Custom-Poll-Interval. Queued/in_progress wait through cancellable receive;
explicit interval wins, otherwise the first server openai-poll-after-ms hint wins,
otherwise1000ms. Once selected, the interval is retained. Completed/failed/unknown
status returns the model; failed is not automatically an exception.
Only a user-supplied interval produces X-Stainless-Custom-Poll-Interval on each
request; the first server hint/default delay is retained without adding that header.
create_and_poll uses creation request overrides only for creation, then effective Client options
for polling. No hidden workflow deadline or automatic remote deletion/cancel is
introduced. Client close/application shutdown interrupt waits; owner death uses
existing process ownership. Request phase/total timers retain their own scopes.
Cleanup budgets remain finite and failures do not become successful cleanup.

Videos/Sora and image variation are retained despite service retirement; API errors
are returned normally rather than replaced by a local success or another provider.
Controlled CT/reference evidence is the accepted substitute for unavailable positive
live tests of those endpoints. Custom voice/consent tests use synthetic local
fixtures; they do not establish genuine consent, account access or live delivery.
No genuine recordings or existing account objects are created/modified by examples.

## Vector-store and training resource contracts

Batches, fine-tuning jobs/checkpoints/permissions/graders and vector stores use
the existing Client request pipeline and immutable Response/Page containers.
Their finite response descriptors cover Batch/counts/errors/usage, graders,
permissions, fine-tuning jobs/methods/hyperparameters/integrations/events/checkpoints,
vector stores/chunking/filter/search/file/content/batch models. Request descriptors
apply omission recursively at the supported TypedDict positions, not in arbitrary
user dictionaries. Server policy validation remains server-side. Unknown extras
and JSON values follow the existing API-name serialization contract; named-view
alias collisions and existing coercion limitations remain unchanged.

| Reference operation | Erlang mapping |
| --- | --- |
| resource method, with_raw_response, with_streaming_response | same finite facade; normal, `{raw,Mode}`, `{body,Mode}` |
| list/search/content Page | existing Page; `page` raw/Body mode, original method/query/options for continuation |
| multiple path IDs | named typed maps; each ID escaped exactly once |
| files.poll / batches.poll | synchronous returning helper; receive/timer waiting; explicit interval in milliseconds |
| file max_wait_seconds | `max_wait_ms`; same loop timing, no new per-request deadline |
| batch maximum wait | optional `max_wait_ms` extension, unbounded default |
| upload_and_poll concurrent uploads | existing asynchronous HTTP drivers; default concurrency5; no additional per-upload process |
| partial upload exception | safe error plus `upload_summary`; no remote rollback |

Poll returns a terminal object, including failed/cancelled. Its clock starts after
upload/attach/create in composition helpers. Zero maximum prevents the first poll;
a terminal in-flight result is preserved after clock expiry. Waits are interruptible
by Client lifecycle. Explicit poll intervals alone send the custom interval header;
an implicit server hint/default is not promoted to an explicit option. No hidden
HTTP total deadline or automatic remote cancellation is introduced.

Ordinary bulk upload failures finish the pending queue under the synchronous
mapping. Cancellation/`openai:close/1` stops new uploads, requests cancellation of
active drivers and waits for cleanup. Owner death uses existing driver ownership.
Acknowledged remote File IDs are retained before subsequent failures. Requests
without acknowledged IDs can have unknown outcomes, never assumed rolled back.
No batch POST follows upload failure. A confirmed local cleanup means the existing
request registry released its resources, not merely driver DOWN. An unconfirmed
cleanup yields cleanup_timeout and retains the primary error in upload_summary.
Every remotely created File remains caller-owned, including after attach/poll error.
Upload helpers preserve unrelated caller mailbox messages and monitor notifications;
only their own reply aliases and monitors are received. Aliases are deactivated on
completion/abandonment, without re-enqueuing unrelated messages. Cancellation keeps
the existing finite cleanup budget and request-registry confirmation.

Upload parent IDs and composed path IDs are validated before source admission,
credential evaluation or HTTP, using the same URI-segment rules as the eventual
resource request (including nonempty UTF-8 and dot-segment rejection). This early
gate is an intentional Erlang contract: the pinned helper can validate after
creating a File. Pre-admission invalid IDs create no remote resource; errors after
admission still retain upload_summary and never trigger remote rollback.

Score/label grader input content supports strings, individual text/image/audio
items and arrays of those items. The array uses the shared GraderInputItem
descriptors; singular items use their score/label descriptors. Optional image
detail is unset by default (shown as null with exclude_unset=false), not an
invented client-side auto value. Native/json/default/alias/exclusion serialization
uses the finite graph; it does not perform application/Pydantic validation.

Vector-store content is a JSON Page, unlike `openai_files:content/2,3` binary bytes. Checkpoint
permissions use bearer selection from the pinned resource; no automatic admin-key
fallback. Helpers do not create training/Batch inference jobs or execute graders
locally. Positive cloud availability/account permissions are separate from local
method/reference coverage.

## Organization administration

All 143 administrative methods explicitly select admin_api_key_auth through the
shared Client/builder/Response/Page/Body. URL does not select credentials; some
project-role paths intentionally omit /organization. Admin-only does not evaluate
ordinary bearer/provider callbacks, including retries. Existing constructor/env/
copy/header override/omit and generic request defaults are unchanged.

external_keys.create validates the four pinned required argument alternatives
before credentials/HTTP. Required groups share media's existing OR/AND presence
semantics: null is supplied, omit/undefined absent. This is not server policy or
cloud entitlement validation. No security framework, process type or dependency.

Thirty Page methods include 9 next-cursor lists and 4 single Pages via certificate
POST. Continuation preserves effective method/body/query/options/security and
requires an explicit operation; usage/costs arrays remain Response models.
Finite schemas preserve omission/defaults and existing checked/loose construction,
JSON-native extras and `code` values in the error map, scalar coercion and named-view limitations.
Non-page models retain successful text fallback; raw bytes remain separate.
Body limits/cache/close/release and materialized-value lifetimes are unchanged.

`openai:close/1` releases local resources, not remote Groups/credentials/assignments.
No implicit grants, policy restore, archive or rollback. Pinned projects can be
archived but cannot be deleted. Real service access, persistence and remote cleanup
remain separate from local CT/reference coverage. Issued secrets are private
response data and must not enter ordinary diagnostics. See the
[complete admin mapping](PYTHON-ERLANG-API-MAPPING.md#organization-administration).
