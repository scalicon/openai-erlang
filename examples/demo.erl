%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(demo).

-moduledoc """
Read buffered text, stream an answer and inspect the raw request ID.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/demo.erl").
3> demo:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/demo.erl").
demo:run().
```

The request ID is masked.

Example output (model responses vary):

````text
This is a test.
Use `pathlib` to print the names of all files in a directory, skipping subdirectories:

```python
from pathlib import Path

directory = Path("path/to/directory")  # Use Path(".") for the current directory

for file in sorted(directory.iterdir()):
    if file.is_file():
        print(file.name)
```

To include files in subdirectories, replace `directory.iterdir()` with `directory.rglob("*")` and use `print(file.relative_to(directory))` to show where each file is.

If you mean printing the **contents** of each file, use `print(file.read_text(encoding="utf-8"))` for UTF-8 text files.
Request ID: [masked]
This is a test.
````
""".

-export([run/0]).

-define(MODEL, <<"gpt-6.2-sol">>).

-doc "Read buffered text, stream an answer and inspect the raw request ID.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{}),
    try
        % Compare three views of a completion. The raw response also exposes the request ID.
        Params = #{
            model => ?MODEL,
            messages => [#{<<"role">> => <<"user">>, <<"content">> => <<"Say this is a test">>}]
        },
        {ok, Answer} = openai_chat_completions:create(Client, Params),
        show(Answer),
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
        io:nl(),
        {ok, Raw} = openai_chat_completions:create(Client, Params, #{
            response_mode => {raw, chat_completion}
        }),
        {ok, Parsed} = openai_response:parse(Raw),
        io:format("Request ID: ~p~n", [openai_response:request_id(Raw)]),
        show(Parsed)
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

-doc "Print the assistant text from the first choice.".
-spec show(openai_response:response()) -> ok.
show(Response) ->
    #{<<"choices">> := [#{<<"message">> := #{<<"content">> := Text}} | _]} = openai_response:to_map(
        Response
    ),
    io:format("~ts~n", [Text]).
