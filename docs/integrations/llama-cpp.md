# llama.cpp

Run [llama-server](https://github.com/ggml-org/llama.cpp/tree/master/tools/server) directly for CPU inference. These checks used build 13728 with Jinja tool templates.

## Model files

Use the [private Docker network](overview.md#local-servers-and-gateways). Save the two GGUF model layers from Ollama in the current directory. These are the Qwen2.5 0.5B and all-MiniLM 22M weights used in the checks.

```sh
chat=sha256:c5396e06af294bd101b30dce59131a76d2b773e76950acc870eda801d3ab0515
vector=sha256:797b70c4edf85907fe0a49eb85811256f65fa0f7bf52166b147fd16be2be4662
curl -fL "https://registry.ollama.ai/v2/library/qwen2.5/blobs/$chat" -o chat.gguf
curl -fL "https://registry.ollama.ai/v2/library/all-minilm/blobs/$vector" -o vector.gguf
```

## Start the servers

```sh
image=ghcr.io/ggml-org/llama.cpp@sha256:997afcc08f53e946733e60c3677171103c47cd0d588b68375f30eca3978a5647
docker run -d --name llama --network local-ai -v "$PWD/chat.gguf:/chat.gguf:ro" "$image" -m /chat.gguf --alias local-chat --host 0.0.0.0 --port 8080 -c 2048 --jinja
docker run -d --name vector --network local-ai -v "$PWD/vector.gguf:/vector.gguf:ro" "$image" -m /vector.gguf --alias local-vector --host 0.0.0.0 --port 8080 --embedding --pooling mean
```

In the [example shell](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/README.md#local-servers-and-gateways), run

```erlang
local_inference:ask(<<"http://llama:8080/v1">>, <<"local-chat">>).
```

Example output for the arithmetic prompt

```erlang
<<"4">>
```

The chat server returned HTTP 501 on the embeddings route. Use a second client with `http://vector:8080/v1` and model `local-vector`. It returned 384 numbers.
