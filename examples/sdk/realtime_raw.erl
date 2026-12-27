%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(realtime_raw).

-moduledoc """
Local Cowboy raw Realtime echo; fake key, no OpenAI endpoint or generation.

Run in a fresh test shell. The block starts a local HTTPS fixture and removes its temporary CA file.

From the project root:

```text
$ mkdir -p _checkout/tmp/client-examples
$ OPENAI_CUSTOM_HEADERS='' rebar3 as test shell
1> c("examples/sdk/realtime_raw.erl").
2> % Paste the fixture expression below.
```

Copy the Erlang commands into the shell:

```erlang
c("examples/sdk/realtime_raw.erl").
(fun() ->
    {ok, _} = application:ensure_all_started(cowboy),
    Fixture = openai_https_fixture:start(),
    CAFile = <<"_checkout/tmp/realtime-example-ca.pem">>,
    try
        PEM = public_key:pem_encode([
            {list_to_existing_atom("Certificate"), Certificate, not_encrypted}
         || Certificate <- maps:get(cacerts, Fixture)
        ]),
        ok = file:write_file(CAFile, PEM),
        ok = realtime_raw:run(<<(maps:get(url, Fixture))/binary, "v1">>, CAFile)
    after
        ok = openai_https_fixture:stop(Fixture),
        ok = file:delete(CAFile)
    end
end)().
```

Example output:

````text
Raw text/binary exchange after HTTP close: ok
````
""".

-export([run/2]).

-doc "Use the existing local WSS fixture base (/v1) and its PEM CA file.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
    % The upgraded WebSocket has its own lifetime after the HTTP client closes.
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        trust_env => false,
        tls => #{cacertfile => CAFile}
    }),
    try
        {ok, Connection} = openai_realtime:connect(Client, #{model => <<"fake-model">>}),
        try
            Text = <<" {\"type\":\"fixture.echo\",\"text\":\"東京🙂\"} \n"/utf8>>,
            ok = openai_realtime_connection:send_raw(Connection, {text, Text}),
            {ok, Text} = openai_realtime_connection:recv_bytes(Connection, 2000),
            ok = openai:close(Client),
            Bytes = <<0, 255>>,
            ok = openai_realtime_connection:send_raw(Connection, {binary, Bytes}),
            {ok, Bytes} = openai_realtime_connection:recv_bytes(Connection, 2000),
            io:format("Raw text/binary exchange after HTTP close: ok~n")
        after
            ok = openai_realtime_connection:close(Connection)
        end
    after
        ok = openai:close(Client)
    end.
