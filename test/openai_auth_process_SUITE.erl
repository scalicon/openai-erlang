%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_auth_process_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, port_down_is_not_child_exit/1]).

suite() ->
    [{timetrap, {seconds, 10}}].

all() ->
    [port_down_is_not_child_exit].

port_down_is_not_child_exit(_) ->
    %% A controlled direct executable, without credentials or descendants.
    %% Its deliberately long lifetime excludes natural completion during this
    %% bounded test. This teardown is not a production PID-ownership protocol.
    Port = open_port(
        {spawn_executable, "/bin/sleep"},
        [exit_status, {args, ["86400"]}]
    ),
    {os_pid, Pid} = erlang:port_info(Port, os_pid),
    try
        Monitor = erlang:monitor(port, Port),
        true = erlang:port_close(Port),
        receive
            {'DOWN', Monitor, port, Port, _} -> ok
        after 1000 -> erlang:error(port_down_timeout)
        end,
        %% The OTP resource has gone; the OS resource demonstrably has not.
        ?assertEqual(0, signal("-0", Pid))
    after
        ?assertEqual(0, signal("-KILL", Pid)),
        exited(Pid, erlang:monotonic_time(millisecond) + 2000)
    end.

signal(Signal, Pid) ->
    Port = open_port(
        {spawn_executable, "/bin/kill"},
        [binary, exit_status, stderr_to_stdout, {args, [Signal, integer_to_list(Pid)]}]
    ),
    status(Port).

status(Port) ->
    receive
        {Port, {data, _}} -> status(Port);
        {Port, {exit_status, Code}} -> Code
    after 1000 ->
        _ = erlang:port_close(Port),
        erlang:error(signal_command_timeout)
    end.

exited(Pid, Deadline) ->
    case signal("-0", Pid) of
        0 ->
            case erlang:monotonic_time(millisecond) < Deadline of
                true -> exited(Pid, Deadline);
                false -> erlang:error(os_child_cleanup_unconfirmed)
            end;
        _ ->
            ok
    end.
