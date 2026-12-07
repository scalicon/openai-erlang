%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_driver_SUITE).

-moduledoc "Pure PCM/WAV and cooperative application audio-driver contracts; no devices, native backend or external requests.".

-include_lib("stdlib/include/assert.hrl").

-export([
    public_audio_roundtrip/1,
    response_body_sources/1,
    body_source_cancel_resume/1,
    body_source_worker_death/1,
    body_source_failure_cleanup/1,
    body_source_owner_death/1
]).
-export([
    stream_float32_bound/1,
    all/0,
    suite/0,
    init_per_testcase/2,
    end_per_testcase/2,
    deadline_after_callback/1,
    stream_bound_before_conversion/1
]).
-export([
    pcm_extrema/1,
    capture_cleanup/1,
    playback_padding/1,
    stream_backpressure/1,
    cancel_and_drain/1,
    owner_death_cleanup/1,
    kind_isolation/1,
    partial_failure/1
]).

all() ->
    [
        public_audio_roundtrip,
        response_body_sources,
        body_source_cancel_resume,
        body_source_worker_death,
        body_source_failure_cleanup,
        body_source_owner_death,
        stream_float32_bound,
        pcm_extrema,
        deadline_after_callback,
        stream_bound_before_conversion,
        capture_cleanup,
        playback_padding,
        stream_backpressure,
        cancel_and_drain,
        owner_death_cleanup,
        kind_isolation,
        partial_failure
    ].

suite() -> [{timetrap, {seconds, 30}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    Config.

end_per_testcase(_, _) -> ok = application:stop(openai).

-doc "PCM16 extrema preserve pinned division32767, WAV float clipping uses32767 and int8 is shifted; incomplete frames/nonfinite float data is rejected.".
pcm_extrema(_) ->
    PCM = #{
        data => <<-32768:16/little-signed, 0:16/little, 32767:16/little>>,
        dtype => int16,
        channels => 1
    },
    {ok, #{data := <<Minimum:32/little-float, 0.0:32/little-float, 1.0:32/little-float>>}} = openai_audio_pcm:float32(
        PCM
    ),
    ?assertEqual(-1.000030517578125, Minimum),
    {ok, {<<"audio.wav">>, Wav, <<"audio/wav">>}} = openai_audio_input:to_wav(PCM),
    <<"RIFF", 42:32/little, "WAVEfmt ", 16:32/little, 1:16/little, 1:16/little, 24000:32/little,
        48000:32/little, 2:16/little, 16:16/little, "data", 6:32/little, -32768:16/little-signed,
        0:16/little, 32767:16/little>> = Wav,
    {ok, {_, Shifted, _}} = openai_audio_input:to_wav(#{
        data => <<128, 0, 127>>, dtype => int8, channels => 1
    }),
    <<_:44/binary, 0, 128, 255>> = Shifted,
    {ok, {_, Clipped, _}} = openai_audio_input:to_wav(#{
        data => <<-2.0:32/little-float, 0.5:32/little-float, 2.0:32/little-float>>,
        dtype => float32,
        channels => 1
    }),
    <<_:44/binary, -32767:16/little-signed, 16383:16/little-signed, 32767:16/little-signed>> =
        Clipped,
    ?assertMatch(
        {error, #{kind := invalid_argument}}, openai_audio_input:to_wav(PCM#{data := <<1>>})
    ),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        openai_audio_input:to_wav(PCM#{dtype := float32, data := <<0, 0, 128, 127>>})
    ).

-doc "Capture constructor is inert; known bytes produce a WAV and the per-call session stops/acknowledges cleanup exactly once while the borrowed driver remains available.".
capture_cleanup(_) ->
    with_client(fun(Client) ->
        Counter = atomics:new(3, []),
        Driver = capture_driver(Counter, fun(_, _, _) ->
            case atomics:add_get(Counter, 3, 1) of
                1 -> {ok, <<1:16/little, 2:16/little>>};
                _ -> eof
            end
        end),
        {ok, Input} = openai_audio_input:new(Client, #{driver => Driver}),
        ?assertEqual(0, atomics:get(Counter, 1)),
        {ok, {_, Bytes, _}} = openai_audio_input:record(Input, #{}),
        <<_:44/binary, 1:16/little, 2:16/little>> = Bytes,
        ?assertEqual(1, atomics:get(Counter, 1)),
        ?assertEqual(1, atomics:get(Counter, 2)),
        ?assertMatch({ok, #{status := closed}}, openai_audio_input:close(Input)),
        ?assertMatch({ok, #{status := closed}}, openai_audio_input:close(Input))
    end).

-doc "Playback writes finite float32 blocks, pads only the final complete frame block and preserves the un-clipped negative PCM16 endpoint.".
playback_padding(_) ->
    with_client(fun(Client) ->
        Parent = self(),
        Driver = playback_driver(fun(_, Bytes, _) ->
            Parent ! {written, Bytes},
            ok
        end),
        {ok, Player} = openai_audio_player:new(Client, #{driver => Driver}),
        ok = openai_audio_player:play(Player, <<-32768:16/little-signed, 32767:16/little-signed>>),
        receive
            {written, <<-1.000030517578125:32/little-float, 1.0:32/little-float, Padding/binary>>} ->
                ?assertEqual(binary:copy(<<0>>, 1022 * 4), Padding)
        after 2000 -> error(no_playback_block)
        end,
        ?assertMatch({ok, #{status := closed}}, openai_audio_player:close(Player))
    end).

-doc "Pull source cannot advance while write awaits acknowledgement; final padding and the50-block item bound are enforced without a device producer process.".
stream_backpressure(_) ->
    with_client(fun(Client) ->
        Parent = self(),
        Counter = atomics:new(1, []),
        Gate = make_ref(),
        Driver = playback_driver(fun(_, _, _) ->
            Parent ! {write_waiting, self()},
            receive
                {Gate, continue} -> ok
            end
        end),
        {ok, Player} = openai_audio_player:new(Client, #{driver => Driver}),
        Source = fun() ->
            atomics:add(Counter, 1, 1),
            {ok, #{data => binary:copy(<<0>>, 4096), dtype => float32, channels => 1}, fun() ->
                atomics:add(Counter, 1, 1),
                eof
            end}
        end,
        Job = async(fun() -> openai_audio_player:play_stream(Player, Source) end),
        receive
            {write_waiting, Worker} ->
                ?assertEqual(1, atomics:get(Counter, 1)),
                Worker ! {Gate, continue}
        after 2000 -> error(no_write_wait)
        end,
        ?assertEqual(ok, result(Job)),
        ?assertEqual(2, atomics:get(Counter, 1)),
        ?assertMatch(
            {error, #{kind := capacity_exceeded}},
            openai_audio_player:play_stream(
                Player,
                fun() ->
                    {ok, #{data => binary:copy(<<0>>, 51 * 4096), dtype => float32, channels => 1},
                        fun() -> eof end}
                end
            )
        ),
        {ok, #{status := closed}} = openai_audio_player:close(Player)
    end).

-doc "Concurrent capture is busy; close drains instead of cancelling, explicit cancel is observed by the cooperative read and stop/await occur before the result.".
cancel_and_drain(_) ->
    with_client(fun(Client) ->
        Parent = self(),
        Counter = atomics:new(3, []),
        Read = fun(_, _, #{cancelled := Cancelled}) ->
            Parent ! {reading, self()},
            wait_cancel(Cancelled),
            {error, cancelled}
        end,
        {ok, Input} = openai_audio_input:new(Client, #{driver => capture_driver(Counter, Read)}),
        Job = async(fun() -> openai_audio_input:record(Input, #{}) end),
        receive
            {reading, _} -> ok
        after 2000 -> error(no_capture)
        end,
        ?assertMatch({error, #{kind := busy}}, openai_audio_input:record(Input, #{})),
        ?assertMatch({ok, #{status := draining}}, openai_audio_input:close(Input)),
        ok = openai_audio_input:cancel(Input),
        ?assertMatch({error, _}, result(Job)),
        ?assertEqual(1, atomics:get(Counter, 2)),
        ?assertMatch({ok, #{status := closed}}, openai_audio_input:close(Input))
    end).

-doc "Owner death is observed through the Control callback; its registered worker confirms session cleanup before the lifecycle can admit another recording.".
owner_death_cleanup(_) ->
    with_client(fun(Client) ->
        Parent = self(),
        Counter = atomics:new(3, []),
        Driver = capture_driver(Counter, fun(_, _, #{cancelled := Cancelled}) ->
            Parent ! {reading, self()},
            wait_cancel(Cancelled),
            {error, cancelled}
        end),
        {ok, Input} = openai_audio_input:new(Client, #{driver => Driver}),
        {Owner, Monitor, _} = async(fun() -> openai_audio_input:record(Input, #{}) end),
        receive
            {reading, _} -> ok
        after 2000 -> error(no_capture)
        end,
        exit(Owner, kill),
        receive
            {'DOWN', Monitor, process, Owner, killed} -> ok
        after 2000 -> error(owner_alive)
        end,
        wait_counter(Counter, 2, 1),
        {ok, #{status := closed}} = openai_audio_input:close(Input)
    end).

-doc "Wrong-kind run and close are rejected before callbacks or lifecycle mutation in both audio directions; the original handles remain usable.".
kind_isolation(_) ->
    with_client(fun(Client) ->
        Counter = atomics:new(3, []),
        {ok, Input} = openai_audio_input:new(Client, #{
            driver => capture_driver(Counter, fun(_, _, _) -> eof end)
        }),
        {ok, Player} = openai_audio_player:new(Client, #{
            driver => playback_driver(fun(_, _, _) -> ok end)
        }),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            invalid_handle_call(openai_audio_input, record, [Player, #{}])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            invalid_handle_call(openai_audio_input, close, [Player])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            invalid_handle_call(openai_audio_player, play, [Input, <<>>])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            invalid_handle_call(openai_audio_player, close, [Input])
        ),
        ?assertEqual(0, atomics:get(Counter, 1)),
        {ok, _} = openai_audio_input:record(Input, #{return_pcm => true}),
        ok = openai_audio_player:play(Player, <<>>),
        {ok, _} = openai_audio_input:close(Input),
        {ok, _} = openai_audio_player:close(Player)
    end).

-doc "Incomplete capture frames return a safe partial error and stop/await; failed cleanup closes the handle instead of allowing uncertain resource reuse.".
partial_failure(_) ->
    with_client(fun(Client) ->
        Counter = atomics:new(3, []),
        Driver = capture_driver(Counter, fun(_, _, _) -> {ok, <<1>>} end),
        {ok, Input} = openai_audio_input:new(Client, #{driver => Driver}),
        ?assertMatch(
            {error, #{kind := invalid_response, partial := #{frames := 0}}},
            openai_audio_input:record(Input, #{})
        ),
        ?assertEqual(1, atomics:get(Counter, 2)),
        {ok, _} = openai_audio_input:close(Input),
        {ok, Unconfirmed} = openai_audio_input:new(Client, #{
            driver => Driver#{
                read := fun(_, _, _) -> eof end,
                await_closed := fun(_, _) -> {error, timeout} end
            }
        }),
        ?assertMatch(
            {error, #{kind := cleanup_timeout, cleanup := unconfirmed}},
            openai_audio_input:record(Unconfirmed, #{})
        ),
        ?assertMatch({error, #{kind := closed}}, openai_audio_input:record(Unconfirmed, #{}))
    end).

with_client(Check) ->
    {ok, Client} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    try
        Check(Client)
    after
        ok = openai:close(Client)
    end.

capture_driver(Counter, Read) ->
    #{
        open => fun(_, _) ->
            atomics:add(Counter, 1, 1),
            {ok, make_ref()}
        end,
        read => Read,
        stop => fun(_) -> ok end,
        await_closed => fun(_, 2000) ->
            atomics:add(Counter, 2, 1),
            ok
        end
    }.

playback_driver(Write) ->
    #{
        open => fun(_, _) -> {ok, make_ref()} end,
        write => Write,
        stop => fun(_) -> ok end,
        await_closed => fun(_, 2000) -> ok end
    }.

async(Call) ->
    Parent = self(),
    Ref = make_ref(),
    {Worker, Monitor} = spawn_monitor(fun() -> Parent ! {Ref, Call()} end),
    {Worker, Monitor, Ref}.

result({Worker, Monitor, Ref}) ->
    receive
        {Ref, Result} ->
            receive
                {'DOWN', Monitor, process, Worker, normal} -> Result
            after 2000 -> error(worker_alive)
            end
    after 3000 -> error(no_result)
    end.

wait_cancel(Cancelled) ->
    case Cancelled() of
        true -> ok;
        false -> receive
            after 1 -> wait_cancel(Cancelled)
            end
    end.

wait_counter(Counter, Index, Value) ->
    wait_counter(Counter, Index, Value, erlang:monotonic_time(millisecond) + 2000).

wait_counter(Counter, Index, Value, Deadline) ->
    case atomics:get(Counter, Index) of
        Value ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            receive
            after 1 -> wait_counter(Counter, Index, Value, Deadline)
            end
    end.

%% Exercise intentionally wrong opaque inputs through the established dynamic boundary.
invalid_handle_call(Module, Function, Arguments) -> apply(Module, Function, Arguments).

-doc "A cancellation callback released after its finite budget returns false once; no read effect follows, and the already-open session is stopped and confirmed.".
deadline_after_callback(_) ->
    with_client(fun(Client) ->
        Parent = self(),
        Calls = atomics:new(1, []),
        Counter = atomics:new(3, []),
        Driver = (capture_driver(Counter, fun(_, _, _) ->
            atomics:add(Counter, 3, 1),
            eof
        end))#{
            open => fun(_, #{remaining_ms := Remaining}) ->
                Parent ! {opened_budget, erlang:monotonic_time(millisecond) + Remaining},
                atomics:add(Counter, 1, 1),
                {ok, make_ref()}
            end
        },
        {ok, Input} = openai_audio_input:new(Client, #{driver => Driver}),
        Job = async(fun() ->
            openai_audio_input:record(Input, #{
                timeout_ms => 100,
                cancelled => fun() ->
                    case atomics:add_get(Calls, 1, 1) of
                        3 ->
                            Parent ! {cancel_check, self()},
                            receive
                                continue -> false
                            end;
                        _ ->
                            false
                    end
                end
            })
        end),
        Deadline =
            receive
                {opened_budget, At} -> At
            after 2000 -> error(no_open)
            end,
        Worker =
            receive
                {cancel_check, Pid} -> Pid
            after 2000 -> error(no_callback)
            end,
        receive
        after max(0, Deadline - erlang:monotonic_time(millisecond) + 1) -> ok
        end,
        Worker ! continue,
        ?assertMatch({error, #{kind := timeout, partial := #{frames := 0}}}, result(Job)),
        ?assertEqual(3, atomics:get(Calls, 1)),
        ?assertEqual(0, atomics:get(Counter, 3)),
        ?assertEqual(1, atomics:get(Counter, 1)),
        ?assertEqual(1, atomics:get(Counter, 2)),
        {ok, _} = openai_audio_input:close(Input)
    end).

-doc "Oversized streaming PCM16 is rejected before float32 conversion/allocation; accepted boundary and unrestricted ordinary play retain padding and cleanup.".
stream_bound_before_conversion(_) ->
    with_client(fun(Client) ->
        Parent = self(),
        Counter = atomics:new(3, []),
        Driver = (playback_driver(fun(_, _, _) ->
            atomics:add(Counter, 3, 1),
            ok
        end))#{
            stop => fun(_) ->
                atomics:add(Counter, 1, 1),
                ok
            end,
            await_closed => fun(_, 2000) ->
                atomics:add(Counter, 2, 1),
                ok
            end
        },
        {ok, Player} = openai_audio_player:new(Client, #{driver => Driver}),
        Oversized = #{
            data => binary:copy(<<1:16/little>>, 50 * 1024 + 1), dtype => int16, channels => 1
        },
        Pull = fun() ->
            Parent ! {pull_ready, self()},
            receive
                continue -> {ok, Oversized, fun() -> eof end}
            end
        end,
        Job = async(fun() -> openai_audio_player:play_stream(Player, Pull) end),
        Worker =
            receive
                {pull_ready, Pid} -> Pid
            after 2000 -> error(no_pull)
            end,
        {match_spec, false} = erlang:trace_info({openai_audio_pcm, float32, 1}, match_spec),
        _ = erlang:trace_pattern({openai_audio_pcm, float32, 1}, true, [local]),
        _ = erlang:trace(Worker, true, [call]),
        try
            Worker ! continue,
            ?assertMatch({error, #{kind := capacity_exceeded}}, result(Job)),
            Delivered = erlang:trace_delivered(all),
            receive
                {trace_delivered, all, Delivered} -> ok
            after 2000 -> error(no_trace_barrier)
            end,
            receive
                {trace, _, call, {openai_audio_pcm, float32, _}} -> error(converted_before_bound)
            after 0 -> ok
            end
        after
            _ = erlang:trace_pattern({openai_audio_pcm, float32, 1}, false, [local])
        end,
        ?assertEqual(0, atomics:get(Counter, 3)),
        ?assertEqual(1, atomics:get(Counter, 1)),
        ?assertEqual(1, atomics:get(Counter, 2)),
        Boundary = Oversized#{data := binary:copy(<<1:16/little>>, 50 * 1024)},
        ok = openai_audio_player:play_stream(Player, fun() -> {ok, Boundary, fun() -> eof end} end),
        ?assertEqual(50, atomics:get(Counter, 3)),
        ok = openai_audio_player:play(Player, Oversized),
        ?assertEqual(101, atomics:get(Counter, 3)),
        {ok, _} = openai_audio_player:close(Player)
    end).

-doc "Oversized float32 is rejected before a sample walk; valid limits, incomplete frames and all IEEE754 nonfinite encodings preserve no-write and session-cleanup guarantees.".
stream_float32_bound(_) ->
    with_client(fun(Client) ->
        Parent = self(),
        Counter = atomics:new(3, []),
        Driver = (playback_driver(fun(_, _, _) ->
            atomics:add(Counter, 3, 1),
            ok
        end))#{
            stop => fun(_) ->
                atomics:add(Counter, 1, 1),
                ok
            end,
            await_closed => fun(_, 2000) ->
                atomics:add(Counter, 2, 1),
                ok
            end
        },
        {ok, Player} = openai_audio_player:new(Client, #{driver => Driver}),
        Oversized = #{
            data => binary:copy(<<0:32/little>>, 50 * 1024 + 1), dtype => float32, channels => 1
        },
        Pull = fun() ->
            Parent ! {float_pull_ready, self()},
            receive
                continue -> {ok, Oversized, fun() -> eof end}
            end
        end,
        Job = async(fun() -> openai_audio_player:play_stream(Player, Pull) end),
        Worker =
            receive
                {float_pull_ready, Pid} -> Pid
            after 2000 -> error(no_pull)
            end,
        lists:foreach(
            fun(Function) ->
                {match_spec, false} = erlang:trace_info(
                    {openai_audio_pcm, Function, 1}, match_spec
                ),
                _ = erlang:trace_pattern({openai_audio_pcm, Function, 1}, true, [local])
            end,
            [validate, float32]
        ),
        _ = erlang:trace(Worker, true, [call]),
        try
            Worker ! continue,
            ?assertMatch({error, #{kind := capacity_exceeded}}, result(Job)),
            Delivered = erlang:trace_delivered(all),
            receive
                {trace_delivered, all, Delivered} -> ok
            after 2000 -> error(no_trace_barrier)
            end,
            assert_no_sample_walk()
        after
            lists:foreach(
                fun(Function) ->
                    _ = erlang:trace_pattern({openai_audio_pcm, Function, 1}, false, [local])
                end,
                [validate, float32]
            )
        end,
        ?assertEqual(0, atomics:get(Counter, 3)),
        ?assertEqual(1, atomics:get(Counter, 1)),
        ?assertEqual(1, atomics:get(Counter, 2)),
        Invalid = [
            <<0, 0, 0>>,
            <<16#7f800000:32/little>>,
            <<16#ff800000:32/little>>,
            <<16#7fc00001:32/little>>,
            <<16#7f800001:32/little>>
        ],
        lists:foreach(
            fun(Bytes) ->
                Stops = atomics:get(Counter, 1),
                PCM = Oversized#{data := Bytes},
                ?assertNot(openai_audio_pcm:validate(PCM)),
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai_audio_player:play_stream(Player, fun() -> {ok, PCM, fun() -> eof end} end)
                ),
                ?assertEqual(0, atomics:get(Counter, 3)),
                ?assertEqual(Stops + 1, atomics:get(Counter, 1)),
                ?assertEqual(Stops + 1, atomics:get(Counter, 2))
            end,
            Invalid
        ),
        Boundary = Oversized#{data := binary:copy(<<0:32/little>>, 50 * 1024)},
        ok = openai_audio_player:play_stream(Player, fun() -> {ok, Boundary, fun() -> eof end} end),
        ?assertEqual(50, atomics:get(Counter, 3)),
        ok = openai_audio_player:play(Player, Oversized),
        ?assertEqual(101, atomics:get(Counter, 3)),
        ?assert(
            openai_audio_pcm:validate(Oversized#{
                data := <<16#7f7fffff:32/little, 16#80000000:32/little, 1:32/little>>
            })
        ),
        {ok, _} = openai_audio_player:close(Player)
    end).

assert_no_sample_walk() ->
    receive
        {trace, _, call, {openai_audio_pcm, validate, [#{data := <<>>}]}} ->
            assert_no_sample_walk();
        {trace, _, call, {openai_audio_pcm, validate, _}} ->
            error(samples_examined_before_bound);
        {trace, _, call, {openai_audio_pcm, float32, _}} ->
            error(converted_before_bound)
    after 0 -> ok
    end.

-doc "Public buffered Response and lazy Body inputs decode identical PCM bytes, preserve metadata/repeated reads and remain borrowed after playback, including gzip input.".
response_body_sources(_) ->
    Samples = <<-32768:16/little-signed, 32767:16/little-signed>>,
    lists:foreach(
        fun(Encoding) ->
            Wire =
                case Encoding of
                    identity -> Samples;
                    gzip -> zlib:gzip(Samples)
                end,
            Headers = #{
                <<"content-type">> => <<"application/octet-stream">>,
                <<"x-request-id">> => <<"req_audio_source">>,
                <<"content-encoding">> => atom_to_binary(Encoding)
            },
            Step = #{response => #{status => 200, headers => Headers, body => Wire}},
            with_audio_fixture(#{routes => #{<<"/v1/pcm">> => [Step, Step]}}, fun(Client) ->
                Counter = atomics:new(4, []),
                {ok, Player} = openai_audio_player:new(Client, #{driver => source_driver(Counter)}),
                {ok, Response} = openai:get(Client, <<"/pcm">>, #{response_mode => binary}),
                Meta = openai_response:metadata(Response),
                ok = openai_audio_player:play(Player, Response),
                assert_source_samples(Counter),
                ?assertEqual({ok, Samples}, openai_response:read(Response)),
                ?assertEqual(Meta, openai_response:metadata(Response)),
                {ok, ResponseBody} = openai:get(Client, <<"/pcm">>, #{
                    response_mode => {body, binary}
                }),
                BodyMeta = openai_body:metadata(ResponseBody),
                try
                    ok = openai_audio_player:play(Player, ResponseBody),
                    assert_source_samples(Counter),
                    ?assertEqual({ok, Samples}, openai_body:read(ResponseBody)),
                    ?assertEqual({ok, Samples}, openai_body:read(ResponseBody)),
                    ?assertEqual(BodyMeta, openai_body:metadata(ResponseBody)),
                    ?assertEqual(2, atomics:get(Counter, 1)),
                    ?assertEqual(2, atomics:get(Counter, 2)),
                    ?assertEqual(2, atomics:get(Counter, 3)),
                    ?assertEqual(2, atomics:get(Counter, 4)),
                    ?assertEqual(true, openai_body:is_closed(ResponseBody)),
                    {ok, _} = openai_audio_player:close(Player),
                    ?assertEqual({ok, Samples}, openai_body:read(ResponseBody))
                after
                    ok = openai_body:release(ResponseBody)
                end
            end)
        end,
        [identity, gzip]
    ).

-doc "Cancel only the admitted audio materialization: no device opens, foreign reads cannot borrow ownership, partial decoded/raw bytes resume without a second HTTP request, and admission is reusable.".
body_source_cancel_resume(_) ->
    with_audio_fixture(#{observer => self()}, fun(Client) ->
        Counter = atomics:new(4, []),
        {ok, Player} = openai_audio_player:new(Client, #{driver => source_driver(Counter)}),
        {ok, ResponseBody} = openai:get(Client, <<"/chunks">>, #{response_mode => {body, binary}}),
        Handler = audio_stream_handler(),
        try
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                audio_boundary_call(openai_audio_player, play, [
                    Player, ResponseBody, #{return_pcm => true}
                ])
            ),
            ?assertMatch(
                {error, #{kind := not_owner}},
                result(
                    async(fun() ->
                        openai_audio_player:play(Player, ResponseBody)
                    end)
                )
            ),
            Prefix = <<-32768:16/little-signed>>,
            Tail = <<32767:16/little-signed>>,
            Handler ! {chunk, Prefix},
            Meta = openai_body:metadata(ResponseBody),
            Parent = self(),
            Canceller = async(fun() ->
                await_audio_source(ResponseBody, erlang:monotonic_time(millisecond) + 2000),
                await_audio_prefix(ResponseBody, erlang:monotonic_time(millisecond) + 2000),
                ?assertMatch({error, #{kind := busy}}, openai_audio_player:play(Player, Prefix)),
                ok = openai_audio_player:cancel(Player),
                Parent ! source_cancelled,
                ok
            end),
            ?assertMatch(
                {error, #{kind := cancelled, partial := #{frames := 0}}},
                openai_audio_player:play(Player, ResponseBody)
            ),
            ?assertEqual(ok, result(Canceller)),
            receive
                source_cancelled -> ok
            after 1000 -> error(no_cancel)
            end,
            ?assertEqual(0, atomics:get(Counter, 1)),
            ?assertEqual(false, openai_body:is_closed(ResponseBody)),
            ?assertEqual(Meta, openai_body:metadata(ResponseBody)),
            Handler ! {finish, Tail},
            ?assertEqual({ok, <<Prefix/binary, Tail/binary>>}, openai_body:read(ResponseBody)),
            ?assertEqual({ok, <<Prefix/binary, Tail/binary>>}, openai_body:read(ResponseBody)),
            ok = openai_audio_player:play(Player, ResponseBody),
            ?assertEqual(1, atomics:get(Counter, 1)),
            ?assertEqual(1, atomics:get(Counter, 4)),
            {ok, _} = openai_audio_player:close(Player)
        after
            ok = openai_body:release(ResponseBody)
        end
    end).

-doc "An audio worker killed after confirmed partial Body materialization promptly releases admission without opening a driver or releasing the borrowed source; its owner resumes exact bytes and reuses playback with an empty reply/monitor mailbox.".
body_source_worker_death(_) ->
    with_audio_fixture(#{observer => self()}, fun(Client) ->
        Parent = self(),
        Counter = atomics:new(4, []),
        Announced = atomics:new(1, []),
        Prefix = <<-32768:16/little-signed>>,
        Tail = <<32767:16/little-signed>>,
        {ok, Player} = openai_audio_player:new(Client, #{driver => source_driver(Counter)}),
        {Owner, OwnerMonitor, _} =
            Job = async(fun() ->
                {ok, ResponseBody} = openai:get(Client, <<"/chunks">>, #{
                    response_mode => {body, binary}
                }),
                try
                    Metadata = openai_body:metadata(ResponseBody),
                    Parent ! {source_owner, self(), ResponseBody},
                    receive
                        start_playback -> ok
                    end,
                    Cancelled = fun() ->
                        case atomics:compare_exchange(Announced, 1, 0, 1) of
                            ok ->
                                Parent ! {materializing_worker, self()},
                                ok;
                            _ ->
                                ok
                        end,
                        false
                    end,
                    Playback = openai_audio_player:play(Player, ResponseBody, #{
                        cancelled => Cancelled
                    }),
                    {messages, Messages} = process_info(self(), messages),
                    Parent ! {playback_returned, Playback, Messages},
                    receive
                        resume_source -> ok
                    end,
                    ?assertEqual(false, openai_body:is_closed(ResponseBody)),
                    ?assertEqual(Metadata, openai_body:metadata(ResponseBody)),
                    ?assertEqual(
                        {ok, <<Prefix/binary, Tail/binary>>}, openai_body:read(ResponseBody)
                    ),
                    ?assertEqual(
                        {ok, <<Prefix/binary, Tail/binary>>}, openai_body:read(ResponseBody)
                    ),
                    ok = openai_audio_player:play(Player, ResponseBody),
                    {messages, FinalMessages} = process_info(self(), messages),
                    ?assertEqual([], FinalMessages),
                    ok
                after
                    ok = openai_body:release(ResponseBody)
                end
            end),
        try
            ResponseBody =
                receive
                    {source_owner, Owner, Source} -> Source
                after 2000 -> error(no_source_owner)
                end,
            Handler = audio_stream_handler(),
            Handler ! {chunk, Prefix},
            Owner ! start_playback,
            Worker =
                receive
                    {materializing_worker, Materializer} -> Materializer
                after 2000 -> error(no_audio_worker)
                end,
            ?assertNotEqual(Owner, Worker),
            await_audio_source(ResponseBody, erlang:monotonic_time(millisecond) + 2000),
            await_audio_prefix(ResponseBody, erlang:monotonic_time(millisecond) + 2000),
            WorkerMonitor = monitor(process, Worker),
            exit(Worker, kill),
            receive
                {'DOWN', WorkerMonitor, process, Worker, killed} -> ok
            after 2000 -> error(audio_worker_survived)
            end,
            receive
                {playback_returned, Playback, Messages} ->
                    ?assertMatch({error, #{kind := callback_failed}}, Playback),
                    ?assertEqual([], Messages)
            after 2000 -> error(audio_admission_stuck_after_worker_death)
            end,
            ?assertEqual(0, atomics:get(Counter, 1)),
            ?assertEqual(0, atomics:get(Counter, 2)),
            ?assertEqual(false, openai_body:is_closed(ResponseBody)),
            Handler ! {finish, Tail},
            Owner ! resume_source,
            ?assertEqual(ok, result(Job)),
            assert_source_samples(Counter),
            ?assertEqual(1, atomics:get(Counter, 1)),
            ?assertEqual(1, atomics:get(Counter, 2)),
            ?assertEqual(1, atomics:get(Counter, 3)),
            ?assertEqual(1, atomics:get(Counter, 4)),
            receive
                {fixture_request, _, #{path := <<"/v1/chunks">>}} -> ok
            after 2000 -> error(no_original_source_request)
            end,
            receive
                {fixture_request, _, _} -> error(unexpected_second_source_request)
            after 0 -> ok
            end
        after
            case is_process_alive(Owner) of
                true ->
                    exit(Owner, kill),
                    receive
                        {'DOWN', OwnerMonitor, process, Owner, _} -> ok
                    end;
                false ->
                    ok
            end,
            demonitor(OwnerMonitor, [flush]),
            {ok, _} = openai_audio_player:close(Player)
        end
    end).

-doc "A finite audio deadline pauses borrowed Body reading; source limits and malformed PCM fail before device effects. Each handle can be closed/reused and Body metadata/cache remains with its owner.".
body_source_failure_cleanup(_) ->
    with_audio_fixture(#{observer => self()}, fun(Client) ->
        Counter = atomics:new(4, []),
        {ok, Player} = openai_audio_player:new(Client, #{driver => source_driver(Counter)}),
        {ok, ResponseBody} = openai:get(Client, <<"/chunks">>, #{response_mode => {body, binary}}),
        Handler = audio_stream_handler(),
        try
            ?assertMatch(
                {error, #{kind := timeout}},
                openai_audio_player:play(Player, ResponseBody, #{timeout_ms => 40})
            ),
            ?assertEqual(false, openai_body:is_closed(ResponseBody)),
            Handler ! {finish, <<1, 0>>},
            ?assertEqual({ok, <<1, 0>>}, openai_body:read(ResponseBody))
        after
            ok = openai_body:release(ResponseBody)
        end,
        {ok, OddBody} = openai:get(Client, <<"/chunks">>, #{response_mode => {body, binary}}),
        OddHandler = audio_stream_handler(),
        OddHandler ! {finish, <<1, 2, 3>>},
        try
            ?assertMatch(
                {error, #{kind := invalid_argument}}, openai_audio_player:play(Player, OddBody)
            ),
            ?assertEqual({ok, <<1, 2, 3>>}, openai_body:read(OddBody))
        after
            ok = openai_body:release(OddBody)
        end,
        lists:foreach(
            fun(Limit) ->
                {ok, LimitedBody} = openai:get(
                    Client,
                    <<"/chunks">>,
                    #{response_mode => {body, binary}, body_limits => #{Limit => 1}}
                ),
                LimitedHandler = audio_stream_handler(),
                LimitedHandler ! {finish, <<1, 0>>},
                try
                    ?assertMatch(
                        {error, #{kind := body_too_large}},
                        openai_audio_player:play(Player, LimitedBody)
                    ),
                    ?assertEqual(true, openai_body:is_closed(LimitedBody))
                after
                    ok = openai_body:release(LimitedBody)
                end
            end,
            [raw_bytes, decoded_bytes]
        ),
        ?assertEqual(0, atomics:get(Counter, 1)),
        ok = openai_audio_player:play(Player, <<1, 0>>),
        ?assertEqual(1, atomics:get(Counter, 1)),
        {ok, _} = openai_audio_player:close(Player)
    end).

-doc "Owner death during a borrowed Body read ends the Body and the registered audio worker before Client cleanup; the native driver is never opened.".
body_source_owner_death(_) ->
    with_audio_fixture(#{observer => self()}, fun(Client) ->
        Counter = atomics:new(4, []),
        {ok, Player} = openai_audio_player:new(Client, #{driver => source_driver(Counter)}),
        Parent = self(),
        {Owner, OwnerMonitor} = spawn_monitor(fun() ->
            {ok, ResponseBody} = openai:get(Client, <<"/chunks">>, #{
                response_mode => {body, binary}
            }),
            Parent ! {source_body, ResponseBody},
            _ = openai_audio_player:play(Player, ResponseBody)
        end),
        ResponseBody =
            receive
                {source_body, Body} -> Body
            after 2000 -> error(no_source_body)
            end,
        _Handler = audio_stream_handler(),
        await_audio_source(ResponseBody, erlang:monotonic_time(millisecond) + 2000),
        BodyState = audio_body_state(ResponseBody),
        #{pid := BodyPid} = binary_to_term(term_to_binary(ResponseBody), [safe]),
        BodyMonitor = monitor(process, BodyPid),
        Driver = maps:get(driver, BodyState),
        DriverMonitor = monitor(process, Driver),
        exit(Owner, kill),
        receive
            {'DOWN', OwnerMonitor, process, Owner, killed} -> ok
        after 2000 -> error(owner_alive)
        end,
        receive
            {'DOWN', BodyMonitor, process, BodyPid, _} -> ok
        after 2000 -> error(source_alive)
        end,
        receive
            {'DOWN', DriverMonitor, process, Driver, _} -> ok
        after 2000 -> error(source_driver_alive)
        end,
        await_audio_closed(Player, erlang:monotonic_time(millisecond) + 2000),
        ?assertEqual(0, atomics:get(Counter, 1)),
        {ok, _} = openai_audio_player:close(Player)
    end).

source_driver(Counter) ->
    Parent = self(),
    #{
        open => fun(_, _) ->
            atomics:add(Counter, 1, 1),
            {ok, make_ref()}
        end,
        write => fun(_, Bytes, _) ->
            atomics:add(Counter, 2, 1),
            Parent ! {audio_source_written, Counter, Bytes},
            ok
        end,
        stop => fun(_) ->
            atomics:add(Counter, 3, 1),
            ok
        end,
        await_closed => fun(_, 2000) ->
            atomics:add(Counter, 4, 1),
            ok
        end
    }.

with_audio_fixture(Settings, Fun) ->
    {ok, _} = application:ensure_all_started(cowboy),
    Fixture = openai_https_fixture:start(Settings),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-audio-source">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    try
        Result = Fun(Client),
        ok = openai_https_fixture:assert_complete(Fixture),
        Result
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

audio_stream_handler() ->
    receive
        {fixture_stream, Handler} -> Handler
    after 2000 -> error(no_stream_handler)
    end.

%% Test-only state observation; production code never inspects opaque handles.
-spec audio_body_state(openai_body:body()) -> map().
audio_body_state(ResponseBody) ->
    #{pid := BodyPid} = binary_to_term(term_to_binary(ResponseBody), [safe]),
    sys:get_state(BodyPid).

await_audio_source(ResponseBody, Deadline) ->
    case maps:get(operation, audio_body_state(ResponseBody)) of
        {complete, _, read, _, _} ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            erlang:yield(),
            await_audio_source(ResponseBody, Deadline)
    end.

await_audio_closed(Player, Deadline) ->
    case openai_audio_player:close(Player) of
        {ok, #{status := draining}} ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            erlang:yield(),
            await_audio_closed(Player, Deadline);
        {ok, #{status := closed}} ->
            ok
    end.

await_audio_prefix(ResponseBody, Deadline) ->
    case maps:get(decoded_count, audio_body_state(ResponseBody)) of
        Count when Count > 0 -> ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            erlang:yield(),
            await_audio_prefix(ResponseBody, Deadline)
    end.

assert_source_samples(Counter) ->
    receive
        {audio_source_written, Counter, <<
            -1.000030517578125:32/little-float, 1.0:32/little-float, Padding/binary
        >>} ->
            ?assertEqual(binary:copy(<<0>>, 1022 * 4), Padding)
    after 2000 -> error(no_source_pcm_samples)
    end.

%% Invalid arguments intentionally cross the dynamic public API boundary.
audio_boundary_call(Module, Function, Arguments) ->
    erlang:apply(Module, Function, Arguments).

-doc "Complete public local audio path: record WAV, upload via transcriptions, then speech normal/raw/Body into playback with exact PCM and request/metadata checks; no device or external API.".
public_audio_roundtrip(_) ->
    Samples = <<-32768:16/little-signed, 32767:16/little-signed>>,
    SpeechStep = #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/octet-stream">>,
                <<"x-request-id">> => <<"req_pcm">>
            },
            body => Samples
        }
    },
    TranscriptionStep = #{
        response => #{
            status => 200,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => <<"{\"text\":\"fixture transcription\"}">>
        }
    },
    with_audio_fixture(
        #{
            observer => self(),
            routes => #{
                <<"/v1/audio/transcriptions">> => [TranscriptionStep],
                <<"/v1/audio/speech">> => lists:duplicate(3, SpeechStep)
            }
        },
        fun(Client) ->
            InputCounter = atomics:new(2, []),
            InputDriver = capture_driver(InputCounter, fun(_, _, _) ->
                case get(audio_capture_done) of
                    true ->
                        eof;
                    _ ->
                        put(audio_capture_done, true),
                        {ok, Samples}
                end
            end),
            {ok, Input} = openai_audio_input:new(Client, #{driver => InputDriver}),
            PlaybackCounter = atomics:new(4, []),
            {ok, Player} = openai_audio_player:new(Client, #{
                driver => source_driver(PlaybackCounter)
            }),
            try
                {ok, Upload = {<<"audio.wav">>, WavBytes, <<"audio/wav">>}} = openai_audio_input:record(
                    Input, #{}
                ),
                {ok, Transcription} = openai_audio_transcriptions:create(
                    Client,
                    #{model => <<"whisper-1">>, file => Upload}
                ),
                ?assertMatch(
                    #{<<"text">> := <<"fixture transcription">>},
                    openai_response:to_map(Transcription)
                ),
                receive
                    {fixture_request, _, #{
                        path := <<"/v1/audio/transcriptions">>, headers := Headers, body := Body
                    }} ->
                        ?assertNotEqual(
                            nomatch,
                            binary:match(
                                maps:get(<<"content-type">>, Headers), <<"multipart/form-data;">>
                            )
                        ),
                        ?assertNotEqual(nomatch, binary:match(Body, WavBytes)),
                        ?assertNotEqual(nomatch, binary:match(Body, <<"filename=\"audio.wav\"">>)),
                        ?assertNotEqual(nomatch, binary:match(Body, <<"whisper-1">>))
                after 2000 -> error(no_wav_upload)
                end,
                Params = #{
                    model => <<"gpt-4o-mini-tts">>,
                    input => <<"Fixture audio.">>,
                    voice => <<"coral">>,
                    response_format => <<"pcm">>
                },
                lists:foreach(
                    fun(Mode) ->
                        {ok, Source} = openai_audio_speech:create(Client, Params, #{
                            response_mode => Mode
                        }),
                        try
                            ok = openai_audio_player:play(Player, Source),
                            assert_source_samples(PlaybackCounter),
                            receive
                                {fixture_request, _, #{
                                    path := <<"/v1/audio/speech">>, body := JSON
                                }} ->
                                    ?assertEqual(
                                        #{
                                            <<"model">> => <<"gpt-4o-mini-tts">>,
                                            <<"input">> => <<"Fixture audio.">>,
                                            <<"voice">> => <<"coral">>,
                                            <<"response_format">> => <<"pcm">>
                                        },
                                        json:decode(JSON)
                                    )
                            after 2000 -> error(no_speech_request)
                            end,
                            case Mode of
                                {body, binary} ->
                                    ?assertEqual({ok, Samples}, openai_body:read(Source)),
                                    ?assertEqual({ok, Samples}, openai_body:read(Source)),
                                    ?assertMatch(
                                        #{request_id := <<"req_pcm">>}, openai_body:metadata(Source)
                                    );
                                {raw, binary} ->
                                    ?assertEqual({ok, Samples}, openai_response:read(Source)),
                                    ?assertMatch(
                                        #{request_id := <<"req_pcm">>},
                                        openai_response:metadata(Source)
                                    );
                                binary ->
                                    ?assertEqual(Samples, Source)
                            end
                        after
                            case Mode of
                                {body, binary} -> ok = openai_body:release(Source);
                                _ -> ok
                            end
                        end
                    end,
                    [binary, {raw, binary}, {body, binary}]
                ),
                ?assertEqual(1, atomics:get(InputCounter, 1)),
                ?assertEqual(1, atomics:get(InputCounter, 2)),
                ?assertEqual(3, atomics:get(PlaybackCounter, 3)),
                ?assertEqual(3, atomics:get(PlaybackCounter, 4))
            after
                {ok, _} = openai_audio_input:close(Input),
                {ok, _} = openai_audio_player:close(Player)
            end
        end
    ).
