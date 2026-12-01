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
            {ok, RawResponse} ->
                {ok, #{<<"id">> := FileID} = File} = openai_response:parse(RawResponse),
                try
                    {ok, File} = openai_response:parse(RawResponse),
                    #{status := Status, request_id := RequestID} = openai_response:metadata(
                        RawResponse
                    ),
                    io:format(
                        "Upload status: ~p; bytes: ~p; request ID: ~p~n",
                        [Status, maps:get(<<"bytes">>, File), RequestID]
                    ),
                    ok
                after
                    cleanup(Client, FileID)
                end;
            {error, Error} ->
                io:format("Upload failed: ~p~n", [maps:get(kind, Error)]),
                {error, Error}
        end
    after
        ok = openai:close(Client)
    end.

cleanup(Client, FileID) ->
    Path = <<"/files/", (uri_string:quote(FileID))/binary>>,
    case openai:delete(Client, Path, #{response_mode => json}) of
        {ok, #{<<"id">> := FileID, <<"deleted">> := true}} ->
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
        next => fun(FileDevice, MaxBytes) ->
            case file:read(FileDevice, MaxBytes) of
                {ok, ChunkBytes} -> {ok, ChunkBytes, FileDevice};
                eof -> {eof, FileDevice};
                {error, FileErrorReason} -> {error, FileErrorReason, FileDevice}
            end
        end,
        reset => fun(FileDevice) ->
            case file:position(FileDevice, bof) of
                {ok, 0} -> {ok, FileDevice};
                {error, FileErrorReason} -> {error, FileErrorReason, FileDevice}
            end
        end,
        close => fun file:close/1
    }.
