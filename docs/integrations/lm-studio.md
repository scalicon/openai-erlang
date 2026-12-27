# LM Studio

Use [llmster](https://lmstudio.ai/docs/developer/core/headless) to serve models without the desktop app. The Linux ARM64 check used llmster 0.1.6-1 with llama.cpp-linux-arm64 2.89.0.

Download the [GGUF files](llama-cpp.md#model-files) and start an isolated container. Keep port 1234 private.

```sh
docker run -d --name studio --network local-ai -v "$PWD/chat.gguf:/chat.gguf:ro" -v "$PWD/vector.gguf:/vector.gguf:ro" erlang:28 sleep infinity
docker exec -it studio bash
```

Inside the container, install the daemon and load both files.

```sh
curl -fsSL https://lmstudio.ai/install.sh -o /tmp/install.sh
bash /tmp/install.sh
export PATH="$HOME/.lmstudio/bin:$PATH"
lms daemon up
for name in chat vector; do
  mkdir -p "$HOME/.lmstudio/models/local/$name"
  ln -s "/$name.gguf" "$HOME/.lmstudio/models/local/$name/$name.gguf"
done
lms ls
lms load chat --identifier local-chat -y
lms load text-embedding-vector --identifier local-vector -y
lms server start --bind 0.0.0.0 --port 1234
```

In the [example shell](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/README.md#local-servers-and-gateways), run

```erlang
local_inference:ask(<<"http://studio:1234/v1">>, <<"local-chat">>).
```

Example output for the arithmetic prompt

```erlang
<<"4">>
```

The embedding model returned 384 numbers. An unknown model name still produced an answer and an unknown route returned an error object with a success status. Check the loaded models with `lms ps` and inspect response content.
