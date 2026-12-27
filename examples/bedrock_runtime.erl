%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(bedrock_runtime).

-moduledoc """
Use Bedrock Runtime Chat with bearer or signed authentication.

Set BEDROCK_MODEL and AWS_REGION. Use AWS_PROFILE for signing or BEDROCK_AUTH=bearer and AWS_BEARER_TOKEN_BEDROCK. Set BEDROCK_STREAM=1 for streaming.

From the project root:

```text
$ rebar3 shell
1> {ok, _} = application:ensure_all_started(openai).
2> c("examples/bedrock_runtime.erl").
3> bedrock_runtime:run().
```

Copy the Erlang commands into the shell:

```erlang
{ok, _} = application:ensure_all_started(openai).
c("examples/bedrock_runtime.erl").
bedrock_runtime:run().
```

Local HTTPS fixture output from two runs. The first prints JSON (excerpt). With BEDROCK_STREAM=1 the second prints text deltas.

````text
% ...
        "content": "Local Runtime reply",
% ...
Local stream
````
""".

-export([run/0]).

-doc "Use Bedrock Runtime Chat with bearer or signed authentication.".
-spec run() -> ok.
run() ->
    % Choose bearer or profile-based signing before opening the regional Runtime client.
    Auth =
        case os:getenv("BEDROCK_AUTH", "sigv4") of
            "bearer" ->
                #{api_key => list_to_binary(os:getenv("AWS_BEARER_TOKEN_BEDROCK"))};
            "sigv4" ->
                #{api_key => null, profile => list_to_binary(os:getenv("AWS_PROFILE", "default"))}
        end,
    {ok, Provider} = openai_providers:bedrock(Auth#{
        region => list_to_binary(os:getenv("AWS_REGION", "us-west-2")), endpoint => runtime
    }),
    {ok, Client} = openai:new(#{provider => Provider}),
    try
        Params = #{
            model => list_to_binary(os:getenv("BEDROCK_MODEL")),
            messages => [
                #{
                    <<"role">> => <<"user">>,
                    <<"content">> => <<"Say hello from Amazon Bedrock Runtime!">>
                }
            ]
        },
        case os:getenv("BEDROCK_STREAM") of
            "1" ->
                {ok, Stream} = openai_chat_completions:stream(Client, Params),
                try
                    print_text(Stream, false)
                after
                    openai_stream:close(Stream)
                end;
            _ ->
                {ok, Response} = openai_chat_completions:create(Client, Params),
                io:format("~ts~n", [openai_response:to_json(Response)])
        end
    after
        ok = openai:close(Client)
    end.

-doc "Print each text delta and require a completed answer.".
-spec print_text(openai_stream:stream(), boolean()) -> ok.
print_text(Stream, Seen) ->
    case openai_stream:next(Stream) of
        {ok, #{<<"type">> := <<"content.delta">>, <<"delta">> := Text}} when byte_size(Text) > 0 ->
            io:put_chars(Text),
            print_text(Stream, true);
        {ok, _} ->
            print_text(Stream, Seen);
        eos when Seen -> io:nl()
    end.
