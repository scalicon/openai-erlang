# LiteLLM

Use [LiteLLM Proxy](https://docs.litellm.ai/docs/proxy/quick_start) to keep provider names out of application code. Start [Ollama on a private network](overview.md#local-servers-and-gateways) and save this configuration as `config.yaml`.

```yaml
model_list:
  - model_name: local-chat
    litellm_params:
      model: ollama_chat/qwen2.5:0.5b
      api_base: http://ollama:11434
  - model_name: local-vector
    litellm_params:
      model: openai/all-minilm:22m
      api_base: http://ollama:11434/v1
      api_key: local
router_settings:
  num_retries: 0
```

For this isolated demo only, allow an unset master key. Anyone on the network can use the proxy. Never expose this service publicly.

```sh
docker run -d --name lite --network local-ai \
  -e LITELLM_LOCAL_MODEL_COST_MAP=True -e TELEMETRY=False \
  -e LITELLM_DANGEROUSLY_PERMIT_WEAK_OR_UNSET_MASTER_KEY=true \
  -v "$PWD/config.yaml:/app/local.yaml:ro" \
  ghcr.io/berriai/litellm@sha256:77a5829661ef3bcf03ba661ce9e59668ceaab6e1d1dc6dc52b14811209c43110 --config /app/local.yaml --port 4000
```

In the [example shell](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/README.md#local-servers-and-gateways), run

```erlang
local_inference:ask(<<"http://lite:4000/v1">>, <<"local-chat">>).
```

Example output for the arithmetic prompt

```erlang
<<"4">>
```

LiteLLM 1.115.1 rejected the SDK's default base64 embedding format on the native `ollama/all-minilm:22m` route. The `local-vector` alias above sends the request to Ollama's OpenAI-compatible API and preserves that parameter. It returned 384 numbers.
