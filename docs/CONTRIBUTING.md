# Contributing

Scalicon maintains OpenAI Erlang SDK. We welcome bug reports, feature requests,
documentation improvements and pull requests. Maintainers review issues and
proposed changes, work with contributors on corrections, and merge suitable
contributions. Review and merge decisions consider correctness, compatibility,
maintainability and project scope.

## Reporting bugs and requesting features

Search [existing issues](https://github.com/scalicon/openai-erlang/issues) first.
Use the bug report or feature request form when opening a new issue.

For a bug, provide the SDK version or commit, Erlang/OTP version, operating
system, a minimal reproducer, and the expected and actual results. Include the
HTTP status and request ID when available. Remove API keys, authorization
headers, webhook secrets and private data from code, logs and captures.

Distinguish an SDK problem from an API rejection or account-access restriction
when possible. OpenAI service availability, permissions and billing are managed
by OpenAI; this repository maintains the Erlang client.

## Preparing a pull request

For a substantial API or architecture change, open an issue to discuss the
approach before implementation. Small fixes and documentation corrections can
be proposed directly.

1. Fork the repository and create a branch for your change.
2. Keep the change focused and explain the problem and resulting behavior.
3. Add meaningful regression coverage for behavior changes. Prefer deterministic
   local fixtures; ordinary development checks do not require an OpenAI API key.
4. Keep [API documentation](API.md), [helpers](HELPERS.md),
   [compatibility contracts](CONTRACTS.md), [API mapping](PYTHON-ERLANG-API-MAPPING.md)
   and affected [examples](../examples/README.md) consistent with the change.
5. Describe compatibility impact, verification results and checks not performed
   in the pull request. A draft pull request is welcome for work in progress.

Use descriptive names and follow the surrounding Erlang style. Preserve resource
ownership, cleanup, request precedence and public return contracts unless a
contract change has been agreed. Explain intentional differences from the
behavioral reference documented in [README](../README.md#compatibility).

## Development checks

Use Erlang/OTP 27 or later and rebar3. Run commands from the repository root.
CI checks OTP 27, 28 and 29.

Unicode filesystem paths require UTF-8 filename mode. If
`file:native_name_encoding/0` returns `latin1`, use `+fnu` when Unicode paths are
needed. ASCII paths work without it. If the VM already reports `utf8`, no extra
configuration is required. The full test suite includes a Unicode filesystem
regression, so CI explicitly sets `ERL_FLAGS: "+fnu"` for the entire job.

Format changed Erlang files with `rebar3 fmt`. To run the full checks locally:

```sh
# Needed for Unicode paths only if the VM otherwise selects latin1.
export ERL_FLAGS="${ERL_FLAGS:-} +fnu"
rebar3 fmt --check
rebar3 as test do check, ct
escript tools/test_inventory.escript
escript tools/test_http_comparison.escript
```

The `check` alias runs xref and Dialyzer. Run checks relevant to your change and
report their actual results. A documentation-only change can be verified with
Markdown, links and static example checks; explain when code checks were not run.

Live API requests are separate from local tests. They can incur charges or
create remote resources. Do not put real credentials or private captures in a
pull request. Keep local reference checkouts and audit artifacts under the
ignored `_checkout/` directory.

## Build and verify HexDocs

From the repository root, use Erlang/OTP 28, Git and rebar3. The ExDoc plugin includes its executable. No separate Elixir installation is needed.

```sh
export ERL_FLAGS="${ERL_FLAGS:-} +fnu"
escript tools/hexdocs.escript prepare
rebar3 hex build docs
escript tools/hexdocs.escript check
escript tools/hexdocs.escript test-checker
```

Open `doc/index.html` in a browser. The archive is under `_build/default/lib/openai/hex/`. Preview links use the checkout's HEAD. Leave `RELEASE_TAG` unset for previews.

Add new guides to the [documentation index](README.md) and to both `extras` and `groups_for_extras` in [tools/hexdocs.config](../tools/hexdocs.config). Keep the API reference and mapping last. The preparation step writes the generated configuration to `_build/hexdocs.config`. Only the release workflow publishes the package and documentation.

## Review and maintenance

The Scalicon Erlang SDK maintainers review contributions. They may request
changes or discuss an alternative approach before merging. Not every feature
request or pull request will fit the project scope.

By contributing, you agree that your contribution is provided under the
repository's [Apache-2.0 license](../LICENSE.md).
