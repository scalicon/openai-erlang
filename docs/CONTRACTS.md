# Public contracts

Local Client lifecycle is implemented for the restricted options below. Resource,
Stream, Connection, Page and response-value APIs remain agreed future interfaces.
Reference:
OpenAI Python SDK **v3.52.0**, commit `311924f055110122991cc23b988a1836793551a1`.
The comparison below is source review, not a completed behavioral comparison.
Future interfaces in the table are not instructions to create empty modules.

Client, Response, Stream, Connection and Page are opaque handles/values; their PID/map
representation is private. Error is a public, extensible map. Exported Erlang
types and specs accompany implementation, rather than empty declarations.
Error `kind` is an atom and `message` is a UTF-8 binary. Page-specific
`next_page_info` data remains for pagination tasks; value/presence rules follow below.

## Supported Client lifecycle

Start the `openai` application before `new/1`. Only the following atom keys
are supported; binary keys and all unknown keys are rejected:

| Option | Current validation/default |
|---|---|
| `api_key` | Nonempty UTF-8 binary, without NUL/CR/LF. If unset/`undefined` at `new`, read `OPENAI_API_KEY` once; missing credentials fail. An invalid explicit value never falls back to environment. |
| `base_url` | Absolute HTTPS URL with a nonempty host and a valid port; default `<<"https://api.openai.com/v1">>`. Userinfo, query and fragment are rejected. |

The URL restrictions, particularly rejecting query strings, are limitations of
this implementation, **not Python SDK behavior**. Values are configuration only;
connection leases are internal; no HTTP request/driver implementation is included.
Other options, callable credentials, `null` and `omit` at these positions are rejected explicitly.
`undefined` in supported overrides preserves the inherited value. Environment
is not re-read by `with_options`.

Each context is a dynamic `temporary` coordinator under `openai_sup`, with no
link to its creator and no automatic restart after failure. Handles contain
immutable overrides. The coordinator retains only its base configuration, never
derived handles or their credentials. API keys are ordinary binaries, analogous
to Python SDK strings; override values belong to their handles and are reclaimed
by normal GC. There is no credential registry or callable provider support.
Arbitrary printing of handles/configuration may reveal keys: do not log them
in full. SDK errors and coordinator `format_status` redact sensitive data;
arbitrary OTP tracing/debug logging is not a redaction boundary.
`openai_client:config/1` is an internal credential-bearing accessor, not exported
from the public `openai` facade. Atom-only Client options do not change binary
JSON request/response keys.

Startup is synchronous via `supervisor:start_child`; `init` only stores ready
configuration, without networking, waiting for other processes or connection
creation. The 1-second initialization timeout does **not** bound waiting in the
supervisor queue: a suspended/stuck supervisor can delay `new`, and no hard
overall startup deadline is guaranteed. There is no startup helper, alias,
initialization handshake or application admission barrier. A call racing
application shutdown may return a handle that immediately becomes closed, or a
normalized unavailable error if shutdown wins. Connections are opened only by
internal acquire.
An abandoned queued startup may still create an application-owned context;
application shutdown also cleans up those forgotten contexts.

Close has three distinct stages: the request has not yet been accepted; the
coordinator has accepted it and set `closing`; the coordinator has terminated.
An acceptance timeout reports `phase => acceptance, close_state => unconfirmed`:
it does **not** prove acceptance or cancellation, and the queued request may still
be accepted later. After acknowledgement, a termination timeout reports
`phase => termination, close_state => closing`. Accepted closing continues even
if the caller exits; new overrides/config access are rejected. Coordinator calls
and termination confirmation each have a finite 1-second guard. For an active
close, `ok` requires a context-matching cleanup marker in the monitored
coordinator termination: internally `{shutdown, {client_closed, Context}}`.
Only the empty resource registry permits this marker, including a Client that
never opened connections. Plain `normal`/`shutdown` or a mismatched marker gives
a normalized closed error; unexpected crashes retain an internal error. ACK or
coordinator death alone is not cleanup evidence.

If the monitor instead reports `noproc`, close returns `ok` as a safe no-op.
This **does not confirm historical cleanup**: workers/Gun may still be closing
after coordinator death. Repeated close remains idempotent, with no registry or
tombstones tracking the past. Concurrent callers monitoring a live coordinator
observe the same context-specific cleanup marker. Other operations on a dead
context report closed; old handles never revive after application restart.
Safe failure tags and stack MFAs omit raw arguments/reason payloads.

Explicit Client close waits for its connection workers and Gun processes before
the coordinator terminates with its cleanup marker. Application shutdown has a 5-second OTP
budget per coordinator; its termination callback signals cleanup without waiting.
Workers also observe coordinator death and close their connections. Return from
`application:stop/1` alone is not a per-resource cleanup acknowledgement; resource
monitors confirm completion. Forgotten live contexts otherwise remain until close
or application shutdown. Shutdown interrupting an active `close` returns a closed
error rather than claiming confirmed resource cleanup. Request-driver cleanup
remains future work.

`openai_sup` links to its temporary coordinators; callers have no lifecycle link
to them. A coordinator crash leaves independent contexts and callers running.
Root supervisor failure terminates its coordinators; restarting the application
does not revive old handles. The close caller owns the termination monitor.
Request-owner death cleanup and stream reply routing remain FND-0013; coordinator
callbacks must not perform network waits or response processing.

### Internal connections

Each internal acquire creates a permanent owner worker and a dedicated Gun TLS
connection using HTTP/1.1 with peer/hostname verification. The worker is linked
to the coordinator; both trap exits, and the worker additionally monitors the
coordinator, including normal exit. Gun is linked to its owner worker with
`supervise=false`; there is no restart/reconnect, pooling, reuse or request sending.
Gun init registers its PID with the coordinator before networking so a crashed
startup cannot leave an untracked connection. Other Gun events use its defaults.

The current internal limit is **8 pending, active or closing leases combined per
context**, defined by `MAX_LEASES`; excess acquire fails immediately with
`capacity_exceeded`, without queuing. This is an implementation restriction, not
Python SDK behavior. Independent leases may connect concurrently. Each attempt
has a finite readiness timeout (internal argument, 1–30000 ms), with separate
AttemptRef/LeaseRef fencing; stale ready/release/cancel events cannot affect a
different attempt. A holder monitor cancels pending/active leases when it dies.
This is lease-holder cleanup, not yet HTTP request cancellation.

Release/cancel retain capacity until monitors confirm both worker and Gun death.
The worker uses `gun:shutdown/1` (also supported with `supervise=false`) and
observes termination, escalating to kill after one
second if necessary; coordinator also closes a tracked Gun if its worker dies.
One failure leaves other leases and independent contexts running. Internal
acquire/release/cancel are not public functions on `openai`; no public transport
options have been added. These guarantees cover connections, not future request,
SSE or WebSocket drivers.

| Contract | Erlang signatures and return variants | Python counterpart | Ownership and lifecycle |
|---|---|---|---|
| Client creation | `openai:new(Options) -> {ok, Client} \| {error, Error}` | `OpenAI(...)` | Local validation and a new coordinator/context; no DNS/TCP/TLS until needed. Independent clients have independent lifetimes. Creator death does not close Client. |
| Client overrides | `openai:with_options(Client, Options) -> {ok, Derived} \| {error, Error}` | `client.copy(...)` / `client.with_options(...)` | Immutable overrides, same coordinator/context, no connection or new coordinator. Precedence: request overrides → derived overrides → client defaults. Chaining inherits the parent's effective overrides. |
| Client close | `openai:close(Client) -> ok \| {error, Error}` | `client.close()` / context exit | Any process holding an original/derived handle may close the entire shared context. Repeated close is safe. Independent clients and the Gun application remain running. |
| Stream | `openai_stream:next(Stream) -> {ok, Event} \| eos \| {error, Error}`; `close(Stream) -> ok \| {error, Error}` | `next(stream)` / iteration; `stream.close()` | Stable process-backed handle, owned by the opening consumer. Owner-only reads, one active reader. Natural completion releases the request/lease; queued events and final snapshot remain until drained/closed as applicable. Repeated exhausted reads return `eos`, without another request. |
| Connection opening | Resource `connect(Client, Options) -> {ok, Connection} \| {error, Error}` | Resource `connect(...)` manager, followed by context entry | Returns after successful WSS connection. A separate driver owns session state; the opening consumer owns reads. Only methods present in the corresponding Python resource are promised. |
| Connection operations | Protocol module: `send(Connection, Event) -> ok \| {error, Error}`; `recv(Connection) -> {ok, Event} \| {error, Error}`; `recv_bytes(Connection) -> {ok, binary()} \| {error, Error}`; `parse_event(Data) -> {ok, Event} \| {error, Error}` | `connection.send/recv/recv_bytes/parse_event` | Any holder may send; only owner may read. `recv` and `recv_bytes` share one queue/reader and consume complete application messages, not frames. `parse_event/1` is pure and does not consume the queue. |
| Connection close | Protocol module: `close(Connection) -> ok \| {error, Error}`; `close(Connection, #{code => Code, reason => Reason}) -> ok \| {error, Error}` | `connection.close(code=1000, reason="")` | Any holder may close this session. Defaults: code `1000`, reason `<<>>`. Preserve peer close code/reason separately from requested close options; do not manufacture a received normal close when no close message arrived. |
| Page | `openai_page:items(Page) -> [Item] \| {error, Error}`; `has_next_page(Page) -> boolean() \| {error, Error}`; `get_next_page(Page) -> {ok, NextPage} \| {error, Error}` | Page items, `has_next_page()`, `get_next_page()` | Immutable value, no process, owner restriction or close. Loaded items survive client close. Fetching another page uses the originating context/effective request options, requires a live Client, and does no automatic prefetch. No continuation returns `kind => no_next_page` without a request. |
| Error | Operation failure: `{error, Error}`; required map fields: `kind`, `message` | `APIError`, status/connection/timeout/validation exceptions | Value without owner or lifecycle. Preserve available `status`, `request_id`, `headers`, `body`, `type`, `code`, `param`, `cause`. Keep non-JSON error bodies. Absent optional fields are omitted; explicit API null remains `null`. |

## Values, presence and serialization

An ordinary model-based Response is an opaque immutable **value**, without a
process. It retains API data, field-presence information, applicable model
descriptors and separate metadata. JSON objects decode to maps with binary keys,
text to UTF-8 binaries, arrays to lists, booleans to `true`/`false`, null to
`null`, and numbers to integers/floats. No atoms are created from external data.
Unknown fields are retained. JSON-native values, including date strings kept as
binaries, are an **Erlang adaptation**: Python `to_dict()` defaults to
`mode="python"` and can return objects such as `datetime`; types are not identical.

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

As in Python `with_options`, `default_headers`/`default_query` merge with inherited
custom values; `set_default_headers`/`set_default_query` replace those mappings.
Merge and replacement options for the same mapping are mutually exclusive.
An empty replacement clears that custom mapping, not necessarily SDK-generated
headers. Header merging/removal is case-insensitive. `omit` removal must survive
the full effective-options merge; dropping a tombstone early must not revive a
default. Not every nullable Python option permits clearing an inherited value.

| Helper/accessor | Success/error signature | Contract |
|---|---|---|
| Python `to_dict` | `openai_response:to_map(Response) -> map() \| {error, Error}`; `to_map(Response, Options) -> map() \| {error, Error}` | Model-based JSON-object data only; binary keys, including model-name aliases. Does not wrap arrays/scalars/binary/text into artificial maps. |
| Python `to_json` | `openai_response:to_json(Response) -> binary() \| {error, Error}`; `to_json(Response, Options) -> binary() \| {error, Error}` | UTF-8 JSON binary, with the same data/exclusion rules as `to_map`. |
| Top-level request ID | `openai_response:request_id(Response) -> binary() \| undefined \| {error, Error}` | Also accepts buffered binary/text/raw response wrappers; missing header returns `undefined`. |
| Response metadata | `openai_response:metadata(Response) -> map() \| {error, Error}` | Available HTTP `status`, `headers`, and `request_id` (binary or `undefined`); separate from API data. |
| Buffered body | `openai_response:body(Response) -> binary() \| {error, Error}` | Buffered binary/text payload or raw bytes; no implicit JSON encoding or streaming-body consumption. |
| Raw parsing | `openai_response:parse(Raw) -> {ok, Parsed} \| {error, Error}` | Parsed type follows the endpoint; preserve originating metadata when the result is a response wrapper. No new request. |
| Page metadata | `openai_page:metadata(Page) -> map() \| {error, Error}` | Metadata for this page's HTTP response; no network access. |
| Stream metadata | `openai_stream:metadata(Stream) -> map() \| {error, Error}` | Non-consuming HTTP metadata query by any holder; remains available after natural completion while the stream handle lives, even after the network request/lease is released. Return a closed error after explicit close or owner/client cleanup. |

Successful data/metadata accessors return their value directly; `parse/1` uses
the explicit `{ok, Parsed}` result shown above. Invalid handles/options,
wrong value kinds, alias collisions or unavailable serialization capabilities
return `{error, Error}`; unsupported options are never silently ignored. Loaded
Response/Page values remain usable after Client close; Stream metadata requires
its existing process and survives natural completion/network request release.
Only explicit close or owner/client cleanup ends that availability. No new
response process or model framework is implied.

Both serialization helpers default to `use_api_names => true`,
`exclude_unset => true`, `exclude_defaults => false`, `exclude_none => false`,
matching the Python helpers. `use_api_names => false` uses known model field
names, still as binaries. `exclude_unset => false` permits known missing-field
defaults to be included, without changing stored presence. `exclude_defaults`
compares with declared model defaults, even for explicitly supplied values.
`exclude_none` excludes null model fields according to model serialization rules;
it is not a global filter on arbitrary dictionary entries or array elements.
Unknown fields survive unless an applicable, supported exclusion rule says
otherwise. Alias collisions must not silently discard data.

Descriptors/defaults/aliases are added **with their resource implementations**.
Do not build the full schema catalog here, guess defaults from values, or claim
Pydantic completeness. If a requested capability needs unavailable descriptors,
return an explicit error. Python-object serialization mode and Pydantic-specific
`warnings` are unsupported; JSON-native serialization is the Erlang contract.
`to_json` defaults to `indent => 2`, as Python does; `indent => compact` adapts
Python `indent=None`, and non-negative integer indentation is supported by the
contract. JSON key order and byte-for-byte formatting parity are not promised.

Metadata uses case-insensitive `x-request-id` lookup and preserves repeated
headers as a list of binary name/value pairs. It never enters `to_map`/`to_json`.
Only the top-level HTTP Response/Page receives request metadata; nested objects
do not inherit request IDs. A similarly named field in the API body remains
ordinary API data. Each fetched Page has its own metadata. Stream metadata stays
outside event payloads; do not inject request IDs into every event. Endpoint
final-response wrappers may retain the originating stream metadata separately.

Buffered binary/text responses use opaque values retaining metadata; `body/1`
returns the payload binary. Text is UTF-8, binary content is arbitrary bytes.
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

Examples of future value/serialization interfaces (not implemented yet;
`default_headers` is outside the current Client option subset):

```erlang
Data = openai_response:to_map(Response),
error = maps:find(<<"missing_field">>, Data),
{ok, null} = maps:find(<<"nullable_field">>, Data),
Json = openai_response:to_json(Response, #{indent => compact}),
RequestId = openai_response:request_id(Response).
```

```erlang
Params = #{input => <<"Hello">>, metadata => null, temperature => undefined},
{ok, Derived} = openai:with_options(Client, #{
    default_headers => #{<<"X-Custom">> => omit}
}).
%% Sentinels above require documented support at those SDK positions.
```

## Cleanup and terminal outcomes

Client may be shared between processes and is not implicitly linked to its
creator. Callers must explicitly close contexts they no longer need, usually
with `try ... after`. Supervision is not garbage collection for forgotten live
contexts. Application shutdown initiates cleanup of **all** its contexts,
including forgotten live ones: reject new work, cancel pending/active operations,
close owned connections and release timers, monitors and retained snapshots.
Stopping one Client does not stop the application or unrelated clients.

Close uses cancellation with a finite deadline, not graceful draining by default.
For a live Client, `ok` confirms completed resource cleanup and coordinator
termination. The already-dead Client no-op above is the explicit exception:
its `ok` makes no historical cleanup claim. `{error, #{kind => timeout, ...}}`
does not: the context/resource remains closing and unavailable for new work,
while cleanup continues. Repeated close may wait for that cleanup and returns
`ok` once complete. A caller timeout does not reopen or abandon the resource.
Application shutdown also has a finite shutdown budget; forced termination is
not confirmation of completed graceful cleanup. Numeric deadlines and concrete
supervision mechanics must be verified in the relevant foundation task.

Any holder may close a Stream or Connection, including while its owner is
waiting for data. Owner death and client shutdown initiate their cleanup,
including naturally completed Stream processes retaining snapshots. Closing
one Stream cancels only its request, not neighboring requests on a shared
connection. Closing a Connection closes that session, not the Client.

Owner-only reads are an **Erlang adaptation**, not a Python ownership guarantee.
A non-owner read returns `kind => not_owner`; competing reads return
`kind => concurrent_read`. Ownership transfer is not promised. Operational
failures and access after close are normalized, never raw `noproc`/Gun exits.
After close, reads return `kind => closed`; the snapshot is no longer accessible.

Stream completion, premature EOF and failure are distinct. Deliver queued events
in endpoint-defined order before the terminal outcome; a failed outcome does
not become `eos`. Retain final results until explicit/owner/client cleanup;
partial snapshots are not completed responses. Endpoint helpers define their
own completion semantics without issuing a second request.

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

Python copies normally share the underlying HTTP client. The Erlang common
context/close policy is explicit; sharing HTTP transport alone does **not** prove
that Python closes every WSS session when an original/derived Client closes.
That comparative scenario remains required before WSS support. Owner monitoring,
application-shutdown cleanup and cross-process access rules are Erlang lifecycle
adaptations requiring implementation tests, not claims of Python parity.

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
