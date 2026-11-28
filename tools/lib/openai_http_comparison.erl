%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_http_comparison).

-moduledoc "Local buffered HTTP smoke using the existing test fixture and an ignored Python adapter.".

-export([main/1, prepare/0, smoke/4, offline/1, compare/2, differences/0, validate_differences/1]).

-define(DATA, "test/openai_http_SUITE_data").

%% External reference runtime only; none of these paths are SDK dependencies.
%% Scratch files belong to the comparison runner; timeout_ms is a finite OS-call budget.
%% Comparison identity is separate from the two original values. Values retain
%% the existing arbitrary-term equality contract; diagnostics never include them.
-type comparison_location() :: #{
    scenario := binary(),
    section := request | response | request_headers,
    field := atom() | binary()
}.
-type header_values() :: #{expected := binary() | null, actual := binary() | null}.
-type trace_pair() :: #{expected := request_trace(), actual := request_trace()}.

-type reference_runtime() :: #{
    executable := file:filename(), adapter := file:filename(), source_root := file:filename()
}.
-type reference_run() :: #{scratch_dir := file:filename(), timeout_ms := pos_integer()}.

-type stage() :: reference | fixture | erlang_request | adapter | comparison.
-type failure() :: #{
    stage := stage(),
    kind := atom(),
    scenario => binary(),
    field => atom() | binary(),
    code => integer(),
    location => request | response | request_headers,
    class => error | exit | throw,
    cause => atom()
}.
-type headers() :: #{binary() => binary()}.
-type request_trace() :: #{
    method := binary(),
    path := binary(),
    query := binary(),
    body := binary(),
    headers := headers()
}.
-type response_trace() :: #{
    status := integer(),
    headers := headers(),
    other_headers := headers(),
    body := binary()
}.
-type trace() :: #{
    scenario := binary(),
    request := request_trace(),
    response := response_trace(),
    variant := binary()
}.
-type outcome() :: {ok, map(), [{string(), binary()}]} | {error, failure()}.

-spec main([string()]) -> ok | {error, failure()}.
main(["--reference", Reference, "--python", Python, "--adapter", Adapter, "--output", Out]) ->
    try
        %% Reuse the existing output confinement; reserve a new directory once.
        ok = openai_inventory:write_outputs(Out, []),
        ok = in_stage(reference, fun() ->
            validate_reference(Reference)
        end),
        case prepare() of
            ok -> persist(Out, smoke(Python, Adapter, Reference, 15000));
            {error, Reason} -> persist(Out, {error, Reason})
        end
    catch
        throw:{smoke, FailureReason} -> persist(Out, {error, FailureReason});
        _:_ -> {error, #{stage => comparison, kind => invalid_input_or_output}}
    end;
main(Args) ->
    HasDirectory =
        case
            lists:dropwhile(
                fun(A) ->
                    A =/= "--reference"
                end,
                Args
            )
        of
            ["--reference", [$-, $- | _] | _] -> false;
            ["--reference", [_ | _] | _] -> true;
            _ -> false
        end,
    case HasDirectory of
        false -> {error, #{stage => reference, kind => reference_required}};
        true -> {error, #{stage => comparison, kind => usage}}
    end.

-spec persist(file:filename(), outcome()) -> ok | {error, failure()}.
persist(Out, {ok, Report, Files}) ->
    write(Out, [{"report.json", iolist_to_binary(openai_inventory:encode(Report))} | Files]),
    io:format("PASS: buffered HTTP 200/401; documented gaps remain~n"),
    ok;
persist(Out, {error, Reason}) ->
    write(Out, [
        {"report.json",
            iolist_to_binary(
                openai_inventory:encode(
                    #{result => <<"FAIL">>, reason => Reason}
                )
            )}
    ]),
    {error, Reason}.

-spec write(file:filename(), [{string(), binary()}]) -> ok.
write(Out, Files) ->
    lists:foreach(
        fun({Name, Bytes}) ->
            ok = file:write_file(filename:join(Out, Name), Bytes, [exclusive])
        end,
        Files
    ).

-doc "Prepare exactly the existing rebar3 test profile; no alternate build logic.".
-spec prepare() -> ok | {error, failure()}.
prepare() ->
    safely(fixture, fun() ->
        case os:find_executable("kill") of
            false -> fail(missing_posix_kill);
            _ -> ok
        end,
        Rebar =
            case os:find_executable(filename:absname("rebar3")) of
                false ->
                    case os:find_executable("rebar3") of
                        false -> fail(missing_rebar3);
                        Executable -> Executable
                    end;
                Local ->
                    Local
            end,
        _ = command(Rebar, ["as", "test", "compile"], 60000),
        ok = code:add_paths(filelib:wildcard("_build/test/lib/*/ebin")),
        true = code:add_patha(filename:absname("_build/test/lib/openai/test")),
        {ok, _} = application:ensure_all_started(openai),
        {ok, _} = application:ensure_all_started(cowboy),
        ok
    end).

-spec smoke(file:filename(), file:filename(), file:filename(), pos_integer()) -> outcome().
smoke(Python, Adapter, Reference, Timeout) ->
    safely(fixture, fun() ->
        ok = in_stage(reference, fun() ->
            validate_reference(Reference)
        end),
        Scratch = filename:join(
            "_checkout/tmp",
            "http-smoke-" ++
                integer_to_list(erlang:unique_integer([positive, monotonic]))
        ),
        ok = openai_inventory:write_outputs(Scratch, []),
        try
            with_fixture(fun(ErlangFixture) ->
                with_fixture(fun(PythonFixture) ->
                    Erlang = in_stage(erlang_request, fun() ->
                        erlang_trace(ErlangFixture)
                    end),
                    PythonTraces = in_stage(adapter, fun() ->
                        python_trace(
                            #{executable => Python, adapter => Adapter, source_root => Reference},
                            PythonFixture,
                            #{scratch_dir => Scratch, timeout_ms => Timeout}
                        )
                    end),
                    ok = in_stage(fixture, fun() ->
                        ok = openai_https_fixture:assert_complete(ErlangFixture),
                        ok = openai_https_fixture:assert_complete(PythonFixture)
                    end),
                    case compare(Erlang, PythonTraces) of
                        {ok, Differences} ->
                            {ok,
                                #{
                                    result => <<"PASS">>,
                                    scope => <<"buffered HTTP smoke only">>,
                                    reference_version => <<"3.52.0">>,
                                    reference_commit =>
                                        <<"311924f055110122991cc23b988a1836793551a1">>,
                                    commit_verification => <<"unverified">>,
                                    differences => Differences,
                                    limits => limitations()
                                },
                                in_stage(comparison, fun() ->
                                    artifacts(Erlang, PythonTraces)
                                end)};
                        {error, Reason} ->
                            {error, Reason}
                    end
                end)
            end)
        after
            ok = file:del_dir_r(Scratch)
        end
    end).

-doc "Compare fresh Erlang HTTP results with a saved pinned trace; never runs Python or updates it.".
-spec offline(file:filename()) -> outcome().
offline(Directory) ->
    safely(reference, fun() ->
        Python = load_saved_trace(Directory),
        with_fixture(fun(F) ->
            Erlang = in_stage(erlang_request, fun() ->
                erlang_trace(F)
            end),
            ok = in_stage(fixture, fun() ->
                openai_https_fixture:assert_complete(F)
            end),
            case compare(Erlang, Python) of
                {ok, Differences} ->
                    {ok,
                        #{
                            result => <<"PASS">>,
                            mode => <<"saved_reference">>,
                            scope => <<"Matches saved pinned Python trace; Python SDK not run">>,
                            reference_version => <<"3.52.0">>,
                            reference_commit => <<"311924f055110122991cc23b988a1836793551a1">>,
                            commit_verification => <<"unverified">>,
                            differences => Differences,
                            limits => limitations()
                        },
                        in_stage(comparison, fun() ->
                            artifacts(Erlang, Python)
                        end)};
                {error, Reason} ->
                    {error, Reason}
            end
        end)
    end).

-spec load_saved_trace(file:filename()) -> [trace()].
load_saved_trace(Directory) ->
    {ok, Metadata} = file:read_file(filename:join(Directory, "report.json")),
    #{
        <<"result">> := <<"PASS">>,
        <<"reference_version">> := <<"3.52.0">>,
        <<"reference_commit">> := <<"311924f055110122991cc23b988a1836793551a1">>,
        <<"commit_verification">> := <<"unverified">>,
        <<"provenance">> := #{<<"trace_sha256">> := ExpectedHash}
    } = json:decode(Metadata),
    {ok, Bytes} = file:read_file(filename:join(Directory, "python.json")),
    case hash(Bytes) =:= ExpectedHash of
        true -> ok;
        false -> fail(reference_trace_hash)
    end,
    Records = json:decode(Bytes),
    case length(Records) =:= 2 of
        true -> ok;
        false -> fail(reference_scenario_count)
    end,
    [saved_trace(Record, Scenario) || {Record, Scenario} <- lists:zip(Records, scenarios())].

-spec saved_trace(map(), {binary(), binary(), integer(), string()}) -> trace().
saved_trace(
    #{
        <<"scenario">> := Name,
        <<"request">> := Request,
        <<"response">> := Response,
        <<"variant">> := Variant
    },
    {Name, _, Status, File}
) ->
    #{
        <<"body_file">> := BodyFile,
        <<"body_bytes">> := Size,
        <<"body_sha256">> := SHA,
        <<"status">> := Status
    } = Response,
    %% Resolve only the existing capture names, never paths supplied in the trace.
    case BodyFile =:= list_to_binary(File) of
        true -> ok;
        false -> fail(reference_body_file)
    end,
    {ok, Body} = file:read_file(filename:join(?DATA, File)),
    verify_capture(Name, Body),
    case {byte_size(Body), hash(Body)} of
        {Size, SHA} -> ok;
        _ -> fail(reference_body_hash)
    end,
    Headers = maps:get(<<"headers">>, Request),
    maps:foreach(
        fun
            (<<"authorization">>, <<"<verified-and-redacted>">>) ->
                ok;
            (Key, Value) ->
                case sensitive(Key) andalso Value =/= <<"<redacted>">> of
                    true -> fail(unsafe_reference_trace);
                    false -> ok
                end
        end,
        Headers
    ),
    <<"<verified-and-redacted>">> = maps:get(<<"authorization">>, Headers),
    #{
        scenario => Name,
        variant => Variant,
        request => fields([method, path, query, body, headers], Request),
        response => (fields([status, headers, other_headers], Response))#{body => Body}
    }.

-type trace_field() :: method | path | query | body | headers | status | other_headers.

-spec fields([trace_field(), ...], map()) -> #{trace_field() => term()}.
fields(Keys, Map) ->
    maps:from_list([{K, maps:get(atom_to_binary(K), Map)} || K <- Keys]).

-spec hash(binary()) -> <<_:512>>.
hash(Bytes) ->
    binary:encode_hex(crypto:hash(sha256, Bytes), lowercase).

-spec safely(stage(), fun(() -> ok | outcome() | {ok, [map()]})) ->
    ok | outcome() | {ok, [map()]}.
safely(Stage, Fun) ->
    try
        in_stage(Stage, Fun)
    catch
        throw:{smoke, Reason} -> {error, Reason}
    end.

%% Add context at the actual operation boundary; preserve a more specific inner stage.
in_stage(Stage, Fun) ->
    try
        Fun()
    catch
        throw:{smoke, Reason} ->
            throw({smoke, maps:merge(#{stage => Stage}, Reason)});
        Class:Reason ->
            throw({smoke, (exception_reason(Reason))#{stage => Stage, class => Class}})
    end.

-spec exception_reason(term()) ->
    #{
        kind :=
            sdk_error
            | io_error
            | scenario_incomplete
            | unexpected_result
            | invalid_arguments
            | unavailable_function
            | unavailable_process
            | operation_timeout
            | unexpected_exception,
        cause => atom()
    }.
exception_reason({badmatch, {error, #{kind := Kind}}}) when is_atom(Kind) ->
    #{kind => sdk_error, cause => Kind};
exception_reason({badmatch, {error, Reason}}) when is_atom(Reason) ->
    #{kind => io_error, cause => Reason};
exception_reason({fixture_scenario, _}) ->
    #{kind => scenario_incomplete};
exception_reason({badmatch, _}) ->
    #{kind => unexpected_result};
exception_reason({case_clause, _}) ->
    #{kind => unexpected_result};
exception_reason(badarg) ->
    #{kind => invalid_arguments};
exception_reason(undef) ->
    #{kind => unavailable_function};
exception_reason({noproc, {gen_server, call, _}}) ->
    #{kind => unavailable_process};
exception_reason(noproc) ->
    #{kind => unavailable_process};
exception_reason({timeout, {gen_server, call, _}}) ->
    #{kind => operation_timeout};
exception_reason(_) ->
    #{kind => unexpected_exception}.

-spec validate_reference(file:filename()) -> ok.
validate_reference(Reference) ->
    case filelib:is_dir(Reference) of
        true -> ok;
        false -> fail(reference_not_found)
    end,
    case
        lists:all(
            fun(Name) ->
                filelib:is_regular(filename:join([Reference, "src", "openai", Name]))
            end,
            ["__init__.py", "_version.py"]
        )
    of
        true -> ok;
        false -> fail(invalid_reference_directory)
    end.

-spec fail(atom()) -> no_return().
fail(Kind) ->
    throw({smoke, #{kind => Kind}}).

scenarios() ->
    [
        {<<"success">>, <<"fake-test-key">>, 200, "success.body.json"},
        {<<"invalid-key">>, <<"fake-invalid-key">>, 401, "invalid-key.body.json"}
    ].

-spec with_fixture(fun((map()) -> T)) -> T.
with_fixture(Fun) ->
    F = in_stage(fixture, fun start_fixture/0),
    try
        Fun(F)
    after
        ok = in_stage(fixture, fun() ->
            openai_https_fixture:stop(F)
        end)
    end.

start_fixture() ->
    {ok, Metadata} = file:read_file(filename:join(?DATA, "fixture-headers.json")),
    Headers = json:decode(Metadata),
    Steps = [
        begin
            {ok, Body} = file:read_file(filename:join(?DATA, File)),
            verify_capture(Name, Body),
            #{
                expect => #{
                    method => <<"GET">>,
                    query => <<>>,
                    body => <<>>,
                    headers => #{
                        <<"authorization">> => <<"Bearer ", Key/binary>>,
                        <<"accept">> => <<"application/json">>
                    }
                },
                response => #{status => Status, headers => maps:get(Name, Headers), body => Body}
            }
        end
     || {Name, Key, Status, File} <- scenarios()
    ],
    openai_https_fixture:start(#{observer => self(), routes => #{<<"/v1/models">> => Steps}}).

verify_capture(Name, Body) ->
    {Size, Hash} =
        case Name of
            <<"success">> ->
                {15677, <<"7542748b1ddb1001a4e6f80f3958b966a774ffaae3d6392933b2a4b55874c88f">>};
            <<"invalid-key">> ->
                {245, <<"63aeecb648d392be60194c039ae8bce5fb031f4111a4174335463cc87f6cf2f2">>}
        end,
    case {byte_size(Body), binary:encode_hex(crypto:hash(sha256, Body), lowercase)} of
        {Size, Hash} -> ok;
        _ -> fail(capture_hash)
    end.

-spec erlang_trace(map()) -> [trace()].
erlang_trace(F) ->
    Before = children(),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-test-key">>,
        base_url => <<(maps:get(url, F))/binary, "v1">>
    }),
    [Coordinator] = children() -- Before,
    M = monitor(process, Coordinator),
    try
        [
            begin
                {ok, Handle} = openai:with_options(Client, #{api_key => Key}),
                {ok, Response} = openai_http:request(
                    Handle,
                    #{
                        ref => make_ref(),
                        method => get,
                        path => <<"/models">>,
                        headers => [{<<"accept">>, <<"application/json">>}]
                    },
                    #{timeout_ms => 5000, cacerts => maps:get(cacerts, F)}
                ),
                #{
                    scenario => Name,
                    request => observed(Key),
                    variant => <<"raw_http_result">>,
                    response => response(
                        maps:get(status, Response),
                        maps:get(headers, Response),
                        maps:get(body, Response)
                    )
                }
            end
         || {Name, Key, _, _} <- scenarios()
        ]
    after
        _ = openai:close(Client),
        receive
            {'DOWN', M, process, Coordinator, _} -> ok
        after 7000 -> fail(client_cleanup_timeout)
        end
    end.

-spec children() -> [pid()].
children() ->
    [P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)].

-spec observed(binary()) -> request_trace().
observed(Key) ->
    receive
        {fixture_request, _,
            #{
                method := Method,
                path := Path,
                query := Query,
                body := Body
            } = Info} when
            is_binary(Method),
            is_binary(Path),
            is_binary(Query),
            is_binary(Body)
        ->
            Headers = maps:get(headers, Info),
            %% Check original bytes before replacing Authorization in any trace.
            case maps:get(<<"authorization">>, Headers, undefined) of
                <<"Bearer ", Key/binary>> -> ok;
                _ -> fail(request_authorization)
            end,
            SafeHeaders = maps:map(
                fun
                    (<<"host">>, _) ->
                        <<"<fixture-origin>">>;
                    (<<"authorization">>, _) ->
                        <<"<verified-and-redacted>">>;
                    (Name, Value) ->
                        case sensitive(Name) of
                            true -> <<"<redacted>">>;
                            false -> Value
                        end
                end,
                Headers
            ),
            #{method => Method, path => Path, query => Query, body => Body, headers => SafeHeaders}
    after 5000 -> fail(missing_request_observation)
    end.

-spec sensitive(binary()) -> boolean().
sensitive(Name) ->
    lists:member(Name, [
        <<"authorization">>,
        <<"cookie">>,
        <<"set-cookie">>,
        <<"proxy-authorization">>,
        <<"x-api-key">>,
        <<"api-key">>
    ]).

-spec response(200..599, [{binary(), binary()}], binary()) -> response_trace().
response(Status, Headers, Body) when
    is_integer(Status),
    Status >= 200,
    Status =< 599,
    is_binary(Body)
->
    All = maps:from_list([{string:lowercase(K), V} || {K, V} <- Headers]),
    case map_size(All) =:= length(Headers) of
        true -> ok;
        false -> fail(duplicate_response_headers)
    end,
    Other = maps:map(
        fun
            (<<"date">>, _) ->
                <<"<dynamic-http-date>">>;
            (Name, Value) ->
                case sensitive(Name) of
                    true -> fail(unexpected_sensitive_response_header);
                    false -> Value
                end
        end,
        maps:without(response_headers(), All)
    ),
    #{
        status => Status,
        headers => maps:with(response_headers(), All),
        other_headers => Other,
        body => Body
    }.

response_headers() ->
    [
        <<"content-type">>,
        <<"content-length">>,
        <<"x-request-id">>,
        <<"www-authenticate">>
    ].

-spec python_trace(reference_runtime(), map(), reference_run()) ->
    [trace()].
python_trace(#{executable := Python, adapter := Adapter, source_root := Reference}, F, #{
    scratch_dir := Scratch, timeout_ms := Timeout
}) ->
    CA = filename:absname(filename:join(Scratch, "ca.pem")),
    ok = file:write_file(
        CA,
        public_key:pem_encode([{'Certificate', Cert, not_encrypted} || Cert <- maps:get(cacerts, F)])
    ),
    Input = filename:absname(filename:join(Scratch, "input.json")),
    ok = file:write_file(
        Input,
        openai_inventory:encode(#{
            base_url =>
                <<(maps:get(url, F))/binary, "v1">>,
            ca_file => list_to_binary(CA),
            reference => list_to_binary(filename:absname(Reference))
        })
    ),
    Bytes = command(filename:absname(Python), [filename:absname(Adapter), Input], Timeout),
    [
        #{scenario => Name, request => observed(Key), variant => Variant, response => Response}
     || {Name, Key, Variant, Response} <- decode_adapter(Bytes)
    ].

decode_adapter(Bytes) ->
    try
        decode_records(Bytes)
    catch
        throw:{smoke, _} = Failure -> throw(Failure);
        _:_ -> fail(invalid_adapter_output)
    end.

-spec decode_records(binary()) -> [{binary(), binary(), binary(), map()}].
decode_records(Bytes) ->
    Data = json:decode(Bytes),
    case Data of
        #{<<"reference_error">> := Code} -> reference_error(Code);
        _ -> ok
    end,
    #{<<"sdk_version">> := <<"3.52.0">>, <<"results">> := Records} = Data,
    case length(Records) =:= 2 of
        true -> ok;
        false -> fail(adapter_scenario_count)
    end,
    [
        begin
            ExpectedVariant =
                case Status of
                    200 -> <<"raw_response">>;
                    401 -> <<"AuthenticationError">>
                end,
            #{
                <<"scenario">> := Name,
                <<"status">> := Status,
                <<"headers">> := Headers,
                <<"body_base64">> := B64,
                <<"variant">> := ExpectedVariant
            } = Record,
            Pairs = [header_pair(H) || H <- Headers],
            {Name, Key, ExpectedVariant, response(Status, Pairs, base64:decode(B64))}
        end
     || {{Name, Key, Status, _}, Record} <- lists:zip(scenarios(), Records)
    ].

-spec reference_error(binary()) -> no_return().
reference_error(Code) ->
    Kind =
        case Code of
            <<"version_mismatch">> -> reference_version_mismatch;
            <<"source_mismatch">> -> reference_source_mismatch;
            <<"import_failed">> -> reference_import_failed;
            _ -> fail(invalid_adapter_output)
        end,
    throw({smoke, #{stage => reference, kind => Kind}}).

-spec header_pair([binary(), ...]) -> {binary(), binary()}.
header_pair([K, V]) when is_binary(K), is_binary(V) ->
    {K, V}.

-doc "Spawn an executable with argv, never a shell. Discard child output on failure.".
-spec command(file:filename(), [string()], pos_integer()) -> binary().
command(Executable, Args, Timeout) ->
    Port = open_port({spawn_executable, Executable}, [
        binary,
        exit_status,
        use_stdio,
        stderr_to_stdout,
        {args, Args},
        {env, [
            {"TMPDIR", filename:absname("_checkout/tmp")},
            {"REBAR_CACHE_DIR", filename:absname("_checkout/tmp/rebar-cache")},
            {"PYTHONPYCACHEPREFIX", filename:absname("_checkout/tmp/http-smoke-pycache")},
            {"PYTHONNOUSERSITE", "1"},
            %% Keep real account settings and SDK debug logging out of child runs.
            {"OPENAI_API_KEY", false},
            {"OPENAI_ORG_ID", false},
            {"OPENAI_PROJECT_ID", false},
            {"OPENAI_LOG", false}
        ]}
    ]),
    try
        case collect(Port, erlang:monotonic_time(millisecond) + Timeout, <<>>) of
            {done, 0, Bytes} ->
                Bytes;
            {done, Code, _} ->
                throw({smoke, #{kind => subprocess_exit, code => Code}});
            {stop, Kind} ->
                stop_child(Port),
                fail(Kind)
        end
    after
        try
            port_close(Port)
        catch
            _:_ -> ok
        end
    end.

-spec collect(port(), integer(), binary()) ->
    {done, integer(), binary()} | {stop, subprocess_timeout | subprocess_output_limit}.
collect(Port, Deadline, Acc) ->
    Remaining = max(0, Deadline - erlang:monotonic_time(millisecond)),
    receive
        {Port, {data, Data}} when byte_size(Acc) + byte_size(Data) =< 1048576 ->
            collect(Port, Deadline, <<Acc/binary, Data/binary>>);
        {Port, {data, _}} ->
            {stop, subprocess_output_limit};
        {Port, {exit_status, Code}} ->
            {done, Code, Acc}
    after Remaining -> {stop, subprocess_timeout}
    end.

-spec stop_child(port()) -> ok.
stop_child(Port) ->
    case erlang:port_info(Port, os_pid) of
        undefined ->
            ok;
        {os_pid, Pid} ->
            signal(Pid, "-TERM"),
            case wait_exit(Port, 1000) of
                true ->
                    ok;
                false ->
                    signal(Pid, "-KILL"),
                    case wait_exit(Port, 2000) of
                        true -> ok;
                        false -> fail(subprocess_cleanup_timeout)
                    end
            end
    end.

-spec signal(pos_integer(), string()) -> ok.
signal(Pid, Signal) ->
    Kill = os:find_executable("kill"),
    case Kill of
        false -> fail(missing_posix_kill);
        _ -> ok
    end,
    Port = open_port({spawn_executable, Kill}, [
        exit_status,
        binary,
        {args, [Signal, integer_to_list(Pid)]},
        stderr_to_stdout
    ]),
    try
        _ = collect(Port, erlang:monotonic_time(millisecond) + 1000, <<>>),
        ok
    after
        try
            port_close(Port)
        catch
            _:_ -> ok
        end
    end.

-spec wait_exit(port(), 1000 | 2000) -> boolean().
wait_exit(Port, Timeout) ->
    case collect(Port, erlang:monotonic_time(millisecond) + Timeout, <<>>) of
        {done, _, _} -> true;
        _ -> false
    end.

-doc "Compare exact transport data; report only field names on mismatches.".
-spec compare([trace()], [trace()]) -> {ok, [map()]} | {error, failure()}.
compare(Erlang, Python) ->
    safely(comparison, fun() ->
        ok = validate_differences(differences()),
        Names = [N || {N, _, _, _} <- scenarios()],
        case {[maps:get(scenario, T) || T <- Erlang], [maps:get(scenario, T) || T <- Python]} of
            {Names, Names} -> ok;
            _ -> fail(scenario_set_or_order)
        end,
        Differences = lists:append([compare_trace(E, P) || {E, P} <- lists:zip(Erlang, Python)]),
        {ok, Differences}
    end).

-spec compare_trace(trace(), trace()) -> [map()].
compare_trace(
    #{scenario := Name, request := EReq, response := EResp},
    #{request := PReq, response := PResp}
) ->
    lists:foreach(
        fun(Field) ->
            equal(
                #{scenario => Name, section => request, field => Field},
                maps:get(Field, EReq),
                maps:get(Field, PReq)
            )
        end,
        [method, path, query, body]
    ),
    lists:foreach(
        fun(Field) ->
            equal(
                #{scenario => Name, section => response, field => Field},
                maps:get(Field, EResp),
                maps:get(Field, PResp)
            )
        end,
        [status, headers, other_headers, body]
    ),
    EH = maps:get(headers, EReq),
    PH = maps:get(headers, PReq),
    lists:filtermap(
        fun(Header) ->
            EValue = maps:get(Header, EH, null),
            PValue = maps:get(Header, PH, null),
            case EValue =:= PValue of
                true ->
                    false;
                false ->
                    case
                        known_header_difference(Header, #{expected => EValue, actual => PValue}, #{
                            expected => EReq, actual => PReq
                        })
                    of
                        true ->
                            Metadata =
                                case Header of
                                    <<"content-length">> ->
                                        (maps:remove(remaining_work, header_metadata()))#{
                                            category := erlang_adaptation,
                                            status := <<"accepted adaptation">>,
                                            python_contract :=
                                                <<"No Content-Length in the saved empty GET">>,
                                            erlang_contract :=
                                                <<"Content-Length: 0 for the empty GET">>,
                                            mapping :=
                                                <<"Allow only 0 versus absent with empty bodies">>,
                                            reason :=
                                                <<"Equivalent empty GET framing: 0 versus absent; other framing differences fail">>
                                        };
                                    _ ->
                                        header_metadata()
                                end,
                            {true, Metadata#{
                                scenario => Name,
                                header => Header,
                                erlang => EValue,
                                python => PValue
                            }};
                        false ->
                            equal(
                                #{scenario => Name, section => request_headers, field => Header},
                                EValue,
                                PValue
                            )
                    end
            end
        end,
        lists:usort(maps:keys(EH) ++ maps:keys(PH))
    ).

-spec known_header_difference(binary(), header_values(), trace_pair()) -> boolean().
known_header_difference(<<"content-length">>, #{expected := <<"0">>, actual := null}, #{
    expected := #{body := <<>>}, actual := #{body := <<>>}
}) ->
    true;
known_header_difference(Header, #{expected := _, actual := _}, #{expected := _, actual := _}) ->
    lists:member(Header, default_differences()).

-spec equal(comparison_location(), term(), term()) ->
    ok | no_return().
equal(#{scenario := _, section := _, field := _}, V, V) ->
    ok;
equal(#{scenario := Name, section := Location, field := Field}, _, _) ->
    throw({smoke, #{kind => mismatch, scenario => Name, location => Location, field => Field}}).

default_differences() ->
    [
        <<"accept-encoding">>,
        <<"connection">>,
        <<"user-agent">>,
        <<"x-stainless-lang">>,
        <<"x-stainless-package-version">>,
        <<"x-stainless-os">>,
        <<"x-stainless-arch">>,
        <<"x-stainless-runtime">>,
        <<"x-stainless-runtime-version">>,
        <<"x-stainless-retry-count">>,
        <<"x-stainless-read-timeout">>,
        <<"x-stainless-async">>,
        <<"x-stainless-raw-response">>
    ].

limitations() ->
    [
        #{
            id => <<"SMOKE-RAW">>,
            category => erlang_adaptation,
            status => <<"accepted adaptation">>,
            scope => <<"Internal buffered HTTP body representation only">>,
            python_contract => <<"Python bytes in the saved HTTP response">>,
            erlang_contract => <<"Erlang binary body in the internal HTTP result">>,
            source => python_source(<<"_legacy_response.py">>),
            erlang_source => <<"src/transport/openai_http.erl">>,
            reason => <<"Language value representation, not a public resource API difference">>,
            mapping => <<"Compare exact bytes; no comparison with Page/Model objects">>,
            tests => [<<"offline_reference_test">>, <<"response_mutations_test">>],
            detail => <<"bytes to binary adaptation; public resource models are not assessed">>
        },
        #{
            id => <<"SMOKE-401">>,
            category => coverage_limit,
            status => <<"not assessed">>,
            scope => <<"HTTP 401 wire response; public exception/error contract excluded">>,
            python_contract => <<"AuthenticationError retains the HTTP response">>,
            erlang_contract => <<"Internal transport returns HTTP status/headers/body">>,
            source => python_source(<<"_exceptions.py">>),
            erlang_source => <<"src/transport/openai_http.erl">>,
            reason =>
                <<"Different layers are tested; raw transport is not a public API deviation">>,
            mapping => <<"Compare the saved response, not exception/result shapes">>,
            tests => [<<"offline_reference_test">>],
            detail => <<"Public resource error parity must be checked with the resource API">>
        },
        #{
            id => <<"SMOKE-SUBSET">>,
            category => coverage_limit,
            status => <<"not assessed">>,
            scope => <<"Two GET scenarios with empty query and body">>,
            python_contract => <<"models.with_raw_response.list, retries disabled">>,
            erlang_contract => <<"Buffered HTTP subset only">>,
            source => python_source(<<"resources/models.py">>),
            erlang_source => <<"tools/lib/openai_http_comparison.erl">>,
            reason => <<"A smoke is not whole-SDK coverage">>,
            mapping => <<"No inference about nonempty encoding/retries/SSE/WS/resource behavior">>,
            tests => [<<"offline_reference_test">>],
            detail =>
                <<"GET with empty query/body; no retries, nonempty payload encoding, SSE/WS, public resource/error parity or upstream pytest run">>
        }
    ].

header_metadata() ->
    #{
        id => <<"SMOKE-HEADERS">>,
        category => temporary_functional_gap,
        status => <<"known gap">>,
        scope => <<"Observed SDK/default request headers">>,
        python_contract => <<"Python SDK and HTTP client add the recorded default headers">>,
        erlang_contract =>
            <<"Erlang platform/retry/read-timeout defaults are emitted; saved traces may predate them">>,
        source => python_source(<<"_base_client.py">>),
        erlang_source => <<"src/transport/openai_http.erl">>,
        reason =>
            <<"Runtime identities intentionally differ; remaining backend defaults and historical traces are recorded explicitly">>,
        mapping => <<"Only enumerated header names may differ; unknown differences fail">>,
        tests => [
            <<"header_audit_test">>, <<"empty_get_framing_test">>, <<"offline_reference_test">>
        ],
        remaining_work =>
            <<"Default request header parity with the supported resource/options layer">>
    }.

python_source(File) ->
    <<"https://github.com/openai/openai-python/blob/311924f055110122991cc23b988a1836793551a1/src/openai/",
        File/binary>>.

differences() ->
    [header_metadata() | limitations()].

-spec validate_differences([map()]) -> ok.
validate_differences(Entries) ->
    Required = [
        id,
        category,
        status,
        scope,
        python_contract,
        erlang_contract,
        source,
        erlang_source,
        reason,
        mapping,
        tests
    ],
    case
        lists:all(
            fun(E) ->
                lists:all(
                    fun(K) ->
                        maps:is_key(K, E)
                    end,
                    Required
                )
            end,
            Entries
        )
    of
        true -> ok;
        false -> fail(incomplete_difference_metadata)
    end,
    IDs = [maps:get(id, E) || E <- Entries],
    case length(IDs) =:= length(lists:usort(IDs)) of
        true -> ok;
        false -> fail(duplicate_difference_id)
    end.

-spec artifacts([trace()], [trace()]) -> [{string(), binary()}].
artifacts(E, P) ->
    lists:append([
        begin
            {Trace, Bodies} = lists:mapfoldl(
                fun(T, Acc) ->
                    R = maps:get(response, T),
                    Body = maps:get(body, R),
                    File = Lang ++ "-" ++ binary_to_list(maps:get(scenario, T)) ++ ".body.json",
                    {
                        T#{
                            response := (maps:remove(body, R))#{
                                body_file => list_to_binary(File),
                                body_bytes => byte_size(Body),
                                body_sha256 =>
                                    binary:encode_hex(crypto:hash(sha256, Body), lowercase)
                            }
                        },
                        [{File, Body} | Acc]
                    }
                end,
                [],
                Records
            ),
            [{Lang ++ ".json", iolist_to_binary(openai_inventory:encode(Trace))} | Bodies]
        end
     || {Lang, Records} <- [{"erlang", E}, {"python", P}]
    ]).
