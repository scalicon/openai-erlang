%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_http_comparison_tests).
-moduledoc "HTTP comparator mutations and subprocess-failure cleanup without Python dependencies.".
-include_lib("eunit/include/eunit.hrl").

equal_test() -> ?assertEqual({ok, []}, compare(traces(), traces())).

missing_rebar_test() ->
    with_rebar_environment(fun(Local, PathRebar) ->
        ok = file:delete(Local),
        ok = file:delete(PathRebar),
        ?assertEqual(
            {error, #{stage => fixture, kind => missing_rebar3}},
            openai_http_comparison:prepare()
        )
    end).

local_rebar_test() ->
    with_rebar_environment(fun(_, _) ->
        %% Different exit codes prove which executable was actually invoked.
        ?assertEqual(
            {error, #{stage => fixture, kind => subprocess_exit, code => 41}},
            openai_http_comparison:prepare()
        )
    end).

rebar_path_fallback_test() ->
    with_rebar_environment(fun(Local, _) ->
        ok = file:change_mode(Local, 8#644),
        ?assertEqual(
            {error, #{stage => fixture, kind => subprocess_exit, code => 42}},
            openai_http_comparison:prepare()
        ),
        ok = file:delete(Local),
        ?assertEqual(
            {error, #{stage => fixture, kind => subprocess_exit, code => 42}},
            openai_http_comparison:prepare()
        )
    end).

with_rebar_environment(Fun) ->
    Original = os:getenv("PATH"),
    {ok, OriginalCwd} = file:get_cwd(),
    Kill = filename:absname(os:find_executable("kill")),
    Escript = filename:absname(os:find_executable("escript")),
    Dir = filename:absname(
        filename:join(
            "_checkout/tmp",
            "rebar-path-" ++
                integer_to_list(erlang:unique_integer([positive, monotonic]))
        )
    ),
    ok = openai_inventory:write_outputs(Dir, []),
    Bin = filename:join(Dir, "bin"),
    ok = file:make_dir(Bin),
    ok = file:make_symlink(Kill, filename:join(Bin, "kill")),
    Local = filename:join(Dir, "rebar3"),
    PathRebar = filename:join(Bin, "rebar3"),
    lists:foreach(
        fun({File, Code}) ->
            ok = file:write_file(File, [
                "#!", Escript, "\nmain(_) -> halt(", integer_to_list(Code), ").\n"
            ]),
            ok = file:change_mode(File, 8#755)
        end,
        [{Local, 41}, {PathRebar, 42}]
    ),
    try
        true = os:putenv("PATH", Bin),
        ok = file:set_cwd(Dir),
        Fun(Local, PathRebar)
    after
        ok = file:set_cwd(OriginalCwd),
        case Original of
            false -> true = os:unsetenv("PATH");
            _ -> true = os:putenv("PATH", Original)
        end,
        ok = file:del_dir_r(Dir)
    end.

request_mutations_test() ->
    lists:foreach(
        fun({Field, Value}) ->
            Expected =
                case Field of
                    headers -> <<"accept">>;
                    _ -> Field
                end,
            ?assertMatch(
                {error, #{kind := mismatch, field := Expected}},
                compare(traces(), change(request, Field, Value))
            )
        end,
        [
            {method, <<"POST">>},
            {path, <<"/wrong">>},
            {query, <<"a=1&a=2">>},
            {body, <<"B">>},
            {headers, #{<<"accept">> => <<"text/plain">>}}
        ]
    ).

response_mutations_test() ->
    lists:foreach(
        fun({Field, Value}) ->
            ?assertMatch(
                {error, #{kind := mismatch, field := Field}},
                compare(traces(), change(response, Field, Value))
            )
        end,
        [
            {status, 500},
            {headers, #{}},
            {other_headers, #{<<"x-new">> => <<"value">>}},
            {body, <<"B">>}
        ]
    ).

scenario_set_test() ->
    T = traces(),
    lists:foreach(
        fun(Other) ->
            ?assertMatch({error, #{kind := scenario_set_or_order}}, compare(T, Other))
        end,
        [tl(T), T ++ T, lists:reverse(T)]
    ).

query_order_test() ->
    [T | Rest] = traces(),
    Req = maps:get(request, T),
    Before = [T#{request := Req#{query := <<"a=1&a=2">>}} | Rest],
    After = [T#{request := Req#{query := <<"a=2&a=1">>}} | Rest],
    ?assertMatch(
        {error, #{kind := mismatch, location := request, field := query}},
        compare(Before, After)
    ).

empty_get_framing_test() ->
    [T | Rest] = traces(),
    Req = (maps:get(request, T))#{body := <<>>},
    EReq = Req#{headers := (maps:get(headers, Req))#{<<"content-length">> => <<"0">>}},
    ?assertMatch(
        {ok, [
            #{
                header := <<"content-length">>,
                category := erlang_adaptation,
                erlang := <<"0">>,
                python := null
            }
        ]},
        compare([T#{request := EReq} | Rest], [T#{request := Req} | Rest])
    ),
    ?assertMatch(
        {error, #{field := <<"content-length">>}},
        compare([T#{request := EReq#{body := <<"A">>}} | Rest], traces())
    ).

header_audit_test() ->
    [First | Rest] = traces(),
    Req = maps:get(request, First),
    H = maps:get(headers, Req),
    Changed = [
        First#{
            request := Req#{
                headers := H#{
                    <<"x-stainless-lang">> => <<"python">>
                }
            }
        }
        | Rest
    ],
    ?assertMatch(
        {ok, [
            #{
                id := <<"SMOKE-HEADERS">>,
                header := <<"x-stainless-lang">>,
                python := <<"python">>,
                erlang := null
            }
        ]},
        compare(traces(), Changed)
    ),
    Unknown = [
        First#{
            request := Req#{
                headers := H#{
                    <<"x-stainless-new-header">> => <<"not-implicitly-ignored">>
                }
            }
        }
        | Rest
    ],
    ?assertMatch(
        {error, #{kind := mismatch, field := <<"x-stainless-new-header">>}},
        compare(traces(), Unknown)
    ).

safe_mismatch_test() ->
    Secret = <<"Bearer fake-not-for-diagnostics">>,
    Result = compare(traces(), change(request, headers, #{<<"authorization">> => Secret})),
    ?assertEqual(nomatch, binary:match(iolist_to_binary(io_lib:format("~p", [Result])), Secret)).

adapter_failure_cleanup_test_() ->
    {timeout, 30, fun() ->
        lists:foreach(
            fun({Name, Code, Kind}) ->
                with_adapter(Name, Code, fun(Adapter, Dir) ->
                    Before = resources(),
                    {error, Reason} = openai_http_comparison:smoke(
                        os:find_executable("escript"), Adapter, reference(Dir), 1000
                    ),
                    ?assertEqual(Kind, maps:get(kind, Reason)),
                    ?assertEqual(adapter, maps:get(stage, Reason)),
                    ?assertEqual(
                        nomatch,
                        binary:match(
                            iolist_to_binary(io_lib:format("~p", [Reason])),
                            <<"fake-child-secret">>
                        )
                    ),
                    await_resources(Before),
                    case file:read_file(filename:join(Dir, "pid")) of
                        {ok, Bytes} -> assert_os_dead(binary_to_list(Bytes));
                        {error, enoent} -> ?assertEqual(false, Name =:= "timeout")
                    end
                end)
            end,
            [
                {"exit", "io:format(\"Bearer fake-child-secret\"), halt(9)", subprocess_exit},
                {"malformed", "io:format(\"Bearer fake-child-secret\")", invalid_adapter_output},
                {"shape", "io:format(\"{}\")", invalid_adapter_output},
                {"timeout", "ok = os:set_signal(sigterm, ignore), receive never -> ok end",
                    subprocess_timeout}
            ]
        )
    end}.

output_boundary_test() ->
    ?assertEqual(
        {error, #{stage => comparison, kind => invalid_input_or_output}},
        openai_http_comparison:main([
            "--reference",
            "unused",
            "--python",
            "unused",
            "--adapter",
            "unused",
            "--output",
            "tools/forbidden-report"
        ])
    ),
    with_adapter("output", "ok", fun(_, Dir) ->
        ?assertEqual(
            {error, #{stage => comparison, kind => invalid_input_or_output}},
            openai_http_comparison:main([
                "--reference",
                "unused",
                "--python",
                "unused",
                "--adapter",
                "unused",
                "--output",
                Dir
            ])
        )
    end).

reference_validation_test() ->
    lists:foreach(
        fun(Args) ->
            ?assertEqual(
                {error, #{stage => reference, kind => reference_required}},
                openai_http_comparison:main(Args)
            )
        end,
        [["--python", "unused"], ["--reference"], ["--reference", "--python", "unused"]]
    ),
    with_adapter("reference", "io:format(\"{}\")", fun(Adapter, Dir) ->
        Before = resources(),
        ?assertMatch(
            {error, #{stage := reference, kind := reference_not_found}},
            openai_http_comparison:smoke("unused", Adapter, filename:join(Dir, "absent"), 1000)
        ),
        ?assertMatch(
            {error, #{stage := reference, kind := invalid_reference_directory}},
            openai_http_comparison:smoke("unused", Adapter, Dir, 1000)
        ),
        ?assertEqual(false, filelib:is_regular(filename:join(Dir, "pid"))),
        ?assertEqual(Before, resources()),
        %% The adapter checks that it received this exact path, including spaces.
        ?assertMatch(
            {error, #{stage := adapter, kind := invalid_adapter_output}},
            openai_http_comparison:smoke(
                os:find_executable("escript"),
                Adapter,
                reference(Dir),
                1000
            )
        ),
        ?assert(filelib:is_regular(filename:join(Dir, "pid"))),
        await_resources(Before)
    end).

reference_protocol_test() ->
    with_adapter(
        "version",
        "io:format(\"{\\\"reference_error\\\":\\\"version_mismatch\\\"}\")",
        fun(Adapter, Dir) ->
            Before = resources(),
            ?assertMatch(
                {error, #{stage := reference, kind := reference_version_mismatch}},
                openai_http_comparison:smoke(
                    os:find_executable("escript"),
                    Adapter,
                    reference(Dir),
                    1000
                )
            ),
            await_resources(Before)
        end
    ).

fixture_stage_test() ->
    with_adapter("fixture", "ok", fun(_, Dir) ->
        {ok, Original} = file:get_cwd(),
        Ref = filename:absname(reference(Dir)),
        Before = resources(),
        try
            %% Missing capture data in an isolated cwd; leave real captures untouched.
            ok = file:set_cwd(Dir),
            ?assertMatch(
                {error, #{stage := fixture, kind := io_error, cause := enoent}},
                openai_http_comparison:smoke("unused", "unused", Ref, 1000)
            )
        after
            ok = file:set_cwd(Original)
        end,
        await_resources(Before)
    end).

erlang_request_stage_test() ->
    with_adapter("erlang", "ok", fun(Adapter, Dir) ->
        Before = resources(),
        try
            ok = application:stop(openai),
            ?assertMatch(
                {error, #{stage := erlang_request, kind := unavailable_process}},
                openai_http_comparison:smoke("unused", Adapter, reference(Dir), 1000)
            )
        after
            {ok, _} = application:ensure_all_started(openai)
        end,
        await_resources(Before)
    end).

comparison_stage_test() ->
    ?assertMatch(
        {error, #{stage := comparison, kind := mismatch, field := body}},
        compare(traces(), change(response, body, <<"Bearer must-not-be-reported">>))
    ).

offline_reference_test() ->
    {ok, Report, _} = openai_http_comparison:offline("tools/test/data/http_comparison"),
    ?assertEqual(<<"PASS">>, maps:get(result, Report)),
    ?assertEqual(<<"saved_reference">>, maps:get(mode, Report)),
    ?assertNotEqual(nomatch, binary:match(maps:get(scope, Report), <<"Python SDK not run">>)),
    ?assert(
        lists:any(
            fun(#{category := C}) -> C =:= temporary_functional_gap end,
            maps:get(differences, Report)
        )
    ).

difference_metadata_test() ->
    Entries = openai_http_comparison:differences(),
    ?assertEqual(ok, openai_http_comparison:validate_differences(Entries)),
    [First | Rest] = Entries,
    ?assertThrow(
        {smoke, #{kind := duplicate_difference_id}},
        openai_http_comparison:validate_differences([First | Entries])
    ),
    ?assertThrow(
        {smoke, #{kind := incomplete_difference_metadata}},
        openai_http_comparison:validate_differences([maps:remove(reason, First) | Rest])
    ),
    [Raw] = [E || #{id := <<"SMOKE-RAW">>} = E <- Entries],
    [Error] = [E || #{id := <<"SMOKE-401">>} = E <- Entries],
    ?assertEqual(erlang_adaptation, maps:get(category, Raw)),
    ?assertEqual(coverage_limit, maps:get(category, Error)).

saved_trace_validation_test() ->
    Dir = filename:join(
        "_checkout/tmp",
        "saved-http-" ++
            integer_to_list(erlang:unique_integer([positive, monotonic]))
    ),
    {ok, Original} = file:read_file("tools/test/data/http_comparison/python.json"),
    {ok, Metadata} = file:read_file("tools/test/data/http_comparison/report.json"),
    ok = openai_inventory:write_outputs(Dir, [{"python.json", Original}, {"report.json", Metadata}]),
    try
        File = filename:join(Dir, "python.json"),
        ok = file:write_file(File, <<"corrupted">>),
        ?assertMatch(
            {error, #{stage := reference, kind := reference_trace_hash}},
            openai_http_comparison:offline(Dir)
        ),
        ?assert(file:read_file(File) =:= {ok, <<"corrupted">>}),
        ?assert(file:read_file(filename:join(Dir, "report.json")) =:= {ok, Metadata}),
        [First | Rest] = json:decode(Original),
        Response = maps:get(<<"response">>, First),
        Request = maps:get(<<"request">>, First),
        Headers = maps:get(<<"headers">>, Request),
        lists:foreach(
            fun({Changed, Expected}) ->
                Bytes = iolist_to_binary(openai_inventory:encode([Changed | Rest])),
                M = json:decode(Metadata),
                Provenance = maps:get(<<"provenance">>, M),
                ok = file:write_file(File, Bytes),
                MetadataBytes = iolist_to_binary(
                    openai_inventory:encode(M#{
                        <<"provenance">> := Provenance#{
                            <<"trace_sha256">> := binary:encode_hex(
                                crypto:hash(sha256, Bytes), lowercase
                            )
                        }
                    })
                ),
                ok = file:write_file(filename:join(Dir, "report.json"), MetadataBytes),
                ?assertMatch(
                    {error, #{stage := reference, kind := Expected}},
                    openai_http_comparison:offline(Dir)
                ),
                ?assert(file:read_file(File) =:= {ok, Bytes}),
                ?assert(file:read_file(filename:join(Dir, "report.json")) =:= {ok, MetadataBytes})
            end,
            [
                {
                    First#{<<"response">> := Response#{<<"body_sha256">> := <<"wrong">>}},
                    reference_body_hash
                },
                {
                    First#{<<"response">> := Response#{<<"body_file">> := <<"/local/path">>}},
                    reference_body_file
                },
                {
                    First#{
                        <<"request">> := Request#{
                            <<"headers">> := Headers#{
                                <<"authorization">> := <<"Bearer must-not-be-used">>
                            }
                        }
                    },
                    unsafe_reference_trace
                }
            ]
        )
    after
        ok = file:del_dir_r(Dir)
    end.

compare(E, P) -> openai_http_comparison:compare(E, P).
traces() ->
    [
        #{
            scenario => Name,
            request => #{
                method => <<"GET">>,
                path => <<"/v1/models">>,
                query => <<>>,
                body => <<"A">>,
                headers => #{<<"accept">> => <<"application/json">>}
            },
            response => #{
                status => Status,
                headers => #{<<"content-type">> => <<"application/json">>},
                other_headers => #{},
                body => <<"A">>
            },
            variant => <<"test">>
        }
     || {Name, Status} <-
            [{<<"success">>, 200}, {<<"invalid-key">>, 401}]
    ].
change(Part, Field, Value) ->
    [T | Rest] = traces(),
    [T#{Part := (maps:get(Part, T))#{Field := Value}} | Rest].

with_adapter(Name, Code, Fun) ->
    Dir = filename:join(
        "_checkout/tmp",
        "http-test-" ++ Name ++ "-" ++
            integer_to_list(erlang:unique_integer([positive, monotonic]))
    ),
    ok = openai_inventory:write_outputs(Dir, []),
    Ref = reference(Dir),
    ok = filelib:ensure_dir(filename:join([Ref, "src", "openai", "__init__.py"])),
    ok = file:write_file(filename:join([Ref, "src", "openai", "__init__.py"]), <<>>),
    ok = file:write_file(filename:join([Ref, "src", "openai", "_version.py"]), <<>>),
    File = filename:join(Dir, "adapter with spaces.escript"),
    Prefix =
        "#!/usr/bin/env escript\nmain([Input]) -> "
        "{ok, Bytes} = file:read_file(Input), "
        "Expected = " ++ lists:flatten(io_lib:format("~p", [list_to_binary(filename:absname(Ref))])) ++
            ", Expected = maps:get(<<\"reference\">>, json:decode(Bytes)), "
            "ok = file:write_file(filename:join(\"" ++ Dir ++ "\", \"pid\"), os:getpid()), ",
    ok = file:write_file(File, [Prefix, Code, ".\n"]),
    try
        Fun(File, Dir)
    after
        ok = file:del_dir_r(Dir)
    end.

reference(Dir) -> filename:join(Dir, "reference with spaces").

resources() ->
    lists:sort([
        P
     || P <- processes(),
        try proc_lib:initial_call(P) of
            {M, _, _} ->
                lists:member(M, [
                    openai_client,
                    openai_http,
                    openai_connection_worker,
                    openai_https_fixture,
                    gun,
                    ranch_listener_sup,
                    ranch_conns_sup,
                    ranch_acceptors_sup
                ]);
            _ ->
                false
        catch
            _:_ -> false
        end
    ]).
await_resources(Expected) -> await_resources(Expected, erlang:monotonic_time(millisecond) + 5000).
await_resources(Expected, Deadline) ->
    case resources() of
        Expected ->
            ok;
        _ ->
            ?assert(erlang:monotonic_time(millisecond) < Deadline),
            erlang:yield(),
            await_resources(Expected, Deadline)
    end.
assert_os_dead(Pid) ->
    Kill = os:find_executable("kill"),
    Port = open_port({spawn_executable, Kill}, [
        binary,
        exit_status,
        stderr_to_stdout,
        {args, ["-0", Pid]}
    ]),
    await_kill(Port).
await_kill(Port) ->
    receive
        {Port, {data, _}} -> await_kill(Port);
        {Port, {exit_status, Status}} -> ?assertNotEqual(0, Status)
    after 2000 -> error(kill_probe_timeout)
    end.
