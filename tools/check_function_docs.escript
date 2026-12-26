#!/usr/bin/env escript
%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-mode(compile).

%% Check the production definitions by default, or use --test for TEST branches.
main(["--self-test"]) ->
    self_test();
main(Flags) ->
    Defines =
        case lists:member("--test", Flags) of
            true -> ['TEST'];
            false -> []
        end,
    Args = lists:delete("--test", Flags),
    {Mode, Roots} =
        case Args of
            ["--all" | Paths] -> {all, Paths};
            _ -> {missing, Args}
        end,
    case invalid_roots(Roots) of
        [] ->
            ok;
        Invalid ->
            io:format(standard_error, "Invalid source directories: ~tp~n", [Invalid]),
            halt(1)
    end,
    Files = lists:append([
        filelib:fold_files(D, ".*\\.erl$", true, fun(F, A) -> [F | A] end, [])
     || D <-
            case Roots of
                [] -> ["src"];
                _ -> Roots
            end
    ]),
    Rows = lists:append([check(F, Defines) || F <- lists:sort(Files)]),
    Missing = [
        R
     || {_, _, _, Spec, Doc, _} = R <- Rows,
        Spec =:= 0 orelse Doc =:= missing orelse Doc =:= unexplained
    ],
    lists:foreach(
        fun({M, N, A, S, D, L}) ->
            io:format("~s:~s/~B\t~B\t~s\t~B~n", [M, N, A, S, D, L])
        end,
        case Mode of
            all -> Rows;
            missing -> Missing
        end
    ),
    io:format("~B modules, ~B MFA, ~B incomplete~n", [length(Files), length(Rows), length(Missing)]),
    case {Rows, Missing} of
        {[_ | _], []} -> ok;
        _ -> halt(1)
    end.

check(File, Defines) ->
    {ok, Forms} = epp:parse_file(File, [], Defines),
    [] = [Error || {error, Error} <- Forms],
    [M] = [Module || {attribute, _, module, Module} <- Forms],
    Exports = lists:append([E || {attribute, _, export, E} <- Forms]),
    Specs = maps:from_list([{FA, L} || {attribute, L, spec, {FA, _}} <- Forms]),
    {ok, Bin} = file:read_file(File),
    Lines = list_to_tuple(binary:split(Bin, <<"\n">>, [global])),
    {_, Rows} = lists:foldl(
        fun
            ({attribute, L, doc, Doc}, {_, Acc}) when not is_map(Doc) -> {{L, Doc}, Acc};
            ({attribute, _, K, _}, {_, Acc}) when K =:= type; K =:= opaque; K =:= callback ->
                {none, Acc};
            ({function, L, N, A, _}, {Doc, Acc}) ->
                Spec = maps:get({N, A}, Specs, 0),
                Start =
                    case Spec of
                        0 -> L;
                        _ -> Spec
                    end,
                Public = lists:member({N, A}, Exports),
                Kind = classify(Doc, Public, Start, Lines),
                {none, [{M, N, A, Spec, Kind, L} | Acc]};
            (_, State) ->
                State
        end,
        {none, []},
        Forms
    ),
    lists:reverse(Rows).

classify({L, false}, _, Start, Lines) ->
    case comment(L, Lines) orelse comment(Start, Lines) of
        true -> hidden;
        false -> unexplained
    end;
classify({_, Text}, _, _, _) when is_list(Text); is_binary(Text) ->
    case meaningful(Text) of
        true -> doc;
        false -> missing
    end;
classify(_, false, Start, Lines) ->
    case comment(Start, Lines) of
        true -> comment;
        false -> missing
    end;
classify(_, true, _, _) ->
    missing.

comment(L, Lines) ->
    case L > 1 andalso string:trim(element(L - 1, Lines), leading) of
        <<"%", Text/binary>> -> meaningful(Text);
        _ -> false
    end.

invalid_roots(Roots) ->
    [Root || Root <- Roots, not filelib:is_dir(Root)].

%% Reject bare placeholders and separators, not prose mentioning a follow-up.
meaningful(Text) ->
    Words = re:split(Text, "[^\\p{L}\\p{N}]+", [unicode, trim, {return, binary}]),
    case [string:lowercase(W) || W <- Words, W =/= <<>>] of
        [] -> false;
        [<<"todo">>] -> false;
        [<<"fixme">>] -> false;
        [<<"fix">>, <<"later">>] -> false;
        _ -> true
    end.

self_test() ->
    lists:foreach(
        fun(Text) ->
            missing = classify({1, Text}, true, 2, {}),
            missing = classify(none, false, 2, {<<"%% ", Text/binary>>})
        end,
        [<<>>, <<"  ">>, <<"TODO.">>, <<"FIXME">>, <<"Fix later!">>, <<"---">>, <<"%% ===">>]
    ),
    doc = classify({1, "Return the key. TODO: document aliases."}, true, 2, {}),
    Lines = {<<"%% Keep the prefix. FIXME: explain encoding.">>},
    comment = classify(none, false, 2, Lines),
    missing = classify(none, true, 2, Lines),
    hidden = classify({2, false}, true, 2, Lines),
    unexplained = classify({2, false}, true, 2, {<<"%% TODO">>}),
    File = escript:script_name(),
    [File] = invalid_roots([filename:dirname(File), File]),
    io:format("Documentation checker controls passed.~n").
