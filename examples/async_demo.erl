%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(async_demo).

-moduledoc """
Consume a Chat stream in the calling Erlang process.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/async_demo.erl").
3> async_demo:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/async_demo.erl").
async_demo:run().
```

Example output (model responses vary):

````text
This is a test.
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Consume a Chat stream in the calling Erlang process.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % The calling process owns the stream. Consume its events here and close it even if
        % printing fails.
        {ok, Stream} = openai_chat_completions:stream(Client, #{
            model => ?MODEL,
            messages => [#{<<"role">> => <<"user">>, <<"content">> => <<"Say this is a test">>}]
        }),
        {ok, true} = openai_stream:fold(Stream, fun print_text/2, false),
        io:nl()
    after
        ok = openai:close(Client)
    end.

-doc "Print text deltas and remember whether the stream contained text.".
-spec print_text(map(), boolean()) -> boolean().
print_text(#{<<"type">> := <<"content.delta">>, <<"delta">> := Text}, _) when byte_size(Text) > 0 ->
    io:put_chars(Text),
    true;
print_text(_, Seen) ->
    Seen.
