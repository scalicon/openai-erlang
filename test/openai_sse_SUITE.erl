%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_sse_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, framing/1, captures/1, limits/1]).

all() ->
    [framing, captures, limits].

framing(_) ->
    Bytes = <<":comment\r\nid: first\rdata: {\"value\":\"東京\"}\r\n\r\n"/utf8>>,
    Expected = [
        #{
            event => undefined,
            data => <<"{\"value\":\"東京\"}"/utf8>>,
            id => <<"first">>,
            retry => undefined
        }
    ],
    lists:foreach(
        fun(N) ->
            <<A:N/binary, B/binary>> = Bytes,
            ?assertEqual(Expected, decode([A, B]))
        end,
        lists:seq(0, byte_size(Bytes))
    ),
    ?assertEqual([], decode([<<"data: unfinished">>])),
    ?assertEqual([], decode([<<"data: unfinished\n">>])),
    ?assertEqual(
        [
            #{event => <<"named">>, data => <<"one\ntwo">>, id => <<"stable">>, retry => 7},
            #{event => undefined, data => <<"next">>, id => <<"stable">>, retry => undefined},
            #{event => undefined, data => <<"end">>, id => <<>>, retry => undefined}
        ],
        decode([
            <<":comment\nignored:value\nretry: 7 \nevent: named\ndata: one\ndata: two\nid: stable\n\nid: bad",
                0, "\nretry: nope\ndata: next\n\nid:\ndata:end\n\n">>
        ])
    ),
    ?assertEqual(2, length(decode([<<"data: one\n\ndata: two\n\n">>]))),
    Heartbeat = <<"event: keepalive\ndata: {\"type\":\"keepalive\",\"sequence_number\":0}\n\n">>,
    ExpectedHeartbeat = decode([Heartbeat]),
    ?assertMatch([#{event := <<"keepalive">>}], ExpectedHeartbeat),
    lists:foreach(
        fun(N) ->
            <<Left:N/binary, Right/binary>> = Heartbeat,
            ?assertEqual(ExpectedHeartbeat, decode([Left, Right]))
        end,
        lists:seq(0, byte_size(Heartbeat))
    ),
    ?assertEqual(ExpectedHeartbeat, decode([<<X>> || <<X>> <= Heartbeat])),
    ?assertEqual([], decode([<<": keepalive\n\n">>])).

captures(Config) ->
    lists:foreach(
        fun(Name) ->
            {ok, B} = file:read_file(
                filename:join(proplists:get_value(data_dir, Config), Name ++ ".sse")
            ),
            {ok, J} = file:read_file(
                filename:join(proplists:get_value(data_dir, Config), Name ++ ".json")
            ),
            Events = [json:decode(maps:get(data, E)) || E <- decode([B])],
            ?assertEqual(json:decode(J), Events),
            ?assertEqual(Events, [
                json:decode(maps:get(data, E))
             || E <- decode([<<X>> || <<X>> <= B])
            ])
        end,
        ["text", "function", "structured", "background", "retrieve"]
    ).

limits(_) ->
    S = openai_sse:new(#{line_bytes => 3}),
    ?assertMatch({error, #{kind := stream_limit_exceeded}}, openai_sse:next(<<"data: x\n\n">>, S)),
    ?assertMatch(
        {error, #{kind := invalid_response}},
        openai_sse:next(<<"data: ", 255, "\n\n">>, openai_sse:new(#{}))
    ).

decode(Chunks) ->
    {Events, _} = lists:foldl(
        fun(B, {Acc, S}) ->
            drain(B, S, Acc)
        end,
        {[], openai_sse:new(#{})},
        Chunks
    ),
    Events.

drain(B, S, Acc) ->
    case openai_sse:next(B, S) of
        {event, E, Tail, New} -> drain(Tail, New, Acc ++ [E]);
        {more, New} -> {Acc, New}
    end.
