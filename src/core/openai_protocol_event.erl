%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_protocol_event).

-moduledoc false.

-export([send/6]).

-doc "Validate and encode a typed client event before sending it.".
-spec send(
    openai_ws:connection(),
    openai_ws_event_schema:namespace(),
    binary(),
    map(),
    [atom()],
    [atom()]
) -> ok | {error, openai:error()}.
send(Connection, Namespace, Type, Params, Names, Required) ->
    case openai_request:resource_params(Params, Names) of
        {ok, Canonical} ->
            case
                lists:all(
                    fun(Name) ->
                        case maps:find(atom_to_binary(Name), Canonical) of
                            error -> false;
                            {ok, Value} -> Value =/= omit andalso Value =/= undefined
                        end
                    end,
                    Required
                )
            of
                true when Type =:= <<"content_part_buffer.append">> ->
                    append(Connection, Namespace, Canonical#{<<"type">> => Type});
                true ->
                    openai_protocol_connection:send(Connection, Namespace, Canonical#{
                        <<"type">> => Type
                    });
                false ->
                    invalid()
            end;
        Error ->
            Error
    end.

%% Build the append event for an input audio chunk.
-spec append(openai_ws:connection(), openai_ws_event_schema:namespace(), map()) ->
    ok | {error, openai:error()}.
append(Connection, Namespace, #{<<"data">> := Source} = Event) ->
    case audio_data(Source) of
        {ok, Data} ->
            openai_protocol_connection:send(Connection, Namespace, Event#{<<"data">> := Data});
        Error ->
            Error
    end.

%% Validate audio input before encoding it for the wire.
-spec audio_data(binary() | {file, file:filename_all()}) ->
    {ok, binary()} | {error, openai:error()}.
audio_data(Encoded) when is_binary(Encoded) -> {ok, Encoded};
audio_data({bytes, Bytes}) when is_binary(Bytes), byte_size(Bytes) =< 786432 ->
    {ok, base64:encode(Bytes)};
audio_data({path, Path}) when is_binary(Path); is_list(Path) ->
    case file:open(Path, [read, raw, binary]) of
        {ok, File} ->
            try
                audio_chunks(File, 786432, [])
            after
                file:close(File)
            end;
        {error, _} ->
            invalid()
    end;
audio_data({io, File}) when is_pid(File) -> audio_chunks(File, 786432, []);
audio_data({bytes, Bytes}) when is_binary(Bytes) -> too_large();
audio_data(_) ->
    invalid().

%% Bound the encoded data by the 1 MiB frame ceiling. The transport also
%% checks the complete event, including the buffer ID and JSON envelope.
-spec audio_chunks(file:io_device(), non_neg_integer(), [binary()]) ->
    {ok, binary()} | {error, openai:error()}.
audio_chunks(File, Remaining, Acc) ->
    case file:read(File, min(65536, Remaining + 1)) of
        eof ->
            {ok, base64:encode(iolist_to_binary(lists:reverse(Acc)))};
        {ok, Bin} when is_binary(Bin), byte_size(Bin) > Remaining -> too_large();
        {ok, Bin} when is_binary(Bin), byte_size(Bin) > 0 ->
            audio_chunks(File, Remaining - byte_size(Bin), [Bin | Acc]);
        _ ->
            invalid()
    end.

%% Report that the event exceeds the transport budget.
-spec too_large() -> {error, #{kind := body_too_large, message := <<_:272>>}}.
too_large() ->
    {error, #{kind => body_too_large, message => <<"Audio chunk exceeds frame capacity">>}}.

%% Reject invalid event parameters before any frame is sent.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:256>>}}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid protocol event arguments">>}}.
