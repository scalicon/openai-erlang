# Integrations

An OpenAI-compatible gateway can expose the same request format to your Erlang application while routing requests to different model providers. Start with the operation you need and check that the gateway implements its request and response formats.

## Choose a route

For [Ollama](ollama.md), point a dedicated client at the server's `/v1` prefix. Use a local model name and a placeholder key. Try [ollama.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/ollama.erl) without a cloud account.

For [Bifrost](bifrost.md), configure a client with the gateway's HTTPS base URL and send a Chat Completions request. The model prefix selects a configured provider. For direct cloud access, see [HTTP providers](../API.md#http-providers).

## Local servers and gateways

[llama.cpp](llama-cpp.md), [LiteLLM](litellm.md), [vLLM](vllm.md), [LM Studio](lm-studio.md) and [local Bifrost](bifrost.md#local-ollama) use the same [Erlang example](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/local_inference.erl). Change the URL and model name to select a route.

From the SDK checkout root, start a shell on a dedicated network. Keep unauthenticated ports unpublished. Docker DNS resolves the server names in these guides.

```sh
docker network create local-ai
docker run --rm -it --name local-sdk --network local-ai \
  -v "$PWD:/source:ro" -w /sdk erlang:28 bash
```

Inside the container, copy the sources into the clean working directory. Use the image's rebar3 and allow it to fetch dependencies.

```sh
cp -R /source/src /source/examples /source/rebar.config /source/rebar.lock .
ln -s "$(command -v rebar3)" ./rebar3
./rebar3 compile
mkdir -p _checkout/tmp/local
erlc -Werror -o _checkout/tmp/local examples/local_inference.erl
erl -pa _checkout/tmp/local _build/default/lib/*/ebin
```

Start the selected server in another terminal. Wait for the model to load, then run its [example call](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/README.md#local-servers-and-gateways) in the Erlang shell. When finished, stop Erlang with `q().`, exit Bash, remove the server containers you started and run `docker network rm local-ai`.

For the gateway guides, start Ollama on that network.

```sh
docker run -d --name ollama --network local-ai -e OLLAMA_NO_CLOUD=1 ollama/ollama@sha256:668c3d617fb5909328accbb74eb435e2fde5573a6b8227636c6d90fa0abf52b5
docker exec ollama ollama pull qwen2.5:0.5b
docker exec ollama ollama pull all-minilm:22m
```

## Tested configurations

These results cover the linked Linux ARM64 setups with Qwen2.5 0.5B Instruct and all-MiniLM-L6-v2 (Ollama tags `qwen2.5:0.5b` and `all-minilm:22m`). A pass covers the tested operation and model only.

| Platform | Models | Chat Completions | SSE | Responses | Legacy Completions | Embeddings | Tool calling |
|---|---|---|---|---|---|---|---|
| Ollama 0.40.26 | Pass | Pass | Pass | Pass | Pass | Pass | Pass |
| llama.cpp build 13728 | Pass | Pass | Pass | Pass | Pass | Pass | Pass |
| LiteLLM 1.115.1 | Pass | Pass | Pass | Pass | Pass | Pass | Pass |
| Bifrost 2.9.2 | Pass | Pass | Pass | Pass | Pass | Pass | Pass |
| vLLM 0.36.0 | Pass | Pass | Pass | Pass | Pass | Pass | Pass |
| LM Studio (llmster 0.1.6-1) | Pass | Pass | Pass | Pass | Pass | Pass | Pass |

- llama.cpp and vLLM used separate embedding servers. MiniLM returned 384 numbers.
- LiteLLM routed embeddings to Ollama's OpenAI-compatible endpoint to preserve base64 encoding.
- Local Bifrost required the Ollama key URL and permission to reach the private network.
- LM Studio answered an unknown model name and returned a success status with an error body for an unknown route.
- SSE delivered text through end of stream. Deprecated Legacy Completions sometimes reached the token limit.
- Tool calling depends on the model and server configuration. The model requested `weather` for Paris and used a simulated result of 17 °C.

## Check the boundary

- Include the gateway's API prefix in `base_url`. The resource function appends the operation path.
- Use the credentials expected by that gateway. Keep provider secrets on the side responsible for contacting the provider.
- Prefer verified HTTPS. Use direct HTTP only on trusted networks with data and credentials safe to send in plaintext.
- Check model names, supported parameters and the returned content for each route. A working buffered chat request does not establish support for streaming, tools or the Responses API.

## Related guides

- [Bifrost](bifrost.md)
- [Authentication](../first-steps/credentials.md)
- [Chat Completions](../API.md#chat-completions)
- [Transport security](../CONTRACTS.md#requests-urls-and-transport-security)

## Official documentation

- [OpenAI Chat Completions](https://developers.openai.com/api/reference/chat-completions/overview)
