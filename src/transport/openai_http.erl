%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_http).
-moduledoc """
Internal buffered HTTPS transport. HTTP statuses, including 401, are results;
resource-level status classification and response models belong to resource APIs.
One driver owns one operation while a connection worker remains the Gun owner.
""".
-export([request/3, cancel/2, init/7]).
-export_type([request/0, response/0, options/0, result/0, headers/0]).

-define(MAX_BODY_BYTES, 1048576).
-define(CLEANUP_MS, 2000).
-define(DEFAULT_TIMEOUT_MS, 5000).

-type headers() :: [{binary(), binary()}].
-type method() :: get | head | post | put | patch | delete | options.
-type request() :: #{
    ref := reference(),
    method := method(),
    path := binary(),
    query => [{binary(), binary()}],
    headers => headers(),
    body => binary()
}.
-type response() :: #{
    status := 200..599,
    headers := headers(),
    body := binary(),
    trailers := headers(),
    request_id => binary()
}.
-type options() :: #{timeout_ms => pos_integer(), cacerts => openai_client:trust()}.
-type result() :: {ok, response()} | {error, openai:error()}.
-type state() :: #{
    coordinator := pid(),
    context := reference(),
    from := gen_server:from() | undefined,
    owner := pid(),
    overrides := openai_client:options(),
    owner_monitor := reference(),
    coordinator_monitor := reference(),
    request := request(),
    config => openai_client:config(),
    deadline := integer(),
    attempt := reference(),
    pending => gen_server:request_id(),
    options := options(),
    stage := waiting | registering | acquiring | reading | finishing,
    lease => openai_client:lease(),
    gun_monitor => reference(),
    stream => gun:stream_ref(),
    status => 200..599,
    headers => headers(),
    chunks := [binary()],
    bytes := non_neg_integer(),
    final => result(),
    cleanup_deadline => integer(),
    mode => checkin | release
}.

-doc """
Perform one operation under a single deadline, followed by bounded cleanup.
Caller supplies a fresh ref before calling; another process may cancel it once
registered. No unsolicited result messages are sent to the caller.
""".
-spec request(openai:client(), request(), options()) -> result().
request(Client, Request, Options) ->
    Started = now_ms(),
    case valid(Request, Options) of
        true ->
            Deadline = Started + maps:get(timeout_ms, Options, ?DEFAULT_TIMEOUT_MS),
            Wait = erlang:max(1, Deadline - now_ms()) + ?CLEANUP_MS,
            execute(Client, Request, Options, Deadline, Wait);
        false ->
            error_result(invalid_argument)
    end.

-doc "Cancel a registered request and wait for cleanup; unknown/completed refs return an error.".
-spec cancel(openai:client(), reference()) -> ok | {error, openai:error()}.
cancel(Client, Ref) when is_reference(Ref) -> openai_client:http_cancel(Client, Ref, ?CLEANUP_MS);
cancel(_, _) -> error_result(invalid_argument).

execute(Client, Request, Options, Deadline, Wait) ->
    case openai_client:http_target(Client) of
        {ok, Coordinator, Context, Overrides} ->
            case
                proc_lib:start(
                    ?MODULE,
                    init,
                    [Coordinator, Context, Overrides, Request, Options, Deadline, self()],
                    1000
                )
            of
                {ok, Pid} ->
                    case Deadline - now_ms() of
                        Remaining when Remaining > 0 ->
                            Budget = erlang:min(Wait, Remaining + ?CLEANUP_MS),
                            try
                                gen_server:call(Pid, execute, Budget)
                            catch
                                exit:Reason -> execute_error(Reason, Deadline)
                            end;
                        _ ->
                            error_result(timeout)
                    end;
                {error, _} ->
                    error_result(internal_error)
            end;
        Error ->
            Error
    end.

execute_error({timeout, {gen_server, call, _}}, _) ->
    error_result(timeout);
execute_error({noproc, {gen_server, call, _}}, Deadline) ->
    closed_or_timeout(Deadline);
execute_error({normal, {gen_server, call, _}}, Deadline) ->
    closed_or_timeout(Deadline);
execute_error({{shutdown, http_driver_failed}, {gen_server, call, _}}, _) ->
    error_result(internal_error);
execute_error({shutdown, {gen_server, call, _}}, _) ->
    error_result(closed);
execute_error({{shutdown, _}, {gen_server, call, _}}, _) ->
    error_result(closed);
execute_error(_, _) ->
    error_result(connection_error).

closed_or_timeout(Deadline) ->
    case Deadline > now_ms() of
        true -> error_result(closed);
        false -> error_result(timeout)
    end.

-doc false.
-spec init(
    pid(),
    reference(),
    openai_client:options(),
    request(),
    options(),
    integer(),
    pid()
) -> no_return().
init(Coordinator, Context, Overrides, Request, Options, Deadline, Owner) ->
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
        deadline => Deadline,
        attempt => Attempt,
        stage => waiting,
        chunks => [],
        bytes => 0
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

now_ms() -> erlang:monotonic_time(millisecond).

-spec loop(state()) -> no_return().
loop(#{stage := Stage, deadline := Deadline} = State) ->
    Limit =
        case Stage of
            finishing -> maps:get(cleanup_deadline, State);
            _ -> Deadline
        end,
    Remaining = Limit - now_ms(),
    case Remaining =< 0 of
        true when Stage =:= finishing -> report(State, error_result(cleanup_timeout));
        true when Stage =:= waiting -> exit(normal);
        true ->
            loop(interrupt(timeout, State));
        false ->
            receive
                Message -> loop(consume(Message, State))
            after Remaining -> loop(State)
            end
    end.

consume(Message, #{stage := finishing} = State) ->
    dispatch(Message, State);
consume(Message, #{deadline := Deadline} = State) ->
    case Deadline > now_ms() of
        true -> dispatch(Message, State);
        false -> interrupt(timeout, State)
    end.

dispatch(
    {'$gen_call', {Owner, _} = From, execute},
    #{
        owner := Owner,
        stage := waiting,
        coordinator := Coordinator,
        context := Context,
        overrides := Overrides,
        request := #{ref := Ref},
        deadline := Deadline
    } = State
) ->
    Pending = gen_server:send_request(
        Coordinator,
        {http_register, Context, Overrides, Ref, Deadline}
    ),
    State#{from := From, pending => Pending, stage := registering};
dispatch({http_stop, Kind}, State) ->
    interrupt(Kind, State);
dispatch({'DOWN', M, process, _, _}, #{owner_monitor := M} = State) ->
    interrupt(cancelled, State);
dispatch({'DOWN', M, process, _, _}, #{coordinator_monitor := M} = State) ->
    interrupt(closed, State);
dispatch({'EXIT', Pid, _}, #{coordinator := Pid} = State) ->
    interrupt(closed, State);
dispatch({'DOWN', M, process, _, Reason}, #{gun_monitor := M, stage := reading} = State) ->
    interrupt_result(connection_error(Reason), State);
dispatch(Message, #{stage := registering, pending := Pending} = State) ->
    case gen_server:check_response(Message, Pending) of
        {reply, {ok, Config}} -> acquire(Config, State);
        {reply, {error, _} = Error} -> finish(Error, false, State);
        {error, _} -> finish(error_result(closed), false, State);
        no_reply -> State
    end;
dispatch(Message, #{stage := acquiring, pending := Pending} = State) ->
    case gen_server:check_response(Message, Pending) of
        {reply, {ok, Lease}} -> send_request(Lease, State);
        {reply, {error, _} = Error} -> finish(Error, false, State);
        {error, _} -> finish(error_result(closed), false, State);
        no_reply -> State
    end;
dispatch(Message, #{stage := reading} = State) ->
    response_message(Message, State);
dispatch(Message, #{stage := finishing, pending := Pending, mode := Mode} = State) ->
    case gen_server:check_response(Message, Pending) of
        {reply, ok} -> report(State, maps:get(final, State));
        {reply, _} when Mode =:= checkin -> release_request(State);
        {error, _} when Mode =:= checkin -> release_request(State);
        {reply, _} -> report(State, maps:get(final, State));
        {error, _} -> report(State, maps:get(final, State));
        no_reply -> State
    end;
dispatch(_, State) ->
    State.

acquire(
    Config,
    #{
        coordinator := Coordinator,
        context := Context,
        attempt := Attempt,
        deadline := Deadline,
        options := Options
    } = State
) ->
    Pending = gen_server:send_request(
        Coordinator,
        {checkout, Context, maps:get(base_url, Config), Attempt,
            erlang:max(1, erlang:min(30000, Deadline - now_ms())),
            maps:get(cacerts, Options, system)}
    ),
    State#{config => Config, pending := Pending, stage := acquiring}.

send_request(Lease, #{config := Config, request := Request, deadline := Deadline} = State) ->
    Gun = maps:get(connection, Lease),
    New = State#{lease => Lease, gun_monitor => monitor(process, Gun)},
    case Deadline > now_ms() of
        false ->
            interrupt(timeout, New);
        true ->
            Headers = request_headers(maps:get(api_key, Config), maps:get(headers, Request, [])),
            Method = string:uppercase(atom_to_binary(maps:get(method, Request))),
            Target = target(maps:get(base_url, Config), Request),
            case Deadline > now_ms() of
                false ->
                    interrupt(timeout, New);
                true ->
                    Stream = gun:request(
                        Gun,
                        Method,
                        Target,
                        Headers,
                        maps:get(body, Request, <<>>),
                        #{reply_to => self(), flow => 1}
                    ),
                    New#{stage := reading, stream => Stream}
            end
    end.

response_message(
    {gun_response, Gun, Stream, Fin, Status, Headers},
    #{lease := #{connection := Gun}, stream := Stream} = State
) when
    Status >= 200, Status =< 599
->
    New = State#{status => Status, headers => Headers},
    case Fin of
        fin -> response_complete([], New);
        nofin -> New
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
    case Size > ?MAX_BODY_BYTES of
        true ->
            interrupt(body_too_large, State);
        false ->
            New = State#{bytes := Size, chunks := [Data | Chunks]},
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
    #{lease := #{connection := Gun}, stream := Stream, status := _} = State
) ->
    response_complete(Headers, State);
response_message(
    {gun_error, Gun, Stream, Reason},
    #{lease := #{connection := Gun}, stream := Stream} = State
) ->
    interrupt_result(connection_error(Reason), State);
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

response_complete(Trailers, #{status := Status, headers := Headers, chunks := Chunks} = State) ->
    Response = #{
        status => Status,
        headers => Headers,
        trailers => Trailers,
        body => iolist_to_binary(lists:reverse(Chunks))
    },
    WithId =
        case header(<<"x-request-id">>, Headers) of
            undefined -> Response;
            Id -> Response#{request_id => Id}
        end,
    Connection = header(<<"connection">>, Headers),
    Reusable =
        Connection =:= undefined orelse
            not lists:member(<<"close">>, [
                string:trim(string:lowercase(T))
             || T <- binary:split(Connection, <<",">>, [global])
            ]),
    finish({ok, WithId}, Reusable, State).

interrupt(Kind, State) -> interrupt_result(error_result(Kind), State).

interrupt_result(_Error, #{stage := finishing, final := {error, _}} = State) ->
    case maps:get(mode, State) of
        checkin -> release_request(State);
        release -> State
    end;
interrupt_result(Error, #{stage := finishing} = State) ->
    release_request(State#{final := Error});
interrupt_result(Error, State) ->
    finish(Error, false, State).

finish(Result, Reusable, State) ->
    New = State#{stage := finishing, final => Result, cleanup_deadline => now_ms() + ?CLEANUP_MS},
    case Reusable of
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

release_request(#{mode := release} = State) ->
    State;
release_request(#{coordinator := Coordinator, context := Context, attempt := Attempt} = State) ->
    case State of
        #{lease := #{connection := Gun}, stream := Stream} -> ok = gun:cancel(Gun, Stream);
        _ -> ok
    end,
    Pending = gen_server:send_request(Coordinator, {cancel, Context, Attempt}),
    State#{pending => Pending, mode => release}.

-spec report(state(), result()) -> no_return().
report(#{from := undefined}, _) ->
    exit(normal);
report(#{coordinator := Coordinator, request := #{ref := Ref}, from := From}, Result) ->
    gen_server:reply(From, Result),
    Coordinator ! {http_result_sent, Ref, self()},
    exit(normal).

request_headers(Key, Headers) ->
    Accept =
        case header(<<"accept">>, Headers) of
            undefined -> [{<<"accept">>, <<"application/json">>}];
            _ -> []
        end,
    [{<<"authorization">>, <<"Bearer ", Key/binary>>} | Accept ++ Headers].

header(Name, Headers) ->
    case [V || {K, V} <- Headers, string:lowercase(K) =:= Name] of
        [Value | _] -> Value;
        [] -> undefined
    end.

target(Base, Request) ->
    Path = maps:get(path, uri_string:parse(Base), <<>>),
    Relative = string:trim(maps:get(path, Request), leading, "/"),
    Joined = <<(string:trim(Path, trailing, "/"))/binary, "/", Relative/binary>>,
    Encoded = uri_string:quote(Joined, "/:@!$&'()*+,;=-._~%"),
    case maps:get(query, Request, []) of
        [] -> Encoded;
        Query -> <<Encoded/binary, "?", (uri_string:compose_query(Query))/binary>>
    end.

valid(#{ref := Ref, method := Method, path := Path} = Request, Options) when
    is_reference(Ref), is_binary(Path), is_map(Options)
->
    lists:member(Method, [get, head, post, put, patch, delete, options]) andalso
        keys(Request, [ref, method, path, query, headers, body]) andalso
        keys(Options, [timeout_ms, cacerts]) andalso valid_timeout(Options) andalso
        valid_trust(maps:get(cacerts, Options, system)) andalso valid_path(Path) andalso
        query_pairs(maps:get(query, Request, [])) andalso
        valid_headers(maps:get(headers, Request, [])) andalso
        is_binary(maps:get(body, Request, <<>>));
valid(_, _) ->
    false.

keys(Map, Allowed) -> lists:all(fun(K) -> lists:member(K, Allowed) end, maps:keys(Map)).
valid_timeout(Options) ->
    Timeout = maps:get(timeout_ms, Options, ?DEFAULT_TIMEOUT_MS),
    is_integer(Timeout) andalso Timeout > 0 andalso Timeout =< 16#ffffffff - ?CLEANUP_MS.
valid_trust(system) -> true;
valid_trust(CAs) when is_list(CAs) -> lists:all(fun is_binary/1, CAs);
valid_trust(_) -> false.
valid_path(Path) ->
    unicode:characters_to_binary(Path, utf8, utf8) =:= Path andalso
        binary:match(Path, [<<"://">>, <<"?">>, <<"#">>, <<"\\">>, <<0>>, <<"\r">>, <<"\n">>]) =:=
            nomatch andalso not has_prefix(Path, <<"//">>).
has_prefix(<<"//", _/binary>>, <<"//">>) -> true;
has_prefix(_, _) -> false.
pairs(Pairs) when is_list(Pairs) ->
    lists:all(
        fun
            ({K, V}) -> is_binary(K) andalso is_binary(V);
            (_) -> false
        end,
        Pairs
    );
pairs(_) ->
    false.
query_pairs(Query) ->
    pairs(Query) andalso
        lists:all(
            fun({K, V}) ->
                unicode:characters_to_binary(K, utf8, utf8) =:= K andalso
                    unicode:characters_to_binary(V, utf8, utf8) =:= V
            end,
            Query
        ).
valid_headers(Headers) ->
    pairs(Headers) andalso
        lists:all(
            fun({K, V}) ->
                byte_size(K) > 0 andalso lists:all(fun token/1, binary_to_list(K)) andalso
                    binary:match(V, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch andalso
                    not lists:member(string:lowercase(K), [
                        <<"authorization">>,
                        <<"host">>,
                        <<"content-length">>,
                        <<"transfer-encoding">>,
                        <<"connection">>
                    ])
            end,
            Headers
        ).
token(C) when C >= $a, C =< $z; C >= $A, C =< $Z; C >= $0, C =< $9 -> true;
token(C) -> lists:member(C, "!#$%&'*+-.^_`|~").

error_result(Kind) ->
    Message =
        case Kind of
            invalid_argument -> <<"Invalid buffered HTTP request or options">>;
            timeout -> <<"HTTP operation deadline expired">>;
            cancelled -> <<"HTTP request cancelled">>;
            closed -> <<"Client context closed">>;
            body_too_large -> <<"HTTP response exceeds the internal body limit">>;
            invalid_response -> <<"Unsupported HTTP response">>;
            cleanup_timeout -> <<"HTTP cleanup was not confirmed within its budget">>;
            internal_error -> <<"Unexpected HTTP driver failure">>;
            connection_error -> <<"HTTP connection failed">>
        end,
    {error, #{kind => Kind, message => Message}}.

%% Preserve a safe transport cause category, never arbitrary peer data or state.
connection_error(Reason) ->
    {error, Error} = error_result(connection_error),
    {error, Error#{cause => #{tag => cause_tag(Reason), stack => []}}}.
cause_tag({shutdown, Reason}) -> cause_tag(Reason);
cause_tag({closed, _}) -> connection_closed;
cause_tag(closed) -> connection_closed;
cause_tag(normal) -> connection_closed;
cause_tag(econnrefused) -> connection_refused;
cause_tag(nxdomain) -> dns_error;
cause_tag({tls_alert, _}) -> tls_error;
cause_tag(_) -> unexpected_exit.
