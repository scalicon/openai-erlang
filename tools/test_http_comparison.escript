#!/usr/bin/env escript
%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.
-mode(compile).

main([]) ->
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
                    io:format(standard_error, "FAIL: tool compilation ~ts: ~p~n", [
                        File, Diagnostics
                    ]),
                    halt(1)
            end
        end,
        [
            "lib/openai_inventory.erl",
            "lib/openai_http_comparison.erl",
            "test/openai_http_comparison_tests.erl"
        ]
    ),
    case openai_http_comparison:prepare() of
        ok ->
            case eunit:test(openai_http_comparison_tests, [verbose]) of
                ok ->
                    io:format(
                        "PASS: compared Erlang to saved pinned Python trace; Python SDK not run.~n"
                    );
                _ ->
                    halt(1)
            end;
        {error, Reason} ->
            io:format(standard_error, "FAIL: ~p~n", [Reason]),
            halt(1)
    end.
