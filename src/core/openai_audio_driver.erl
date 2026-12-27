%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_audio_driver).

-moduledoc false.

-export([new/3, run/4, close/2, cancel/2]).

-export_type([definition/0, options/0, error/0]).

-doc "Audio failure with available progress and cleanup information.".
-type error() ::
    openai:error()
    | #{
        kind := atom(), message := binary(), partial := #{frames := non_neg_integer()}
    }
    | #{
        kind := cleanup_timeout,
        message := binary(),
        cleanup := unconfirmed,
        partial_result := map()
    }.

-doc "Borrowed audio callbacks and the PCM format negotiated by the application.".
-type definition() :: #{
    driver := map(),
    dtype => atom(),
    channels => pos_integer(),
    sample_rate => pos_integer()
}.

-doc "Deadline, cancellation and recording controls for one audio operation.".
-type options() :: #{
    timeout_ms => openai:duration_ms(),
    cancelled => fun(() -> boolean()),
    should_record => fun(() -> boolean()),
    return_pcm => boolean()
}.

-type operation_state() :: #{
    owner := pid(),
    handle := openai_tool_lifecycle:handle(),
    deadline := openai_timeout:deadline(),
    frames := non_neg_integer(),
    chunks := [binary()],
    atom() => term()
}.
-type audio_result() ::
    ok | {ok, openai_audio_pcm:pcm() | {binary(), binary(), binary()}} | {error, error()}.

-doc "Bind an application driver and validated PCM format to the client lifecycle.".
-spec new(openai:client(), audio_input | audio_player, definition()) ->
    {ok, openai_tool_lifecycle:handle()} | {error, openai:error()}.
new(Client, Kind, Definition) when is_map(Definition) ->
    Format = maps:merge(
        #{
            dtype =>
                case Kind of
                    audio_input -> int16;
                    audio_player -> float32
                end,
            channels => 1,
            sample_rate => 24000
        },
        maps:without([driver], Definition)
    ),
    Driver = maps:get(driver, Definition, #{}),
    Members =
        [{open, 2}, {stop, 1}, {await_closed, 2}] ++
            case Kind of
                audio_input -> [{read, 3}];
                audio_player -> [{write, 3}]
            end,
    case
        maps:keys(Definition) -- [driver, dtype, channels, sample_rate] =:= [] andalso
            openai_audio_pcm:validate(Format#{data => <<>>}) andalso is_map(Driver) andalso
            lists:all(
                fun({Name, Arity}) -> is_function(maps:get(Name, Driver, undefined), Arity) end,
                Members
            )
    of
        true -> openai_tool_lifecycle:new(Client, Kind, #{format => Format, driver => Driver});
        false -> failure(invalid_argument)
    end;
new(_, _, _) ->
    failure(invalid_argument).

-doc "Equivalent to `openai_tool_lifecycle:close(Handle, Kind)`.".
-spec close(openai_tool_lifecycle:handle(), audio_input | audio_player) ->
    {ok, #{status := closed | draining}} | {error, openai:error()}.
close(Handle, Kind) -> openai_tool_lifecycle:close(Handle, Kind).

-doc "Equivalent to `openai_tool_lifecycle:audio_operation(Handle, Kind, cancel)`.".
-spec cancel(openai_tool_lifecycle:handle(), audio_input | audio_player) ->
    ok | {error, openai:error()}.
cancel(Handle, Kind) -> openai_tool_lifecycle:audio_operation(Handle, Kind, cancel).

-doc "Reserve exclusive audio admission for the operation and release it on completion.".
-spec run(openai_tool_lifecycle:handle(), audio_input | audio_player, term(), options()) ->
    audio_result().
run(Handle, Kind, Action, Options) when is_map(Options) ->
    Allowed =
        [timeout_ms, cancelled] ++
            case Kind of
                audio_input -> [should_record, return_pcm];
                _ -> []
            end,
    Valid =
        maps:keys(Options) -- Allowed =:= [] andalso
            openai_timeout:valid_duration(maps:get(timeout_ms, Options, null)) andalso
            is_boolean(maps:get(return_pcm, Options, false)) andalso
            lists:all(
                fun(Key) ->
                    not maps:is_key(Key, Options) orelse is_function(maps:get(Key, Options), 0)
                end,
                [cancelled, should_record]
            ),
    case Valid of
        false ->
            failure(invalid_argument);
        true ->
            case openai_tool_lifecycle:enter(Handle, Kind) of
                {ok, Token, Data} ->
                    start(
                        #{
                            handle => Handle,
                            kind => Kind,
                            token => Token,
                            data => Data,
                            options => Options
                        },
                        Action
                    );
                Error ->
                    Error
            end
    end;
run(_, _, _, _) ->
    failure(invalid_argument).

%% Start a monitored worker and register it for lifecycle cancellation.
-spec start(
    #{handle := openai_tool_lifecycle:handle(), atom() => term()},
    record | {play, term()} | {stream, fun(() -> term())}
) -> audio_result().
start(Invocation, Action) ->
    Parent = self(),
    OperationRef = make_ref(),
    {Worker, Monitor} = spawn_monitor(fun() ->
        ParentMonitor = monitor(process, Parent),
        receive
            {OperationRef, start} ->
                Result = perform(
                    Invocation#{
                        owner => Parent, owner_monitor => ParentMonitor, source_ref => OperationRef
                    },
                    Action
                ),
                Parent ! {OperationRef, self(), Result};
            {OperationRef, abort} ->
                ok;
            {'DOWN', ParentMonitor, process, Parent, _} ->
                ok
        end
    end),
    #{handle := Handle, kind := Kind, token := Token, data := Data} = Invocation,
    case openai_tool_lifecycle:audio_operation(Handle, Kind, {worker, Token, Worker}) of
        ok ->
            Worker ! {OperationRef, start},
            Result = await_worker(Worker, Monitor, OperationRef),
            _ =
                case Result of
                    {error, #{cleanup := unconfirmed}} -> _ = close(Handle, Kind);
                    _ -> ok
                end,
            case openai_tool_lifecycle:finish(Handle, Token, Data) of
                ok -> Result;
                {error, #{kind := closed}} -> Result;
                Error -> Error
            end;
        Error ->
            Worker ! {OperationRef, abort},
            receive
                {'DOWN', Monitor, process, Worker, _} -> ok
            end,
            _ = openai_tool_lifecycle:finish(Handle, Token, Data),
            Error
    end.

%% Service borrowed Body reads in the owning process while waiting for the worker result.
-spec await_worker(pid(), reference(), reference()) -> audio_result().
await_worker(Worker, Monitor, Ref) ->
    receive
        {Ref, Worker, {read_audio_source, Source, Check}} ->
            SourceResult = openai_body:read_controlled(Source, fun() ->
                source_worker_check(Worker, Check)
            end),
            Worker ! {Ref, audio_source_result, SourceResult},
            await_worker(Worker, Monitor, Ref);
        {Ref, Worker, Result} ->
            receive
                {'DOWN', Monitor, process, Worker, normal} -> Result;
                {'DOWN', Monitor, process, Worker, _} -> failure(callback_failed)
            end;
        {'DOWN', Monitor, process, Worker, _} ->
            failure(callback_failed)
    end.

%% Stop materializing borrowed audio if the worker has died or its control check fails.
-spec source_worker_check(pid(), fun(() -> ok | {error, atom()})) -> ok | {error, atom()}.
source_worker_check(Worker, Check) ->
    case is_process_alive(Worker) of
        false ->
            {error, callback_failed};
        true ->
            case Check() of
                ok ->
                    case is_process_alive(Worker) of
                        true -> ok;
                        false -> {error, callback_failed}
                    end;
                Error ->
                    Error
            end
    end.

%% Apply one operation budget to preparation and driver I/O, cleaning up any opened session.
-spec perform(
    #{handle := openai_tool_lifecycle:handle(), owner := pid(), atom() => term()},
    record | {play, term()} | {stream, fun(() -> term())}
) -> audio_result().
perform(Invocation, Action) ->
    DeadlineMs = openai_timeout:deadline(
        erlang:monotonic_time(millisecond),
        maps:get(timeout_ms, maps:get(options, Invocation), null)
    ),
    State = Invocation#{deadline => DeadlineMs, frames => 0, chunks => []},
    #{driver := Driver, format := Format} = maps:get(data, State),
    try
        check(State),
        Prepared = prepare(Action, State),
        check(State),
        case callback(maps:get(open, Driver), [Format, control(State)]) of
            {ok, Session} ->
                Result =
                    try
                        execute(Prepared, Session, State)
                    catch
                        throw:{audio_error, Kind, Partial} ->
                            partial_error(Kind, Partial);
                        Class:Reason:Stack ->
                            _ = cleanup(Driver, Session),
                            erlang:raise(Class, Reason, Stack)
                    end,
                {Stop, Closed} = cleanup(Driver, Session),
                case {Stop, Closed} of
                    {ok, ok} ->
                        Result;
                    _ ->
                        {error, #{
                            kind => cleanup_timeout,
                            message => <<"Audio session cleanup unconfirmed">>,
                            cleanup => unconfirmed,
                            partial_result => safe_partial(Result)
                        }}
                end;
            {error, _} ->
                failure(callback_failed);
            _ ->
                failure(invalid_callback)
        end
    catch
        throw:{audio_error, Kind0, Partial0} -> partial_error(Kind0, Partial0)
    end.

%% Attempt both stop and close even when the first callback fails.
-spec cleanup(map(), term()) -> {term(), term()}.
cleanup(Driver, Session) ->
    Stop = callback(maps:get(stop, Driver), [Session]),
    Closed = callback(maps:get(await_closed, Driver), [Session, 2000]),
    {Stop, Closed}.

%% Resolve the audio source before opening the application driver.
-spec prepare(record | {play, term()} | {stream, fun(() -> term())}, playback_state()) ->
    record | {play, binary()} | {stream, fun(() -> term())}.
prepare(record, _) ->
    record;
prepare({play, #{data := _, dtype := _, channels := _} = PCM}, State) ->
    prepare_pcm(PCM, State);
prepare({play, Bytes}, State) when is_binary(Bytes) ->
    prepare_pcm(#{data => Bytes, dtype => int16, channels => 1, sample_rate => 24000}, State);
prepare({play, Source}, State) ->
    Owner = maps:get(owner, State),
    Monitor = maps:get(owner_monitor, State),
    Ref = maps:get(source_ref, State),
    Owner ! {Ref, self(), {read_audio_source, Source, fun() -> source_check(State) end}},
    receive
        {Ref, audio_source_result, {ok, Bytes}} ->
            prepare_pcm(
                #{data => Bytes, dtype => int16, channels => 1, sample_rate => 24000}, State
            );
        {Ref, audio_source_result, {error, #{kind := Kind}}} ->
            fail(Kind, State);
        {'DOWN', Monitor, process, Owner, _} ->
            fail(cancelled, State)
    end;
prepare({stream, Pull}, _) when is_function(Pull, 0) -> {stream, Pull};
prepare(_, State) ->
    fail(invalid_argument, State).

%% Check sample layout against the configured playback format.
-spec prepare_pcm(openai_audio_pcm:pcm(), playback_state()) -> {play, binary()}.
prepare_pcm(PCM, State) ->
    #{format := Format} = maps:get(data, State),
    case {openai_audio_pcm:float32(PCM), maps:get(dtype, Format)} of
        {{ok, Floats}, float32} ->
            case
                maps:get(channels, Floats) =:= maps:get(channels, Format) andalso
                    maps:get(sample_rate, Floats, 24000) =:= maps:get(sample_rate, Format)
            of
                true -> {play, maps:get(data, Floats)};
                false -> fail(invalid_argument, State)
            end;
        _ ->
            fail(invalid_argument, State)
    end.

%% Select capture, in-memory playback or streaming for an open session.
-spec execute(record | {play, binary()} | {stream, fun(() -> term())}, term(), operation_state()) ->
    audio_result().
execute(record, Session, State) -> capture(Session, State);
execute({play, Bytes}, Session, State) -> playback(Bytes, Session, State);
execute({stream, Pull}, Session, State) -> stream(Pull, <<>>, Session, State).

%% Read successive blocks under cancellation and duration limits.
-spec capture(term(), operation_state()) ->
    {ok, openai_audio_pcm:pcm() | {binary(), binary(), binary()}} | {error, error()}.
capture(Session, State) ->
    check(State),
    Options = maps:get(options, State),
    Continue = callback(maps:get(should_record, Options, fun() -> true end), []),
    check(State),
    case Continue of
        false ->
            recording(State);
        true ->
            Driver = maps:get(driver, maps:get(data, State)),
            case callback(maps:get(read, Driver), [Session, 1024, control(State)]) of
                eof ->
                    recording(State);
                {ok, Bytes} when is_binary(Bytes), byte_size(Bytes) > 0 ->
                    Format = maps:get(format, maps:get(data, State)),
                    case byte_size(Bytes) rem openai_audio_pcm:frame_bytes(Format) of
                        0 ->
                            capture(Session, State#{
                                frames := maps:get(frames, State) +
                                    byte_size(Bytes) div openai_audio_pcm:frame_bytes(Format),
                                chunks := [Bytes | maps:get(chunks, State)]
                            });
                        _ ->
                            fail(invalid_response, State)
                    end;
                {error, _} ->
                    fail(callback_failed, State);
                _ ->
                    fail(invalid_callback, State)
            end;
        _ ->
            fail(invalid_callback, State)
    end.

%% Assemble captured frames using the configured sample format.
-spec recording(operation_state()) ->
    {ok, openai_audio_pcm:pcm() | {binary(), binary(), binary()}} | {error, error()}.
recording(State) ->
    check(State),
    PCM = (maps:get(format, maps:get(data, State)))#{
        data => iolist_to_binary(lists:reverse(maps:get(chunks, State)))
    },
    case maps:get(return_pcm, maps:get(options, State), false) of
        true -> {ok, PCM};
        false -> openai_audio_pcm:wav(PCM)
    end.

%% Submit playback blocks in order with a control check between writes.
-spec playback(binary(), term(), playback_state()) -> ok.
playback(<<>>, _, State) ->
    check(State),
    ok;
playback(Bytes, Session, State) ->
    FrameBytes = openai_audio_pcm:frame_bytes(maps:get(format, maps:get(data, State))),
    Block = 1024 * FrameBytes,
    Size = min(Block, byte_size(Bytes)),
    <<Part:Size/binary, Rest/binary>> = Bytes,
    Padded = <<Part/binary, 0:((Block - Size) * 8)>>,
    Next = write(Padded, Session, State),
    playback(Rest, Session, Next#{frames := maps:get(frames, State) + Size div FrameBytes}).

%% Pull more samples only after buffered blocks have been accepted.
-spec stream(fun(() -> term()), binary(), term(), playback_state()) -> ok.
stream(Pull, Buffer, Session, State) ->
    check(State),
    case callback(Pull, []) of
        eof ->
            playback(Buffer, Session, State);
        {ok, #{data := _} = PCM, Next} when is_function(Next, 0) ->
            validate_stream_pcm(PCM, State),
            {play, Bytes} = prepare_pcm(PCM, State),
            FrameBytes = openai_audio_pcm:frame_bytes(maps:get(format, maps:get(data, State))),
            %% Pull backpressure: never request another source item until all
            %% complete blocks are acknowledged. At most50 blocks per item.
            case byte_size(Bytes) =< 50 * 1024 * FrameBytes of
                false -> fail(capacity_exceeded, State);
                true -> stream_blocks(Next, <<Buffer/binary, Bytes/binary>>, Session, State)
            end;
        {error, _} ->
            fail(callback_failed, State);
        _ ->
            fail(invalid_callback, State)
    end.

%% Validate the source format and frame bound before allocating float32 output.
-type playback_state() :: #{
    chunks := [],
    data := map(),
    deadline := openai_timeout:deadline(),
    frames := non_neg_integer(),
    handle := openai_tool_lifecycle:handle(),
    kind := atom(),
    options := map(),
    owner := pid(),
    owner_monitor := reference(),
    source_ref := reference(),
    token := reference()
}.

%% Reject misaligned or oversized chunks before checking individual samples.
-spec validate_stream_pcm(openai_audio_pcm:pcm(), playback_state()) -> ok.
validate_stream_pcm(PCM, State) ->
    Format = maps:get(format, maps:get(data, State)),
    Bytes = maps:get(data, PCM),
    case
        is_binary(Bytes) andalso
            openai_audio_pcm:validate(PCM#{data := <<>>}) andalso
            lists:member(maps:get(dtype, PCM), [int16, float32]) andalso
            maps:get(channels, PCM) =:= maps:get(channels, Format) andalso
            maps:get(sample_rate, PCM, 24000) =:= maps:get(sample_rate, Format) andalso
            maps:get(dtype, Format) =:= float32
    of
        false ->
            fail(invalid_argument, State);
        true ->
            SourceFrameBytes = openai_audio_pcm:frame_bytes(PCM),
            case byte_size(Bytes) rem SourceFrameBytes of
                0 ->
                    Frames = byte_size(Bytes) div SourceFrameBytes,
                    case Frames =< 50 * 1024 of
                        true -> ok;
                        false -> fail(capacity_exceeded, State)
                    end;
                _ ->
                    fail(invalid_argument, State)
            end
    end.

%% Drain full 1024-frame blocks and retain the incomplete tail.
-spec stream_blocks(fun(() -> term()), binary(), term(), playback_state()) -> ok.
stream_blocks(Pull, Bytes, Session, State) ->
    Block = 1024 * openai_audio_pcm:frame_bytes(maps:get(format, maps:get(data, State))),
    case Bytes of
        <<Part:Block/binary, Rest/binary>> ->
            Next = write(Part, Session, State),
            stream_blocks(Pull, Rest, Session, Next#{frames := maps:get(frames, State) + 1024});
        _ ->
            stream(Pull, Bytes, Session, State)
    end.

%% Count frames only after the driver accepts the block.
-spec write(binary(), term(), playback_state()) -> playback_state().
write(Bytes, Session, State) ->
    check(State),
    Driver = maps:get(driver, maps:get(data, State)),
    case callback(maps:get(write, Driver), [Session, Bytes, control(State)]) of
        ok ->
            check(State),
            State;
        {error, _} ->
            fail(callback_failed, State);
        _ ->
            fail(invalid_callback, State)
    end.

%% Expose cancellation and remaining budget to cooperative callbacks.
-spec control(operation_state()) ->
    #{cancelled := fun(() -> boolean()), remaining_ms := null | non_neg_integer()}.
control(State) ->
    #{
        cancelled => fun() -> stopped(State) end,
        remaining_ms =>
            case openai_timeout:remaining(maps:get(deadline, State)) of
                infinity -> null;
                Ms -> Ms
            end
    }.

%% Detect owner death or loss of lifecycle admission.
-spec stopped(operation_state()) -> boolean().
stopped(#{handle := Handle, kind := Kind, token := Token, owner := Owner}) ->
    not is_process_alive(Owner) orelse
        openai_tool_lifecycle:audio_operation(Handle, Kind, {check, Token}) =/= {ok, false}.

%% Stop cancelled or expired operations before the next driver action.
-spec check(operation_state()) -> ok.
check(State) ->
    case stopped(State) of
        true -> fail(cancelled, State);
        false -> ok
    end,
    case openai_timeout:remaining(maps:get(deadline, State)) of
        0 -> fail(timeout, State);
        _ -> ok
    end,
    case callback(maps:get(cancelled, maps:get(options, State), fun() -> false end), []) of
        false ->
            case stopped(State) of
                true ->
                    fail(cancelled, State);
                false ->
                    case openai_timeout:remaining(maps:get(deadline, State)) of
                        0 -> fail(timeout, State);
                        _ -> ok
                    end
            end;
        true ->
            fail(cancelled, State);
        _ ->
            fail(invalid_callback, State)
    end.

%% Convert interruption into the controlled Body reader’s error contract.
-spec source_check(playback_state()) -> ok | {error, atom()}.
source_check(State) ->
    try check(State) of
        ok -> ok
    catch
        throw:{audio_error, Kind, _} -> {error, Kind}
    end.

%% Isolate application exceptions from the public audio result.
-spec callback(function(), [term()]) -> term().
callback(Fun, Arguments) ->
    try
        erlang:apply(Fun, Arguments)
    catch
        _:_ -> {error, callback_failed}
    end.

%% Abort the current operation with its completed frame count.
-spec fail(atom(), map()) -> no_return().
fail(Kind, State) -> throw({audio_error, Kind, #{frames => maps:get(frames, State)}}).

%% Report a failed operation while retaining safe progress.
-spec partial_error(atom(), #{frames := non_neg_integer()}) -> {error, error()}.
partial_error(Kind, Partial) ->
    {error, #{
        kind => Kind,
        message => <<"Audio application-driver operation failed">>,
        partial => Partial
    }}.

%% Extract only the partial progress field from an audio result.
-spec safe_partial(audio_result()) -> term().
safe_partial({error, #{partial := Partial}}) -> Partial;
safe_partial(_) -> #{}.

%% Reject an invalid driver or operation without invoking device callbacks.
-spec failure(callback_failed | invalid_argument | invalid_callback) ->
    {error, #{kind := callback_failed | invalid_argument | invalid_callback, message := <<_:264>>}}.
failure(Kind) -> {error, #{kind => Kind, message => <<"Invalid audio operation or driver">>}}.
