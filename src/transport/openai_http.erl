%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_http).

-moduledoc """
Internal buffered HTTPS transport. HTTP statuses, including 401, are results;
resource-level status classification and response models belong to resource APIs.
One driver owns one operation while a connection worker remains the Gun owner.
""".

-export([request/3, request_async/3, cancel/2, init/1]).
-export([request_async_owned/4]).
-export([validate_options/1]).

-export_type([request/0, response/0, options/0, result/0, headers/0]).

-define(MAX_BODY_BYTES, 1048576).
-define(CLEANUP_MS, 2000).

%% Driver startup has one owner and one shared Client context. started_at_ms is
%% monotonic and includes callback time in an explicitly enabled total deadline.
-type http_init() :: #{
    coordinator_pid := pid(),
    context_ref := reference(),
    client_overrides :=
        openai_client:options()
        | #{rate_limit_budget := {integer(), non_neg_integer() | undefined}, atom() => term()},
    prepared_request := openai_request:prepared(),
    request_options := options(),
    started_at_ms := integer(),
    owner_pid := pid()
}.

%% Final wire fields, kept separate from the lease identity and mutable driver
%% state. Sending does not itself prove peer receipt or autonomous cleanup.
-type outbound_send() :: #{
    gun_pid := pid(),
    method := binary(),
    target := binary(),
    headers := headers(),
    body := openai_upload:body()
}.

%% Refresh/invalidation belongs to the existing cancellable auth job. No new
%% callback timer; total_deadline is monotonic milliseconds or infinity.
-type workload_request() :: #{
    target := {pid(), reference()},
    view := reference(),
    total_deadline := openai_timeout:deadline(),
    request_ref := reference(),
    expected_invalidated_token := binary() | null | undefined
}.

-doc "Ordered response headers including repeated names.".
-type headers() :: [{binary(), binary()}].

-doc "Prepared input to the shared HTTP request pipeline.".
-type request() :: openai_request:request().

-doc "HTTP status, headers, payload and optional streaming cursor before resource parsing.".
-type response() :: #{
    status := 200..599,
    headers := headers(),
    body := binary(),
    trailers := headers(),
    call_summary => map(),
    request_id => binary(),
    raw_response => binary(),
    stream_cursor => openai_stream:stream()
}.

-doc "Per-request transport and response handling policy.".
-type options() :: #{
    timeout => openai_timeout:request_timeout() | undefined,
    max_retries => non_neg_integer() | undefined,
    total_timeout_ms => openai_timeout:duration() | undefined,
    timeout_ms => openai_timeout:duration() | undefined,
    cacerts => system | [binary()],
    follow_redirects => boolean(),
    stream => boolean(),
    body_stream => boolean(),
    body_limits => openai_body:limits(),
    stream_limits => openai_sse:limits()
}.

-doc "HTTP response or transport failure before resource parsing.".
-type result() :: {ok, response()} | {error, openai:error()}.

-type state() :: #{
    coordinator := pid(),
    context := reference(),
    from := gen_server:from() | {http_reply, reference()} | undefined,
    retry_control => reference(),
    owner := pid(),
    overrides :=
        openai_client:options()
        | #{rate_limit_budget := {integer(), non_neg_integer() | undefined}, atom() => term()},
    owner_monitor := reference(),
    coordinator_monitor := reference(),
    request := openai_request:prepared(),
    config => openai_client:config(),
    original_config => openai_client:config(),
    max_retries => non_neg_integer(),
    retries_taken := non_neg_integer(),
    attempts_sent := non_neg_integer(),
    waited_ms := non_neg_integer(),
    wait_start => integer(),
    pending_rate_limit => integer(),
    pending_response => result(),
    save_limit => non_neg_integer(),
    stop_reason => atom(),
    retry_deadline => integer(),
    interrupted := boolean(),
    wire => openai_request:wire(),
    started := integer(),
    deadline := openai_timeout:deadline(),
    timeouts => openai_timeout:phases(),
    phase => read | write,
    phase_deadline := openai_timeout:deadline(),
    attempt := reference(),
    pending => gen_server:request_id(),
    options := options(),
    stage :=
        waiting
        | uploading
        | upload_reset
        | registering
        | credentials
        | credential_cleanup
        | acquiring
        | cookie_query
        | cookie_store
        | hook_request
        | hook_response
        | writing
        | reading
        | backoff
        | finishing
        | stream_buffered
        | stream_done,
    sse => map(),
    trailers => headers(),
    credential_worker => {pid(), reference(), reference()},
    credential_result =>
        binary()
        | openai_sigv4:credentials()
        | openai_google_auth:credential()
        | {error, openai:error()}
        | failed,
    workload_token => binary(),
    auth_replayed => boolean(),
    auth_invalidate => binary(),
    auth_invalidate_only => boolean(),
    provider_definition => openai_providers:definition(),
    lease => openai_client:lease(),
    gun_monitor => reference(),
    stream => gun:stream_ref(),
    status => 200..599,
    headers => headers(),
    chunks := [binary()],
    bytes := non_neg_integer(),
    final => result(),
    cleanup_deadline => integer(),
    detached_cache => boolean(),
    cache_application_monitor => reference(),
    mode => checkin | release,
    redirects := non_neg_integer(),
    next_wire => openai_request:wire(),
    hook_result => binary() | failed,
    cookie_headers => headers(),
    cookie_response => tuple(),
    cookie_messages => [term()],
    pool_budget_ms => openai:duration_ms(),
    upload_worker => {pid(), reference(), reference()},
    upload_next => credentials | acquire,
    upload_retry_result => result(),
    upload_start_seen => boolean(),
    upload_complete => boolean()
}.

-doc """
Perform one operation with phase timeouts and an optional total deadline,
followed by bounded cleanup. max_retries inherits the Client budget (default 2);
retries replay the original binary/prepared JSON after confirmed release/checkin.
timeout_ms is the legacy internal alias of
total_timeout_ms; specifying both aliases is invalid, even with undefined.
Caller supplies a fresh ref before calling; another process may cancel it once
registered. No unsolicited result messages are sent to the caller.
""".
-spec request(openai:client(), request(), options()) -> result().
request(Client, Request, Options) ->
    Started = now_ms(),
    case valid_options(Options) of
        true ->
            case openai_request:prepare(Request) of
                {ok, Prepared} ->
                    execute(Client, Prepared, Options, Started);
                Error ->
                    Error
            end;
        false ->
            error_result(invalid_argument)
    end.

%% Start a prepared HTTP request and return its driver and asynchronous reply ID.
-doc false.
-spec request_async(openai:client(), request(), options()) ->
    {ok, pid(), gen_server:request_id()} | {error, openai:error()}.
request_async(Client, Request, Options) ->
    case start_driver(Client, Request, Options) of
        {ok, Pid} -> {ok, Pid, gen_server:send_request(Pid, execute)};
        Error -> Error
    end.

%% Internal caller-owned alias protocol for selective receives in upload helpers.
%% Deactivating the alias discards future replies without touching other mail.
-doc false.
-spec request_async_owned(openai:client(), request(), options(), reference()) ->
    {ok, pid()} | {error, openai:error()}.
request_async_owned(Client, Request, Options, Alias) when is_reference(Alias) ->
    case start_driver(Client, Request, Options) of
        {ok, Pid} ->
            Pid ! {http_execute, self(), Alias},
            {ok, Pid};
        Error ->
            Error
    end.

%% Register a monitored request driver under the caller’s client context.
-spec start_driver(openai:client(), request(), options()) -> {ok, pid()} | {error, openai:error()}.
start_driver(Client, Request, Options) ->
    Started = now_ms(),
    case
        {valid_options(Options), openai_request:prepare(Request), openai_client:http_target(Client)}
    of
        {true, {ok, Prepared}, {ok, Coordinator, Context, Overrides}} ->
            case
                proc_lib:start(
                    ?MODULE,
                    init,
                    [
                        #{
                            coordinator_pid => Coordinator,
                            context_ref => Context,
                            client_overrides => Overrides,
                            prepared_request => Prepared,
                            request_options => Options,
                            started_at_ms => Started,
                            owner_pid => self()
                        }
                    ],
                    infinity
                )
            of
                {ok, Pid} -> {ok, Pid};
                _ -> error_result(internal_error)
            end;
        {_, {error, _} = Error, _} ->
            Error;
        {_, _, {error, _} = Error} ->
            Error;
        _ ->
            error_result(invalid_argument)
    end.

-doc "Cancel a registered request and wait for cleanup; unknown/completed refs return an error.".
-spec cancel(openai:client(), reference()) -> ok | {error, openai:error()}.
cancel(Client, Ref) when is_reference(Ref) ->
    openai_client:http_cancel(Client, Ref, ?CLEANUP_MS);
cancel(_, _) ->
    error_result(invalid_argument).

%% Execute within the original start time and wait for the driver’s final reply.
-spec execute(openai:client(), openai_request:prepared(), options(), integer()) -> result().
execute(Client, Request, Options, Started) ->
    case openai_client:http_target(Client) of
        {ok, Coordinator, Context, Overrides} ->
            case
                proc_lib:start(
                    ?MODULE,
                    init,
                    [
                        #{
                            coordinator_pid => Coordinator,
                            context_ref => Context,
                            client_overrides => Overrides,
                            prepared_request => Request,
                            request_options => Options,
                            started_at_ms => Started,
                            owner_pid => self()
                        }
                    ],
                    infinity
                )
            of
                {ok, Pid} ->
                    %% The driver enforces operation and cleanup timers. A caller
                    %% timeout would otherwise race cleanup or reintroduce a cap.
                    case openai_client:retry_check(Client) of
                        undefined ->
                            try
                                gen_server:call(Pid, execute, infinity)
                            catch
                                exit:Reason -> execute_error(Reason)
                            end;
                        Check ->
                            Alias = monitor(process, Pid, [{alias, demonitor}]),
                            try
                                Pid ! {http_execute, self(), Alias, controlled},
                                controlled_reply(Pid, Alias, Check)
                            after
                                demonitor(Alias, [flush])
                            end
                    end;
                {error, _} ->
                    error_result(internal_error)
            end;
        Error ->
            Error
    end.

%% Run the predicate on the cursor owner. Never copy its ledger or callback to the driver.
-spec controlled_reply(pid(), reference(), fun(() -> boolean())) -> result().
controlled_reply(Pid, Alias, Check) ->
    receive
        {http_reply, Alias, Result} ->
            Result;
        {'DOWN', Alias, process, Pid, Reason} ->
            execute_error({Reason, {gen_server, call, []}});
        {retry_check, Alias, Ref} ->
            Stop =
                try Check() of
                    false -> false;
                    _ -> true
                catch
                    _:_ -> true
                end,
            Pid ! {Ref, Stop},
            controlled_reply(Pid, Alias, Check)
    end.

%% Convert a failed driver call into a public transport error.
-spec execute_error(term()) -> {error, openai:error()}.
execute_error({noproc, {gen_server, call, _}}) ->
    error_result(closed);
execute_error({normal, {gen_server, call, _}}) ->
    error_result(closed);
execute_error({{shutdown, http_driver_failed}, {gen_server, call, _}}) ->
    error_result(internal_error);
execute_error({shutdown, {gen_server, call, _}}) ->
    error_result(closed);
execute_error({{shutdown, _}, {gen_server, call, _}}) ->
    error_result(closed);
execute_error(_) ->
    error_result(connection_error).

%% Initialize a request driver and its ownership monitors.
-doc false.
-spec init(http_init()) -> no_return().
init(#{
    coordinator_pid := Coordinator,
    context_ref := Context,
    client_overrides := Overrides,
    prepared_request := Request,
    request_options := Options,
    started_at_ms := Started,
    owner_pid := Owner
}) ->
    process_flag(trap_exit, true),
    OwnerM = monitor(process, Owner),
    CoordinatorM = monitor(process, Coordinator),
    proc_lib:init_ack({ok, self()}),
    Attempt = make_ref(),
    State = #{
        coordinator => Coordinator,
        context => Context,
        from => undefined,
        owner => Owner,
        overrides => Overrides,
        options => Options,
        owner_monitor => OwnerM,
        coordinator_monitor => CoordinatorM,
        request => Request,
        started => Started,
        deadline => openai_timeout:deadline(Started, total_option(Options, Overrides)),
        phase_deadline => infinity,
        attempt => Attempt,
        stage => waiting,
        chunks => [],
        bytes => 0,
        redirects => 0,
        retries_taken => 0,
        attempts_sent => 0,
        waited_ms => 0,
        interrupted => false
    },
    try
        loop(State)
    catch
        exit:normal ->
            exit(normal);
        _:_ ->
            %% No raw reason, arguments, headers, credentials or body in diagnostics.
            exit({shutdown, http_driver_failed})
    end.

%% Read monotonic milliseconds for elapsed time and deadline arithmetic.
-spec now_ms() -> integer().
now_ms() ->
    erlang:monotonic_time(millisecond).

%% Select a per-request option before falling back to client settings.
-spec option(
    max_retries | timeout,
    options(),
    openai_client:config(),
    non_neg_integer() | openai_timeout:phases()
) -> non_neg_integer() | openai_timeout:request_timeout().
option(Key, Options, Config, Default) ->
    case maps:get(Key, Options, undefined) of
        undefined -> maps:get(Key, Config, Default);
        Value -> Value
    end.

%% Resolve the total request deadline separately from phase timeouts.
-spec total_option(options(), openai_client:config()) -> openai_timeout:duration().
total_option(Options, Config) ->
    Key =
        case maps:is_key(timeout_ms, Options) of
            true -> timeout_ms;
            false -> total_timeout_ms
        end,
    case maps:get(Key, Options, undefined) of
        undefined -> maps:get(total_timeout_ms, Config, null);
        Value -> Value
    end.

%% Combine effective client settings with the prepared request.
-spec configure(openai_client:config(), state()) -> state().
configure(Config, State) ->
    Options = maps:get(options, State),
    Timeouts = openai_timeout:phases(option(timeout, Options, Config, openai_timeout:default())),
    Deadline = openai_timeout:deadline(maps:get(started, State), total_option(Options, Config)),
    New = State#{
        deadline := Deadline,
        timeouts => Timeouts,
        original_config => Config,
        pool_budget_ms => maps:get(pool_remaining_ms, Config, maps:get(pool, Timeouts)),
        max_retries => option(max_retries, Options, Config, 2)
    },
    case openai_timeout:remaining(Deadline) of
        0 -> interrupt_result(timeout_result(total), New);
        _ -> prepare_upload(Config, New)
    end.

%% Open upload sources under the request’s cleanup scope.
-spec prepare_upload(openai_client:config(), state()) -> state().
prepare_upload(Config, #{request := #{body := Body, header_layers := Layers}} = State) ->
    Hint = lists:any(
        fun({Key, Value}) ->
            string:lowercase(Key) =:= <<"content-type">> andalso is_binary(Value) andalso
                case Value of
                    <<"multipart/form-data", _/binary>> -> true;
                    _ -> false
                end
        end,
        client_headers(Config) ++ lists:append(Layers)
    ),
    case is_map(Body) orelse Hint of
        true -> select_upload(Config, State);
        false -> credentials(Config, State)
    end.

%% Choose the prepared upload representation for the current attempt.
-spec select_upload(openai_client:config(), state()) -> state().
select_upload(Config, #{request := Request} = State) ->
    NeedHash =
        case maps:get(provider, Config, null) of
            null ->
                false;
            Provider ->
                {ok, Definition} = openai_providers:definition(Provider),
                lists:member(
                    maps:get(type, maps:get(source, Definition)),
                    [aws_static, aws_default, aws_profile, aws_provider]
                )
        end,
    case
        openai_request:build_unsigned(
            #{
                base_url => maps:get(base_url, Config),
                client_headers => client_headers(Config),
                default_query => maps:get(default_query, Config, #{}),
                sdk_headers => openai_headers:defaults()
            },
            maps:get(request, State)
        )
    of
        {error, _} = Error ->
            finish(Error, false, State);
        Wire ->
            Headers = maps:get(headers, Wire),
            Multipart =
                case header(<<"content-type">>, Headers) of
                    <<"multipart/form-data", _/binary>> -> true;
                    _ -> false
                end,
            case {Multipart, maps:get(raw_body, Request, false), maps:get(body, Request)} of
                {true, true, _} ->
                    %% Pinned default-header construction evaluates an ordinary
                    %% key callback before rejecting content+multipart. No source
                    %% is opened, and provider/workload exchanges are not started.
                    case
                        {
                            maps:get(provider, Config, null),
                            maps:get(workload_identity, Config, null)
                        }
                    of
                        {null, null} -> key_credentials(Config, State);
                        _ -> finish(error_result(invalid_argument), false, State)
                    end;
                {false, _, Body} when is_binary(Body) -> credentials(Config, State);
                _ ->
                    try
                        Plan =
                            case maps:get(body, Request) of
                                Body when is_map(Body) -> Body;
                                _ ->
                                    openai_upload:plan(#{
                                        files => [],
                                        json => maps:get(multipart_data, Request, undefined)
                                    })
                            end,
                        PreparedPlan = openai_upload:configure(Plan, Headers),
                        State#{
                            config => Config,
                            stage := uploading,
                            upload_worker => openai_upload:start(PreparedPlan, NeedHash)
                        }
                    catch
                        _:_ -> finish(error_result(invalid_argument), false, State)
                    end
            end
    end.

%% Rewind a replayable source before proceeding to the next attempt.
-spec reset_upload(openai_client:config(), state(), acquire | credentials) -> state().
reset_upload(Config, State, Action) ->
    Body =
        case Action of
            credentials -> maps:get(body, maps:get(request, State));
            acquire -> maps:get(body, maps:get(wire, State))
        end,
    case Body of
        BodyBytes when is_binary(BodyBytes) ->
            case Action of
                credentials -> credentials(Config, State);
                acquire -> acquire(Config, State)
            end;
        _ ->
            ok = openai_upload:reset(maps:get(upload_worker, State)),
            State#{config => Config, stage := upload_reset, upload_next => Action}
    end.

%% Determine the active timeout and start cleanup when its budget expires.
-spec expired(state()) -> state().
expired(#{deadline := Deadline} = State) ->
    Phase =
        case openai_timeout:remaining(Deadline) of
            0 -> total;
            _ -> maps:get(phase, State)
        end,
    interrupt_result(timeout_result(Phase), maps:remove(next_wire, State)).

%% Start the selected phase without extending the total deadline.
-spec phase(read | write, integer(), state()) -> state().
phase(Phase, At, #{timeouts := Timeouts} = State) ->
    State#{
        phase => Phase, phase_deadline := openai_timeout:deadline(At, maps:get(Phase, Timeouts))
    }.

%% Wait for driver messages within the active phase and cleanup budgets.
-spec loop(state()) -> no_return().
loop(#{stage := Stage, deadline := Deadline} = State) ->
    Limit =
        case Stage of
            finishing -> maps:get(cleanup_deadline, State);
            credential_cleanup -> maps:get(cleanup_deadline, State);
            backoff -> openai_timeout:minimum(Deadline, maps:get(retry_deadline, State));
            hook_request -> Deadline;
            hook_response -> Deadline;
            _ -> openai_timeout:minimum(Deadline, maps:get(phase_deadline, State))
        end,
    case openai_timeout:remaining(Limit) =:= 0 of
        true when Stage =:= finishing -> report(State, error_result(cleanup_timeout));
        true when Stage =:= credential_cleanup -> report(State, error_result(cleanup_timeout));
        true when Stage =:= backoff ->
            ok = retry_check(State),
            case openai_timeout:remaining(Deadline) of
                0 ->
                    loop(interrupt_result(timeout_result(total), State));
                _ when is_map_key(pending_rate_limit, State) ->
                    case now_ms() >= maps:get(pending_rate_limit, State) of
                        true ->
                            report_buffered(
                                State#{stop_reason => retry_delay_exceeded},
                                maps:get(upload_retry_result, State)
                            );
                        false ->
                            loop(
                                reset_upload(
                                    maps:get(original_config, State),
                                    maps:remove(retry_deadline, State#{waited_ms := waited(State)}),
                                    credentials
                                )
                            )
                    end;
                _ ->
                    loop(
                        reset_upload(
                            maps:get(original_config, State),
                            maps:remove(retry_deadline, State#{waited_ms := waited(State)}),
                            credentials
                        )
                    )
            end;
        true when Stage =:= waiting ->
            receive
                {'$gen_call', {Owner, _} = From, execute} when Owner =:= map_get(owner, State) ->
                    report(State#{from := From}, timeout_result(total));
                {http_execute, Owner, Alias} when
                    Owner =:= map_get(owner, State), is_reference(Alias)
                ->
                    report(State#{from := {http_reply, Alias}}, timeout_result(total));
                {http_execute, Owner, Alias, controlled} when Owner =:= map_get(owner, State) ->
                    report(State#{from := {http_reply, Alias}}, timeout_result(total));
                {'DOWN', MonitorRef, process, _, _} when
                    MonitorRef =:= map_get(owner_monitor, State);
                    MonitorRef =:= map_get(coordinator_monitor, State)
                ->
                    exit(normal);
                {'EXIT', Coordinator, _} when Coordinator =:= map_get(coordinator, State) ->
                    exit(normal)
            end;
        true ->
            loop(expired(State));
        false ->
            receive
                Message -> loop(consume(Message, State))
            after openai_timeout:wait(Limit) -> loop(State)
            end
    end.

%% Enforce deadlines and owner monitoring before dispatching a message.
-spec consume(term(), state()) -> state().
consume(Message, #{stage := finishing} = State) ->
    dispatch(Message, State);
consume(Message, #{stage := credential_cleanup} = State) ->
    dispatch(Message, State);
consume(
    {'DOWN', MonitorRef, process, Pid, _} = Message,
    #{credential_worker := {Pid, MonitorRef, _}} = State
) ->
    dispatch(Message, State);
consume({http_stop, _} = Message, State) ->
    dispatch(Message, State);
consume({'DOWN', MonitorRef, process, _, _} = Message, #{owner_monitor := MonitorRef} = State) ->
    dispatch(Message, State);
consume(
    {'DOWN', MonitorRef, process, _, _} = Message, #{coordinator_monitor := MonitorRef} = State
) ->
    dispatch(Message, State);
consume({'EXIT', Coordinator, _} = Message, #{coordinator := Coordinator} = State) ->
    dispatch(Message, State);
consume(
    {'$gen_call', {Caller, _} = From, {sse, Ref, Action}} = Message,
    #{request := #{ref := Ref}, sse := SSE, deadline := Deadline} = State
) ->
    case Deadline > now_ms() of
        true ->
            dispatch(Message, State);
        false when Action =:= close -> sse_call(close, From, State);
        false when
            Action =:= next, Caller =:= map_get(owner, State), map_get(waiter, SSE) =:= undefined
        ->
            interrupt_result(timeout_result(total), State#{sse := SSE#{waiter := From}});
        false ->
            gen_server:reply(From, timeout_result(total)),
            interrupt_result(timeout_result(total), State)
    end;
consume(Message, #{deadline := Deadline} = State) ->
    case Deadline > now_ms() of
        true -> dispatch(Message, State);
        false -> interrupt_result(timeout_result(total), maps:remove(next_wire, State))
    end.

%% Advance the HTTP driver for a reply, transport event or lifecycle signal.
-spec dispatch(term(), state()) -> state().
dispatch(
    {upload_ready, UploadPid, Tag, Body},
    #{
        upload_worker := {UploadPid, _, Tag},
        stage := uploading,
        config := Config,
        request := Request
    } = State
) ->
    credentials(Config, State#{request := Request#{body := Body}});
dispatch(
    {upload_reset_ready, UploadPid, Tag},
    #{
        upload_worker := {UploadPid, _, Tag},
        stage := upload_reset,
        upload_next := Action,
        config := Config
    } = State
) ->
    ReadyState = maps:remove(upload_retry_result, State),
    case Action of
        credentials -> credentials(Config, ReadyState);
        acquire -> acquire(Config, ReadyState)
    end;
dispatch(
    {upload_reset_failed, UploadPid, Tag},
    #{
        upload_worker := {UploadPid, _, Tag},
        stage := upload_reset,
        upload_retry_result := Result
    } = State
) ->
    report_buffered(State, Result);
dispatch({upload_reset_failed, UploadPid, Tag}, #{upload_worker := {UploadPid, _, Tag}} = State) ->
    interrupt_result(error_result(upload_source_failed), State);
dispatch({upload_failed, UploadPid, Tag}, #{upload_worker := {UploadPid, _, Tag}} = State) ->
    interrupt_result(error_result(upload_source_failed), State);
%% Gun may retire the stream before the upload worker observes upload_pause.
%% Once final headers arrive, response processing owns completion, including
%% any read failure. A late write barrier cannot replace that response.
dispatch(
    {upload_transport_failed, UploadPid, Tag},
    #{upload_worker := {UploadPid, _, Tag}, stage := Stage} = State
) when Stage =:= finishing; is_map_key(cookie_response, State); is_map_key(status, State) ->
    State;
dispatch(
    {upload_transport_failed, UploadPid, Tag}, #{upload_worker := {UploadPid, _, Tag}} = State
) ->
    finish(error_result(connection_error), false, State);
dispatch(
    {upload_sending, UploadPid, Tag},
    #{upload_worker := {UploadPid, _, Tag}, stage := writing} = State
) when
    not is_map_key(status, State)
->
    phase(write, now_ms(), State);
dispatch(
    {upload_progress, UploadPid, Tag},
    #{upload_worker := {UploadPid, _, Tag}, stage := writing} = State
) when
    not is_map_key(status, State)
->
    State#{phase_deadline := infinity};
dispatch(
    {upload_sent, UploadPid, Tag}, #{upload_worker := {UploadPid, _, Tag}, stage := Stage} = State
) when
    Stage =:= cookie_store; Stage =:= hook_response
->
    State#{upload_complete => true};
dispatch(
    {upload_sent, UploadPid, Tag}, #{upload_worker := {UploadPid, _, Tag}, stage := writing} = State
) ->
    phase(read, now_ms(), State#{stage := reading, upload_complete => true});
dispatch({upload_sent, UploadPid, Tag}, #{upload_worker := {UploadPid, _, Tag}} = State) ->
    State;
dispatch(
    {'DOWN', MonitorRef, process, UploadPid, _},
    #{upload_worker := {UploadPid, MonitorRef, _}} = State
) ->
    interrupt_result(error_result(upload_source_failed), maps:remove(upload_worker, State));
dispatch(
    {'$gen_call', From, {sse, Ref, Action}},
    #{request := #{ref := Ref}, sse := _} = State
) ->
    sse_call(Action, From, State);
dispatch({http_execute, Owner, Alias, controlled}, #{owner := Owner, stage := waiting} = State) when
    is_reference(Alias)
->
    execute_request({http_reply, Alias}, State#{retry_control => Alias});
dispatch(
    {http_execute, Owner, Alias}, #{owner := Owner, stage := waiting} = State
) when is_reference(Alias) ->
    execute_request({http_reply, Alias}, State);
dispatch(
    {'$gen_call', {Owner, _} = From, execute},
    #{
        owner := Owner,
        stage := waiting,
        coordinator := _
    } = State
) ->
    execute_request(From, State);
dispatch({http_stop, _}, #{stage := stream_done}) ->
    exit(normal);
dispatch({'DOWN', Monitor, process, _, _}, #{
    stage := stream_done, cache_application_monitor := Monitor
}) ->
    exit(normal);
dispatch({'DOWN', MonitorRef, process, _, _}, #{stage := stream_done, owner_monitor := MonitorRef}) ->
    exit(normal);
dispatch({'DOWN', MonitorRef, process, _, _}, #{
    stage := stream_done, coordinator_monitor := MonitorRef
}) ->
    exit(normal);
dispatch({'EXIT', Pid, _}, #{stage := stream_done, coordinator := Pid}) ->
    exit(normal);
dispatch({http_stop, Kind}, State) ->
    interrupt(Kind, State);
dispatch(
    {'DOWN', MonitorRef, process, _, _},
    #{owner_monitor := MonitorRef, sse := #{close := true}} = State
) ->
    State;
dispatch({'DOWN', MonitorRef, process, _, _}, #{owner_monitor := MonitorRef} = State) ->
    interrupt(cancelled, State);
dispatch({'DOWN', MonitorRef, process, _, _}, #{coordinator_monitor := MonitorRef} = State) ->
    interrupt(closed, State);
dispatch({'EXIT', Pid, _}, #{coordinator := Pid} = State) ->
    interrupt(closed, State);
dispatch(
    {'DOWN', MonitorRef, process, _, Reason}, #{gun_monitor := MonitorRef, stage := Stage} = State
) when
    Stage =:= reading; Stage =:= writing
->
    interrupt_result(connection_error(Reason), State);
dispatch(
    {http_phase, Gun, Ref, write, Action, At},
    #{stage := writing, stream := Ref, lease := #{connection := Gun}} = State
) ->
    case Action of
        start when is_map_key(upload_worker, State), not map_get(upload_start_seen, State) ->
            State#{upload_start_seen := true};
        start ->
            phase(write, At, State);
        stop ->
            phase(read, At, State#{stage := reading, upload_complete => true})
    end;
dispatch(
    {http_phase, _, _, read, progress, _},
    #{sse := #{waiter := undefined}} = State
) ->
    State;
dispatch(
    {http_phase, Gun, Ref, read, progress, At},
    #{stage := reading, stream := Ref, lease := #{connection := Gun}} = State
) ->
    phase(read, At, State);
dispatch(
    {credential_result, Pid, Ref, Result},
    #{stage := Stage, credential_worker := {Pid, _, Ref}} = State
) when Stage =:= hook_request; Stage =:= hook_response ->
    State#{hook_result => Result};
dispatch(
    {credential_result, Pid, Ref, Result},
    #{stage := credentials, credential_worker := {Pid, _, Ref}} = State
) ->
    State#{credential_result => Result};
dispatch(
    {'DOWN', MonitorRef, process, Pid, _},
    #{credential_worker := {Pid, MonitorRef, _}, stage := Stage} = State
) ->
    ClearedState = maps:remove(credential_worker, State),
    case Stage of
        credential_cleanup ->
            release_request(ClearedState#{stage := finishing});
        HookStage when HookStage =:= hook_request; HookStage =:= hook_response ->
            hook_finished(HookStage, ClearedState);
        credentials ->
            case
                {maps:get(deadline, State) > now_ms(), maps:get(credential_result, State, failed)}
            of
                {false, _} ->
                    interrupt_result(timeout_result(total), ClearedState);
                {true, failed} ->
                    finish(error_result(credential_provider_failed), false, ClearedState);
                {true, Key} ->
                    credential_complete(Key, ClearedState)
            end
    end;
dispatch(Message, #{stage := registering, pending := Pending} = State) ->
    case gen_server:check_response(Message, Pending) of
        {reply, {ok, Config}} ->
            case
                openai_request:validate_origin(maps:get(base_url, Config), maps:get(request, State))
            of
                ok -> configure(Config, State);
                {error, _} = Error -> finish(Error, false, State)
            end;
        {reply, {error, _} = Error} ->
            finish(Error, false, State);
        {error, _} ->
            finish(error_result(closed), false, State);
        no_reply ->
            State
    end;
dispatch(Message, #{stage := cookie_query, pending := Pending} = State) ->
    case gen_server:check_response(Message, Pending) of
        {reply, {ok, Headers}} -> request_hook(State#{cookie_headers => Headers});
        {reply, {error, _} = Error} -> finish(Error, false, State);
        {error, _} -> finish(error_result(closed), false, State);
        no_reply -> State
    end;
dispatch(Message, #{stage := cookie_store, pending := Pending} = State) ->
    case gen_server:check_response(Message, Pending) of
        {reply, ok} ->
            Response = maps:get(cookie_response, State),
            Deferred = lists:reverse(maps:get(cookie_messages, State)),
            Ready = maps:without([cookie_response, cookie_messages], State#{stage := reading}),
            lists:foldl(fun dispatch/2, response_hook(Response, Ready), Deferred);
        {reply, {error, _} = Error} ->
            finish(Error, false, State);
        {error, _} ->
            finish(error_result(closed), false, State);
        no_reply ->
            cookie_defer(Message, State)
    end;
dispatch(Message, #{stage := hook_response} = State) ->
    cookie_defer(Message, State);
dispatch(Message, #{stage := acquiring, pending := Pending} = State) ->
    case gen_server:check_response(Message, Pending) of
        {reply, {ok, Lease}} -> send_request(Lease, State);
        {reply, {error, _} = Error} -> finish(Error, false, State);
        {error, _} -> finish(error_result(closed), false, State);
        no_reply -> State
    end;
dispatch(Message, #{stage := Stage} = State) when Stage =:= reading; Stage =:= writing ->
    response_message(Message, State);
dispatch(Message, #{stage := finishing, pending := Pending, mode := Mode} = State) ->
    case gen_server:check_response(Message, Pending) of
        {reply, ok} -> finished(State);
        {reply, _} when Mode =:= checkin -> release_request(State);
        {error, _} when Mode =:= checkin -> release_request(State);
        {reply, _} -> cleanup_failed(State);
        {error, _} -> cleanup_failed(State);
        no_reply -> State
    end;
dispatch(_, State) ->
    State.

%% Attach the reply destination and begin request processing.
-spec execute_request(gen_server:from() | {http_reply, reference()}, state()) -> state().
execute_request(
    From,
    #{
        coordinator := Coordinator,
        context := Context,
        overrides := Overrides,
        request := #{ref := Ref},
        deadline := Deadline
    } = State
) ->
    Pending = gen_server:send_request(
        Coordinator,
        {http_register, Context, Overrides, Ref, Deadline,
            maps:get(
                pool,
                openai_timeout:phases(
                    option(timeout, maps:get(options, State), Overrides, openai_timeout:default())
                )
            ),
            maps:get(owner, State)}
    ),
    State#{from := From, pending => Pending, stage := registering}.

%% Deliver a result through the caller’s selected reply protocol.
-spec http_reply(gen_server:from() | {http_reply, reference()}, term()) -> ok.
http_reply({http_reply, Alias}, Result) ->
    Alias ! {http_reply, Alias, Result},
    ok;
http_reply(From, Result) ->
    gen_server:reply(From, Result).

%% User code runs outside the driver loop, before any connection checkout.
-spec credentials(openai_client:config(), state()) -> state().
credentials(Config, State) ->
    case maps:is_key(auth_io, Config) of
        true ->
            before_acquire(Config, State#{config => Config});
        false ->
            case maps:get(provider, Config, null) of
                null -> account_credentials(Config, State);
                Provider -> provider_credentials(Provider, Config, State)
            end
    end.

%% Resolve organization and project routing for the attempt.
-spec account_credentials(openai_client:config(), state()) -> state().
account_credentials(Config, State) ->
    Security = maps:get(security, maps:get(request, State)),
    case
        maps:get(workload_identity, Config, null) =/= null andalso
            maps:get(bearer_auth, Security, false)
    of
        true -> workload_credentials(Config, State);
        false -> key_credentials(Config, State)
    end.

%% Select the API key or start its callback under the current budget.
-spec key_credentials(openai_client:config(), state()) -> state().
key_credentials(Config, State) ->
    Security = maps:get(security, maps:get(request, State)),
    case {maps:get(bearer_auth, Security, false), maps:get(api_key, Config)} of
        {true, Provider} when is_function(Provider, 0) ->
            credential_provider(Provider, Config, State);
        _ ->
            before_acquire(Config#{api_key := selected_key(Config, State)}, State)
    end.

%% Continue only after the credential worker has completed.
-spec credential_complete(binary() | {error, openai:error()} | ok, state()) -> state().
credential_complete({error, #{retry_refused := true}}, #{pending_response := Last} = State) ->
    finish(Last, false, State#{interrupted := true, stop_reason => retry_delay_exceeded});
credential_complete({error, _} = Error, State) ->
    finish(Error, false, State);
credential_complete(_, #{auth_invalidate_only := true} = State) ->
    finished(maps:without([workload_token, auth_invalidate_only], State));
credential_complete(Key, #{provider_definition := Definition} = State) ->
    provider_authorized(Definition, Key, State);
credential_complete(Key, State) when is_binary(Key) ->
    Config = maps:get(config, State),
    case maps:get(workload_identity, Config, null) of
        null ->
            before_acquire(Config#{api_key := selected_key(Config#{api_key := Key}, State)}, State);
        _ ->
            workload_authorized(Key, Config, State)
    end.

%% Apply exchanged credentials to the pending request.
-spec workload_authorized(binary(), openai_client:config(), state()) -> state().
workload_authorized(Key, Config, #{wire := #{headers := Headers} = Wire} = State) ->
    {ok, Final} = openai_request:merge_headers([
        Headers,
        [{<<"authorization">>, <<"Bearer ", Key/binary>>}]
    ]),
    case {openai_timeout:remaining(maps:get(deadline, State)), lifecycle_message(State)} of
        {0, _} ->
            interrupt_result(timeout_result(total), State);
        {_, {stop, Kind}} ->
            interrupt(Kind, State);
        {_, continue} ->
            acquire(Config, State#{wire := Wire#{headers := Final}, workload_token => Key})
    end.

%% Start or join a workload identity exchange.
-spec workload_credentials(openai_client:config(), state()) -> state().
workload_credentials(Config, State) ->
    Request = maps:get(request, State),
    case
        openai_request:build_unsigned(
            #{
                base_url => maps:get(base_url, Config),
                client_headers => client_headers(Config),
                default_query => maps:get(default_query, Config, #{}),
                sdk_headers => openai_headers:defaults()
            },
            Request
        )
    of
        {error, _} = Error ->
            finish(Error, false, State);
        Wire ->
            workload_wire(Config, State, Wire)
    end.

%% Build the request with the workload authorization headers.
-spec workload_wire(openai_client:config(), state(), openai_request:wire()) -> state().
workload_wire(Config, State, #{headers := Headers} = Wire) ->
    Request = maps:get(request, State),
    case x509_preflight(Config, Wire) of
        {error, _} = Error ->
            finish(Error, false, State);
        ok ->
            [_, Custom, _] = maps:get(header_layers, Request),
            Omitted = lists:any(
                fun({Key, Value}) ->
                    string:lowercase(Key) =:= <<"authorization">> andalso Value =:= omit
                end,
                Custom
            ),
            ClientOmit = lists:any(
                fun({Key, Value}) ->
                    string:lowercase(Key) =:= <<"authorization">> andalso Value =:= omit
                end,
                client_headers(Config)
            ),
            Header = proplists:get_value(<<"authorization">>, Headers),
            %% Recognize an explicitly supplied reference marker; never create
            %% one to represent internal auth or bypass missing-auth validation.
            NeedsExchange =
                Header =:= undefined orelse Header =:= <<"Bearer workload-identity-auth">>,
            case {not NeedsExchange orelse Omitted, ClientOmit andalso Header =:= undefined} of
                {true, _} ->
                    acquire(Config, State#{config => Config, wire => retry_header(Wire, State)});
                {false, true} ->
                    finish(error_result(missing_credentials), false, State);
                {false, false} ->
                    DriverTarget = {maps:get(coordinator, State), maps:get(context, State)},
                    View = maps:get(auth_view, Config),
                    Source0 = maps:get(auth_source, Config),
                    Source =
                        case Source0 of
                            #{kind := x509} ->
                                Source0#{
                                    retry_budget => exchange_budget(State),
                                    options => #{resolved_transport => maps:get(transport, Config)},
                                    timeout => maps:get(timeouts, State),
                                    max_retries => maps:get(max_retries, Config, 2)
                                };
                            _ ->
                                Source0
                        end,
                    Deadline = maps:get(deadline, State),
                    RequestRef = maps:get(ref, Request),
                    Expected = maps:get(auth_invalidate, State, undefined),
                    Fun = fun() ->
                        workload_token(Source, #{
                            target => DriverTarget,
                            view => View,
                            total_deadline => Deadline,
                            request_ref => RequestRef,
                            expected_invalidated_token => Expected
                        })
                    end,
                    State#{
                        config => Config,
                        wire => retry_header(Wire, State),
                        stage := credentials,
                        credential_worker => openai_credentials:start(Fun, auth)
                    }
            end
    end.

%% Compute the time remaining for credential exchange.
-spec exchange_budget(state()) -> none | {initial, integer()} | {pending, integer()}.
exchange_budget(#{pending_rate_limit := End}) ->
    {pending, End};
exchange_budget(#{attempts_sent := 0, overrides := #{rate_limit_budget := {End, _}}}) ->
    {initial, End};
exchange_budget(_) ->
    none.

%% Handle the token service reply before acquiring a service connection.
-spec workload_token(map(), workload_request()) ->
    {ok, binary() | openai_sigv4:credentials() | openai_google_auth:credential()}
    | {error, openai:error()}.
workload_token(#{borrowed := Auth}, #{
    target := _,
    view := _,
    total_deadline := Deadline,
    request_ref := _,
    expected_invalidated_token := Expected
}) ->
    case Expected of
        undefined -> ok;
        _ -> ok = openai_auth:invalidate_token(Auth, Expected)
    end,
    Total =
        case openai_timeout:remaining(Deadline) of
            infinity -> null;
            Ms -> Ms
        end,
    openai_auth:get_token(Auth, #{total_timeout_ms => Total});
workload_token(Source, #{
    target := Target,
    view := View,
    total_deadline := Deadline,
    request_ref := Ref,
    expected_invalidated_token := Expected
}) ->
    case Expected of
        undefined -> ok;
        _ -> ok = openai_client:auth_invalidate(Target, View, Expected)
    end,
    openai_client:auth_token(Target, Source, #{
        view => View, total_deadline => Deadline, request_ref => Ref
    }).

%% Resolve provider-specific credentials for this attempt.
-spec provider_credentials(openai_providers:provider(), openai_client:config(), state()) -> state().
provider_credentials(Provider, Config, State) ->
    {ok, Fallback} = openai_providers:definition(Provider),
    Definition = maps:get(provider_runtime, Config, Fallback),
    Prepared =
        case Definition of
            #{name := azure} -> openai_azure:prepare(Definition, Config, maps:get(request, State));
            _ -> {maps:get(base_url, Config), maps:get(request, State)}
        end,
    case Prepared of
        {error, _} = Error ->
            finish(Error, false, State);
        {Base, Request} ->
            provider_wire(Definition, Config, State, #{base_url => Base, request => Request})
    end.

%% Provider URL selection is pure and precedes every credential callback.
-type provider_wire_input() :: #{base_url := binary(), request := openai_request:prepared()}.

%% Construct the provider route and authorized wire request.
-spec provider_wire(
    openai_providers:definition(), openai_client:config(), state(), provider_wire_input()
) -> state().
provider_wire(Definition, Config, State, #{base_url := ProviderBase, request := ProviderRequest}) ->
    case
        openai_request:build_unsigned(
            #{
                base_url => ProviderBase,
                client_headers => client_headers(Config),
                default_query => maps:get(default_query, Config, #{}),
                sdk_headers => openai_headers:defaults()
            },
            ProviderRequest
        )
    of
        {error, _} = Error ->
            finish(Error, false, State);
        Wire ->
            case openai_providers:preflight(Definition, Wire) of
                ok ->
                    provider_source(
                        Definition,
                        Config,
                        State#{
                            wire => retry_header(Wire, State),
                            config => Config,
                            provider_definition => Definition
                        }
                    );
                Error ->
                    finish(Error, false, State)
            end
    end.

%% Choose the active provider credential source.
-spec provider_source(openai_providers:definition(), openai_client:config(), state()) -> state().
provider_source(#{name := Name, source := #{type := Type}} = Definition, Config, State) ->
    Signing = lists:member(Type, [aws_static, aws_provider, aws_default, aws_profile]),
    ExplicitFollow = maps:get(follow_redirects, maps:get(options, State), false),
    case Signing andalso ExplicitFollow of
        true ->
            finish(error_result(unsupported_option), false, State);
        false ->
            New =
                case Name =:= vertex orelse Signing of
                    true ->
                        State#{options := (maps:get(options, State))#{follow_redirects => false}};
                    false ->
                        State
                end,
            provider_evaluate(Definition, Config, New)
    end.

%% Evaluate provider credentials outside the driver loop.
-spec provider_evaluate(openai_providers:definition(), openai_client:config(), state()) -> state().
provider_evaluate(#{source := #{type := bearer, token := Token}} = Definition, _, State) ->
    provider_authorized(Definition, Token, State);
provider_evaluate(#{source := #{type := environment_bearer}} = Definition, _, State) ->
    Token =
        case os:getenv("AWS_BEARER_TOKEN_BEDROCK") of
            false -> <<>>;
            Value -> unicode:characters_to_binary(Value)
        end,
    provider_authorized(Definition, Token, State);
provider_evaluate(
    #{source := #{type := aws_static, credentials := Credentials}} = Definition, _, State
) ->
    provider_authorized(Definition, Credentials, State);
provider_evaluate(#{source := #{type := Type, callback := Callback}}, _, State) when
    Type =:= token_provider; Type =:= aws_provider
->
    Kind =
        case Type of
            token_provider -> token;
            aws_provider -> aws
        end,
    case lifecycle_message(State) of
        continue ->
            State#{
                stage := credentials,
                credential_worker => openai_credentials:start(Callback, Kind)
            };
        {stop, Reason} ->
            interrupt(Reason, State)
    end;
provider_evaluate(#{source := #{type := google_shared, auth := Auth}}, _, State) ->
    {ok, Owner, View, Source} = openai_auth:borrowed(Auth),
    Deadline = maps:get(deadline, State),
    Phases = maps:get(timeouts, State),
    Fun = fun() ->
        openai_client:auth_token(Owner, Source#{timeout => Phases}, #{
            view => View, total_deadline => Deadline, request_ref => undefined
        })
    end,
    State#{stage := credentials, credential_worker => openai_credentials:start(Fun, auth)};
provider_evaluate(#{source := #{type := Type}} = Definition, Config, State) when
    Type =:= aws_default; Type =:= aws_profile; Type =:= google_default; Type =:= google_credentials
->
    Target = {maps:get(coordinator, State), maps:get(context, State)},
    View = maps:get(auth_view, Config),
    Deadline = maps:get(deadline, State),
    Ref = maps:get(ref, maps:get(request, State)),
    Fun = fun() ->
        openai_client:auth_token(
            Target, #{provider_definition => Definition, timeout => maps:get(timeouts, State)}, #{
                view => View, total_deadline => Deadline, request_ref => Ref
            }
        )
    end,
    State#{stage := credentials, credential_worker => openai_credentials:start(Fun, auth)};
provider_evaluate(_, _, State) ->
    finish(error_result(unsupported_option), false, State).

%% Resume dispatch with validated provider authentication.
-spec provider_authorized(
    openai_providers:definition(),
    binary() | openai_sigv4:credentials() | openai_google_auth:credential(),
    state()
) -> state().
provider_authorized(Definition, Credential, State) ->
    case {openai_timeout:remaining(maps:get(deadline, State)), lifecycle_message(State)} of
        {0, _} ->
            interrupt_result(timeout_result(total), State);
        {_, {stop, Reason}} ->
            interrupt(Reason, State);
        {_, continue} ->
            case provider_authorization(Definition, Credential, State) of
                {ok, Wire} -> acquire(maps:get(config, State), State#{wire := Wire});
                Error -> finish(Error, false, State)
            end
    end.

%% Build authorization metadata for the selected provider.
-spec provider_authorization(
    openai_providers:definition(),
    binary() | openai_sigv4:credentials() | openai_google_auth:credential(),
    state()
) ->
    {ok, openai_request:wire()} | {error, openai:error()}.
provider_authorization(#{name := azure} = Definition, Credential, State) ->
    openai_azure:authorize(Definition, maps:get(wire, State), Credential, maps:get(request, State));
provider_authorization(Definition, Credential, State) ->
    openai_providers:authorize(Definition, maps:get(wire, State), Credential).

%% Select the credential appropriate to the request security requirements.
-spec selected_key(openai_client:config(), state()) -> binary() | null.
selected_key(Config, State) ->
    Security = maps:get(security, maps:get(request, State)),
    case {maps:get(bearer_auth, Security, false), maps:get(api_key, Config)} of
        {true, Key} when is_binary(Key), byte_size(Key) > 0 -> Key;
        _ ->
            case maps:get(admin_api_key_auth, Security, false) of
                true -> maps:get(admin_api_key, Config, null);
                false -> null
            end
    end.

%% Invoke a key provider in a monitored worker.
-spec credential_provider(fun(() -> binary()), openai_client:config(), state()) -> state().
credential_provider(Provider, Config, State) ->
    Worker = openai_credentials:start(Provider),
    State#{config => Config, stage := credentials, credential_worker => Worker}.

%% Resolve request metadata and cookies before lease acquisition.
-spec before_acquire(openai_client:config(), state()) -> state().
before_acquire(Config, State) ->
    case lifecycle_message(State) of
        continue ->
            case maps:get(deadline, State) > now_ms() of
                true ->
                    %% Build once before checkout, so local auth errors do not connect.
                    case build_wire(Config, State) of
                        {error, _} = Error ->
                            finish(Error, false, State);
                        Wire ->
                            case {maps:get(deadline, State) > now_ms(), lifecycle_message(State)} of
                                {false, _} ->
                                    interrupt_result(timeout_result(total), State);
                                {_, {stop, Kind}} ->
                                    interrupt(Kind, State);
                                {true, continue} ->
                                    acquire(Config, State#{wire => retry_header(Wire, State)})
                            end
                    end;
                false ->
                    interrupt_result(timeout_result(total), State)
            end;
        {stop, Kind} ->
            interrupt(Kind, State)
    end.

%% Serialize the request and apply final wire headers.
-spec build_wire(openai_client:config(), state()) ->
    openai_request:wire() | {error, openai:error()}.
build_wire(#{auth_io := _} = Config, State) ->
    Result = openai_request:build_unsigned(
        #{
            base_url => maps:get(base_url, Config),
            client_headers => [],
            default_query => #{},
            sdk_headers => []
        },
        maps:get(request, State)
    ),
    case {maps:get(transport, Config), Result} of
        {#{metadata_origin := {Host, Port}}, #{url := URL} = Wire} ->
            #{scheme := <<"https">>, host := Host, port := Port} = URI = uri_string:parse(URL),
            Scheme =
                case maps:get(metadata_secure, maps:get(transport, Config), false) of
                    true -> <<"https">>;
                    false -> <<"http">>
                end,
            Authority =
                case {Scheme, Port} of
                    {<<"http">>, 80} -> Host;
                    {<<"https">>, 443} -> Host;
                    _ -> <<Host/binary, ":", (integer_to_binary(Port))/binary>>
                end,
            Wire#{
                url := uri_string:recompose(URI#{scheme := Scheme}),
                headers := [{<<"host">>, Authority} | maps:get(headers, Wire)]
            };
        _ ->
            sign_auth_wire(Config, Result)
    end;
build_wire(Config, State) ->
    openai_request:build(
        #{
            base_url => maps:get(base_url, Config),
            api_key => maps:get(api_key, Config),
            client_headers => client_headers(Config),
            default_query => maps:get(default_query, Config, #{}),
            sdk_headers => openai_headers:defaults()
        },
        maps:get(request, State)
    ).

%% Sign the private authentication request after its wire representation is fixed.
-spec sign_auth_wire(openai_client:config(), openai_request:wire() | {error, openai:error()}) ->
    openai_request:wire() | {error, openai:error()}.
sign_auth_wire(
    #{auth_signing := #{credentials := Credentials, region := Region}},
    #{url := URL, headers := Headers} = Wire
) ->
    WithHost = Wire#{headers := [{<<"host">>, openai_sigv4:host_header(URL)} | Headers]},
    {{Year, Month, Day}, {Hour, Minute, Second}} = calendar:universal_time(),
    Timestamp = iolist_to_binary(
        io_lib:format("~4..0B~2..0B~2..0BT~2..0B~2..0B~2..0BZ", [
            Year, Month, Day, Hour, Minute, Second
        ])
    ),
    case
        openai_sigv4:sign(WithHost, #{
            credentials => Credentials,
            region => Region,
            service => <<"sts">>,
            timestamp => Timestamp,
            style => aws
        })
    of
        {ok, Signed} -> Signed;
        Error -> Error
    end;
sign_auth_wire(_, Result) ->
    Result.

%% Observe queued cancellation/death before starting network work or sending bytes.
-spec lifecycle_message(state()) -> continue | {stop, atom()}.
lifecycle_message(#{
    owner_monitor := OwnerM, coordinator_monitor := CoordinatorM, coordinator := Coordinator
}) ->
    receive
        {http_stop, Kind} -> {stop, Kind};
        {'DOWN', OwnerM, process, _, _} -> {stop, cancelled};
        {'DOWN', CoordinatorM, process, _, _} -> {stop, closed};
        {'EXIT', Coordinator, _} -> {stop, closed}
    after 0 -> continue
    end.

%% Check certificate prerequisites before opening a connection.
-spec x509_preflight(openai_client:config(), openai_request:wire()) -> ok | {error, openai:error()}.
x509_preflight(Config, Wire) ->
    case openai_x509:is_identity(maps:get(workload_identity, Config, null)) of
        true -> openai_x509:preflight(maps:get(base_url, Config), Wire);
        false -> ok
    end.

%% Request a lease under the remaining pool and total budgets.
-spec acquire(openai_client:config(), state()) -> state().
acquire(Config, State) ->
    case x509_preflight(Config, maps:get(wire, State)) of
        {error, _} = Error ->
            finish(Error, false, State);
        ok ->
            New =
                case openai_x509:is_identity(maps:get(workload_identity, Config, null)) of
                    true ->
                        State#{options := (maps:get(options, State))#{follow_redirects => false}};
                    false ->
                        State
                end,
            cookie_query(Config, New)
    end.

%% Keep the original wire immutable across retries/redirects: generated Cookie
%% is a per-attempt send header, never copied to a different target origin.
-spec cookie_query(openai_client:config(), state()) -> state().
cookie_query(#{auth_io := _} = Config, State) ->
    acquire_checked(Config, State#{cookie_headers => maps:get(headers, maps:get(wire, State))});
cookie_query(Config, #{coordinator := Coordinator, context := Context, wire := Wire} = State) ->
    Pending = gen_server:send_request(
        Coordinator,
        {cookies, Context, {headers, maps:get(url, Wire), maps:get(headers, Wire)}}
    ),
    State#{config => Config, pending => Pending, stage := cookie_query}.

%% Pause unfinished uploads once final response headers arrive.
-spec cookie_store({gun_response, pid(), reference(), fin | nofin, 200..599, headers()}, state()) ->
    state().
cookie_store(Message, State) ->
    case State of
        #{upload_worker := {UploadPid, _, Tag}, upload_complete := false} ->
            UploadPid ! {upload_pause, self(), Tag},
            ok;
        _ ->
            ok
    end,
    cookie_store_checked(Message, State).

%% Commit response cookies before following redirects or invoking hooks.
-spec cookie_store_checked(
    {gun_response, pid(), reference(), fin | nofin, 200..599, headers()}, state()
) -> state().
cookie_store_checked(Message, #{config := #{auth_io := _}} = State) ->
    response_hook(Message, State);
cookie_store_checked(
    {gun_response, _, _, _, _, Headers} = Message,
    #{coordinator := Coordinator, context := Context, wire := Wire} = State
) ->
    Pending = gen_server:send_request(
        Coordinator, {cookies, Context, {store, maps:get(url, Wire), Headers}}
    ),
    State#{
        pending => Pending, stage := cookie_store, cookie_response => Message, cookie_messages => []
    }.

%% Gun's existing flow=1 bounds outstanding data while the context commits the
%% headers. Owner/cancel/total messages still take the normal interrupt path.
-spec cookie_defer(term(), state()) -> state().
cookie_defer(
    Message, #{lease := #{connection := Gun}, stream := Stream, gun_monitor := Monitor} = State
) ->
    Keep =
        case Message of
            {gun_data, Gun, Stream, _, _} -> true;
            {gun_trailers, Gun, Stream, _} -> true;
            {gun_error, Gun, Stream, _} -> true;
            {gun_error, Gun, _} -> true;
            {'DOWN', Monitor, process, Gun, _} -> true;
            _ -> false
        end,
    case Keep of
        true -> State#{cookie_messages := [Message | maps:get(cookie_messages, State)]};
        false -> State
    end.

%% Hooks receive immutable, value-redacted observations. Each attempt gets its
%% own ordered callbacks; no observer can replace the wire or consume a stream.
-spec request_hook(state()) -> state().
request_hook(#{config := Config, wire := Wire} = State) ->
    case openai_hooks:callbacks(request, Config) of
        [] ->
            acquire_checked(Config, State);
        Callbacks ->
            Headers = maps:get(cookie_headers, State, maps:get(headers, Wire)),
            Snapshot = openai_hooks:snapshot(request, Wire#{headers := Headers}, State),
            State#{
                stage := hook_request,
                hook_result => failed,
                credential_worker => openai_hooks:start(Callbacks, Snapshot)
            }
    end.

%% Observe response metadata before body consumption.
-spec response_hook({gun_response, pid(), reference(), fin | nofin, 200..599, headers()}, state()) ->
    state().
response_hook(
    {gun_response, _, _, _, Status, Headers} = Message, #{config := Config, wire := Wire} = State
) ->
    case openai_hooks:callbacks(response, Config) of
        [] ->
            response_headers(Message, phase(read, now_ms(), State));
        Callbacks ->
            Snapshot = openai_hooks:snapshot(response, Wire, State#{
                status => Status, headers => Headers
            }),
            State#{
                stage := hook_response,
                phase_deadline := infinity,
                hook_result => failed,
                cookie_response => Message,
                cookie_messages => [],
                credential_worker => openai_hooks:start(Callbacks, Snapshot)
            }
    end.

%% Resume the pending phase or propagate a sanitized observer failure.
-spec hook_finished(hook_request | hook_response, state()) -> state().
hook_finished(Stage, State) ->
    case {maps:get(deadline, State) > now_ms(), maps:get(hook_result, State, failed)} of
        {false, _} ->
            interrupt_result(timeout_result(total), State);
        {true, failed} ->
            finish(error_result(hook_failed), false, State);
        {true, <<"observed">>} when Stage =:= hook_request ->
            acquire_checked(maps:get(config, State), maps:remove(hook_result, State));
        {true, <<"observed">>} ->
            Response = maps:get(cookie_response, State),
            Deferred = lists:reverse(maps:get(cookie_messages, State)),
            Ready = phase(
                read,
                now_ms(),
                maps:without([hook_result, cookie_response, cookie_messages], State#{
                    stage := reading
                })
            ),
            lists:foldl(fun dispatch/2, response_headers(Response, Ready), Deferred)
    end.

%% Admit the prepared request only after cancellation and deadline checks.
-spec acquire_checked(openai_client:config(), state()) -> state().
acquire_checked(
    Config,
    #{
        coordinator := Coordinator,
        context := Context,
        attempt := Attempt,
        options := Options
    } = State
) ->
    Wire = maps:get(wire, State),
    URL = maps:get(url, Wire),
    Foreign = origin(URL) =/= origin(maps:get(base_url, Config)),
    #{tls := TLS0} = Transport0 = openai_proxy_routes:select(URL, maps:get(transport, Config)),
    TLS1 =
        case maps:find(cacerts, Options) of
            {ok, system} -> lists:keystore(cacerts, 1, TLS0, {cacerts, public_key:cacerts_get()});
            {ok, CAs} -> lists:keystore(cacerts, 1, TLS0, {cacerts, CAs});
            error -> TLS0
        end,
    TLS =
        case Foreign of
            true -> proplists:delete(certs_keys, TLS1);
            false -> TLS1
        end,
    Pending = gen_server:send_request(
        Coordinator,
        {checkout, Context, URL, Attempt, maps:get(timeouts, State), Transport0#{
            tls := TLS,
            pool_budget_ms => maps:get(pool_budget_ms, State),
            total_deadline => maps:get(deadline, State)
        }}
    ),
    State#{config => Config, pending => Pending, stage := acquiring}.

%% Preserve dictionary positions: custom, generated organization/project, custom.
-spec client_headers(openai_client:config()) -> openai_request:headers().
client_headers(Config) ->
    Custom = maps:get(default_headers, Config, []),
    lists:foldl(
        fun({Key, Name}, Headers) ->
            Value =
                case maps:get(Key, Config, null) of
                    null -> omit;
                    Identity -> Identity
                end,
            case lists:keymember(Name, 1, Custom) of
                %% The final custom update restores an exact key in place.
                true -> Headers;
                false -> Headers ++ [{Name, Value}]
            end
        end,
        Custom,
        [{organization, <<"OpenAI-Organization">>}, {project, <<"OpenAI-Project">>}]
    ).

%% Bind the connection lease to the driver and begin sending.
-spec send_request(openai_client:lease(), state()) -> state().
send_request(
    Lease,
    #{
        wire := #{method := Method, target := Target, headers := Headers, body := Body},
        deadline := Deadline
    } = State
) ->
    Gun = maps:get(connection, Lease),
    _ =
        case maps:get(adapter, maps:get(route, Lease, #{}), false) of
            true -> Gun ! {adapter_control, maps:get(deadline, State), maps:get(timeouts, State)};
            false -> ok
        end,
    LeasedState = State#{lease => Lease, gun_monitor => monitor(process, Gun)},
    Now = now_ms(),
    case {Deadline > Now, lifecycle_message(LeasedState)} of
        {false, _} ->
            interrupt_result(timeout_result(total), LeasedState);
        {_, {stop, Kind}} ->
            interrupt(Kind, LeasedState);
        {true, continue} when map_get(pending_rate_limit, LeasedState) =< Now ->
            finish(maps:get(pending_response, LeasedState), false, LeasedState#{
                interrupted := true,
                stop_reason => retry_delay_exceeded
            });
        {true, continue} ->
            case maps:get(write, maps:get(timeouts, State)) of
                0 ->
                    interrupt_result(timeout_result(write), LeasedState);
                _ ->
                    start_send(
                        #{
                            gun_pid => Gun,
                            method => Method,
                            target => Target,
                            headers => maps:get(cookie_headers, State, Headers),
                            body => Body
                        },
                        Lease,
                        maps:without(
                            [pending_rate_limit, pending_response],
                            LeasedState#{attempts_sent := maps:get(attempts_sent, LeasedState) + 1}
                        )
                    )
            end
    end.

%% Choose buffered or producer-backed transmission on the selected transport.
-spec start_send(outbound_send(), openai_client:lease(), state()) -> state().
start_send(
    #{
        gun_pid := Gun,
        method := Method,
        target := Target,
        headers := Headers,
        body := #{upload_length := 0} = Body
    },
    Lease,
    State
) ->
    Stream = gun:request(
        Gun,
        Method,
        Target,
        openai_upload:headers(Body, Headers),
        <<>>,
        maps:merge(
            #{reply_to => self(), flow => 1},
            maps:without([protocol, adapter], maps:get(route, Lease, #{}))
        )
    ),
    ok = openai_upload:send(Body, Gun, Stream, self()),
    phase(write, now_ms(), State#{
        stage := writing, stream => Stream, upload_start_seen => false, upload_complete => false
    });
start_send(
    #{gun_pid := Gun, method := Method, target := Target, headers := Headers, body := Body},
    Lease,
    State
) when is_map(Body) ->
    Stream = gun:headers(
        Gun,
        Method,
        Target,
        Headers ++ openai_upload:framing(Body),
        maps:merge(
            #{reply_to => self(), flow => 1},
            maps:without([protocol, adapter], maps:get(route, Lease, #{}))
        )
    ),
    ok = openai_upload:send(Body, Gun, Stream, self()),
    phase(write, now_ms(), State#{
        stage := writing, stream => Stream, upload_start_seen => false, upload_complete => false
    });
start_send(
    #{gun_pid := Gun, method := Method, target := Target, headers := Headers, body := Body},
    Lease,
    State
) ->
    Stream = gun:request(
        Gun,
        Method,
        Target,
        Headers,
        Body,
        maps:merge(
            #{reply_to => self(), flow => 1},
            maps:without([protocol, adapter], maps:get(route, Lease, #{}))
        )
    ),
    State#{stage := writing, stream => Stream, phase_deadline := infinity, upload_complete => true}.

%% Consume matching response events, bounding entity accumulation and handling transport
%% failures.
-spec response_message(term(), state()) -> state().
response_message(
    {gun_inform, Gun, Stream, _, _},
    #{lease := #{connection := Gun}, stream := Stream} = State
) ->
    phase(read, now_ms(), State);
response_message(
    {gun_response, Gun, Stream, Fin, Status, Headers},
    #{lease := #{connection := Gun}, stream := Stream} = State
) when
    Status >= 200, Status =< 599
->
    cookie_store({gun_response, Gun, Stream, Fin, Status, Headers}, phase(read, now_ms(), State));
response_message(
    {gun_data, Gun, Stream, Fin, Data},
    #{lease := #{connection := Gun}, stream := Stream, sse := SSE} = State
) ->
    Decoder = openai_content:push(Data, maps:get(decoder, SSE)),
    New = State#{sse := SSE#{decoder := Decoder, ended := Fin =:= fin, credit := false}},
    case Fin of
        fin -> finish({ok, #{}}, true, New#{sse := (maps:get(sse, New))#{transport_end => true}});
        nofin -> sse_progress(New)
    end;
response_message(
    {gun_data, Gun, Stream, Fin, Data},
    #{
        lease := #{connection := Gun},
        stream := Stream,
        status := _,
        bytes := Bytes,
        chunks := Chunks
    } = State
) ->
    Size = Bytes + byte_size(Data),
    Options = maps:get(options, State),
    Limit =
        case maps:get(body_stream, Options, false) of
            true ->
                case maps:get(body_limits, Options, #{}) of
                    Limits when is_map(Limits) -> maps:get(raw_bytes, Limits, null);
                    _ -> null
                end;
            false ->
                ?MAX_BODY_BYTES
        end,
    case buffered_budget(Data, Limit, Size, State) of
        {error, #{kind := body_too_large}} when is_map_key(save_limit, State) ->
            finish(
                {ok, #{
                    status => 429, headers => maps:get(headers, State), body => <<>>, trailers => []
                }},
                false,
                maps:remove(save_limit, State#{chunks := [], bytes := 0})
            );
        {error, Error} ->
            interrupt_result({error, Error}, State);
        {ok, Bounded} ->
            Updated = Bounded#{bytes := Size, chunks := [Data | Chunks]},
            New =
                case byte_size(Data) > 0 of
                    true -> phase(read, now_ms(), Updated);
                    false -> Updated
                end,
            case Fin of
                fin ->
                    response_complete([], New);
                nofin ->
                    ok = gun:update_flow(Gun, Stream, 1),
                    New
            end
    end;
response_message(
    {gun_trailers, Gun, Stream, Headers},
    #{lease := #{connection := Gun}, stream := Stream, sse := SSE} = State
) ->
    finish({ok, #{}}, true, State#{
        sse := SSE#{ended := true, transport_end => true}, trailers => Headers
    });
response_message(
    {gun_trailers, Gun, Stream, Headers},
    #{lease := #{connection := Gun}, stream := Stream, status := _} = State
) ->
    response_complete(Headers, State);
response_message(
    {gun_error, Gun, Stream, Reason},
    #{lease := #{connection := Gun}, stream := Stream} = State
) ->
    case {Reason, maps:get(lease, State)} of
        {{adapter_failure, Class, Frames}, _} ->
            interrupt_result(
                {error, #{
                    kind => internal_error,
                    message => <<"HTTP adapter internal failure">>,
                    cause => #{class => Class, stack => Frames}
                }},
                State#{interrupted := true}
            );
        {closing, #{route := #{protocol := http2}, attempt := Attempt, lease := Lease}} ->
            maps:get(coordinator, State) ! {connection_draining, Attempt, Lease, self()},
            %% A GOAWAY refusal is not an invitation to replay this request.
            interrupt_result(connection_error(Reason), State#{interrupted := true});
        _ ->
            interrupt_result(connection_error(Reason), State)
    end;
response_message({gun_error, Gun, Reason}, #{lease := #{connection := Gun}} = State) ->
    interrupt_result(connection_error(Reason), State);
response_message(
    {gun_upgrade, Gun, Stream, _, _},
    #{lease := #{connection := Gun}, stream := Stream} = State
) ->
    interrupt(invalid_response, State);
response_message(
    {gun_response, Gun, Stream, _, _, _},
    #{lease := #{connection := Gun}, stream := Stream} = State
) ->
    interrupt(invalid_response, State);
response_message(_, State) ->
    State.

%% Non-success bodies and redirects use the same incremental decoded boundary
%% as successful Body materialization. Do not wait for the complete wire body to
%% discover a compressed expansion exceeding an explicit limit.
-spec buffered_budget(binary(), non_neg_integer() | null, non_neg_integer(), state()) ->
    {ok, state()} | {error, openai:error()}.
buffered_budget(_, Limit, Size, _) when is_integer(Limit), Size > Limit ->
    error_result(body_too_large);
buffered_budget(Data, _, _, #{options := Options} = State) ->
    Initial = maps:get(body_limits, Options, #{}),
    Limits =
        case maps:find(save_limit, State) of
            error ->
                Initial;
            {ok, Save} when is_map(Initial) ->
                Initial#{decoded_bytes => min(Save, maps:get(decoded_bytes, Initial, null))};
            {ok, Save} ->
                #{decoded_bytes => Save}
        end,
    case is_map(Limits) andalso is_integer(maps:get(decoded_bytes, Limits, null)) of
        false ->
            {ok, State};
        true ->
            Decoder =
                case maps:find(buffered_decoder, State) of
                    {ok, Existing} ->
                        Existing;
                    error ->
                        {ok, New} = openai_content:new(maps:get(headers, State), unbounded),
                        New
                end,
            bounded_decode(
                openai_content:push(Data, Decoder),
                maps:get(buffered_decoded_count, State, 0),
                maps:get(decoded_bytes, Limits),
                State
            )
    end.

%% Stop decoding as soon as the configured output budget is exceeded.
-spec bounded_decode(openai_content:state(), non_neg_integer(), non_neg_integer() | null, state()) ->
    {ok, state()} | {error, openai:error()}.
bounded_decode(Decoder, Count, Limit, State) ->
    case openai_content:next(Decoder) of
        {more, Next} ->
            {ok, State#{buffered_decoder => Next, buffered_decoded_count => Count}};
        {data, Bytes, Next} when Count + byte_size(Bytes) =< Limit ->
            bounded_decode(Next, Count + byte_size(Bytes), Limit, State);
        {data, _, Next} ->
            ok = openai_content:close(Next),
            error_result(body_too_large);
        {error, _} = Error ->
            ok = openai_content:close(Decoder),
            Error
    end.

%% Handle status and headers before selecting streaming or buffered delivery.
-spec response_headers(
    {gun_response, pid(), reference(), fin | nofin, 200..599, headers()}, state()
) -> state().
response_headers(
    {gun_response, Gun, Stream, Fin, Status, Headers},
    #{lease := #{connection := Gun}, stream := Stream} = State
) when
    Status >= 200, Status =< 599
->
    ResponseState = State#{status => Status, headers => Headers},
    case
        Status >= 200 andalso Status < 300 andalso
            (maps:get(stream, maps:get(options, State), false) orelse
                maps:get(body_stream, maps:get(options, State), false))
    of
        true ->
            sse_open(Fin, ResponseState);
        false ->
            Follow = maps:get(
                follow_redirects,
                maps:get(options, State),
                maps:get(follow_redirects, maps:get(config, State), true)
            ),
            WillRedirect =
                Follow andalso header(<<"location">>, Headers) =/= undefined andalso
                    lists:member(Status, [301, 302, 303, 307, 308]),
            RetryUnread =
                not WillRedirect andalso
                    not (Status =:= 401 andalso maps:is_key(workload_token, State)) andalso
                    maps:get(body_stream, maps:get(options, State), false) andalso
                    maps:get(retries_taken, State) < maps:get(max_retries, State, 0) andalso
                    retry_eligible(
                        {ok, #{status => Status, headers => Headers, body => <<>>, trailers => []}},
                        State
                    ),
            Save =
                case {Status, maps:get(rate_limit_budget, maps:get(overrides, State), undefined)} of
                    {429, {_, undefined}} -> 4194304;
                    {429, {_, Bytes}} -> Bytes;
                    _ -> 0
                end,
            case {RetryUnread, Fin} of
                {true, nofin} when Save > 0 -> ResponseState#{save_limit => Save};
                {true, _} ->
                    finish(
                        {ok, #{status => Status, headers => Headers, body => <<>>, trailers => []}},
                        false,
                        ResponseState
                    );
                {false, fin} ->
                    response_complete([], ResponseState);
                {false, nofin} ->
                    ResponseState
            end
    end.

%% Finalize the entity and trailers before releasing the attempt.
-spec response_complete(headers(), state()) -> state().
response_complete(Trailers, #{status := Status, headers := Headers, chunks := Chunks} = State) ->
    Response = #{
        status => Status,
        headers => Headers,
        trailers => Trailers,
        body => iolist_to_binary(lists:reverse(Chunks))
    },
    Marker = header(<<"x-stainless-raw-response">>, maps:get(headers, maps:get(wire, State))),
    WithMarker =
        case Marker of
            undefined -> Response;
            _ -> Response#{raw_response => Marker}
        end,
    WithId =
        case header(<<"x-request-id">>, Headers) of
            undefined -> WithMarker;
            Id -> WithMarker#{request_id => Id}
        end,
    Connection = header(<<"connection">>, Headers),
    Reusable =
        Connection =:= undefined orelse
            not lists:member(<<"close">>, [
                string:trim(string:lowercase(Token))
             || Token <- binary:split(Connection, <<",">>, [global])
            ]),
    Location = header(<<"location">>, Headers),
    Config = maps:get(config, State),
    Follow = maps:get(
        follow_redirects,
        maps:get(options, State),
        maps:get(follow_redirects, Config, true)
    ),
    case
        Follow andalso Location =/= undefined andalso
            lists:member(Status, [301, 302, 303, 307, 308])
    of
        false ->
            finish({ok, WithId}, Reusable, State);
        true ->
            case maps:get(redirects, State) < maps:get(max_redirects, Config, 20) of
                false ->
                    finish(error_result(too_many_redirects), Reusable, State);
                true ->
                    case openai_request:redirect(maps:get(wire, State), Status, Location) of
                        {error, _} = Error ->
                            finish(Error, Reusable, State);
                        Wire when
                            not is_binary(map_get(body, Wire)),
                            not map_get(upload_replayable, map_get(body, Wire))
                        ->
                            finish(error_result(body_not_replayable), false, State);
                        Wire ->
                            Clean = redirect_headers(Wire, Config),
                            %% Retired origins must not fill all idle connection slots.
                            SameOrigin =
                                origin(maps:get(url, maps:get(wire, State))) =:=
                                    origin(maps:get(url, Clean)),
                            finish({ok, WithId}, Reusable andalso SameOrigin, State#{
                                next_wire => Clean,
                                redirects := maps:get(redirects, State) + 1
                            })
                    end
            end
    end.

%% Redirects reuse the previous request, not the credentials preparation path.
-spec redirect_headers(openai_request:wire(), openai_client:config()) -> openai_request:wire().
redirect_headers(#{url := URL, headers := Headers} = Wire, Config) ->
    case origin(URL) =/= origin(maps:get(base_url, Config)) of
        false ->
            Wire;
        true ->
            ClientNames = [
                string:lowercase(Key)
             || {Key, _} <- maps:get(default_headers, Config, [])
            ],
            ProviderNames =
                case maps:get(provider_runtime, Config, undefined) of
                    #{name := azure} -> [<<"api-key">>];
                    _ -> []
                end,
            Names =
                ProviderNames ++
                    [
                        <<"openai-organization">>,
                        <<"openai-project">>,
                        <<"proxy-authorization">>
                        | ClientNames
                    ],
            Wire#{
                headers := [{Key, Value} || {Key, Value} <- Headers, not lists:member(Key, Names)]
            }
    end.

%% Extract the normalized origin used to compare redirect destinations.
-spec origin(binary()) -> {binary(), binary(), inet:port_number()}.
origin(URL) ->
    #{scheme := Scheme, host := Host} = URI = uri_string:parse(URL),
    Protocol = string:lowercase(Scheme),
    Default =
        case Protocol of
            <<"http">> -> 80;
            _ -> 443
        end,
    {Protocol, string:lowercase(Host), maps:get(port, URI, Default)}.

%% Continue after resource release with retry, redirect or final reporting.
-spec finished(state()) -> state().
finished(#{sse := _, upload_worker := Worker} = State) ->
    case openai_upload:stop(Worker, cleanup_remaining(State)) of
        ok -> finished(maps:remove(upload_worker, State));
        Error -> report(maps:remove(upload_worker, State), Error)
    end;
finished(#{sse := #{transport_end := true} = SSE, final := {ok, _}, gun_monitor := _} = State) when
    not is_map_key(close, SSE)
->
    demonitor(maps:get(gun_monitor, State), [flush]),
    maps:get(coordinator, State) !
        {http_result_sent, maps:get(ref, maps:get(request, State)), self()},
    Ready = maps:without([lease, gun_monitor, pending, cleanup_deadline, final, mode], State),
    sse_progress(Ready#{
        stage := stream_buffered,
        deadline := infinity,
        phase_deadline := infinity,
        sse := SSE#{cleaned => true}
    });
finished(#{sse := SSE} = State) ->
    report(State#{sse := SSE#{cleaned => true}}, maps:get(final, State));
finished(#{next_wire := Wire, config := Config} = State) ->
    demonitor(maps:get(gun_monitor, State), [flush]),
    New = maps:without(
        [
            next_wire,
            final,
            mode,
            cleanup_deadline,
            pending,
            lease,
            gun_monitor,
            stream,
            status,
            headers
        ],
        State
    ),
    Ready = New#{
        wire := Wire,
        attempt := make_ref(),
        chunks := [],
        bytes := 0,
        phase_deadline := infinity
    },
    case {maps:get(deadline, Ready) > now_ms(), lifecycle_message(Ready)} of
        {false, _} -> interrupt_result(timeout_result(total), Ready);
        {_, {stop, Kind}} -> interrupt(Kind, Ready);
        {true, continue} -> reset_upload(Config, Ready, acquire)
    end;
finished(State) ->
    Result = maps:get(final, State),
    case {lifecycle_message(State), openai_timeout:remaining(maps:get(deadline, State))} of
        {{stop, Kind}, _} ->
            report_buffered(State, error_result(Kind));
        {_, 0} ->
            report_buffered(State, timeout_result(total));
        {continue, _} ->
            case auth_replayable(State) of
                true ->
                    maybe_auth_replay(State, Result);
                false ->
                    case
                        not maps:get(interrupted, State) andalso
                            maps:get(retries_taken, State) < maps:get(max_retries, State, 0) andalso
                            retry_eligible(Result, State)
                    of
                        true ->
                            case
                                openai_upload:replayable(maps:get(body, maps:get(request, State)))
                            of
                                true -> backoff(State);
                                false -> report_buffered(State, Result)
                            end;
                        false ->
                            report_buffered(State, Result)
                    end
            end
    end.

%% Determine whether authentication refresh may replay the original request.
-spec auth_replayable(state()) -> boolean().
auth_replayable(#{final := {ok, #{status := 401}}, workload_token := _} = State) ->
    not maps:get(interrupted, State);
auth_replayable(_) ->
    false.

%% Invalidate rejected credentials only for an eligible replay.
-spec maybe_auth_replay(state(), result() | {ok, #{}}) -> state().
maybe_auth_replay(#{final := {ok, #{status := 401}}, workload_token := Token} = State, Result) ->
    Replay = openai_upload:replayable(maps:get(body, maps:get(request, State))),
    case maps:get(auth_replayed, State, false) orelse not Replay of
        true ->
            Config = maps:get(original_config, State),
            Source = maps:get(auth_source, Config),
            Target = {maps:get(coordinator, State), maps:get(context, State)},
            View = maps:get(auth_view, Config),
            %% Invalidation still runs after replay exhaustion. Use the existing
            %% monitored credential job so lifecycle/deadline remain responsive.
            Fun = fun() ->
                case Source of
                    #{borrowed := Auth} -> ok = openai_auth:invalidate_token(Auth, Token);
                    _ -> ok = openai_client:auth_invalidate(Target, View, Token)
                end,
                {ok, Token}
            end,
            State#{
                stage := credentials,
                final :=
                    case Replay of
                        true -> Result;
                        false -> error_result(body_not_replayable)
                    end,
                auth_invalidate_only => true,
                credential_worker => openai_credentials:start(Fun, auth)
            };
        false ->
            ClearedState = clear_attempt(State),
            reset_upload(
                maps:get(original_config, State),
                ClearedState#{
                    auth_replayed => true,
                    auth_invalidate => Token,
                    attempt := make_ref(),
                    redirects := 0,
                    chunks := [],
                    bytes := 0,
                    phase_deadline := infinity
                },
                credentials
            )
    end;
maybe_auth_replay(State, Result) ->
    report_buffered(State, Result).

%% Drop attempt-local transport state while preserving the overall budget.
-spec clear_attempt(state()) -> state().
clear_attempt(State) ->
    case maps:find(gun_monitor, State) of
        {ok, MonitorRef} -> _ = demonitor(MonitorRef, [flush]);
        error -> ok
    end,
    maps:without(
        [
            wire,
            config,
            final,
            mode,
            cleanup_deadline,
            pending,
            lease,
            gun_monitor,
            stream,
            status,
            headers,
            credential_result,
            workload_token,
            provider_definition,
            auth_invalidate
        ],
        State
    ).

%% A retry starts from original input, never from the final redirect's wire/config.
%% Reaching here confirms checkin or destructive release of the previous attempt.
-spec retry_eligible(result(), #{
    overrides := #{
        rate_limit_budget => {integer(), non_neg_integer() | undefined}, atom() => term()
    },
    atom() => term()
}) -> boolean().
retry_eligible({ok, #{status := 429, headers := Headers}}, #{overrides := #{rate_limit_budget := _}}) ->
    header(<<"x-should-retry">>, Headers) =/= <<"false">> andalso
        openai_retry:retry_after(Headers, erlang:system_time(millisecond)) =/= excessive;
retry_eligible(Result, _) ->
    openai_retry:eligible(Result, erlang:system_time(millisecond)).

%% Consult the optional cancellation predicate before retrying.
-spec retry_check(state()) -> ok.
retry_check(
    #{
        retry_control := Alias,
        owner_monitor := Owner,
        coordinator_monitor := Coordinator,
        coordinator := Client,
        deadline := Deadline
    } = State
) ->
    Ref = make_ref(),
    Alias ! {retry_check, Alias, Ref},
    receive
        {Ref, false} -> ok;
        {Ref, true} -> report_buffered(State, error_result(cancelled));
        {http_stop, Kind} -> report_buffered(State, error_result(Kind));
        {'DOWN', Owner, process, _, _} -> report_buffered(State, error_result(cancelled));
        {'DOWN', Coordinator, process, _, _} -> report_buffered(State, error_result(closed));
        {'EXIT', Client, _} -> report_buffered(State, error_result(closed))
    after openai_timeout:remaining(Deadline) ->
        report_buffered(State, timeout_result(total))
    end;
retry_check(_) ->
    ok.

%% Schedule the retry delay within the original deadline.
-spec backoff(state()) -> state().
backoff(State) ->
    Headers =
        case maps:get(final, State) of
            {ok, #{headers := ResponseHeaders}} -> ResponseHeaders;
            _ -> []
        end,
    Taken = maps:get(retries_taken, State),
    Ordinary = openai_retry:delay_ms(
        Taken, Headers, erlang:system_time(millisecond), 1.0 - rand:uniform()
    ),
    Hint = openai_retry:retry_after(Headers, erlang:system_time(millisecond)),
    {Delay, BudgetState} =
        case
            {
                maps:get(final, State),
                maps:get(rate_limit_budget, maps:get(overrides, State), undefined)
            }
        of
            {{ok, #{status := 429}}, {End, _}} ->
                Wait =
                    case is_number(Hint) andalso Hint > 0 of
                        true -> ceil(Hint);
                        false -> Ordinary
                    end,
                case now_ms() + Wait >= End of
                    true ->
                        report_buffered(
                            State#{stop_reason => retry_delay_exceeded}, maps:get(final, State)
                        );
                    false ->
                        {Wait, State#{
                            pending_rate_limit => End, pending_response => maps:get(final, State)
                        }}
                end;
            _ ->
                {Ordinary, maps:remove(pending_rate_limit, State)}
        end,
    Source =
        case is_number(Hint) andalso Hint > 0 of
            false ->
                backoff;
            true ->
                case openai_retry:numeric(header(<<"retry-after-ms">>, Headers), 1) of
                    absent -> <<"retry-after">>;
                    _ -> <<"retry-after-ms">>
                end
        end,
    Reason =
        case maps:get(final, State) of
            {ok, _} -> http;
            {error, #{kind := timeout}} -> timeout;
            _ -> connection
        end,
    observe(
        on_retry,
        (observation(State))#{
            attempt => Taken + 1,
            next_attempt => Taken + 2,
            max_attempts => maps:get(max_retries, State) + 1,
            reason => Reason,
            server_delay =>
                case is_number(Hint) of
                    true -> Hint / 1000;
                    false -> null
                end,
            planned_delay => Delay / 1000,
            delay_source => Source
        },
        State
    ),
    case maps:find(gun_monitor, State) of
        {ok, MonitorRef} -> demonitor(MonitorRef, [flush]);
        error -> ok
    end,
    New = maps:without(
        [
            wire,
            config,
            final,
            mode,
            cleanup_deadline,
            pending,
            lease,
            gun_monitor,
            stream,
            status,
            headers,
            credential_result,
            auth_invalidate,
            workload_token,
            provider_definition,
            save_limit
        ],
        BudgetState
    ),
    ok = retry_check(State),
    New#{
        upload_retry_result => maps:get(final, State),
        stage := backoff,
        auth_replayed => false,
        retry_deadline => now_ms() + Delay,
        wait_start => now_ms(),
        retries_taken := Taken + 1,
        attempt := make_ref(),
        redirects := 0,
        chunks := [],
        bytes := 0,
        phase_deadline := infinity
    }.

%% Python adds attempt/read-timeout headers after default-header merging. Only
%% explicit request headers (including omit) suppress them; Client defaults do not.
-spec retry_header(openai_request:wire(), state()) -> openai_request:wire().
retry_header(Wire, #{config := #{auth_io := _}}) ->
    Wire;
retry_header(
    #{headers := Headers} = Wire,
    #{
        request := #{header_layers := Layers}, retries_taken := RetriesTaken
    } = State
) ->
    Defaults =
        [{<<"x-stainless-retry-count">>, integer_to_binary(RetriesTaken)}] ++
            openai_headers:read_timeout(maps:get(read, maps:get(timeouts, State))),
    Generated = [
        {Key, HeaderValue}
     || {Key, HeaderValue} <- Defaults,
        not lists:any(
            fun({Name, Value}) ->
                string:lowercase(Name) =:= Key andalso Value =/= undefined
            end,
            lists:append(Layers)
        )
    ],
    {ok, Merged} = openai_request:merge_headers([Headers, Generated]),
    ReadyHeaders =
        case maps:get(body, Wire) of
            BinaryValue when is_binary(BinaryValue) -> Merged;
            Body -> openai_upload:headers(Body, Merged)
        end,
    Wire#{headers := ReadyHeaders}.

%% Report a failure to confirm transport cleanup.
-spec cleanup_failed(state()) -> no_return().
cleanup_failed(#{sse := _} = State) ->
    report(State, error_result(cleanup_timeout));
cleanup_failed(#{next_wire := _} = State) ->
    report_buffered(State, error_result(cleanup_timeout));
cleanup_failed(State) ->
    %% Never enter retry scheduling without a cleanup acknowledgement.
    report_buffered(State, maps:get(final, State)).

%% Interrupt the active phase with a classified error.
-spec interrupt(atom(), state()) -> state().
interrupt(Kind, State) ->
    interrupt_result(error_result(Kind), maps:remove(next_wire, State#{interrupted := true})).

%% Preserve a terminal error while draining outstanding work.
-spec interrupt_result({error, openai:error()}, state()) -> state().
interrupt_result(_Error, #{stage := finishing, final := {error, _}} = State) ->
    case maps:get(mode, State) of
        checkin -> release_request(State);
        release -> State
    end;
interrupt_result(_, #{stage := credential_cleanup} = State) ->
    State;
interrupt_result(Error, #{stage := finishing} = State) ->
    release_request(State#{final := Error});
interrupt_result(Error, State) ->
    finish(Error, false, State).

%% Record the result and request cleanup before replying.
-spec finish(result() | {ok, #{}}, boolean(), state()) -> state().
finish(Result, Reusable, #{buffered_decoder := Decoder} = State) ->
    ok = openai_content:close(Decoder),
    finish(Result, Reusable, maps:without([buffered_decoder, buffered_decoded_count], State));
finish(Result, _, #{sse := #{cleaned := true}} = State) ->
    report(State, Result);
finish(Result, false, #{credential_worker := {Pid, _, _}} = State) ->
    exit(Pid, kill),
    State#{
        stage := credential_cleanup, final => Result, cleanup_deadline => now_ms() + ?CLEANUP_MS
    };
finish(Result, _Reusable, #{config := #{auth_io := _}} = State) ->
    release_request(State#{
        stage := finishing, final => Result, cleanup_deadline => now_ms() + ?CLEANUP_MS
    });
finish(Result, Reusable, State) ->
    New = State#{stage := finishing, final => Result, cleanup_deadline => now_ms() + ?CLEANUP_MS},
    case Reusable andalso maps:get(upload_complete, State, true) of
        true ->
            #{
                coordinator := Coordinator,
                context := Context,
                lease := #{attempt := Attempt, lease := Lease}
            } = State,
            Pending = gen_server:send_request(Coordinator, {checkin, Context, Attempt, Lease}),
            New#{pending := Pending, mode => checkin};
        false ->
            release_request(New)
    end.

%% Return a reusable connection only after complete upload and response processing.
-spec release_request(state()) -> state().
release_request(#{mode := release} = State) ->
    State;
release_request(#{coordinator := Coordinator, context := Context, attempt := Attempt} = State) ->
    Message =
        case State of
            #{lease := #{lease := Lease, route := #{protocol := http2}}, stream := Stream} ->
                {release_stream, Context, Attempt, Lease, Stream};
            #{lease := #{connection := Gun}, stream := Stream} ->
                ok = gun:cancel(Gun, Stream),
                {cancel, Context, Attempt};
            _ ->
                {cancel, Context, Attempt}
        end,
    Pending = gen_server:send_request(Coordinator, Message),
    State#{pending => Pending, mode => release}.

%% Deliver the final result after stream and producer cleanup.
-spec report(state(), result()) -> no_return().
report(#{upload_worker := Worker, sse := _} = State, Result) ->
    Final =
        upload_cleanup(Worker, State, Result),
    report(maps:remove(upload_worker, State), Final);
report(#{sse := #{protocol := #{agents := #{boundary := true}}}} = State, Result) when
    not is_map_key(detached_cache, State)
->
    #{coordinator := Coordinator, coordinator_monitor := Monitor, request := #{ref := Ref}} = State,
    Budget = cleanup_remaining(State),
    Detached =
        try gen_server:call(Coordinator, {http_detach_cache, Ref}, Budget) of
            ok ->
                demonitor(Monitor, [flush]),
                {ok, monitor(process, openai_sup)};
            _ ->
                error
        catch
            exit:_ -> error
        end,
    case Detached of
        {ok, ApplicationMonitor} ->
            report(
                State#{detached_cache => true, cache_application_monitor => ApplicationMonitor},
                Result
            );
        error ->
            report(State#{detached_cache => false}, sse_error(cleanup_timeout))
    end;
report(#{sse := SSE, coordinator := Coordinator, request := #{ref := RequestRef}} = State, Result) ->
    ok =
        case maps:get(decoder, SSE) of
            undefined -> ok;
            Decoder -> openai_content:close(Decoder)
        end,
    case maps:get(close, SSE, false) of
        true ->
            ClosedResult =
                case Result of
                    {ok, _} -> ok;
                    _ -> Result
                end,
            lists:foreach(
                fun(From) ->
                    gen_server:reply(From, ClosedResult)
                end,
                maps:get(close_waiters, SSE)
            ),
            exit(normal);
        false ->
            Reply =
                case Result of
                    {ok, _} -> eos;
                    _ -> Result
                end,
            Consumed =
                case maps:get(waiter, SSE) of
                    undefined ->
                        false;
                    From ->
                        gen_server:reply(From, Reply),
                        true
                end,
            case maps:get(interrupted, State) of
                true -> exit(normal);
                false -> ok
            end,
            Coordinator ! {http_result_sent, RequestRef, self()},
            case
                is_process_alive(maps:get(owner, State)) andalso
                    (maps:get(detached_cache, State, false) orelse is_process_alive(Coordinator))
            of
                false -> exit(normal);
                true -> ok
            end,
            %% Keep only immutable final/protocol state after confirmed I/O cleanup.
            Done = maps:without(
                [lease, gun_monitor, pending, final, mode, cleanup_deadline], State
            ),
            loop(Done#{
                stage := stream_done,
                deadline := infinity,
                phase_deadline := infinity,
                sse := SSE#{
                    waiter := undefined,
                    done => Reply,
                    consumed => Consumed,
                    tail := <<>>,
                    parser := openai_sse:new(#{}),
                    decoder := undefined
                }
            })
    end;
report(State, Result) ->
    report_buffered(State, Result).

%% Complete a buffered request with the observed call metadata.
-spec report_buffered(state(), result()) -> no_return().
report_buffered(#{from := undefined}, _) ->
    exit(normal);
report_buffered(
    #{coordinator := Coordinator, request := #{ref := Ref}, from := From} = State, Result
) ->
    Final =
        case maps:find(upload_worker, State) of
            error ->
                Result;
            {ok, Worker} ->
                upload_cleanup(Worker, State, Result)
        end,
    Summary = summary(State, Final),
    observe(on_call_finished, Summary, State),
    http_reply(
        From,
        case Final of
            {ok, Http} -> {ok, Http#{call_summary => Summary}};
            _ -> Final
        end
    ),
    Coordinator ! {http_result_sent, Ref, self()},
    exit(normal).

%% Measure elapsed wait using the monotonic clock.
-spec waited(state()) -> integer().
waited(#{stage := backoff, wait_start := Start, waited_ms := Waited}) ->
    Waited + max(0, now_ms() - Start);
waited(State) ->
    maps:get(waited_ms, State).

%% Build an observer snapshot without payloads or credentials.
-spec observation(state()) ->
    #{
        call_id := reference(),
        status_code := integer() | null,
        request_id := binary() | null | undefined
    }.
observation(State) ->
    #{
        call_id => maps:get(ref, maps:get(request, State)),
        status_code => maps:get(status, State, null),
        request_id => header(<<"x-request-id">>, maps:get(headers, State, []))
    }.

%% Summarize request outcome, attempts and timing for the completion callback.
-spec summary(state(), result() | {ok, #{}}) ->
    #{
        outcome := success | cancelled | error,
        stop_reason := atom(),
        attempts_sent := non_neg_integer(),
        retries_sent := non_neg_integer(),
        total_wait := float(),
        elapsed := float(),
        atom() => term()
    }.
summary(State, Result) ->
    Sent = maps:get(attempts_sent, State),
    Outcome =
        case Result of
            {ok, #{status := StatusCode}} when StatusCode < 300 -> success;
            {error, #{kind := cancelled}} -> cancelled;
            _ -> error
        end,
    Reason =
        case Outcome of
            error ->
                case openai_retry:eligible(Result, erlang:system_time(millisecond)) of
                    false ->
                        non_retryable;
                    true ->
                        case maps:get(retries_taken, State) >= maps:get(max_retries, State, 0) of
                            true -> retries_exhausted;
                            false -> streaming_body
                        end
                end;
            _ ->
                Outcome
        end,
    Observed =
        case Result of
            {ok, #{status := Status, headers := Headers}} ->
                observation(State#{status => Status, headers => Headers});
            _ ->
                observation(State)
        end,
    Observed#{
        outcome => Outcome,
        stop_reason => maps:get(stop_reason, State, Reason),
        attempts_sent => Sent,
        retries_sent => max(0, Sent - 1),
        total_wait => waited(State) / 1000,
        elapsed => (now_ms() - maps:get(started, State)) / 1000
    }.

%% Observer exceptions are isolated. Cancellation still belongs to the HTTP driver.
-spec observe(on_retry | on_call_finished, #{call_id := reference(), atom() => term()}, state()) ->
    ok.
observe(Key, Event, State) ->
    Config = maps:get(original_config, State, #{}),
    case maps:get(Key, Config, null) of
        Callback when is_function(Callback, 1), not is_map_key(auth_io, Config) ->
            {CredentialPid, MonitorRef, CredentialRef} = openai_credentials:start(fun() ->
                Callback(Event),
                <<"observed">>
            end),
            #{owner_monitor := OM, coordinator_monitor := CM, coordinator := Client} = State,
            receive
                {'DOWN', MonitorRef, process, CredentialPid, _} ->
                    ok;
                {http_stop, _} = Stop ->
                    self() ! Stop,
                    stop_observer(CredentialPid, MonitorRef);
                {'DOWN', Monitor, process, _, _} = Down when Monitor =:= OM; Monitor =:= CM ->
                    self() ! Down,
                    stop_observer(CredentialPid, MonitorRef);
                {'EXIT', Client, _} = Exit ->
                    self() ! Exit,
                    stop_observer(CredentialPid, MonitorRef)
            after openai_timeout:remaining(maps:get(deadline, State)) ->
                stop_observer(CredentialPid, MonitorRef)
            end,
            receive
                {credential_result, CredentialPid, CredentialRef, _} -> ok
            after 0 -> ok
            end;
        _ ->
            ok
    end.

%% Stop an outstanding observer within the available budget.
-spec stop_observer(pid(), reference()) -> ok.
stop_observer(Pid, MonitorRef) ->
    exit(Pid, kill),
    receive
        {'DOWN', MonitorRef, process, Pid, _} -> ok
    end.

%% Close the source worker while preserving the original operation error.
-spec upload_cleanup({pid(), reference(), reference()}, state(), result() | {ok, #{}}) -> result().
upload_cleanup(Worker, State, Result) ->
    case {openai_upload:stop(Worker, cleanup_remaining(State)), Result} of
        {ok, _} -> Result;
        {{error, #{kind := upload_source_failed}}, {error, _}} -> Result;
        {Error, _} -> Error
    end.

%% Compute the time still available for resource teardown.
-spec cleanup_remaining(state()) -> integer().
cleanup_remaining(State) ->
    max(0, maps:get(cleanup_deadline, State, now_ms() + ?CLEANUP_MS) - now_ms()).

%% Find the requested response header without case-sensitive matching.
-spec header(binary(), headers()) -> binary() | null | undefined.
header(Name, Headers) ->
    case [HeaderValue || {Key, HeaderValue} <- Headers, string:lowercase(Key) =:= Name] of
        [Value | _] -> Value;
        [] -> undefined
    end.

%% Reject unsupported or malformed transport options.
-doc false.
-spec validate_options(map()) -> ok | {error, openai:error()}.
validate_options(Options) ->
    case valid_options(Options) of
        true -> ok;
        false -> error_result(invalid_argument)
    end.

%% Check request settings without starting network I/O.
-spec valid_options(map()) -> boolean().
valid_options(Options) when is_map(Options) ->
    keys(Options, [
        timeout,
        total_timeout_ms,
        timeout_ms,
        cacerts,
        follow_redirects,
        max_retries,
        stream,
        body_stream,
        body_limits,
        stream_limits
    ]) andalso
        is_boolean(maps:get(stream, Options, false)) andalso
        valid_stream_limits(maps:get(stream_limits, Options, #{})) andalso
        (maps:get(max_retries, Options, undefined) =:= undefined orelse
            openai_retry:valid(maps:get(max_retries, Options))) andalso
        valid_timeout(Options) andalso
        is_boolean(maps:get(follow_redirects, Options, true)) andalso
        valid_trust(maps:get(cacerts, Options, system));
valid_options(_) ->
    false.

%% Validate the configured bounds on streamed events.
-spec valid_stream_limits(undefined | null | openai_sse:limits()) -> boolean().
valid_stream_limits(undefined) ->
    true;
valid_stream_limits(Limits) when is_map(Limits) ->
    keys(Limits, [line_bytes, event_bytes, snapshot_bytes]) andalso
        lists:all(fun openai_timeout:valid_duration/1, maps:values(Limits));
valid_stream_limits(_) ->
    false.

%% Hand the event cursor to its owner once headers are accepted.
-spec sse_open(fin | nofin, state()) -> state().
sse_open(
    Fin,
    #{from := From, request := #{ref := RequestRef}, status := Status, headers := Headers} = State
) ->
    BodyTransport = maps:get(body_stream, maps:get(options, State), false),
    case
        openai_content:new(
            case BodyTransport of
                true -> [];
                false -> Headers
            end
        )
    of
        {error, _} = Error ->
            interrupt_result(Error, State);
        {ok, Decoder} ->
            ID = header(<<"x-request-id">>, Headers),
            Summary = summary(State, {ok, #{status => Status}}),
            observe(on_call_finished, Summary, State),
            Meta = #{
                status => Status, headers => Headers, request_id => ID, call_summary => Summary
            },
            Cursor = openai_stream:cursor(self(), RequestRef, Meta),
            maps:get(coordinator, State) ! {http_stream_opened, RequestRef, self()},
            Marker = header(
                <<"x-stainless-raw-response">>, maps:get(headers, maps:get(wire, State))
            ),
            Http = #{
                status => Status,
                headers => Headers,
                body => <<>>,
                trailers => [],
                stream_cursor => Cursor,
                call_summary => Summary
            },
            http_reply(
                From,
                {ok,
                    case Marker of
                        undefined -> Http;
                        _ -> Http#{raw_response => Marker}
                    end}
            ),
            Limits =
                case maps:get(stream_limits, maps:get(options, State), undefined) of
                    undefined -> #{};
                    Value -> Value
                end,
            Ready = State#{
                from := undefined,
                phase_deadline := infinity,
                sse => #{
                    body_transport => BodyTransport,
                    parser => openai_sse:new(Limits),
                    decoder => Decoder,
                    tail => <<>>,
                    ended => Fin =:= fin,
                    credit => Fin =/= fin,
                    waiter => undefined,
                    protocol => #{}
                }
            },
            case Fin of
                fin ->
                    finish({ok, #{}}, true, Ready#{
                        sse := (maps:get(sse, Ready))#{transport_end => true}
                    });
                nofin ->
                    Ready
            end
    end.

%% Serve a cursor operation under the active stream ownership contract.
-spec sse_call(term(), gen_server:from(), state()) -> state().
sse_call(close, From, #{sse := #{close := true, close_waiters := Waiters} = SSE} = State) ->
    State#{sse := SSE#{close_waiters := [From | Waiters]}};
sse_call(_, From, #{sse := #{close := true}} = State) ->
    %% A close waiter is not a competing reader. Do not mutate its cleanup
    %% acknowledgement or the retained protocol state while closing.
    gen_server:reply(From, sse_error(closed)),
    State;
sse_call(
    {next, agent_events},
    {Owner, _} = From,
    #{owner := Owner, sse := #{protocol := Protocol} = SSE} = State
) ->
    sse_call(next, From, State#{sse := SSE#{protocol := Protocol#{error_values => true}}});
sse_call(Action, {Caller, _} = From, #{sse := SSE, stage := Stage} = State) ->
    Owner = maps:get(owner, State),
    case {Action, Caller =:= Owner, maps:get(waiter, SSE)} of
        {metadata, _, _} ->
            Headers = maps:get(headers, State),
            gen_server:reply(From, #{
                status => maps:get(status, State),
                headers => Headers,
                request_id => header(<<"x-request-id">>, Headers)
            }),
            State;
        {close, _, _} when Stage =:= stream_done ->
            case maps:get(cleaned, SSE, false) of
                true ->
                    gen_server:reply(From, ok),
                    exit(normal);
                false ->
                    finish({ok, #{}}, false, State#{
                        sse := SSE#{
                            waiter := undefined, close => true, close_waiters => [From]
                        }
                    })
            end;
        {close, _, Waiter} ->
            case Waiter of
                undefined -> ok;
                _ -> gen_server:reply(Waiter, error_result(closed))
            end,
            finish({ok, #{}}, false, State#{
                sse := SSE#{
                    waiter := undefined, close => true, close_waiters => [From]
                }
            });
        {_, false, _} ->
            gen_server:reply(From, sse_error(not_owner)),
            State;
        {next, true, _} when Stage =:= stream_done ->
            Reply =
                case maps:get(consumed, SSE) of
                    true -> eos;
                    false -> maps:get(done, SSE)
                end,
            gen_server:reply(From, Reply),
            State#{sse := SSE#{consumed := true}};
        {next, true, undefined} when Stage =:= finishing ->
            State#{sse := SSE#{waiter := From}};
        {next, true, undefined} ->
            sse_progress(State#{sse := SSE#{waiter := From}});
        {next, true, _} ->
            gen_server:reply(From, sse_error(concurrent_read)),
            State;
        {{fail, _}, true, undefined} when Stage =:= stream_done ->
            gen_server:reply(From, ok),
            State#{sse := SSE#{consumed := true}};
        {finish_io, true, undefined} when Stage =:= stream_done ->
            gen_server:reply(From, ok),
            State;
        {finish_io, true, undefined} ->
            finish({ok, #{}}, false, State#{sse := SSE#{waiter := From}});
        {{fail, _}, true, undefined} when Stage =:= finishing ->
            State#{sse := SSE#{waiter := From}};
        {{fail, Error}, true, undefined} ->
            finish(Error, false, State#{sse := SSE#{waiter := From}});
        {state, true, _} ->
            gen_server:reply(From, {ok, maps:get(protocol, SSE)}),
            State;
        {{state, Protocol}, true, _} when is_map(Protocol) ->
            gen_server:reply(From, ok),
            State#{sse := SSE#{protocol := Protocol}};
        _ ->
            gen_server:reply(From, sse_error(invalid_argument)),
            State
    end.

%% Deliver buffered events or request more transport credit.
-spec sse_progress(state()) -> state().
sse_progress(#{sse := #{waiter := undefined}} = State) ->
    State#{phase_deadline := infinity};
sse_progress(
    #{sse := #{body_transport := true, decoder := Decoder, waiter := Waiter} = SSE} = State
) ->
    case openai_content:next(Decoder) of
        {data, Bytes, NewDecoder} ->
            gen_server:reply(Waiter, {ok, Bytes}),
            State#{
                phase_deadline := infinity, sse := SSE#{decoder := NewDecoder, waiter := undefined}
            };
        {more, NewDecoder} ->
            New = State#{sse := SSE#{decoder := NewDecoder}},
            case {maps:get(ended, SSE), maps:get(credit, SSE)} of
                {true, _} ->
                    finish({ok, #{}}, true, New);
                {false, true} ->
                    phase(read, now_ms(), New);
                {false, false} ->
                    ok = gun:update_flow(
                        maps:get(connection, maps:get(lease, State)), maps:get(stream, State), 1
                    ),
                    phase(read, now_ms(), New#{sse := (maps:get(sse, New))#{credit := true}})
            end;
        Error ->
            interrupt_result(Error, State)
    end;
sse_progress(#{sse := #{tail := Tail, parser := Parser} = SSE} = State) ->
    case openai_sse:next(Tail, Parser) of
        {error, _} = Error ->
            interrupt_result(Error, State);
        {event, #{data := <<"[DONE]", _/binary>>}, _, _} ->
            finish({ok, #{}}, false, State);
        {event, #{data := Data, event := Name}, Rest, NewParser} ->
            try json:decode(Data) of
                Event ->
                    LegacyError =
                        not maps:get(error_values, maps:get(protocol, SSE), false) andalso
                            is_map(Event) andalso truthy(maps:get(<<"error">>, Event, null)),
                    case LegacyError of
                        true ->
                            {error, Error} = sse_error(api_error),
                            interrupt_result(
                                {error, Error#{body => maps:get(<<"error">>, Event)}}, State
                            );
                        false ->
                            gen_server:reply(maps:get(waiter, SSE), {ok, Event}),
                            State#{
                                phase_deadline := infinity,
                                sse := SSE#{
                                    tail := Rest,
                                    parser := NewParser,
                                    waiter := undefined,
                                    protocol := (maps:get(protocol, SSE))#{sse_event => Name}
                                }
                            }
                    end
            catch
                _:_ -> interrupt_result(sse_error(invalid_response), State)
            end;
        {more, NewParser} ->
            sse_decode(State#{sse := SSE#{tail := <<>>, parser := NewParser}})
    end.

%% Decode available event bytes incrementally.
-spec sse_decode(state()) -> state().
sse_decode(#{sse := #{decoder := Decoder} = SSE} = State) ->
    case openai_content:next(Decoder) of
        {error, _} = Error ->
            interrupt_result(Error, State);
        {data, Bytes, NewDecoder} ->
            sse_progress(State#{sse := SSE#{decoder := NewDecoder, tail := Bytes}});
        {more, NewDecoder} ->
            UpdatedState = State#{sse := SSE#{decoder := NewDecoder}},
            case {maps:get(ended, SSE), maps:get(credit, SSE)} of
                {true, _} ->
                    case openai_sse:finish(maps:get(parser, SSE)) of
                        ok -> finish({ok, #{}}, true, UpdatedState);
                        Error -> interrupt_result(Error, UpdatedState)
                    end;
                {false, false} ->
                    #{connection := Gun} = maps:get(lease, State),
                    ok = gun:update_flow(Gun, maps:get(stream, State), 1),
                    phase(read, now_ms(), UpdatedState#{
                        sse := (maps:get(sse, UpdatedState))#{credit := true}
                    });
                _ ->
                    phase(read, now_ms(), UpdatedState)
            end
    end.

%% Propagate a terminal event-stream failure to the waiting reader.
-spec sse_error(Kind) -> {error, #{kind := Kind, message := <<_:184>>}} when
    Kind ::
        api_error
        | cleanup_timeout
        | closed
        | concurrent_read
        | invalid_argument
        | invalid_response
        | not_owner.
sse_error(Kind) ->
    {error, #{kind => Kind, message => <<"Stream operation failed">>}}.

%% Recognize enabled control values in request metadata.
-spec truthy(openai_request:json_value() | undefined) -> boolean().
truthy(Value) when
    Value =:= null; Value =:= false; Value =:= <<>>; Value =:= []; Value == 0; Value =:= #{}
->
    false;
truthy(_) ->
    true.

%% Restrict option maps to known keys.
-spec keys(map(), [
    body_limits
    | body_stream
    | cacerts
    | event_bytes
    | follow_redirects
    | line_bytes
    | max_retries
    | snapshot_bytes
    | stream
    | stream_limits
    | timeout
    | timeout_ms
    | total_timeout_ms,
    ...
]) -> boolean().
keys(Map, Allowed) ->
    lists:all(
        fun(Key) ->
            lists:member(Key, Allowed)
        end,
        maps:keys(Map)
    ).

%% Accept only supported timeout values and disabled limits.
-spec valid_timeout(options()) -> boolean().
valid_timeout(Options) ->
    not (maps:is_key(timeout_ms, Options) andalso maps:is_key(total_timeout_ms, Options)) andalso
        lists:all(
            fun({Key, Value}) ->
                Value =:= undefined orelse
                    case Key of
                        timeout -> openai_timeout:valid(Value);
                        _ -> openai_timeout:valid_duration(Value)
                    end
            end,
            maps:to_list(maps:with([timeout, total_timeout_ms, timeout_ms], Options))
        ).

%% Report the phase that exhausted its budget.
-spec timeout_result(atom()) -> {error, openai:error()}.
timeout_result(Phase) ->
    {error, Error} = error_result(timeout),
    {error, Error#{phase => Phase}}.

%% Check the trust settings before transport setup.
-spec valid_trust(openai_client:trust()) -> boolean().
valid_trust(system) ->
    true;
valid_trust(CAs) when is_list(CAs) ->
    lists:all(fun is_binary/1, CAs);
valid_trust(_) ->
    false.

%% Convert an internal failure kind to a safe HTTP error.
-spec error_result(atom()) -> {error, openai:error()}.
error_result(Kind) ->
    Message =
        case Kind of
            invalid_argument -> <<"Invalid buffered HTTP request or options">>;
            hook_failed -> <<"HTTP observation callback failed">>;
            missing_credentials -> <<"Could not resolve HTTP authentication">>;
            unsupported_option -> <<"Unsupported authentication or transport mode">>;
            credential_provider_failed -> <<"Credential provider failed">>;
            timeout -> <<"HTTP timeout expired">>;
            cancelled -> <<"HTTP request cancelled">>;
            closed -> <<"Client context closed">>;
            body_too_large -> <<"HTTP response exceeds the internal body limit">>;
            invalid_response -> <<"Unsupported HTTP response">>;
            too_many_redirects -> <<"Exceeded maximum redirects">>;
            invalid_redirect -> <<"Invalid HTTPS redirect">>;
            cleanup_timeout -> <<"HTTP cleanup was not confirmed within its budget">>;
            internal_error -> <<"Unexpected HTTP driver failure">>;
            connection_error -> <<"HTTP connection failed">>;
            upload_source_failed -> <<"Upload source operation failed">>;
            body_not_replayable -> <<"Request body cannot be replayed">>
        end,
    {error, #{kind => Kind, message => Message}}.

%% Preserve a safe transport cause category, never arbitrary peer data or state.
-spec connection_error(term()) -> {error, openai:error()}.
connection_error({shutdown, {adapter_failure, Class, Frames}}) ->
    {error, #{
        kind => internal_error,
        message => <<"HTTP adapter internal failure">>,
        cause => #{class => Class, stack => Frames}
    }};
connection_error(Reason) ->
    {error, Error} = error_result(connection_error),
    {error, Error#{cause => #{tag => cause_tag(Reason), stack => []}}}.

%% Reduce a transport exception to a non-sensitive diagnostic tag.
-spec cause_tag(term()) ->
    connection_closed | connection_refused | dns_error | tls_error | unexpected_exit.
cause_tag({shutdown, Reason}) ->
    cause_tag(Reason);
cause_tag({closed, _}) ->
    connection_closed;
cause_tag(closed) ->
    connection_closed;
cause_tag(normal) ->
    connection_closed;
cause_tag(econnrefused) ->
    connection_refused;
cause_tag(nxdomain) ->
    dns_error;
cause_tag({tls_alert, _}) ->
    tls_error;
cause_tag(_) ->
    unexpected_exit.
