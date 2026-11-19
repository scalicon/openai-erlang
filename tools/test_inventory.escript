#!/usr/bin/env escript
%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.
-mode(compile).

main(Args) ->
    Dir = filename:dirname(escript:script_name()),
    lists:foreach(
        fun(Rel) ->
            File = filename:join(Dir, Rel),
            case compile:file(File, [binary, debug_info, return_errors, return_warnings]) of
                {ok, Mod, Beam, []} ->
                    {module, Mod} = code:load_binary(Mod, File, Beam);
                Error ->
                    Diagnostics =
                        case Error of
                            {ok, _, _, Warnings} -> #{errors => [], warnings => Warnings};
                            {error, Errors, Warnings} -> #{errors => Errors, warnings => Warnings}
                        end,
                    io:format(standard_error, "Compilation failed ~ts: ~p~n", [File, Diagnostics]),
                    halt(1)
            end
        end,
        [
            "lib/openai_python_surface.erl",
            "lib/openai_inventory.erl",
            "lib/openai_reference.erl",
            "test/openai_inventory_tests.erl",
            "test/openai_reference_tests.erl"
        ]
    ),
    ok = eunit:test([openai_inventory_tests, openai_reference_tests], [verbose]),
    case Args of
        [] ->
            ok;
        ["--reference", Root] ->
            ok = openai_inventory_tests:reference(Root);
        _ ->
            io:format(
                standard_error,
                "usage: escript tools/test_inventory.escript [--reference SOURCE_ROOT]~n",
                []
            ),
            halt(1)
    end.
