%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(local_inference).

-moduledoc """
Send one Chat Completions prompt to a local server or gateway. Switch routes
by changing only the base URL and model name. No SDK or application logic changes.
Start the selected server and load its model on the same trusted Docker network
as Erlang. See docs/integrations/overview.md for setup. From the SDK root run

```sh
./rebar3 compile
mkdir -p _checkout/tmp/local
erlc -Werror -o _checkout/tmp/local examples/local_inference.erl
erl -pa _checkout/tmp/local _build/default/lib/*/ebin
```

Run only the call for the server you started.

```erlang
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

Example output with Qwen2.5 0.5B

```erlang
<<"4">>
```
""".

-export([ask/2]).

-doc "Send one request to a trusted local endpoint using a placeholder key.".
-spec ask(binary(), binary()) -> binary().
ask(BaseURL, Model) ->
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
