# vLLM

The [vLLM CPU image](https://docs.vllm.ai/en/stable/getting_started/installation/cpu/) served Qwen2.5 on Linux ARM64 with BF16 support. This setup used vLLM 0.36.0 and four CPU cores. Adjust the CPU binding to match the container.

Download [Qwen2.5-0.5B-Instruct](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct) into `qwen/` and [all-MiniLM-L6-v2](https://huggingface.co/sentence-transformers/all-MiniLM-L6-v2) into `mini/`, including tokenizer, configuration and safetensors files. Use the [private network](overview.md#local-servers-and-gateways).

```sh
image=vllm/vllm-openai-cpu@sha256:285fc0a44769c35eb97b5e8f024fd3d7226fa3a59c7fff2a3cfdad77e7838d12
serve() {
  docker run -d --name vllm --network local-ai --shm-size 1g \
    -e HF_HUB_OFFLINE=1 -e VLLM_NO_USAGE_STATS=1 \
    -e VLLM_CPU_KVCACHE_SPACE=1 -e VLLM_CPU_OMP_THREADS_BIND=0-3 \
    -v "$PWD/$1:/model:ro" "$image" /model --served-model-name "$2" \
    --dtype bfloat16 --max-num-seqs 2 "${@:3}"
}
serve qwen local-chat --max-model-len 2048 --enable-auto-tool-choice --tool-call-parser hermes
```

Use Bash for these commands. Wait for application startup in `docker logs vllm` before sending requests.

In the [example shell](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/README.md#local-servers-and-gateways), run

```erlang
local_inference:ask(<<"http://vllm:8000/v1">>, <<"local-chat">>).
```

Example output for the arithmetic prompt

```erlang
<<"4">>
```

The generation server returned 404 for the vector model. For embeddings, stop it and start a pooling server in the same shell. Model `local-vector` returned a 384-element vector.

```sh
docker rm -f vllm
serve mini local-vector --runner pooling --max-model-len 256
```
