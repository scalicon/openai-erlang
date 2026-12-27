# Integrations

An OpenAI-compatible gateway can expose the same request format to your Erlang application while routing requests to different model providers. Start with the operation you need and check that the gateway implements its request and response formats.

## Choose a route

For [Ollama](ollama.md), point a dedicated client at the server's `/v1` prefix. Use a local model name and a placeholder key. Try [ollama.erl](https://github.com/scalicon/openai-erlang/blob/0.2.0/examples/ollama.erl) without a cloud account.

For [Bifrost](bifrost.md), configure a client with the gateway's HTTPS base URL and send a Chat Completions request. The model prefix selects a configured provider. For direct cloud access, see [HTTP providers](../API.md#http-providers).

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
