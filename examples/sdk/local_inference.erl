%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(local_inference).

-moduledoc """
Send a Chat Completions prompt to a local server or gateway.

Start one server on a trusted local network as described in docs/integrations/overview.md. Run only its matching call.

From the project root:

```text
$ rebar3 shell
1> c("examples/sdk/local_inference.erl").
2> local_inference:ask(<<"http://ollama:11434/v1">>, <<"qwen2.5:0.5b">>).
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/local_inference.erl").
% Ollama
local_inference:ask(<<"http://ollama:11434/v1">>, <<"qwen2.5:0.5b">>).

% llama.cpp
local_inference:ask(<<"http://llama:8080/v1">>, <<"local-chat">>).

% LiteLLM with Ollama
local_inference:ask(<<"http://lite:4000/v1">>, <<"local-chat">>).

% Bifrost with Ollama
local_inference:ask(<<"http://bifrost:8080/openai">>, <<"ollama/qwen2.5:0.5b">>).

% vLLM
local_inference:ask(<<"http://vllm:8000/v1">>, <<"local-chat">>).

% LM Studio
local_inference:ask(<<"http://studio:1234/v1">>, <<"local-chat">>).
```

Example output:

````text
<<"4">>
````
""".

-export([ask/2]).

-doc "Send one request to a trusted local endpoint using a placeholder key.".
-spec ask(binary(), binary()) -> binary().
ask(BaseURL, Model) ->
    % Keep the prompt fixed and let the base URL and model select the server and route.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        base_url => BaseURL,
        api_key => <<"local">>,
        max_retries => 0,
        timeout => 120000
    }),
    try
        Prompt = <<"What is two plus two? Answer with just the number.">>,
        {ok, Response} = openai_chat_completions:create(Client, #{
            model => Model,
            temperature => 0,
            max_tokens => 32,
            messages => [#{<<"role">> => <<"user">>, <<"content">> => Prompt}]
        }),
        #{<<"choices">> := [#{<<"message">> := Message} | _]} = openai_response:to_map(Response),
        maps:get(<<"content">>, Message)
    after
        ok = openai:close(Client)
    end.
