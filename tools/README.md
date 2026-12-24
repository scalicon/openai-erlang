# Inventory tooling

The tools require Erlang/OTP 27+ only. They do not import Python, run a Python
subprocess, install Python packages, use an API key or make network requests.
Tool modules are compiled in memory by escript and are not SDK runtime modules.

## Erlang style

Use a blank line between different functions and between attribute groups
(`module`, `moduledoc`, `behaviour`, includes, exports, exported types and types).
Keep related doc/spec/function together. Start every named-function and anonymous
fun clause body on a new line after `->`, including short results and delegates.
Do not automatically separate clauses of the same function or expand
case/receive/if branches.

Apply this layout recursively to owned Erlang sources under `src`, `test`,
`tools`, `include` and `examples`; do not maintain a fixed file list. Fixture/data
directories, captures, dependencies, `_build`, `_checkout` and bundled `rebar3`
are excluded. Local layout candidates must be regenerated from current sources;
verify unchanged token streams, comments/literals and protected hashes before
applying them.

erlfmt 1.9.0 preserves this layout; maintain it in new changes and run
`./rebar3 fmt` and `./rebar3 fmt --check` (100-character target width).
Dependencies, bundled rebar3, local experiments, generated/reference fixture files
and captured data are excluded from project formatting.

## Reference and generation

The current baseline is OpenAI Python SDK **v3.76.1**, commit
`81c165b9793f72bc6d5f1d55ba318b2adde8a27f`. Obtain that exact source archive from
[upstream](https://github.com/openai/openai-python/archive/81c165b9793f72bc6d5f1d55ba318b2adde8a27f.tar.gz)
and extract it under `_checkout/compatibility/`. No Python installation is
required. Do not place a Python checkout, runner or environment outside the
ignored directory, add it to Git, or include it in a package.

Run from the project root, using a **new** output directory:

```sh
escript tools/generate_api_inventory.escript \
  --reference _checkout/compatibility/openai-python-81c165b9793f72bc6d5f1d55ba318b2adde8a27f \
  --output _checkout/compatibility/inventory
```

Outputs are `inventory.json` (source declarations, imports, classes, signatures,
fields, wrapper assignments, resource graph, diagnostics and comparison with
`api.md`) and `inventory.md` (readable resource-method table). Inputs and output
are ordered deterministically and contain no wall-clock timestamp or absolute
source-root path. Each source file and `api.md` have SHA-256 content hashes.
The tool analyzes the supplied bytes; it does **not** authenticate an archive or
prove its Git commit. Verify the source origin before interpreting its report.
This command never reads or overwrites mappings, statuses or existing output.
All commands write only to an explicitly selected **new** directory under the
project's ignored `_checkout/`. Existing output, `..` traversal and symlink
components are rejected, including symlinks that point outside `_checkout/`.

Missing documented methods or different sync/async paths fail the command.
Source-only methods are reported explicitly rather than removed to match `api.md`.

## Reference manifest, diff and mappings

Generate an inventory and `reference.json` together from local source:

```sh
escript tools/generate_api_inventory.escript --manifest \
  --reference _checkout/compatibility/openai-python-81c165b9793f72bc6d5f1d55ba318b2adde8a27f \
  --version v3.76.1 --commit 81c165b9793f72bc6d5f1d55ba318b2adde8a27f \
  --source-url https://github.com/openai/openai-python/archive/81c165b9793f72bc6d5f1d55ba318b2adde8a27f.tar.gz \
  --output _checkout/reference-v3.76.1
```

The manifest records `format_version: 1`, `reference_version`, `commit_sha`,
`source_url`, `commit_verification: "unverified"`, per-file SHA-256 hashes,
`source_sha256` (hash of the canonical file/hash list), and `inventory_sha256`
(hash of the emitted inventory bytes). File hashes cover `src/openai/**/*.py`
and `api.md`; they exclude other repository files. Version, SHA and URL are
supplied claims. Reading and hashing source does not authenticate Git identity.
There are no timestamps or absolute source paths in generated records.

Compare two saved inventories, or audit a separate manual mappings file:

```sh
escript tools/generate_api_inventory.escript \
  --diff _checkout/reference-old/inventory.json _checkout/reference-new/inventory.json \
  --output _checkout/reference-diff
escript tools/generate_api_inventory.escript \
  --init-mappings --output _checkout/manual
escript tools/generate_api_inventory.escript \
  --check-mappings _checkout/reference-new/inventory.json _checkout/manual/mappings.json \
  --output _checkout/mappings-audit
```

`diff.json` has `format_version: 1` and separate `resources`, `async_resources`,
`modules` and `classes` sections: sorted `added`/`removed` identifiers and
`changed` records with `id`, `before`, `after`. Contracts include parameters,
required presence, defaults, annotations and overloads. Module/class sections
compare only existing imports, exports and declarations, including extracted
client fields, wrapper assignments and helpers. Source locations and hashes
are excluded from contract comparison. Entity ordering is normalized; parameter,
default-token, overload, decorator and base order is preserved. Rename is
removed/added. Diagnostics additions/removals and limitations are explicit;
unresolved constructs and behavioral changes are not resolved by this diff.

`--init-mappings` creates an empty `{"format_version":1,"entries":[]}`.
Edit that local file manually; for example, an unassigned mapping is:

```json
{"python":"responses.create","erlang":null,"phase":null,"status":null,"tests":null,"differences":null}
```

An assigned `erlang` value has `module`, `function` and `arity` (integer or
`null`). `phase`/`status` are strings or `null`; `tests`/`differences` are lists
of strings or `null`. Unassigned values do not establish implementation or test
coverage. Extra manual fields are allowed. Generation and audit never update
mappings. `mappings-report.json` lists sorted `missing_mappings` and
`stale_mappings`; missing/stale entries are findings, not command failures.
Invalid JSON, format versions, duplicate identities and malformed entries fail.

## Structural analysis contract

This is a declaration reader for the pinned source, **not a general Python AST
parser or interpreter**. It tokenizes identifiers, punctuation and quoted
strings; strips comments; tracks typed balanced brackets, logical lines and
indentation; and builds nested class/function/statement blocks. It does not
search for function names in raw text. Strings, including docstrings, remain
opaque tokens. It supports LF/CRLF, explicit line continuation, multiline and
triple-quoted strings, decorators, async definitions, overloads, inline
`pass`/`...`, nested annotations and defaults. Tabs, invalid delimiters, broken
strings, unsupported characters and nonempty inline declaration suites fail
with a source location. Python syntax and expression semantics are not validated
beyond this documented subset; function bodies are not interpreted.

It follows relative/absolute imports and re-exports, class bases, static
`property`/`cached_property` return annotations and named function aliases.
Resource traversal starts separately at `OpenAI` and `AsyncOpenAI` and preserves
definition provenance. Function parameters retain annotations, default tokens,
required presence, and positional/keyword separators; exact signature tokens
are also retained. Class fields, nested classes, constructors, private methods,
module functions/assignments, raw/streaming wrapper assignments and connection/
helper classes are cataloged separately. Their existence does not imply public
reachability or an Erlang mapping.

A root client resource declared as a plain attribute is unsupported. A plain
resource type annotation or direct constructor assignment is rejected with
`unsupported_resource_attribute`, including client, attribute, target and source
location. Ordinary scalar client attributes are unaffected.

Dynamic exports (`__getattr__`, wildcard imports), conditional declarations and
alternative class definitions generate explicit diagnostics. These are
**unresolved static-analysis areas**, not proof
of complete package-export/helper coverage. Original `__all__` expressions and
alternative class declarations are retained for review; wildcard imports are
not executed or dynamically expanded. Unsupported/unresolved resource edges,
resource cycles, ambiguous conditional resource classes, internal bases and
unsupported aliases fail instead of producing a successful partial resource
tree. Resource traversal supports one internal base per class; multiple internal
bases fail explicitly rather than approximating Python C3 MRO. The declaration
catalog retains all base expressions for helper/schema classes. Behavior and
external dependency members are outside this catalog's guarantees.
Review diagnostics and original definitions before claiming coverage or updating
the baseline. Source/signature comparison cannot establish behavior parity.

## Tests and checks

```sh
escript tools/test_inventory.escript
escript tools/test_inventory.escript \
  --reference _checkout/compatibility/openai-python-81c165b9793f72bc6d5f1d55ba318b2adde8a27f
rebar3 compile
rebar3 check
```

The first command runs synthetic EUnit cases for lexical boundaries, indentation,
comments/docstrings, imports/re-exports, inherited aliases, overloads/defaults,
cycles, diagnostics, deterministic results, existing-output refusal and api.md
mismatches. Synthetic Python source exists only during tests under ignored
`_checkout/compatibility/inventory-tests/` and is deleted afterward. It is never
executed. The optional full-reference check compares every sync/async resource
path with `tools/test/data/openai_v3_76_1_resource_paths.term`. The oracle is pinned
to v3.76.1 and checked independently against the earlier API table and upstream
source definitions; it is not regenerated by the test. A source-only replacement
regression verifies that unchanged counts cannot hide a changed path set.

Rebar3 checks cover the SDK; the escript runner compiles tooling with warnings
reported as failures. The tests do not execute Python or perform live behavioral
comparison.

## Local HTTP comparison

Saved-trace replay checks the original 3.52.0 capture and its hash. Only a
fresh comparison using the 3.76.1 source can establish behavior for this pin.

Run the Erlang buffered transport and pinned Python SDK 3.76.1 against independent
instances of the existing Cowboy fixture, using the full 200/401 captures and fake
keys. Requires the existing local reference checkout/venv and an ignored Python
adapter configured to require `openai.__version__ == "3.76.1"`. Keep any
earlier adapter with its original captures. No Python packages are installed
by this command:

```sh
escript tools/compare_http.escript \
  --reference _checkout/compatibility/openai-python-81c165b9793f72bc6d5f1d55ba318b2adde8a27f \
  --python _checkout/compatibility/reference-http-venv/bin/python \
  --adapter _checkout/compatibility/compare_http_3761.py \
  --output _checkout/http-scenarios/http-smoke-001
```

Run from the project root on OTP 27+. The tool invokes the existing
`rebar3 as test compile` and uses verified localhost HTTPS. An executable project-root
`./rebar3` takes precedence; otherwise rebar3 is found through PATH. If neither is
available, the tool returns `missing_rebar3`. The tool does not change PATH.
Python receives
argv through `spawn_executable`, without a shell. Process cleanup uses the host's
POSIX `kill` executable (macOS/Linux). The adapter has a 15-second deadline,
followed by TERM and bounded KILL escalation. Use a new output directory each run;
reports are confined to `_checkout/`, temporary CA/IPC/cache to `_checkout/tmp/`.

`--reference DIRECTORY` is mandatory; its location is not hardcoded. Missing or
non-source directories fail before fixtures start. Version 3.76.1 and the declared
commit remain pinned; there is no independent commit authentication.
Input to the adapter is a JSON file with `base_url`, `ca_file` and the supplied `reference`.
It must load that source's SDK, verify version 3.76.1 and use fake keys with retries
disabled. Output is JSON: `sdk_version` and two ordered `results` (`success`,
`invalid-key`), each with `scenario`, `status`, `headers` as binary-string pairs,
`body_base64` and `variant` (`raw_response` or `AuthenticationError`). The existing
local adapter implements this protocol; Python code remains outside Git.
Reference import/version/source failures use a `reference_error` field with one
of `import_failed`, `version_mismatch`, `source_mismatch`, not raw exception text.

`report.json` gives PASS/FAIL; `erlang.json`/`python.json` contain sanitized request
traces and response metadata, with separate full response body files. Failures
identify `stage` (`reference`, `fixture`, `erlang_request`, `adapter`, `comparison`)
and a safe reason, plus scenario/location/field or subprocess exit/timeout where
applicable, without child output
or Authorization values. Original Authorization is checked before redaction.
Nonzero exit, invalid protocol output and timeout fail the comparison.

The smoke checks method/path/raw query/request bytes, response status/bytes and
headers. Header names are case-normalized, fixture Host is replaced with a marker,
and response Date is explicitly marked dynamic; captured request IDs remain exact.
Request queries/bodies are empty in these two GET scenarios: nonempty encoding,
retries, streaming and public resource/error parity are not established.
401 compares the saved HTTP response despite Python raising AuthenticationError.
Reference version/source are checked by the adapter; the declared reference
commit is not independently authenticated.

Observed header differences are reported individually with actual safe values:
Python adds `accept-encoding`, `connection`, `user-agent`, and
`x-stainless-{arch,async,lang,os,package-version,raw-response,read-timeout,retry-count,runtime,runtime-version}`.
Erlang sends `content-length: 0` where Python omits it for the empty GET; only
that exact framing difference is allowed. `Accept` is set identically. Unknown
request-header differences fail, including unlisted `x-stainless-*` names.
Child runs omit inherited OpenAI API key, organization/project settings and debug
logging; the parent environment is unchanged. Response metadata beyond the selected
content/auth/request-ID headers is also
compared, with only Date normalized; duplicate response-header names are unsupported
and rejected. Existing SMOKE entries include scope, Python/Erlang contracts and
sources, reason, mapping, tests and status. Their categories distinguish Erlang
adaptations, temporary functional gaps and coverage limits. Raw transport results
are not classified as deviations of an unimplemented public resource API.
Metadata definitions have required fields and unique IDs; observed findings may
repeat an ID for different headers/scenarios.

HTTP tooling regression tests run separately, without Python or upstream source:

```sh
escript tools/test_http_comparison.escript
```

They reuse the test profile and local HTTPS fixture; allow loopback listeners.
Inventory tests and their runner remain independent.

The same command runs in Erlang CI and compares fresh Erlang 200/401 requests with
the **saved pinned Python trace**, without starting Python or needing a reference
checkout/venv. Offline PASS means agreement with that snapshot, not a run of the
current Python SDK. The result explicitly identifies this mode.

`tools/test/data/http_comparison/{python,report}.json` reuse the trace/report JSON
structures. They retain version, declared commit (unverified), recording provenance,
trace hash and capture hashes; bodies reuse `test/openai_http_SUITE_data/` unchanged.
They contain no workstation paths or credentials. The recorded Authorization was
verified before redaction; offline checks verify the active Erlang request and the
saved marker. Reference fixtures are read-only inputs: FAIL never refreshes them.
Any reference update requires explicit review.

## Source notices

The implementation and synthetic tests are original SCALICON code, Apache-2.0.
Generated declarations originate from OpenAI Python SDK, Copyright 2026 OpenAI,
Apache-2.0; the source revision is given above. Generation extracts and
reorganizes declarations rather than copying upstream implementations. No
upstream NOTICE was found in that source archive. Preserve applicable source
notices and provide Apache-2.0 license text when distributing generated data.
Full reference output remains local for this task; SDK runtime code is unchanged.
