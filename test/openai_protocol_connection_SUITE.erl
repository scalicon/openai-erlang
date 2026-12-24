%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_protocol_connection_SUITE).

-moduledoc "Public protocol namespaces, every nested event builder and pinned sync/async event projections; controlled local WSS only.".

-include_lib("stdlib/include/assert.hrl").

-export([
    suite/0,
    all/0,
    init_per_testcase/2,
    end_per_testcase/2,
    nested_reference/1,
    event_reference/1,
    connection_methods/1,
    namespace_isolation/1,
    handler_order/1,
    native_options/1,
    option_validation/1,
    option_flow/1,
    option_size/1,
    heartbeat/1,
    deferred_managers/1,
    manager_empty_before_open/1,
    manager_empty_during_flush/1,
    manager_cleanup_errors/1,
    translation_finishing/1,
    manager_recovery_data/1,
    handshake_reference/1
]).
-export([manager_audio_reconnect_queue/1]).
-export([manager_audio_during_flush/1]).
-export([content_part_buffer_helpers/1]).
-export([content_part_buffer_events/1]).
-export([response_create_options/1]).
-export([clock_output_events/1]).
-export([video_output_events/1]).

suite() -> [{timetrap, {seconds, 90}}].
all() ->
    [
        nested_reference,
        event_reference,
        connection_methods,
        namespace_isolation,
        handler_order,
        native_options,
        option_validation,
        option_flow,
        option_size,
        heartbeat,
        deferred_managers,
        manager_empty_before_open,
        manager_empty_during_flush,
        manager_cleanup_errors,
        translation_finishing,
        manager_recovery_data,
        handshake_reference,
        manager_audio_reconnect_queue,
        manager_audio_during_flush,
        content_part_buffer_helpers,
        content_part_buffer_events,
        response_create_options,
        clock_output_events,
        video_output_events
    ].

-doc "Synthetic video item events cross stable/Beta WSS with nested defaults and string diagnostics; no video or device execution.".
video_output_events(_) ->
    Call = #{
        <<"id">> => <<"video_fixture">>,
        <<"call_id">> => <<"call_fixture">>,
        <<"execution">> => <<"server">>
    },
    MetadataCall = Call#{<<"type">> => <<"video_metadata_call">>},
    Metadata = #{
        <<"duration_seconds">> => 1.0, <<"has_audio">> => true, <<"height">> => 4, <<"width">> => 8
    },
    MetadataOutput = Call#{
        <<"type">> => <<"video_metadata_call_output">>, <<"output">> => Metadata
    },
    Read = Call#{<<"type">> => <<"video_read_call">>, <<"status">> => <<"completed">>},
    Output = Call#{<<"type">> => <<"video_read_call_output">>, <<"status">> => <<"completed">>},
    Rows = [
        {MetadataCall, MetadataCall#{<<"file_id">> => null, <<"video_id">> => null}},
        {MetadataOutput, MetadataOutput#{<<"output">> => Metadata#{<<"source_fps">> => null}}},
        {Read,
            maps:merge(
                #{
                    <<"compression">> => null,
                    <<"end_seconds">> => null,
                    <<"file_id">> => null,
                    <<"frames">> => null,
                    <<"modalities">> => null,
                    <<"start_seconds">> => null,
                    <<"video_id">> => null
                },
                Read
            )},
        {Output#{<<"output">> => #{}}, Output#{
            <<"output">> => #{
                <<"audio">> => null,
                <<"frames">> => null,
                <<"prompt_cache_breakpoint">> => null
            }
        }},
        {Output#{<<"output">> => <<"synthetic diagnostic">>}, Output#{
            <<"output">> => <<"synthetic diagnostic">>
        }},
        {Output, Output#{<<"output">> => null}}
    ],
    lists:foreach(
        fun(Namespace) ->
            with_connection(Namespace, #{}, fun(Connection, Peer, _) ->
                Protocol = connection_module(Namespace),
                lists:foreach(
                    fun({Item, Expected}) ->
                        lists:foreach(
                            fun(Type) ->
                                Data = #{
                                    <<"type">> => Type,
                                    <<"item">> => Item,
                                    <<"output_index">> => 0,
                                    <<"sequence_number">> => 1
                                },
                                Bytes = iolist_to_binary(json:encode(Data)),
                                ok = Protocol:send_raw(Connection, {text, Bytes}),
                                {ok, Event} = Protocol:recv(Connection, 2000),
                                observed(Peer, {text, Bytes}),
                                ?assertEqual(
                                    item_agent_default(Namespace, Expected),
                                    maps:get(
                                        <<"item">>,
                                        openai_response:to_map(Event, #{exclude_unset => false})
                                    )
                                ),
                                ?assertEqual(Data, openai_response:source_data(Event)),
                                ?assertEqual(Data, json:decode(openai_response:to_json(Event)))
                            end,
                            [<<"response.output_item.added">>, <<"response.output_item.done">>]
                        )
                    end,
                    Rows
                )
            end)
        end,
        [responses, beta_responses]
    ).

-doc "Synthetic clock/deadline added/done events cross actual stable/Beta WSS connections and preserve typed item projections.".
clock_output_events(_) ->
    Items = [
        #{
            <<"id">> => <<"clock_fixture">>,
            <<"type">> => <<"clock_call">>,
            <<"call_id">> => <<"call_fixture">>
        },
        #{
            <<"id">> => <<"clock_output_fixture">>,
            <<"type">> => <<"clock_call_output">>,
            <<"call_id">> => <<"call_fixture">>,
            <<"output">> => <<"2026-12-24T00:00:00Z">>
        },
        #{
            <<"id">> => <<"time_fixture">>,
            <<"type">> => <<"current_time_reminder">>,
            <<"current_time">> => <<"2026-12-24T00:00:00Z">>
        },
        #{
            <<"id">> => <<"deadline_fixture">>,
            <<"type">> => <<"reasoning_deadline">>,
            <<"reason">> => <<"activated">>,
            <<"deadline">> => <<"2026-12-25T00:00:00Z">>
        }
    ],
    lists:foreach(
        fun(Namespace) ->
            with_connection(Namespace, #{}, fun(Connection, Peer, _) ->
                Protocol = connection_module(Namespace),
                lists:foreach(
                    fun(Item) ->
                        lists:foreach(
                            fun(Type) ->
                                Data = #{
                                    <<"type">> => Type,
                                    <<"item">> => Item,
                                    <<"output_index">> => 0,
                                    <<"sequence_number">> => 1
                                },
                                Bytes = iolist_to_binary(json:encode(Data)),
                                ok = Protocol:send_raw(Connection, {text, Bytes}),
                                {ok, Event} = Protocol:recv(Connection, 2000),
                                observed(Peer, {text, Bytes}),
                                ?assertEqual(
                                    item_agent_default(Namespace, Item),
                                    maps:get(
                                        <<"item">>,
                                        openai_response:to_map(Event, #{exclude_unset => false})
                                    )
                                ),
                                ?assertEqual(Data, openai_response:source_data(Event)),
                                ?assertEqual(Data, json:decode(openai_response:to_json(Event)))
                            end,
                            [<<"response.output_item.added">>, <<"response.output_item.done">>]
                        )
                    end,
                    Items
                )
            end)
        end,
        [responses, beta_responses]
    ).

item_agent_default(beta_responses, Item) ->
    Item#{<<"agent">> => maps:get(<<"agent">>, Item, null)};
item_agent_default(_, Item) ->
    Item.

-doc "Stable and Beta create preserve new nested execution options on the actual WSS frame, including omission and null.".
response_create_options(_) ->
    lists:foreach(
        fun(Namespace) ->
            with_connection(Namespace, #{}, fun(Connection, Peer, _) ->
                Protocol = connection_module(Namespace),
                lists:foreach(
                    fun({Params, Expected}) ->
                        ok = Protocol:create(Connection, Params),
                        {ok, Bytes} = Protocol:recv_bytes(Connection, 2000),
                        ?assertEqual(
                            Expected#{<<"type">> => <<"response.create">>}, json:decode(Bytes)
                        ),
                        observed(Peer, {text, Bytes})
                    end,
                    [
                        {
                            #{
                                background_options => #{
                                    completion_window => <<"2h">>, continuation_id => omit
                                },
                                storage_routing => #{routing_key => <<"fixture-key">>}
                            },
                            #{
                                <<"background_options">> => #{<<"completion_window">> => <<"2h">>},
                                <<"storage_routing">> => #{<<"routing_key">> => <<"fixture-key">>}
                            }
                        },
                        {#{background_options => omit, storage_routing => undefined}, #{}},
                        {#{background_options => null, storage_routing => null}, #{
                            <<"background_options">> => null, <<"storage_routing">> => null
                        }},
                        {
                            #{
                                reasoning => #{
                                    <<"experimental">> => #{
                                        <<"persistent">> => #{
                                            <<"deadline">> => <<"24h">>, <<"absent">> => omit
                                        }
                                    },
                                    <<"effort">> => null
                                }
                            },
                            #{
                                <<"reasoning">> => #{
                                    <<"experimental">> => #{
                                        <<"persistent">> => #{
                                            <<"deadline">> => <<"24h">>
                                        }
                                    },
                                    <<"effort">> => null
                                }
                            }
                        }
                    ]
                )
            end)
        end,
        [responses, beta_responses]
    ).

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.
end_per_testcase(_, _) -> ok = application:stop(openai).

-doc "Synthetic content-buffer acknowledgements preserve nested PCM/encoded formats and stream defaults in both namespaces.".
content_part_buffer_events(_) ->
    Created = #{
        <<"type">> => <<"content_part_buffer.created">>,
        <<"buffer_id">> => <<"buffer_fixture">>,
        <<"expires_at">> => 300
    },
    Rows = [
        Created#{
            <<"content">> => #{
                <<"type">> => <<"input_audio">>,
                <<"format">> => #{<<"type">> => <<"audio/wav">>}
            }
        },
        Created#{
            <<"content">> => #{
                <<"type">> => <<"input_audio">>,
                <<"format">> => #{<<"type">> => <<"audio/pcm">>, <<"sample_rate">> => 16000}
            }
        },
        #{
            <<"type">> => <<"content_part_buffer.appended">>,
            <<"buffer_id">> => <<"buffer_fixture">>,
            <<"expires_at">> => 300
        },
        #{<<"type">> => <<"content_part_buffer.deleted">>, <<"buffer_id">> => <<"buffer_fixture">>}
    ],
    lists:foreach(
        fun(Namespace) ->
            Module = connection_module(Namespace),
            lists:foreach(
                fun(Data) ->
                    Bytes = iolist_to_binary(json:encode(Data)),
                    {ok, Event} = Module:parse_event(Bytes),
                    ?assertEqual({ok, Event}, Module:parse_event(Bytes)),
                    ?assertEqual(Data, project(Event, #{})),
                    Expected = Data#{<<"stream_id">> => null},
                    ?assertEqual(Expected, project(Event, #{exclude_unset => false})),
                    ?assertEqual(
                        Expected,
                        json:decode(openai_response:to_json(Event, #{exclude_unset => false}))
                    ),
                    ?assertEqual(Data, openai_response:source_data(Event))
                end,
                Rows
            )
        end,
        [responses, beta_responses]
    ).

-doc "All stable/Beta content-buffer builders send exact local WSS JSON; invalid named Params emit no frame.".
content_part_buffer_helpers(_) ->
    lists:foreach(
        fun({Namespace, Builder}) ->
            with_connection(Namespace, #{}, fun(Connection, Peer, _) ->
                Protocol = connection_module(Namespace),
                Content = #{
                    <<"type">> => <<"input_audio">>,
                    <<"format">> => #{
                        <<"type">> => <<"audio/pcm">>,
                        <<"sample_rate">> => 16000,
                        <<"absent">> => omit
                    }
                },
                WireContent = #{
                    <<"type">> => <<"input_audio">>,
                    <<"format">> => #{
                        <<"type">> => <<"audio/pcm">>, <<"sample_rate">> => 16000
                    }
                },
                lists:foreach(
                    fun({Method, Type, Params, Expected}) ->
                        ok = apply(Builder, Method, [Connection, Params]),
                        {ok, Bytes} = Protocol:recv_bytes(Connection, 2000),
                        ?assertEqual(Expected#{<<"type">> => Type}, json:decode(Bytes)),
                        observed(Peer, {text, Bytes}),
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            apply(Builder, Method, [Connection, Params#{unknown_parameter => true}])
                        ),
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            apply(Builder, Method, [Connection, #{}])
                        ),
                        receive
                            {fixture_ws, Peer, {text, _}} -> error(invalid_buffer_frame_sent)
                        after 0 -> ok
                        end
                    end,
                    [
                        {create, <<"content_part_buffer.create">>,
                            #{
                                buffer_id => <<"buffer_fixture">>,
                                content => Content,
                                stream_id => omit
                            },
                            #{
                                <<"buffer_id">> => <<"buffer_fixture">>,
                                <<"content">> => WireContent
                            }},
                        {append, <<"content_part_buffer.append">>,
                            #{
                                buffer_id => <<"buffer_fixture">>,
                                data => <<"AA==">>,
                                stream_id => <<"lane_fixture">>
                            },
                            #{
                                <<"buffer_id">> => <<"buffer_fixture">>,
                                <<"data">> => <<"AA==">>,
                                <<"stream_id">> => <<"lane_fixture">>
                            }},
                        {append, <<"content_part_buffer.append">>,
                            #{buffer_id => <<"buffer_fixture">>, data => {bytes, <<1, 2, 3>>}}, #{
                                <<"buffer_id">> => <<"buffer_fixture">>, <<"data">> => <<"AQID">>
                            }},
                        {delete, <<"content_part_buffer.delete">>,
                            #{buffer_id => <<"buffer_fixture">>}, #{
                                <<"buffer_id">> => <<"buffer_fixture">>
                            }}
                    ]
                )
            end)
        end,
        [
            {responses, openai_responses_connection_content_part_buffer},
            {beta_responses, openai_beta_responses_connection_content_part_buffer}
        ]
    ).

-doc "A credential barrier holds flush deterministically; audio rejection preserves queued FIFO and subsequent ordinary open sends.".
manager_audio_during_flush(_) ->
    lists:foreach(
        fun(Namespace) ->
            with_fixture(fun(Client) ->
                Parent = self(),
                Module = manager_module(Namespace),
                {ok, Gated} = openai:copy(Client, #{
                    api_key => fun() ->
                        Parent ! {audio_credentials_waiting, self()},
                        receive
                            release_audio_credentials -> <<"fake-audio-queue">>
                        end
                    end
                }),
                First = {text, <<"first">>},
                Tail = {binary, <<"tail">>},
                {Owner, Monitor} = spawn_monitor(fun() ->
                    {ok, Manager} = Module:new(Gated, #{
                        on_reconnecting => fun(_) -> null end, max_retries => 1
                    }),
                    ok = Module:send_raw(Manager, First),
                    Parent ! {audio_manager, self(), Manager},
                    receive
                        open_audio_manager -> ok
                    end,
                    Parent ! {audio_manager_opened, self(), Module:open(Manager)},
                    receive
                        finish_audio_owner -> ok
                    end
                end),
                Manager =
                    receive
                        {audio_manager, Owner, Handle} -> Handle
                    after 2000 -> error(no_audio_manager)
                    end,
                Driver = driver(manager_connection(Manager)),
                run_with_cleanup(
                    fun() ->
                        Owner ! open_audio_manager,
                        Worker =
                            receive
                                {audio_credentials_waiting, Pid} -> Pid
                            after 2000 -> error(no_audio_credentials)
                            end,
                        true = erlang:suspend_process(Owner),
                        Worker ! release_audio_credentials,
                        receive
                            {fixture_ws, _, {request, _}} -> ok
                        after 2000 -> error(no_audio_handshake)
                        end,
                        Peer =
                            receive
                                {fixture_ws, Ready, ready} -> Ready
                            after 2000 -> error(no_audio_peer)
                            end,
                        await_manager_state(Driver, fun(State) ->
                            maps:get(stage, State) =:= open
                        end),
                        ?assertEqual(true, maps:get(manager_flushing, sys:get_state(Driver))),
                        Bad = {text, <<"{\"type\":\"content_part_buffer.create\"}">>},
                        ?assertMatch(
                            {error, #{kind := invalid_argument}}, Module:send_raw(Manager, Bad)
                        ),
                        ?assertEqual({ok, [First]}, Module:unsent_frames(Manager)),
                        ok = Module:send_raw(Manager, Tail),
                        true = erlang:resume_process(Owner),
                        receive
                            {audio_manager_opened, Owner, {ok, _}} -> ok
                        after 3000 -> error(audio_flush_failed)
                        end,
                        observed(Peer, First),
                        observed(Peer, Tail),
                        ?assertEqual({ok, []}, Module:unsent_frames(Manager)),
                        %% The same connection-local frame is allowed as an immediate send.
                        ok = Module:send_raw(Manager, Bad),
                        observed(Peer, Bad)
                    end,
                    [
                        fun() ->
                            try
                                erlang:resume_process(Owner)
                            catch
                                error:badarg -> ok
                            end
                        end,
                        fun() -> ok = Module:close(Manager) end,
                        fun() ->
                            Owner ! finish_audio_owner,
                            receive
                                {'DOWN', Monitor, process, Owner, _} -> ok
                            after 3000 -> error(audio_owner_not_stopped)
                            end
                        end,
                        fun() -> ok = openai:close(Gated) end
                    ]
                )
            end)
        end,
        [responses, beta_responses]
    ).

-doc "Deferred Responses audio-buffer traffic is rejected only with active reconnect; raw JSON fallbacks and queue state are preserved.".
manager_audio_reconnect_queue(_) ->
    Forbidden =
        [
            #{<<"type">> => Type}
         || Type <- [
                <<"content_part_buffer.create">>,
                <<"content_part_buffer.append">>,
                <<"content_part_buffer.delete">>
            ]
        ] ++
            [
                #{
                    <<"type">> => <<"response.create">>,
                    <<"input">> => [
                        #{<<"content">> => [#{<<"type">> => <<"content_part_buffer_reference">>}]}
                    ]
                }
            ],
    Allowed = [<<"not-json">>, <<"[]">>, <<"{\"type\":\"response.create\",\"input\":[]}">>, <<>>],
    lists:foreach(
        fun(Namespace) ->
            with_fixture(fun(Client) ->
                Module = manager_module(Namespace),
                lists:foreach(
                    fun({Options, Reject}) ->
                        lists:foreach(
                            fun(FrameKind) ->
                                {ok, Manager} = Module:new(Client, Options),
                                try
                                    BadFrames = [
                                        {FrameKind, iolist_to_binary(json:encode(Event))}
                                     || Event <- Forbidden
                                    ],
                                    lists:foreach(
                                        fun(Frame) ->
                                            case Reject of
                                                true ->
                                                    ?assertMatch(
                                                        {error, #{kind := invalid_argument}},
                                                        Module:send_raw(Manager, Frame)
                                                    );
                                                false ->
                                                    ok = Module:send_raw(Manager, Frame)
                                            end
                                        end,
                                        BadFrames
                                    ),
                                    GoodFrames = [{FrameKind, Bytes} || Bytes <- Allowed],
                                    lists:foreach(
                                        fun(Frame) ->
                                            ok = Module:send_raw(Manager, Frame)
                                        end,
                                        GoodFrames
                                    ),
                                    Expected =
                                        case Reject of
                                            true -> GoodFrames;
                                            false -> BadFrames ++ GoodFrames
                                        end,
                                    ?assertEqual({ok, Expected}, Module:unsent_frames(Manager)),
                                    receive
                                        {fixture_ws, _, {request, _}} ->
                                            error(eager_manager_connection)
                                    after 0 -> ok
                                    end
                                after
                                    ok = Module:close(Manager)
                                end
                            end,
                            [text, binary]
                        )
                    end,
                    [
                        {#{on_reconnecting => fun(_) -> null end, max_retries => 1}, true},
                        {#{on_reconnecting => fun(_) -> null end, max_retries => 0}, false},
                        {#{}, false}
                    ]
                )
            end)
        end,
        [responses, beta_responses]
    ).

-doc "All58 public builders, required/all/null kwargs, binary/atom named keys, exact unchanged pinned sync/async serializer output, and safe validation before writes.".
nested_reference(Config) ->
    Rows = data(Config, "client-events.json"),
    ?assertEqual(174, length(Rows)),
    lists:foreach(
        fun(Namespace) ->
            with_connection(Namespace, #{}, fun(Connection, Handler, _) ->
                Module = connection_module(Namespace),
                Cases = [
                    Row
                 || #{<<"namespace">> := Name} = Row <- Rows, Name =:= atom_to_binary(Namespace)
                ],
                lists:foreach(
                    fun(Row) ->
                        Builder = binary_to_existing_atom(maps:get(<<"module">>, Row)),
                        Method = binary_to_existing_atom(maps:get(<<"method">>, Row)),
                        Params = maps:get(<<"params">>, Row),
                        Expected = maps:get(<<"expected">>, Row),
                        lists:foreach(
                            fun(Arguments) ->
                                ok = erlang:apply(Builder, Method, [Connection, Arguments]),
                                {ok, Bytes} = Module:recv_bytes(Connection, 2000),
                                ?assertEqual(Expected, json:decode(Bytes)),
                                observed(Handler, {text, Bytes})
                            end,
                            [
                                Params,
                                maps:from_list([
                                    {binary_to_existing_atom(Key), Value}
                                 || {Key, Value} <- maps:to_list(Params)
                                ])
                            ]
                        ),
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            erlang:apply(Builder, Method, [
                                Connection, Params#{<<"unknown_named_argument">> => true}
                            ])
                        )
                    end,
                    Cases
                )
            end)
        end,
        namespaces()
    ).

-doc "All263 server event discriminators and unknown/scalar/list fallbacks match pinned sync/async to_dict projections with and without unset fields; parsing is immutable and repeatable.".
event_reference(Config) ->
    lists:foreach(
        fun(Namespace) ->
            Module = connection_module(Namespace),
            Rows = data(Config, "server-" ++ atom_to_list(Namespace) ++ ".json"),
            lists:foreach(
                fun(#{<<"input">> := Input, <<"minimal">> := Minimal, <<"defaults">> := Defaults}) ->
                    Bytes = iolist_to_binary(json:encode(Input)),
                    {ok, Event} = Module:parse_event(Bytes),
                    ?assertEqual(Minimal, project(Event, #{})),
                    ?assertEqual(Defaults, project(Event, #{exclude_unset => false})),
                    ?assertEqual({ok, Event}, Module:parse_event(Bytes))
                end,
                Rows
            ),
            ?assertMatch({error, #{kind := invalid_response}}, Module:parse_event(<<"{malformed">>))
        end,
        namespaces()
    ).

-doc "Every namespace's public generic send/typed receive, immutable event resend, metadata, handlers, dispatch and close/2 use the shared owner queue and preserve callback order.".
connection_methods(_) ->
    lists:foreach(
        fun(Namespace) ->
            with_connection(Namespace, #{}, fun(Connection, Peer, _) ->
                Module = connection_module(Namespace),
                Data = #{<<"type">> => <<"fixture.echo">>, <<"value">> => <<"Привіт"/utf8>>},
                ok = Module:send(Connection, Data),
                {ok, Event} = Module:recv(Connection),
                ?assertEqual(Data, project(Event, #{})),
                ?assertEqual(
                    #{status => undefined, headers => [], request_id => undefined},
                    erlang:apply(openai_response, metadata, [Event])
                ),
                ?assertEqual(Data, erlang:apply(openai_response, source_data, [Event])),
                ?assertEqual(Data, json:decode(erlang:apply(openai_response, to_json, [Event]))),
                observed(Peer, {text, iolist_to_binary(json:encode(Data))}),
                ok = Module:send(Connection, Event),
                {ok, Event} = Module:recv(Connection, 2000),
                observed(Peer, {text, iolist_to_binary(json:encode(Data))}),
                Parent = self(),
                Removed = fun(_) -> Parent ! removed_callback end,
                ok = Module:on(Connection, <<"fixture.done">>, Removed),
                ok = Module:off(Connection, <<"fixture.done">>, Removed),
                ok = Module:on(Connection, <<"fixture.done">>, fun(_) -> Parent ! first end),
                ok = Module:once(Connection, <<"fixture.done">>, fun(_) -> Parent ! once end),
                ok = Module:on(Connection, <<"event">>, fun(_) ->
                    Parent ! generic,
                    ok = Module:close(Connection, #{})
                end),
                Peer ! {send, {text, <<"{\"type\":\"fixture.done\"}">>}},
                ok = Module:dispatch_events(Connection),
                ?assertEqual([first, once, generic], collect(3)),
                receive
                    removed_callback -> error(removed_callback_called)
                after 0 -> ok
                end
            end)
        end,
        namespaces()
    ).

-doc "All ordered cross-namespace pairs reject send/read/handler/close without wire effects or lifecycle mutation; the original handle stays usable.".
namespace_isolation(_) ->
    lists:foreach(
        fun(Namespace) ->
            with_connection(Namespace, #{}, fun(Connection, Handler, _) ->
                Module = connection_module(Namespace),
                lists:foreach(
                    fun(Other) ->
                        Wrong = connection_module(Other),
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            Wrong:send_raw(Connection, {text, <<"wrong">>})
                        ),
                        ?assertMatch(
                            {error, #{kind := invalid_argument}}, Wrong:recv_bytes(Connection, 0)
                        ),
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            Wrong:on(Connection, <<"event">>, fun(Event) ->
                                true = is_atom(Event),
                                ok
                            end)
                        ),
                        ?assertMatch({error, #{kind := invalid_argument}}, Wrong:close(Connection)),
                        ok = Module:send_raw(Connection, {text, <<"still-open">>}),
                        ?assertEqual({ok, <<"still-open">>}, Module:recv_bytes(Connection, 2000)),
                        observed(Handler, {text, <<"still-open">>})
                    end,
                    namespaces() -- [Namespace]
                )
            end)
        end,
        namespaces()
    ).

-doc "Specific handlers precede generic handlers; duplicates remain, off removes one, once is removed before reentrant registration and callbacks run outside the transport actor.".
handler_order(_) ->
    with_connection(realtime, #{}, fun(Connection, Handler, _) ->
        Parent = self(),
        First = fun(_) -> Parent ! first end,
        Once = fun(_) ->
            Parent ! once,
            ok = openai_realtime_connection:off(Connection, <<"fixture.event">>, First)
        end,
        Generic = fun(_) -> Parent ! generic end,
        ok = openai_realtime_connection:on(Connection, <<"fixture.event">>, First),
        ok = openai_realtime_connection:on(Connection, <<"fixture.event">>, First),
        ok = openai_realtime_connection:once(Connection, <<"fixture.event">>, Once),
        ok = openai_realtime_connection:on(Connection, <<"event">>, Generic),
        Close = fun(_) ->
            Parent ! done,
            ok = openai_realtime_connection:close(Connection)
        end,
        ok = openai_realtime_connection:once(Connection, <<"fixture.done">>, Close),
        Handler !
            {send_many, [
                {text, <<"{\"type\":\"fixture.event\"}">>},
                {text, <<"{\"type\":\"fixture.event\"}">>},
                {text, <<"{\"type\":\"fixture.done\"}">>}
            ]},
        ok = openai_realtime_connection:dispatch_events(Connection),
        ?assertEqual([first, first, once, generic, first, generic, done, generic], collect(8))
    end).

-doc "Exact legacy defaults, seconds-to-ms conversion, positive bounded sizes/queues, null phase/heartbeat disabling and explicit zero rules.".
native_options(_) ->
    ?assertEqual(
        {ok, #{
            max_size => 1048576,
            max_queue => 16,
            receive_bytes => 1048576,
            open_ms => 10000,
            close_ms => 10000,
            ping_ms => 20000
        }},
        openai_ws_options:normalize(#{})
    ),
    ?assertEqual(
        {ok, #{
            max_size => 32,
            max_queue => 2,
            receive_bytes => 64,
            open_ms => 1,
            close_ms => 0,
            ping_ms => null
        }},
        openai_ws_options:normalize(#{
            max_size => 32,
            max_queue => 2,
            open_timeout => 0.0001,
            close_timeout => 0,
            ping_interval => null
        })
    ),
    with_connection(
        realtime,
        #{
            websocket_connection_options => #{
                open_timeout => null, close_timeout => null, ping_interval => null
            }
        },
        fun(Connection, Handler, _) ->
            ok = openai_realtime_connection:send_raw(Connection, {text, <<"null-budgets">>}),
            ?assertEqual(
                {ok, <<"null-budgets">>}, openai_realtime_connection:recv_bytes(Connection, 2000)
            ),
            observed(Handler, {text, <<"null-budgets">>})
        end
    ).

-doc "Unsupported backend/socket/TLS/watermark/pong options and invalid values fail before any handshake; explicit open_timeout zero expires its own connect budget.".
option_validation(_) ->
    lists:foreach(
        fun(Options) ->
            ?assertMatch({error, #{kind := invalid_argument}}, openai_ws_options:normalize(Options))
        end,
        [
            #{max_size => 0},
            #{max_size => null},
            #{max_queue => 0},
            #{max_queue => null},
            #{max_queue => {2, 1}},
            #{open_timeout => -1},
            #{close_timeout => false},
            #{ping_interval => 0}
        ]
    ),
    with_fixture(fun(Client) ->
        lists:foreach(
            fun(Key) ->
                ?assertMatch(
                    {error, #{kind := unsupported_option}},
                    openai_realtime:connect(
                        Client,
                        #{websocket_connection_options => #{Key => true}}
                    )
                )
            end,
            [ssl, sock, create_connection, ping_timeout, compression, subprotocols]
        ),
        ?assertMatch(
            {error, #{kind := timeout, phase := connect}},
            openai_realtime:connect(
                Client,
                #{websocket_connection_options => #{open_timeout => 0}}
            )
        ),
        receive
            {fixture_ws, _, {request, _}} -> error(unexpected_handshake)
        after 0 -> ok
        end
    end).

-doc "Configured max_queue controls Gun read credits and bounded SDK accumulation; draining returns credit. A coalesced packet exceeding that bound is a safe capacity error, not an unbounded spill buffer.".
option_flow(_) ->
    with_connection(
        realtime,
        #{websocket_connection_options => #{max_size => 64, max_queue => 2}},
        fun(Connection, Handler, _) ->
            Handler ! {send_many, [{text, <<"one">>}, {text, <<"two">>}]},
            Driver = driver(Connection),
            await_queue(Driver, 2, erlang:monotonic_time(millisecond) + 2000),
            ?assertEqual([<<"one">>, <<"two">>], maps:get(queue, sys:get_state(Driver))),
            ?assertEqual({ok, <<"one">>}, openai_realtime_connection:recv_bytes(Connection, 2000)),
            Handler ! {send, {text, <<"three">>}},
            lists:foreach(
                fun(Bytes) ->
                    ?assertEqual(
                        {ok, Bytes}, openai_realtime_connection:recv_bytes(Connection, 2000)
                    )
                end,
                [<<"two">>, <<"three">>]
            )
        end
    ),
    with_connection(
        realtime,
        #{websocket_connection_options => #{max_size => 64, max_queue => 2}},
        fun(Connection, Handler, _) ->
            Handler ! {send_many, [{text, <<"one">>}, {text, <<"two">>}, {text, <<"three">>}]},
            await_terminal(driver(Connection), erlang:monotonic_time(millisecond) + 2000),
            ?assertEqual({ok, <<"one">>}, openai_realtime_connection:recv_bytes(Connection, 2000)),
            ?assertEqual({ok, <<"two">>}, openai_realtime_connection:recv_bytes(Connection, 2000)),
            ?assertMatch(
                {error, #{kind := capacity_exceeded}},
                openai_realtime_connection:recv_bytes(Connection, 2000)
            )
        end
    ).

-doc "Configured receive size accepts the exact boundary and rejects an oversized message; close confirms cleanup without weakening target TLS verification.".
option_size(_) ->
    with_connection(
        realtime,
        #{websocket_connection_options => #{max_size => 32}},
        fun(Connection, Handler, _) ->
            Boundary = binary:copy(<<"x">>, 32),
            Handler ! {send, {text, Boundary}},
            ?assertEqual({ok, Boundary}, openai_realtime_connection:recv_bytes(Connection, 2000)),
            Handler ! {send, {text, <<Boundary/binary, "x">>}},
            ?assertMatch({error, _}, openai_realtime_connection:recv_bytes(Connection, 2000))
        end
    ).

-doc "A positive ping_interval produces real control traffic and null keeps Gun heartbeat disabled; no ping_timeout claim is made.".
heartbeat(_) ->
    with_connection(
        realtime,
        #{websocket_connection_options => #{ping_interval => 0.01}},
        fun(_, Handler, _) ->
            receive
                {fixture_ws, Handler, ping} -> ok;
                {fixture_ws, Handler, {ping, _}} -> ok
            after 2000 -> error(no_heartbeat)
            end
        end
    ).

-doc "All seven managers defer the handshake, bound UTF-8/frame bytes, preserve FIFO and handlers, reject foreign namespaces and keep the borrowed Client alive after confirmed close.".
deferred_managers(_) ->
    lists:foreach(
        fun(Namespace) ->
            with_fixture(fun(Client) ->
                Module = manager_module(Namespace),
                Protocol = connection_module(Namespace),
                Options0 = #{max_queue_size => 4},
                Options =
                    case Namespace of
                        translations -> Options0#{model => <<"fixture-model">>};
                        live_forks -> Options0#{session_id => <<"session_fixture">>};
                        live_sideband -> Options0#{session_id => <<"session_fixture">>};
                        _ -> Options0
                    end,
                {ok, Manager} = Module:new(Client, Options),
                try
                    receive
                        {fixture_ws, _, {request, _}} -> error(eager_manager_connection)
                    after 0 -> ok
                    end,
                    ok = Module:send_raw(Manager, {text, <<"one">>}),
                    ?assertEqual({ok, [{text, <<"one">>}]}, Module:unsent_frames(Manager)),
                    ?assertMatch(
                        {error, #{kind := capacity_exceeded}},
                        Module:send_raw(Manager, {binary, <<"two">>})
                    ),
                    Parent = self(),
                    Handler = fun(_) -> Parent ! manager_callback end,
                    ok = Module:on(Manager, <<"fixture.done">>, Handler),
                    ok = Module:off(Manager, <<"fixture.done">>, Handler),
                    ok = Module:once(Manager, <<"fixture.done">>, Handler),
                    lists:foreach(
                        fun(Other) ->
                            Wrong = manager_module(Other),
                            ?assertMatch(
                                {error, #{kind := invalid_argument}}, Wrong:close(Manager)
                            ),
                            ?assertMatch(
                                {error, #{kind := invalid_argument}},
                                Wrong:send_raw(Manager, {text, <<"bad">>})
                            )
                        end,
                        namespaces() -- [Namespace]
                    ),
                    {ok, Connection} = Module:open(Manager),
                    receive
                        {fixture_ws, _, {request, _}} -> ok
                    after 2000 -> error(no_manager_handshake)
                    end,
                    Peer =
                        receive
                            {fixture_ws, Ready, ready} -> Ready
                        after 2000 -> error(no_manager_peer)
                        end,
                    observed(Peer, {text, <<"one">>}),
                    ?assertEqual({ok, <<"one">>}, Protocol:recv_bytes(Connection, 2000)),
                    ?assertEqual({ok, []}, Module:unsent_frames(Manager)),
                    ok = Module:send_raw(Manager, {binary, <<"two">>}),
                    ?assertEqual({ok, <<"two">>}, Protocol:recv_bytes(Connection, 2000)),
                    observed(Peer, {binary, <<"two">>}),
                    Peer ! {send, {text, <<"{\"type\":\"fixture.done\"}">>}},
                    ok = Protocol:once(Connection, <<"fixture.done">>, fun(_) ->
                        ok = Module:close(Manager)
                    end),
                    ok = Protocol:dispatch_events(Connection),
                    receive
                        manager_callback -> ok
                    after 2000 -> error(missing_manager_callback)
                    end,
                    ok = Module:close(Manager),
                    ?assertMatch({ok, _}, openai_client:config(Client))
                after
                    ok = Module:close(Manager)
                end
            end)
        end,
        namespaces()
    ).

-doc "Eight empty text/binary frames fill the deferred count budget without using bytes; rejection preserves FIFO, successful flush releases all capacity and close leaves the borrowed Client usable.".
manager_empty_before_open(_) ->
    with_fixture(fun(Client) ->
        Frames = empty_manager_frames(),
        {ok, Manager} = openai_realtime_connection_manager:new(Client, #{}),
        try
            fill_empty_manager(Manager, Frames),
            {ok, Connection} = openai_realtime_connection_manager:open(Manager),
            receive
                {fixture_ws, _, {request, _}} -> ok
            after 2000 -> error(no_manager_request)
            end,
            Peer =
                receive
                    {fixture_ws, Ready, ready} -> Ready
                after 2000 -> error(no_manager_peer)
                end,
            lists:foreach(
                fun(Frame) ->
                    observed(Peer, Frame),
                    ?assertEqual(
                        {ok, <<>>}, openai_realtime_connection:recv_bytes(Connection, 2000)
                    )
                end,
                Frames
            ),
            ?assertEqual({ok, []}, openai_realtime_connection_manager:unsent_frames(Manager)),
            State = sys:get_state(driver(Connection)),
            ?assertEqual(0, maps:get(pending_bytes, State)),
            ?assertNot(maps:is_key(manager_active, State))
        after
            ok = openai_realtime_connection_manager:close(Manager)
        end,
        {ok, Fresh} = openai_realtime_connection_manager:new(Client, #{}),
        try
            fill_empty_manager(Fresh, Frames)
        after
            ok = openai_realtime_connection_manager:close(Fresh)
        end,
        ?assertMatch({ok, _}, openai_client:config(Client))
    end).

-doc "A credential barrier and suspended Gun hold a real flush deterministically. The active frame occupies one slot until manager acknowledgement; successful progress releases one slot, and interrupted recovery retains every known/unknown frame in order.".
manager_empty_during_flush(_) ->
    with_fixture(fun(Client) ->
        Parent = self(),
        {ok, GatedClient} = openai:copy(Client, #{
            api_key => fun() ->
                Parent ! {manager_credentials_waiting, self()},
                receive
                    release_manager_credentials -> <<"fake-manager-flush">>
                end
            end
        }),
        Frames = empty_manager_frames(),
        {Owner, OwnerMonitor} = spawn_monitor(fun() ->
            {ok, OwnedManager} = openai_realtime_connection_manager:new(GatedClient, #{}),
            lists:foreach(
                fun(Frame) ->
                    ok = openai_realtime_connection_manager:send_raw(OwnedManager, Frame)
                end,
                Frames
            ),
            Parent ! {owned_manager, self(), OwnedManager},
            receive
                open_manager -> ok
            end,
            Parent !
                {manager_open_result, self(),
                    openai_realtime_connection_manager:open(OwnedManager)},
            receive
                finish_manager_owner -> ok
            end
        end),
        Manager =
            receive
                {owned_manager, Owner, Value} -> Value
            after 2000 -> error(no_owned_manager)
            end,
        Connection = manager_connection(Manager),
        Driver = driver(Connection),
        run_with_cleanup(
            fun() ->
                Owner ! open_manager,
                CredentialWorker =
                    receive
                        {manager_credentials_waiting, Worker} -> Worker
                    after 2000 -> error(no_credential_barrier)
                    end,
                true = erlang:suspend_process(Owner),
                CredentialWorker ! release_manager_credentials,
                receive
                    {fixture_ws, _, {request, _}} -> ok
                after 2000 -> error(no_flush_request)
                end,
                Peer =
                    receive
                        {fixture_ws, Ready, ready} -> Ready
                    after 2000 -> error(no_flush_peer)
                    end,
                await_manager_state(Driver, fun(State) -> maps:get(stage, State) =:= open end),
                #{gun := {Gun, _}, worker := {NetworkWorker, _}} = sys:get_state(Driver),
                GunMonitor = monitor(process, Gun),
                WorkerMonitor = monitor(process, NetworkWorker),
                ok = sys:suspend(Gun),
                true = erlang:resume_process(Owner),
                await_manager_state(Driver, fun(State) ->
                    maps:is_key(active, State) andalso length(maps:get(pending_frames, State)) =:= 7
                end),
                reject_empty_manager_frames(Manager),
                ?assertEqual(
                    {ok, tl(Frames)}, openai_realtime_connection_manager:unsent_frames(Manager)
                ),
                true = erlang:suspend_process(Owner),
                ok = sys:resume(Gun),
                await_manager_state(Driver, fun(State) -> not maps:is_key(active, State) end),
                observed(Peer, hd(Frames)),
                %% Physical completion alone does not double-release the manager slot.
                reject_empty_manager_frames(Manager),
                ok = sys:suspend(Gun),
                true = erlang:resume_process(Owner),
                await_manager_state(Driver, fun(State) ->
                    maps:is_key(active, State) andalso length(maps:get(pending_frames, State)) =:= 6
                end),
                Tail = {text, <<"flush_tail">>},
                ok = openai_realtime_connection_manager:send_raw(Manager, Tail),
                reject_empty_manager_frames(Manager),
                Remaining = lists:nthtail(2, Frames) ++ [Tail],
                ?assertEqual(
                    {ok, Remaining}, openai_realtime_connection_manager:unsent_frames(Manager)
                ),
                ?assertEqual(
                    byte_size(element(2, Tail)), maps:get(pending_bytes, sys:get_state(Driver))
                ),
                exit(Gun, kill),
                Error =
                    receive
                        {manager_open_result, Owner, {error, Failure}} -> Failure
                    after 3000 -> error(flush_failure_not_returned)
                    end,
                ?assertEqual(Remaining, maps:get(unsent_frames, Error)),
                ?assertEqual([lists:nth(2, Frames)], maps:get(unknown_frames, Error)),
                receive
                    {'DOWN', GunMonitor, process, Gun, _} -> ok
                after 3000 -> error(gun_not_released)
                end,
                receive
                    {'DOWN', WorkerMonitor, process, NetworkWorker, _} -> ok
                after 3000 -> error(worker_not_released)
                end,
                ?assertEqual(
                    {ok, Remaining}, openai_realtime_connection_manager:unsent_frames(Manager)
                ),
                receive
                    {fixture_ws, Peer, {_, _}} -> error(unattempted_frame_replayed)
                after 0 -> ok
                end
            end,
            [
                fun() ->
                    try sys:get_state(Driver) of
                        #{gun := {CleanupGun, _}} ->
                            try
                                sys:resume(CleanupGun)
                            catch
                                _:_ -> ok
                            end;
                        _ ->
                            ok
                    catch
                        _:_ -> ok
                    end
                end,
                fun() ->
                    try
                        erlang:resume_process(Owner),
                        ok
                    catch
                        _:_ -> ok
                    end
                end,
                fun() -> ok = openai_realtime_connection_manager:close(Manager) end,
                fun() ->
                    Owner ! finish_manager_owner,
                    receive
                        {'DOWN', OwnerMonitor, process, Owner, _} -> ok
                    after 3000 -> error(manager_owner_not_stopped)
                    end
                end,
                fun() -> ok = openai:close(GatedClient) end
            ]
        )
    end).

-doc "Cleanup attempts every action, retains the original test class/reason/stack on a secondary failure, and still fails a successful body when cleanup fails.".
manager_cleanup_errors(_) ->
    Parent = self(),
    ?assertError(
        primary_manager_test_error,
        run_with_cleanup(
            fun primary_manager_test_error/0,
            [
                fun secondary_manager_cleanup_error/0,
                fun() ->
                    Parent ! manager_cleanup_completed,
                    ok
                end
            ]
        )
    ),
    receive
        manager_cleanup_completed -> ok
    after 0 -> error(cleanup_stopped_early)
    end,
    ?assertError(
        secondary_manager_cleanup_error,
        run_with_cleanup(
            fun() -> ok end, [fun secondary_manager_cleanup_error/0]
        )
    ).

-spec primary_manager_test_error() -> no_return().
primary_manager_test_error() -> error(primary_manager_test_error).

-spec secondary_manager_cleanup_error() -> no_return().
secondary_manager_cleanup_error() -> error(secondary_manager_cleanup_error).

run_with_cleanup(Check, Cleanup) ->
    Result = capture_test_action(Check),
    Failures = [
        Failure
     || {failed, _, _, _} = Failure <-
            [capture_test_action(Action) || Action <- Cleanup]
    ],
    case Result of
        {failed, Class, Reason, Stack} ->
            case Failures of
                [] ->
                    ok;
                _ ->
                    _ = capture_test_action(fun() ->
                        ct:log("Secondary cleanup failures; retaining primary test failure: ~p", [
                            Failures
                        ])
                    end),
                    ok
            end,
            erlang:raise(Class, Reason, Stack);
        {ok, Value} ->
            case Failures of
                [] -> Value;
                [{failed, Class, Reason, Stack} | _] -> erlang:raise(Class, Reason, Stack)
            end
    end.

capture_test_action(Action) ->
    try Action() of
        Value -> {ok, Value}
    catch
        Class:Reason:Stack -> {failed, Class, Reason, Stack}
    end.

empty_manager_frames() -> lists:append(lists:duplicate(4, [{text, <<>>}, {binary, <<>>}])).
fill_empty_manager(Manager, Frames) ->
    lists:foreach(
        fun(Frame) -> ok = openai_realtime_connection_manager:send_raw(Manager, Frame) end, Frames
    ),
    reject_empty_manager_frames(Manager),
    ?assertEqual({ok, Frames}, openai_realtime_connection_manager:unsent_frames(Manager)).
reject_empty_manager_frames(Manager) ->
    lists:foreach(
        fun(Frame) ->
            ?assertMatch(
                {error, #{kind := capacity_exceeded}},
                openai_realtime_connection_manager:send_raw(Manager, Frame)
            )
        end,
        [{text, <<>>}, {binary, <<>>}]
    ).
manager_connection(Manager) ->
    #{connection := Connection} = binary_to_term(term_to_binary(Manager), [safe]),
    Connection.
await_manager_state(Driver, Check) ->
    await_manager_state(Driver, Check, erlang:monotonic_time(millisecond) + 3000).
await_manager_state(Driver, Check, Deadline) ->
    case Check(sys:get_state(Driver)) of
        true ->
            ok;
        false ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            erlang:yield(),
            await_manager_state(Driver, Check, Deadline)
    end.

-doc "Translation finish is sent once, later input is rejected without losing trailing output, malformed terminals do not close, and a valid terminal confirms cleanup.".
translation_finishing(_) ->
    with_connection(translations, #{}, fun(Connection, Peer, _) ->
        {ok, Translation} = openai_realtime_translation:new(Connection),
        ?assertMatch({error, #{kind := busy}}, openai_realtime_translation:new(Connection)),
        ok = openai_realtime_translation:send(Translation, #{type => <<"session.close">>}),
        receive
            {fixture_ws, Peer, {text, Bytes}} ->
                ?assertEqual(#{<<"type">> => <<"session.close">>}, json:decode(Bytes))
        after 2000 -> error(no_finish_frame)
        end,
        ?assertMatch({ok, _}, openai_realtime_translation:recv(Translation, 2000)),
        ok = openai_realtime_translation:send(Translation, #{type => <<"session.close">>}),
        ?assertMatch(
            {error, #{kind := closed}},
            openai_realtime_translation:send(
                Translation,
                #{type => <<"session.input_audio_buffer.append">>, audio => <<"AA==">>}
            )
        ),
        receive
            {fixture_ws, Peer, {text, _}} -> error(repeated_or_late_input)
        after 0 -> ok
        end,
        Peer ! {send, {text, <<"{\"type\":\"session.closed\"}">>}},
        ?assertMatch(
            {error, #{kind := invalid_response}},
            openai_realtime_translation:recv(Translation, 2000)
        ),
        Peer !
            {send_many, [
                {text, <<"{\"type\":\"session.output_transcript.delta\",\"delta\":\"tail\"}">>},
                {text, <<"{\"type\":\"session.closed\",\"event_id\":\"closed_fixture\"}">>}
            ]},
        {ok, Trailing} = openai_realtime_translation:recv(Translation, 2000),
        ?assertEqual(<<"tail">>, maps:get(<<"delta">>, openai_response:to_map(Trailing))),
        Driver = driver(Connection),
        Monitor = monitor(process, Driver),
        {ok, Closed} = openai_realtime_translation:recv(Translation, 2000),
        ?assertEqual(
            <<"closed_fixture">>, maps:get(<<"event_id">>, openai_response:to_map(Closed))
        ),
        receive
            {'DOWN', Monitor, process, Driver, _} -> ok
        after 2000 -> error(translation_cleanup_unconfirmed)
        end,
        ok = openai_realtime_translation:close(Translation)
    end),
    with_connection(realtime, #{}, fun(Connection, _, _) ->
        ?assertMatch(
            {error, #{kind := invalid_argument}}, openai_realtime_translation:new(Connection)
        ),
        ok = openai_realtime_connection:send_raw(Connection, {text, <<"still-live">>}),
        ?assertEqual(
            {ok, <<"still-live">>}, openai_realtime_connection:recv_bytes(Connection, 2000)
        )
    end).

-doc "Failed opening retains only known never-attempted frames, including opaque binary; text projection skips invalid UTF-8 and confirmed manager cleanup leaves the Client usable.".
manager_recovery_data(_) ->
    with_fixture(fun(Client) ->
        {ok, Config} = openai_client:config(Client),
        Base = maps:get(base_url, Config),
        {ok, Rejecting} = openai:copy(Client, #{
            websocket_base_url => <<Base/binary, "?reject=401">>
        }),
        {ok, Manager} = openai_realtime_connection_manager:new(Rejecting, #{}),
        Frames = [{text, <<"text">>}, {binary, <<255>>}, {binary, <<"utf8">>}],
        try
            lists:foreach(
                fun(Frame) -> ok = openai_realtime_connection_manager:send_raw(Manager, Frame) end,
                Frames
            ),
            {error, Error} = openai_realtime_connection_manager:open(Manager),
            ?assertEqual(401, maps:get(status, Error)),
            ?assertEqual({ok, Frames}, openai_websocket_error:unsent_frames(Error)),
            ?assertEqual(
                {ok, [<<"text">>, <<"utf8">>]}, openai_websocket_error:unsent_messages(Error)
            ),
            ?assertEqual([], maps:get(unknown_frames, Error)),
            ok = openai_realtime_connection_manager:close(Manager),
            ?assertMatch({ok, _}, openai_client:config(Client))
        after
            ok = openai_realtime_connection_manager:close(Manager),
            ok = openai:close(Rejecting)
        end
    end).

-doc "Actual first TLS/WSS handshakes match unchanged pinned sync/async baselines for every retained namespace: escaped session IDs, model, graceful-close, query omission/arrays and auth/header precedence.".
handshake_reference(Config) ->
    Rows = data(Config, "pinned-handshakes.json"),
    lists:foreach(
        fun(#{<<"namespace">> := Name, <<"expected">> := Expected}) ->
            Namespace = binary_to_existing_atom(Name),
            Fixture = openai_https_fixture:start(#{observer => self()}),
            {ok, Client} = openai:new(#{
                api_key => <<"fake-protocol-wire-reference">>,
                trust_env => false,
                base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
                tls => #{cacerts => maps:get(cacerts, Fixture)},
                default_query => #{
                    <<"base">> => <<"keep">>,
                    <<"shared">> => <<"default">>,
                    <<"default_only">> => <<"keep">>
                },
                default_headers => [
                    {<<"X-Order">>, <<"default">>}, {<<"X-Inherit">>, <<"default">>}
                ]
            }),
            Options0 = #{
                extra_query => #{
                    <<"shared">> => <<"extra">>,
                    <<"repeat">> => [<<"a">>, <<"b">>],
                    <<"null">> => null
                },
                extra_headers => [{<<"x-order">>, <<"request">>}],
                websocket_connection_options => #{ping_interval => null}
            },
            Options =
                case Namespace of
                    realtime ->
                        Options0#{model => <<"fixture-model">>};
                    translations ->
                        Options0#{model => <<"fixture-model">>};
                    live_forks ->
                        Options0#{session_id => <<"session/東京 %"/utf8>>};
                    live_sideband ->
                        Options0#{session_id => <<"session/東京 %"/utf8>>, graceful_close => true};
                    _ ->
                        Options0
                end,
            Resource = resource_module(Namespace),
            Protocol = connection_module(Namespace),
            try
                {ok, Connection} = Resource:connect(Client, Options),
                try
                    Request =
                        receive
                            {fixture_ws, _, {request, Captured}} -> Captured
                        after 2000 -> error(no_reference_handshake)
                        end,
                    Peer =
                        receive
                            {fixture_ws, Handler, ready} -> Handler
                        after 2000 -> error(no_reference_peer)
                        end,
                    ?assertEqual(maps:get(<<"path">>, Expected), maps:get(path, Request)),
                    Query = lists:sort([
                        [Key, Value]
                     || {Key, Value} <- uri_string:dissect_query(maps:get(query, Request))
                    ]),
                    ?assertEqual(maps:get(<<"query">>, Expected), Query),
                    Headers = maps:with(
                        [<<"authorization">>, <<"x-order">>, <<"x-inherit">>],
                        maps:get(headers, Request)
                    ),
                    ?assertEqual(maps:get(<<"headers">>, Expected), Headers),
                    ok = Protocol:send_raw(Connection, {text, <<"fixture echo">>}),
                    ?assertEqual({ok, <<"fixture echo">>}, Protocol:recv_bytes(Connection, 2000)),
                    observed(Peer, {text, <<"fixture echo">>})
                after
                    ok = Protocol:close(Connection)
                end
            after
                ok = openai:close(Client),
                ok = openai_https_fixture:stop(Fixture)
            end
        end,
        Rows
    ).

manager_module(translations) ->
    openai_realtime_translations_connection_manager;
manager_module(Namespace) ->
    list_to_existing_atom("openai_" ++ atom_to_list(Namespace) ++ "_connection_manager").

with_connection(Namespace, Options, Check) ->
    with_fixture(fun(Client) ->
        Resource = resource_module(Namespace),
        Named =
            case Namespace of
                translations -> Options#{model => <<"fixture-model">>};
                live_forks -> Options#{session_id => <<"session_fixture">>};
                live_sideband -> Options#{session_id => <<"session_fixture">>};
                _ -> Options
            end,
        {ok, Connection} = Resource:connect(Client, Named),
        %% Cowboy may upgrade from its request process into another WebSocket
        %% process. The handshake observer and frame observer need not match.
        receive
            {fixture_ws, _, {request, _}} -> ok
        after 2000 -> error(no_request)
        end,
        Handler =
            receive
                {fixture_ws, Peer, ready} -> Peer
            after 2000 -> error(no_peer)
            end,
        Module = connection_module(Namespace),
        try
            Check(Connection, Handler, Client)
        after
            ok = Module:close(Connection)
        end
    end).
with_fixture(Check) ->
    Fixture = openai_https_fixture:start(#{observer => self()}),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-protocol-key">>,
        trust_env => false,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)}
    }),
    try
        Check(Client)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.
namespaces() ->
    [realtime, responses, beta_responses, translations, live, live_forks, live_sideband].
connection_module(translations) ->
    openai_realtime_translations_connection;
connection_module(Namespace) ->
    list_to_existing_atom("openai_" ++ atom_to_list(Namespace) ++ "_connection").
resource_module(translations) -> openai_realtime_translations;
resource_module(Namespace) -> list_to_existing_atom("openai_" ++ atom_to_list(Namespace)).
data(Config, File) ->
    {ok, Bytes} = file:read_file(filename:join(proplists:get_value(data_dir, Config), File)),
    json:decode(Bytes).
project(Values, Options) when is_list(Values) -> [project(Value, Options) || Value <- Values];
project(Value, Options) when is_map(Value) ->
    case erlang:apply(openai_response, to_map, [Value, Options]) of
        {error, _} -> Value;
        Map -> Map
    end;
project(Value, _) ->
    Value.
observed(Handler, Frame) ->
    receive
        {fixture_ws, Handler, Frame} -> ok
    after 2000 -> error(no_observed_frame)
    end.
collect(0) ->
    [];
collect(Count) ->
    receive
        Message when Message =:= first; Message =:= once; Message =:= generic; Message =:= done ->
            [Message | collect(Count - 1)]
    after 2000 -> error(missing_callback)
    end.
driver(Connection) ->
    #{driver := Driver} = binary_to_term(term_to_binary(Connection), [safe]),
    Driver.
await_queue(Driver, Size, Deadline) ->
    case length(maps:get(queue, sys:get_state(Driver))) of
        Size ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            erlang:yield(),
            await_queue(Driver, Size, Deadline)
    end.

await_terminal(Driver, Deadline) ->
    case maps:get(stage, sys:get_state(Driver)) of
        terminal ->
            ok;
        _ ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            erlang:yield(),
            await_terminal(Driver, Deadline)
    end.
