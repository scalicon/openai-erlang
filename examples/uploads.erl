%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(uploads).

-moduledoc """
Upload from disk and memory, verify filename and size, then delete each file.

Requires OPENAI_API_KEY. The bundled text sample exercises both paths. Use run(Path, disk) or run(Path, memory) for your own text file. Automatic retries are disabled to avoid duplicate uploads.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/uploads.erl").
3> uploads:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/uploads.erl").
uploads:run().
```

Example output (model responses vary):

````text
disk: verified upload-sample.txt (63 bytes)
Deleted uploaded file
memory: verified upload-sample.txt (63 bytes)
Deleted uploaded file
````
""".

-export([run/0, run/2]).

-doc "Upload from disk and memory, verify filename and size, then delete each file.".
-spec run() -> ok.
run() ->
    run("examples/upload-sample.txt", disk),
    run("examples/upload-sample.txt", memory).

-doc "Upload a text file from a path or its bytes and delete only this upload's file.".
-spec run(file:filename_all(), disk | memory) -> ok.
run(Path, Mode) ->
    Filename = unicode:characters_to_binary(filename:basename(Path)),
    Size = filelib:file_size(Path),
    Source =
        case Mode of
            disk ->
                #{file => {path, Path}};
            memory ->
                {ok, Bytes} = file:read_file(Path),
                #{file => Bytes, filename => Filename, bytes => byte_size(Bytes)}
        end,
    % Do not automatically repeat a create or completion after an uncertain result.
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        {ok, Upload} = openai_uploads:upload_file_chunked(Client, Source#{
            mime_type => <<"text/plain">>, purpose => <<"user_data">>
        }),
        #{<<"file">> := #{<<"id">> := FileId}} = Metadata = openai_response:to_map(Upload),
        try
            #{<<"status">> := <<"completed">>} = Metadata,
            {ok, Stored} = openai_files:retrieve(Client, FileId),
            #{<<"bytes">> := Size, <<"filename">> := Filename} = openai_response:to_map(Stored),
            io:format("~p: verified ~ts (~p bytes)~n", [Mode, Filename, Size])
        after
            {ok, Deleted} = openai_files:delete(Client, FileId),
            #{<<"deleted">> := true} = openai_response:to_map(Deleted)
        end,
        io:format("Deleted uploaded file~n")
    after
        ok = openai:close(Client)
    end.
