%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%% See LICENSE.md in the project root for the full license text.

-module(realtime_raw).

-moduledoc "Local Cowboy raw Realtime echo; fake key, no OpenAI endpoint or generation.".

-export([run/2]).

-doc "Use the existing local WSS fixture base (/v1) and its PEM CA file.".
-spec run(binary(), binary()) -> ok.
run(BaseURL, CAFile) ->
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
