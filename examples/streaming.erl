%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(streaming).

-moduledoc """
Read the first Chat chunk manually, then print the remaining chunks as JSON.

Requires OPENAI_API_KEY. Each line includes chunk metadata.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/streaming.erl").
3> streaming:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/streaming.erl").
streaming:run().
```

Example output (excerpt, identifiers and obfuscation masked):

````text
First chunk: {"choices":[{"delta":{"content":"","refusal":null,"role":"assistant"},"finish_reason":null,"index":0}],"created":1798403831,"id":"[masked]","model":"gpt-6.2-sol","obfuscation":"[masked]","object":"chat.completion.chunk","service_tier":"default","system_fingerprint":null}
% ...
{"choices":[{"delta":{},"finish_reason":"stop","index":0}],"created":1798403831,"id":"[masked]","model":"gpt-6.2-sol","obfuscation":"[masked]","object":"chat.completion.chunk","service_tier":"default","system_fingerprint":null}
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Read the first Chat chunk manually, then print the remaining chunks as JSON.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        {ok, Stream} = openai_chat_completions:create(Client, #{
            model => ?MODEL,
            stream => true,
            messages => [#{<<"role">> => <<"user">>, <<"content">> => <<"Count from 1 to 5.">>}]
        }),
        try
            % Pull one chunk manually, then consume the rest of this cursor.
            {ok, First} = openai_stream:next(Stream),
            io:format("First chunk: ~ts~n", [json:encode(First)]),
            read_chunks(Stream, stopped(First))
        after
            ok = openai_stream:close(Stream)
        end
    after
        ok = openai:close(Client)
    end.

-doc "Print raw chunks and require a stop finish reason before EOF.".
-spec read_chunks(openai_stream:stream(), boolean()) -> ok.
read_chunks(Stream, Stopped) ->
    case openai_stream:next(Stream) of
        {ok, Chunk} ->
            io:format("~ts~n", [json:encode(Chunk)]),
            read_chunks(Stream, Stopped orelse stopped(Chunk));
        eos when Stopped -> ok;
        eos ->
            error(missing_stop)
    end.

-doc "The first chunk can also carry a finish reason.".
-spec stopped(map()) -> boolean().
stopped(#{<<"choices">> := Choices}) ->
    lists:any(
        fun(Choice) -> maps:get(<<"finish_reason">>, Choice, null) =:= <<"stop">> end, Choices
    ).
