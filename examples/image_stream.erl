%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(image_stream).

-moduledoc """
Save partial images and require a completed sea otter image.

Requires OPENAI_API_KEY and access to the selected model or resource.

From the project root:

```text
$ export OPENAI_API_KEY='your-api-key'
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/image_stream.erl").
3> image_stream:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/image_stream.erl").
image_stream:run().
```

Example output (model responses vary):

````text
Saved partial_1.png (1708555 bytes)
Saved partial_2.png (1819975 bytes)
Saved partial_3.png (1822378 bytes)
Saved final_image.png (1865083 bytes)
````
""".

-export([run/0]).

-doc "Save partial images and require a completed sea otter image.".
-spec run() -> ok.
run() ->
    {ok, Client} = openai:new(#{max_retries => 0}),
    try
        % Save previews separately. Only the completed event supplies the final image.
        {ok, Stream} = openai_images:generate(Client, #{
            model => <<"gpt-image-2.6-flare">>,
            prompt => <<"A cute baby sea otter">>,
            n => 1,
            size => <<"1024x1024">>,
            stream => true,
            partial_images => 3
        }),
        try
            save(Stream, false)
        after
            openai_stream:close(Stream)
        end
    after
        ok = openai:close(Client)
    end.

-doc "Save PNG events in order without overwriting previous files.".
-spec save(openai_stream:stream(), boolean()) -> ok.
save(Stream, Done) ->
    case openai_stream:next(Stream) of
        eos when Done -> ok;
        {ok, Response} ->
            case openai_response:to_map(Response) of
                #{<<"type">> := Type, <<"b64_json">> := Encoded} = Image when
                    Type =:= <<"image_generation.completed">>;
                    Type =:= <<"image_generation.partial_image">>
                ->
                    Path =
                        case Type of
                            <<"image_generation.completed">> ->
                                "final_image.png";
                            <<"image_generation.partial_image">> ->
                                "partial_" ++
                                    integer_to_list(maps:get(<<"partial_image_index">>, Image) + 1) ++
                                    ".png"
                        end,
                    <<137, "PNG", _/binary>> = Bytes = base64:decode(Encoded),
                    ok = file:write_file(Path, Bytes, [exclusive]),
                    io:format("Saved ~s (~p bytes)~n", [Path, byte_size(Bytes)]),
                    save(Stream, Done orelse Type =:= <<"image_generation.completed">>);
                #{<<"type">> := Other} ->
                    io:format("Other image event: ~ts~n", [Other]),
                    save(Stream, Done)
            end
    end.
