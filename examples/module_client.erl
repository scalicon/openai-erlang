%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(module_client).

-moduledoc """
Send a custom default header on a streaming Chat request.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/module_client.erl").
3> module_client:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/module_client.erl").
module_client:run().
```

Example output (model responses vary):

````text
Use `pathlib` to print the names of all files directly inside a directory:

```python
from pathlib import Path

directory = Path("path/to/directory")  # Use "." for the current directory

for path in sorted(directory.iterdir()):
    if path.is_file():
        print(path.name)
```

To include files in subdirectories, use `directory.rglob("*")` instead of `directory.iterdir()` and print `path.relative_to(directory)` so you can see which subdirectory each file is in.
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Send a custom default header on a streaming Chat request.".
-spec run() -> ok.
run() ->
    % Set the custom header once on the client so each request inherits it.
    {ok, Client} = openai:new(#{default_headers => [{<<"x-foo">>, <<"true">>}]}),
    try
        {ok, Stream} = openai_chat_completions:stream(Client, #{
            model => ?MODEL,
            messages => [
                #{
                    <<"role">> => <<"user">>,
                    <<"content">> => <<"How do I output all files in a directory using Python?">>
                }
            ]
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
