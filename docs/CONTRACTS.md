# Public contracts

Agreed design for implementation; these APIs are not implemented yet. Reference:
OpenAI Python SDK **v3.52.0**, commit `311924f055110122991cc23b988a1836793551a1`.
The comparison below is source review, not a completed behavioral comparison.
Names in the table describe future interfaces, not additional modules to create now.

Client, Stream, Connection and Page are opaque handles/values; their PID/map
representation is private. Error is a public, extensible map. Exported Erlang
types and specs will accompany implementation, rather than empty declarations.
Error `kind` is an atom and `message` is a UTF-8 binary. Page-specific
`next_page_info` data and detailed value/presence rules remain for later tasks.

| Contract | Erlang signatures and return variants | Python counterpart | Ownership and lifecycle |
|---|---|---|---|
| Client creation | `openai:new(Options) -> {ok, Client} \| {error, Error}` | `OpenAI(...)` | Local validation and a new coordinator/context; no DNS/TCP/TLS until needed. Independent clients have independent lifetimes. Creator death does not close Client. |
| Client overrides | `openai:with_options(Client, Options) -> {ok, Derived} \| {error, Error}` | `client.copy(...)` / `client.with_options(...)` | Immutable overrides, same coordinator/context, no connection or new coordinator. Precedence: request overrides → derived overrides → client defaults. Chaining inherits the parent's effective overrides. |
| Client close | `openai:close(Client) -> ok \| {error, Error}` | `client.close()` / context exit | Any process holding an original/derived handle may close the entire shared context. Repeated close is safe. Independent clients and the Gun application remain running. |
| Stream | `openai_stream:next(Stream) -> {ok, Event} \| eos \| {error, Error}`; `close(Stream) -> ok \| {error, Error}` | `next(stream)` / iteration; `stream.close()` | Stable process-backed handle, owned by the opening consumer. Owner-only reads, one active reader. Natural completion releases the request/lease; queued events and final snapshot remain until drained/closed as applicable. Repeated exhausted reads return `eos`, without another request. |
| Connection opening | Resource `connect(Client, Options) -> {ok, Connection} \| {error, Error}` | Resource `connect(...)` manager, followed by context entry | Returns after successful WSS connection. A separate driver owns session state; the opening consumer owns reads. Only methods present in the corresponding Python resource are promised. |
| Connection operations | Protocol module: `send(Connection, Event) -> ok \| {error, Error}`; `recv(Connection) -> {ok, Event} \| {error, Error}`; `recv_bytes(Connection) -> {ok, binary()} \| {error, Error}`; `parse_event(Data) -> {ok, Event} \| {error, Error}` | `connection.send/recv/recv_bytes/parse_event` | Any holder may send; only owner may read. `recv` and `recv_bytes` share one queue/reader and consume complete application messages, not frames. `parse_event/1` is pure and does not consume the queue. |
| Connection close | Protocol module: `close(Connection) -> ok \| {error, Error}`; `close(Connection, #{code => Code, reason => Reason}) -> ok \| {error, Error}` | `connection.close(code=1000, reason="")` | Any holder may close this session. Defaults: code `1000`, reason `<<>>`. Preserve peer close code/reason separately from requested close options; do not manufacture a received normal close when no close message arrived. |
| Page | `openai_page:items(Page) -> [Item]`; `has_next_page(Page) -> boolean()`; `get_next_page(Page) -> {ok, NextPage} \| {error, Error}` | Page items, `has_next_page()`, `get_next_page()` | Immutable value, no process, owner restriction or close. Loaded items survive client close. Fetching another page uses the originating context/effective request options, requires a live Client, and does no automatic prefetch. No continuation returns `kind => no_next_page` without a request. |
| Error | Operation failure: `{error, Error}`; required map fields: `kind`, `message` | `APIError`, status/connection/timeout/validation exceptions | Value without owner or lifecycle. Preserve available `status`, `request_id`, `headers`, `body`, `type`, `code`, `param`, `cause`. Keep non-JSON error bodies. Missing optional fields need not be present; detailed value/presence rules belong to FND-0009. |

## Cleanup and terminal outcomes

Client may be shared between processes and is not implicitly linked to its
creator. Callers must explicitly close contexts they no longer need, usually
with `try ... after`. Supervision is not garbage collection for forgotten live
contexts. Application shutdown initiates cleanup of **all** its contexts,
including forgotten live ones: reject new work, cancel pending/active operations,
close owned connections and release timers, monitors and retained snapshots.
Stopping one Client does not stop the application or unrelated clients.

Close uses cancellation with a finite deadline, not graceful draining by default.
`ok` confirms completed resource cleanup. `{error, #{kind => timeout, ...}}`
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
[errors](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_exceptions.py).
