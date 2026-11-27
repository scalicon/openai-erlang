%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(multipart_upload).

-moduledoc "Local HTTPS multipart example; fake key, generic Client API, explicit remote cleanup.".

-export([run/3, producer/1]).

-spec run(binary(), binary(), file:filename_all()) -> ok | {error, openai:error()}.
run(BaseURL, CAFile, Path) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-example-key">>,
        base_url => BaseURL,
        tls => #{cacertfile => CAFile},
        trust_env => false,
        max_retries => 0
    }),
    try
        case
            openai:post(Client, <<"/files">>, #{
                response_mode => {raw, json},
                headers => [{<<"Content-Type">>, <<"multipart/form-data">>}],
                json => #{<<"purpose">> => <<"user_data">>},
                files => [{<<"file">>, {<<"smoke.txt">>, {file, Path}, <<"text/plain">>}}]
            })
        of
            {ok, Raw} ->
                {ok, #{<<"id">> := ID} = File} = openai_response:parse(Raw),
                try
                    {ok, File} = openai_response:parse(Raw),
                    #{status := Status, request_id := RequestID} = openai_response:metadata(Raw),
                    io:format(
                        "Upload status: ~p; bytes: ~p; request ID: ~p~n",
                        [Status, maps:get(<<"bytes">>, File), RequestID]
                    ),
                    ok
                after
                    cleanup(Client, ID)
                end;
            {error, E} ->
                io:format("Upload failed: ~p~n", [maps:get(kind, E)]),
                {error, E}
        end
    after
        ok = openai:close(Client)
    end.

cleanup(Client, ID) ->
    Path = <<"/files/", (uri_string:quote(ID))/binary>>,
    case openai:delete(Client, Path, #{response_mode => json}) of
        {ok, #{<<"id">> := ID, <<"deleted">> := true}} ->
            case openai:get(Client, Path, #{response_mode => json}) of
                {error, #{status := 404}} -> ok;
                _ -> error(cleanup_unconfirmed)
            end;
        _ ->
            error(cleanup_unconfirmed)
    end.

-doc "Optional producer equivalent: lazy binary file, explicit reset/close, unknown length.".
-spec producer(file:filename_all()) -> openai_upload:producer().
producer(Path) ->
    #{
        open => fun() ->
            file:open(Path, [read, binary, raw])
        end,
        next => fun(IO, MaxBytes) ->
            case file:read(IO, MaxBytes) of
                {ok, B} -> {ok, B, IO};
                eof -> {eof, IO};
                {error, R} -> {error, R, IO}
            end
        end,
        reset => fun(IO) ->
            case file:position(IO, bof) of
                {ok, 0} -> {ok, IO};
                {error, R} -> {error, R, IO}
            end
        end,
        close => fun file:close/1
    }.
