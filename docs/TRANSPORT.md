# Transport dependencies

Transport architecture, dependency ownership and developer build commands live
here. For public calls see [API.md](API.md), composed workflows
[HELPERS.md](HELPERS.md), and behavioral guarantees [CONTRACTS.md](CONTRACTS.md).

Gun **2.9.0** is the sole direct SDK transport dependency and starts with the `openai`
application. Application startup does not open network connections. The internal
SDK transport uses HTTPS by default. [Explicit HTTP](CONTRACTS.md#url-and-redirect-boundaries) uses direct Gun TCP with HTTP/1.1, port 80 by default and no TLS handshake. The pool separates schemes even at the same host and port. Both transports reuse connections and support lazy bodies and SSE. Stable Realtime additionally exposes direct verified WSS and raw messages.
HTTP/2 and WSS reconnect are opt-in. See [public contracts](CONTRACTS.md).
[Gun 2.9](https://ninenines.eu/docs/en/gun/2.9/guide/migrating_from_2.8/)
validates request targets and headers more strictly and checks the TLS origin
through a cleartext CONNECT proxy. Its defaults limit informational responses
and HTTP/2 pushes to eight each. The SDK parses SSE itself, so the new
`gun_sse_h` event limit does not apply. SOCKS remains disabled because fragmented
handshakes can crash Gun and crash reports can expose proxy credentials.

Gun **2.9.0** and Cowlib **2.24.0** are locked in `rebar.lock`. Cowboy **2.21.0** and Ranch
**2.4.0** are pinned only in the `test` profile for HTTPS/SSE/WSS fixtures;
fixtures explicitly start Cowboy with `application:ensure_all_started(cowboy)`.
Cowboy and Ranch are not required applications of `openai`. Rebar3 does not lock
non-default profile dependencies, so their exact versions are in `rebar.config`.

Responsibilities:

| Component | Responsibility |
|---|---|
| Client coordinator | Stores configuration and tracks leases, request admission and HTTP context lifecycle. Callbacks do not wait for network operations or process response payloads. |
| Connection worker | Remains the Gun owner and manages connection startup and cleanup. |
| WSS driver | A temporary root child owns one independent Realtime session, raw queues and receive/send waits. It reuses the connection worker/Gun outside the HTTP lease pool; opened sessions survive HTTP Client close. |
| Request driver | Sends a request and its redirect hops under one deadline, buffers responses, and coordinates cancellation and cleanup outside the coordinator. |

See [Public contracts](CONTRACTS.md) for lifecycle guarantees, limits, errors and
the target Realtime lifecycle. Future SDK SSE/WS behavior and full Python parity
are not implied by the transport fixtures.

Build and analyze the SDK or the test profile:

```sh
rebar3 compile
rebar3 check
rebar3 as test compile
rebar3 as test check
```
