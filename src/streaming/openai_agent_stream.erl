%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_agent_stream).

-moduledoc "Agents consumption, explicit tool callbacks and immutable final results on the existing Stream cursor. No polling, backend cancellation or remote rollback.".

-export([open/4, create/4, bind/2, next/1, with_result_collection/1, get_final_result/1, parse/2]).

-export_type([params/0, runtime/0, result/0, partial_result/0, handler/0]).

-doc "Explicit application handler for a session tool call.".
-type handler() :: fun(
    (#{binary() => openai_request:json_value()}) -> binary() | map() | list() | null
).
-doc "Initial session input and tool execution settings.".
-type params() :: #{
    input := binary() | [map()],
    text_format => openai_parsing:descriptor() | null,
    tool_handlers => #{binary() => handler()} | null,
    on_tool_error => fun((map()) -> term()) | null,
    idempotency_key => binary()
}.
-doc "Session tool handlers and settings retained for event processing.".
-type runtime() :: #{
    client := openai:client(),
    session_id := binary() | undefined,
    handlers := #{binary() => handler()},
    observer := undefined | fun((map()) -> term()),
    format := undefined | openai_parsing:descriptor(),
    options := openai_request:resource_options(),
    high_level := boolean()
}.
-doc "Collected turn data after terminal event processing.".
-type result() :: #{
    turn := map(),
    messages := [map()],
    output_text := binary(),
    parsed := [{[binary() | non_neg_integer()], openai_partial_json:value()}]
}.
-doc "Data collected before the turn or its tool processing failed.".
-type partial_result() :: #{
    turn := map() | null,
    messages := [map()],
    output_text := binary() | null,
    parsed := [{[binary() | non_neg_integer()], openai_partial_json:value()}]
}.
-type failure() :: {error, openai:error()}.
-type state() :: #{
    runtime := runtime(),
    started := boolean(),
    collect := boolean(),
    turn := undefined | map(),
    messages := map(),
    required_actions := [map()],
    boundary := boolean(),
    pending := undefined | map(),
    handled := map(),
    recent := [binary()],
    failed := boolean(),
    ended := boolean(),
    observation_error => openai:error(),
    result => result()
}.

%% Open a session event stream with the selected workflow options.
-doc false.
-spec open(openai:client(), binary(), params(), openai_request:resource_options()) ->
    {ok, openai_stream:stream()} | failure().
open(Client, SessionID, Params, Options) ->
    Prepared =
        try
            true = is_binary(SessionID) andalso byte_size(SessionID) > 0,
            false = maps:is_key(response_mode, Options),
            true = lists:all(
                fun(Key) ->
                    lists:member(Key, [
                        input, text_format, tool_handlers, on_tool_error, idempotency_key
                    ])
                end,
                maps:keys(Params)
            ),
            #{input := Input} = Params,
            Messages =
                case Input of
                    Text when is_binary(Text), byte_size(Text) > 0 ->
                        [
                            #{
                                <<"role">> => <<"user">>,
                                <<"content">> => [
                                    #{<<"type">> => <<"input_text">>, <<"text">> => Text}
                                ]
                            }
                        ];
                    Items when is_list(Items), Items =/= [] -> Items
                end,
            Runtime = runtime(Client, SessionID, Params, request_options(Options)),
            DefaultKey =
                case maps:get(idempotency_key, Params, omit) of
                    omit -> key();
                    undefined -> key();
                    SuppliedKey when is_binary(SuppliedKey) -> SuppliedKey
                end,
            {ok, MergedHeaders} = openai_request:merge_headers([
                [{<<"Idempotency-Key">>, DefaultKey}], headers(Options)
            ]),
            Key = proplists:get_value(<<"idempotency-key">>, MergedHeaders, omit),
            {ok, Runtime#{high_level := true}, #{
                events => [
                    #{<<"type">> => <<"agent.session.input.message">>, <<"input">> => Messages}
                ],
                idempotency_key => Key
            }}
        catch
            _:_ -> failure(invalid_argument)
        end,
    case Prepared of
        {ok, Context, Event} ->
            case
                openai_beta_agents_sessions:retrieve(
                    Client, SessionID, maps:remove(stream_limits, maps:get(options, Context))
                )
            of
                {ok, Session} ->
                    case openai_response:to_map(Session) of
                        #{<<"status">> := <<"idle">>} -> subscribe(Context, Event);
                        _ -> failure(session_not_idle)
                    end;
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

%% Subscribe to session events using the supplied client and settings.
-spec subscribe(runtime(), map()) -> {ok, openai_stream:stream()} | failure().
subscribe(#{client := Client, session_id := SessionID, options := Options} = Runtime, Event) ->
    case openai_beta_agents_sessions_events:stream(Client, SessionID, #{}, Options) of
        {ok, Stream} ->
            %% Preserve an omit tombstone against Client defaults on input only.
            case
                openai_beta_agents_sessions_events:create(
                    Client,
                    SessionID,
                    Event,
                    (maps:remove(stream_limits, Options))#{
                        extra_headers => headers(Options) ++
                            [
                                {<<"Idempotency-Key">>, maps:get(idempotency_key, Event)}
                            ]
                    }
                )
            of
                {ok, null} ->
                    {ok, bind(Stream, Runtime)};
                Error ->
                    case openai_stream:close(Stream) of
                        ok -> Error;
                        Cleanup -> Cleanup
                    end
            end;
        Error ->
            Error
    end.

%% Prepare tool handlers, submission policy and result collection state.
-spec runtime(openai:client(), binary() | undefined, map(), openai_request:resource_options()) ->
    runtime().
runtime(Client, SessionID, Params, Options) ->
    Handlers =
        case maps:get(tool_handlers, Params, null) of
            null -> #{};
            HandlerMap -> HandlerMap
        end,
    true =
        is_map(Handlers) andalso
            lists:all(
                fun({Name, Callback}) ->
                    is_binary(Name) andalso is_function(Callback, 1)
                end,
                maps:to_list(Handlers)
            ),
    Format =
        case maps:get(text_format, Params, null) of
            null -> undefined;
            Descriptor -> Descriptor
        end,
    case Format of
        undefined ->
            ok;
        #{schema := Schema, parse := Validator} when is_map(Schema), is_function(Validator, 1) ->
            true = openai_parsing:validate_json_value(Schema),
            _ = iolist_size(json:encode(Schema)),
            ok
    end,
    Observer =
        case maps:get(on_tool_error, Params, null) of
            null -> undefined;
            ObserverFun -> ObserverFun
        end,
    true = Observer =:= undefined orelse is_function(Observer, 1),
    #{
        client => Client,
        session_id => SessionID,
        handlers => Handlers,
        observer => Observer,
        format => Format,
        options => Options,
        high_level => false
    }.

%% Construct headers for the initial session request.
-spec headers(openai_request:resource_options()) -> openai_request:headers().
headers(Options) ->
    case maps:get(extra_headers, Options, null) of
        null -> [];
        undefined -> [];
        Values -> Values
    end.

%% Filter workflow settings out of the HTTP request options.
-spec request_options(openai_request:resource_options()) -> openai_request:resource_options().
request_options(Options) ->
    Options#{extra_headers => internal_headers(Options)}.

%% A tombstone also masks Client defaults without changing the outer creation
%% response mode. Tool-result idempotency is supplied separately for each call.
-spec internal_headers(openai_request:resource_options()) ->
    nonempty_list({binary(), binary() | omit | undefined}).
internal_headers(Options) ->
    ParsedOptions = openai_request:without_raw_header(Options),
    [
        {Header, Value}
     || {Header, Value} <- headers(ParsedOptions),
        string:lowercase(Header) =/= <<"idempotency-key">>
    ].

%% Submit initial input and create the stream for the session.
-doc false.
-spec create(
    openai:client(), openai_request:resource_endpoint(), map(), openai_request:resource_options()
) -> openai:result().
create(Client, Endpoint, Params, Options) ->
    Prepared =
        try
            Keys = [text_format | maps:get(keys, Endpoint) -- [output_type]],
            {ok, Named} = openai_request:resource_params(Params, Keys),
            Canonical = maps:from_list([
                {Key, maps:get(atom_to_binary(Key), Named)}
             || Key <- Keys, maps:is_key(atom_to_binary(Key), Named)
            ]),
            Streaming = maps:get(stream, Canonical, false),
            true = maps:get(tool_handlers, Canonical, null) =:= null orelse Streaming =:= true,
            Context = runtime(Client, undefined, Canonical, Options),
            Wire = maps:without([text_format, tool_handlers], Canonical),
            Clean =
                case maps:get(format, Context) of
                    undefined ->
                        Wire;
                    #{schema := Schema} ->
                        Agent = canonical_config(
                            case maps:get(agent, Canonical, omit) of
                                omit -> #{};
                                undefined -> #{};
                                AgentConfig -> AgentConfig
                            end
                        ),
                        Text = canonical_config(
                            case maps:get(<<"text">>, Agent, null) of
                                null -> #{};
                                Value -> Value
                            end
                        ),
                        null = maps:get(<<"format">>, Text, null),
                        Wire#{
                            agent => Agent#{
                                <<"text">> => Text#{
                                    <<"format">> => #{
                                        <<"type">> => <<"json_schema">>, <<"schema">> => Schema
                                    }
                                }
                            }
                        }
                end,
            {ok, Clean, Context, Streaming}
        catch
            _:_ -> failure(invalid_argument)
        end,
    case Prepared of
        {ok, CleanParams, Runtime, true} ->
            configure(
                openai_request:resource_call(Client, Endpoint, CleanParams, Options), Runtime
            );
        {ok, CleanParams, _, _} ->
            openai_request:resource_call(Client, Endpoint, CleanParams, Options);
        Error ->
            Error
    end.

%% Normalize workflow options before comparing or applying them.
-spec canonical_config(map()) -> map().
canonical_config(Config) ->
    maps:fold(
        fun(Key, Value, Acc) ->
            WireKey =
                case Key of
                    Name when is_atom(Name) -> atom_to_binary(Name);
                    Name when is_binary(Name) -> Name
                end,
            false = maps:is_key(WireKey, Acc),
            Acc#{WireKey => Value}
        end,
        #{},
        Config
    ).

%% Attach workflow state to the stream before reading events.
-spec configure(openai:result(), runtime()) -> openai:result().
configure({ok, Value}, Runtime) ->
    openai_response:configure_agent_stream({ok, Value}, Runtime);
configure(Error, _) ->
    Error.

%% Equivalent to `openai_stream:as_agents(Stream, Runtime)`.
-doc false.
-spec bind(openai_stream:stream(), runtime()) -> openai_stream:stream().
bind(Stream, Runtime) ->
    openai_stream:as_agents(Stream, Runtime).

%% Initialize turn tracking and optional result collection.
-spec new_state(runtime()) -> state().
new_state(Runtime) ->
    #{
        runtime => Runtime,
        started => false,
        collect => false,
        turn => undefined,
        messages => #{},
        required_actions => [],
        boundary => false,
        pending => undefined,
        handled => #{},
        recent => [],
        failed => false,
        ended => false
    }.

%% Select the event protocol for the current session.
-spec protocol(openai_stream:stream()) -> {ok, map()} | failure().
protocol(Stream) ->
    case openai_stream:state(Stream) of
        {ok, #{agents := _}} = Ready ->
            Ready;
        {ok, Protocol} ->
            case openai_stream:agent_runtime(Stream) of
                {ok, Runtime} ->
                    Initialized = Protocol#{agents => new_state(Runtime)},
                    case openai_stream:state(Stream, Initialized) of
                        ok -> {ok, Initialized};
                        Error -> Error
                    end;
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

-doc "Enable result collection before consuming events needed for the final snapshot.".
-spec with_result_collection(openai_stream:stream()) -> {ok, openai_stream:stream()} | failure().
with_result_collection(Stream) ->
    case protocol(Stream) of
        {ok, #{agents := #{started := true, collect := false}}} ->
            failure(collection_started_late);
        {ok, #{agents := State} = Protocol} ->
            case openai_stream:state(Stream, Protocol#{agents := State#{collect := true}}) of
                ok -> {ok, Stream};
                Error -> Error
            end;
        Error ->
            Error
    end.

%% Pull one session event and handle pending tool work under the stream owner's control.
-doc false.
-spec next(openai_stream:stream()) -> openai_stream:result().
next(Stream) ->
    case protocol(Stream) of
        {ok, #{agents := #{ended := true}}} ->
            eos;
        {ok, #{agents := #{boundary := true, runtime := #{high_level := true}}}} ->
            eos;
        {ok, #{agents := State} = Protocol} ->
            case dispatch(Stream, State) of
                ok -> read(Stream, Protocol#{agents := State#{pending := undefined}});
                {error, Error} -> end_error(Stream, Protocol, Error)
            end;
        Error ->
            Error
    end.

%% Read until an event is available or the session reaches a terminal boundary.
-spec read(openai_stream:stream(), map()) -> openai_stream:result().
read(Stream, #{agents := State} = Protocol) ->
    case openai_stream:raw_next(Stream) of
        {ok, Event} when is_map(Event) ->
            Accepted =
                try
                    {ok, accept(Event, State)}
                catch
                    throw:stream_limit_exceeded -> limit;
                    error:_ -> invalid
                end,
            case Accepted of
                {ok, duplicate} ->
                    read(Stream, Protocol);
                invalid ->
                    {error, Invalid} = failure(invalid_response, State),
                    end_error(Stream, Protocol, Invalid);
                limit ->
                    {error, Limited} = failure(stream_limit_exceeded, State),
                    end_error(Stream, Protocol, Limited);
                {ok, New} ->
                    case openai_stream:state(Stream, Protocol#{agents := New}) of
                        ok -> deliver(Stream, Event, New);
                        Error -> Error
                    end
            end;
        {ok, Value} when not is_map(Value) ->
            case State of
                #{collect := false, runtime := #{high_level := false, handlers := Handlers}} when
                    map_size(Handlers) =:= 0
                ->
                    case
                        openai_stream:state(Stream, Protocol#{agents := State#{started := true}})
                    of
                        ok -> {ok, Value};
                        Error -> Error
                    end;
                _ ->
                    {error, Invalid} = failure(invalid_response, State),
                    end_error(Stream, Protocol, Invalid)
            end;
        eos ->
            case maps:get(high_level, maps:get(runtime, State)) of
                true ->
                    {error, Incomplete} = failure(observation_failed, State),
                    end_error(Stream, Protocol, Incomplete);
                false ->
                    case openai_stream:state(Stream, Protocol#{agents := State#{ended := true}}) of
                        ok -> eos;
                        Error -> Error
                    end
            end;
        {error, Error} ->
            end_error(Stream, Protocol, Error)
    end.

%% Return the event after storing the latest workflow state.
-spec deliver(openai_stream:stream(), map(), state()) -> openai_stream:result().
deliver(Stream, Event, #{boundary := Boundary, runtime := #{high_level := HighLevel}}) ->
    Cleanup =
        case Boundary andalso HighLevel of
            true -> openai_stream:finish_io(Stream);
            false -> ok
        end,
    case Cleanup of
        ok ->
            case openai_stream:metadata(Stream) of
                #{status := _} = Metadata ->
                    openai_response:from_media_stream(Event, beta_agent_event, Metadata);
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

%% Preserve collected data when event processing ends with an error.
-spec end_error(openai_stream:stream(), map(), openai:error()) -> failure().
end_error(Stream, #{agents := State} = Protocol, Error) ->
    _ = openai_stream:state(Stream, Protocol#{
        agents := State#{ended := true, pending := undefined, observation_error => Error}
    }),
    case openai_stream:finish_io(Stream) of
        ok ->
            {error, Error#{partial_result => partial(State)}};
        {error, Cleanup} ->
            {error, Cleanup#{original_result => {error, Error}, partial_result => partial(State)}}
    end.

%% Apply an event to turn state before reporting it to the caller.
-spec accept(map(), state()) -> state() | duplicate.
accept(Event, State) ->
    EventID = maps:get(<<"event_id">>, Event, undefined),
    Recent = maps:get(recent, State),
    HighLevel = maps:get(high_level, maps:get(runtime, State)),
    case HighLevel andalso EventID =/= undefined andalso lists:member(EventID, Recent) of
        true ->
            duplicate;
        false ->
            RecentIDs =
                case {HighLevel, EventID} of
                    {false, _} -> [];
                    {_, undefined} -> Recent;
                    _ -> lists:sublist([EventID | Recent], 1024)
                end,
            collect(Event, State#{started := true, recent := RecentIDs})
    end.

%% Update the optional result snapshot for the current turn.
-spec collect(map(), state()) -> state().
collect(Event, #{boundary := true} = State) ->
    pending(Event, State);
collect(Event, State) ->
    Type = maps:get(<<"type">>, Event, undefined),
    Turn = maps:get(turn, State),
    New =
        case Type of
            <<"agent.session.turn.created">> when Turn =:= undefined ->
                Candidate = maps:get(<<"turn">>, Event),
                case maps:get(<<"subagent_id">>, Candidate, null) of
                    null -> State#{turn := Candidate};
                    _ -> State
                end;
            _ when
                Type =:= <<"agent.session.turn.completed">>;
                Type =:= <<"agent.session.turn.failed">>;
                Type =:= <<"agent.session.turn.cancelled">>
            ->
                case
                    is_map(Turn) andalso maps:get(<<"turn_id">>, Event) =:= maps:get(<<"id">>, Turn)
                of
                    true -> State#{turn := maps:get(<<"turn">>, Event), required_actions := []};
                    false -> State
                end;
            <<"agent.session.turn.item.done">> ->
                message(Event, State);
            <<"agent.session.requires_action">> ->
                Session = maps:get(<<"session">>, Event),
                State#{required_actions := maps:get(<<"required_actions">>, Session, [])};
            <<"agent.session.in_progress">> ->
                State#{required_actions := []};
            <<"agent.session.failed">> ->
                State#{failed := true, boundary := true};
            _ when
                Type =:= <<"agent.session.expired">>; Type =:= <<"agent.session.budget_reached">>
            ->
                ID = maps:get(session_id, maps:get(runtime, State)),
                Ended =
                    Turn =:= undefined orelse
                        lists:member(
                            maps:get(<<"status">>, Turn, null),
                            [<<"completed">>, <<"failed">>, <<"cancelled">>]
                        ),
                case maps:get(<<"session">>, Event, null) of
                    #{<<"id">> := ID} when
                        is_binary(ID),
                        ID =/= <<>>,
                        (Ended orelse Type =:= <<"agent.session.expired">>)
                    ->
                        State#{boundary := true};
                    _ ->
                        State
                end;
            <<"agent.session.idle">> when is_map(Turn) ->
                State#{
                    boundary := lists:member(maps:get(<<"status">>, Turn), [
                        <<"completed">>, <<"failed">>, <<"cancelled">>
                    ])
                };
            _ ->
                State
        end,
    snapshot_limit(pending(Event, New)).

%% Check retained data against the configured snapshot limit.
-spec snapshot_limit(state()) -> state().
snapshot_limit(#{collect := true, runtime := #{options := Options}} = State) ->
    Limits =
        case maps:get(stream_limits, Options, undefined) of
            Empty when Empty =:= undefined; Empty =:= null -> #{};
            Value -> Value
        end,
    case maps:get(snapshot_bytes, Limits, null) of
        null ->
            State;
        Maximum ->
            Snapshot = partial(State),
            case iolist_size(json:encode(Snapshot)) =< Maximum of
                true -> State;
                false -> throw(stream_limit_exceeded)
            end
    end;
snapshot_limit(State) ->
    State.

%% Collect the current message for the final result.
-spec message(map(), state()) -> state().
message(
    #{<<"item">> := Item, <<"output_index">> := Index},
    #{collect := true, turn := Turn, messages := Messages} = State
) when is_map(Turn) ->
    case Item of
        #{
            <<"type">> := <<"message">>,
            <<"status">> := <<"completed">>,
            <<"turn_id">> := TurnID,
            <<"id">> := ID
        } ->
            case
                TurnID =:= maps:get(<<"id">>, Turn) andalso
                    maps:get(<<"phase">>, Item, null) =/= <<"commentary">>
            of
                true ->
                    Order =
                        case maps:find(ID, Messages) of
                            {ok, {_, PreviousOrder, _}} -> PreviousOrder;
                            error -> map_size(Messages)
                        end,
                    State#{messages := Messages#{ID => {Index, Order, Item}}};
                false ->
                    State
            end;
        _ ->
            State
    end;
message(_, State) ->
    State.

%% Track outstanding tool requests by call identifier.
-spec pending(map(), state()) -> state().
pending(
    #{
        <<"type">> := <<"agent.session.turn.item.added">>,
        <<"session_id">> := SessionID,
        <<"item">> := #{
            <<"type">> := <<"function_call">>,
            <<"turn_id">> := TurnID,
            <<"call_id">> := CallID,
            <<"name">> := Name
        } = Call
    },
    #{runtime := #{handlers := Handlers}, handled := Handled} = State
) ->
    Key = {TurnID, CallID},
    case maps:is_key(Name, Handlers) andalso not maps:is_key(Key, Handled) of
        true ->
            State#{
                pending := #{session_id => SessionID, call => Call},
                handled := Handled#{Key => true}
            };
        false ->
            State
    end;
pending(_, State) ->
    State.

%% Dispatch a pending call only to its registered handler.
-spec dispatch(openai_stream:stream(), state()) -> ok | failure().
dispatch(_, #{pending := undefined}) ->
    ok;
dispatch(Stream, #{pending := #{session_id := SessionID, call := Call}, runtime := Runtime}) ->
    Result = invoke(#{session_id => SessionID, call => Call}, Runtime),
    case openai_stream:state(Stream) of
        {ok, _} ->
            submit(#{runtime => Runtime, session_id => SessionID, event => Result, key => key()}, [
                100, 300, 600, done
            ]);
        Error ->
            Error
    end.

%% Invoke the application handler without leaking private callback data.
-spec invoke(map(), runtime()) -> map().
invoke(
    #{
        session_id := SessionID,
        call := #{<<"turn_id">> := TurnID, <<"call_id">> := CallID, <<"name">> := Name} = Call
    },
    #{handlers := Handlers, observer := Observer}
) ->
    Base = #{
        <<"type">> => <<"agent.session.input.tool_result">>,
        <<"turn_id">> => TurnID,
        <<"call_id">> => CallID
    },
    try
        Args = stage(arguments, fun() ->
            Arguments =
                case maps:get(<<"arguments">>, Call) of
                    Bytes when is_binary(Bytes) -> json:decode(Bytes);
                    Value -> Value
                end,
            true = is_map(Arguments),
            Arguments
        end),
        Output = stage(execution, fun() ->
            (maps:get(Name, Handlers))(Args)
        end),
        Encoded = stage(output, fun() ->
            true = openai_parsing:validate_json_value(Output),
            _ = iolist_size(json:encode(Output)),
            case Output of
                Map when is_map(Map) -> iolist_to_binary(json:encode(Map));
                Value1 when is_binary(Value1); is_list(Value1); Value1 =:= null -> Value1
            end
        end),
        Base#{<<"success">> => true, <<"output">> => Encoded}
    catch
        throw:{callback_failure, Stage, Original} ->
            case Observer of
                undefined ->
                    ok;
                _ ->
                    try
                        Observer(#{
                            stage => Stage,
                            session_id => SessionID,
                            tool_name => Name,
                            turn_id => TurnID,
                            call_id => CallID,
                            error => Original
                        })
                    catch
                        _:_ -> ok
                    end
            end,
            Base#{<<"success">> => false, <<"error">> => <<"Tool handler failed.">>}
    end.

%% Retain the tool result until it can be submitted.
-spec stage(arguments | execution | output, fun(() -> term())) -> term().
stage(Stage, Callback) ->
    try
        Callback()
    catch
        Class:Reason -> throw({callback_failure, Stage, {Class, Reason}})
    end.

%% Submit a tool result using its own attempt budget and idempotency key.
-spec submit(#{runtime := runtime(), session_id := binary(), event := map(), key := binary()}, [
    100 | 300 | 600 | done
]) -> ok | failure().
submit(
    #{
        runtime := #{client := Client, options := Options},
        session_id := SessionID,
        event := Event,
        key := Key
    } = Submission,
    [Delay | Rest]
) ->
    Inherited = maps:with(
        [timeout, total_timeout_ms, max_retries, follow_redirects, body_limits], Options
    ),
    CleanOptions = Inherited#{
        extra_headers => internal_headers(Options)
    },
    case
        openai_beta_agents_sessions_events:create(
            Client, SessionID, #{events => [Event], idempotency_key => Key}, CleanOptions
        )
    of
        {ok, null} ->
            ok;
        {error, #{status := 400, body := Body}} = Error when Delay =/= done ->
            CallID = maps:get(<<"call_id">>, Event),
            case Body of
                #{<<"code">> := <<"invalid_request_error">>, <<"message">> := Message} when
                    Message =:= <<"Unknown pending tool call: ", CallID/binary>>
                ->
                    receive
                    after Delay -> ok
                    end,
                    submit(Submission, Rest);
                _ ->
                    Error
            end;
        Error ->
            Error
    end.

-doc """
Drain the turn and release network resources. Read the cached outcome until the owner closes
the cursor.
""".
-spec get_final_result(openai_stream:stream()) -> {ok, result()} | failure().
get_final_result(Stream) ->
    case with_result_collection(Stream) of
        {ok, _} -> final(Stream);
        Error -> Error
    end.

%% Resolve the final outcome using the current turn and collected data.
-spec final(openai_stream:stream()) -> {ok, result()} | failure().
final(Stream) ->
    case protocol(Stream) of
        {ok, #{agents := #{observation_error := Error} = State}} ->
            {error, Error#{partial_result => partial(State)}};
        {ok, #{agents := #{result := Result}}} ->
            {ok, Result};
        {ok, #{agents := #{boundary := true} = State} = Protocol} ->
            case openai_stream:finish_io(Stream) of
                ok ->
                    Ended = State#{ended := true, pending := undefined},
                    case openai_stream:state(Stream, Protocol#{agents := Ended}) of
                        ok -> cache_result(Stream, Protocol#{agents := Ended});
                        Error -> Error
                    end;
                Error ->
                    Error
            end;
        {ok, #{agents := State} = Protocol} ->
            Early =
                try
                    early_outcome(State)
                catch
                    error:_ -> invalid_response
                end,
            case Early of
                ok ->
                    case next(Stream) of
                        {ok, _} ->
                            final(Stream);
                        eos ->
                            _ = openai_stream:finish_io(Stream),
                            failure(incomplete, State);
                        Error ->
                            _ = openai_stream:finish_io(Stream),
                            Error
                    end;
                Reason ->
                    {error, Error} = failure(Reason, State),
                    end_error(Stream, Protocol, Error)
            end;
        Error ->
            Error
    end.

%% Finish stream I/O and retain the immutable result on the cursor.
-spec cache_result(openai_stream:stream(), map()) -> {ok, result()} | failure().
cache_result(Stream, #{agents := State} = Protocol) ->
    case outcome(State) of
        {ok, Result} ->
            case
                openai_stream:state(Stream, Protocol#{
                    agents := State#{result => Result, messages := #{}}
                })
            of
                ok -> {ok, Result};
                Error -> Error
            end;
        Error ->
            Error
    end.

%% Recognize a failure before the normal terminal boundary.
-spec early_outcome(state()) -> ok | failed | cancelled | requires_action.
early_outcome(#{failed := true}) ->
    failed;
early_outcome(#{turn := #{<<"status">> := <<"failed">>}}) ->
    failed;
early_outcome(#{turn := #{<<"status">> := <<"cancelled">>}}) ->
    cancelled;
early_outcome(#{required_actions := Actions, runtime := #{handlers := Handlers}}) ->
    case
        lists:any(
            fun(Action) ->
                maps:get(<<"type">>, Action) =/= <<"function_call">> orelse
                    not maps:is_key(maps:get(<<"name">>, Action, undefined), Handlers)
            end,
            Actions
        )
    of
        true -> requires_action;
        false -> ok
    end.

%% Classify a completed, failed or incomplete turn.
-spec outcome(state()) -> {ok, result()} | failure().
outcome(
    #{
        turn := #{<<"status">> := <<"completed">>} = Turn,
        failed := false,
        runtime := #{format := Format}
    } = State
) ->
    Partial = partial(State),
    case maps:get(output_text, Partial) of
        null -> failure(invalid_response, State);
        Text -> parse_result(Partial#{turn := Turn, output_text := Text}, Format, State)
    end;
outcome(#{failed := true} = State) ->
    failure(failed, State);
outcome(#{turn := #{<<"status">> := <<"failed">>}} = State) ->
    failure(failed, State);
outcome(#{turn := #{<<"status">> := <<"cancelled">>}} = State) ->
    failure(cancelled, State);
outcome(State) ->
    failure(incomplete, State).

%% Apply the configured result parser to the collected output.
-spec parse_result(result(), undefined | openai_parsing:descriptor(), state()) ->
    {ok, result()} | failure().
parse_result(Result, Format, State) ->
    try
        {ok, validated_result(Result, Format)}
    catch
        _:_ -> failure(validator_failed, State)
    end.

-doc "Parse an immutable final result locally; no cursor, HTTP or caching. Original turn/message extras remain unchanged.".
-spec parse(result(), openai_parsing:descriptor()) -> {ok, result()} | failure().
parse(
    #{turn := Turn, messages := Messages, output_text := Text, parsed := _} = Result,
    #{schema := Schema, parse := Validator} = Format
) when
    is_map(Turn), is_list(Messages), is_binary(Text), is_map(Schema), is_function(Validator, 1)
->
    try
        {ok, validated_result(Result, Format)}
    catch
        _:_ ->
            {error, #{
                kind => validator_failed,
                message => <<"Could not parse agent output">>,
                partial_result => Result
            }}
    end;
parse(_, _) ->
    failure(invalid_argument).

%% Validate the parsed value before returning a successful result.
-spec validated_result(result(), undefined | openai_parsing:descriptor()) -> result().
validated_result(Result, undefined) ->
    Result;
validated_result(#{messages := Messages} = Result, #{parse := Validator}) ->
    Texts = [
        maps:get(<<"text">>, Part)
     || Message <- Messages,
        Part <- maps:get(<<"content">>, Message, []),
        maps:get(<<"type">>, Part) =:= <<"output_text">>
    ],
    true = Texts =/= [],
    Values = [
        begin
            {ok, Value} = Validator(Text),
            true = openai_parsing:validate_json_value(Value),
            Value
        end
     || Text <- Texts
    ],
    Result#{parsed := [{[<<"output_parsed">>], hd(Values)}]}.

%% Gather the available turn data for an error result.
-spec partial(state()) -> partial_result().
partial(#{turn := Turn, messages := Messages}) ->
    Sorted = [Message || {_, _, Message} <- lists:sort(maps:values(Messages))],
    Text =
        try
            Parts = [
                maps:get(<<"text">>, Part)
             || Message <- Sorted,
                Part <- maps:get(<<"content">>, Message, []),
                maps:get(<<"type">>, Part) =:= <<"output_text">>
            ],
            true = lists:all(fun is_binary/1, Parts),
            iolist_to_binary(Parts)
        catch
            error:_ -> null
        end,
    #{
        turn =>
            case Turn of
                undefined -> null;
                _ -> Turn
            end,
        messages => Sorted,
        output_text => Text,
        parsed => []
    }.

%% Generate an independent idempotency key for a submission.
-spec key() -> <<_:288>>.
key() ->
    <<Prefix:48, _:4, Middle:12, _:2, Suffix:62>> = crypto:strong_rand_bytes(16),
    Hex = binary:encode_hex(<<Prefix:48, 4:4, Middle:12, 2#10:2, Suffix:62>>, lowercase),
    <<First:8/binary, Second:4/binary, Third:4/binary, Fourth:4/binary, Last:12/binary>> = Hex,
    <<First/binary, "-", Second/binary, "-", Third/binary, "-", Fourth/binary, "-", Last/binary>>.

%% Construct a workflow failure without private callback state.
-spec failure(collection_started_late | invalid_argument | session_not_idle) ->
    {error, #{
        kind := collection_started_late | invalid_argument | session_not_idle, message := <<_:232>>
    }}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Agent stream operation failed">>}}.

%% Attach available partial data to the workflow failure.
-spec failure(atom(), state()) -> failure().
failure(Kind, State) ->
    {error, #{
        kind => Kind,
        message => <<"Agent turn could not be collected">>,
        partial_result => partial(State)
    }}.
