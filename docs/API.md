# Public API reference

- [openai:new/1](#openainew1)
- [openai:with_options/2](#openaiwith_options2)
- [openai:close/1](#openaiclose1)
- [Options](#options)
- [TLS, proxy and redirects](#tls-proxy-and-redirects)
- [OpenAI and AsyncOpenAI](#openai-and-asyncopenai)
- [Error values](#error-values)

The implemented public API is `openai:new/1`, `openai:with_options/2` and
`openai:close/1`. Start the `openai` application first. Client creation and
option derivation do not open network connections. Public resource methods
are not available yet.

See [CONTRACTS](CONTRACTS.md) for shared lifecycle, cleanup guarantees and
Python compatibility rules, and [examples](../examples/README.md) for exact
compile/run commands. Client handles are opaque; do not inspect their fields.

## openai:new/1

Signature: `openai:new(openai:options()) -> {ok, openai:client()} | {error, openai:error()}`.

Validate options and create an independent Client context under the running
application. On success, the returned opaque handle may be used by different
processes. No network or credential callback is invoked.

```erlang
{ok, _} = application:ensure_all_started(openai),
{ok, Client} = openai:new(#{api_key => <<"fake-example-key">>}),
try
    ok
after
    ok = openai:close(Client)
end.
```

Errors include [option/credential errors](#options), `application_not_started`,
`client_start_failed` or `timeout` on startup failures.
Supervisor startup has no hard overall deadline; see the lifecycle contract.

## openai:with_options/2

Signature: `openai:with_options(openai:client(), openai:options()) -> {ok, openai:client()} | {error, openai:error()}`.

Return a derived handle with immutable overrides. It shares the original
context's lifecycle; it does not mutate the original or other derived handles.
`openai:with_options(Client, #{})` inherits effective options, subject to the
documented environment rules: custom headers are re-read, and absent/`null`
organization/project may read their environment again. This can change the
derived configuration or produce a validation error. API-key/base-URL environment
is not re-read. An explicit API key replaces an inherited binary or callback;
absent/`undefined` preserves it. See [Options](#options) and
[CONTRACTS](CONTRACTS.md#supported-client-lifecycle).

```erlang
{ok, Client} = openai:new(#{api_key => <<"fake-example-key">>}),
try
    {ok, Derived} = openai:with_options(Client, #{base_url => <<"https://example.com/v1">>}),
    ok = openai:close(Derived)
after
    ok = openai:close(Client)
end.
```

Errors include `invalid_argument` for an invalid handle/value,
`unsupported_option`, `closed` for an unavailable context, and normalized
`timeout`/`internal_error` failures. No callback is evaluated here.

## openai:close/1

Signature: `openai:close(openai:client()) -> ok | {error, openai:error()}`.

Close the shared HTTP context through any original or derived handle.
Repeated close of a completed context safely returns `ok`. For an active
context, `ok` confirms resource cleanup and coordinator termination; for an
already dead context it is a no-op without historical cleanup confirmation.
See [CONTRACTS](CONTRACTS.md#supported-client-lifecycle) for concurrent close,
failure and application shutdown semantics.

Example: `ok = openai:close(Client)` (also used in every `try/after` above).

An invalid handle returns `invalid_argument`. Timeout errors distinguish
`phase => acceptance, close_state => unconfirmed` from
`phase => termination, close_state => closing`. Timeout does not confirm
cleanup. Active-close failures may return `closed` or `internal_error`.

## Options

Options are maps with only the atom keys below. Unknown or binary keys return
`unsupported_option`; invalid values or a non-map return `invalid_argument`.

The SDK owns its Gun transport context. Supplying an existing HTTP client via
`http_client` is unsupported in both `new/1` and `with_options/2`, including
`undefined`/`null`, and returns `unsupported_option`. This differs from Python
[`OpenAI(http_client=...)`](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_base_client.py).
Shared lifecycle/reuse cover only those behaviors, not client injection or full
HTTPX configuration parity. See [transport scope](CONTRACTS.md#http-client-and-transport-configuration).

| Key | Accepted value | `new/1` default | `with_options/2` when absent/`undefined` |
|---|---|---|---|
| `api_key` | Nonempty UTF-8 binary without NUL/CR/LF, or `fun(() -> binary())` returning such a key | Read `OPENAI_API_KEY` once | Preserve the inherited key or callback |
| `base_url` | Absolute HTTPS URL with nonempty host, valid port and no userinfo/query/fragment | Read `OPENAI_BASE_URL`, otherwise `<<"https://api.openai.com/v1">>` | Preserve the inherited URL |
| `data_residency` | `<<"global">>`, `<<"us">>`, `<<"eu">>`, `<<"ae">>`, `<<"au">>`, `<<"in">>`, `<<"jp">>`, `null` or `undefined` | Absent/`null`/`undefined`: no region selection | Preserve URL when absent/`null`/`undefined`; a region replaces it |
| `organization` | UTF-8 binary without NUL/CR/LF (including empty), `null` or `omit` | Read `OPENAI_ORG_ID` for absent/`undefined`/`null`; otherwise use the explicit value | Inherit; an inherited `null` reads environment again |
| `project` | Same values as `organization` | Read `OPENAI_PROJECT_ID` for absent/`undefined`/`null`; otherwise use the explicit value | Inherit; an inherited `null` reads environment again |
| `default_headers` | Ordered `{binary(), binary() \| omit \| undefined}` pairs | Merge `OPENAI_CUSTOM_HEADERS` with explicit pairs | Merge inherited pairs and re-read header environment |
| `set_default_headers` | Same header pairs, only in `with_options/2` | Rejected with `unsupported_option` | Replace inherited custom pairs; header environment still applies |
| `default_query` | Map with binary keys and supported query values | Empty map; no query environment variable | Shallow merge with inherited query |
| `set_default_query` | Same query map, only in `with_options/2` | Rejected with `unsupported_option` | Replace the whole inherited query |
| `follow_redirects` | Boolean | `true`, matching the Python SDK wrapper | Preserve inherited value |
| `max_redirects` | Nonnegative integer | `20` | Preserve inherited value |
| `tls` | Typed TLS map; see below | System trust, subject to certificate environment | Preserve loaded settings; an explicit map replaces TLS settings |
| `trust_env` | Boolean | `true` for certificate environment | Preserve; changing it resolves TLS settings again |
| `proxy` | `null`, HTTPS binary URL or typed proxy map | `null` (direct) | Preserve; `null` selects direct transport |
| `timeout` | Nonnegative integer milliseconds, `null`, or a complete phase map | `#{connect => 5000, read => 600000, write => 600000, pool => 600000}` | Preserve inherited value |
| `total_timeout_ms` | Nonnegative integer milliseconds or `null` | `null` (disabled) | Preserve inherited value |

At `new/1`, an absent or `undefined` key uses environment fallback. An explicit
valid binary or callback takes precedence; an invalid explicit value fails
without fallback. Missing environment credentials return `missing_credentials`;
an empty or invalid environment value returns `invalid_argument`.
`with_options/2` never re-reads the API-key environment. `null` and `omit` are
not supported whole-option values except for the documented organization/project
and data_residency rules below, or `proxy`, `timeout` and `total_timeout_ms` with `null`.
The URL policy is a current implementation restriction.

`timeout` maps require exactly `connect`, `read`, `write` and `pool`; all values
are nonnegative integer milliseconds or `null` (`openai:duration_ms()`).
The complete value has type `openai:timeout()`. A scalar supplies all four phase
values; a map replaces the whole value. `null` disables phase timers, while
`undefined` inherits. `total_timeout_ms` is a separate Erlang extension and is
disabled by default; a scalar `timeout` does not create a total deadline.
Pool waiting is inapplicable because capacity refusal is immediate. Write-timeout
guarantees through HTTPS CONNECT remain unverified. See the detailed
[timeout contract](CONTRACTS.md#http-timeouts) and Python
[`OpenAI` / `AsyncOpenAI` timeout counterpart](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_constants.py).

For example, create with `openai:new(#{api_key => Key, timeout => 10000})`, then
derive with `openai:with_options(Client, #{timeout => null, total_timeout_ms => 30000})`.
The first sets phase limits without a total cap; the derived handle instead has
only a total cap. Neither call sends a request. Close the shared Client in `after`.

`organization` supplies the OpenAI-Organization header. Python counterpart:
[`OpenAI(organization=...)` and `copy(organization=...)`](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_client_auth.py).
Construction accepts an empty binary as an empty header; copy treats it, `null`
and `omit` as inheritance. See the [organization contract](CONTRACTS.md#organization)
for environment, omission and header precedence details.

`project` independently supplies OpenAI-Project with the same construction/copy
rules, using `OPENAI_PROJECT_ID`. Python counterpart:
[`OpenAI(project=...)` and `copy(project=...)`](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_client_auth.py).
See the [project contract](CONTRACTS.md#project) for detailed rules and differences.

```erlang
{ok, Client} = openai:new(#{
    api_key => <<"fake-key">>, organization => <<"org-example">>, project => <<"proj-example">>
}),
try
    {ok, Derived} = openai:with_options(Client, #{project => <<"proj-other">>}),
    ok = openai:close(Derived)
after
    ok = openai:close(Client)
end.
```

For `base_url`, `new/1` uses an explicit value first, then `OPENAI_BASE_URL`
when absent/`undefined`, then the standard URL when the variable is unset.
An invalid explicit URL never falls back; an empty or invalid environment URL
returns `invalid_argument`. `with_options/2` inherits the effective URL without
reading environment again. Request paths add a missing trailing slash to the
base path, preserving existing slashes and percent-encoded segments. Unlike
Python's URL object and mutable setter, Erlang stores a binary and uses
immutable overrides; the stored binary need not end in `/`.

`data_residency` selects a named HTTP endpoint before environment fallback;
it cannot be combined with explicit `base_url`, including `null`. `base_url =>
undefined` means absent and does not conflict. A later `with_options` may replace
the selected URL explicitly. Python counterpart:
[`OpenAI(data_residency=...)` / `with_options(data_residency=...)`](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_data_residency.py).
See the [detailed HTTP residency contract](CONTRACTS.md#http-data-residency).
Endpoint selection does not certify where data is processed or stored.

```erlang
{ok, Regional} = openai:new(#{api_key => <<"fake-key">>, data_residency => <<"eu">>}),
try
    {ok, Global} = openai:with_options(Regional, #{data_residency => <<"global">>}),
    ok = openai:close(Global)
after
    ok = openai:close(Regional)
end.
```

`default_headers` uses ordered binary pairs. Copy merges them; `set_default_headers`
replaces them. `OPENAI_CUSTOM_HEADERS` is read at construction and copy; request
headers override defaults within the supported transport rules. For validation,
casing, parsing and `omit`/`undefined` rules, see
[header serialization](CONTRACTS.md#request-serialization).
Authorization overrides use the same merge and produce at most one header.
Explicit request omission can suppress it; Client-only omission may return
`missing_credentials`. Bearer callbacks still run when headers override or remove
Authorization. See the contract for these distinctions and safe failure behavior.

```erlang
{ok, Client} = openai:new(#{
    api_key => <<"fake-key">>, default_headers => [{<<"X-Example">>, <<"base">>}]
}),
try
    {ok, Merged} = openai:with_options(Client, #{
        default_headers => [{<<"X-Example">>, <<"derived">>}]
    }),
    {ok, Replaced} = openai:with_options(Merged, #{set_default_headers => []}),
    ok = openai:close(Replaced)
after
    ok = openai:close(Client)
end.
```

`default_query` supplies binary-key map defaults. `with_options` shallow-merges
them; `set_default_query` replaces them (`#{}` clears them). Request query has
precedence. Python counterparts are pinned
[`OpenAI(default_query=...)` and `copy(default_query=... / set_default_query=...)`](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/lib/_client_auth.py).
See the [detailed query contract](CONTRACTS.md#http-query-defaults-and-encoding)
for encoding, nested values, omission and ordered-pair differences.

```erlang
{ok, _} = application:ensure_all_started(openai),
{ok, Client} = openai:new(#{
    api_key => <<"fake-example-key">>, default_query => #{<<"limit">> => 20}
}),
try
    {ok, Merged} = openai:with_options(Client, #{
        default_query => #{<<"limit">> => 5, <<"tag">> => [<<"example">>]}
    }),
    {ok, Replaced} = openai:with_options(Merged, #{set_default_query => #{}}),
    ok = openai:close(Replaced)
after
    ok = openai:close(Client)
end.
```

This creates and closes handles only; it sends no requests.

A binary is a ready key value; a callback provides the value later:

```erlang
BinaryOptions = #{api_key => <<"fake-example-key">>},
CallbackOptions = #{api_key => fun() ->
    <<"fake-example-provider-key">>
end}.
```

Pass either map to `openai:new/1` or `openai:with_options/2`.
A callback is stored without evaluation by both Client functions. Evaluation
occurs only for a Bearer-authenticated request, before connection checkout.
It must return a valid binary key. Failure is normalized as
`credential_provider_failed` without environment fallback or revealing the
exception reason, stack or value. There is no public request method yet;
the callback example therefore demonstrates creation only. Callback lifecycle
and the difference from Python's mutable last-key property are described in
[CONTRACTS](CONTRACTS.md#supported-client-lifecycle).

## TLS, proxy and redirects

The SDK still owns Gun; these options do not inject an HTTP client. Python
counterparts are
[`DefaultHttpxClient` / `DefaultAsyncHttpxClient`](https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/_base_client.py).

```erlang
{ok, Client} = openai:new(#{api_key => <<"fake-key">>, trust_env => false}),
try
    {ok, Derived} = openai:with_options(Client, #{
        follow_redirects => false,
        max_redirects => 3,
        proxy => #{url => <<"https://localhost:8443">>,
                   auth => {<<"fake-user">>, <<"fake-password">>}}
    }),
    ok = openai:close(Derived)
after
    ok = openai:close(Client)
end.
```

This example creates and closes handles without connecting to a proxy. Public
resource methods are not available yet. Redirect following defaults to `true`;
disabling it returns the original response. The hop limit is independent of
retries; HTTPS downgrade is rejected.

`tls` accepts one of `cacerts => [DERBinary]`, `cacertfile => PEMPathBinary` or
`capath => DirectoryBinary`; omitting all three selects system trust.
Client certificates use both `certfile` and `keyfile` (PEM path binaries), with
optional `password => Binary` for an encrypted key. Files are loaded at
construction or explicit TLS replacement; malformed/unreadable material returns
`invalid_argument` without its contents. Peer and hostname verification cannot
be disabled. For example, with existing PEM files:

```erlang
{ok, Client} = openai:new(#{api_key => <<"fake-key">>, trust_env => false,
    tls => #{cacertfile => <<"local-ca.pem">>,
             certfile => <<"client-cert.pem">>, keyfile => <<"client-key.pem">>}}),
try ok after ok = openai:close(Client) end.
```

Explicit CA settings take precedence over `SSL_CERT_FILE`, then `SSL_CERT_DIR`,
then system trust. `trust_env => false` ignores certificate environment. An
empty copy inherits the loaded configuration; explicit `tls` or `trust_env`
resolves it again. System trust is loaded lazily at connection time.

The proxy map accepts `url`, optional `auth => {UserBinary, PasswordBinary}`,
ordered binary `headers` pairs and a separate `tls` map for proxy verification
or its client certificate. Proxy URL userinfo is also supported; explicit `auth`
wins. Target TLS settings never become proxy TLS settings. HTTP/SOCKS proxies
and proxy-environment/NO_PROXY handling remain unsupported; `trust_env` currently
affects certificate settings only. This is not full HTTPX configuration parity.

See [transport contracts](CONTRACTS.md#https-transport-settings) for credential
isolation, CA-directory differences, cleanup and compatibility limits.

## OpenAI and AsyncOpenAI

Python `OpenAI` and `AsyncOpenAI` map to one Erlang Client; there is no separate
AsyncClient. A synchronous call waits for its result in the calling process.
Concurrent requests run in separate Erlang processes sharing a Client as allowed
by its lifecycle contract. A sync/async mapping records matching verified behavior,
not two separate implementations. A runnable example of concurrent public requests
will accompany the first implemented public resource method.

## Error values

Errors are extensible maps with `kind` (atom) and `message` (UTF-8 binary).
Optional diagnostic fields include `operation`, `phase`, `close_state` and
`cause`; callers must tolerate extra fields. Match the fields needed, rather
than requiring an exact map. Controlled SDK errors do not include credentials;
avoid printing handles, configuration or arbitrary callback data.

```erlang
case openai:new(#{api_key => <<>>}) of
    {error, #{kind := invalid_argument}} -> ok;
    {ok, Client} -> openai:close(Client)
end.
```
