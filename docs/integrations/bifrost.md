# Bifrost

## Overview

Bifrost is an AI gateway. Its OpenAI-compatible endpoint lets you keep the Erlang Chat Completions request and response format when you change providers. The gateway translates the request for the selected provider. You don't need to modify the SDK.

## Architecture

The Erlang AI Cookbook runs one provider configuration at a time.

```text
Erlang application
    | HTTPS  /openai/chat/completions
    v
  NGINX
    | HTTP   private Compose network
    v
  Bifrost
    | HTTPS  one configured route per run
    v
  OpenAI (openai-live)  OR  Anthropic (claude-live)
```

## Prerequisites

Use the [Cookbook setup](https://github.com/scalicon/erlang-ai-cookbook/tree/main/integrations/bifrost/openai) for the provider you want to try. Bifrost needs the corresponding provider key. The Erlang application must be able to resolve the gateway hostname and read the CA certificate mounted by the example. The private gateway does not publish a port to the host.

## Configure the client

Start the OTP application as in the [Quickstart](../first-steps/quickstart.md#setup). Use this configuration inside the selected example's network. Create a fresh client for each run and choose **one** of the next two examples.

```erlang
{ok, Client} = openai:new(#{
    base_url => <<"https://scalicon-bifrost-ai-gateway:8080/openai">>,
    api_key => <<"local-bifrost-demo">>,
    tls => #{cacertfile => <<"/run/bifrost/ca.pem">>},
    trust_env => false,
    follow_redirects => false,
    max_retries => 0
}).
```

The SDK verifies the NGINX certificate against the supplied CA. It appends `/chat/completions` to the `/openai` prefix. The demo key is a placeholder for this private setup. Use your gateway's own authentication policy elsewhere.

## Using OpenAI through Bifrost

Select the OpenAI configuration. The `openai-live/` prefix identifies the route. This request also asks OpenAI not to store the completion.

```erlang
{ok, Reply} = openai_chat_completions:create(Client, #{
    model => <<"openai-live/gpt-5.4-mini">>,
    messages => [
        #{
            <<"role">> => <<"user">>,
            <<"content">> => <<"Greet the Erlang crew.">>
        }
    ],
    max_completion_tokens => 128,
    reasoning_effort => <<"none">>,
    store => false
}),
#{<<"choices">> := [#{<<"message">> := #{<<"content">> := Text}} | _]} =
    openai_response:to_map(Reply),
io:format("~ts~n", [Text]),
ok = openai:close(Client).
```

## Using Anthropic through Bifrost

Start a separate run with the Anthropic configuration and repeat the client setup. The route is now `claude-live/`. Use the same Chat Completions API and omit the OpenAI-specific storage option.

```erlang
{ok, Reply} = openai_chat_completions:create(Client, #{
    model => <<"claude-live/claude-haiku-5-5">>,
    messages => [
        #{
            <<"role">> => <<"user">>,
            <<"content">> => <<"Greet the Erlang crew.">>
        }
    ],
    max_completion_tokens => 128,
    reasoning_effort => <<"none">>
}),
#{<<"choices">> := [#{<<"message">> := #{<<"content">> := Text}} | _]} =
    openai_response:to_map(Reply),
io:format("~ts~n", [Text]),
ok = openai:close(Client).
```

## Compatibility and limitations

The route names are local to the gateway configuration. A shared endpoint can serve both routes only when both are configured together. When using the Cookbook runner, supply a bare model ID because the Erlang modules add the prefix.

The Cookbook demonstrates one buffered Chat Completions request per run, without retries or fallback. It disables model listing. Check parameter support separately for each model, particularly reasoning options. These examples do not establish compatibility with streaming, tools or the Responses API. The private HTTP hop is between NGINX and Bifrost. The SDK connects over HTTPS.

## Runnable examples

The [Erlang AI Cookbook](https://github.com/scalicon/erlang-ai-cookbook/tree/main/integrations/bifrost/openai) includes `openai_to_openai` and `openai_to_claude`, the gateway configuration, certificate setup and cleanup instructions.

From `integrations/bifrost/openai` in the Cookbook checkout, run the command for the key you have exported. Each command starts its own configuration.

```sh
# With OPENAI_API_KEY set
./run.sh gpt

# With ANTHROPIC_API_KEY set
./run.sh claude
```

## Related guides

- [Integrations overview](overview.md)
- [Chat Completions](../API.md#chat-completions)
- [Transport security](../CONTRACTS.md#requests-urls-and-transport-security)
- [chat_completions.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/chat_completions.erl)

## Local Ollama

This separate HTTP example routes through Bifrost 2.9.2 to [local Ollama](overview.md#local-servers-and-gateways). Save the following as `config.json`. Only enable private networking for a trusted provider. Leave authentication disabled only on a dedicated private network.

```json
{
  "client": {
    "enforce_auth_on_inference": false,
    "enable_logging": false
  },
  "config_store": {
    "enabled": false
  },
  "logs_store": {
    "enabled": false
  },
  "providers": {
    "ollama": {
      "network_config": {
        "allow_private_network": true,
        "max_retries": 0,
        "base_url": "http://ollama:11434"
      },
      "keys": [
        {
          "name": "local",
          "value": "ollama",
          "models": [
            "*"
          ],
          "weight": 1,
          "ollama_key_config": {
            "url": "http://ollama:11434"
          }
        }
      ]
    }
  }
}
```

```sh
docker run -d --name bifrost --network local-ai -v "$PWD/config.json:/app/data/config.json:ro" maximhq/bifrost@sha256:1d0a243bf1d1c3e52c4673e0b8a0fca937774c3172e46023d1b5865cde76352e
```

In the [example shell](../../examples/README.md#local-servers-and-gateways), run

```erlang
local_inference:ask(<<"http://bifrost:8080/openai">>, <<"ollama/qwen2.5:0.5b">>).
```

Example output for the arithmetic prompt

```erlang
<<"4">>
```

The provider prefix selects Ollama. Use `ollama/all-minilm:22m` for embeddings. The gateway skipped keys without `ollama_key_config.url` and blocked the private address until the provider allowed it.

## External resources

- [Bifrost documentation](https://docs.getbifrost.ai/overview)
- [OpenAI Chat Completions](https://developers.openai.com/api/reference/chat-completions/overview)
