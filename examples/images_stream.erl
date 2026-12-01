%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(images_stream).

-export([run/2]).

-doc "Local fixture example. No Responses image tool or automatic download.".
-spec run(binary(), file:filename_all()) -> ok.
run(Base, CAFile) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-capture-key">>,
        base_url => Base,
        tls => #{cacertfile => unicode:characters_to_binary(CAFile)},
        trust_env => false,
        max_retries => 0
    }),
    try
        {ok, RawResponse} = openai_images:generate(
            Client, #{prompt => <<"A blue square">>, stream => true}, #{
                response_mode => {raw, image_gen_event}
            }
        ),
        {ok, Stream} = openai_response:parse(RawResponse),
        {ok, Stream} = openai_response:parse(RawResponse),
        try
            loop(Stream)
        after
            ok = openai_stream:close(Stream)
        end
    after
        ok = openai:close(Client)
    end.

loop(Stream) ->
    case openai_stream:next(Stream) of
        {ok, EventResponse} ->
            case openai_response:to_map(EventResponse) of
                #{<<"type">> := Type} = Data ->
                    %% Base64 stays a wire string; do not print the complete media blob.
                    io:format("~s usage=~p base64_bytes=~p~n", [
                        Type,
                        maps:get(<<"usage">>, Data, null),
                        byte_size(maps:get(<<"b64_json">>, Data, <<>>))
                    ]);
                _ ->
                    io:format("Non-model event~n", [])
            end,
            loop(Stream);
        eos ->
            ok;
        {error, Error} ->
            io:format("Stream failed: ~p~n", [maps:get(kind, Error)]),
            ok
    end.
