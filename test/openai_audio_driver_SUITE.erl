%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_driver_SUITE).

-moduledoc "Pure PCM/WAV and cooperative application audio-driver contracts; no devices, native backend or external requests.".

-include_lib("stdlib/include/assert.hrl").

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
