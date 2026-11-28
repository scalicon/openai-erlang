%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(images_stream).

-export([run/2]).

-doc "Local fixture example. No Responses image tool or automatic download.".
-spec run(binary(), file:filename_all()) -> ok.
run(Base, CA) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, C} = openai:new(#{
        api_key => <<"fake-capture-key">>,
        base_url => Base,
        tls => #{cacertfile => unicode:characters_to_binary(CA)},
        trust_env => false,
        max_retries => 0
    }),
    try
        {ok, Raw} = openai_images:generate(C, #{prompt => <<"A blue square">>, stream => true}, #{
            response_mode => {raw, image_gen_event}
        }),
        {ok, S} = openai_response:parse(Raw),
        {ok, S} = openai_response:parse(Raw),
        try
            loop(S)
        after
            ok = openai_stream:close(S)
        end
    after
        ok = openai:close(C)
    end.

loop(S) ->
    case openai_stream:next(S) of
        {ok, R} ->
            case openai_response:to_map(R) of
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
            loop(S);
        eos ->
            ok;
        {error, E} ->
            io:format("Stream failed: ~p~n", [maps:get(kind, E)]),
            ok
    end.
