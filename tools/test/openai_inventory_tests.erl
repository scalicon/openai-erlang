%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_inventory_tests).

-moduledoc "Inventory regression tests. Synthetic Python inputs are data, never executed.".

-include_lib("eunit/include/eunit.hrl").

-export([reference/1]).

strings_comments_and_multiline_test() ->
    Nodes = openai_python_surface:parse(<<
        "# def fake():\nclass Real:\n"
        "    \"\"\"class Fake:\n    def false_positive(self):\n        pass\n\"\"\"\n"
        "    @decorator(\"),:#\")\n"
        "    async def run(\n        self, *, data: list[tuple[str, int]] = [(\"x,y\", 1)],\n"
        "    ) -> str:\n        return f\"{data}:#\"\n"
    >>),
    [#{kind := class, children := [_, F]}] = Nodes,
    ?assertEqual(function, maps:get(kind, F)),
    ?assertEqual(<<"run">>, maps:get(name, F)),
    ?assertEqual(true, maps:get(async, F)),
    ?assertEqual(1, length(maps:get(decorators, F))).

lexical_failures_test() ->
    lists:foreach(
        fun(Bytes) ->
            ?assertException(throw, {python_surface, _, _}, openai_python_surface:parse(Bytes))
        end,
        [
            <<"x = [1)\n">>,
            <<"x = 'unterminated\n">>,
            <<"x = (\n">>,
            <<"\tclass Bad:\n    pass\n">>,
            <<"class A:\n    x=1\n  x=2\n">>,
            <<"x = `unsafe`\n">>
        ]
    ).

balanced_split_test() ->
    ?assertEqual(
        [[<<"x">>], [<<"[">>, <<"1">>, <<",">>, <<"2">>, <<"]">>], [<<"z">>]],
        openai_python_surface:split(
            [
                <<"x">>,
                <<",">>,
                <<"[">>,
                <<"1">>,
                <<",">>,
                <<"2">>,
                <<"]">>,
                <<",">>,
                <<"z">>
            ],
            <<",">>
        )
    ).

graph_and_contract_test() ->
    fixture(fun(Root) ->
        {ok, C} = openai_inventory:catalog(Root),
        Rows = maps:get(resources, C),
        ?assertEqual([<<"things.create">>, <<"things.parse">>], [maps:get(path, R) || R <- Rows]),
        ?assertEqual([], maps:get(missing_from_source, C)),
        ?assertEqual([<<"things.parse">>], maps:get(additional_source_paths, C)),
        [Create, _] = Rows,
        [Variant] = maps:get(variants, Create),
        [_, _, Param] = maps:get(parameters, maps:get(contract, Variant)),
        ?assertEqual(<<"data">>, maps:get(name, Param)),
        ?assertEqual(false, maps:get(required, Param)),
        ?assertEqual(
            [<<"{">>, <<"'x'">>, <<":">>, <<"[">>, <<"1">>, <<",">>, <<"2">>, <<"]">>, <<"}">>],
            maps:get(default, Param)
        ),
        ?assertEqual(C, element(2, openai_inventory:catalog(Root))),
        Out = filename:join(Root, "generated"),
        ?assertEqual(ok, openai_inventory:main(["--reference", Root, "--output", Out])),
        ?assertEqual(
            {error, {output_exists, Out}},
            openai_inventory:main(["--reference", Root, "--output", Out])
        )
    end).

missing_api_method_test() ->
    fixture(fun(Root) ->
        write(Root, "api.md", <<"client.things.<a href='x'>missing</a>(">>),
        {ok, C} = openai_inventory:catalog(Root),
        ?assertEqual([<<"things.missing">>], maps:get(missing_from_source, C)),
        ?assertMatch(
            {error, {api_md_mismatch, _}},
            openai_inventory:main(["--reference", Root, "--output", filename:join(Root, "mismatch")])
        )
    end).

unresolved_resource_test() ->
    fixture(fun(Root) ->
        write(Root, "src/openai/resources/__init__.py", <<"from .missing import Things\n">>),
        ?assertException(error, {badkey, _}, openai_inventory:catalog(Root))
    end).

sync_async_mismatch_test() ->
    fixture(fun(Root) ->
        write(Root, "src/openai/resources/async_things.py", <<
            "class AsyncThings:\n    def different(self):\n        pass\n"
        >>),
        ?assertException(
            throw, {sync_async_resource_mismatch, _, _}, openai_inventory:catalog(Root)
        )
    end).

dynamic_exports_diagnostic_test() ->
    fixture(fun(Root) ->
        write(Root, "src/openai/__init__.py", <<
            "from .legacy import *\nregister()\nif flag:\n    def __getattr__(name):\n        return globals()[name]\n"
        >>),
        {ok, C} = openai_inventory:catalog(Root),
        Kinds = [maps:get(kind, D) || D <- maps:get(diagnostics, C)],
        ?assert(lists:member(unresolved_star_exports, Kinds)),
        ?assert(lists:member(uninterpreted_surface_statement, Kinds)),
        ?assert(lists:member(dynamic_module_exports, Kinds))
    end).

api_html_test() ->
    ?assertEqual(
        [<<"things.create">>],
        openai_inventory:api_paths(<<
            "client.things.<a href='create.py'>create</a>(params)\n"
            "client.things.<a href='create.py'>create</a>(overload)"
        >>)
    ),
    ?assertThrow(no_api_md_methods, openai_inventory:api_paths(<<"No methods">>)).

root_resource_attribute_test() ->
    fixture(fun(Root) ->
        resource_attribute_fixture(
            Root,
            <<"    extra: Extra\n    def __init__(self):\n        self.extra = Extra()\n">>,
            <<>>
        ),
        Error =
            {unsupported_resource_attribute, #{
                client => <<"openai._client.OpenAI">>,
                attribute => <<"extra">>,
                target => <<"openai.resources.extra.Extra">>,
                file => <<"src/openai/_client.py">>,
                line => 4
            }},
        ?assertThrow(Error, openai_inventory:catalog(Root)),
        Out = filename:join(Root, "rejected"),
        ?assertEqual({error, Error}, openai_inventory:main(["--reference", Root, "--output", Out])),
        ?assertNot(filelib:is_dir(Out))
    end).

root_resource_constructor_test() ->
    fixture(fun(Root) ->
        resource_attribute_fixture(
            Root, <<"    def __init__(self):\n        self.extra = Extra()\n">>, <<>>
        ),
        ?assertThrow(
            {unsupported_resource_attribute, #{
                client := <<"openai._client.OpenAI">>,
                attribute := <<"extra">>,
                target := <<"openai.resources.extra.Extra">>,
                file := <<"src/openai/_client.py">>,
                line := 5
            }},
            openai_inventory:catalog(Root)
        )
    end).

async_root_resource_attribute_test() ->
    fixture(fun(Root) ->
        resource_attribute_fixture(Root, <<>>, <<"    extra: Extra\n">>),
        ?assertThrow(
            {unsupported_resource_attribute, #{
                client := <<"openai._client.AsyncOpenAI">>,
                attribute := <<"extra">>,
                target := <<"openai.resources.extra.Extra">>,
                file := <<"src/openai/_client.py">>,
                line := 8
            }},
            openai_inventory:catalog(Root)
        )
    end).

root_scalar_attribute_test() ->
    fixture(fun(Root) ->
        Scalar = <<"    api_key: str\n    def __init__(self):\n        self.api_key = str()\n">>,
        resource_attribute_fixture(Root, Scalar, Scalar),
        {ok, C} = openai_inventory:catalog(Root),
        assert_resource_paths(
            [<<"things.create">>, <<"things.parse">>],
            [maps:get(path, R) || R <- maps:get(resources, C)]
        )
    end).

source_only_replacement_test() ->
    fixture(fun(Root) ->
        Expected = [<<"things.create">>, <<"things.parse">>],
        {ok, Before} = openai_inventory:catalog(Root),
        assert_resource_paths(Expected, [maps:get(path, R) || R <- maps:get(resources, Before)]),
        File = filename:join(Root, "src/openai/resources/things.py"),
        {ok, Original} = file:read_file(File),
        Changed = binary:replace(
            Original, <<"    parse = parse_helper">>, <<"    replaced = parse_helper">>
        ),
        ?assertNotEqual(Original, Changed),
        write(Root, "src/openai/resources/things.py", Changed),
        {ok, After} = openai_inventory:catalog(Root),
        lists:foreach(
            fun(Key) ->
                ?assertEqual(length(maps:get(Key, Before)), length(maps:get(Key, After)))
            end,
            [resources, api_md_paths, additional_source_paths]
        ),
        ?assertEqual([], maps:get(missing_from_source, After)),
        ?assertEqual([<<"things.replaced">>], maps:get(additional_source_paths, After)),
        Actual = [maps:get(path, R) || R <- maps:get(resources, After)],
        ?assertError({assertEqual, _}, assert_resource_paths(Expected, Actual))
    end).

inline_suite_test() ->
    [C] = openai_python_surface:parse(<<"class Empty: ...\n">>),
    ?assertEqual([<<":">>], maps:get(signature, C)),
    ?assertThrow(
        {python_surface, 1, unsupported_inline_declaration_suite},
        openai_python_surface:parse(<<"def run(): return 42\n">>)
    ).

inheritance_cycle_test() ->
    fixture(fun(Root) ->
        write(Root, "src/openai/resources/things.py", <<
            "class Base(Things):\n    pass\nclass Things(Base):\n    pass\n"
        >>),
        ?assertException(throw, {inheritance_cycle, _}, openai_inventory:catalog(Root))
    end).

ambiguous_inheritance_test() ->
    fixture(fun(Root) ->
        write(Root, "src/openai/resources/things.py", <<
            "class First: pass\nclass Second: pass\nclass Things(First, Second): pass\n"
        >>),
        ?assertException(
            throw, {unsupported_multiple_internal_bases, _, _}, openai_inventory:catalog(Root)
        )
    end).

dynamic_resource_class_test() ->
    fixture(fun(Root) ->
        write(Root, "src/openai/resources/things.py", <<
            "class Things:\n    if flag:\n        def create(self):\n            pass\n"
        >>),
        ?assertException(throw, {dynamic_resource_class, _, _, _}, openai_inventory:catalog(Root))
    end).

overloads_and_annotations_test() ->
    fixture(fun(Root) ->
        write(Root, "src/openai/resources/things.py", <<
            "class Things:\n    model: str\n"
            "    @overload\n    def create(self, *, stream: Literal[True]) -> Stream: ...\n"
            "    @overload\n    def create(self, *, stream: Literal[False] = False) -> Response: ...\n"
            "    def create(self, *, stream: bool = False) -> Union[Stream, Response]:\n        pass\n"
        >>),
        %% An annotated resource attribute is not a callable. It is retained in
        %% the declaration catalog, and rejected as an unclassified graph edge.
        ?assertException(
            throw, {unsupported_resource_assignment, _, _}, openai_inventory:catalog(Root)
        ),
        write(Root, "src/openai/resources/things.py", <<
            "class Things:\n"
            "    @overload\n    def create(self, *, stream: Literal[True]) -> Stream: ...\n"
            "    @overload\n    def create(self, *, stream: Literal[False] = False) -> Response: ...\n"
            "    def create(self, *, stream: bool = False) -> Union[Stream, Response]:\n        pass\n"
        >>),
        {ok, C} = openai_inventory:catalog(Root),
        [Row] = maps:get(resources, C),
        ?assertEqual(3, length(maps:get(variants, Row)))
    end).

-doc "Optional full pinned-source acceptance test, without Python or network access.".
-spec reference(file:filename_all()) -> ok.
reference(Root) ->
    {ok, C} = openai_inventory:catalog(Root),
    ?assertEqual(436, length(maps:get(resources, C))),
    ?assertEqual(377, length(maps:get(api_md_paths, C))),
    ?assertEqual(59, length(maps:get(additional_source_paths, C))),
    ?assertEqual([], maps:get(missing_from_source, C)),
    Paths = [maps:get(path, R) || R <- maps:get(resources, C)],
    ExpectedFile = filename:join([
        filename:dirname(?FILE), "data", "openai_v3_52_0_resource_paths.term"
    ]),
    {ok, [Expected]} = file:consult(ExpectedFile),
    ?assertEqual(436, length(Expected)),
    ?assertEqual(Expected, lists:usort(Expected)),
    assert_resource_paths(Expected, Paths),
    assert_resource_paths(Expected, [maps:get(path, R) || R <- maps:get(async_resources, C)]),
    io:format(
        "Pinned reference acceptance: exact 436 sync/async paths / 377 api.md / 59 source-only PASS~n"
    ),
    ok.

assert_resource_paths(Expected, Actual) ->
    ?assertEqual(#{missing => [], unexpected => []}, #{
        missing => lists:sort(Expected) -- lists:sort(Actual),
        unexpected => lists:sort(Actual) -- lists:sort(Expected)
    }).

resource_attribute_fixture(Root, SyncAttributes, AsyncAttributes) ->
    write(
        Root,
        "src/openai/resources/extra.py",
        <<"class Extra:\n    def added(self):\n        pass\n">>
    ),
    write(Root, "src/openai/_client.py", <<
        "from .resources import Things, AsyncThings\nfrom .resources.extra import Extra\n"
        "class OpenAI:\n",
        SyncAttributes/binary,
        "    @cached_property\n    def things(self) -> Things:\n        return Things()\n"
        "class AsyncOpenAI:\n",
        AsyncAttributes/binary,
        "    @cached_property\n    def things(self) -> AsyncThings:\n        return AsyncThings()\n"
    >>).

fixture(Fun) ->
    Root = filename:join([
        "_checkout",
        "compatibility",
        "inventory-tests",
        integer_to_list(erlang:unique_integer([positive]))
    ]),
    try
        write(Root, "src/openai/_client.py", <<
            "from .resources import Things, AsyncThings\n"
            "class OpenAI:\n    @cached_property\n    def things(self) -> Things:\n        return Things()\n"
            "class AsyncOpenAI:\n    @cached_property\n    def things(self) -> AsyncThings:\n        return AsyncThings()\n"
        >>),
        write(Root, "src/openai/resources/__init__.py", <<
            "from .things import Things as Things\nfrom .async_things import AsyncThings\n"
        >>),
        write(Root, "src/openai/resources/things.py", <<
            "def parse_helper(data):\n    return data\n"
            "class Base:\n    def create(self, *, data: dict[str, list[int]] = {'x': [1, 2]}) -> object:\n        pass\n"
            "class Things(Base):\n    parse = parse_helper\n"
        >>),
        write(Root, "src/openai/resources/async_things.py", <<
            "from .things import Things\nclass AsyncThings(Things):\n    pass\n"
        >>),
        write(Root, "api.md", <<"client.things.<a href='x'>create</a>(params)">>),
        Fun(Root)
    after
        ok = file:del_dir_r(Root)
    end.

write(Root, Rel, Bytes) ->
    Path = filename:join(Root, Rel),
    ok = filelib:ensure_dir(Path),
    ok = file:write_file(Path, Bytes).
