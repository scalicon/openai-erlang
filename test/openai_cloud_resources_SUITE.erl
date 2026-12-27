%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_cloud_resources_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([
    all/0,
    suite/0,
    init_per_testcase/2,
    end_per_testcase/2,
    methods/1,
    deprecated_wire/1,
    errors/1,
    polling/1,
    helpers/1,
    bulk_failure/1,
    model_graph/1,
    bulk_close/1,
    bulk_late_success/1
]).
-export([parameters/1, invalid/1, limits/1, retries/1, bulk_owner_death/1]).
-export([capture_replay/1]).
-export([upload_mailbox/1, upload_ids/1, grader_variants/1]).
-export([cleanup_confirmation/1]).

all() ->
    [
        methods,
        deprecated_wire,
        errors,
        polling,
        helpers,
        bulk_failure,
        model_graph,
        bulk_close,
        bulk_late_success,
        parameters,
        invalid,
        limits,
        retries,
        bulk_owner_death,
        capture_replay,
        upload_mailbox,
        cleanup_confirmation,
        upload_ids,
        grader_variants
    ].

suite() ->
    [{timetrap, {seconds, 180}}].

mailbox_seed() ->
    Tag = make_ref(),
    ForeignReply = make_ref(),
    {Dead, Setup} = spawn_monitor(fun() ->
        ok
    end),
    down(Dead, Setup),
    ForeignMonitor = monitor(process, Dead),
    Notification = {'DOWN', ForeignMonitor, process, Dead, noproc},
    self() ! {application, Tag, 1},
    self() ! {http_reply, ForeignReply, application_data},
    self() ! {application, Tag, 2},
    await_mailbox(Notification, erlang:monotonic_time(millisecond) + 1000),
    #{tag => Tag, reply => ForeignReply, notification => Notification}.

%% Establish a queued real monitor notification without receiving/re-enqueuing
%% it. Yield only until the observable precondition holds; no timed sleep.
await_mailbox(Notification, Deadline) ->
    {messages, Queued} = process_info(self(), messages),
    case lists:member(Notification, Queued) of
        true ->
            ok;
        false ->
            true = erlang:monotonic_time(millisecond) < Deadline,
            _ = erlang:yield(),
            await_mailbox(Notification, Deadline)
    end.

mailbox_preserved(#{tag := Tag, reply := Reply, notification := Notification}) ->
    receive
        {application, Tag, 1} -> ok
    after 0 -> error(application_message_lost)
    end,
    receive
        {http_reply, Reply, application_data} -> ok
    after 0 -> error(foreign_reply_lost)
    end,
    receive
        {application, Tag, 2} -> ok
    after 0 -> error(application_order_lost)
    end,
    receive
        Notification -> ok
    after 0 -> error(foreign_monitor_lost)
    end.

upload_calls() ->
    [
        #{
            module => openai_vector_stores_files,
            method => upload,
            params => #{file => {<<"a.txt">>, <<"a">>}}
        },
        #{
            module => openai_vector_stores_files,
            method => upload_and_poll,
            params => #{file => {<<"a.txt">>, <<"a">>}}
        },
        #{
            module => openai_vector_stores_file_batches,
            method => upload_and_poll,
            params => #{files => [{<<"a.txt">>, <<"a">>}]}
        }
    ].

upload_mailbox(_) ->
    lists:foreach(
        fun(#{module := Module, method := Method, params := Params}) ->
            File = step(<<"{\"id\":\"file\"}">>),
            Attached = step(<<"{\"id\":\"file\",\"status\":\"completed\"}">>),
            Batch = step(<<"{\"id\":\"batch\",\"file_counts\":{\"in_progress\":0}}">>),
            Routes =
                case {Module, Method} of
                    {openai_vector_stores_file_batches, _} ->
                        #{
                            <<"/v1/files">> => [File],
                            <<"/v1/vector_stores/vs/file_batches">> => [Batch],
                            <<"/v1/vector_stores/vs/file_batches/batch">> => [Batch]
                        };
                    {_, upload} ->
                        #{
                            <<"/v1/files">> => [File],
                            <<"/v1/vector_stores/vs/files">> => [Attached]
                        };
                    _ ->
                        #{
                            <<"/v1/files">> => [File],
                            <<"/v1/vector_stores/vs/files">> => [Attached],
                            <<"/v1/vector_stores/vs/files/file">> => [Attached]
                        }
                end,
            with(Routes, fun(C) ->
                Seed = mailbox_seed(),
                {ok, _} = apply(Module, Method, [C, <<"vs">>, Params]),
                mailbox_preserved(Seed)
            end),
            with(
                #{<<"/v1/files">> => [step(<<"{\"error\":{\"message\":\"controlled\"}}">>, 400)]},
                fun(C) ->
                    Seed = mailbox_seed(),
                    ?assertMatch(
                        {error, #{
                            kind := bad_request, upload_summary := #{local_cleanup := confirmed}
                        }},
                        apply(Module, Method, [C, <<"vs">>, Params])
                    ),
                    mailbox_preserved(Seed)
                end
            ),
            controlled_bulk(fun(C) ->
                Parent = self(),
                {Pid, M} = spawn_monitor(fun() ->
                    Seed = mailbox_seed(),
                    Result = apply(Module, Method, [C, <<"vs">>, Params]),
                    mailbox_preserved(Seed),
                    Parent ! {mailbox_cancel_result, Result}
                end),
                H = upload_handler(),
                {ok, Coordinator, Context, _} = openai_client:http_target(C),
                CM = monitor(process, Coordinator),
                Ps = [{P, monitor(process, P)} || P <- resources()],
                case openai:close(C) of
                    ok -> ok;
                    {error, #{kind := timeout, close_state := closing}} -> ok
                end,
                receive
                    {'DOWN', CM, process, Coordinator, {shutdown, {client_closed, Context}}} -> ok
                after 5000 -> error(cleanup_unconfirmed)
                end,
                receive
                    {mailbox_cancel_result, Result} ->
                        ?assertMatch(
                            {error, #{upload_summary := #{local_cleanup := confirmed}}}, Result
                        )
                after 5000 -> error(helper_did_not_finish)
                end,
                down(Pid, M),
                lists:foreach(
                    fun({P, Ref}) ->
                        down(P, Ref)
                    end,
                    Ps
                ),
                H ! {upload_reply, 200, <<"{}">>},
                ok
            end)
        end,
        upload_calls()
    ).

%% Deterministic signal-delivery boundary: the cleanup RPC has failed, while
%% the independent context-proof monitor is deliberately held by a gate.
%% The stand-in sends a real monitor DOWN (never a forged mailbox message).
cleanup_confirmation(_) ->
    {ok, C} = openai:new(#{api_key => <<"fake">>, trust_env => false}),
    {ok, _, Context, _} = openai_client:http_target(C),
    ok = openai:close(C),
    Parent = self(),
    Gate = spawn(fun() ->
        receive
            release -> exit({shutdown, {client_closed, Context}});
            stop -> ok
        end
    end),
    {Helper, HM} = spawn_monitor(fun() ->
        CM = monitor(process, Gate),
        Seed = mailbox_seed(),
        State = cleanup_state(C, Context, CM),
        Parent ! {proof_monitor, self(), CM},
        Result = openai_vector_store_helpers:cleanup_barrier(State, make_ref(), 2000),
        mailbox_preserved(Seed),
        Parent ! {proof_result, self(), Result}
    end),
    try
        receive
            {proof_monitor, Helper, _} -> ok
        after 2000 -> error(no_proof_monitor)
        end,
        await_proof_wait(Helper, erlang:monotonic_time(millisecond) + 2000),
        Gate ! release,
        receive
            {proof_result, Helper, Result} -> ?assertEqual({ok, true}, Result)
        after 2000 -> error(no_proof_result)
        end,
        down(Helper, HM)
    after
        exit(Gate, kill),
        exit(Helper, kill)
    end,
    %% Exhausted cancellation budget is legitimately unconfirmed; it must not
    %% be replaced by a fresh per-driver budget or certified by an unrelated DOWN.
    M = make_ref(),
    State = (cleanup_state(C, Context, M))#{
        cancel_deadline := erlang:monotonic_time(millisecond) - 1
    },
    ?assertMatch(
        {{error, #{kind := cleanup_timeout}}, false},
        openai_vector_store_helpers:cleanup_barrier(State, make_ref(), 2000)
    ),
    self() ! {'DOWN', M, process, self(), normal},
    ?assertMatch(
        {{error, #{kind := cleanup_timeout}}, false},
        openai_vector_store_helpers:cleanup_barrier(State, make_ref(), 2000)
    ),
    ok.

cleanup_state(Client, Context, Monitor) ->
    #{
        client => Client,
        context => Context,
        coordinator_monitor => Monitor,
        cancel_deadline => infinity,
        closed_proof => false,
        queue => [],
        active => #{},
        limit => 1,
        uploaded => [],
        failed => [],
        unknown => [],
        not_started => [],
        stopping => true,
        cleanup => confirmed
    }.

%% Observe the receive barrier rather than depending on scheduler speed/sleeps.
await_proof_wait(Helper, Deadline) ->
    case process_info(Helper, [current_function, status]) of
        [
            {current_function, {openai_vector_store_helpers, await_cleanup_proof, 3}},
            {status, waiting}
        ] ->
            ok;
        undefined ->
            error(proof_wait_abandoned);
        _ ->
            receive
                {proof_result, Helper, Result} -> error({proof_wait_abandoned, Result})
            after 0 ->
                case erlang:monotonic_time(millisecond) < Deadline of
                    true ->
                        erlang:yield(),
                        await_proof_wait(Helper, Deadline);
                    false ->
                        error(no_proof_wait)
                end
            end
    end.

upload_ids(_) ->
    Counts = atomics:new(2, []),
    Producer = #{
        open => fun() ->
            atomics:add(Counts, 2, 1),
            {ok, empty}
        end,
        next => fun(S, _) ->
            {eof, S}
        end,
        close => fun(_) ->
            ok
        end,
        length => 0
    },
    Part = {<<"a.txt">>, {producer, Producer}},
    with(
        #{},
        #{
            api_key => fun() ->
                atomics:add(Counts, 1, 1),
                <<"fake">>
            end
        },
        fun(C) ->
            lists:foreach(
                fun(#{module := Module, method := Method}) ->
                    Params =
                        case Module of
                            openai_vector_stores_files -> #{file => Part};
                            _ -> #{files => [Part]}
                        end,
                    lists:foreach(
                        fun(ID) ->
                            ?assertMatch(
                                {error, #{kind := invalid_argument}},
                                apply(Module, Method, [C, ID, Params])
                            )
                        end,
                        [<<>>, null, undefined, 0, false, [], #{}, <<255>>, <<".">>, <<"..">>]
                    )
                end,
                upload_calls()
            ),
            lists:foreach(
                fun(IDs) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        apply(openai_vector_stores_files, create_and_poll, [C, IDs, #{}, #{}])
                    )
                end,
                [
                    #{vector_store_id => <<>>, file_id => <<"file">>},
                    #{vector_store_id => <<"vs">>, file_id => <<>>},
                    #{vector_store_id => <<"vs">>, file_id => 0},
                    #{vector_store_id => null, file_id => <<"file">>},
                    #{vector_store_id => <<"vs">>, file_id => <<255>>},
                    #{vector_store_id => <<"vs">>, file_id => <<"..">>},
                    #{vector_store_id => <<"vs">>},
                    #{vector_store_id => <<"vs">>, file_id => <<"file">>, extra => true}
                ]
            ),
            ?assertEqual(0, atomics:get(Counts, 1)),
            ?assertEqual(0, atomics:get(Counts, 2)),
            receive
                {fixture_request, _, _} -> error(unexpected_http)
            after 0 -> ok
            end
        end
    ).

-doc "Exercise nested grader variants and repeated parsing across three response modes.".
grader_variants(Config) ->
    {ok, FixtureBytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "graders.json")
    ),
    lists:foreach(
        fun(
            #{
                <<"module">> := ModuleName,
                <<"method">> := FunctionName,
                <<"mode">> := ModeName,
                <<"data">> := Data,
                <<"params">> := Params,
                <<"expected">> := Expected
            }
        ) ->
            Module = binary_to_atom(ModuleName),
            Function = binary_to_atom(FunctionName),
            Mode = binary_to_atom(ModeName),
            Args =
                case Function of
                    retrieve -> [<<"job">>];
                    _ -> [Params]
                end,
            Path =
                case Function of
                    retrieve -> <<"/v1/fine_tuning/jobs/job">>;
                    _ -> <<"/v1/fine_tuning/alpha/graders/validate">>
                end,
            Bytes = iolist_to_binary(json:encode(Data)),
            lists:foreach(
                fun(Kind) ->
                    with(
                        #{Path => [step(Bytes)], <<"/v1/models">> => [step(<<"{\"data\":[]}">>)]},
                        fun(Client) ->
                            {ok, Container} = apply(
                                Module, Function, [Client | Args] ++ [options(Kind, Mode)]
                            ),
                            Response =
                                case Kind of
                                    normal ->
                                        Container;
                                    raw ->
                                        ?assertEqual(Bytes, openai_response:body(Container)),
                                        ?assertEqual(
                                            <<"req_basic">>, openai_response:request_id(Container)
                                        ),
                                        {ok, Parsed} = openai_response:parse(Container),
                                        ?assertEqual(
                                            {ok, Parsed}, openai_response:parse(Container)
                                        ),
                                        Parsed;
                                    body ->
                                        {ok, Parsed} = openai_body:parse(Container),
                                        ?assertEqual({ok, Parsed}, openai_body:parse(Container)),
                                        ?assertEqual({ok, Bytes}, openai_body:read(Container)),
                                        ?assertMatch(
                                            #{request_id := <<"req_basic">>},
                                            openai_body:metadata(Container)
                                        ),
                                        Parsed
                                end,
                            ?assertMatch(
                                #{status := 200, request_id := <<"req_basic">>},
                                openai_response:metadata(Response)
                            ),
                            lists:foreach(
                                fun(
                                    #{
                                        <<"options">> := Options,
                                        <<"native">> := Native,
                                        <<"json">> := JSON
                                    }
                                ) ->
                                    DumpOptions = maps:from_list([
                                        {binary_to_atom(Key), Value}
                                     || {Key, Value} <- maps:to_list(Options)
                                    ]),
                                    ?assertEqual(
                                        Native,
                                        openai_response:to_map(Response, DumpOptions#{
                                            mode => native
                                        })
                                    ),
                                    ?assertEqual(
                                        JSON,
                                        openai_response:to_map(Response, DumpOptions#{mode => json})
                                    ),
                                    ?assertEqual(
                                        JSON,
                                        json:decode(openai_response:to_json(Response, DumpOptions))
                                    )
                                end,
                                Expected
                            ),
                            {ok, _} = openai_models:list(Client),
                            Monitors = [{Pid, monitor(process, Pid)} || Pid <- resources()],
                            ok = openai:close(Client),
                            lists:foreach(
                                fun({Pid, MonitorRef}) ->
                                    down(Pid, MonitorRef)
                                end,
                                Monitors
                            ),
                            case Kind of
                                body ->
                                    {ok, Response} = openai_body:parse(Container),
                                    ok = openai_body:release(Container);
                                raw ->
                                    ?assertEqual({ok, Response}, openai_response:parse(Container));
                                _ ->
                                    ok
                            end
                        end
                    )
                end,
                [normal, raw, body]
            )
        end,
        json:decode(FixtureBytes)
    ).

init_per_testcase(_, Client) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    Client.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

cases() ->
    [
        {openai_batches, create,
            [
                #{
                    completion_window => <<"24h">>,
                    endpoint => <<"/v1/responses">>,
                    input_file_id => <<"fixture">>
                }
            ],
            batch, false, <<"/v1/batches">>},
        {openai_batches, retrieve, [<<"fixture">>], batch, false, <<"/v1/batches/fixture">>},
        {openai_batches, list, [#{}], batch, true, <<"/v1/batches">>},
        {openai_batches, cancel, [<<"fixture">>], batch, false, <<"/v1/batches/fixture/cancel">>},
        {openai_fine_tuning_alpha_graders, run,
            [
                #{
                    grader => #{
                        type => <<"string_check">>,
                        name => <<"check">>,
                        input => <<"ok">>,
                        reference => <<"ok">>,
                        operation => <<"eq">>
                    },
                    model_sample => <<"fixture">>
                }
            ],
            grader_run_response, false, <<"/v1/fine_tuning/alpha/graders/run">>},
        {openai_fine_tuning_alpha_graders, validate,
            [
                #{
                    grader => #{
                        type => <<"string_check">>,
                        name => <<"check">>,
                        input => <<"ok">>,
                        reference => <<"ok">>,
                        operation => <<"eq">>
                    }
                }
            ],
            grader_validate_response, false, <<"/v1/fine_tuning/alpha/graders/validate">>},
        {openai_fine_tuning_checkpoints_permissions, create,
            [<<"fixture">>, #{project_ids => <<"fixture">>}], permission_create_response, true,
            <<"/v1/fine_tuning/checkpoints/fixture/permissions">>},
        {openai_fine_tuning_checkpoints_permissions, retrieve, [<<"fixture">>, #{}],
            permission_retrieve_response, false,
            <<"/v1/fine_tuning/checkpoints/fixture/permissions">>},
        {openai_fine_tuning_checkpoints_permissions, list, [<<"fixture">>, #{}],
            permission_list_response, true, <<"/v1/fine_tuning/checkpoints/fixture/permissions">>},
        {openai_fine_tuning_checkpoints_permissions, delete,
            [#{fine_tuned_model_checkpoint => <<"fixture">>, permission_id => <<"fixture">>}],
            permission_delete_response, false,
            <<"/v1/fine_tuning/checkpoints/fixture/permissions/fixture">>},
        {openai_fine_tuning_jobs, create,
            [#{model => <<"fixture">>, training_file => <<"fixture">>}], fine_tuning_job, false,
            <<"/v1/fine_tuning/jobs">>},
        {openai_fine_tuning_jobs, retrieve, [<<"fixture">>], fine_tuning_job, false,
            <<"/v1/fine_tuning/jobs/fixture">>},
        {openai_fine_tuning_jobs, list, [#{}], fine_tuning_job, true, <<"/v1/fine_tuning/jobs">>},
        {openai_fine_tuning_jobs, cancel, [<<"fixture">>], fine_tuning_job, false,
            <<"/v1/fine_tuning/jobs/fixture/cancel">>},
        {openai_fine_tuning_jobs, list_events, [<<"fixture">>, #{}], fine_tuning_job_event, true,
            <<"/v1/fine_tuning/jobs/fixture/events">>},
        {openai_fine_tuning_jobs, pause, [<<"fixture">>], fine_tuning_job, false,
            <<"/v1/fine_tuning/jobs/fixture/pause">>},
        {openai_fine_tuning_jobs, resume, [<<"fixture">>], fine_tuning_job, false,
            <<"/v1/fine_tuning/jobs/fixture/resume">>},
        {openai_fine_tuning_jobs_checkpoints, list, [<<"fixture">>, #{}],
            fine_tuning_job_checkpoint, true, <<"/v1/fine_tuning/jobs/fixture/checkpoints">>},
        {openai_vector_stores, create, [#{}], vector_store, false, <<"/v1/vector_stores">>},
        {openai_vector_stores, retrieve, [<<"fixture">>], vector_store, false,
            <<"/v1/vector_stores/fixture">>},
        {openai_vector_stores, update, [<<"fixture">>, #{}], vector_store, false,
            <<"/v1/vector_stores/fixture">>},
        {openai_vector_stores, list, [#{}], vector_store, true, <<"/v1/vector_stores">>},
        {openai_vector_stores, delete, [<<"fixture">>], vector_store_deleted, false,
            <<"/v1/vector_stores/fixture">>},
        {openai_vector_stores, search, [<<"fixture">>, #{query => <<"fixture">>}],
            vector_store_search_response, true, <<"/v1/vector_stores/fixture/search">>},
        {openai_vector_stores_files, create, [<<"fixture">>, #{file_id => <<"fixture">>}],
            vector_store_file, false, <<"/v1/vector_stores/fixture/files">>},
        {openai_vector_stores_files, retrieve,
            [#{vector_store_id => <<"fixture">>, file_id => <<"fixture">>}], vector_store_file,
            false, <<"/v1/vector_stores/fixture/files/fixture">>},
        {openai_vector_stores_files, update,
            [
                #{vector_store_id => <<"fixture">>, file_id => <<"fixture">>},
                #{attributes => #{<<"checked">> => true}}
            ],
            vector_store_file, false, <<"/v1/vector_stores/fixture/files/fixture">>},
        {openai_vector_stores_files, list, [<<"fixture">>, #{}], vector_store_file, true,
            <<"/v1/vector_stores/fixture/files">>},
        {openai_vector_stores_files, delete,
            [#{vector_store_id => <<"fixture">>, file_id => <<"fixture">>}],
            vector_store_file_deleted, false, <<"/v1/vector_stores/fixture/files/fixture">>},
        {openai_vector_stores_files, content,
            [#{vector_store_id => <<"fixture">>, file_id => <<"fixture">>}], file_content_response,
            true, <<"/v1/vector_stores/fixture/files/fixture/content">>},
        {openai_vector_stores_file_batches, create, [<<"fixture">>, #{}], vector_store_file_batch,
            false, <<"/v1/vector_stores/fixture/file_batches">>},
        {openai_vector_stores_file_batches, retrieve,
            [#{vector_store_id => <<"fixture">>, batch_id => <<"fixture">>}],
            vector_store_file_batch, false, <<"/v1/vector_stores/fixture/file_batches/fixture">>},
        {openai_vector_stores_file_batches, cancel,
            [#{vector_store_id => <<"fixture">>, batch_id => <<"fixture">>}],
            vector_store_file_batch, false,
            <<"/v1/vector_stores/fixture/file_batches/fixture/cancel">>},
        {openai_vector_stores_file_batches, list_files,
            [#{vector_store_id => <<"fixture">>, batch_id => <<"fixture">>}, #{}],
            vector_store_file, true, <<"/v1/vector_stores/fixture/file_batches/fixture/files">>}
    ].

step(Bytes) ->
    step(Bytes, 200).

step(Bytes, Status) ->
    #{
        response => #{
            status => Status,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_basic">>,
                <<"retry-after-ms">> => <<"1">>
            },
            body => Bytes
        }
    }.

with(Routes, Fun) ->
    with(Routes, #{}, Fun).

with(Routes, Extra, Fun) ->
    F = openai_https_fixture:start(#{observer => self(), routes => Routes}),
    {ok, C} = openai:new(
        maps:merge(
            #{
                api_key => <<"fake">>,
                base_url => <<(maps:get(url, F))/binary, "v1">>,
                tls => #{cacerts => maps:get(cacerts, F)},
                trust_env => false,
                max_retries => 0
            },
            Extra
        )
    ),
    try
        Fun(C),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

observed() ->
    receive
        {fixture_request, _, Info} -> Info
    after 3000 -> error(no_request)
    end.

resources() ->
    [
        P
     || P <- processes(),
        lists:member(initial(P), [openai_client, openai_http, gun, openai_connection_worker])
    ].

initial(P) ->
    try proc_lib:initial_call(P) of
        {M, _, _} -> M;
        _ -> undefined
    catch
        _:_ -> undefined
    end.

down(P, M) ->
    receive
        {'DOWN', M, process, P, _} -> ok
    after 5000 -> error(resource_alive)
    end.

options(normal, _) ->
    #{};
options(K, M) ->
    #{response_mode => {K, M}}.

material(V, true) ->
    openai_page:to_map(V);
material(V, false) ->
    openai_response:to_map(V).

bytes(false) ->
    <<"{\"id\":\"fixture\",\"unknown\":{\"enabled\":true,\"null\":null}}">>;
bytes(true) ->
    <<"{\"object\":\"list\",\"data\":[{\"id\":\"fixture\",\"unknown\":true}],\"has_more\":false}">>.

-doc "Compare all legacy calls, including the single-response alias, with Python 3.76.1 sync and async wire fixtures.".
deprecated_wire(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "deprecated_wire.json")
    ),
    Rows = json:decode(Bytes),
    ?assertEqual(15, length(Rows)),
    ?assertEqual(
        14,
        length(lists:usort([{maps:get(<<"verb">>, Row), maps:get(<<"path">>, Row)} || Row <- Rows]))
    ),
    lists:foreach(fun legacy_request/1, Rows).

legacy_request(#{
    <<"resource">> := Resource,
    <<"method">> := Name,
    <<"params">> := Params,
    <<"path">> := Path,
    <<"verb">> := Verb,
    <<"body">> := Body,
    <<"query">> := Query,
    <<"auth">> := Auth,
    <<"header">> := Header
}) ->
    Module =
        case Resource of
            <<"completions">> -> openai_completions;
            <<"fine_tuning.alpha.graders">> -> openai_fine_tuning_alpha_graders;
            <<"fine_tuning.jobs">> -> openai_fine_tuning_jobs;
            <<"fine_tuning.jobs.checkpoints">> -> openai_fine_tuning_jobs_checkpoints;
            <<"fine_tuning.checkpoints.permissions">> -> openai_fine_tuning_checkpoints_permissions
        end,
    Method = binary_to_existing_atom(Name),
    Args = legacy_args(Params),
    Page =
        Method =:= list orelse Method =:= list_events orelse
            (Module =:= openai_fine_tuning_checkpoints_permissions andalso Method =:= create),
    Cursor = Method =:= list orelse Method =:= list_events,
    Success =
        case Cursor of
            true ->
                [
                    step(
                        iolist_to_binary(
                            json:encode(#{
                                <<"object">> => <<"list">>,
                                <<"data">> => [#{<<"id">> => <<"item">>}],
                                <<"last_id">> => <<"boundary">>,
                                <<"has_more">> => true
                            })
                        )
                    ),
                    step(bytes(true))
                ];
            false ->
                [step(bytes(Page))]
        end,
    with(#{Path => Success ++ [step(<<"{}">>, 400)]}, fun(Client) ->
        Options = #{extra_headers => [{<<"X-Test">>, <<"compat">>}]},
        {ok, Result} = apply(Module, Method, [Client | Args] ++ [Options]),
        ?assert(is_map(material(Result, Page))),
        #{
            method := Verb,
            path := Path,
            authorization := Auth,
            headers := #{<<"x-test">> := Header},
            query := RawQuery,
            body := RawBody
        } = observed(),
        ?assertEqual(
            lists:sort(maps:to_list(Query)), lists:sort(uri_string:dissect_query(RawQuery))
        ),
        case Body of
            null -> ?assertEqual(<<>>, RawBody);
            _ -> ?assertEqual(Body, json:decode(RawBody))
        end,
        case {Page, Cursor} of
            {true, true} ->
                ?assert(openai_page:has_next_page(Result)),
                After =
                    case Module of
                        openai_fine_tuning_checkpoints_permissions -> <<"boundary">>;
                        _ -> <<"item">>
                    end,
                {ok, Next} = openai_page:get_next_page(Result),
                #{path := Path, query := NextQuery} = observed(),
                ?assertEqual(
                    lists:sort(maps:to_list(Query#{<<"after">> := After})),
                    lists:sort(uri_string:dissect_query(NextQuery))
                ),
                ?assertNot(openai_page:has_next_page(Next));
            {true, false} ->
                ?assertEqual(null, openai_page:next_page_info(Result));
            _ ->
                ok
        end,
        ?assertMatch({error, #{status := 400}}, apply(Module, Method, [Client | Args])),
        #{method := Verb, path := Path} = observed()
    end).

legacy_args(#{<<"permission_id">> := Permission, <<"fine_tuned_model_checkpoint">> := Checkpoint}) ->
    [#{permission_id => Permission, fine_tuned_model_checkpoint => Checkpoint}];
legacy_args(#{<<"fine_tuned_model_checkpoint">> := Checkpoint} = Params) ->
    [Checkpoint, maps:remove(<<"fine_tuned_model_checkpoint">>, Params)];
legacy_args(#{<<"fine_tuning_job_id">> := Job} = Params) when map_size(Params) =:= 1 -> [Job];
legacy_args(#{<<"fine_tuning_job_id">> := Job} = Params) ->
    [Job, maps:remove(<<"fine_tuning_job_id">>, Params)];
legacy_args(Params) ->
    [Params].

methods(_) ->
    lists:foreach(
        fun({M, F, Args, Mode, Page}) ->
            lists:foreach(
                fun(Kind) ->
                    io:format("~p:~p ~p~n", [M, F, Kind]),
                    B = bytes(Page),
                    with(#{path(M, F, Args) => [step(B)]}, fun(C) ->
                        Cast =
                            case Page of
                                true -> page;
                                false -> Mode
                            end,
                        {ok, Container} = apply(M, F, [C | Args] ++ [options(Kind, Cast)]),
                        _ = observed(),
                        V =
                            case Kind of
                                normal ->
                                    Container;
                                raw ->
                                    ?assertEqual(B, openai_response:body(Container)),
                                    {ok, X} = openai_response:parse(Container),
                                    ?assertEqual({ok, X}, openai_response:parse(Container)),
                                    X;
                                body ->
                                    {ok, X} = openai_body:parse(Container),
                                    ?assertEqual({ok, X}, openai_body:parse(Container)),
                                    ?assertEqual({ok, B}, openai_body:read(Container)),
                                    X
                            end,
                        Expected = material(V, Page),
                        ?assert(is_map(Expected)),
                        case Page of
                            true ->
                                [Item] = maps:get(<<"data">>, Expected),
                                ?assertEqual(true, maps:get(<<"unknown">>, Item));
                            false ->
                                ?assertEqual(
                                    #{<<"enabled">> => true, <<"null">> => null},
                                    maps:get(<<"unknown">>, Expected)
                                )
                        end,
                        Ps = [{P, monitor(process, P)} || P <- resources()],
                        ok = openai:close(C),
                        ?assertEqual(Expected, material(V, Page)),
                        case Kind of
                            body ->
                                ?assertEqual({ok, V}, openai_body:parse(Container)),
                                ok = openai_body:release(Container);
                            raw ->
                                ?assertEqual({ok, V}, openai_response:parse(Container));
                            _ ->
                                ok
                        end,
                        lists:foreach(
                            fun({P, Ref}) ->
                                down(P, Ref)
                            end,
                            Ps
                        )
                    end)
                end,
                [normal, raw, body]
            )
        end,
        [{M, F, A, Mode, P} || {M, F, A, Mode, P, _} <- cases()]
    ).

path(M, F, A) ->
    hd([P || {M0, F0, A0, _, _, P} <- cases(), {M0, F0, A0} =:= {M, F, A}]).

%% Sanitized real curl responses; original entity hashes/slot provenance are in
%% captures.json. Same inputs are parsed by unchanged pinned model/Page code.
capture_replay(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "captures.json")
    ),
    lists:foreach(
        fun(
            #{<<"module">> := MB, <<"method">> := FB, <<"status">> := Status, <<"body">> := Body} =
                Row
        ) ->
            Module = binary_to_atom(MB),
            Function = binary_to_atom(FB),
            [{_, _, Args, Mode, Page, Path}] = [
                Case
             || {M, F, _, _, _, _} = Case <- cases(), M =:= Module, F =:= Function
            ],
            Cast =
                case Page of
                    true -> page;
                    false -> Mode
                end,
            lists:foreach(
                fun(Kind) ->
                    with(#{Path => [step(Body, Status)]}, fun(C) ->
                        Result = apply(Module, Function, [C | Args] ++ [options(Kind, Cast)]),
                        case Status of
                            200 ->
                                {ok, Container} = Result,
                                V =
                                    case Kind of
                                        normal ->
                                            Container;
                                        raw ->
                                            ?assertEqual(Body, openai_response:body(Container)),
                                            {ok, R} = openai_response:parse(Container),
                                            ?assertEqual({ok, R}, openai_response:parse(Container)),
                                            R;
                                        body ->
                                            {ok, R} = openai_body:parse(Container),
                                            ?assertEqual({ok, R}, openai_body:parse(Container)),
                                            R
                                    end,
                                ?assertEqual(maps:get(<<"expected">>, Row), material(V, Page)),
                                case Kind of
                                    body -> ok = openai_body:release(Container);
                                    _ -> ok
                                end;
                            _ ->
                                ?assertMatch({error, #{status := Status, raw_body := Body}}, Result)
                        end
                    end)
                end,
                [normal, raw, body]
            )
        end,
        json:decode(Bytes)
    ).

parameters(_) ->
    with(#{<<"/v1/vector_stores">> => [step(<<"{}">>)]}, fun(C) ->
        {ok, _} = openai_vector_stores:create(
            C,
            #{
                name => <<"before">>,
                expires_after => #{anchor => <<"last_active_at">>, days => undefined}
            },
            #{
                extra_body => #{name => <<"after">>},
                extra_query => #{<<"q">> => <<"x">>},
                extra_headers => [{<<"OpenAI-Beta">>, <<"custom">>}]
            }
        ),
        #{body := B, query := Q, headers := H} = observed(),
        ?assertEqual(<<"q=x">>, Q),
        ?assertEqual(<<"custom">>, maps:get(<<"openai-beta">>, H)),
        ?assertEqual(
            #{
                <<"name">> => <<"after">>,
                <<"expires_after">> => #{<<"anchor">> => <<"last_active_at">>}
            },
            json:decode(B)
        )
    end),
    with(#{<<"/v1/vector_stores/a%2Fb%20%25">> => [step(<<"{}">>)]}, fun(C) ->
        {ok, _} = openai_vector_stores:retrieve(C, <<"a/b %">>),
        ?assertEqual(<<"/v1/vector_stores/a%2Fb%20%25">>, maps:get(path, observed()))
    end),
    Counter = atomics:new(1, []),
    with(
        #{<<"/v1/vector_stores">> => [step(<<"{\"data\":[]}">>)]},
        #{
            api_key => fun() ->
                atomics:add(Counter, 1, 1),
                <<"bearer">>
            end,
            admin_api_key => <<"admin">>
        },
        fun(C) ->
            {ok, _} = openai_vector_stores:list(C, #{}),
            ?assertEqual(<<"Bearer bearer">>, maps:get(authorization, observed())),
            ?assertEqual(1, atomics:get(Counter, 1))
        end
    ),
    PermissionCounter = atomics:new(1, []),
    with(
        #{<<"/v1/fine_tuning/checkpoints/check/permissions">> => [step(<<"{\"data\":[]}">>)]},
        #{
            api_key => fun() ->
                atomics:add(PermissionCounter, 1, 1),
                <<"bearer">>
            end,
            admin_api_key => <<"admin">>
        },
        fun(C) ->
            {ok, _} = invoke_permissions(openai_fine_tuning_checkpoints_permissions, C),
            ?assertEqual(<<"Bearer bearer">>, maps:get(authorization, observed())),
            ?assertEqual(1, atomics:get(PermissionCounter, 1))
        end
    ).

%% Exercise the deprecated operation through the same public resource dispatch as cases/0.
invoke_permissions(Module, Client) -> Module:list(Client, <<"check">>, #{}).

invalid(_) ->
    Count = atomics:new(1, []),
    with(
        #{},
        #{
            api_key => fun() ->
                atomics:add(Count, 1, 1),
                <<"fake">>
            end
        },
        fun(C) ->
            Calls = [
                {openai_batches, create, [C, #{}]},
                {openai_fine_tuning_jobs, create, [C, #{model => <<"m">>}]},
                {openai_vector_stores, create, [C, #{name => <<"a">>, <<"name">> => <<"b">>}]},
                {openai_vector_stores, retrieve, [C, <<>>]},
                {openai_vector_stores_files, retrieve, [C, #{vector_store_id => <<"vs">>}]},
                {openai_vector_stores, create, [C, #{}, #{body_limits => #{decoded_bytes => -1}}]},
                {openai_vector_stores_file_batches, upload_and_poll, [
                    C, <<"vs">>, #{files => []}, #{max_concurrency => 0}
                ]}
            ],
            lists:foreach(
                fun({Module, Function, Args}) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}}, apply(Module, Function, Args)
                    )
                end,
                Calls
            ),
            ?assertEqual(0, atomics:get(Count, 1)),
            receive
                {fixture_request, _, _} -> error(unexpected_http)
            after 0 -> ok
            end
        end
    ).

limits(_) ->
    B = iolist_to_binary(
        json:encode(#{<<"id">> => <<"vs">>, <<"extra">> => binary:copy(<<"a">>, 1048600)})
    ),
    Compressed = zlib:gzip(B),
    #{response := Response} = step(Compressed),
    S = #{
        response => Response#{
            headers := (maps:get(headers, Response))#{<<"content-encoding">> => <<"gzip">>}
        }
    },
    lists:foreach(
        fun(K) ->
            with(#{<<"/v1/vector_stores/vs">> => [S, S]}, fun(C) ->
                O = options(K, vector_store),
                {ok, R} = openai_vector_stores:retrieve(C, <<"vs">>, O),
                V =
                    case K of
                        normal ->
                            R;
                        raw ->
                            ?assertEqual(Compressed, openai_response:body(R)),
                            {ok, X} = openai_response:parse(R),
                            X;
                        body ->
                            {ok, X} = openai_body:parse(R),
                            ok = openai_body:release(R),
                            X
                    end,
                ?assertEqual(1048600, byte_size(maps:get(<<"extra">>, openai_response:to_map(V)))),
                Limited = openai_vector_stores:retrieve(C, <<"vs">>, O#{
                    body_limits => #{decoded_bytes => 0}
                }),
                case K of
                    body ->
                        {ok, LB} = Limited,
                        try
                            ?assertMatch({error, #{kind := body_too_large}}, openai_body:parse(LB))
                        after
                            ok = openai_body:release(LB)
                        end;
                    _ ->
                        ?assertMatch({error, #{kind := body_too_large}}, Limited)
                end
            end)
        end,
        [normal, raw, body]
    ).

retries(_) ->
    with(#{<<"/v1/vector_stores/vs">> => [step(<<"{}">>, 503), step(<<"{}">>)]}, fun(C) ->
        {ok, _} = openai_vector_stores:retrieve(C, <<"vs">>, #{max_retries => 1}),
        _ = observed(),
        _ = observed()
    end).

controlled_bulk(Fun) ->
    controlled_bulk(Fun, #{}).

controlled_bulk(Fun, Routes) ->
    F = openai_https_fixture:start(#{
        observer => self(), routes => Routes, controlled_vector_upload => true
    }),
    {ok, C} = openai:new(#{
        api_key => <<"fake">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, F)},
        trust_env => false,
        max_retries => 0
    }),
    try
        Fun(C),
        ok = openai_https_fixture:assert_complete(F)
    after
        ok = openai:close(C),
        ok = openai_https_fixture:stop(F)
    end.

start_bulk(C) ->
    Parent = self(),
    spawn_monitor(fun() ->
        Parent !
            {bulk_result,
                openai_vector_stores_file_batches:upload_and_poll(
                    C,
                    <<"vs">>,
                    #{
                        files => [
                            {<<"a.txt">>, <<"a">>}, {<<"b.txt">>, <<"b">>}, {<<"c.txt">>, <<"c">>}
                        ]
                    },
                    #{max_concurrency => 2}
                )}
    end).

upload_handler() ->
    receive
        {fixture_upload, H} -> H
    after 5000 -> error(upload_not_started)
    end.

bulk_owner_death(_) ->
    controlled_bulk(
        fun(C) ->
            {Pid, M} = start_bulk(C),
            H1 = upload_handler(),
            H2 = upload_handler(),
            Ps = [{P, monitor(process, P)} || P <- resources(), initial(P) =/= openai_client],
            exit(Pid, kill),
            down(Pid, M),
            lists:foreach(
                fun({P, Ref}) ->
                    down(P, Ref)
                end,
                Ps
            ),
            ?assertEqual(false, openai:is_closed(C)),
            {ok, _} = openai_vector_stores:list(C, #{}),
            H1 ! {upload_reply, 200, <<"{}">>},
            H2 ! {upload_reply, 200, <<"{}">>},
            receive
                {fixture_upload, _} -> error(queued_upload_started_after_owner_death)
            after 0 -> ok
            end
        end,
        #{<<"/v1/vector_stores">> => [step(<<"{\"data\":[]}">>)]}
    ).

bulk_close(_) ->
    controlled_bulk(fun(C) ->
        {Pid, M} = start_bulk(C),
        H1 = upload_handler(),
        H2 = upload_handler(),
        Ps = [{P, monitor(process, P)} || P <- resources()],
        {ok, Coordinator, Context, _} = openai_client:http_target(C),
        CM = monitor(process, Coordinator),
        %% The existing Client close acceptance/termination budget is 1000ms; it may
        %% report closing while HTTP's existing 2000ms cleanup is still in progress.
        %% That is not cleanup proof: require the context-specific terminal DOWN below.
        case openai:close(C) of
            ok -> ok;
            {error, #{kind := timeout, close_state := closing}} -> ok
        end,
        receive
            {'DOWN', CM, process, Coordinator, {shutdown, {client_closed, Context}}} -> ok
        after 5000 -> error(context_cleanup_unconfirmed)
        end,
        receive
            {bulk_result, {error, E}} ->
                ?assertMatch(
                    #{
                        upload_summary := #{
                            local_cleanup := confirmed,
                            not_started_inputs := [3],
                            batch_outcome := not_started
                        }
                    },
                    E
                )
        after 5000 -> error(helper_not_cancelled)
        end,
        down(Pid, M),
        lists:foreach(
            fun({P, Ref}) ->
                down(P, Ref)
            end,
            Ps
        ),
        H1 ! {upload_reply, 200, <<"{}">>},
        H2 ! {upload_reply, 200, <<"{}">>},
        receive
            {fixture_upload, _} -> error(queued_upload_started_after_close)
        after 0 -> ok
        end
    end).

bulk_late_success(_) ->
    controlled_bulk(fun(C) ->
        {Pid, M} = start_bulk(C),
        H1 = upload_handler(),
        H2 = upload_handler(),
        H1 ! {upload_reply, 400, <<"{\"error\":{\"message\":\"first\"}}">>},
        H3 = upload_handler(),
        H3 ! {upload_reply, 400, <<"{\"error\":{\"message\":\"later\"}}">>},
        H2 ! {upload_reply, 200, <<"{\"id\":\"acknowledged\"}">>},
        receive
            {bulk_result, {error, E}} ->
                ?assertMatch(
                    #{
                        kind := bad_request,
                        upload_summary := #{
                            local_cleanup := confirmed,
                            uploaded_files := [#{file_id := <<"acknowledged">>}],
                            batch_outcome := not_started
                        }
                    },
                    E
                )
        after 5000 -> error(helper_not_finished)
        end,
        down(Pid, M)
    end).

model_graph(Config) ->
    {ok, B} = file:read_file(filename:join(proplists:get_value(data_dir, Config), "models.json")),
    lists:foreach(
        fun(#{<<"mode">> := MB, <<"case">> := Label, <<"data">> := D, <<"expected">> := Expected}) ->
            io:format("~s ~s~n", [MB, Label]),
            Mode = binary_to_atom(MB),
            {ok, V} = openai_response:from_http(
                #{
                    status => 200,
                    headers => [{<<"content-type">>, <<"application/json">>}],
                    body => iolist_to_binary(json:encode(D))
                },
                Mode
            ),
            lists:foreach(
                fun(#{<<"options">> := O, <<"native">> := Native, <<"json">> := JSON}) ->
                    Options = maps:from_list([{binary_to_atom(K), X} || {K, X} <- maps:to_list(O)]),
                    ?assertEqual(Native, openai_response:to_map(V, Options#{mode => native})),
                    ?assertEqual(JSON, openai_response:to_map(V, Options#{mode => json})),
                    ?assertEqual(JSON, json:decode(openai_response:to_json(V, Options)))
                end,
                Expected
            )
        end,
        json:decode(B)
    ).

polling(_) ->
    IDs = #{vector_store_id => <<"vs">>, file_id => <<"file">>},
    P = <<"/v1/vector_stores/vs/files/file">>,
    lists:foreach(
        fun(Options) ->
            Pending = step(<<"{\"id\":\"file\",\"status\":\"in_progress\"}">>),
            #{response := Response} = Pending,
            First = Pending#{
                response := Response#{
                    headers := (maps:get(headers, Response))#{<<"openai-poll-after-ms">> => <<"0">>}
                }
            },
            with(#{P => [First, step(<<"{\"id\":\"file\",\"status\":\"failed\"}">>)]}, fun(C) ->
                {ok, V} = openai_vector_stores_files:poll(C, IDs, Options),
                ?assertEqual(<<"failed">>, maps:get(<<"status">>, openai_response:to_map(V))),
                lists:foreach(
                    fun(_) ->
                        #{headers := H} = observed(),
                        ?assertEqual(<<"true">>, maps:get(<<"x-stainless-poll-helper">>, H)),
                        case maps:is_key(poll_interval_ms, Options) of
                            true ->
                                ?assertEqual(
                                    <<"0">>, maps:get(<<"x-stainless-custom-poll-interval">>, H)
                                );
                            false ->
                                ?assertNot(maps:is_key(<<"x-stainless-custom-poll-interval">>, H))
                        end
                    end,
                    [1, 2]
                )
            end)
        end,
        [#{}, #{poll_interval_ms => 0}]
    ),
    with(#{}, fun(C) ->
        ?assertMatch(
            {error, #{kind := timeout}},
            openai_vector_stores_files:poll(C, IDs, #{max_wait_ms => 0})
        ),
        lists:foreach(
            fun({Function, Args}) ->
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    apply(openai_vector_stores_files, Function, Args)
                )
            end,
            [
                {poll, [C, IDs, #{poll_interval_ms => -1}]},
                {create_and_poll, [C, IDs, #{}, #{max_wait_ms => -1}]}
            ]
        )
    end).

helpers(_) ->
    F = <<"{\"id\":\"file\",\"object\":\"file\"}">>,
    Attached = <<"{\"id\":\"file\",\"status\":\"completed\"}">>,
    Batch = <<"{\"id\":\"batch\",\"file_counts\":{\"in_progress\":0}}">>,
    with(#{<<"/v1/vector_stores/vs/file_batches/batch">> => [step(Batch)]}, fun(C) ->
        {ok, _} = openai_vector_stores_file_batches:poll(
            C, #{vector_store_id => <<"vs">>, batch_id => <<"batch">>}
        )
    end),
    with(
        #{
            <<"/v1/vector_stores/vs/file_batches">> => [step(Batch)],
            <<"/v1/vector_stores/vs/file_batches/batch">> => [step(Batch)]
        },
        fun(C) ->
            {ok, _} = openai_vector_stores_file_batches:create_and_poll(
                C, <<"vs">>, #{file_ids => [<<"file">>]}, #{max_wait_ms => 1000}
            )
        end
    ),
    lists:foreach(
        fun(Method) ->
            Routes = #{
                <<"/v1/files">> => [step(F)], <<"/v1/vector_stores/vs/files">> => [step(Attached)]
            },
            R =
                case Method of
                    upload_and_poll ->
                        Routes#{<<"/v1/vector_stores/vs/files/file">> => [step(Attached)]};
                    _ ->
                        Routes
                end,
            with(R, fun(C) ->
                {ok, V} = apply(openai_vector_stores_files, Method, [
                    C, <<"vs">>, #{file => {<<"test.txt">>, <<"bytes">>}}
                ]),
                ?assertEqual(<<"file">>, maps:get(<<"id">>, openai_response:to_map(V)))
            end)
        end,
        [upload, upload_and_poll]
    ),
    with(
        #{
            <<"/v1/vector_stores/vs/files">> => [step(Attached)],
            <<"/v1/vector_stores/vs/files/file">> => [step(Attached)]
        },
        fun(C) ->
            {ok, _} = openai_vector_stores_files:create_and_poll(
                C, #{vector_store_id => <<"vs">>, file_id => <<"file">>}, #{}
            )
        end
    ),
    with(
        #{
            <<"/v1/files">> => [step(F), step(<<"{\"id\":\"file2\"}">>)],
            <<"/v1/vector_stores/vs/file_batches">> => [step(Batch)],
            <<"/v1/vector_stores/vs/file_batches/batch">> => [step(Batch)]
        },
        fun(C) ->
            {ok, V} = openai_vector_stores_file_batches:upload_and_poll(
                C, <<"vs">>, #{files => [{<<"a.txt">>, <<"a">>}, {<<"b.txt">>, <<"b">>}]}, #{
                    max_concurrency => 1
                }
            ),
            ?assertEqual(<<"batch">>, maps:get(<<"id">>, openai_response:to_map(V)))
        end
    ).

bulk_failure(_) ->
    with(
        #{
            <<"/v1/files">> => [
                step(<<"{\"error\":{\"message\":\"controlled\"}}">>, 400),
                step(<<"{\"id\":\"file2\"}">>)
            ]
        },
        fun(C) ->
            {error, E} = openai_vector_stores_file_batches:upload_and_poll(
                C, <<"vs">>, #{files => [{<<"a.txt">>, <<"a">>}, {<<"b.txt">>, <<"b">>}]}, #{
                    max_concurrency => 1
                }
            ),
            ?assertMatch(
                #{
                    kind := bad_request,
                    upload_summary := #{
                        local_cleanup := confirmed,
                        batch_outcome := not_started,
                        uploaded_files := [#{input_index := 2, file_id := <<"file2">>}]
                    }
                },
                E
            )
        end
    ).

errors(_) ->
    lists:foreach(
        fun({M, F, A, Mode, Page, P}) ->
            lists:foreach(
                fun(K) ->
                    io:format("~p:~p ~p~n", [M, F, K]),
                    B = <<"{\"error\":{\"message\":\"controlled\",\"code\":{\"x\":true}}}">>,
                    with(#{P => [step(B, 403)]}, fun(C) ->
                        Cast =
                            case Page of
                                true -> page;
                                false -> Mode
                            end,
                        {error, E} = apply(M, F, [C | A] ++ [options(K, Cast)]),
                        ?assertMatch(#{kind := permission_denied, status := 403}, E),
                        ?assertEqual(B, maps:get(raw_body, E)),
                        _ = observed()
                    end)
                end,
                [normal, raw, body]
            )
        end,
        cases()
    ).
