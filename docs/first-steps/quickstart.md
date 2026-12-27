# Quickstart

Send a prompt from an Erlang application and print the text returned by the Responses API. You'll need Erlang/OTP 27 or later and an [OpenAI API key](https://platform.openai.com/api-keys) for a project with access to the model.

## Install the SDK

The [Hex package](https://hex.pm/packages/openai_erlang) is `openai_erlang`. Its OTP application is `openai`. Choose the entry for your build tool and keep your existing dependencies.

### rebar3

In `rebar.config`, use the application name with a package alias.

```erlang
{deps, [{openai, {pkg, openai_erlang}}]}.
```

### Erlang.mk

Set the dependency before `include erlang.mk`. Erlang.mk takes the release number before the Hex package name.

```makefile
DEPS += openai
dep_openai = hex 0.2.0 openai_erlang
```

### Mix

Add this entry to the list returned by `deps/0` in `mix.exs`.

```elixir
{:openai, "~> 0.2", hex: :openai_erlang}
```

The Mix requirement allows stable releases from `0.2.0` up to, but excluding, `1.0.0`. Commit your project's lockfile to keep builds reproducible.

## Setup

In an Erlang OTP project, add `openai` to the existing `applications` list in `src/your_app.app.src`. For an application that otherwise depends only on Kernel and STDLIB, the entry looks like this:

```erlang
{applications, [kernel, stdlib, openai]}
```

Set `OPENAI_API_KEY` in the environment of the Erlang node before starting it. For a local Bash session, read it without echoing it or putting it in shell history.

```bash
read -rs -p 'OpenAI API key: ' OPENAI_API_KEY
echo
export OPENAI_API_KEY
```

When your application starts with its dependencies, the SDK is ready. In a standalone Erlang session, start it once before making calls.

```erlang
{ok, _} = application:ensure_all_started(openai).
```

## Send your first request

Save this module as `src/quickstart.erl` in your project. The client reads the key from the environment. The helper collects text across the response's output messages.

```erlang
-module(quickstart).
-export([run/0]).

run() ->
    {ok, Client} = openai:new(#{}),
    {ok, Response} = openai_responses:create(Client, #{
        model => <<"gpt-5.4-mini">>,
        input => <<"Write a one-sentence bedtime story about a unicorn.">>,
        store => false
    }),
    Text = openai_response:output_text(Response),
    ok = openai:close(Client),
    io:format("~ts~n", [Text]).
```

`store => false` tells OpenAI not to save the response for later retrieval. In a service, reuse the client and [guarantee cleanup](../CONTRACTS.md#lifetime-ownership-and-cleanup) on both success and failure.

## Run the example

Build the project normally. With rebar3, run `rebar3 shell` from the project root. If your application hasn't started, complete the one-time setup above. Then call the module.

```erlang
quickstart:run().
```

## Example output

The story can vary between calls.

```text
Under the silver moon, a little unicorn tiptoed through the dreamy meadow, sprinkled stardust on the flowers, and fell asleep with a smile as the stars watched over her.
```

## Runnable examples

- [httpx2_client.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/httpx2_client.erl) — Send a first Responses request with the default Erlang transport
- [demo.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/demo.erl) — Compare buffered, streaming and raw Chat responses

## Related guides

- [Authentication](credentials.md)
- [Text generation](../core-concepts/text.md)
- [Responses overview](../responses/overview.md)
- [responses_create.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/responses_create.erl) — local HTTPS example
- [SDK API reference](../API.md#responses)

## Official documentation

- [Developer quickstart](https://developers.openai.com/api/docs/quickstart)
