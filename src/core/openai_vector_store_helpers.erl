%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_vector_store_helpers).

-moduledoc false.

-export([poll/4, create_and_poll/4, upload/4, bulk/4]).

-ifdef(TEST).

-export([cleanup_barrier/3]).

-endif.

-export_type([poll_options/0, bulk_options/0, upload_summary/0, uploaded_file/0, failed_input/0]).

%% Milliseconds; undefined means no poll deadline. No timeout is imposed on an
%% in-flight HTTP request by the poll clock. Batch max_wait_ms is an extension.
-doc "Polling cadence and timeout settings for a resource workflow.".
-type poll_options() :: #{poll_interval_ms => non_neg_integer(), max_wait_ms => non_neg_integer()}.
-doc "Upload concurrency and polling settings for a file batch.".
-type bulk_options() :: #{
    poll_interval_ms => non_neg_integer(),
    max_wait_ms => non_neg_integer(),
    max_concurrency => pos_integer()
}.
-doc "Receipt for an input uploaded before batch creation.".
-type uploaded_file() :: #{
    input_index := pos_integer(), file_id := binary(), request_id => binary()
}.
-doc "Input position and failure associated with an unsuccessful upload.".
-type failed_input() :: #{
    input_index := pos_integer(), kind := atom(), status => 200..599, request_id => binary()
}.
-doc "Progress across existing file identifiers, uploads and batch creation.".
-type upload_summary() :: #{
    phase := uploads | batch_create | polling,
    uploaded_files := [uploaded_file()],
    failed_inputs := [failed_input()],
    unknown_inputs := [pos_integer()],
    not_started_inputs := [pos_integer()],
    existing_file_ids := [binary()],
    batch_outcome := not_started | created | unknown,
    batch_id => binary(),
    local_cleanup := confirmed | unconfirmed,
    remote_cleanup := not_attempted,
    primary_error => openai:error()
}.
-type ids() :: openai_vector_stores_files:ids() | openai_vector_stores_file_batches:ids().
-type timing() :: #{
    supplied := non_neg_integer() | undefined,
    effective := non_neg_integer() | undefined,
    deadline := integer() | infinity,
    coordinator_monitor := reference()
}.
-type item() :: #{input_index := pos_integer(), source := openai_upload:part()}.
-type pending() :: #{
    input_index := pos_integer(),
    pid := pid(),
    monitor := reference(),
    ref := reference(),
    reply_alias := reference(),
    down := boolean(),
    result => openai_http:result()
}.
-type work() :: #{
    client := openai:client(),
    queue := [item()],
    active := #{pid() => pending()},
    limit := pos_integer(),
    coordinator_monitor := reference(),
    context := reference(),
    uploaded := [uploaded_file()],
    failed := [failed_input()],
    unknown := [pos_integer()],
    not_started := [pos_integer()],
    primary => openai:error(),
    stopping := boolean(),
    cancel_deadline := integer() | infinity,
    cleanup := confirmed | unconfirmed,
    closed_proof := boolean()
}.

-define(CLEANUP, 2000).

-doc "Poll the specified vector store resource until completion or the configured deadline.".
-spec poll(openai:client(), file | batch, ids(), poll_options()) -> openai:result().
poll(Client, Kind, IDs, Options) ->
    case timing(Client, Options) of
        {ok, Timing} ->
            try
                poll_loop(Client, Kind, IDs, Timing)
            after
                demonitor(maps:get(coordinator_monitor, Timing), [flush])
            end;
        Error ->
            Error
    end.

%% Resolve the poll interval and total polling budget.
-spec timing(openai:client(), poll_options()) -> {ok, timing()} | {error, openai:error()}.
timing(Client, Options) ->
    try
        true = is_map(Options),
        true = maps:keys(Options) -- [poll_interval_ms, max_wait_ms] =:= [],
        IntervalMs = maps:get(poll_interval_ms, Options, undefined),
        Max = maps:get(max_wait_ms, Options, undefined),
        true = valid_duration(IntervalMs),
        true = valid_duration(Max),
        {ok, Coordinator, _, _} = openai_client:http_target(Client),
        Deadline =
            case Max of
                undefined -> infinity;
                _ -> now_ms() + Max
            end,
        {ok, #{
            supplied => IntervalMs,
            effective => IntervalMs,
            deadline => Deadline,
            coordinator_monitor => monitor(process, Coordinator)
        }}
    catch
        _:_ -> failure(invalid_argument)
    end.

%% Check whether the supplied timing value is supported.
-spec valid_duration(openai:duration_ms() | undefined) -> boolean().
valid_duration(undefined) ->
    true;
valid_duration(DurationMs) ->
    is_integer(DurationMs) andalso DurationMs >= 0.

%% Read the monotonic clock in milliseconds for polling.
-spec now_ms() -> integer().
now_ms() ->
    erlang:monotonic_time(millisecond).

%% Compute the budget left before the polling deadline.
-spec remaining
    (infinity) -> infinity;
    (integer()) -> non_neg_integer().
remaining(infinity) ->
    infinity;
remaining(Deadline) ->
    max(0, Deadline - now_ms()).

%% Retrieve the latest status and continue only for pending resources.
-spec poll_loop(openai:client(), file | batch, ids(), timing()) -> openai:result().
poll_loop(
    Client,
    Kind,
    IDs,
    #{
        deadline := DeadlineMs,
        supplied := Supplied,
        effective := Effective,
        coordinator_monitor := MonitorRef
    } =
        Timing
) ->
    case {remaining(DeadlineMs), openai:is_closed(Client)} of
        {0, _} ->
            failure(timeout);
        {_, true} ->
            failure(closed);
        _ ->
            BaseHeaders = [{<<"X-Stainless-Poll-Helper">>, <<"true">>}],
            Headers =
                case Supplied of
                    undefined ->
                        BaseHeaders;
                    _ ->
                        BaseHeaders ++
                            [{<<"X-Stainless-Custom-Poll-Interval">>, integer_to_binary(Supplied)}]
                end,
            Mode =
                case Kind of
                    file -> vector_store_file;
                    batch -> vector_store_file_batch
                end,
            Result =
                case Kind of
                    file ->
                        openai_vector_stores_files:retrieve(Client, IDs, #{
                            response_mode => {raw, Mode}, extra_headers => Headers
                        });
                    batch ->
                        openai_vector_stores_file_batches:retrieve(Client, IDs, #{
                            response_mode => {raw, Mode}, extra_headers => Headers
                        })
                end,
            case Result of
                {ok, Raw} ->
                    case openai_response:parse(Raw) of
                        {ok, Value} ->
                            Data = openai_response:to_map(Value),
                            case pending_result(Kind, Data) of
                                false ->
                                    {ok, Value};
                                invalid ->
                                    failure(invalid_response);
                                true ->
                                    case delay(Effective, openai_response:metadata(Raw)) of
                                        {ok, DelayMs} ->
                                            Wait =
                                                case remaining(DeadlineMs) of
                                                    infinity -> DelayMs;
                                                    Left -> min(DelayMs, Left)
                                                end,
                                            receive
                                                {'DOWN', MonitorRef, process, _, _} ->
                                                    failure(closed)
                                            after Wait ->
                                                poll_loop(Client, Kind, IDs, Timing#{
                                                    effective := DelayMs
                                                })
                                            end;
                                        Error ->
                                            Error
                                    end
                            end;
                        ParamsError ->
                            ParamsError
                    end;
                Error ->
                    Error
            end
    end.

%% Retain the last response when polling cannot complete.
-spec pending_result(atom(), map()) -> boolean() | invalid.
pending_result(file, #{<<"status">> := <<"in_progress">>}) ->
    true;
pending_result(file, #{<<"status">> := _}) ->
    false;
pending_result(batch, #{<<"file_counts">> := #{<<"in_progress">> := InProgress}}) when
    is_number(InProgress)
->
    InProgress > 0;
pending_result(batch, #{<<"file_counts">> := #{<<"in_progress">> := InProgress}}) when
    is_boolean(InProgress)
->
    InProgress;
pending_result(_, _) ->
    invalid.

%% Select the next wait using response hints and the remaining budget.
-spec delay(undefined | non_neg_integer(), openai_response:metadata()) ->
    {ok, undefined | integer()} | {error, openai:error()}.
delay(undefined, #{headers := Headers}) ->
    try
        IntervalMs =
            case
                [
                    Value
                 || {Key, Value} <- Headers, string:lowercase(Key) =:= <<"openai-poll-after-ms">>
                ]
            of
                [] -> 1000;
                [Value | _] -> binary_to_integer(Value)
            end,
        true = IntervalMs >= 0,
        {ok, IntervalMs}
    catch
        _:_ -> failure(invalid_response)
    end;
delay(IntervalMs, _) ->
    {ok, IntervalMs}.

-doc "Create a vector store resource once and poll its resulting identifier.".
-spec create_and_poll(
    openai:client(), file | batch, #{ids := ids() | binary(), params := map()}, map()
) -> openai:result().
create_and_poll(Client, Kind, #{ids := IDs, params := Params}, Options) ->
    case split_options(Options, [poll_interval_ms, max_wait_ms], true) of
        {ok, Poll, HTTP} ->
            Result =
                case {Kind, IDs} of
                    {file, #{vector_store_id := VS, file_id := FileID}} ->
                        case
                            openai_request:resource_params(Params, [attributes, chunking_strategy])
                        of
                            {ok, Body} ->
                                openai_vector_stores_files:create(
                                    Client, VS, Body#{<<"file_id">> => FileID}, HTTP
                                );
                            ParamsError ->
                                ParamsError
                        end;
                    {batch, VS} ->
                        openai_vector_stores_file_batches:create(Client, VS, Params, HTTP)
                end,
            case Result of
                {ok, _Value} when Kind =:= file -> poll(Client, file, IDs, Poll);
                {ok, Value} ->
                    case openai_response:to_map(Value) of
                        #{<<"id">> := BatchID} ->
                            poll(
                                Client, batch, #{vector_store_id => IDs, batch_id => BatchID}, Poll
                            );
                        _ ->
                            failure(invalid_response)
                    end;
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

-doc "Upload the input file before attaching it to the vector store.".
-spec upload(openai:client(), binary(), map(), map()) -> openai:result().
upload(Client, VS, Params, Options) when is_binary(VS), byte_size(VS) > 0 ->
    case upload_input(VS, Params, Options) of
        {ok, Source, Attrs, Poll, ShouldPoll} ->
            case run_uploads(Client, [Source], 1) of
                {ok, [#{file_id := File}] = Uploaded} ->
                    HTTPResult = openai_vector_stores_files:create(
                        Client, VS, Attrs#{file_id => File}, #{}
                    ),
                    case HTTPResult of
                        {ok, Value} when ShouldPoll =:= false -> {ok, Value};
                        {ok, _} ->
                            case
                                poll(Client, file, #{vector_store_id => VS, file_id => File}, Poll)
                            of
                                {error, UploadError} ->
                                    {error, UploadError#{
                                        upload_summary => summary(#{
                                            uploaded_files => Uploaded,
                                            existing_file_ids => [],
                                            phase => polling,
                                            batch_outcome => created
                                        })
                                    }};
                                Result ->
                                    Result
                            end;
                        {error, UploadError} ->
                            {error, UploadError#{
                                upload_summary => summary(#{
                                    uploaded_files => Uploaded,
                                    existing_file_ids => [],
                                    phase => batch_create,
                                    batch_outcome => create_outcome(UploadError)
                                })
                            }}
                    end;
                {error, UploadError} ->
                    {error, UploadError}
            end;
        Error ->
            Error
    end;
upload(_, _, _, _) ->
    failure(invalid_argument).

%% Validate the upload input and separate file creation settings.
-spec upload_input(binary(), map(), #{poll := boolean(), options := map()}) ->
    {ok, term(), map(), map(), boolean()} | {error, openai:error()}.
upload_input(VS, Params, #{poll := ShouldPoll, options := Options}) ->
    try
        ok = openai_request:validate_resource_ids([VS]),
        Allowed =
            case ShouldPoll of
                true -> [file, attributes, chunking_strategy];
                false -> [file, chunking_strategy]
            end,
        {ok, #{<<"file">> := Source} = NormalizedParams} = openai_request:resource_params(
            Params, Allowed
        ),
        {ok, Poll, #{}} = split_options(
            Options,
            case ShouldPoll of
                true -> [poll_interval_ms, max_wait_ms];
                false -> []
            end,
            false
        ),
        Attrs = maps:from_list([
            {binary_to_existing_atom(Key), Value}
         || {Key, Value} <- maps:to_list(maps:remove(<<"file">>, NormalizedParams))
        ]),
        {ok, Source, Attrs, Poll, ShouldPoll}
    catch
        _:_ -> failure(invalid_argument)
    end.

-doc "Upload the supplied files and collect the batch result or partial failures.".
-spec bulk(openai:client(), binary(), map(), bulk_options()) -> openai:result().
bulk(Client, VS, Params, Options) when is_binary(VS), byte_size(VS) > 0 ->
    case bulk_input(VS, Params, Options) of
        {ok, Sources, Existing, Create, Poll, Limit} ->
            case run_uploads(Client, Sources, Limit) of
                {ok, Uploaded} ->
                    IDs = Existing ++ [maps:get(file_id, UploadedFile) || UploadedFile <- Uploaded],
                    case
                        openai_vector_stores_file_batches:create(
                            Client, VS, Create#{file_ids => IDs}, #{}
                        )
                    of
                        {ok, Value} ->
                            case openai_response:to_map(Value) of
                                #{<<"id">> := BatchID} ->
                                    case
                                        poll(
                                            Client,
                                            batch,
                                            #{vector_store_id => VS, batch_id => BatchID},
                                            Poll
                                        )
                                    of
                                        {error, UploadError} ->
                                            {error, UploadError#{
                                                upload_summary => (summary(#{
                                                    uploaded_files => Uploaded,
                                                    existing_file_ids => Existing,
                                                    phase => polling,
                                                    batch_outcome => created
                                                }))#{
                                                    batch_id => BatchID
                                                }
                                            }};
                                        Result ->
                                            Result
                                    end;
                                _ ->
                                    {error, (error_value(invalid_response))#{
                                        upload_summary => summary(#{
                                            uploaded_files => Uploaded,
                                            existing_file_ids => Existing,
                                            phase => batch_create,
                                            batch_outcome => unknown
                                        })
                                    }}
                            end;
                        {error, UploadError} ->
                            {error, UploadError#{
                                upload_summary => summary(#{
                                    uploaded_files => Uploaded,
                                    existing_file_ids => Existing,
                                    phase => batch_create,
                                    batch_outcome => create_outcome(UploadError)
                                })
                            }}
                    end;
                {error, #{upload_summary := Summary} = UploadError} ->
                    {error, UploadError#{upload_summary := Summary#{existing_file_ids := Existing}}}
            end;
        Error ->
            Error
    end;
bulk(_, _, _, _) ->
    failure(invalid_argument).

%% Validate batch inputs before starting any upload worker.
-spec bulk_input(binary(), map(), bulk_options()) ->
    {ok, [term()], [binary()], map(), map(), pos_integer()} | {error, openai:error()}.
bulk_input(VS, Params, Options) ->
    try
        ok = openai_request:validate_resource_ids([VS]),
        {ok, #{<<"files">> := Sources} = NormalizedParams} = openai_request:resource_params(
            Params, [
                files, file_ids, chunking_strategy
            ]
        ),
        true = is_list(Sources),
        Existing = maps:get(<<"file_ids">>, NormalizedParams, []),
        true = is_list(Existing),
        Limit = maps:get(max_concurrency, Options, 5),
        true = is_integer(Limit) andalso Limit > 0,
        {ok, Poll, #{}} = split_options(
            maps:remove(max_concurrency, Options), [poll_interval_ms, max_wait_ms], false
        ),
        Create =
            case maps:find(<<"chunking_strategy">>, NormalizedParams) of
                {ok, Value} -> #{chunking_strategy => Value};
                error -> #{}
            end,
        {ok, Sources, Existing, Create, Poll, Limit}
    catch
        _:_ -> failure(invalid_argument)
    end.

%% Separate upload, batch and polling settings.
-spec split_options(map(), [atom()], boolean()) -> {ok, map(), map()} | {error, openai:error()}.
split_options(Options, Names, HTTPAllowed) ->
    try
        true = is_map(Options),
        HTTPNames =
            case HTTPAllowed of
                true ->
                    [
                        extra_headers,
                        extra_query,
                        extra_body,
                        timeout,
                        total_timeout_ms,
                        max_retries,
                        follow_redirects
                    ];
                false ->
                    []
            end,
        true = maps:keys(Options) -- (Names ++ HTTPNames) =:= [],
        Poll = maps:with(Names, Options),
        true = lists:all(fun valid_duration/1, maps:values(Poll)),
        {ok, Poll, maps:without(Names, Options)}
    catch
        _:_ -> failure(invalid_argument)
    end.

%% Start the bounded set of upload workers.
-spec run_uploads(openai:client(), [openai_upload:part()], pos_integer()) ->
    {ok, [uploaded_file()]} | {error, openai:error()}.
run_uploads(Client, Sources, Limit) ->
    case openai_client:http_target(Client) of
        {ok, Coordinator, Context, _} ->
            MonitorRef = monitor(process, Coordinator),
            Queue = [
                #{input_index => InputIndex, source => Source}
             || {InputIndex, Source} <- lists:zip(lists:seq(1, length(Sources)), Sources)
            ],
            State = #{
                client => Client,
                queue => Queue,
                active => #{},
                limit => Limit,
                coordinator_monitor => MonitorRef,
                context => Context,
                uploaded => [],
                failed => [],
                unknown => [],
                not_started => [],
                stopping => false,
                cancel_deadline => infinity,
                cleanup => confirmed,
                closed_proof => false
            },
            try
                finish(work(pump(State)))
            after
                demonitor(MonitorRef, [flush])
            end;
        Error ->
            Error
    end.

%% Dispatch queued files while worker capacity is available.
-spec pump(work()) -> work().
pump(#{stopping := true} = State) ->
    State;
pump(#{queue := []} = State) ->
    State;
pump(#{active := Active, limit := Limit} = State) when map_size(Active) >= Limit ->
    State;
pump(
    #{
        client := Client,
        queue := [#{input_index := Index, source := Source} | Rest],
        active := Active
    } =
        State
) ->
    case openai:is_closed(Client) of
        true ->
            stop(State);
        _ ->
            WorkerRef = make_ref(),
            case openai_files:prepare_create(#{file => Source, purpose => <<"assistants">>}, #{}) of
                {ok, Request, Options} ->
                    Alias = alias(),
                    case
                        openai_http:request_async_owned(
                            Client,
                            Request#{ref => WorkerRef, security => #{bearer_auth => true}},
                            maps:without([security, response_mode], Options),
                            Alias
                        )
                    of
                        {ok, WorkerPid} ->
                            Entry = #{
                                input_index => Index,
                                pid => WorkerPid,
                                monitor => monitor(process, WorkerPid),
                                ref => WorkerRef,
                                reply_alias => Alias,
                                down => false
                            },
                            pump(State#{queue := Rest, active := Active#{WorkerPid => Entry}});
                        {error, Error} ->
                            unalias(Alias),
                            pump(record(Index, {error, Error}, false, State#{queue := Rest}))
                    end;
                {error, Error} ->
                    pump(record(Index, {error, Error}, false, State#{queue := Rest}))
            end
    end.

%% Run one file upload and report its outcome to the coordinator.
-spec work(work()) -> work().
work(#{queue := [], active := Active} = State) when map_size(Active) =:= 0 ->
    State;
work(
    #{
        coordinator_monitor := CM,
        context := Context,
        cancel_deadline := DeadlineMs,
        active := Active
    } =
        State
) ->
    Wait = remaining(DeadlineMs),
    Replies = maps:from_list([
        {ActiveUploads, true}
     || #{reply_alias := ActiveUploads} <- maps:values(Active)
    ]),
    Monitors = maps:from_list([
        {MonitorRef, WorkerPid}
     || #{monitor := MonitorRef, pid := WorkerPid} <- maps:values(Active)
    ]),
    receive
        {'DOWN', CM, process, _, Reason} ->
            Proof = Reason =:= {shutdown, {client_closed, Context}},
            work(stop(State#{closed_proof := Proof}));
        {http_reply, Alias, _} = Message when is_map_key(Alias, Replies) ->
            work(pump(consume(Message, State)));
        {'DOWN', MonitorRef, process, WorkerPid, _} = Message when
            is_map_key(MonitorRef, Monitors), map_get(MonitorRef, Monitors) =:= WorkerPid
        ->
            work(pump(consume(Message, State)))
    after Wait -> abandon_waiters(State#{cleanup := unconfirmed, stopping := true})
    end.

%% Abandon only local reply aliases after the finite cancellation budget. The
%% existing Client still owns any unconfirmed driver/resources. Preserve an
%% acknowledgement already delivered at the boundary for manual remote cleanup.
-spec abandon_waiters(work()) -> work().
abandon_waiters(#{active := Active} = State) ->
    maps:fold(
        fun(_, #{monitor := MonitorRef, reply_alias := Alias, input_index := InputIndex}, Acc) ->
            demonitor(MonitorRef, [flush]),
            unalias(Alias),
            receive
                {http_reply, Alias, Reply} ->
                    case upload_result(Reply) of
                        {{ok, File}, _} -> record(InputIndex, {ok, File}, true, Acc);
                        _ -> Acc
                    end
            after 0 -> Acc
            end
        end,
        State,
        Active
    ).

%% Reconcile a worker message with the pending upload.
-spec consume(term(), work()) -> work().
consume(Message, #{active := Active} = State) ->
    lists:foldl(
        fun({Pid, Entry}, Acc) ->
            consume_entry(Message, Pid, Entry, Acc)
        end,
        State,
        maps:to_list(Active)
    ).

%% Record the matched upload before releasing its worker slot.
-spec consume_entry(term(), pid(), pending(), work()) -> work().
consume_entry(
    Message,
    WorkerPid,
    #{monitor := MonitorRef, reply_alias := Alias} = Entry,
    #{active := Active} = State
) ->
    Updated =
        case Message of
            {'DOWN', MonitorRef, process, WorkerPid, _} ->
                Entry#{
                    down := true,
                    result => maps:get(result, Entry, {error, error_value(connection_error)})
                };
            {http_reply, Alias, Reply} ->
                Entry#{result => Reply};
            _ ->
                Entry
        end,
    case Updated of
        #{down := true, result := Result, input_index := Index, ref := WorkerRef} ->
            unalias(Alias),
            {SafeResult, Confirmed} = upload_result(Result),
            Budget =
                case maps:get(cancel_deadline, State) of
                    infinity -> ?CLEANUP;
                    DeadlineMs when is_integer(DeadlineMs) -> max(0, DeadlineMs - now_ms())
                end,
            {Barrier, Proof} = cleanup_barrier(State, WorkerRef, Budget),
            Cleanup =
                case (Confirmed orelse Proof) andalso Barrier =:= ok of
                    true -> maps:get(cleanup, State);
                    false -> unconfirmed
                end,
            Next = record(Index, SafeResult, true, State#{
                active := maps:remove(WorkerPid, Active), cleanup := Cleanup, closed_proof := Proof
            }),
            case SafeResult of
                {error, #{kind := closed}} -> stop(Next);
                {error, #{kind := cancelled}} -> stop(Next);
                _ -> Next
            end;
        _ ->
            State#{active := Active#{WorkerPid := Updated}}
    end.

%% The terminal monitor reason for openai:close/1 is emitted only after its resource
%% registry is drained. A port/driver DOWN alone is deliberately insufficient.
-doc "Wait within the cleanup budget and report whether context shutdown was confirmed.".
-spec cleanup_barrier(work(), reference(), non_neg_integer()) ->
    {ok | {error, openai:error()}, boolean()}.
cleanup_barrier(#{closed_proof := true}, _, _) ->
    {ok, true};
cleanup_barrier(#{client := Client, cancel_deadline := CancelDeadline} = State, Ref, Budget) ->
    %% The RPC and our independent monitor share one budget. Their DOWN signals
    %% need not become visible together; only the context-specific reason proves
    %% that Client resources were drained. Never restart the cancellation clock.
    Deadline = min(now_ms() + Budget, CancelDeadline),
    Result =
        case remaining(Deadline) of
            0 -> {error, error_value(cleanup_timeout)};
            Wait -> openai_client:http_await_cleanup(Client, Ref, Wait)
        end,
    case Result of
        ok ->
            {ok, false};
        Error ->
            await_cleanup_proof(State, Error, Deadline)
    end.

%% Wait for confirmation that the worker released its request resources.
-spec await_cleanup_proof(work(), {error, openai:error()}, integer()) ->
    {ok | {error, openai:error()}, boolean()}.
await_cleanup_proof(#{coordinator_monitor := MonitorRef, context := Context}, Error, Deadline) ->
    receive
        {'DOWN', MonitorRef, process, _, {shutdown, {client_closed, Context}}} -> {ok, true};
        {'DOWN', MonitorRef, process, _, _} -> {Error, false}
    after remaining(Deadline) -> {Error, false}
    end.

%% Normalize a file upload result for batch aggregation.
-spec upload_result(openai_http:result()) -> {{ok, map()} | {error, map()}, boolean()}.
upload_result({ok, Http}) ->
    case openai_response:from_http(Http, file_object) of
        {ok, Value} ->
            case openai_response:to_map(Value) of
                #{<<"id">> := ID} when is_binary(ID), byte_size(ID) > 0 ->
                    Meta = openai_response:metadata(Value),
                    {
                        {ok,
                            maps:filter(
                                fun(_, ParsedValue) ->
                                    is_binary(ParsedValue)
                                end,
                                #{file_id => ID, request_id => maps:get(request_id, Meta, null)}
                            )},
                        true
                    };
                _ ->
                    {{error, error_value(invalid_response)}, true}
            end;
        {error, Error} ->
            {{error, Error}, maps:get(kind, Error) =/= cleanup_timeout}
    end;
upload_result({error, Error}) ->
    {{error, Error}, maps:get(kind, Error) =/= cleanup_timeout}.

%% Record an indexed outcome without disturbing input order.
-spec record(non_neg_integer(), {ok, map()} | {error, map()}, boolean(), work()) -> work().
record(Index, {ok, Uploaded}, _, #{uploaded := Files} = State) ->
    State#{uploaded := [Uploaded#{input_index => Index} | Files]};
record(Index, {error, Error}, Dispatched, #{failed := Failures, unknown := Unknown} = State) ->
    Failure = (maps:with([kind, status, request_id], Error))#{input_index => Index},
    UnknownInputs =
        case Dispatched of
            true -> [Index | Unknown];
            false -> Unknown
        end,
    State#{
        failed := [Failure | Failures],
        unknown := UnknownInputs,
        primary => maps:get(primary, State, Error)
    }.

%% Stop outstanding upload work and await worker termination.
-spec stop(work()) -> work().
stop(#{stopping := true} = State) ->
    State;
stop(#{active := Active, queue := Queue, not_started := NotStarted} = State) ->
    maps:foreach(
        fun(Pid, _) ->
            Pid ! {http_stop, cancelled}
        end,
        Active
    ),
    State#{
        stopping := true,
        queue := [],
        cancel_deadline := now_ms() + ?CLEANUP,
        not_started := NotStarted ++ [InputIndex || #{input_index := InputIndex} <- Queue],
        primary => maps:get(primary, State, error_value(closed))
    }.

%% Resolve the batch result using completed uploads and failures.
-spec finish(work()) -> {ok, [uploaded_file()]} | {error, openai:error()}.
finish(
    #{
        uploaded := Uploaded,
        failed := Failed,
        unknown := Unknown,
        not_started := NotStarted,
        active := Active,
        cleanup := Cleanup
    } = State
) ->
    Sorted = lists:sort(
        fun(Left, Right) ->
            maps:get(input_index, Left) =< maps:get(input_index, Right)
        end,
        Uploaded
    ),
    case maps:find(primary, State) of
        error when Cleanup =:= confirmed -> {ok, lists:reverse(Uploaded)};
        _ ->
            Primary = maps:get(primary, State, error_value(cleanup_timeout)),
            Known = [maps:get(input_index, UploadedFile) || UploadedFile <- Sorted],
            UnknownAll =
                (Unknown ++ [InputIndex || #{input_index := InputIndex} <- maps:values(Active)]) --
                    Known,
            Summary = (summary(#{
                uploaded_files => Sorted,
                failed_inputs => Failed,
                unknown_inputs => UnknownAll,
                not_started_inputs => NotStarted,
                existing_file_ids => [],
                phase => uploads,
                batch_outcome => not_started
            }))#{
                local_cleanup := Cleanup
            },
            case Cleanup of
                confirmed ->
                    {error, Primary#{upload_summary => Summary}};
                unconfirmed ->
                    {error, (error_value(cleanup_timeout))#{
                        upload_summary => Summary#{primary_error => Primary}
                    }}
            end
    end.

%% Summarize completed files and unresolved inputs.
-spec summary(#{
    uploaded_files := [map()],
    existing_file_ids := [binary()],
    phase := atom(),
    batch_outcome := atom(),
    atom() => term()
}) -> upload_summary().
summary(
    #{
        uploaded_files := Uploaded,
        existing_file_ids := Existing,
        phase := Phase,
        batch_outcome := Outcome
    } = Details
) ->
    Sort = fun(Items) ->
        lists:sort(
            fun(Left, Right) ->
                maps:get(input_index, Left) =< maps:get(input_index, Right)
            end,
            Items
        )
    end,
    #{
        phase => Phase,
        uploaded_files => Sort(Uploaded),
        failed_inputs => Sort(maps:get(failed_inputs, Details, [])),
        unknown_inputs => lists:usort(maps:get(unknown_inputs, Details, [])),
        not_started_inputs => lists:sort(maps:get(not_started_inputs, Details, [])),
        existing_file_ids => Existing,
        batch_outcome => Outcome,
        local_cleanup => confirmed,
        remote_cleanup => not_attempted
    }.

%% Construct a sanitized file workflow error.
-spec failure(closed | invalid_argument | invalid_response | timeout) ->
    {error, #{
        kind :=
            cleanup_timeout
            | closed
            | connection_error
            | invalid_argument
            | invalid_response
            | timeout,
        message := <<_:312>>
    }}.
failure(Kind) ->
    {error, error_value(Kind)}.

%% Select the public error for the failed operation.
-spec error_value(
    cleanup_timeout | closed | connection_error | invalid_argument | invalid_response | timeout
) ->
    #{
        kind :=
            cleanup_timeout
            | closed
            | connection_error
            | invalid_argument
            | invalid_response
            | timeout,
        message := <<_:312>>
    }.
error_value(Kind) ->
    #{kind => Kind, message => <<"Vector store operation did not complete">>}.

%% Classify whether the create request produced a known result.
-spec create_outcome(openai:error()) -> not_started | unknown.
create_outcome(#{kind := Kind}) when Kind =:= invalid_argument; Kind =:= unsupported_option ->
    not_started;
create_outcome(_) ->
    unknown.
