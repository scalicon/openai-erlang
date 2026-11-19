#!/usr/bin/env escript
%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.
-mode(compile).

main(Args) ->
    Dir = filename:join(filename:dirname(escript:script_name()), "lib"),
    lists:foreach(
        fun(Name) ->
            File = filename:join(Dir, Name ++ ".erl"),
            case compile:file(File, [binary, return_errors, return_warnings]) of
                {ok, Mod, Beam, []} ->
                    {module, Mod} = code:load_binary(Mod, File, Beam);
                Error ->
                    Diagnostics =
                        case Error of
                            {ok, _, _, Warnings} -> #{errors => [], warnings => Warnings};
                            {error, Errors, Warnings} -> #{errors => Errors, warnings => Warnings}
                        end,
                    io:format(standard_error, "Tool compilation failed ~ts: ~p~n", [
                        File, Diagnostics
                    ]),
                    halt(1)
            end
        end,
        ["openai_python_surface", "openai_inventory", "openai_reference"]
    ),
    Result =
        case Args of
            ["--reference" | _] -> openai_inventory:main(Args);
            _ -> openai_reference:main(Args)
        end,
    case Result of
        ok ->
            ok;
        {error, Reason} ->
            io:format(standard_error, "Inventory failed: ~p~n", [Reason]),
            halt(1)
    end.
