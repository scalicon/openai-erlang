%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_response_operations_SUITE).

-moduledoc "Controlled Responses cancel, compact and input-token wire/model contracts and safe failures.".

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    cancel_path/1,
    cancel_outcomes/1,
    compact_parameters/1,
    count_parameters/1,
    precedence/1,
    invalid/1,
    model_presence/1,
    opaque_unions/1,
    raw_values/1,
    errors/1,
    captured_values/1,
    retry_timeout/1
]).
-export([
    execution_options/1, nested_model_extensions/1, tool_update_models/1, configuration_strict/1
]).
-export([web_search_settings/1]).
-export([comparison_filter_numbers/1]).
-export([tool_audio_models/1]).
-export([returned_media_models/1]).
-export([count_persistent_reasoning/1]).
-export([clock_video_tools/1]).
-export([clock_output_models/1]).
-export([video_output_models/1]).
-export([tool_update_requests/1]).
-export([nested_request_models/1]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [
        cancel_path,
        cancel_outcomes,
        compact_parameters,
        count_parameters,
        precedence,
        invalid,
        model_presence,
        opaque_unions,
        raw_values,
        errors,
        captured_values,
        retry_timeout,
        execution_options,
        nested_model_extensions,
        tool_update_models,
        configuration_strict,
        web_search_settings,
        comparison_filter_numbers,
        tool_audio_models,
        returned_media_models,
        count_persistent_reasoning,
        clock_video_tools,
        clock_output_models,
        video_output_models,
        tool_update_requests,
        nested_request_models
    ].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

-doc "Nested web-search results/settings and persistent reasoning preserve typed defaults without network effects.".
nested_model_extensions(_) ->
    Search = #{
        <<"id">> => <<"search_fixture">>,
        <<"type">> => <<"web_search_call">>,
        <<"status">> => <<"completed">>,
        <<"action">> => #{<<"type">> => <<"search">>, <<"query">> => <<"fixture">>},
        <<"results">> => [
            #{<<"type">> => <<"text_result">>, <<"title">> => <<"Fixture">>},
            #{
                <<"type">> => <<"image_result">>,
                <<"image_url">> => <<"https://example.invalid/image">>,
                <<"source_website_url">> => <<"https://example.invalid/">>
            }
        ]
    },
    Tool = #{
        <<"type">> => <<"web_search">>,
        <<"image_settings">> => #{<<"caption">> => true},
        <<"search_content_types">> => [<<"text">>, <<"image">>]
    },
    Reasoning = #{<<"experimental">> => #{<<"persistent">> => #{<<"deadline">> => <<"24h">>}}},
    Data = #{
        <<"id">> => <<"resp_fixture">>,
        <<"object">> => <<"response">>,
        <<"output">> => [Search],
        <<"tools">> => [Tool],
        <<"reasoning">> => Reasoning
    },
    lists:foreach(
        fun(Mode) ->
            {ok, Response} = openai_response:construct(Data, Mode),
            Defaulted = openai_response:to_map(Response, #{exclude_unset => false}),
            [ParsedSearch] = maps:get(<<"output">>, Defaulted),
            [Text, Image] = maps:get(<<"results">>, ParsedSearch),
            ?assertEqual(null, maps:get(<<"snippet">>, Text)),
            ?assertEqual(null, maps:get(<<"url">>, Text)),
            ?assertEqual(null, maps:get(<<"caption">>, Image)),
            ?assertEqual(null, maps:get(<<"image_height">>, Image)),
            ?assertEqual(null, maps:get(<<"thumbnail_width">>, Image)),
            [ParsedTool] = maps:get(<<"tools">>, Defaulted),
            ?assertEqual(
                #{<<"caption">> => true, <<"max_results">> => null},
                maps:get(<<"image_settings">>, ParsedTool)
            ),
            ?assertEqual(
                Reasoning, maps:with([<<"experimental">>], maps:get(<<"reasoning">>, Defaulted))
            ),
            ?assertEqual(
                Defaulted, json:decode(openai_response:to_json(Response, #{exclude_unset => false}))
            ),
            ?assertEqual(Defaulted, openai_response:to_map(Response, #{exclude_unset => false}))
        end,
        [responses, beta_responses_create]
    ),
    lists:foreach(
        fun(Experimental) ->
            {ok, Response} = openai_response:construct(
                Data#{<<"reasoning">> => #{<<"experimental">> => Experimental}}, responses
            ),
            Defaulted = openai_response:to_map(Response, #{exclude_unset => false}),
            ParsedReasoning = maps:get(<<"reasoning">>, Defaulted),
            ?assertEqual(#{<<"persistent">> => null}, maps:get(<<"experimental">>, ParsedReasoning))
        end,
        [#{}, #{<<"persistent">> => null}]
    ).

-doc "Configuration updates retain replace/add/remove unions, reference defaults and empty-list clearing.".
tool_update_models(_) ->
    Function = #{<<"type">> => <<"function">>, <<"name">> => <<"fixture">>},
    Custom = #{<<"type">> => <<"custom">>, <<"name">> => <<"custom_fixture">>},
    Namespace = #{<<"type">> => <<"namespace">>, <<"name">> => <<"space_fixture">>},
    Mcp = #{<<"type">> => <<"mcp">>, <<"server_label">> => <<"server_fixture">>},
    References =
        [Function, Custom, Namespace, Mcp] ++
            [
                #{<<"type">> => Name}
             || Name <- [
                    <<"code_interpreter">>,
                    <<"programmatic_tool_calling">>,
                    <<"clock">>,
                    <<"tool_search">>,
                    <<"file_search">>,
                    <<"web_search">>,
                    <<"web_search_preview">>,
                    <<"web_search_preview_2025_03_11">>,
                    <<"web_search_2025_08_26">>,
                    <<"image_generation">>,
                    <<"computer">>,
                    <<"computer_use_preview">>,
                    <<"shell">>,
                    <<"apply_patch">>
                ]
            ],
    lists:foreach(
        fun(Mode) ->
            lists:foreach(
                fun(Update) ->
                    Item = #{
                        <<"id">> => <<"config_fixture">>,
                        <<"type">> => <<"configuration_update">>,
                        <<"tools">> => Update,
                        <<"reasoning">> => #{
                            <<"experimental">> => #{
                                <<"persistent">> => #{<<"deadline">> => <<"24h">>}
                            }
                        }
                    },
                    {ok, Response} = openai_response:construct(#{<<"output">> => [Item]}, Mode),
                    [Parsed] = maps:get(
                        <<"output">>, openai_response:to_map(Response, #{exclude_unset => false})
                    ),
                    ParsedUpdate = maps:get(<<"tools">>, Parsed),
                    case maps:find(<<"remove">>, Update) of
                        {ok, _} ->
                            ?assertEqual(null, maps:get(<<"add">>, ParsedUpdate)),
                            [ParsedFunction, ParsedCustom, ParsedNamespace, ParsedMcp | Hosted] = maps:get(
                                <<"remove">>, ParsedUpdate
                            ),
                            ?assertEqual(Function#{<<"namespace">> => null}, ParsedFunction),
                            ?assertEqual(Custom#{<<"namespace">> => null}, ParsedCustom),
                            ?assertEqual(Namespace, ParsedNamespace),
                            ?assertEqual(Mcp#{<<"name">> => null}, ParsedMcp),
                            ?assertEqual(lists:nthtail(4, References), Hosted);
                        error ->
                            Entries = maps:get(<<"replace">>, ParsedUpdate),
                            ?assertEqual(length(maps:get(<<"replace">>, Update)), length(Entries)),
                            case Entries of
                                [
                                    #{<<"definition">> := ParsedDefinition},
                                    #{<<"reference">> := ParsedReference}
                                ] ->
                                    ?assertEqual(
                                        null, maps:get(<<"parameters">>, ParsedDefinition)
                                    ),
                                    ?assertEqual(null, maps:get(<<"strict">>, ParsedDefinition)),
                                    ?assertEqual(
                                        Function#{<<"namespace">> => null}, ParsedReference
                                    );
                                [] ->
                                    ok
                            end
                    end,
                    ?assertEqual(
                        ParsedUpdate,
                        maps:get(
                            <<"tools">>,
                            hd(
                                maps:get(
                                    <<"output">>,
                                    json:decode(
                                        openai_response:to_json(Response, #{exclude_unset => false})
                                    )
                                )
                            )
                        )
                    )
                end,
                [
                    #{<<"replace">> => []},
                    #{
                        <<"replace">> => [
                            #{<<"definition">> => Function}, #{<<"reference">> => Function}
                        ]
                    },
                    #{<<"remove">> => References}
                ]
            )
        end,
        [responses, beta_responses_create]
    ).

-doc "Returned input-message casts preserve audio and client/server video references with typed nullable defaults.".
returned_media_models(_) ->
    Audio = #{
        <<"type">> => <<"input_audio">>,
        <<"file_id">> => <<"file_fixture">>,
        <<"format">> => #{<<"type">> => <<"audio/pcm">>}
    },
    lists:foreach(
        fun({Execution, IdKey}) ->
            Video = #{
                <<"type">> => <<"input_video_reference">>,
                <<"execution">> => Execution,
                IdKey => <<"source_fixture">>,
                <<"prompt_cache_breakpoint">> => #{<<"mode">> => <<"explicit">>}
            },
            Message = #{
                <<"id">> => <<"message_fixture">>,
                <<"type">> => <<"message">>,
                <<"role">> => <<"user">>,
                <<"content">> => [Audio, Video]
            },
            lists:foreach(
                fun(Mode) ->
                    {ok, Response} = openai_response:construct(Message, Mode),
                    Options = #{exclude_unset => false},
                    Map = openai_response:to_map(Response, Options),
                    [ParsedAudio, ParsedVideo] = maps:get(<<"content">>, Map),
                    ?assertEqual(
                        Audio#{
                            <<"audio_url">> => null,
                            <<"prompt_cache_breakpoint">> => null,
                            <<"format">> => #{
                                <<"type">> => <<"audio/pcm">>, <<"sample_rate">> => null
                            }
                        },
                        ParsedAudio
                    ),
                    ExpectedVideo = maps:merge(
                        #{<<"file_id">> => null, <<"video_id">> => null}, Video
                    ),
                    ?assertEqual(
                        ExpectedVideo#{
                            <<"prompt_cache_breakpoint">> =>
                                #{<<"mode">> => <<"explicit">>, <<"ttl">> => null}
                        },
                        ParsedVideo
                    ),
                    ?assertEqual(Map, json:decode(openai_response:to_json(Response, Options))),
                    ?assertEqual(Map, openai_response:to_map(Response, Options))
                end,
                [response_item, beta_responses_input_items_list]
            )
        end,
        [{<<"client">>, <<"video_id">>}, {<<"server">>, <<"file_id">>}]
    ).

-doc "Live wake/delegation and replayed search-result request positions transform nested omission/null on actual HTTP without media or search execution.".
nested_request_models(_) ->
    Response = #{
        <<"id">> => <<"resp_fixture">>,
        <<"object">> => <<"response">>,
        <<"status">> => <<"completed">>,
        <<"output">> => []
    },
    Search = #{
        <<"id">> => <<"search_fixture">>,
        <<"type">> => <<"web_search_call">>,
        <<"status">> => <<"completed">>,
        <<"action">> => #{<<"type">> => <<"search">>, <<"query">> => <<"fixture">>},
        <<"results">> => [
            #{<<"type">> => <<"text_result">>, <<"snippet">> => <<"fixture">>, <<"title">> => omit},
            #{
                <<"type">> => <<"image_result">>,
                <<"image_url">> => <<"https://fixture.invalid/image">>,
                <<"source_website_url">> => <<"https://fixture.invalid/">>,
                <<"caption">> => null,
                <<"thumbnail_url">> => null,
                <<"image_width">> => omit
            }
        ]
    },
    SearchWire = Search#{
        <<"results">> => [
            #{<<"type">> => <<"text_result">>, <<"snippet">> => <<"fixture">>},
            #{
                <<"type">> => <<"image_result">>,
                <<"image_url">> => <<"https://fixture.invalid/image">>,
                <<"source_website_url">> => <<"https://fixture.invalid/">>,
                <<"caption">> => null,
                <<"thumbnail_url">> => null
            }
        ]
    },
    Transport = #{<<"type">> => <<"webrtc">>, <<"sdp">> => <<"synthetic SDP fixture">>},
    LiveResponse = #{
        <<"session">> => #{<<"id">> => <<"live_fixture">>, <<"model">> => <<"gpt-live-1.2">>},
        <<"transport">> => Transport
    },
    Session = #{
        <<"model">> => <<"gpt-live-1.2">>,
        <<"speech_eagerness">> => <<"high">>,
        <<"idle_timeout_s">> => 60,
        <<"wake_policy">> => #{<<"type">> => <<"speech">>, <<"vad_threshold">> => omit},
        <<"delegation">> => #{
            <<"type">> => <<"responses">>,
            <<"responses">> => #{
                <<"model">> => <<"model_fixture">>, <<"include_input_audio">> => false
            }
        }
    },
    WireSession = Session#{<<"wake_policy">> => #{<<"type">> => <<"speech">>}},
    lists:foreach(
        fun(Kind) ->
            lists:foreach(
                fun({Module, Mode, Query}) ->
                    execution_exchange(
                        Module,
                        create,
                        Kind,
                        Mode,
                        <<"/v1/responses">>,
                        Query,
                        #{input => [Search]},
                        #{<<"input">> => [SearchWire]},
                        Response
                    )
                end,
                [
                    {openai_responses, responses, <<>>},
                    {openai_beta_responses, beta_responses_create, <<"beta=true">>}
                ]
            ),
            lists:foreach(
                fun({ParamsSession, ExpectedSession}) ->
                    execution_exchange(
                        openai_live,
                        create,
                        Kind,
                        live_create_response,
                        <<"/v1/live/sessions">>,
                        <<>>,
                        #{session => ParamsSession, transport => Transport},
                        #{<<"session">> => ExpectedSession, <<"transport">> => Transport},
                        LiveResponse
                    )
                end,
                [
                    {Session, WireSession},
                    {
                        #{
                            <<"model">> => <<"gpt-live-1.1">>,
                            <<"wake_policy">> => null,
                            <<"idle_timeout_s">> => omit,
                            <<"speech_eagerness">> => <<"medium">>
                        },
                        #{
                            <<"model">> => <<"gpt-live-1.1">>,
                            <<"wake_policy">> => null,
                            <<"speech_eagerness">> => <<"medium">>
                        }
                    }
                ]
            )
        end,
        [normal, raw, body]
    ).

-doc "All 17 tool-definition discriminators and five reference forms serialize configuration updates through public stable/Beta normal/raw/Body requests; no tools execute.".
tool_update_requests(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "tool-updates.json")
    ),
    Fixture = json:decode(Bytes),
    Definitions = maps:get(<<"definitions">>, Fixture),
    References = maps:get(<<"references">>, Fixture),
    ?assertEqual(17, length(Definitions)),
    ?assertEqual(5, length(References)),
    Entries =
        [
            #{<<"definition">> => fixture_omissions(maps:get(<<"params">>, Row))}
         || Row <- Definitions
        ] ++
            [
                #{<<"reference">> => fixture_omissions(maps:get(<<"params">>, Row))}
             || Row <- References
            ],
    WireEntries =
        [#{<<"definition">> => maps:get(<<"wire">>, Row)} || Row <- Definitions] ++
            [#{<<"reference">> => maps:get(<<"wire">>, Row)} || Row <- References],
    Remove = [fixture_omissions(maps:get(<<"params">>, Row)) || Row <- References],
    WireRemove = [maps:get(<<"wire">>, Row) || Row <- References],
    Response = #{
        <<"id">> => <<"resp_fixture">>,
        <<"object">> => <<"response">>,
        <<"status">> => <<"completed">>,
        <<"output">> => []
    },
    lists:foreach(
        fun({Module, Mode, Query}) ->
            lists:foreach(
                fun(Kind) ->
                    lists:foreach(
                        fun({Update, ExpectedUpdate}) ->
                            Item = #{
                                <<"type">> => <<"configuration_update">>, <<"tools">> => Update
                            },
                            ExpectedItem = #{
                                <<"type">> => <<"configuration_update">>,
                                <<"tools">> => ExpectedUpdate
                            },
                            execution_exchange(
                                Module,
                                create,
                                Kind,
                                Mode,
                                <<"/v1/responses">>,
                                Query,
                                #{input => [Item]},
                                #{<<"input">> => [ExpectedItem]},
                                Response
                            )
                        end,
                        [
                            {#{<<"replace">> => Entries}, #{<<"replace">> => WireEntries}},
                            {#{<<"add">> => Entries, <<"remove">> => Remove}, #{
                                <<"add">> => WireEntries, <<"remove">> => WireRemove
                            }},
                            {#{<<"replace">> => []}, #{<<"replace">> => []}},
                            {#{<<"add">> => omit, <<"remove">> => []}, #{<<"remove">> => []}}
                        ]
                    )
                end,
                [normal, raw, body]
            )
        end,
        [
            {openai_responses, responses, <<>>},
            {openai_beta_responses, beta_responses_create, <<"beta=true">>}
        ]
    ).

fixture_omissions(#{<<"$omit">> := true} = Marker) when map_size(Marker) =:= 1 ->
    omit;
fixture_omissions(Value) when is_map(Value) ->
    maps:map(
        fun(_, Child) ->
            fixture_omissions(Child)
        end,
        Value
    );
fixture_omissions(Value) when is_list(Value) ->
    [fixture_omissions(Child) || Child <- Value];
fixture_omissions(Value) ->
    Value.

-doc "Video metadata/read outputs retain nested numeric/default and diagnostic-string variants in public stable/Beta normal/raw/Body responses.".
video_output_models(_) ->
    Metadata = #{
        <<"duration_seconds">> => 1.0,
        <<"has_audio">> => true,
        <<"height">> => 4,
        <<"width">> => 8
    },
    Media = #{
        <<"audio">> => #{<<"start_seconds">> => 0.0},
        <<"frames">> => [#{<<"timestamp_seconds">> => 0.5}],
        <<"prompt_cache_breakpoint">> => #{<<"mode">> => <<"explicit">>}
    },
    Call = #{
        <<"id">> => <<"video_fixture">>,
        <<"call_id">> => <<"call_fixture">>,
        <<"execution">> => <<"server">>
    },
    MetadataCall = Call#{<<"type">> => <<"video_metadata_call">>},
    MetadataOutput = Call#{
        <<"type">> => <<"video_metadata_call_output">>, <<"output">> => Metadata
    },
    ReadCall = Call#{
        <<"type">> => <<"video_read_call">>,
        <<"status">> => <<"completed">>,
        <<"frames">> => #{<<"fps">> => 1.0}
    },
    ReadOutput = Call#{<<"type">> => <<"video_read_call_output">>, <<"status">> => <<"completed">>},
    Items = [
        MetadataCall,
        MetadataOutput,
        ReadCall,
        ReadOutput#{<<"output">> => Media},
        MetadataOutput#{<<"output">> => <<"synthetic diagnostic">>},
        ReadOutput#{<<"output">> => <<"synthetic diagnostic">>},
        ReadOutput#{<<"output">> => null},
        ReadOutput
    ],
    Response = #{
        <<"id">> => <<"resp_fixture">>,
        <<"object">> => <<"response">>,
        <<"status">> => <<"completed">>,
        <<"output">> => Items
    },
    lists:foreach(
        fun({Module, Mode, Query}) ->
            lists:foreach(
                fun(Kind) ->
                    execution_exchange(
                        Module,
                        create,
                        Kind,
                        Mode,
                        <<"/v1/responses">>,
                        Query,
                        #{input => <<"fixture">>},
                        #{<<"input">> => <<"fixture">>},
                        Response
                    )
                end,
                [normal, raw, body]
            ),
            {ok, Value} = openai_response:construct(Response, Mode),
            InputItem = maps:without([<<"id">>, <<"execution">>], MetadataOutput),
            {ok, Replay} = openai_response:construct(
                Response#{<<"instructions">> => [InputItem]}, Mode
            ),
            [Projected] = maps:get(
                <<"instructions">>, openai_response:to_map(Replay, #{exclude_unset => false})
            ),
            ?assertMatch(
                #{
                    <<"id">> := null,
                    <<"execution">> := null,
                    <<"output">> := #{<<"source_fps">> := null}
                },
                Projected
            ),
            [
                ActualMetadataCall,
                ActualMetadataOutput,
                ActualRead,
                ActualOutput,
                MetadataText,
                ReadText,
                NullOutput,
                MissingOutput
            ] = maps:get(
                <<"output">>,
                openai_response:to_map(Value, #{exclude_unset => false})
            ),
            ?assertEqual(
                item_agent_default(Mode, MetadataCall#{
                    <<"file_id">> => null, <<"video_id">> => null
                }),
                ActualMetadataCall
            ),
            ?assertEqual(
                item_agent_default(Mode, MetadataOutput#{
                    <<"output">> => Metadata#{<<"source_fps">> => null}
                }),
                ActualMetadataOutput
            ),
            ExpectedRead = maps:merge(
                #{
                    <<"compression">> => null,
                    <<"end_seconds">> => null,
                    <<"file_id">> => null,
                    <<"modalities">> => null,
                    <<"start_seconds">> => null,
                    <<"video_id">> => null
                },
                ReadCall
            ),
            ?assertEqual(
                item_agent_default(Mode, ExpectedRead#{
                    <<"frames">> => #{<<"fps">> => 1.0, <<"crop">> => null, <<"size">> => null}
                }),
                ActualRead
            ),
            ExpectedMedia = #{
                <<"audio">> => #{<<"start_seconds">> => 0.0, <<"audio_url">> => null},
                <<"frames">> => [#{<<"timestamp_seconds">> => 0.5, <<"image_url">> => null}],
                <<"prompt_cache_breakpoint">> => #{<<"mode">> => <<"explicit">>, <<"ttl">> => null}
            },
            ?assertEqual(
                item_agent_default(Mode, ReadOutput#{<<"output">> => ExpectedMedia}), ActualOutput
            ),
            ?assertEqual(
                item_agent_default(Mode, MetadataOutput#{<<"output">> => <<"synthetic diagnostic">>}),
                MetadataText
            ),
            ?assertEqual(
                item_agent_default(Mode, ReadOutput#{<<"output">> => <<"synthetic diagnostic">>}),
                ReadText
            ),
            ?assertEqual(item_agent_default(Mode, ReadOutput#{<<"output">> => null}), NullOutput),
            ?assertEqual(NullOutput, MissingOutput)
        end,
        [
            {openai_responses, responses, <<>>},
            {openai_beta_responses, beta_responses_create, <<"beta=true">>}
        ]
    ).

-doc "Clock calls, outputs, reminders and reasoning deadlines retain their own casts/defaults in stable/Beta public HTTP responses.".
clock_output_models(_) ->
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
    Response = #{
        <<"id">> => <<"resp_fixture">>,
        <<"object">> => <<"response">>,
        <<"status">> => <<"completed">>,
        <<"output">> => Items
    },
    lists:foreach(
        fun({Module, Mode, Query}) ->
            lists:foreach(
                fun(Kind) ->
                    execution_exchange(
                        Module,
                        create,
                        Kind,
                        Mode,
                        <<"/v1/responses">>,
                        Query,
                        #{input => <<"fixture">>},
                        #{<<"input">> => <<"fixture">>},
                        Response
                    )
                end,
                [normal, raw, body]
            ),
            {ok, Value} = openai_response:construct(Response, Mode),
            ?assertEqual(
                [item_agent_default(Mode, Item) || Item <- Items],
                maps:get(<<"output">>, openai_response:to_map(Value, #{exclude_unset => false}))
            )
        end,
        [
            {openai_responses, responses, <<>>},
            {openai_beta_responses, beta_responses_create, <<"beta=true">>}
        ]
    ).

item_agent_default(beta_responses_create, Item) ->
    Item#{<<"agent">> => maps:get(<<"agent">>, Item, null)};
item_agent_default(_, Item) ->
    Item.

-doc "Clock/video-read tool discriminators survive public stable/Beta HTTP requests and every response mode without unrelated function-tool defaults.".
clock_video_tools(_) ->
    Tools = [
        #{<<"type">> => <<"clock">>},
        #{<<"type">> => <<"video_read">>, <<"execution">> => <<"client">>},
        #{<<"type">> => <<"video_read">>, <<"execution">> => <<"server">>}
    ],
    Response = #{
        <<"id">> => <<"resp_fixture">>,
        <<"object">> => <<"response">>,
        <<"status">> => <<"completed">>,
        <<"output">> => [],
        <<"tools">> => Tools
    },
    lists:foreach(
        fun({Module, Mode, Query}) ->
            lists:foreach(
                fun(Kind) ->
                    execution_exchange(
                        Module,
                        create,
                        Kind,
                        Mode,
                        <<"/v1/responses">>,
                        Query,
                        #{tools => Tools},
                        #{<<"tools">> => Tools},
                        Response
                    )
                end,
                [normal, raw, body]
            ),
            {ok, Value} = openai_response:construct(Response, Mode),
            ?assertEqual(
                Tools,
                maps:get(<<"tools">>, openai_response:to_map(Value, #{exclude_unset => false}))
            )
        end,
        [
            {openai_responses, responses, <<>>},
            {openai_beta_responses, beta_responses_create, <<"beta=true">>}
        ]
    ).

-doc "Tool-audio output models retain typed format/cache defaults through stable/Beta function/custom unions.".
tool_audio_models(_) ->
    lists:foreach(
        fun(Audio) ->
            lists:foreach(
                fun(Type) ->
                    Item = #{
                        <<"id">> => <<"item_fixture">>,
                        <<"call_id">> => <<"call_fixture">>,
                        <<"type">> => Type,
                        <<"output">> => [Audio]
                    },
                    lists:foreach(
                        fun(Mode) ->
                            {ok, Response} = openai_response:construct(
                                #{<<"output">> => [Item]}, Mode
                            ),
                            Options = #{exclude_unset => false},
                            Map = openai_response:to_map(Response, Options),
                            [ParsedItem] = maps:get(<<"output">>, Map),
                            [ParsedAudio] = maps:get(<<"output">>, ParsedItem),
                            ExpectedFormat =
                                case maps:get(<<"format">>, Audio, null) of
                                    null ->
                                        null;
                                    Format ->
                                        Format#{
                                            <<"sample_rate">> => maps:get(
                                                <<"sample_rate">>, Format, null
                                            )
                                        }
                                end,
                            ExpectedBreakpoint =
                                case maps:get(<<"prompt_cache_breakpoint">>, Audio, null) of
                                    null ->
                                        null;
                                    Breakpoint ->
                                        Breakpoint#{
                                            <<"ttl">> => maps:get(<<"ttl">>, Breakpoint, null)
                                        }
                                end,
                            ?assertEqual(
                                #{
                                    <<"type">> => <<"input_audio">>,
                                    <<"audio_url">> => maps:get(<<"audio_url">>, Audio, null),
                                    <<"file_id">> => maps:get(<<"file_id">>, Audio, null),
                                    <<"format">> => ExpectedFormat,
                                    <<"prompt_cache_breakpoint">> => ExpectedBreakpoint
                                },
                                ParsedAudio
                            ),
                            ?assertEqual(
                                Map, json:decode(openai_response:to_json(Response, Options))
                            ),
                            ?assertEqual(Map, openai_response:to_map(Response, Options))
                        end,
                        [responses, beta_responses_create]
                    )
                end,
                [<<"function_call_output">>, <<"custom_tool_call_output">>]
            )
        end,
        [
            #{<<"type">> => <<"input_audio">>, <<"file_id">> => <<"file_fixture">>},
            #{
                <<"type">> => <<"input_audio">>,
                <<"file_id">> => <<"file_fixture">>,
                <<"format">> => #{<<"type">> => <<"audio/pcm">>},
                <<"prompt_cache_breakpoint">> => #{<<"mode">> => <<"explicit">>}
            },
            #{
                <<"type">> => <<"input_audio">>,
                <<"file_id">> => <<"file_fixture">>,
                <<"format">> => #{<<"type">> => <<"audio/pcm">>, <<"sample_rate">> => 16000},
                <<"prompt_cache_breakpoint">> => #{
                    <<"mode">> => <<"explicit">>, <<"ttl">> => <<"30m">>
                }
            }
        ]
    ).

-doc "Comparison filter integers retain their distinct union branch in native and JSON projections.".
comparison_filter_numbers(_) ->
    lists:foreach(
        fun(Value) ->
            Filter = #{<<"type">> => <<"eq">>, <<"key">> => <<"fixture">>, <<"value">> => Value},
            Tool = #{
                <<"type">> => <<"file_search">>,
                <<"vector_store_ids">> => [],
                <<"filters">> => Filter
            },
            lists:foreach(
                fun(Mode) ->
                    {ok, Response} = openai_response:construct(#{<<"tools">> => [Tool]}, Mode),
                    lists:foreach(
                        fun(Options) ->
                            [ParsedTool] = maps:get(
                                <<"tools">>, openai_response:to_map(Response, Options)
                            ),
                            ?assertEqual(
                                Value, maps:get(<<"value">>, maps:get(<<"filters">>, ParsedTool))
                            ),
                            [JsonTool] = maps:get(
                                <<"tools">>, json:decode(openai_response:to_json(Response, Options))
                            ),
                            ?assertEqual(
                                Value, maps:get(<<"value">>, maps:get(<<"filters">>, JsonTool))
                            )
                        end,
                        [#{}, #{exclude_unset => false}]
                    )
                end,
                [responses, beta_responses_create]
            )
        end,
        [1, 9007199254740993, 1.25, true, <<"1">>, [1, 1.25, <<"1">>]]
    ).

-doc "Stable/Beta web-search settings apply nested omission without changing null or empty content selections.".
web_search_settings(_) ->
    Response = #{
        <<"id">> => <<"resp_fixture">>,
        <<"object">> => <<"response">>,
        <<"output">> => [],
        <<"status">> => <<"completed">>
    },
    lists:foreach(
        fun(Kind) ->
            lists:foreach(
                fun({Module, Mode, Query}) ->
                    lists:foreach(
                        fun({Settings, ExpectedSettings, ContentTypes}) ->
                            Tool = #{
                                <<"type">> => <<"web_search">>,
                                <<"image_settings">> => Settings,
                                <<"search_content_types">> => ContentTypes
                            },
                            ExpectedTool = Tool#{<<"image_settings">> => ExpectedSettings},
                            execution_exchange(
                                Module,
                                create,
                                Kind,
                                Mode,
                                <<"/v1/responses">>,
                                Query,
                                #{tools => [Tool]},
                                #{<<"tools">> => [ExpectedTool]},
                                Response
                            )
                        end,
                        [
                            {
                                #{<<"caption">> => true, <<"max_results">> => omit},
                                #{<<"caption">> => true},
                                [<<"text">>, <<"image">>]
                            },
                            {
                                #{<<"caption">> => null, <<"max_results">> => 0},
                                #{<<"caption">> => null, <<"max_results">> => 0},
                                []
                            }
                        ]
                    )
                end,
                [
                    {openai_responses, responses, <<>>},
                    {openai_beta_responses, beta_responses_create, <<"beta=true">>}
                ]
            )
        end,
        [normal, raw, body]
    ).

-doc "HTTP configuration-update strict rejects wire coercion; raw/Body preserve bytes and release permits the next request.".
configuration_strict(_) ->
    lists:foreach(
        fun(Strict) ->
            Format0 = #{
                <<"type">> => <<"json_schema">>, <<"name">> => <<"fixture">>, <<"schema">> => #{}
            },
            Format =
                case Strict of
                    missing -> Format0;
                    _ -> Format0#{<<"strict">> => Strict}
                end,
            Data = #{
                <<"id">> => <<"resp_fixture">>,
                <<"object">> => <<"response">>,
                <<"output">> => [
                    #{
                        <<"id">> => <<"config_fixture">>,
                        <<"type">> => <<"configuration_update">>,
                        <<"text">> => #{<<"format">> => Format}
                    }
                ]
            },
            Bytes = iolist_to_binary(json:encode(Data)),
            Valid = Strict =:= missing orelse Strict =:= null orelse is_boolean(Strict),
            lists:foreach(
                fun(Kind) ->
                    with_routes(
                        #{
                            <<"/v1/responses">> => [step(200, Bytes)],
                            <<"/v1/models">> => [step(200, <<"{\"data\":[]}">>)]
                        },
                        #{},
                        fun(Client) ->
                            Options =
                                case Kind of
                                    normal -> #{};
                                    _ -> #{response_mode => {Kind, responses}}
                                end,
                            Result = openai_responses:create(
                                Client, #{model => <<"fixture">>, input => <<"fixture">>}, Options
                            ),
                            _ = observed(),
                            Parsed =
                                case {Kind, Result} of
                                    {normal, Value} ->
                                        Value;
                                    {raw, {ok, Raw}} ->
                                        ?assertEqual(Bytes, openai_response:body(Raw)),
                                        First = openai_response:parse(Raw),
                                        ?assertEqual(First, openai_response:parse(Raw)),
                                        First;
                                    {body, {ok, Body}} ->
                                        try
                                            First = openai_body:parse(Body),
                                            ?assertEqual(First, openai_body:parse(Body)),
                                            First
                                        after
                                            ok = openai_body:release(Body)
                                        end
                                end,
                            case {Valid, Parsed} of
                                {true, {ok, Response}} ->
                                    ?assertEqual(Data, openai_response:to_map(Response));
                                {false, _} ->
                                    ?assertMatch({error, #{kind := invalid_response}}, Parsed)
                            end,
                            ?assertEqual(
                                {ok, #{<<"data">> => []}},
                                openai:get(Client, <<"/models">>, #{response_mode => json})
                            ),
                            _ = observed()
                        end
                    )
                end,
                [normal, raw, body]
            )
        end,
        [missing, null, true, false, 1, <<"true">>, [], #{}]
    ).

-doc "Stable/Beta background/storage options and compact reasoning/tools retain omission across normal/raw/Body.".
execution_options(_) ->
    Response = #{
        <<"id">> => <<"resp_fixture">>,
        <<"object">> => <<"response">>,
        <<"output">> => [],
        <<"status">> => <<"completed">>
    },
    Compacted = #{
        <<"id">> => <<"cmp_fixture">>,
        <<"object">> => <<"response.compaction">>,
        <<"output">> => [],
        <<"created_at">> => 1
    },
    Reasoning = #{
        <<"effort">> => omit,
        <<"experimental">> => #{
            <<"persistent">> => #{<<"deadline">> => <<"24h">>, <<"absent">> => omit}
        }
    },
    ReasoningWire = #{<<"experimental">> => #{<<"persistent">> => #{<<"deadline">> => <<"24h">>}}},
    Tool = #{
        <<"type">> => <<"function">>,
        <<"name">> => <<"fixture">>,
        <<"parameters">> => #{<<"type">> => <<"object">>},
        <<"description">> => omit
    },
    ToolWire = maps:remove(<<"description">>, Tool),
    lists:foreach(
        fun(Kind) ->
            lists:foreach(
                fun({Module, CreateMode, CompactMode, Query}) ->
                    lists:foreach(
                        fun({Background, Storage, Extra}) ->
                            Params = #{
                                background => true,
                                background_options => Background,
                                storage_routing => Storage
                            },
                            Expected = maps:merge(#{<<"background">> => true}, Extra),
                            execution_exchange(
                                Module,
                                create,
                                Kind,
                                CreateMode,
                                <<"/v1/responses">>,
                                Query,
                                Params,
                                Expected,
                                Response
                            )
                        end,
                        [
                            {
                                #{
                                    <<"completion_window">> => <<"2h">>,
                                    <<"continuation_id">> => omit
                                },
                                #{<<"routing_key">> => null, <<"absent">> => omit},
                                #{
                                    <<"background_options">> => #{
                                        <<"completion_window">> => <<"2h">>
                                    },
                                    <<"storage_routing">> => #{<<"routing_key">> => null}
                                }
                            },
                            {omit, null, #{<<"storage_routing">> => null}},
                            {undefined, omit, #{}}
                        ]
                    ),
                    execution_exchange(
                        Module,
                        compact,
                        Kind,
                        CompactMode,
                        <<"/v1/responses/compact">>,
                        Query,
                        #{
                            model => <<"model_fixture">>,
                            reasoning => Reasoning,
                            safety_identifier => <<"user_fixture">>,
                            tools => [Tool]
                        },
                        #{
                            <<"model">> => <<"model_fixture">>,
                            <<"reasoning">> => ReasoningWire,
                            <<"safety_identifier">> => <<"user_fixture">>,
                            <<"tools">> => [ToolWire]
                        },
                        Compacted
                    )
                end,
                [
                    {openai_responses, responses, compaction, <<>>},
                    {openai_beta_responses, beta_responses_create, beta_responses_compact,
                        <<"beta=true">>}
                ]
            )
        end,
        [normal, raw, body]
    ).

execution_exchange(Module, Function, Kind, Mode, Path, Query, Params, Expected, Response) ->
    with_routes(#{Path => [step(200, json:encode(Response))]}, #{}, fun(Client) ->
        Options =
            case Kind of
                normal -> #{};
                _ -> #{response_mode => {Kind, Mode}}
            end,
        {ok, Container} = apply(Module, Function, [Client, Params, Options]),
        Info = observed(),
        ?assertEqual(<<"POST">>, maps:get(method, Info)),
        ?assertEqual(Path, maps:get(path, Info)),
        ?assertEqual(Query, maps:get(query, Info)),
        ?assertEqual(<<"application/json">>, maps:get(<<"content-type">>, maps:get(headers, Info))),
        ?assertEqual(Expected, json:decode(maps:get(body, Info))),
        try
            Parsed =
                case Kind of
                    normal ->
                        Container;
                    raw ->
                        {ok, Value} = openai_response:parse(Container),
                        ?assertEqual({ok, Value}, openai_response:parse(Container)),
                        Value;
                    body ->
                        {ok, Value} = openai_body:parse(Container),
                        ?assertEqual({ok, Value}, openai_body:parse(Container)),
                        Value
                end,
            ?assertEqual(<<"local-operation-id">>, openai_response:request_id(Parsed)),
            ?assertEqual(Response, openai_response:to_map(Parsed))
        after
            case Kind of
                body -> ok = openai_body:release(Container);
                _ -> ok
            end
        end
    end).

cancel_path(_) ->
    ID = <<"a/b %雪?#"/utf8>>,
    {ok, Segment} = openai_request:escape_path_segment(ID),
    Path = <<"/v1/responses/", Segment/binary, "/cancel">>,
    with_routes(#{Path => [step(200, response(<<"cancelled">>))]}, #{}, fun(C) ->
        {ok, R} = openai_responses:cancel(C, ID),
        I = observed(),
        ?assertEqual(<<"POST">>, maps:get(method, I)),
        ?assertEqual(Path, maps:get(path, I)),
        ?assertEqual(<<>>, maps:get(body, I)),
        ?assertEqual(<<"Bearer fake-test-key">>, maps:get(authorization, I)),
        ?assertEqual(<<"application/json">>, maps:get(<<"content-type">>, maps:get(headers, I))),
        ?assertEqual(<<"cancelled">>, maps:get(<<"status">>, openai_response:to_map(R)))
    end).

cancel_outcomes(_) ->
    States = [<<"queued">>, <<"in_progress">>, <<"cancelled">>, <<"completed">>],
    Steps = [step(200, response(S)) || S <- States] ++ [step(200, response(<<"cancelled">>))],
    with_routes(#{<<"/v1/responses/id/cancel">> => Steps}, #{}, fun(C) ->
        lists:foreach(
            fun(S) ->
                {ok, R} = openai_responses:cancel(C, <<"id">>, #{
                    extra_body => #{<<"reason">> => null}
                }),
                ?assertEqual(#{<<"reason">> => null}, sent_body()),
                ?assertEqual(S, maps:get(<<"status">>, openai_response:to_map(R)))
            end,
            States
        ),
        {ok, Raw} = openai_responses:cancel(C, <<"id">>, #{response_mode => {raw, responses}}),
        _ = observed(),
        {ok, P} = openai_response:parse(Raw),
        ?assertEqual(<<"cancelled">>, maps:get(<<"status">>, openai_response:to_map(P)))
    end).

compact_parameters(_) ->
    Params = #{
        model => null,
        image => #{<<"context_compression">> => <<"auto">>},
        input => [#{<<"role">> => <<"user">>, <<"content">> => <<"Hi 雪"/utf8>>}],
        instructions => null,
        previous_response_id => null,
        prompt_cache_key => <<"key">>,
        prompt_cache_options => #{<<"mode">> => <<"explicit">>, <<"ttl">> => <<"30m">>},
        prompt_cache_retention => <<"in_memory">>,
        service_tier => <<"default">>
    },
    with_routes(
        #{<<"/v1/responses/compact">> => [step(200, compact()), step(200, compact())]},
        #{},
        fun(C) ->
            {ok, R} = openai_responses:compact(C, Params),
            ?assertEqual(
                maps:from_list([{atom_to_binary(K), V} || {K, V} <- maps:to_list(Params)]),
                sent_body()
            ),
            ?assertMatch({error, #{kind := invalid_argument}}, openai_response:output_text(R)),
            {ok, _} = openai_responses:compact(C, #{
                model => <<"m">>,
                instructions => omit,
                input => undefined,
                image => #{<<"context_compression">> => omit}
            }),
            ?assertEqual(#{<<"model">> => <<"m">>, <<"image">> => #{}}, sent_body())
        end
    ).

-doc "Stable/Beta input-token counting transforms persistent reasoning without inference, preserving null and nested omission in all modes.".
count_persistent_reasoning(_) ->
    Response = json:decode(count()),
    lists:foreach(
        fun({Module, Mode, Query}) ->
            lists:foreach(
                fun(Kind) ->
                    lists:foreach(
                        fun({Params, Expected}) ->
                            execution_exchange(
                                Module,
                                count,
                                Kind,
                                Mode,
                                <<"/v1/responses/input_tokens">>,
                                Query,
                                Params,
                                Expected,
                                Response
                            )
                        end,
                        [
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
                            },
                            {#{reasoning => #{<<"experimental">> => omit}}, #{
                                <<"reasoning">> => #{}
                            }},
                            {#{reasoning => null}, #{<<"reasoning">> => null}}
                        ]
                    )
                end,
                [normal, raw, body]
            )
        end,
        [
            {openai_responses_input_tokens, input_token_count, <<>>},
            {openai_beta_responses_input_tokens, beta_responses_input_tokens_count, <<"beta=true">>}
        ]
    ).

count_parameters(_) ->
    Params = #{
        conversation => <<"conversation">>,
        input => <<"Hi 雪"/utf8>>,
        instructions => null,
        model => null,
        parallel_tool_calls => false,
        personality => <<"custom">>,
        previous_response_id => null,
        reasoning => #{<<"effort">> => <<"none">>},
        text => #{<<"format">> => #{<<"type">> => <<"text">>}},
        tool_choice => <<"none">>,
        tools => [],
        truncation => <<"disabled">>
    },
    with_routes(
        #{<<"/v1/responses/input_tokens">> => [step(200, count()), step(200, count())]},
        #{},
        fun(C) ->
            {ok, R} = openai_responses_input_tokens:count(C, Params),
            ?assertEqual(
                maps:from_list([{atom_to_binary(K), V} || {K, V} <- maps:to_list(Params)]),
                sent_body()
            ),
            ?assertEqual(json:decode(count()), openai_response:to_map(R)),
            ?assertMatch({error, #{kind := invalid_argument}}, openai_response:output_text(R)),
            {ok, _} = openai_responses_input_tokens:count(C, #{}),
            ?assertEqual(#{}, sent_body())
        end
    ).

precedence(_) ->
    Routes = #{
        <<"/v1/responses/compact">> => [step(200, compact())],
        <<"/v1/responses/input_tokens">> => [step(200, count())]
    },
    with_routes(
        Routes,
        #{
            default_query => #{<<"q">> => <<"client">>, <<"keep">> => 1},
            default_headers => [{<<"X-Choice">>, <<"client">>}]
        },
        fun(C) ->
            O = #{
                extra_body => #{
                    <<"model">> => null,
                    <<"instructions">> => omit,
                    <<"custom">> => #{<<"null">> => null}
                },
                extra_query => [{<<"q">>, <<"a">>}, {<<"q">>, <<"b">>}],
                extra_headers => [{<<"x-choice">>, <<"request">>}]
            },
            {ok, _} = openai_responses:compact(
                C, #{model => <<"named">>, instructions => <<"named">>}, O
            ),
            I = observed(),
            ?assertEqual(
                #{<<"model">> => null, <<"custom">> => #{<<"null">> => null}},
                json:decode(maps:get(body, I))
            ),
            ?assertEqual(<<"keep=1&q=a&q=b">>, maps:get(query, I)),
            ?assertEqual(<<"request">>, maps:get(<<"x-choice">>, maps:get(headers, I))),
            {ok, _} = openai_responses_input_tokens:count(
                C,
                #{input => <<"named">>},
                #{
                    extra_body => #{<<"input">> => null, <<"nested">> => [null]},
                    extra_query => #{<<"q">> => null}
                }
            ),
            J = observed(),
            ?assertEqual(
                #{<<"input">> => null, <<"nested">> => [null]}, json:decode(maps:get(body, J))
            ),
            ?assertEqual(<<"keep=1">>, maps:get(query, J))
        end
    ).

invalid(_) ->
    Parent = self(),
    Provider = fun() ->
        Parent ! called_provider,
        <<"fake">>
    end,
    %% Decode external shapes to exercise public error boundaries without opaque/type bypasses.
    Bad = json:decode(<<"{\"params\":[],\"model\":42,\"option\":\"bad\",\"mode\":\"responses\"}">>),
    with_routes(#{}, #{api_key => Provider}, fun(C) ->
        Calls = [
            fun() ->
                openai_responses:compact(C, external(maps:get(<<"params">>, Bad)))
            end,
            fun() ->
                openai_responses:compact(C, external(json:decode(<<"{}">>)))
            end,
            fun() ->
                openai_responses:compact(C, #{model => maps:get(<<"model">>, Bad)})
            end,
            fun() ->
                openai_responses:cancel(C, <<>>)
            end,
            fun() ->
                openai_responses:cancel(C, <<"..">>)
            end,
            fun() ->
                openai_responses_input_tokens:count(
                    C,
                    #{},
                    external(json:decode(<<"{\"response_mode\":\"responses\"}">>))
                )
            end,
            fun() ->
                openai_responses_input_tokens:count(
                    C,
                    maps:put(<<"model">>, <<"conflict">>, external(json:decode(<<"{}">>)))
                )
            end,
            fun() ->
                openai_responses_input_tokens:count(
                    C,
                    #{model => <<"m">>},
                    #{extra_body => #{<<"unknown">> => omit, <<"array">> => [omit]}}
                )
            end
        ],
        lists:foreach(
            fun(Call) ->
                ?assertMatch({error, #{kind := _}}, Call())
            end,
            Calls
        ),
        receive
            called_provider -> error(unexpected_provider)
        after 0 -> ok
        end,
        receive
            {fixture_request, _, _} -> error(unexpected_request)
        after 0 -> ok
        end
    end).

model_presence(_) ->
    with_routes(
        #{
            <<"/v1/responses/compact">> => [step(200, compact())],
            <<"/v1/responses/input_tokens">> => [step(200, count())]
        },
        #{},
        fun(C) ->
            {ok, R} = openai_responses:compact(C, #{model => null}),
            _ = observed(),
            D = openai_response:to_map(R),
            ?assertNot(maps:is_key(<<"image">>, D)),
            Defaults = openai_response:to_map(R, #{exclude_unset => false}),
            ?assertEqual(null, maps:get(<<"image">>, Defaults)),
            [Item] = maps:get(<<"output">>, Defaults),
            ?assertEqual(null, maps:get(<<"created_by">>, Item)),
            ?assertEqual(
                Defaults, json:decode(openai_response:to_json(R, #{exclude_unset => false}))
            ),
            Excluded = openai_response:to_map(R, #{exclude_unset => false, exclude_null => true}),
            ?assertNot(maps:is_key(<<"image">>, Excluded)),
            ?assertMatch(
                {error, #{kind := unsupported_option}},
                openai_response:to_map(R, external(json:decode(<<"{\"unknown\":true}">>)))
            ),
            {ok, N} = openai_responses_input_tokens:count(C, #{}),
            _ = observed(),
            ?assertEqual(
                json:decode(count()), openai_response:to_map(N, #{exclude_unset => false})
            ),
            ?assertEqual(json:decode(count()), json:decode(openai_response:to_json(N))),
            ?assertNot(maps:is_key(<<"request_id">>, openai_response:to_map(N)))
        end
    ).

opaque_unions(Config) ->
    D = (json:decode(compact()))#{
        <<"extra">> => null,
        <<"output">> => [#{<<"role">> => <<"user">>, <<"content">> => <<"retained">>}]
    },
    with_routes(#{<<"/v1/responses/compact">> => [step(200, json:encode(D))]}, #{}, fun(C) ->
        {ok, R} = openai_responses:compact(C, #{model => <<"m">>}),
        _ = observed(),
        ?assertEqual(D, openai_response:to_map(R)),
        {ok, ExpectedBytes} = file:read_file(
            filename:join(proplists:get_value(data_dir, Config), "opaque-defaults.pinned.json")
        ),
        ?assertEqual(
            json:decode(ExpectedBytes), openai_response:to_map(R, #{exclude_unset => false})
        )
    end).

raw_values(_) ->
    with_routes(
        #{
            <<"/v1/responses/compact">> => [step(200, compact())],
            <<"/v1/responses/input_tokens">> => [step(200, count())]
        },
        #{},
        fun(C) ->
            {ok, A} = openai_responses:compact(C, #{model => <<"m">>}, #{
                response_mode => {raw, compaction}
            }),
            _ = observed(),
            {ok, B} = openai_responses_input_tokens:count(C, #{}, #{
                response_mode => {raw, input_token_count}
            }),
            _ = observed(),
            ok = openai:close(C),
            lists:foreach(
                fun({Raw, Bytes}) ->
                    ?assertEqual(Bytes, openai_response:body(Raw)),
                    ?assertEqual(<<"local-operation-id">>, openai_response:request_id(Raw)),
                    ?assertMatch(#{status := 200}, openai_response:metadata(Raw)),
                    {ok, P} = openai_response:parse(Raw),
                    ?assertEqual({ok, P}, openai_response:parse(Raw)),
                    ?assertEqual(json:decode(Bytes), openai_response:to_map(P)),
                    ?assertMatch(
                        {error, #{kind := invalid_argument}}, openai_response:output_text(P)
                    )
                end,
                [{A, compact()}, {B, count()}]
            )
        end
    ).

errors(_) ->
    Err = <<"{\"error\":{\"message\":\"safe fixture\",\"type\":\"invalid_request_error\"}}">>,
    with_routes(
        #{
            <<"/v1/responses/id/cancel">> => [step(400, Err)],
            <<"/v1/responses/compact">> => [step(401, Err), step(200, <<>>)],
            <<"/v1/responses/input_tokens">> => [step(500, Err), step(200, <<"not JSON">>)]
        },
        #{},
        fun(C) ->
            ?assertMatch(
                {error, #{kind := bad_request, raw_body := Err}},
                openai_responses:cancel(C, <<"id">>, #{response_mode => {raw, responses}})
            ),
            _ = observed(),
            ?assertMatch(
                {error, #{kind := authentication_error}},
                openai_responses:compact(C, #{model => <<"m">>})
            ),
            _ = observed(),
            ?assertMatch(
                {error, #{kind := invalid_response}},
                openai_responses:compact(C, #{model => <<"m">>})
            ),
            _ = observed(),
            ?assertMatch(
                {error, #{kind := internal_server_error}},
                openai_responses_input_tokens:count(C, #{})
            ),
            _ = observed(),
            {ok, R} = openai_responses_input_tokens:count(C, #{}, #{
                response_mode => {raw, input_token_count}
            }),
            _ = observed(),
            ?assertEqual(<<"not JSON">>, openai_response:body(R)),
            ?assertMatch({error, #{kind := invalid_response}}, openai_response:parse(R))
        end
    ).

captured_values(Config) ->
    Dir = proplists:get_value(data_dir, Config),
    {ok, A} = file:read_file(filename:join(Dir, "compact.body.json")),
    {ok, B} = file:read_file(filename:join(Dir, "count.body.json")),
    {ok, Cancel} = file:read_file(filename:join(Dir, "cancel.body.json")),
    with_routes(
        #{
            <<"/v1/responses/compact">> => [step(200, A)],
            <<"/v1/responses/input_tokens">> => [step(200, B)],
            <<"/v1/responses/resp_fixture/cancel">> => [step(200, Cancel)]
        },
        #{},
        fun(C) ->
            {ok, X} = openai_responses:compact(C, #{model => <<"gpt-6-luna">>}, #{
                response_mode => {raw, compaction}
            }),
            _ = observed(),
            {ok, Y} = openai_responses_input_tokens:count(C, #{}, #{
                response_mode => {raw, input_token_count}
            }),
            _ = observed(),
            {ok, Z} = openai_responses:cancel(C, <<"resp_fixture">>, #{
                response_mode => {raw, responses}
            }),
            _ = observed(),
            {ok, Cancelled} = openai_response:parse(Z),
            ?assertEqual(
                <<"cancelled">>, maps:get(<<"status">>, openai_response:to_map(Cancelled))
            ),
            lists:foreach(
                fun({Raw, Bytes, Name}) ->
                    ?assertEqual(Bytes, openai_response:body(Raw)),
                    {ok, P} = openai_response:parse(Raw),
                    {ok, ExpectedBytes} = file:read_file(
                        filename:join(Dir, Name ++ ".model.pinned.json")
                    ),
                    ?assertEqual(json:decode(ExpectedBytes), openai_response:to_map(P))
                end,
                [{X, A, "compact"}, {Y, B, "count"}, {Z, Cancel, "cancel"}]
            )
        end
    ).

retry_timeout(_) ->
    with_routes(
        #{
            <<"/v1/responses/compact">> => [step(500, <<"retry">>), step(200, compact())],
            <<"/v1/responses/input_tokens">> => [step(200, count())]
        },
        #{},
        fun(C) ->
            {ok, _} = openai_responses:compact(C, #{model => <<"m">>}, #{max_retries => 1}),
            A = observed(),
            B = observed(),
            ?assertEqual(maps:get(body, A), maps:get(body, B)),
            ?assertMatch(
                {error, #{kind := timeout}},
                openai_responses_input_tokens:count(C, #{}, #{total_timeout_ms => 0})
            ),
            {ok, _} = openai_responses_input_tokens:count(C, #{}),
            _ = observed()
        end
    ).

%% Fixed test-input vocabulary, never atoms derived from arbitrary external text.
external(Value) when is_map(Value) ->
    Names = #{<<"model">> => model, <<"response_mode">> => response_mode, <<"unknown">> => unknown},
    Modes = #{<<"responses">> => responses, <<"input_token_count">> => input_token_count},
    maps:from_list([{maps:get(K, Names), maps:get(V, Modes, V)} || {K, V} <- maps:to_list(Value)]);
external(Value) ->
    Value.

compact() ->
    <<"{\"id\":\"cmp_test\",\"created_at\":0,\"object\":\"response.compaction\",",
        "\"output\":[{\"id\":\"cmp_item\",\"type\":\"compaction\",\"encrypted_content\":\"opaque\"}],",
        "\"usage\":{\"input_tokens\":1,\"output_tokens\":1,\"total_tokens\":2,",
        "\"input_tokens_details\":{\"cached_tokens\":0,\"cache_write_tokens\":0},",
        "\"output_tokens_details\":{\"reasoning_tokens\":0}}}">>.

count() ->
    <<"{\"object\":\"response.input_tokens\",\"input_tokens\":5}">>.

response(Status) ->
    iolist_to_binary(
        json:encode(#{
            <<"id">> => <<"resp_test">>,
            <<"object">> => <<"response">>,
            <<"output">> => [],
            <<"status">> => Status
        })
    ).

step(Status, Body) ->
    #{
        response => #{
            status => Status,
            body => iolist_to_binary(Body),
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"local-operation-id">>,
                <<"retry-after-ms">> => <<"1">>
            }
        }
    }.

observed() ->
    receive
        {fixture_request, _, I} -> I
    after 3000 -> error(no_request)
    end.

sent_body() ->
    json:decode(maps:get(body, observed())).

with_routes(Routes, Options, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    try
        {ok, C} = openai:new(
            maps:merge(
                #{
                    api_key => <<"fake-test-key">>,
                    base_url => <<(maps:get(url, F))/binary, "v1">>,
                    tls => #{cacerts => maps:get(cacerts, F)},
                    trust_env => false,
                    max_retries => 0,
                    total_timeout_ms => 5000
                },
                Options
            )
        ),
        try
            Fun(C)
        after
            ok = openai:close(C)
        end,
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai_https_fixture:stop(F)
    end.
