# openai-erlang

An unofficial OpenAI SDK for Erlang/OTP by SCALICON INC.

[Lazy HTTP bodies](docs/API.md#lazy-http-bodies) support pull byte/text/line
iteration, cached resource parsing and explicit release; see the
[local example](examples/http_body.erl).

Under development. Public Client lifecycle and buffered request/verb functions,
retries/timeouts, sequential HTTP/1.1 reuse and buffered Responses create/retrieve/delete,
cancel, compact and input-token count are implemented.
Stable Realtime supports direct WSS opening and raw text/binary exchange;
see [Realtime API](docs/API.md#realtime-raw-wss) and the
[local example](examples/README.md#local-raw-realtime-wss).
Responses create/retrieve also support pull-based SSE and high-level
[stream helpers](docs/API.md#responses-sse-streams).
Chat Completions supports buffered create/retrieve/update/delete, raw chunk
streams and typed high-level [Chat helpers](docs/API.md#chat-completions).
Chat lists/messages and Responses input items support immutable
[Pages and lazy traversal](docs/API.md#pagination-and-list-resources).
[Models, Embeddings, Moderations and Files](docs/API.md#basic-resources) include
buffered/raw/lazy HTTP Body modes, file content and processing wait.
[Audio, Images, Uploads and Videos](docs/API.md#media-resources) reuse the same
pipeline, including media SSE and sequential upload/poll helpers. Retired video
and image-variation endpoints retain the pinned request contract; local coverage
does not establish availability of those services.
[Batches, fine-tuning and Vector Stores](docs/API.md#batches-fine-tuning-and-vector-stores)
support normal/raw/Body results through the same pipeline, including finite
schemas and vector-store poll/upload helpers with explicit remote ownership.
[Platform resources](docs/API.md#platform-resources) include Completions,
Containers, Conversations, Decisions, Evals, Live/Realtime HTTP signaling,
Skills, Safety and provenance checks. [Organization administration](docs/API.md#organization-administration)
adds143 admin-only methods through the same Client/Response/Page/Body.
Typed Realtime events, reconnect and the
remaining resource namespaces are not implemented; client creation does not
open network connections.

Local [webhook signature verification](docs/API.md#webhooks) uses `webhook_secret`
and `openai_webhooks:verify_signature/3,4`, including after HTTP Client close.
It makes no network request; `unwrap` and webhook event models are not implemented.

HTTP [provider authentication](docs/API.md#http-providers) supports supplied
Vertex/Bedrock bearer credentials, Bedrock SigV4 and native AWS/Google credential subsets implemented in Erlang/OTP.
[Subject workload authentication](docs/API.md#subject-workload-authentication)
provides lazy exchange/cache and an explicitly owned shared Auth. Native discovery,
Protected HTTP X.509 and lazy GCP/Azure subject descriptors are available;
executable discovery, MFA and provider/workload WSS integration remain incomplete.

See [public contracts](docs/CONTRACTS.md) for the supported client options and
lifecycle, and the agreed future resource/value interfaces.
The [pinned Python → Erlang API mapping](docs/PYTHON-ERLANG-API-MAPPING.md)
lists implemented methods, signatures, parameters, results and explicit gaps.

## Requirements

Erlang/OTP 27 or later and rebar3. The minimum is enforced by rebar3 and provides
the built-in stdlib `json` module and native documentation attributes.
The target validation matrix is OTP 27/28/29.

## Build

```sh
rebar3 compile
```

## Analysis and coverage

```sh
rebar3 check
rebar3 coverage
```

`check` runs xref and Dialyzer. `coverage` runs EUnit and Common Test, then
produces the cover report under `_build/test/cover/`. Coverage instrumentation is
enabled only in the test profile. Individual commands are also available:

```sh
rebar3 eunit
rebar3 ct
rebar3 cover
```

Client lifecycle and Cowboy HTTPS connection tests run with `rebar3 as test ct`.
Resource/API coverage will grow with their implementations; no coverage threshold
is imposed.

## Start

See the [public API reference](docs/API.md) and [runnable examples](examples/README.md).

```sh
rebar3 shell
```

The shell profile starts the application. From an Erlang node with the compiled
application on its code path, it can also be started explicitly:

```erlang
{ok, _} = application:ensure_all_started(openai).
```

Application startup does not open network connections.

```erlang
{ok, Client} = openai:new(#{api_key => <<"your-api-key">>}),
try
    {ok, Derived} = openai:with_options(Client, #{base_url => <<"https://example.com/v1">>}),
    ok = openai:close(Derived)  % Closes the shared context, including Client.
after
    openai:close(Client)        % Repeated close is safe.
end.
```

See the [current supported options table](docs/API.md#options) for atom keys,
defaults and override rules. Unsupported keys return an error.
API keys may be ordinary binaries or zero-arity callbacks returning binaries;
avoid logging full handles/configuration. See [contracts](docs/CONTRACTS.md) for
callback lifecycle, environment fallback and HTTPS URL restrictions.

## Development

Format project Erlang code with erlfmt (target width: 100 characters):

```sh
./rebar3 fmt
./rebar3 fmt --check
```

New changes must pass `fmt --check`, which checks without writing files.
Formatting excludes dependencies, local experiments, bundled rebar3 and data fixtures.

The SDK, tests, examples and tooling use Erlang/OTP and escript.
Gun is the runtime transport dependency; Cowboy is used only in the test profile.
See [Transport dependencies](docs/TRANSPORT.md) for version pins and commands.

Local planning documents and upstream compatibility experiments belong in
`_checkout/`, which is ignored by Git and excluded from published artifacts.
Python SDK checkouts and comparison runners may exist only there; Python is not
a dependency of the tracked project or its ordinary build and tests.

Implement one API operation or foundation task at a time, including its tests and
documentation. Review the complete diff before creating a commit.

Offline [inventory tooling](tools/README.md) reads pinned Python SDK source
without executing Python and compares the resource graph with `api.md`.
Its declaration catalog and diagnostics do not imply implemented SDK coverage.

## License

Apache-2.0. See [LICENSE.md](LICENSE.md).
