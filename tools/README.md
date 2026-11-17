# Inventory tooling

The tools require Erlang/OTP 27+ only. They do not import Python, run a Python
subprocess, install Python packages, use an API key or make network requests.
Tool modules are compiled in memory by escript and are not SDK runtime modules.

## Reference and generation

The current baseline is OpenAI Python SDK **v3.52.0**, commit
`311924f055110122991cc23b988a1836793551a1`. Obtain that exact source archive from
[upstream](https://github.com/openai/openai-python/archive/311924f055110122991cc23b988a1836793551a1.tar.gz)
and extract it under `_checkout/compatibility/`. No Python installation is
required. Do not place a Python checkout, runner or environment outside the
ignored directory, add it to Git, or include it in a package.

Run from the project root, using a **new** output directory:

```sh
escript tools/generate_api_inventory.escript \
  --reference _checkout/compatibility/openai-python-311924f055110122991cc23b988a1836793551a1 \
  --output _checkout/compatibility/inventory
```

Outputs are `inventory.json` (source declarations, imports, classes, signatures,
fields, wrapper assignments, resource graph, diagnostics and comparison with
`api.md`) and `inventory.md` (readable resource-method table). Inputs and output
are ordered deterministically and contain no wall-clock timestamp or absolute
source-root path. Each source file and `api.md` have SHA-256 content hashes.
The tool analyzes the supplied bytes; it does **not** authenticate an archive or
prove its Git commit. Verify the source origin before interpreting its report.
The pinned SHA manifest, cross-version diff and manual mappings are FND-0006.
This command never reads or overwrites mappings, statuses or existing output.

The full pinned run found 436 unique sync resource paths, the same 436 async
paths, 377 paths from `api.md`, and 59 additional source paths. Missing documented
methods or different sync/async paths fail the command. Source-only methods are
reported explicitly; they are not silently removed to match `api.md`.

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

Dynamic exports (`__getattr__`, wildcard imports), conditional declarations and
alternative class definitions generate explicit diagnostics. The pinned run has
135 such diagnostics (84 conditional declarations, 46 dynamic module exports,
three uninterpreted surface statements, one wildcard export and one alternative
class). These are **unresolved static-analysis areas**, not proof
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
  --reference _checkout/compatibility/openai-python-311924f055110122991cc23b988a1836793551a1
rebar3 compile
rebar3 check
```

The first command runs synthetic EUnit cases for lexical boundaries, indentation,
comments/docstrings, imports/re-exports, inherited aliases, overloads/defaults,
cycles, diagnostics, deterministic results, existing-output refusal and api.md
mismatches. Synthetic Python source exists only during tests under ignored
`_checkout/compatibility/inventory-tests/` and is deleted afterward. It is never
executed. The optional full-reference check asserts the pinned resource counts
and representative REST, streaming/helper, WebSocket and beta paths.

Rebar3 checks cover the SDK; the escript runner compiles tooling with warnings
reported as failures. Tooling-specific xref/Dialyzer validation is recorded in
the FND-0005 review evidence. OTP 27 and 29 have not been tested locally.

No Python tests or examples are run. The original `_client.py`, resources,
`_resource.py`, connection/helper definitions, `api.md`, README and generated
resource tests were inspected as source. They do not provide tests for this
Erlang-specific parser; its synthetic regression cases and the pinned full-tree
run provide that validation. Live behavioral comparison is a later harness task.

## Source notices

The implementation and synthetic tests are original SCALICON code, Apache-2.0.
Generated declarations originate from OpenAI Python SDK, Copyright 2026 OpenAI,
Apache-2.0; the source revision is given above. Generation extracts and
reorganizes declarations rather than copying upstream implementations. No
upstream NOTICE was found in that source archive. Preserve applicable source
notices and provide Apache-2.0 license text when distributing generated data.
Full reference output remains local for this task; SDK runtime code is unchanged.
