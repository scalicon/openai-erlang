# openai-erlang

An unofficial OpenAI SDK for Erlang/OTP by SCALICON INC.

Under development. The current implementation is an OTP application skeleton
with an empty root supervisor and a public module without exported functions.
API requests, client contexts, streaming and realtime connections are not yet
implemented.

The agreed [public contracts](docs/CONTRACTS.md) describe the planned interfaces,
ownership and lifecycle; they do not imply implemented APIs.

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

The current skeleton has no test suites yet; meaningful coverage requires the
unit and Common Test cases added with each implementation task. No coverage
threshold is imposed on the empty skeleton.

## Start

```sh
rebar3 shell
```

The shell profile starts the application. From an Erlang node with the compiled
application on its code path, it can also be started explicitly:

```erlang
{ok, _} = application:ensure_all_started(openai).
```

Application startup does not open network connections.

## Development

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
