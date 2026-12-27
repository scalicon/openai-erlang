# Ollama

## Overview

Use the existing OpenAI resource modules with Ollama's OpenAI-compatible HTTP server. The model name selects a model installed on that server.

```text
Erlang application -> OpenAI Erlang SDK -> HTTP /v1 -> Ollama -> local model
```

## Prerequisites

Start Ollama on a trusted machine. Pull a chat model and, for embeddings, an embedding model on the server.

```sh
ollama pull qwen2.5:0.5b
ollama pull all-minilm:22m
```

## Configure the client

To run all six calls, follow the [shell instructions](../../examples/README.md#local-ollama) for [ollama.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/sdk/ollama.erl). The example reads `OLLAMA_BASE_URL` for an optional endpoint override and disables retries. The SDK itself does not read that variable.

Start the SDK and use a placeholder key. The entire request travels in plaintext. Never use a cloud key or send confidential inputs over an untrusted network.

```erlang
{ok, _} = application:ensure_all_started(openai),
{ok, Client} = openai:new(#{
    base_url => <<"http://localhost:11434/v1">>,
    api_key => <<"ollama">>
}).
```

When running in separate containers on a private Docker network, replace `localhost` with the Ollama service name. Keep the `/v1` prefix. Close the client with `openai:close(Client)` in a `try ... after` block when finished.

## List available models

```erlang
{ok, Page} = openai_models:list(Client),
Models = openai_page:items(Page).
```

## Chat Completions

```erlang
Model = <<"qwen2.5:0.5b">>,
Prompt = <<"What is two plus two? Answer with just the number.">>,
Params = #{
    model => Model,
    messages => [
        #{
            <<"role">> => <<"user">>,
            <<"content">> => Prompt
        }
    ]
},
{ok, Chat} = openai_chat_completions:create(Client, Params),
#{<<"choices">> := [#{<<"message">> := Message} | _]} = openai_response:to_map(Chat),
Text = maps:get(<<"content">>, Message).
```

## Streaming

Put these functions in your module and pass the same `Params` to `stream_chat/2`. The process opening the stream also consumes and closes it.

```erlang
stream_chat(Client, Params) ->
    {ok, Stream} = openai_chat_completions:stream(Client, Params),
    try
        read_chat(Stream)
    after
        openai_stream:close(Stream)
    end.

read_chat(Stream) ->
    case openai_stream:next(Stream) of
        {ok, #{<<"type">> := <<"content.delta">>, <<"delta">> := Delta}} ->
            io:format("~ts", [Delta]),
            read_chat(Stream);
        {ok, _} ->
            read_chat(Stream);
        eos ->
            ok;
        {error, Error} ->
            {error, Error}
    end.
```

## Responses API

Use a standalone prompt. Keep conversation history in the application unless your server explicitly supports stored state.

```erlang
{ok, Response} = openai_responses:create(Client, #{
    model => Model,
    input => Prompt
}),
Answer = openai_response:output_text(Response).
```

## Legacy Completions

For an existing prompt-based application using the deprecated endpoint:

```erlang
{ok, Completion} = openai_completions:create(Client, #{
    model => Model,
    prompt => Prompt,
    max_tokens => 16
}).
```

## Embeddings

```erlang
{ok, Embedding} = openai_embeddings:create(Client, #{
    model => <<"all-minilm:22m">>,
    input => Prompt
}),
#{<<"data">> := [#{<<"embedding">> := Vector}]} =
    openai_response:to_map(Embedding, #{mode => native}).
```

## Compatibility and limitations

With Ollama 0.40.26 in Docker, model listing succeeded. Chat, streamed Chat, Responses and Legacy Completions returned `4` for the arithmetic prompt with `qwen2.5:0.5b`. The stream reached `eos`. The same model returned HTTP 501 for embeddings. Using `all-minilm:22m` produced a 384-element vector. These checks do not establish support for every model, tool, parameter or endpoint.

## Related guides

- [Integrations](overview.md)
- [URL and redirect boundaries](../CONTRACTS.md#url-and-redirect-boundaries)
- [Chat streaming](../chat-completions/streaming.md)

## Official documentation

- [Ollama OpenAI compatibility](https://docs.ollama.com/api/openai-compatibility)
