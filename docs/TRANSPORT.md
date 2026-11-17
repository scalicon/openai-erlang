# Transport dependencies

Gun **2.8.0** is the sole SDK transport dependency and starts with the `openai`
application. Application startup does not open network connections. The intended
network policy is HTTPS (including SSE) and WSS; the SDK adapter is not yet
implemented.

Gun and Cowlib **2.22.0** are locked in `rebar.lock`. Cowboy **2.21.0** and Ranch
**2.4.0** are pinned only in the `test` profile for HTTPS/SSE/WSS fixtures;
fixtures explicitly start Cowboy with `application:ensure_all_started(cowboy)`.
Cowboy and Ranch are not required applications of `openai`. Rebar3 does not lock
non-default profile dependencies, so their exact versions are in `rebar.config`.

Build and analyze the SDK or the test profile:

```sh
rebar3 compile
rebar3 check
rebar3 as test compile
rebar3 as test check
```
