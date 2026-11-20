# Client examples

Run from the repository root with Erlang/OTP 27+ and rebar3. These examples use
fake keys and only public Client functions; they make no network requests.
No environment key is required. Each example closes its Client in `try/after`.

```sh
rebar3 compile
mkdir -p _checkout/tmp/client-examples
erlc -Werror -o _checkout/tmp/client-examples examples/api_key.erl examples/api_key_provider.erl
erl -noshell -pa _build/default/lib/*/ebin -pa _checkout/tmp/client-examples -s api_key run -s init stop
erl -noshell -pa _build/default/lib/*/ebin -pa _checkout/tmp/client-examples -s api_key_provider run -s init stop
```

If rebar3 is available only as a local executable, use `./rebar3 compile`.
Compiled examples stay in the ignored directory; dependencies come from the
existing rebar3 build.

- [api_key.erl](api_key.erl): supply a ready binary key, derive immutable options, and close
  the shared context through the derived Client; repeated close is safe.
  Explicit `base_url` overrides environment; the derived URL changes only that
  handle's options, without opening a connection or re-reading URL environment.
  The same example merges `default_headers` and replaces them with
  `set_default_headers`; custom-header environment is read at creation/copy.
  It also supplies `default_query`, merges an override and resets it with
  `set_default_query`; query defaults have no environment variable. The example
  creates/closes handles only; query transmission awaits a public resource API.
- [api_key_provider.erl](api_key_provider.erl): supply a user callback. Creating
  the Client does not evaluate it. Actual key retrieval during a request will
  be demonstrated when a public resource API is available.

See the [API reference](../docs/API.md) and [contracts](../docs/CONTRACTS.md).
