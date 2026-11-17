# Transport dependency

Gun is the sole SDK network client. FND-0003 adds the dependency only;
the HTTPS adapter, SSE driver, WSS integration and resource APIs remain
unimplemented. SDK requests and fixtures will use HTTPS, SSE over HTTPS and WSS.
Adding Gun does not itself enforce that URL or TLS policy.

## Version selection

Gun is pinned to **2.8.0** in `rebar.config`; `rebar.lock` records the resolved
packages and checksums. The [2026-11-09 upstream release notes](https://ninenines.eu/articles/cowboy-2.21.0/)
describe security and bug fixes and require OTP 27 or later, matching this
project's OTP 27/28/29 target. The [2.8 migration guide](https://ninenines.eu/docs/en/gun/2.8/guide/migrating_from_2.7/)
also documents HTTP/2 flow-control fixes and the new default 32768-byte
`max_header_list_size`. That default must be considered when the adapter and
its limits are implemented.

The lockfile resolves Cowlib to **2.22.0**. Gun 2.8.0 requires
Cowlib >= 2.22.0 and < 3.0.0 in its
[Hex metadata definition](https://github.com/ninenines/gun/blob/2.8.0/Makefile).
Both Gun and Cowlib use the ISC license; their distributed license notices
remain in the dependency packages. No upstream implementation is copied into
the SDK.

`openai.app.src` declares `gun` as a required application. Gun declares its own
TLS applications; `openai` does not yet call `ssl`, `public_key` or `crypto`
directly. Those applications are therefore started transitively rather than
duplicated in the SDK's application list. Application startup opens no network
connections. Cowboy and Ranch are not runtime dependencies of `openai`.
HTTP/3/QUIC dependencies are not included.

## Test server dependencies

FND-0004 adds Cowboy **2.21.0** and Ranch **2.4.0** only in the `test` profile.
The same [upstream release](https://ninenines.eu/articles/cowboy-2.21.0/)
requires OTP 27 or later and contains security and bug fixes. Cowboy's
[Hex dependency constraints](https://github.com/ninenines/cowboy/blob/2.21.0/Makefile)
accept Cowlib >= 2.22.0 and < 3.0.0 and Ranch >= 1.8.0 and < 3.0.0.
Both Gun and Cowboy use the existing Cowlib **2.22.0** runtime lock.

Rebar3 does not record non-default profile dependencies in the root
`rebar.lock`. Cowboy and its test-only Ranch dependency are therefore pinned
explicitly in `rebar.config`; the runtime lockfile is unchanged. These version
pins do not provide the checksum locking used for the runtime dependencies.
Cowboy and Ranch are ISC-licensed; their notices remain in the downloaded
packages.

Build test dependencies with `rebar3 as test compile`; analyze the SDK in that
profile with `rebar3 as test check`. Future fixtures must explicitly call
`application:ensure_all_started(cowboy)` and start TLS listeners with a trusted
test CA. Adding the dependency neither starts listeners nor implements
HTTPS/SSE/WSS fixtures. `openai.app.src` continues to require only
`kernel`, `stdlib` and `gun`.

On 2026-11-17, the test-profile build and both `rebar3 check` and
`rebar3 as test check` passed on OTP 28.5. Dialyzer analyzes the SDK modules
with the respective dependency applications in its PLT. Local smoke checks
verified that Cowboy/Ranch are absent from the default profile code path,
are not started by `openai` even in the test profile, and start successfully
when requested explicitly. The test-profile check verified all four dependency
versions, no Ranch listeners and that stopping Cowboy/Ranch leaves Gun running.
OTP 27/29 remain unverified. No network fixtures or baseline test suites are
added by FND-0004.

## Validation boundary

The target matrix is OTP 27/28/29. On 2026-11-17, `rebar3 compile` and
`rebar3 check` (xref and Dialyzer) passed on OTP 28.5. Dialyzer includes Gun,
Cowlib and the required OTP applications in the PLT and analyzes the SDK modules.
A local startup/shutdown smoke check verified the resolved versions, empty
Gun connection/pool supervisors and that stopping `openai` leaves Gun running.
OTP 27 and 29 are not locally installed and remain unverified. CI is deferred.

This dependency task does not verify HTTPS exchanges, TLS/hostname policy,
SSE/WSS behavior, connection ownership/routing, cancellation, retries or
backpressure. Those checks belong to the subsequent foundation tasks. No
OpenAI API call or Python comparison is needed for this dependency-only task.
