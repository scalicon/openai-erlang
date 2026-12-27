%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(ollama).

-moduledoc """
Use the OpenAI-compatible API of a local Ollama server without a cloud key.

Start Ollama with qwen2.5:0.5b on a trusted local network. No API key is needed. Set OLLAMA_BASE_URL for a different server.

From the project root:

```text
$ rebar3 shell
1> c("examples/sdk/ollama.erl").
2> ollama:chat().
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/ollama.erl").
ollama:chat().
```

Example output:

````text
<<"4">>
````
""".

-export([models/0, chat/0, stream/0, responses/0, completions/0, embeddings/0]).

-define(MODEL, <<"qwen2.5:0.5b">>).
-define(PROMPT, <<"What is two plus two? Answer with just the number.">>).

-doc "List the model IDs advertised by this server.".
-spec models() -> [binary()].
models() ->
    % Use the model list to verify the server has the configured chat and embedding
    % models.
    with_client(fun(Client) ->
        {ok, Page} = openai_models:list(Client),
        [maps:get(<<"id">>, openai_response:to_map(Item)) || Item <- openai_page:items(Page)]
    end).

-doc "Return the first assistant message's text.".
-spec chat() -> binary().
chat() ->
    with_client(fun(Client) ->
        {ok, Chat} = openai_chat_completions:create(Client, chat_params()),
        #{<<"choices">> := [#{<<"message">> := Message} | _]} = openai_response:to_map(Chat),
        maps:get(<<"content">>, Message)
    end).

-doc "Print text deltas as they arrive and close the stream before the client.".
-spec stream() -> ok | {error, openai:error()}.
stream() ->
    with_client(fun(Client) ->
        {ok, Stream} = openai_chat_completions:stream(Client, chat_params()),
        try
            read_chat(Stream)
        after
            ok = openai_stream:close(Stream)
        end
    end).

-doc "Return the output text of a standalone Responses request.".
-spec responses() -> binary() | {error, openai:error()}.
responses() ->
    with_client(fun(Client) ->
        {ok, Response} = openai_responses:create(Client, #{model => ?MODEL, input => ?PROMPT}),
        openai_response:output_text(Response)
    end).

-doc "Demonstrate deprecated Legacy Completions for existing prompt-based callers.".
-spec completions() -> binary().
completions() ->
    with_client(fun(Client) ->
        {ok, Completion} = openai_completions:create(Client, #{
            model => ?MODEL, prompt => ?PROMPT, max_tokens => 16
        }),
        #{<<"choices">> := [#{<<"text">> := Text} | _]} = openai_response:to_map(Completion),
        Text
    end).

-doc "Request an embedding from a dedicated model and return the vector length.".
-spec embeddings() -> non_neg_integer().
embeddings() ->
    with_client(fun(Client) ->
        {ok, Response} = openai_embeddings:create(Client, #{
            model => <<"all-minilm:22m">>, input => ?PROMPT
        }),
        #{<<"data">> := [#{<<"embedding">> := Vector}]} =
            openai_response:to_map(Response, #{mode => native}),
        length(Vector)
    end).

%% Use the same prompt and model for both Chat requests.

-doc "Build a short arithmetic prompt.".
-spec chat_params() -> map().
chat_params() ->
    #{
        model => ?MODEL,
        messages => [#{<<"role">> => <<"user">>, <<"content">> => ?PROMPT}]
    }.

%% Ignore non-text events and propagate a stream failure to the caller.

-doc "Print chat text as it arrives.".
-spec read_chat(openai_stream:stream()) -> ok | {error, openai:error()}.
read_chat(Stream) ->
    case openai_stream:next(Stream) of
        {ok, #{<<"type">> := <<"content.delta">>, <<"delta">> := Delta}} ->
            io:format("~ts", [Delta]),
            read_chat(Stream);
        {ok, _} ->
            read_chat(Stream);
        eos ->
            io:nl();
        {error, Error} ->
            {error, Error}
    end.

%% Own one client per shell call, including when a request raises.

-doc "Close the local client after the supplied operation.".
-spec with_client(fun((openai:client()) -> Result)) -> Result.
with_client(Run) ->
    {ok, _} = application:ensure_all_started(openai),
    BaseURL = os:getenv("OLLAMA_BASE_URL", "http://localhost:11434/v1"),
    {ok, Client} = openai:new(#{
        base_url => unicode:characters_to_binary(BaseURL),
        api_key => <<"ollama">>,
        max_retries => 0
    }),
    try
        Run(Client)
    after
        ok = openai:close(Client)
    end.
