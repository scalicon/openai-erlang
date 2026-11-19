%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_reference_tests).

-moduledoc "Small structural fixtures for reference diff and manual mapping preservation.".

-include_lib("eunit/include/eunit.hrl").

self_diff_test() ->
    C = catalog(),
    D = openai_reference:diff(C, C),
    lists:foreach(
        fun(K) ->
            ?assertEqual(empty(), maps:get(K, D))
        end,
        [resources, async_resources, modules, classes]
    ),
    ?assertEqual(#{added => [], removed => []}, maps:get(diagnostics, D)).

addition_removal_test() ->
    C = catalog(),
    [Old] = maps:get(resources, C),
    D = openai_reference:diff(C, C#{resources => [Old#{path => <<"things.replaced">>}]}),
    ?assertEqual(
        #{added => [<<"things.replaced">>], removed => [<<"things.create">>], changed => []},
        maps:get(resources, D)
    ).

signature_changes_test() ->
    P = parameter(),
    lists:foreach(
        fun(New) ->
            D = openai_reference:diff(catalog(), with_parameters([New])),
            #{added := [], removed := [], changed := [Change]} = maps:get(resources, D),
            ?assertEqual(<<"things.create">>, maps:get(id, Change)),
            ?assertNotEqual(maps:get(before, Change), maps:get('after', Change))
        end,
        [
            P#{required => false, default => [<<"None">>]},
            P#{annotation => [<<"bytes">>]},
            P#{default => [<<"0">>]},
            P#{name => <<"renamed">>}
        ]
    ).

semantic_order_test() ->
    P = parameter(),
    Q = P#{name => <<"other">>},
    Before = with_parameters([P, Q]),
    After = with_parameters([Q, P]),
    ?assertMatch(#{changed := [_]}, maps:get(resources, openai_reference:diff(Before, After))),
    DefaultA = P#{default => [<<"[">>, <<"1">>, <<",">>, <<"2">>, <<"]">>]},
    DefaultB = P#{default => [<<"[">>, <<"2">>, <<",">>, <<"1">>, <<"]">>]},
    ?assertMatch(
        #{changed := [_]},
        maps:get(
            resources,
            openai_reference:diff(with_parameters([DefaultA]), with_parameters([DefaultB]))
        )
    ).

overload_order_test() ->
    C = catalog(),
    [R] = maps:get(resources, C),
    [V] = maps:get(variants, R),
    Other = V#{contract => #{parameters => [], returns => <<"bytes">>}},
    ?assertMatch(
        #{changed := [_]},
        maps:get(
            resources,
            openai_reference:diff(
                C#{resources => [R#{variants => [V, Other]}]},
                C#{resources => [R#{variants => [Other, V]}]}
            )
        )
    ).

input_order_and_locations_test() ->
    C = catalog(),
    [R] = maps:get(resources, C),
    M = #{
        module => <<"openai.other">>,
        file => <<"src/openai/other.py">>,
        sha256 => zeros(),
        declarations => [],
        imports => #{},
        exports => []
    },
    Class = #{symbol => <<"openai.Other">>, members => []},
    Before = C#{
        resources => [R, R#{path => <<"things.parse">>}],
        modules => [M | maps:get(modules, C)],
        classes => [Class | maps:get(classes, C)]
    },
    After = Before#{
        resources => lists:reverse(maps:get(resources, Before)),
        modules => lists:reverse(maps:get(modules, Before)),
        classes => lists:reverse(maps:get(classes, Before))
    },
    ?assertEqual(openai_reference:diff(Before, Before), openai_reference:diff(Before, After)),
    [V] = maps:get(variants, R),
    Moved = R#{line => 999, file => <<"moved.py">>, variants => [V#{line => 123}]},
    ?assertEqual(empty(), maps:get(resources, openai_reference:diff(C, C#{resources => [Moved]}))).

extracted_declarations_test() ->
    C = catalog(),
    [M] = maps:get(modules, C),
    [Class] = maps:get(classes, C),
    lists:foreach(
        fun(Changed) ->
            ?assertMatch(
                #{changed := [_]},
                maps:get(
                    modules,
                    openai_reference:diff(C, C#{modules => [Changed]})
                )
            )
        end,
        [
            M#{exports => [[<<"__all__">>, <<"=">>, <<"[]">>]]},
            M#{
                declarations => [
                    #{kind => field, name => <<"timeout">>, annotation => [<<"float">>]}
                ]
            },
            M#{imports => #{<<"Helper">> => <<"openai.helper.Helper">>}},
            M#{imports => #{<<"file">> => <<"openai.files.File">>}}
        ]
    ),
    Wrapper = #{kind => assignment, name => <<"with_raw_response">>, value => [<<"Wrapper">>]},
    ?assertMatch(
        #{changed := [_]},
        maps:get(
            classes,
            openai_reference:diff(C, C#{classes => [Class#{members => [Wrapper]}]})
        )
    ),
    A = #{kind => field, name => <<"a">>, annotation => [<<"str">>]},
    B = A#{name => <<"b">>},
    ?assertEqual(
        empty(),
        maps:get(
            classes,
            openai_reference:diff(
                C#{classes => [Class#{members => [A, B]}]},
                C#{classes => [Class#{members => [B, A]}]}
            )
        )
    ).

diagnostics_test() ->
    C = catalog(),
    D = #{kind => unresolved, line => 1, file => <<"client.py">>},
    Diff = openai_reference:diff(C, C#{diagnostics => [D]}),
    ?assertEqual(
        #{added => [#{<<"kind">> => <<"unresolved">>}], removed => []}, maps:get(diagnostics, Diff)
    ),
    ?assertEqual(
        #{added => [], removed => []},
        maps:get(
            diagnostics,
            openai_reference:diff(C#{diagnostics => [D]}, C#{diagnostics => [D#{line => 99}]})
        )
    ).

manifest_test() ->
    C = catalog(),
    M = openai_reference:manifest(C, <<"v1">>, sha(), <<"https://example.test/source">>),
    ?assertEqual(unverified, maps:get(commit_verification, M)),
    ?assertEqual(sha(), maps:get(commit_sha, M)),
    ?assertEqual(2, length(maps:get(source_files, M))),
    ?assertEqual(
        M, openai_reference:manifest(C, <<"v1">>, sha(), <<"https://example.test/source">>)
    ),
    ?assertThrow(invalid_commit_sha, openai_reference:manifest(C, <<"v1">>, <<"main">>, <<"url">>)),
    [Module] = maps:get(modules, C),
    Changed = openai_reference:manifest(
        C#{modules => [Module#{sha256 => sha256_b()}]}, <<"v1">>, sha(), <<"url">>
    ),
    ?assertNotEqual(maps:get(source_sha256, M), maps:get(source_sha256, Changed)),
    ?assertNotEqual(maps:get(inventory_sha256, M), maps:get(inventory_sha256, Changed)).

manifest_cli_test() ->
    fixture(fun(Root) ->
        Src = filename:join([Root, "src", "openai"]),
        ok = filelib:ensure_dir(filename:join(Src, "placeholder")),
        ok = file:write_file(filename:join(Src, "_client.py"), <<
            "from .resources import Things\nclass OpenAI:\n"
            "    @property\n    def things(self) -> Things:\n        pass\n"
            "class AsyncOpenAI(OpenAI):\n    pass\n"
        >>),
        ok = file:write_file(filename:join(Src, "resources.py"), <<
            "class Things:\n    def create(self, data: str = None) -> str:\n        pass\n"
        >>),
        ok = file:write_file(filename:join(Root, "api.md"), <<"client.things.<a>create</a>(">>),
        lists:foreach(
            fun(Name) ->
                ?assertEqual(
                    ok,
                    openai_reference:main([
                        "--manifest",
                        "--reference",
                        Root,
                        "--version",
                        "v1",
                        "--commit",
                        binary_to_list(sha()),
                        "--source-url",
                        "https://example.test/source",
                        "--output",
                        filename:join(Root, Name)
                    ])
                )
            end,
            ["a", "b"]
        ),
        lists:foreach(
            fun(File) ->
                ?assertEqual(
                    file:read_file(filename:join([Root, "a", File])),
                    file:read_file(filename:join([Root, "b", File]))
                )
            end,
            ["inventory.json", "reference.json"]
        ),
        {ok, RefBytes} = file:read_file(filename:join([Root, "a", "reference.json"])),
        {ok, InventoryBytes} = file:read_file(filename:join([Root, "a", "inventory.json"])),
        Ref = json:decode(RefBytes),
        ?assertEqual(<<"unverified">>, maps:get(<<"commit_verification">>, Ref)),
        ?assertEqual(
            binary:encode_hex(crypto:hash(sha256, InventoryBytes), lowercase),
            maps:get(<<"inventory_sha256">>, Ref)
        ),
        lists:foreach(
            fun(#{<<"file">> := File, <<"sha256">> := Hash}) ->
                {ok, Bytes} = file:read_file(filename:join(Root, File)),
                ?assertEqual(binary:encode_hex(crypto:hash(sha256, Bytes), lowercase), Hash)
            end,
            maps:get(<<"source_files">>, Ref)
        )
    end).

mapping_audit_test() ->
    C = catalog(),
    E = entry(<<"things.create">>),
    ?assertEqual(
        #{format_version => 1, missing_mappings => [], stale_mappings => []},
        openai_reference:mappings(C, #{format_version => 1, entries => [E]})
    ),
    ?assertEqual(
        #{
            format_version => 1,
            missing_mappings => [<<"things.create">>],
            stale_mappings => [<<"things.gone">>]
        },
        openai_reference:mappings(C, #{format_version => 1, entries => [entry(<<"things.gone">>)]})
    ),
    ?assertThrow(
        {duplicate_identifiers, mapping},
        openai_reference:mappings(C, #{format_version => 1, entries => [E, E]})
    ),
    ?assertThrow(
        {missing_mapping_field, <<"tests">>},
        openai_reference:mappings(C, #{format_version => 1, entries => [maps:remove(tests, E)]})
    ).

cli_preservation_and_repeatability_test() ->
    fixture(fun(Root) ->
        Input = filename:join(Root, "inventory.json"),
        Manual = filename:join(Root, "manual.json"),
        ok = file:write_file(Input, openai_inventory:encode(catalog())),
        E = (entry(<<"things.create">>))#{
            erlang => #{
                module => <<"openai_things">>,
                function => <<"create">>,
                arity => null
            },
            phase => <<"1">>,
            status => <<"partial">>,
            tests => [<<"actual_suite:case">>],
            differences => [<<"reviewed difference">>]
        },
        Bytes = iolist_to_binary([
            " \n", openai_inventory:encode(#{format_version => 1, entries => [E]})
        ]),
        ok = file:write_file(Manual, Bytes),
        lists:foreach(
            fun(Name) ->
                ?assertEqual(
                    ok,
                    openai_reference:main([
                        "--check-mappings",
                        Input,
                        Manual,
                        "--output",
                        filename:join(Root, Name)
                    ])
                ),
                ?assertEqual({ok, Bytes}, file:read_file(Manual))
            end,
            ["audit-a", "audit-b"]
        ),
        ?assertEqual(
            file:read_file(filename:join([Root, "audit-a", "mappings-report.json"])),
            file:read_file(filename:join([Root, "audit-b", "mappings-report.json"]))
        ),
        ?assertEqual(
            ok, openai_reference:main(["--init-mappings", "--output", filename:join(Root, "init")])
        ),
        ?assertMatch(
            {error, {output_exists, _}},
            openai_reference:main(
                ["--init-mappings", "--output", filename:join(Root, "init")]
            )
        ),
        ?assertEqual({ok, Bytes}, file:read_file(Manual)),
        lists:foreach(
            fun(Name) ->
                ?assertEqual(
                    ok,
                    openai_reference:main([
                        "--diff",
                        Input,
                        Input,
                        "--output",
                        filename:join(Root, Name)
                    ])
                )
            end,
            ["diff-a", "diff-b"]
        ),
        ?assertEqual(
            file:read_file(filename:join([Root, "diff-a", "diff.json"])),
            file:read_file(filename:join([Root, "diff-b", "diff.json"]))
        )
    end).

input_errors_test() ->
    C = catalog(),
    [R] = maps:get(resources, C),
    ?assertThrow(unsupported_format_version, openai_reference:diff(C, C#{format_version => 2})),
    ?assertThrow(
        {duplicate_identifiers, <<"path">>}, openai_reference:diff(C, C#{resources => [R, R]})
    ),
    ?assertThrow(
        {invalid_inventory_field, <<"resources">>},
        openai_reference:diff(C, maps:remove(resources, C))
    ),
    fixture(fun(Root) ->
        Bad = filename:join(Root, "bad.json"),
        Out = filename:join(Root, "out"),
        ok = file:write_file(Bad, <<"{broken">>),
        ?assertEqual(
            {error, {invalid_json, Bad}},
            openai_reference:main(["--diff", Bad, Bad, "--output", Out])
        ),
        ?assertMatch(
            {error, {input_error, _, enoent}},
            openai_reference:main(
                ["--diff", filename:join(Root, "missing.json"), Bad, "--output", Out]
            )
        ),
        ?assertNot(filelib:is_dir(Out))
    end).

output_boundary_test() ->
    lists:foreach(
        fun(Out) ->
            ?assertMatch(
                {error, {output_outside_checkout, _}},
                openai_reference:main(["--init-mappings", "--output", Out])
            )
        end,
        [
            "tools/forbidden-output",
            "_checkout-other/forbidden",
            "_checkout/../forbidden",
            "_checkout"
        ]
    ),
    fixture(fun(Root) ->
        Link = filename:join(Root, "link"),
        ok = file:make_symlink(filename:absname("tools"), Link),
        ?assertMatch(
            {error, {output_symlink, _}},
            openai_reference:main(
                ["--init-mappings", "--output", filename:join(Link, "forbidden-output")]
            )
        ),
        ok = file:delete(Link),
        ?assertNot(filelib:is_dir("tools/forbidden-output"))
    end).

empty() ->
    #{added => [], removed => [], changed => []}.

parameter() ->
    #{
        name => <<"data">>,
        kind => parameter,
        annotation => [<<"str">>],
        default => null,
        required => true
    }.

zeros() ->
    binary:copy(<<"0">>, 64).

sha256_b() ->
    binary:copy(<<"b">>, 64).

sha() ->
    binary:copy(<<"a">>, 40).

entry(Path) ->
    #{
        python => Path,
        erlang => null,
        phase => null,
        status => null,
        tests => null,
        differences => null
    }.

with_parameters(Parameters) ->
    C = catalog(),
    [R] = maps:get(resources, C),
    [V] = maps:get(variants, R),
    C#{
        resources => [
            R#{variants => [V#{contract => #{parameters => Parameters, returns => <<"str">>}}]}
        ]
    }.

catalog() ->
    V = #{
        name => <<"create">>,
        kind => function,
        line => 2,
        contract => #{parameters => [parameter()], returns => <<"str">>}
    },
    R = #{
        path => <<"things.create">>,
        symbol => <<"openai.resources.Things.create">>,
        file => <<"src/openai/resources.py">>,
        line => 2,
        variants => [V]
    },
    #{
        format_version => 1,
        resources => [R],
        async_resources => [R],
        modules => [
            #{
                module => <<"openai.resources">>,
                file => <<"src/openai/resources.py">>,
                sha256 => zeros(),
                imports => #{},
                exports => [],
                declarations => []
            }
        ],
        classes => [#{symbol => <<"openai.resources.Things">>, members => [V]}],
        diagnostics => [],
        api_md_sha256 => zeros()
    }.

fixture(Fun) ->
    Root = filename:join([
        "_checkout", "reference-tests", integer_to_list(erlang:unique_integer([positive]))
    ]),
    ok = filelib:ensure_dir(filename:join(Root, "placeholder")),
    try
        Fun(Root)
    after
        ok = file:del_dir_r(Root)
    end.
