%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_agents_resources_SUITE).

-moduledoc "Agents resource wire contracts, model graphs, streams, local callbacks and deterministic cleanup workflows.".

-include_lib("stdlib/include/assert.hrl").

-export([
    all/0, suite/0, init_per_testcase/2, end_per_testcase/2, methods/1, errors/1, invalid_ids/1
]).
-export([collection/1, callbacks/1, token_page/1, file_workflows/1, artifact_lookup/1]).
-export([model_graph/1, registration_race/1, collection_errors/1, capacity_cache/1]).
-export([parsed_results/1, file_failures/1, artifact_pages/1, observation_eof/1]).
-export([callback_failures/1]).
-export([required_arguments/1]).
-export([callback_modes/1]).
-export([failed_turn_boundary/1, input_idempotency/1]).
-export([store_methods/1, store_pages/1, store_validation/1]).
-export([configuration_fields/1]).
-export([store_tool_models/1]).

all() ->
    [
        methods,
        errors,
        invalid_ids,
        collection,
        callbacks,
        token_page,
        file_workflows,
        artifact_lookup,
        model_graph,
        registration_race,
        collection_errors,
        capacity_cache,
        parsed_results,
        file_failures,
        artifact_pages,
        observation_eof,
        callback_failures,
        required_arguments,
        callback_modes,
        failed_turn_boundary,
        input_idempotency,
        store_methods,
        store_pages,
        store_validation,
        configuration_fields,
        store_tool_models
    ].

suite() ->
    [{timetrap, {seconds, 900}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Config.

end_per_testcase(_, _) ->
    application:stop(openai).

rows(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "methods.json")
    ),
    json:decode(Bytes).

-doc "Every history/memory/note/outcome method checks actual wire data and repeated normal/raw/Body parsing, plus safe HTTP errors.".
store_methods(Config) ->
    lists:foreach(
        fun(Case) ->
            #{
                module := Module,
                function := Function,
                args := Args,
                method := Method,
                path := Path,
                query := Query,
                body := Body,
                result := Result,
                mode := Mode,
                page := IsPage
            } = Case,
            Response =
                case IsPage of
                    true -> #{<<"data">> => [Result], <<"has_more">> => false};
                    false -> Result
                end,
            Row = #{
                <<"request">> => #{<<"path">> => Path},
                <<"streaming">> => false,
                <<"mode">> => atom_to_binary(Mode),
                <<"body">> => iolist_to_binary(json:encode(Response)),
                <<"page">> =>
                    case IsPage of
                        true -> <<"cursor">>;
                        false -> null
                    end,
                <<"expected">> => Result
            },
            lists:foreach(
                fun(Kind) ->
                    with(Row, 200, fun(Client) ->
                        {ok, Container} = apply(
                            Module, Function, [Client] ++ Args ++ [options(Row, Kind)]
                        ),
                        store_wire(Method, Path, Query, Body),
                        try
                            Parsed = parse(Row, Kind, Container),
                            check(Row, Parsed),
                            ok = openai:close(Client),
                            check(Row, Parsed)
                        after
                            case Kind of
                                body -> ok = openai_body:release(Container);
                                _ -> ok
                            end
                        end
                    end),
                    with(Row, 403, fun(Client) ->
                        ?assertMatch(
                            {error, #{status := 403, request_id := <<"req_agent_fixture">>}},
                            apply(Module, Function, [Client] ++ Args ++ [options(Row, Kind)])
                        ),
                        store_wire(Method, Path, Query, Body)
                    end)
                end,
                [normal, raw, body]
            )
        end,
        store_cases(Config)
    ).

-doc "Every new list follows one explicit continuation; token lists additionally recover from an empty has_more=true page.".
store_pages(Config) ->
    Cases = [Case || Case = #{page := true} <- store_cases(Config)],
    lists:foreach(
        fun(Case) ->
            #{
                module := Module,
                function := Function,
                args := Args,
                path := Path,
                query := Query,
                result := Result,
                token := Token
            } = Case,
            lists:foreach(
                fun(Kind) ->
                    lists:foreach(
                        fun(Empty) ->
                            First =
                                case Token of
                                    true ->
                                        #{
                                            <<"data">> =>
                                                case Empty of
                                                    true -> [];
                                                    false -> [Result]
                                                end,
                                            <<"has_more">> => true,
                                            <<"next">> => <<"cursor_fixture">>
                                        };
                                    false ->
                                        #{<<"data">> => [Result], <<"has_more">> => true}
                                end,
                            Last = #{<<"data">> => [Result], <<"has_more">> => false},
                            fixture(#{Path => [json_step(First), json_step(Last)]}, fun(Client) ->
                                Options =
                                    case Kind of
                                        normal -> #{};
                                        _ -> #{response_mode => {Kind, page}}
                                    end,
                                {ok, Container} = apply(
                                    Module, Function, [Client] ++ Args ++ [Options]
                                ),
                                store_wire(<<"GET">>, Path, Query, undefined),
                                Page = store_page(Kind, Container),
                                ?assertEqual(
                                    case Empty of
                                        true -> [];
                                        false -> [Result]
                                    end,
                                    [
                                        openai_response:to_map(Item)
                                     || Item <- openai_page:items(Page)
                                    ]
                                ),
                                ?assert(openai_page:has_next_page(Page)),
                                {ok, Next} = openai_page:get_next_page(Page),
                                Suffix =
                                    case Token of
                                        true -> <<"page=cursor_fixture">>;
                                        false -> <<"after=", (maps:get(<<"id">>, Result))/binary>>
                                    end,
                                store_wire(
                                    <<"GET">>, Path, <<Query/binary, "&", Suffix/binary>>, undefined
                                ),
                                ?assertEqual([Result], [
                                    openai_response:to_map(Item)
                                 || Item <- openai_page:items(Next)
                                ]),
                                ?assertNot(openai_page:has_next_page(Next))
                            end)
                        end,
                        case Token of
                            true -> [false, true];
                            false -> [false]
                        end
                    )
                end,
                [normal, raw, body]
            )
        end,
        Cases
    ).

-doc "Composite IDs, required note versions and unknown/duplicate parameter spellings fail before HTTP.".
store_validation(_) ->
    fixture(#{}, fun(Client) ->
        IDs = #{store_id => <<"store_fixture">>, note_id => <<"note_fixture">>},
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_beta_agents_memory_stores, retrieve, [Client, <<>>])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_beta_agents_history_stores, create, [Client, #{unknown => true}])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_beta_agents_memory_stores, create, [
                Client, #{name => <<"a">>, <<"name">> => <<"b">>}
            ])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_beta_agents_memory_stores_notes, create, [
                Client, <<"store_fixture">>, #{content => <<"missing path">>}
            ])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_beta_agents_memory_stores_notes, update, [
                Client, IDs, #{content => <<"missing revision">>}
            ])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_beta_agents_memory_stores_notes, delete, [Client, IDs, #{}])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_beta_agents_memory_stores_notes, retrieve, [
                Client, IDs#{extra => true}
            ])
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            boundary_call(openai_beta_agents_sessions_outcome_evaluations, retrieve, [Client, #{}])
        ),
        receive
            {fixture_request, _, _} -> error(unexpected_http)
        after 0 -> ok
        end
    end).

store_page(Kind, Container) ->
    try
        case Kind of
            normal ->
                Container;
            raw ->
                {ok, Page} = openai_response:parse(Container),
                ?assertEqual({ok, Page}, openai_response:parse(Container)),
                Page;
            body ->
                {ok, Page} = openai_body:parse(Container),
                ?assertEqual({ok, Page}, openai_body:parse(Container)),
                Page
        end
    after
        case Kind of
            body -> ok = openai_body:release(Container);
            _ -> ok
        end
    end.

store_wire(Method, Path, Query, Body) ->
    Info = observed(),
    ?assertEqual(Method, maps:get(method, Info)),
    ?assertEqual(Path, maps:get(path, Info)),
    ?assertEqual(query_values(Query), query_values(maps:get(query, Info))),
    ?assertEqual(<<"Bearer fake-agent_fixture">>, maps:get(authorization, Info)),
    ?assertEqual(<<"agents=v1">>, maps:get(<<"openai-beta">>, maps:get(headers, Info))),
    case Body of
        undefined -> ?assertEqual(<<>>, maps:get(body, Info));
        _ -> ?assertEqual(Body, json:decode(maps:get(body, Info)))
    end.

store_cases(Config) ->
    Store = #{
        <<"id">> => <<"store_fixture">>,
        <<"created_at">> => 1,
        <<"name">> => <<"fixture">>,
        <<"metadata">> => #{<<"label">> => <<"fixture">>}
    },
    StoreParams = #{name => <<"fixture">>, metadata => #{<<"label">> => <<"fixture">>}},
    StoreBody = #{<<"name">> => <<"fixture">>, <<"metadata">> => #{<<"label">> => <<"fixture">>}},
    Deleted = #{<<"id">> => <<"store_fixture">>, <<"deleted">> => true},
    NoteIDs = #{store_id => <<"store/fixture">>, note_id => <<"note/fixture">>},
    Note = #{
        <<"id">> => <<"note_fixture">>,
        <<"content">> => <<"fixture content">>,
        <<"path">> => <<"notes/fixture">>,
        <<"created_at">> => 1,
        <<"updated_at">> => 2,
        <<"revision">> => 1
    },
    NoteMetadata = maps:remove(<<"content">>, Note),
    Evaluation = #{
        <<"id">> => <<"evaluation_fixture">>,
        <<"iteration">> => 1,
        <<"session_id">> => <<"session_fixture">>,
        <<"outcome_id">> => <<"outcome_fixture">>,
        <<"turn_id">> => <<"turn_fixture">>,
        <<"status">> => <<"failed">>,
        <<"error">> => #{<<"code">> => <<"fixture_error">>, <<"message">> => <<"fixture failure">>},
        <<"usage">> => null
    },
    EvaluationIDs = #{session_id => <<"session/fixture">>, outcome_id => <<"outcome/fixture">>},
    SessionRow = hd([
        Row
     || Row <- rows(Config), maps:get(<<"name">>, Row) =:= <<"beta.agents.sessions.list">>
    ]),
    Session = maps:get(<<"expected">>, SessionRow),
    HistoryRoot = <<"/v1/agents/history_stores">>,
    MemoryRoot = <<"/v1/agents/memory_stores">>,
    NotesRoot = <<MemoryRoot/binary, "/store%2Ffixture/notes">>,
    EvaluationsRoot =
        <<"/v1/agents/sessions/session%2Ffixture/outcomes/outcome%2Ffixture/evaluations">>,
    Common = #{page => false, token => false, query => <<>>, body => undefined},
    Raw = [
        {openai_beta_agents_history_stores, create, [StoreParams], <<"POST">>, HistoryRoot,
            StoreBody, Store, beta_agents_history_store},
        {openai_beta_agents_history_stores, retrieve, [<<"store/fixture">>], <<"GET">>,
            <<HistoryRoot/binary, "/store%2Ffixture">>, undefined, Store,
            beta_agents_history_store},
        {openai_beta_agents_history_stores, update, [<<"store/fixture">>, StoreParams], <<"POST">>,
            <<HistoryRoot/binary, "/store%2Ffixture">>, StoreBody, Store,
            beta_agents_history_store},
        {openai_beta_agents_history_stores, delete, [<<"store/fixture">>], <<"DELETE">>,
            <<HistoryRoot/binary, "/store%2Ffixture">>, undefined, Deleted,
            beta_agents_history_store_deleted},
        {openai_beta_agents_memory_stores, create, [StoreParams], <<"POST">>, MemoryRoot, StoreBody,
            Store, beta_agents_memory_store},
        {openai_beta_agents_memory_stores, retrieve, [<<"store/fixture">>], <<"GET">>,
            <<MemoryRoot/binary, "/store%2Ffixture">>, undefined, Store, beta_agents_memory_store},
        {openai_beta_agents_memory_stores, update, [<<"store/fixture">>, StoreParams], <<"POST">>,
            <<MemoryRoot/binary, "/store%2Ffixture">>, StoreBody, Store, beta_agents_memory_store},
        {openai_beta_agents_memory_stores_notes, create,
            [<<"store/fixture">>, #{content => <<"fixture content">>, path => <<"notes/fixture">>}],
            <<"POST">>, NotesRoot,
            #{<<"content">> => <<"fixture content">>, <<"path">> => <<"notes/fixture">>}, Note,
            beta_agents_memory_note},
        {openai_beta_agents_memory_stores_notes, retrieve, [NoteIDs], <<"GET">>,
            <<NotesRoot/binary, "/note%2Ffixture">>, undefined, Note, beta_agents_memory_note},
        {openai_beta_agents_memory_stores_notes, update,
            [NoteIDs, #{content => <<"fixture content">>, expected_revision => 1}], <<"POST">>,
            <<NotesRoot/binary, "/note%2Ffixture">>,
            #{<<"content">> => <<"fixture content">>, <<"expected_revision">> => 1}, Note,
            beta_agents_memory_note},
        {openai_beta_agents_sessions_outcome_evaluations, retrieve,
            [EvaluationIDs#{evaluation_id => <<"evaluation/fixture">>}], <<"GET">>,
            <<EvaluationsRoot/binary, "/evaluation%2Ffixture">>, undefined, Evaluation,
            beta_agents_outcome_evaluation}
    ],
    [
        Common#{
            module => Module,
            function => Function,
            args => Args,
            method => Method,
            path => Path,
            body => Body,
            result => Result,
            mode => Mode
        }
     || {Module, Function, Args, Method, Path, Body, Result, Mode} <- Raw
    ] ++
        [
            Common#{
                module => openai_beta_agents_memory_stores_notes,
                function => delete,
                args => [NoteIDs, #{expected_revision => 1}],
                method => <<"DELETE">>,
                path => <<NotesRoot/binary, "/note%2Ffixture">>,
                query => <<"expected_revision=1">>,
                result => #{<<"id">> => <<"note_fixture">>, <<"deleted">> => true},
                mode => beta_agents_memory_note_deleted
            },
            Common#{
                module => openai_beta_agents_history_stores,
                function => list,
                args => [#{limit => 1}],
                method => <<"GET">>,
                path => HistoryRoot,
                query => <<"limit=1">>,
                result => Store,
                mode => beta_agents_history_stores_list,
                page => true,
                token => true
            },
            Common#{
                module => openai_beta_agents_memory_stores,
                function => list,
                args => [#{limit => 1}],
                method => <<"GET">>,
                path => MemoryRoot,
                query => <<"limit=1">>,
                result => Store,
                mode => beta_agents_memory_stores_list,
                page => true,
                token => true
            },
            Common#{
                module => openai_beta_agents_history_stores_sessions,
                function => list,
                args => [<<"store/fixture">>, #{limit => 1}],
                method => <<"GET">>,
                path => <<HistoryRoot/binary, "/store%2Ffixture/sessions">>,
                query => <<"limit=1">>,
                result => Session,
                mode => beta_agents_history_stores_sessions_list,
                page => true,
                token => true
            },
            Common#{
                module => openai_beta_agents_memory_stores_notes,
                function => list,
                args => [<<"store/fixture">>, #{limit => 1}],
                method => <<"GET">>,
                path => NotesRoot,
                query => <<"limit=1">>,
                result => NoteMetadata,
                mode => beta_agents_memory_notes_list,
                page => true
            },
            Common#{
                module => openai_beta_agents_sessions_outcome_evaluations,
                function => list,
                args => [EvaluationIDs, #{limit => 1, order => <<"asc">>}],
                method => <<"GET">>,
                path => EvaluationsRoot,
                query => <<"limit=1&order=asc">>,
                result => Evaluation,
                mode => beta_agents_outcome_evaluations_list,
                page => true
            }
        ].

-doc "History/memory tools use the correct request union and returned Agent/Session casts, including nullable defaults and persistent reasoning.".
store_tool_models(Config) ->
    Existing = rows(Config),
    AgentRow = hd([Row || Row <- Existing, maps:get(<<"name">>, Row) =:= <<"beta.agents.create">>]),
    SessionRow = hd([
        Row
     || Row <- Existing, maps:get(<<"name">>, Row) =:= <<"beta.agents.sessions.create">>
    ]),
    Tools = [
        #{<<"type">> => <<"memory">>, <<"store_id">> => omit},
        #{<<"type">> => <<"history">>},
        #{
            <<"type">> => <<"memory">>,
            <<"instructions">> => null,
            <<"memory_store_id">> => <<"memory_fixture">>,
            <<"store_id">> => <<"store_fixture">>
        }
    ],
    WireTools = [maps:remove(<<"store_id">>, hd(Tools)) | tl(Tools)],
    Agent = (maps:get(<<"expected">>, AgentRow))#{
        <<"tools">> => WireTools,
        <<"reasoning">> => #{<<"effort">> => <<"persistent">>}
    },
    InitialSession = maps:get(<<"expected">>, SessionRow),
    Session = InitialSession#{
        <<"agent">> => (maps:get(<<"agent">>, InitialSession))#{<<"tools">> => WireTools}
    },
    lists:foreach(
        fun(Kind) ->
            configuration_exchange(
                Kind,
                beta_agents_create,
                <<"POST">>,
                <<"/v1/agents">>,
                <<>>,
                #{model => <<"model_fixture">>, tools => Tools},
                #{<<"model">> => <<"model_fixture">>, <<"tools">> => WireTools},
                Agent,
                fun(Client, Params, Options) ->
                    openai_beta_agents:create(Client, Params, Options)
                end
            ),
            configuration_exchange(
                Kind,
                beta_agents_sessions_create,
                <<"POST">>,
                <<"/v1/agents/sessions">>,
                <<>>,
                #{agent => #{tools => Tools}},
                #{<<"agent">> => #{<<"tools">> => WireTools}},
                Session,
                fun(Client, Params, Options) ->
                    openai_beta_agents_sessions:create(Client, Params, Options)
                end
            )
        end,
        [normal, raw, body]
    ),
    lists:foreach(
        fun({Mode, Data, Path}) ->
            {ok, Response} = openai_response:construct(Data, Mode),
            Defaulted = openai_response:to_map(Response, #{exclude_unset => false}),
            Owner =
                case Path of
                    root -> Defaulted;
                    agent -> maps:get(<<"agent">>, Defaulted)
                end,
            [Memory, History, Configured] = maps:get(<<"tools">>, Owner),
            ?assertEqual(
                #{
                    <<"type">> => <<"memory">>,
                    <<"instructions">> => null,
                    <<"store_id">> => null,
                    <<"memory_store_id">> => null
                },
                Memory
            ),
            ?assertEqual(#{<<"type">> => <<"history">>, <<"store_id">> => null}, History),
            ?assertEqual(lists:nth(3, WireTools), Configured)
        end,
        [{beta_agents_create, Agent, root}, {beta_agents_sessions_create, Session, agent}]
    ).

-doc "New named configuration fields, optional session environment and initial outcome events preserve wire null/omission without implicit setup.".
configuration_fields(Config) ->
    Existing = rows(Config),
    AgentRow = hd([Row || Row <- Existing, maps:get(<<"name">>, Row) =:= <<"beta.agents.create">>]),
    SessionRow = hd([
        Row
     || Row <- Existing, maps:get(<<"name">>, Row) =:= <<"beta.agents.sessions.create">>
    ]),
    Agent = maps:get(<<"expected">>, AgentRow),
    Session = (maps:get(<<"expected">>, SessionRow))#{
        <<"expires_after">> => #{<<"anchor">> => <<"last_active_at">>, <<"minutes">> => 5}
    },
    Outcome = #{
        type => <<"agent.session.input.set_outcome">>,
        outcome => #{
            input => [
                #{type => <<"input_text">>, text => <<"synthetic criteria">>, absent => omit}
            ],
            max_iterations => 1,
            model => <<"model_fixture">>
        }
    },
    OutcomeWire = #{
        <<"type">> => <<"agent.session.input.set_outcome">>,
        <<"outcome">> => #{
            <<"input">> => [
                #{<<"type">> => <<"input_text">>, <<"text">> => <<"synthetic criteria">>}
            ],
            <<"max_iterations">> => 1,
            <<"model">> => <<"model_fixture">>
        }
    },
    Cases = [
        {beta_agents_sessions_create, <<"POST">>, <<"/v1/agents/sessions">>, <<>>, #{}, #{},
            Session, fun(C, P, O) ->
                openai_beta_agents_sessions:create(C, P, O)
            end},
        {beta_agents_sessions_create, <<"POST">>, <<"/v1/agents/sessions">>, <<>>,
            #{
                access_programs => #{cyber => <<"standard">>},
                events => [Outcome],
                expires_after => #{anchor => <<"last_active_at">>, minutes => 5},
                environment => omit,
                agent => #{
                    model => <<"model_fixture">>,
                    default_environment => #{type => <<"none">>, unused => omit}
                }
            },
            #{
                <<"access_programs">> => #{<<"cyber">> => <<"standard">>},
                <<"events">> => [OutcomeWire],
                <<"expires_after">> => #{<<"anchor">> => <<"last_active_at">>, <<"minutes">> => 5},
                <<"agent">> => #{
                    <<"model">> => <<"model_fixture">>,
                    <<"default_environment">> => #{<<"type">> => <<"none">>}
                }
            },
            Session, fun(C, P, O) ->
                openai_beta_agents_sessions:create(C, P, O)
            end},
        {beta_agents_sessions_create, <<"POST">>, <<"/v1/agents/sessions">>, <<>>,
            #{events => null, expires_after => null},
            #{<<"events">> => null, <<"expires_after">> => null}, Session, fun(C, P, O) ->
                openai_beta_agents_sessions:create(C, P, O)
            end},
        {page, <<"GET">>, <<"/v1/agents/sessions">>, <<"fleet_id=fleet_fixture">>,
            #{fleet_id => <<"fleet_fixture">>}, undefined,
            #{<<"data">> => [Session], <<"has_more">> => false}, fun(C, P, O) ->
                openai_beta_agents_sessions:list(C, P, O)
            end},
        {beta_agents_sessions_update, <<"POST">>, <<"/v1/agents/sessions/session_fixture">>, <<>>,
            #{access_programs => null, expires_after => null, vault_ids => []},
            #{<<"access_programs">> => null, <<"expires_after">> => null, <<"vault_ids">> => []},
            Session, fun(C, P, O) ->
                openai_beta_agents_sessions:update(C, <<"session_fixture">>, P, O)
            end},
        {beta_agents_sessions_update, <<"POST">>, <<"/v1/agents/sessions/session_fixture">>, <<>>,
            #{
                access_programs => #{cyber => null},
                expires_after => #{anchor => <<"last_active_at">>, minutes => 5},
                vault_ids => omit
            },
            #{
                <<"access_programs">> => #{<<"cyber">> => null},
                <<"expires_after">> => #{<<"anchor">> => <<"last_active_at">>, <<"minutes">> => 5}
            },
            Session, fun(C, P, O) ->
                openai_beta_agents_sessions:update(C, <<"session_fixture">>, P, O)
            end},
        {none, <<"POST">>, <<"/v1/agents/sessions/session_fixture/events">>, <<>>,
            #{events => [Outcome]}, #{<<"events">> => [OutcomeWire]}, null, fun(C, P, O) ->
                openai_beta_agents_sessions_events:create(C, <<"session_fixture">>, P, O)
            end}
    ],
    lists:foreach(
        fun(Kind) ->
            lists:foreach(
                fun({Mode, Method, Path, Query, Params, Expected, Response, Call}) ->
                    configuration_exchange(
                        Kind, Mode, Method, Path, Query, Params, Expected, Response, Call
                    )
                end,
                Cases
            ),
            lists:foreach(
                fun(Environment) ->
                    WireEnvironment =
                        case Environment of
                            Value when is_map(Value) ->
                                #{<<"default_environment">> => #{<<"type">> => <<"none">>}};
                            null ->
                                #{<<"default_environment">> => null};
                            omit ->
                                #{}
                        end,
                    configuration_exchange(
                        Kind,
                        beta_agents_create,
                        <<"POST">>,
                        <<"/v1/agents">>,
                        <<>>,
                        #{model => <<"model_fixture">>, default_environment => Environment},
                        WireEnvironment#{<<"model">> => <<"model_fixture">>},
                        Agent,
                        fun(C, P, O) ->
                            openai_beta_agents:create(C, P, O)
                        end
                    ),
                    configuration_exchange(
                        Kind,
                        beta_agents_update,
                        <<"POST">>,
                        <<"/v1/agents/agent_fixture">>,
                        <<>>,
                        #{default_environment => Environment},
                        WireEnvironment,
                        Agent,
                        fun(C, P, O) ->
                            openai_beta_agents:update(C, <<"agent_fixture">>, P, O)
                        end
                    )
                end,
                [#{type => <<"none">>, unused => omit}, null, omit]
            )
        end,
        [normal, raw, body]
    ).

configuration_exchange(Kind, Mode, Method, Path, Query, Params, Expected, Response, Call) ->
    Row = #{
        <<"request">> => #{<<"path">> => Path},
        <<"streaming">> => false,
        <<"mode">> => atom_to_binary(Mode),
        <<"page">> =>
            case Mode of
                page -> <<"cursor">>;
                _ -> null
            end,
        <<"body">> => iolist_to_binary(json:encode(Response))
    },
    with(Row, 200, fun(Client) ->
        {ok, Container} = Call(Client, Params, options(Row, Kind)),
        store_wire(Method, Path, Query, Expected),
        try
            Parsed = parse(Row, Kind, Container),
            Actual =
                case Mode of
                    page -> openai_page:to_map(Parsed);
                    none -> Parsed;
                    _ -> openai_response:to_map(Parsed)
                end,
            ?assertEqual(Response, Actual)
        after
            case Kind of
                body -> ok = openai_body:release(Container);
                _ -> ok
            end
        end
    end).

methods(Config) ->
    lists:foreach(
        fun(Row) ->
            lists:foreach(
                fun(Kind) ->
                    io:format("agent_fixture ~s ~p~n", [maps:get(<<"name">>, Row), Kind]),
                    with(Row, 200, fun(Client) ->
                        {ok, Container} = call(Client, Row, options(Row, Kind)),
                        Info = observed(),
                        ExpectedRequest = maps:get(<<"request">>, Row),
                        ?assertEqual(
                            maps:get(<<"method">>, ExpectedRequest), maps:get(method, Info)
                        ),
                        ?assertEqual(
                            <<"Bearer fake-agent_fixture">>, maps:get(authorization, Info)
                        ),
                        [ExpectedPath | QueryParts] = binary:split(
                            maps:get(<<"path">>, ExpectedRequest), <<"?">>
                        ),
                        ?assertEqual(ExpectedPath, maps:get(path, Info)),
                        ExpectedQuery =
                            case QueryParts of
                                [] -> <<>>;
                                [QueryBytes] -> QueryBytes
                            end,
                        ?assertEqual(
                            query_values(ExpectedQuery), query_values(maps:get(query, Info))
                        ),
                        case maps:get(<<"body">>, ExpectedRequest) of
                            <<>> ->
                                ?assertEqual(<<>>, maps:get(body, Info));
                            ExpectedBody ->
                                ?assertEqual(
                                    json:decode(ExpectedBody), json:decode(maps:get(body, Info))
                                )
                        end,
                        ExpectedHeaders = maps:get(<<"headers">>, ExpectedRequest),
                        ?assertEqual(
                            maps:get(<<"accept">>, ExpectedHeaders),
                            maps:get(<<"accept">>, maps:get(headers, Info))
                        ),
                        case maps:find(<<"openai-beta">>, ExpectedHeaders) of
                            {ok, Beta} ->
                                ?assertEqual(
                                    Beta, maps:get(<<"openai-beta">>, maps:get(headers, Info))
                                );
                            error ->
                                ok
                        end,
                        try
                            Value = parse(Row, Kind, Container),
                            case maps:get(<<"streaming">>, Row) of
                                true ->
                                    {ok, Event} = openai_stream:next(Value),
                                    ?assertEqual(
                                        maps:get(<<"expected">>, Row), openai_response:to_map(Event)
                                    ),
                                    eos = openai_stream:next(Value),
                                    ok = openai_stream:close(Value);
                                false ->
                                    check(Row, Value)
                            end,
                            ok = openai:close(Client),
                            case maps:get(<<"streaming">>, Row) of
                                false -> check(Row, Value);
                                true -> ok
                            end
                        after
                            case Kind of
                                body -> ok = openai_body:release(Container);
                                _ -> ok
                            end
                        end
                    end)
                end,
                [normal, raw, header_raw, body]
            )
        end,
        rows(Config)
    ).

errors(Config) ->
    lists:foreach(
        fun(Row) ->
            lists:foreach(
                fun(Kind) ->
                    with(Row, 403, fun(Client) ->
                        io:format("agent_fixture error ~s ~s ~p~n", [
                            maps:get(<<"name">>, Row), maps:get(<<"probe_case">>, Row), Kind
                        ]),
                        {error, #{status := 403, request_id := <<"req_agent_fixture">>}} = call(
                            Client, Row, options(Row, Kind)
                        ),
                        _ = observed(),
                        ok
                    end)
                end,
                [normal, raw, body]
            )
        end,
        rows(Config)
    ).

invalid_ids(Config) ->
    lists:foreach(
        fun(Row) ->
            case maps:get(<<"path_ids">>, Row) of
                [] ->
                    ok;
                [First | _] ->
                    Parent = self(),
                    {ok, Client} = openai:new(#{
                        api_key => fun() ->
                            Parent ! forbidden_credentials,
                            <<"fake">>
                        end
                    }),
                    try
                        Kwargs = maps:get(<<"kwargs">>, Row),
                        {error, #{kind := invalid_argument}} = call(
                            Client, Row#{<<"kwargs">> := Kwargs#{First => <<>>}}, #{}
                        ),
                        receive
                            forbidden_credentials -> error(late_validation)
                        after 0 -> ok
                        end
                    after
                        ok = openai:close(Client)
                    end
            end
        end,
        rows(Config)
    ).

with(Row, Status, Fun) ->
    Request = maps:get(<<"request">>, Row),
    [Path | _] = binary:split(maps:get(<<"path">>, Request), <<"?">>),
    IsStream = maps:get(<<"streaming">>, Row),
    Bytes =
        case {Status, maps:get(<<"mode">>, Row), IsStream} of
            {403, _, _} -> <<"{\"error\":{\"message\":\"denied\",\"code\":\"denied\"}}">>;
            {_, <<"media_bytes">>, _} -> <<"agent-artifact", 0, 255>>;
            {_, _, true} -> <<"data: ", (maps:get(<<"body">>, Row))/binary, "\n\n">>;
            _ -> maps:get(<<"body">>, Row)
        end,
    ContentType =
        case IsStream andalso Status =:= 200 of
            true -> <<"text/event-stream">>;
            false -> <<"application/json">>
        end,
    Fixture = openai_https_fixture:start(#{
        observer => self(),
        routes => #{
            Path => [
                #{
                    response => #{
                        status => Status,
                        headers => #{
                            <<"content-type">> => ContentType,
                            <<"x-request-id">> => <<"req_agent_fixture">>
                        },
                        body => Bytes
                    }
                }
            ]
        }
    }),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-agent_fixture">>,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        trust_env => false,
        max_retries => 0
    }),
    try
        _ = Fun(Client),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

call(Client, Row, Options) ->
    Kwargs = maps:get(<<"kwargs">>, Row),
    IDKeys = maps:get(<<"path_ids">>, Row),
    IDs =
        case IDKeys of
            [] -> [];
            [Key] -> [maps:get(Key, Kwargs)];
            _ -> [maps:from_list([{binary_to_atom(Key), maps:get(Key, Kwargs)} || Key <- IDKeys])]
        end,
    Params =
        case maps:get(<<"keys">>, Row) of
            [] -> [];
            Keys -> [maps:with(Keys, Kwargs)]
        end,
    apply(
        binary_to_atom(maps:get(<<"module">>, Row)),
        binary_to_atom(maps:get(<<"method">>, Row)),
        [Client] ++ IDs ++ Params ++ [Options]
    ).

options(_, normal) ->
    #{};
options(_, header_raw) ->
    #{extra_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]};
options(#{<<"page">> := Page}, Kind) when Page =/= null ->
    #{response_mode => {Kind, page}};
options(#{<<"mode">> := <<"media_bytes">>}, Kind) ->
    #{response_mode => {Kind, binary}};
options(#{<<"mode">> := Mode}, Kind) ->
    #{response_mode => {Kind, binary_to_atom(Mode)}}.

parse(_, normal, Value) ->
    Value;
parse(Row, header_raw, Raw) ->
    parse(Row, raw, Raw);
parse(Row, raw, Raw) ->
    ?assertEqual(<<"req_agent_fixture">>, openai_response:request_id(Raw)),
    case maps:get(<<"streaming">>, Row) of
        false -> ?assertEqual(body_bytes(Row), openai_response:body(Raw));
        true -> ok
    end,
    {ok, Value} = openai_response:parse(Raw),
    ?assertEqual({ok, Value}, openai_response:parse(Raw)),
    Value;
parse(Row, body, Body) ->
    ?assertEqual(<<"req_agent_fixture">>, maps:get(request_id, openai_body:metadata(Body))),
    {ok, Value} = openai_body:parse(Body),
    ?assertEqual({ok, Value}, openai_body:parse(Body)),
    case maps:get(<<"streaming">>, Row) of
        false -> ?assertEqual({ok, body_bytes(Row)}, openai_body:content(Body));
        true -> ok
    end,
    Value.

body_bytes(#{<<"mode">> := <<"media_bytes">>}) ->
    <<"agent-artifact", 0, 255>>;
body_bytes(Row) ->
    maps:get(<<"body">>, Row).

check(#{<<"page">> := Page, <<"expected">> := Expected}, Value) when Page =/= null ->
    [Item] = openai_page:items(Value),
    ?assertEqual(Expected, openai_response:to_map(Item)),
    ?assertEqual(false, openai_page:has_next_page(Value));
check(#{<<"mode">> := <<"none">>}, Value) ->
    ?assertEqual(null, Value);
check(#{<<"mode">> := <<"media_bytes">>}, Value) ->
    ?assertEqual(<<"agent-artifact", 0, 255>>, Value);
check(#{<<"expected">> := Expected}, Value) ->
    ?assertEqual(Expected, openai_response:to_map(Value)),
    ?assertEqual(Expected, openai_response:to_map(Value, #{mode => json})),
    ?assertEqual(Expected, json:decode(openai_response:to_json(Value))).

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 5000 -> error(no_request)
    end.

query_values(Query) ->
    lists:foldl(
        fun({Key, Value}, Acc) ->
            Acc#{Key => maps:get(Key, Acc, []) ++ [Value]}
        end,
        #{},
        uri_string:dissect_query(Query)
    ).

workflow(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "workflow-reference.json")
    ),
    json:decode(Bytes).

json_step(Value) ->
    #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/json">>, <<"x-request-id">> => <<"req_agents">>
            },
            body => iolist_to_binary(json:encode(Value))
        }
    }.

sse_step(Events) ->
    #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"text/event-stream">>,
                <<"x-request-id">> => <<"req_agents">>
            },
            body => iolist_to_binary([
                [<<"data: ">>, json:encode(Event), <<"\n\n">>]
             || Event <- Events
            ])
        }
    }.

fixture(Routes, Fun) ->
    fixture(Routes, #{}, Fun).

fixture(Routes, ExtraOptions, Fun) ->
    Fixture = openai_https_fixture:start(
        maps:merge(#{observer => self(), routes => Routes}, ExtraOptions)
    ),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-agent_fixture">>,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        trust_env => false,
        max_retries => 0
    }),
    try
        _ = Fun(Client),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end.

collection(Config) ->
    #{<<"events">> := Events} = workflow(Config),
    lists:foreach(
        fun(Kind) ->
            fixture(#{<<"/v1/agents/sessions">> => [sse_step(Events)]}, fun(Client) ->
                Mode =
                    case Kind of
                        normal -> beta_agents_sessions_create;
                        _ -> {Kind, beta_agents_sessions_create}
                    end,
                {ok, Container} = openai_beta_agents_sessions:create(
                    Client,
                    #{environment => #{<<"type">> => <<"none">>}, input => [], stream => true},
                    #{response_mode => Mode}
                ),
                _ = observed(),
                try
                    Stream =
                        case Kind of
                            normal ->
                                Container;
                            raw ->
                                {ok, RawStream} = openai_response:parse(Container),
                                RawStream;
                            body ->
                                {ok, BodyStream} = openai_body:parse(Container),
                                BodyStream
                        end,
                    #{request_id := <<"req_agents">>} = openai_stream:metadata(Stream),
                    {ok, Result} = openai_agent_stream:get_final_result(Stream),
                    ?assertEqual(<<"{\"value\":false}">>, maps:get(output_text, Result)),
                    ?assertEqual({ok, Result}, openai_agent_stream:get_final_result(Stream)),
                    ok = openai:close(Client),
                    ?assertEqual({ok, Result}, openai_agent_stream:get_final_result(Stream)),
                    ok = openai_stream:close(Stream),
                    ?assertEqual(<<"{\"value\":false}">>, maps:get(output_text, Result)),
                    {error, #{kind := closed}} = openai_stream:state(Stream)
                after
                    case Kind of
                        body -> ok = openai_body:release(Container);
                        _ -> ok
                    end
                end
            end)
        end,
        [normal, raw, body]
    ).

callbacks(Config) ->
    #{
        <<"events">> := [Created | Tail],
        <<"tool_call">> := Call,
        <<"tool_result">> := ExpectedResult
    } = workflow(Config),
    Events = [Created, Call | Tail],
    Parent = self(),
    Handler = fun(#{<<"value">> := Value}) ->
        Parent ! callback_called,
        #{<<"value">> => Value}
    end,
    fixture(
        #{
            <<"/v1/agents/sessions">> => [sse_step(Events)],
            <<"/v1/agents/sessions/session-test/events">> => [json_step(null)]
        },
        fun(Client) ->
            {ok, Stream} = openai_beta_agents_sessions:create(Client, #{
                environment => #{<<"type">> => <<"none">>},
                stream => true,
                tool_handlers => #{<<"echo">> => Handler}
            }),
            _ = observed(),
            try
                {ok, _} = openai_stream:next(Stream),
                {ok, _} = openai_stream:next(Stream),
                receive
                    callback_called -> error(eager_callback)
                after 0 -> ok
                end,
                {ok, _} = openai_stream:next(Stream),
                receive
                    callback_called -> ok
                after 0 -> error(callback_not_run)
                end,
                #{body := Bytes} = observed(),
                #{<<"events">> := [ExpectedResult]} = json:decode(Bytes)
            after
                ok = openai_stream:close(Stream)
            end
        end
    ),
    fixture(#{<<"/v1/agents/sessions">> => [sse_step(Events)]}, fun(Client) ->
        {ok, Stream} = openai_beta_agents_sessions:create(Client, #{
            environment => #{<<"type">> => <<"none">>},
            stream => true,
            tool_handlers => #{<<"echo">> => Handler}
        }),
        _ = observed(),
        {ok, _} = openai_stream:next(Stream),
        {ok, _} = openai_stream:next(Stream),
        ok = openai_stream:close(Stream),
        receive
            callback_called -> error(callback_after_close)
        after 0 -> ok
        end
    end).

token_page(_) ->
    Item = #{<<"id">> => <<"file-1">>, <<"path">> => <<"/workspace/a">>},
    fixture(
        #{
            <<"/v1/agents/environments/environment-test/files">> => [
                json_step(#{<<"data">> => [Item], <<"next">> => <<"next-token">>}),
                json_step(#{<<"data">> => [], <<"next">> => null})
            ]
        },
        fun(Client) ->
            {ok, Page} = openai_beta_agents_environments_files:list(
                Client, <<"environment-test">>, #{}
            ),
            _ = observed(),
            ?assertEqual(true, openai_page:has_next_page(Page)),
            {ok, Next} = openai_page:get_next_page(Page),
            #{query := <<"page=next-token">>} = observed(),
            ?assertEqual([], openai_page:items(Next))
        end
    ).

file_workflows(Config) ->
    Directory = filename:join(proplists:get_value(priv_dir, Config), "directory-" ++ [16#96EA]),
    ok = file:make_dir(Directory),
    FileName = "agent-" ++ [16#96EA] ++ ".txt",
    UnicodePath = filename:join(Directory, FileName),
    ok = file:write_file(UnicodePath, <<"agent data">>),
    Path = filename:join(Directory, "agent.txt"),
    ok = file:write_file(Path, <<"agent data">>),
    lists:foreach(
        fun(Root) ->
            fixture(#{<<"/v1/files">> => [json_step(#{<<"id">> => <<"file-directory">>})]}, fun(
                Client
            ) ->
                {ok, #{
                    uploaded_file_ids := [<<"file-directory">>],
                    files := [#{<<"path">> := <<"/workspace/input/agent-雪.txt"/utf8>>}]
                }} =
                    openai_beta_agents_environments_files:prepare_directory(Client, #{
                        root => Root,
                        destination => <<"/workspace/input">>,
                        include => [<<"agent-雪*.txt"/utf8>>]
                    }),
                #{body := Multipart} = observed(),
                ?assertNotEqual(nomatch, binary:match(Multipart, <<"agent data">>)),
                ?assertNotEqual(
                    nomatch, binary:match(Multipart, <<"filename=\"agent-雪.txt\""/utf8>>)
                )
            end),
            fixture(#{}, fun(Client) ->
                lists:foreach(
                    fun(Pattern) ->
                        ?assertMatch(
                            {error, #{kind := invalid_argument}},
                            openai_beta_agents_environments_files:prepare_directory(Client, #{
                                root => Root,
                                destination => <<"/workspace/input">>,
                                include => [Pattern]
                            })
                        )
                    end,
                    [<<255>>, <<16#E9, 16#9B>>, <<16#C0, 16#AF>>]
                )
            end)
        end,
        [filename:dirname(Path), unicode:characters_to_binary(filename:dirname(Path))]
    ),
    fixture(
        #{
            <<"/v1/files">> => [json_step(#{<<"id">> => <<"file-upload">>})],
            <<"/v1/agents/environments/env-test/files">> => [
                json_step(#{<<"path">> => <<"/workspace/agent.txt">>})
            ]
        },
        fun(Client) ->
            {ok, #{uploaded_file_id := <<"file-upload">>, file := Response}} =
                openai_beta_agents_environments_files:upload(Client, <<"env-test">>, #{
                    file => {file, Path}, path => <<"/workspace/agent.txt">>
                }),
            #{<<"path">> := <<"/workspace/agent.txt">>} = openai_response:to_map(Response),
            _ = observed(),
            #{body := Staged} = observed(),
            ?assertEqual(<<"file-upload">>, maps:get(<<"file_id">>, json:decode(Staged)))
        end
    ),
    fixture(#{<<"/v1/files">> => [json_step(#{<<"id">> => <<"file-owned">>})]}, fun(Client) ->
        {ok, #{
            uploaded_file_ids := [<<"file-owned">>],
            files := [#{<<"path">> := <<"/workspace/agent.txt">>}]
        }} = openai_beta_agents_environments_files:prepare(Client, #{
            <<"/workspace/agent.txt">> => Path
        }),
        #{body := Multipart} = observed(),
        ?assertNotEqual(nomatch, binary:match(Multipart, <<"agent data">>)),
        ?assertNotEqual(nomatch, binary:match(Multipart, <<"filename=\"agent.txt\"">>))
    end),
    fixture(#{}, fun(Client) ->
        {error, #{kind := invalid_argument}} = openai_beta_agents_environments_files:upload(
            Client, <<>>, #{file => {file, Path}, path => <<"/workspace/a">>}
        ),
        {error, #{kind := invalid_argument}} = openai_beta_agents_environments_files:prepare(
            Client, #{<<"/workspace/../a">> => Path}
        )
    end),
    ok = file:delete(Path).

artifact_lookup(_) ->
    Artifact = #{
        <<"id">> => <<"artifact-test">>,
        <<"session_id">> => <<"session-test">>,
        <<"turn_id">> => <<"turn-test">>,
        <<"path">> => <<"/workspace/a">>
    },
    lists:foreach(
        fun(Kind) ->
            fixture(
                #{
                    <<"/v1/agents/sessions/session-test/artifacts">> => [
                        json_step(#{<<"data">> => [Artifact], <<"has_more">> => false})
                    ],
                    <<"/v1/agents/sessions/session-test/artifacts/artifact-test/content">> => [
                        json_step(#{<<"value">> => true})
                    ]
                },
                fun(Client) ->
                    ActiveClient =
                        case Kind of
                            default_raw ->
                                {ok, Copy} = openai:with_options(Client, #{
                                    default_headers => [
                                        {<<"X-Stainless-Raw-Response">>, <<"true">>}
                                    ]
                                }),
                                Copy;
                            _ ->
                                Client
                        end,
                    {ok, Selector} = selector(ActiveClient),
                    SelectedKind =
                        case Kind of
                            default_raw -> normal;
                            _ -> Kind
                        end,
                    {ok, Container} = openai_beta_agents_result_artifacts:content(
                        Selector,
                        <<"/workspace/a">>,
                        options(#{<<"mode">> => <<"media_bytes">>}, SelectedKind)
                    ),
                    try
                        Bytes =
                            case Kind of
                                normal ->
                                    Container;
                                body ->
                                    #{request_id := <<"req_agents">>} = openai_body:metadata(
                                        Container
                                    ),
                                    {ok, Data} = openai_body:parse(Container),
                                    {ok, Data} = openai_body:parse(Container),
                                    Data;
                                _ ->
                                    <<"req_agents">> = openai_response:request_id(Container),
                                    {ok, Data} = openai_response:parse(Container),
                                    {ok, Data} = openai_response:parse(Container),
                                    ?assertEqual(Data, openai_response:body(Container)),
                                    Data
                            end,
                        ?assertEqual(#{<<"value">> => true}, json:decode(Bytes)),
                        #{headers := LookupHeaders} = observed(),
                        ?assertEqual(
                            false, maps:is_key(<<"x-stainless-raw-response">>, LookupHeaders)
                        ),
                        _ = observed()
                    after
                        case Kind of
                            body -> ok = openai_body:release(Container);
                            _ -> ok
                        end
                    end
                end
            )
        end,
        [normal, raw, header_raw, body, default_raw]
    ),
    fixture(#{}, fun(Client) ->
        {ok, Selector} = selector(Client),
        {error, #{kind := invalid_argument}} = openai_beta_agents_result_artifacts:content(
            Selector,
            <<"/workspace/a">>,
            #{extra_headers => [{<<"Host">>, <<"forbidden">>}]}
        )
    end).

model_graph(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "model-comparisons.json")
    ),
    lists:foreach(
        fun(
            #{
                <<"mode">> := Mode,
                <<"case">> := Case,
                <<"data">> := Data,
                <<"expected">> := Expected
            }
        ) ->
            io:format("graph ~s ~s~n", [Mode, Case]),
            {ok, Response} = openai_response:from_http(
                #{
                    status => 200,
                    headers => [{<<"content-type">>, <<"application/json">>}],
                    body => iolist_to_binary(json:encode(Data))
                },
                binary_to_atom(Mode)
            ),
            lists:foreach(
                fun(#{<<"options">> := Values, <<"native">> := Native, <<"json">> := JSON}) ->
                    Options = maps:from_list([
                        {binary_to_atom(Key), Value}
                     || {Key, Value} <- maps:to_list(Values)
                    ]),
                    ?assertEqual(Native, openai_response:to_map(Response, Options)),
                    ?assertEqual(JSON, openai_response:to_map(Response, Options#{mode => json})),
                    ?assertEqual(JSON, json:decode(openai_response:to_json(Response, Options)))
                end,
                Expected
            )
        end,
        json:decode(Bytes)
    ).

registration_race(Config) ->
    #{<<"events">> := [Created | Tail], <<"tool_call">> := Call} = workflow(Config),
    Pending = #{
        response => #{
            status => 400,
            headers => #{<<"content-type">> => <<"application/json">>},
            body =>
                <<"{\"error\":{\"code\":\"invalid_request_error\",\"message\":\"Unknown pending tool call: call-test\"}}">>
        }
    },
    fixture(
        #{
            <<"/v1/agents/sessions">> => [sse_step([Created, Call | Tail])],
            <<"/v1/agents/sessions/session-test/events">> => [
                Pending, Pending, Pending, json_step(null)
            ]
        },
        fun(Client) ->
            {ok, Stream} = openai_beta_agents_sessions:create(
                Client,
                #{
                    environment => #{<<"type">> => <<"none">>},
                    stream => true,
                    tool_handlers => #{
                        <<"echo">> => fun(Args) ->
                            Args
                        end
                    }
                },
                #{max_retries => 0}
            ),
            _ = observed(),
            try
                {ok, _} = openai_stream:next(Stream),
                {ok, _} = openai_stream:next(Stream),
                {ok, _} = openai_stream:next(Stream),
                Captures = [observed() || _ <- lists:seq(1, 4)],
                Keys = [
                    maps:get(<<"idempotency-key">>, maps:get(headers, Capture))
                 || Capture <- Captures
                ],
                ?assertEqual(1, length(lists:usort(Keys))),
                ?assertEqual(
                    1, length(lists:usort([maps:get(body, Capture) || Capture <- Captures]))
                )
            after
                ok = openai_stream:close(Stream)
            end
        end
    ).

collection_errors(Config) ->
    #{<<"events">> := [Created | Tail]} = workflow(Config),
    fixture(#{<<"/v1/agents/sessions">> => [sse_step([Created | Tail])]}, fun(Client) ->
        {ok, Stream} = openai_beta_agents_sessions:create(Client, #{
            environment => #{<<"type">> => <<"none">>}, stream => true
        }),
        _ = observed(),
        try
            {ok, _} = openai_stream:next(Stream),
            {error, #{kind := collection_started_late}} = openai_agent_stream:get_final_result(
                Stream
            )
        after
            ok = openai_stream:close(Stream)
        end
    end),
    fixture(#{<<"/v1/agents/sessions">> => [sse_step([Created])]}, fun(Client) ->
        {ok, Stream} = openai_beta_agents_sessions:create(Client, #{
            environment => #{<<"type">> => <<"none">>}, stream => true
        }),
        _ = observed(),
        try
            {error, #{kind := incomplete, partial_result := #{turn := _}}} = openai_agent_stream:get_final_result(
                Stream
            )
        after
            ok = openai_stream:close(Stream)
        end
    end).

failed_turn_boundary(Config) ->
    #{<<"events">> := [Created, Message, Completed, Idle]} = workflow(Config),
    FailedTurn = (maps:get(<<"turn">>, Completed))#{
        <<"status">> := <<"failed">>,
        <<"error">> => #{<<"code">> => <<"fixture_failure">>, <<"message">> => <<"Turn failed">>}
    },
    Failed = Completed#{<<"type">> := <<"agent.session.turn.failed">>, <<"turn">> := FailedTurn},
    Events = [Created, Message, Failed, Idle],
    lists:foreach(
        fun(ManualCount) ->
            fixture(#{<<"/v1/agents/sessions">> => [sse_step(Events)]}, fun(Client) ->
                {ok, Stream} = openai_beta_agents_sessions:create(Client, #{
                    environment => #{<<"type">> => <<"none">>}, stream => true
                }),
                _ = observed(),
                try
                    {ok, Stream} = openai_agent_stream:with_result_collection(Stream),
                    lists:foreach(
                        fun(_) ->
                            {ok, _} = openai_stream:next(Stream)
                        end,
                        lists:seq(1, ManualCount)
                    ),
                    {error, #{kind := failed, partial_result := Partial}} =
                        openai_agent_stream:get_final_result(Stream),
                    ?assertEqual(FailedTurn, maps:get(turn, Partial)),
                    ?assertEqual([maps:get(<<"item">>, Message)], maps:get(messages, Partial)),
                    ?assertEqual(<<"{\"value\":false}">>, maps:get(output_text, Partial)),
                    ?assertMatch(#{request_id := <<"req_agents">>}, openai_stream:metadata(Stream)),
                    {error, #{kind := failed, partial_result := Partial}} =
                        openai_agent_stream:get_final_result(Stream),
                    ok
                after
                    ok = openai_stream:close(Stream)
                end,
                {error, #{kind := closed}} = openai_stream:state(Stream)
            end)
        end,
        [3, 4]
    ).

input_idempotency(Config) ->
    #{<<"events">> := [Created | Tail], <<"tool_call">> := Call} = workflow(Config),
    lists:foreach(
        fun({HeaderOverrides, ExpectedKey}) ->
            fixture(
                #{
                    <<"/v1/agents/sessions/session-test">> => [
                        json_step(#{<<"status">> => <<"idle">>})
                    ],
                    <<"/v1/agents/sessions/session-test/events">> => [
                        sse_step([Created, Call | Tail]), json_step(null), json_step(null)
                    ]
                },
                fun(Client) ->
                    {ok, HeaderClient} = openai:with_options(Client, #{
                        default_headers => [{<<"Idempotency-Key">>, <<"client-key">>}]
                    }),
                    {ok, Stream} = openai_beta_agents_sessions:stream(
                        HeaderClient,
                        <<"session-test">>,
                        #{
                            input => <<"test">>,
                            idempotency_key => <<"named-key">>,
                            tool_handlers => #{
                                <<"echo">> => fun(Arguments) ->
                                    Arguments
                                end
                            }
                        },
                        #{extra_headers => HeaderOverrides}
                    ),
                    try
                        #{method := <<"GET">>} = observed(),
                        #{method := <<"GET">>} = observed(),
                        #{method := <<"POST">>, headers := InputHeaders, body := InputBytes} = observed(),
                        ?assertEqual(
                            ExpectedKey, maps:get(<<"idempotency-key">>, InputHeaders, omit)
                        ),
                        ?assertMatch(
                            #{<<"events">> := [#{<<"type">> := <<"agent.session.input.message">>}]},
                            json:decode(InputBytes)
                        ),
                        {ok, Result} = openai_agent_stream:get_final_result(Stream),
                        #{method := <<"POST">>, headers := ToolHeaders, body := ToolBytes} = observed(),
                        ToolKey = maps:get(<<"idempotency-key">>, ToolHeaders),
                        ?assert(is_binary(ToolKey)),
                        ?assertEqual(36, byte_size(ToolKey)),
                        ?assertNotEqual(ExpectedKey, ToolKey),
                        ?assertNotEqual(<<"named-key">>, ToolKey),
                        ?assertMatch(
                            #{
                                <<"events">> := [
                                    #{<<"type">> := <<"agent.session.input.tool_result">>}
                                ]
                            },
                            json:decode(ToolBytes)
                        ),
                        ?assertMatch(
                            #{request_id := <<"req_agents">>}, openai_stream:metadata(Stream)
                        ),
                        ?assertEqual({ok, Result}, openai_agent_stream:get_final_result(Stream))
                    after
                        ok = openai_stream:close(Stream)
                    end,
                    {error, #{kind := closed}} = openai_stream:state(Stream)
                end
            )
        end,
        [
            {[], <<"named-key">>},
            {
                [{<<"Idempotency-Key">>, <<"first">>}, {<<"IDEMPOTENCY-KEY">>, <<"last">>}],
                <<"last">>
            },
            {[{<<"idempotency-key">>, undefined}], <<"named-key">>},
            {
                [{<<"Idempotency-Key">>, <<"first">>}, {<<"idempotency-key">>, undefined}],
                <<"first">>
            },
            {[{<<"idempotency-key">>, omit}], omit},
            {[{<<"Idempotency-Key">>, omit}, {<<"IDEMPOTENCY-KEY">>, undefined}], omit},
            {
                [{<<"Idempotency-Key">>, omit}, {<<"idempotency-key">>, <<"restored">>}],
                <<"restored">>
            }
        ]
    ).

capacity_cache(Config) ->
    #{<<"events">> := Events} = workflow(Config),
    fixture(#{<<"/v1/agents/sessions">> => [sse_step(Events)]}, #{controlled_chat => true}, fun(
        Client
    ) ->
        {ok, Cached} = openai_beta_agents_sessions:create(Client, #{
            environment => #{<<"type">> => <<"none">>}, stream => true
        }),
        _ = observed(),
        try
            {ok, Result} = openai_agent_stream:get_final_result(Cached),
            Params = #{model => <<"fixture">>, messages => [], stream => true},
            Streams = [
                begin
                    {ok, Stream} = openai_chat_completions:create(Client, Params),
                    _ = observed(),
                    Handler =
                        receive
                            {fixture_stream, Pid} -> Pid
                        after 5000 -> error(no_stream_headers)
                        end,
                    Barrier = make_ref(),
                    Handler ! {barrier, Barrier, self()},
                    receive
                        {fixture_waiting, Handler, Barrier} -> ok
                    after 5000 -> error(no_fixture_barrier)
                    end,
                    {Stream, Handler}
                end
             || _ <- lists:seq(1, 8)
            ],
            try
                {error, #{kind := capacity_exceeded}} = openai_chat_completions:create(
                    Client, Params
                ),
                ?assertEqual({ok, Result}, openai_agent_stream:get_final_result(Cached))
            after
                lists:foreach(
                    fun({Stream, Handler}) ->
                        Handler ! {finish, <<>>},
                        ok = openai_stream:close(Stream)
                    end,
                    Streams
                )
            end
        after
            ok = openai_stream:close(Cached)
        end
    end).

parsed_results(Config) ->
    #{<<"events">> := Events} = workflow(Config),
    lists:foreach(
        fun(Value) ->
            fixture(#{<<"/v1/agents/sessions">> => [sse_step(Events)]}, fun(Client) ->
                Counter = counters:new(1, []),
                Format = #{
                    name => <<"answer">>,
                    schema => #{},
                    parse => fun(_) ->
                        counters:add(Counter, 1, 1),
                        case counters:get(Counter, 1) of
                            1 -> {ok, #{<<"nested">> => [<<255>>]}};
                            _ -> {ok, Value}
                        end
                    end
                },
                {ok, Stream} = openai_beta_agents_sessions:create(Client, #{
                    environment => #{<<"type">> => <<"none">>},
                    stream => true,
                    text_format => Format
                }),
                _ = observed(),
                try
                    {error, Error = #{kind := validator_failed}} = openai_agent_stream:get_final_result(
                        Stream
                    ),
                    ?assertEqual(false, maps:is_key(cause, Error)),
                    {ok, Result = #{parsed := [{[<<"output_parsed">>], Value}]}} = openai_agent_stream:get_final_result(
                        Stream
                    ),
                    ?assertEqual({ok, Result}, openai_agent_stream:get_final_result(Stream)),
                    ?assertEqual(2, counters:get(Counter, 1)),
                    ok = openai_stream:close(Stream),
                    {ok, Reparsed} = openai_agent_stream:parse(Result, #{
                        name => <<"answer">>,
                        schema => #{},
                        parse => fun(_) ->
                            {ok, Value}
                        end
                    }),
                    ?assertEqual(Result, Reparsed)
                after
                    ok = openai_stream:close(Stream)
                end
            end)
        end,
        [false, 0, <<>>, null, #{<<"雪"/utf8>> => [true, null]}]
    ).

file_failures(Config) ->
    Directory = filename:join(proplists:get_value(priv_dir, Config), "selected"),
    ok = file:make_dir(Directory),
    First = filename:join(Directory, "a.txt"),
    Second = filename:join(Directory, "b.txt"),
    ok = file:write_file(First, <<"first">>),
    ok = file:write_file(Second, <<"second">>),
    Rejected = #{
        response => #{
            status => 400,
            headers => #{<<"content-type">> => <<"application/json">>},
            body => <<"{\"error\":{\"message\":\"rejected\"}}">>
        }
    },
    fixture(#{<<"/v1/files">> => [json_step(#{<<"id">> => <<"file-first">>}), Rejected]}, fun(
        Client
    ) ->
        {error, #{
            status := 400,
            prepared := #{uploaded_file_ids := [<<"file-first">>]},
            upload_summary := #{
                confirmed_file_ids := [<<"file-first">>],
                unknown_outcomes := [],
                local_cleanup := confirmed
            }
        }} =
            openai_beta_agents_environments_files:prepare_directory(
                Client,
                #{
                    root => Directory,
                    destination => <<"/workspace/input">>,
                    include => [<<"*.txt">>]
                },
                #{extra_headers => null}
            ),
        #{body := FirstBytes} = observed(),
        #{body := SecondBytes} = observed(),
        ?assertNotEqual(nomatch, binary:match(FirstBytes, <<"first">>)),
        ?assertNotEqual(nomatch, binary:match(SecondBytes, <<"second">>))
    end),
    fixture(
        #{
            <<"/v1/files">> => [json_step(#{<<"id">> => <<"file-stage">>})],
            <<"/v1/agents/environments/env-test/files">> => [Rejected]
        },
        fun(Client) ->
            {error, #{
                uploaded_file_id := <<"file-stage">>,
                upload_summary := #{confirmed_file_ids := [<<"file-stage">>]}
            }} =
                openai_beta_agents_environments_files:upload(Client, <<"env-test">>, #{
                    file => {<<"a.txt">>, <<"first">>}, path => <<"/workspace/a.txt">>
                }),
            _ = observed(),
            #{body := StagedBytes} = observed(),
            ?assertEqual(
                #{
                    <<"type">> => <<"file_id">>,
                    <<"file_id">> => <<"file-stage">>,
                    <<"path">> => <<"/workspace/a.txt">>
                },
                json:decode(StagedBytes)
            )
        end
    ),
    fixture(
        #{
            <<"/v1/files">> => [
                #{
                    response => #{
                        status => 200,
                        headers => #{<<"content-type">> => <<"application/json">>},
                        body => <<"{">>
                    }
                }
            ]
        },
        fun(Client) ->
            {error, #{upload_summary := #{unknown_outcomes := [<<"/workspace/a.txt">>]}}} =
                openai_beta_agents_environments_files:prepare(
                    Client,
                    #{<<"/workspace/a.txt">> => First},
                    #{extra_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]}
                ),
            _ = observed()
        end
    ),
    fixture(
        #{
            <<"/v1/files">> => [
                #{
                    response => #{
                        status => 500,
                        headers => #{<<"content-type">> => <<"application/json">>},
                        body => <<"{\"error\":{\"message\":\"unknown side effect\"}}">>
                    }
                }
            ]
        },
        fun(Client) ->
            {error, #{
                status := 500, upload_summary := #{unknown_outcomes := [<<"/workspace/a.txt">>]}
            }} =
                openai_beta_agents_environments_files:prepare(Client, #{
                    <<"/workspace/a.txt">> => First
                }),
            _ = observed()
        end
    ),
    ok = file:delete(First),
    ok = file:delete(Second),
    ok = file:del_dir(Directory).

artifact_pages(Config) ->
    Artifact = #{
        <<"id">> => <<"artifact-test">>,
        <<"session_id">> => <<"session-test">>,
        <<"turn_id">> => <<"turn-test">>,
        <<"path">> => <<"/workspace/a">>
    },
    ListPath = <<"/v1/agents/sessions/session-test/artifacts">>,
    Destination = filename:join(proplists:get_value(priv_dir, Config), "download.bin"),
    fixture(
        #{
            ListPath => lists:duplicate(
                2, json_step(#{<<"data">> => [Artifact], <<"has_more">> => false})
            ),
            <<"/v1/agents/sessions/session-test/artifacts/artifact-test/content">> => [
                json_step(#{<<"value">> => true}),
                json_step(#{<<"value">> => true})
            ]
        },
        fun(Client) ->
            {ok, RawClient} = openai:with_options(Client, #{
                default_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]
            }),
            lists:foreach(
                fun(ActiveClient) ->
                    {ok, Selector} = selector(ActiveClient),
                    {ok, Response} = openai_beta_agents_result_artifacts:download(
                        Selector, <<"/workspace/a">>, Destination
                    ),
                    ?assertEqual(
                        Artifact, openai_response:to_map(Response, #{exclude_unset => true})
                    ),
                    {ok, Bytes} = file:read_file(Destination),
                    ?assertEqual(#{<<"value">> => true}, json:decode(Bytes)),
                    _ = observed(),
                    _ = observed()
                end,
                [Client, RawClient]
            )
        end
    ),
    ok = file:delete(Destination),
    fixture(
        #{
            ListPath => [
                json_step(#{<<"data">> => [Artifact], <<"has_more">> => true}),
                json_step(#{
                    <<"data">> => [Artifact#{<<"id">> := <<"second">>}], <<"has_more">> => false
                })
            ]
        },
        fun(Client) ->
            {ok, Selector} = selector(Client),
            {error, #{kind := ambiguous_artifact}} = openai_beta_agents_result_artifacts:content(
                Selector, <<"/workspace/a">>
            ),
            _ = observed(),
            #{query := <<"after=artifact-test">>} = observed()
        end
    ),
    fixture(#{ListPath => [json_step(#{<<"data">> => [], <<"has_more">> => false})]}, fun(Client) ->
        {ok, Selector} = selector(Client),
        {error, #{kind := artifact_not_found}} = openai_beta_agents_result_artifacts:content(
            Selector, <<"/workspace/a">>
        ),
        _ = observed()
    end).

selector(Client) ->
    openai_beta_agents_sessions_artifacts:for_result(Client, #{
        turn => #{
            <<"id">> => <<"turn-test">>, <<"session_id">> => <<"session-test">>
        }
    }).

callback_modes(Config) ->
    #{<<"events">> := [Created | Tail], <<"tool_call">> := Call} = workflow(Config),
    Events = sse_step([Created, Call | Tail]),
    EventPath = <<"/v1/agents/sessions/session-test/events">>,
    lists:foreach(
        fun({Origin, Kind, DefaultRaw}) ->
            Routes =
                case Origin of
                    creation ->
                        #{<<"/v1/agents/sessions">> => [Events], EventPath => [json_step(null)]};
                    existing ->
                        #{
                            <<"/v1/agents/sessions/session-test">> => [
                                json_step(#{<<"status">> => <<"idle">>})
                            ],
                            EventPath => [Events, json_step(null), json_step(null)]
                        }
                end,
            fixture(Routes, fun(Client) ->
                ActiveClient =
                    case DefaultRaw of
                        false ->
                            Client;
                        true ->
                            {ok, Copy} = openai:with_options(Client, #{
                                default_headers => [{<<"X-Stainless-Raw-Response">>, <<"true">>}]
                            }),
                            Copy
                    end,
                Counter = counters:new(1, []),
                Params = #{
                    tool_handlers => #{
                        <<"echo">> => fun(Arguments) ->
                            counters:add(Counter, 1, 1),
                            Arguments
                        end
                    }
                },
                {ok, Container} =
                    case Origin of
                        creation ->
                            openai_beta_agents_sessions:create(
                                ActiveClient,
                                Params#{environment => #{<<"type">> => <<"none">>}, stream => true},
                                options(#{<<"mode">> => <<"beta_agents_sessions_create">>}, Kind)
                            );
                        existing ->
                            openai_beta_agents_sessions:stream(
                                ActiveClient, <<"session-test">>, Params#{input => <<"test">>}
                            )
                    end,
                Stream =
                    case {Origin, Kind, DefaultRaw} of
                        {creation, body, false} ->
                            {ok, Parsed} = openai_body:parse(Container),
                            Parsed;
                        {creation, normal, false} ->
                            Container;
                        {creation, _, _} ->
                            {ok, Parsed} = openai_response:parse(Container),
                            Parsed;
                        {existing, _, _} ->
                            Container
                    end,
                Initial = [
                    observed()
                 || _ <- lists:seq(
                        1,
                        case Origin of
                            creation -> 1;
                            existing -> 3
                        end
                    )
                ],
                case Origin of
                    creation ->
                        ok;
                    existing ->
                        lists:foreach(
                            fun(#{headers := Headers}) ->
                                ?assertEqual(
                                    false, maps:is_key(<<"x-stainless-raw-response">>, Headers)
                                )
                            end,
                            Initial
                        )
                end,
                try
                    {ok, _} = openai_agent_stream:get_final_result(Stream),
                    ?assertEqual(1, counters:get(Counter, 1)),
                    #{headers := ToolHeaders, body := ToolBytes} = observed(),
                    ?assertEqual(false, maps:is_key(<<"x-stainless-raw-response">>, ToolHeaders)),
                    #{<<"events">> := [#{<<"success">> := true}]} = json:decode(ToolBytes)
                after
                    ok = openai_stream:close(Stream),
                    case {Origin, Kind, DefaultRaw} of
                        {creation, body, false} -> ok = openai_body:release(Container);
                        _ -> ok
                    end
                end
            end)
        end,
        [
            {creation, normal, true},
            {existing, normal, true},
            {creation, raw, false},
            {creation, body, false},
            {creation, header_raw, false}
        ]
    ).

required_arguments(Config) ->
    {ok, ContractBytes} = file:read_file(
        filename:join(
            proplists:get_value(data_dir, Config), "required-contract-changes.json"
        )
    ),
    Changes = maps:get(<<"required_fields">>, json:decode(ContractBytes)),
    Parent = self(),
    {ok, Client} = openai:new(#{
        api_key => fun() ->
            Parent ! unexpected_credentials,
            <<"fake">>
        end,
        base_url => <<"https://127.0.0.1:1/v1">>,
        trust_env => false,
        max_retries => 0
    }),
    try
        lists:foreach(
            fun(Row) ->
                Required = maps:get(
                    maps:get(<<"name">>, Row), Changes, maps:get(<<"required_fields">>, Row)
                ),
                case [Field || Field <- Required, lists:member(Field, maps:get(<<"keys">>, Row))] of
                    [] ->
                        ok;
                    _ ->
                        OnlyIDs = maps:with(
                            maps:get(<<"path_ids">>, Row), maps:get(<<"kwargs">>, Row)
                        ),
                        lists:foreach(
                            fun(Kind) ->
                                {error, #{kind := invalid_argument}} = call(
                                    Client, Row#{<<"kwargs">> := OnlyIDs}, options(Row, Kind)
                                )
                            end,
                            [normal, raw, header_raw, body]
                        )
                end
            end,
            rows(Config)
        ),
        receive
            unexpected_credentials -> error(late_required_validation)
        after 0 -> ok
        end
    after
        ok = openai:close(Client)
    end.

callback_failures(Config) ->
    #{<<"events">> := [Created | Tail], <<"tool_call">> := Call} = workflow(Config),
    lists:foreach(
        fun(ReplyStatus) ->
            Reply =
                case ReplyStatus of
                    200 ->
                        json_step(null);
                    400 ->
                        #{
                            response => #{
                                status => 400,
                                headers => #{<<"content-type">> => <<"application/json">>},
                                body =>
                                    <<"{\"error\":{\"message\":\"not the registration race\"}}">>
                            }
                        }
                end,
            fixture(
                #{
                    <<"/v1/agents/sessions">> => [sse_step([Created, Call, Call | Tail])],
                    <<"/v1/agents/sessions/session-test/events">> => [Reply]
                },
                fun(Client) ->
                    Counter = counters:new(1, []),
                    {ok, Stream} = openai_beta_agents_sessions:create(Client, #{
                        environment => #{<<"type">> => <<"none">>},
                        stream => true,
                        tool_handlers => #{
                            <<"echo">> => fun(Arguments) ->
                                counters:add(Counter, 1, 1),
                                case maps:get(<<"value">>, Arguments, null) of
                                    0 -> error({private_data, <<"must-not-leak">>});
                                    _ -> null
                                end
                            end
                        }
                    }),
                    _ = observed(),
                    try
                        Result = openai_agent_stream:get_final_result(Stream),
                        _ =
                            case ReplyStatus of
                                200 ->
                                    {ok, _} = Result;
                                400 ->
                                    {error, #{status := 400}} = Result,
                                    {error, #{status := 400}} = openai_agent_stream:get_final_result(
                                        Stream
                                    )
                            end,
                        ?assertEqual(1, counters:get(Counter, 1)),
                        #{body := Bytes} = observed(),
                        #{
                            <<"events">> := [
                                #{<<"success">> := false, <<"error">> := <<"Tool handler failed.">>}
                            ]
                        } = json:decode(Bytes),
                        ?assertEqual(nomatch, binary:match(Bytes, <<"must-not-leak">>))
                    after
                        ok = openai_stream:close(Stream)
                    end
                end
            )
        end,
        [200, 400]
    ).

observation_eof(Config) ->
    #{<<"events">> := [Created | _]} = workflow(Config),
    fixture(
        #{
            <<"/v1/agents/sessions/session-test">> => [json_step(#{<<"status">> => <<"idle">>})],
            <<"/v1/agents/sessions/session-test/events">> => [sse_step([Created]), json_step(null)]
        },
        fun(Client) ->
            {ok, Stream} = openai_beta_agents_sessions:stream(Client, <<"session-test">>, #{
                input => <<"test">>
            }),
            _ = observed(),
            _ = observed(),
            _ = observed(),
            try
                {error, #{kind := observation_failed}} = openai_agent_stream:get_final_result(
                    Stream
                )
            after
                ok = openai_stream:close(Stream)
            end
        end
    ).

%% Deliberately invalid arguments cross the public type boundary.
boundary_call(Module, Function, Arguments) ->
    apply(Module, Function, Arguments).
