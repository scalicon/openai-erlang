%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_python_surface).

-moduledoc "Structural Python declaration reader for inventory tooling, not a Python interpreter.".

-export([parse/1, split/2, text/1]).

-doc "Reads balanced logical statements and indentation blocks; strings/comments are opaque. Throws a located diagnostic on unsupported lexical input.".
-spec parse(binary()) -> [map()].

%% Pure external-reference lexer state. Locations preserve original line/column
%% errors; reversed buffers are accumulators, not positional argument containers.
-type surface_token() :: {binary() | newline, pos_integer(), non_neg_integer()}.
-type scan_position() :: #{
    line := pos_integer(), column := non_neg_integer(), delimiter_stack := [char()]
}.
-type quote_state() :: #{
    quote_char := char(),
    triple_quoted := boolean(),
    line := pos_integer(),
    column := non_neg_integer(),
    reversed_text := [char()]
}.
-type split_state() :: #{
    delimiter_depth := integer(), current_reversed := [binary()], groups_reversed := [[binary()]]
}.

parse(Source) ->
    Chars = unicode:characters_to_list(binary:replace(Source, <<"\r\n">>, <<"\n">>, [global])),
    Tokens = scan(Chars, #{line => 1, column => 0, delimiter_stack => []}, []),
    Statements = statements(Tokens, [], []),
    {Nodes, []} = block(Statements, 0),
    decorate(Nodes, []).

-spec scan([char()], scan_position(), [surface_token()]) -> [surface_token()].
scan([], #{line := L, column := _, delimiter_stack := []}, Acc) ->
    lists:reverse([{newline, L, 0} | Acc]);
scan([], #{line := L, column := _, delimiter_stack := Stack}, _) ->
    fail(L, {unclosed_delimiters, Stack});
scan([$\n | Rest], #{line := L, column := _, delimiter_stack := Stack}, Acc) ->
    Next =
        case Stack of
            [] -> [{newline, L, 0} | Acc];
            _ -> Acc
        end,
    scan(Rest, #{line => L + 1, column => 0, delimiter_stack => Stack}, Next);
scan([$\s | Rest], #{line := L, column := C, delimiter_stack := Stack}, Acc) ->
    scan(Rest, #{line => L, column => C + 1, delimiter_stack => Stack}, Acc);
scan([$\t | _], #{line := L, column := _, delimiter_stack := _}, _) ->
    fail(L, tab_not_supported);
scan([$# | Rest], #{line := L, column := C, delimiter_stack := Stack}, Acc) ->
    scan(drop_comment(Rest), #{line => L, column => C, delimiter_stack => Stack}, Acc);
scan([$\\, $\n | Rest], #{line := L, column := _, delimiter_stack := Stack}, Acc) ->
    scan(Rest, #{line => L + 1, column => 0, delimiter_stack => Stack}, Acc);
scan([Q | _] = Input, #{line := L, column := C, delimiter_stack := Stack}, Acc) when
    Q =:= $'; Q =:= $"
->
    {Value, Rest, EndL, EndC} = string_token(Input, L, C),
    scan(Rest, #{line => EndL, column => EndC, delimiter_stack => Stack}, [{Value, L, C} | Acc]);
scan([H | _] = Input, #{line := L, column := C, delimiter_stack := Stack}, Acc) when
    H >= $a, H =< $z; H >= $A, H =< $Z; H =:= $_; H >= $0, H =< $9
->
    {Word, Rest} = lists:splitwith(fun word_char/1, Input),
    scan(Rest, #{line => L, column => C + length(Word), delimiter_stack => Stack}, [
        {list_to_binary(Word), L, C} | Acc
    ]);
scan([$-, $> | Rest], #{line := L, column := C, delimiter_stack := Stack}, Acc) ->
    scan(Rest, #{line => L, column => C + 2, delimiter_stack => Stack}, [{<<"->">>, L, C} | Acc]);
scan([H | Rest], #{line := L, column := C, delimiter_stack := Stack}, Acc) when
    H =:= $(; H =:= $[; H =:= ${
->
    scan(Rest, #{line => L, column => C + 1, delimiter_stack => [H | Stack]}, [{<<H>>, L, C} | Acc]);
scan([H | Rest], #{line := L, column := C, delimiter_stack := [Open | Stack]}, Acc) when
    H =:= $); H =:= $]; H =:= $}
->
    case {Open, H} of
        {$(, $)} -> ok;
        {$[, $]} -> ok;
        {${, $}} -> ok;
        _ -> fail(L, mismatched_delimiter)
    end,
    scan(Rest, #{line => L, column => C + 1, delimiter_stack => Stack}, [{<<H>>, L, C} | Acc]);
scan([H | Rest], #{line := L, column := C, delimiter_stack := Stack}, Acc) ->
    case lists:member(H, ".,:;@=+-*/%&|^~<>!") of
        true ->
            scan(Rest, #{line => L, column => C + 1, delimiter_stack => Stack}, [
                {<<H>>, L, C} | Acc
            ]);
        false ->
            fail(L, {unsupported_character, H})
    end.

word_char(H) ->
    (H >= $a andalso H =< $z) orelse (H >= $A andalso H =< $Z) orelse
        (H >= $0 andalso H =< $9) orelse H =:= $_.

drop_comment([$\n | _] = Rest) ->
    Rest;
drop_comment([_ | Rest]) ->
    drop_comment(Rest);
drop_comment([]) ->
    [].

string_token([Q, Q, Q | Rest], L, C) ->
    quoted(Rest, #{
        quote_char => Q,
        triple_quoted => true,
        line => L,
        column => C + 3,
        reversed_text => [Q, Q, Q]
    });
string_token([Q | Rest], L, C) ->
    quoted(Rest, #{
        quote_char => Q, triple_quoted => false, line => L, column => C + 1, reversed_text => [Q]
    }).

-spec quoted([char()], quote_state()) -> {binary(), [char()], pos_integer(), non_neg_integer()}.
quoted([], #{quote_char := _, triple_quoted := _, line := L, column := _, reversed_text := _}) ->
    fail(L, unterminated_string);
quoted([Q, Q, Q | Rest], #{
    quote_char := Q, triple_quoted := true, line := L, column := C, reversed_text := Acc
}) ->
    {unicode:characters_to_binary(lists:reverse([Q, Q, Q | Acc])), Rest, L, C + 3};
quoted([Q | Rest], #{
    quote_char := Q, triple_quoted := false, line := L, column := C, reversed_text := Acc
}) ->
    {unicode:characters_to_binary(lists:reverse([Q | Acc])), Rest, L, C + 1};
quoted([$\\, H | Rest], #{
    quote_char := Q, triple_quoted := Triple, line := L, column := C, reversed_text := Acc
}) ->
    {NL, NC} = advance(H, L, C + 1),
    quoted(Rest, #{
        quote_char => Q,
        triple_quoted => Triple,
        line => NL,
        column => NC,
        reversed_text => [H, $\\ | Acc]
    });
quoted([$\n | _], #{
    quote_char := _, triple_quoted := false, line := L, column := _, reversed_text := _
}) ->
    fail(L, newline_in_short_string);
quoted([H | Rest], #{
    quote_char := Q, triple_quoted := Triple, line := L, column := C, reversed_text := Acc
}) ->
    {NL, NC} = advance(H, L, C),
    quoted(Rest, #{
        quote_char => Q,
        triple_quoted => Triple,
        line => NL,
        column => NC,
        reversed_text => [H | Acc]
    }).

advance($\n, L, _) ->
    {L + 1, 0};
advance(_, L, C) ->
    {L, C + 1}.

statements([], [], Acc) ->
    lists:reverse(Acc);
statements([{newline, _, _} | Rest], [], Acc) ->
    statements(Rest, [], Acc);
statements([{newline, _, _} | Rest], Current, Acc) ->
    [{_, L, C} | _] = Ordered = lists:reverse(Current),
    S = #{line => L, indent => C, tokens => [T || {T, _, _} <- Ordered]},
    statements(Rest, [], [S | Acc]);
statements([T | Rest], Current, Acc) ->
    statements(Rest, [T | Current], Acc).

block([], _) ->
    {[], []};
block([#{indent := I} | _] = Rest, Level) when I < Level ->
    {[], Rest};
block([#{indent := I, line := L} | _], Level) when I > Level ->
    fail(L, unexpected_indent);
block([S | Rest], Level) ->
    {Children, Tail} =
        case Rest of
            [#{indent := I} | _] when I > Level ->
                case lists:last(maps:get(tokens, S)) of
                    <<":">> -> block(Rest, I);
                    _ -> fail(maps:get(line, S), unexpected_block)
                end;
            _ ->
                {[], Rest}
        end,
    {Others, End} = block(Tail, Level),
    {[classify(S#{children => Children}) | Others], End}.

classify(#{tokens := [<<"async">>, <<"def">>, Name | Rest]} = S) ->
    Sig = header(Rest, maps:get(line, S)),
    S#{kind => function, name => Name, signature => Sig, async => true};
classify(#{tokens := [<<"def">>, Name | Rest]} = S) ->
    Sig = header(Rest, maps:get(line, S)),
    S#{kind => function, name => Name, signature => Sig, async => false};
classify(#{tokens := [<<"class">>, Name | Rest]} = S) ->
    Sig = header(Rest, maps:get(line, S)),
    S#{kind => class, name => Name, signature => Sig};
classify(S) ->
    S#{kind => statement}.

header(Tokens, Line) ->
    case split(Tokens, <<":">>) of
        [Head, []] -> Head ++ [<<":">>];
        [Head, [<<".">>, <<".">>, <<".">>]] -> Head ++ [<<":">>];
        [Head, [<<"pass">>]] -> Head ++ [<<":">>];
        _ -> fail(Line, unsupported_inline_declaration_suite)
    end.

decorate([], []) ->
    [];
decorate([], _) ->
    fail(0, dangling_decorator);
decorate([#{tokens := [<<"@">> | Ts]} | Rest], Acc) ->
    decorate(Rest, [Ts | Acc]);
decorate([S | Rest], Acc) ->
    [
        S#{decorators => lists:reverse(Acc), children => decorate(maps:get(children, S), [])}
        | decorate(Rest, [])
    ].

-doc "Splits tokens at a delimiter only outside nested brackets.".
-spec split([binary()], binary()) -> [[binary()]].
split(Tokens, Delim) ->
    split(Tokens, Delim, #{delimiter_depth => 0, current_reversed => [], groups_reversed => []}).

-spec split([binary()], binary(), split_state()) -> [[binary()]].
split([], _, #{delimiter_depth := _, current_reversed := Cur, groups_reversed := Acc}) ->
    lists:reverse([lists:reverse(Cur) | Acc]);
split([Delim | Rest], Delim, #{
    delimiter_depth := 0, current_reversed := Cur, groups_reversed := Acc
}) ->
    split(Rest, Delim, #{
        delimiter_depth => 0, current_reversed => [], groups_reversed => [lists:reverse(Cur) | Acc]
    });
split([T | Rest], Delim, #{
    delimiter_depth := Depth, current_reversed := Cur, groups_reversed := Acc
}) ->
    D =
        case T of
            <<"(">> -> 1;
            <<"[">> -> 1;
            <<"{">> -> 1;
            <<")">> -> -1;
            <<"]">> -> -1;
            <<"}">> -> -1;
            _ -> 0
        end,
    split(Rest, Delim, #{
        delimiter_depth => Depth + D, current_reversed => [T | Cur], groups_reversed => Acc
    }).

-doc "Canonical, lossless token spelling with normalized whitespace.".
-spec text([binary()]) -> binary().
text(Tokens) ->
    iolist_to_binary(lists:join(<<" ">>, Tokens)).

fail(Line, Reason) ->
    throw({python_surface, Line, Reason}).
