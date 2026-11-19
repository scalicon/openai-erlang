%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_inventory).

-moduledoc "Offline source-derived Python SDK inventory. Never imports or executes Python.".

-export([main/1, catalog/1, api_paths/1, encode/1, write_outputs/2]).

-doc "CLI: --reference SOURCE_ROOT --output NEW_DIRECTORY. Existing output is refused.".
-spec main([string()]) -> ok | {error, term()}.
main(["--reference", Root, "--output", Out]) ->
    try
        {ok, Catalog} = catalog(Root),
        Rows = maps:get(resources, Catalog),
        Md = [
            "# Source-derived resource inventory\n\n",
            "Generated offline; this is not implemented Erlang API coverage.\n\n",
            "| Path | Python definition | In api.md |\n|---|---|---|\n",
            [
                [
                    "| `",
                    maps:get(path, R),
                    "` | `",
                    maps:get(symbol, R),
                    "` | ",
                    atom_to_binary(maps:get(documented, R)),
                    " |\n"
                ]
             || R <- Rows
            ]
        ],
        ok = write_outputs(Out, [{"inventory.json", encode(Catalog)}, {"inventory.md", Md}]),
        io:format(
            "Generated ~p resource paths, ~p classes; api.md missing: ~p~n",
            [
                length(Rows),
                length(maps:get(classes, Catalog)),
                maps:get(missing_from_source, Catalog)
            ]
        ),
        io:format(
            "Diagnostics: ~p (see inventory.json); source-only paths: ~p~n",
            [
                length(maps:get(diagnostics, Catalog)),
                length(maps:get(additional_source_paths, Catalog))
            ]
        ),
        case maps:get(missing_from_source, Catalog) of
            [] -> ok;
            Missing -> {error, {api_md_mismatch, Missing}}
        end
    catch
        throw:Reason -> {error, Reason};
        error:Reason:Stack -> {error, {Reason, lists:sublist(Stack, 3)}}
    end;
main(_) ->
    {error,
        "usage: escript tools/generate_api_inventory.escript --reference SOURCE_ROOT --output NEW_DIRECTORY"}.

-doc "Builds a deterministic catalog of declarations, imports, inheritance and reachable resources; does not write files.".
-spec catalog(file:filename_all()) -> {ok, map()}.
catalog(Root) ->
    Src = filename:join([Root, "src", "openai"]),
    Files = lists:sort(
        filelib:fold_files(
            Src,
            "\\.py$",
            true,
            fun(F, A) ->
                [F | A]
            end,
            []
        )
    ),
    case Files of
        [] -> throw({no_python_sources, Src});
        _ -> ok
    end,
    Modules = maps:from_list([read_module(F, Root) || F <- Files]),
    Classes = maps:fold(
        fun(Mod, M, Acc) ->
            lists:foldl(
                fun(C, A) ->
                    Symbol = maps:get(symbol, C),
                    case maps:find(Symbol, A) of
                        {ok, Previous} ->
                            A#{
                                Symbol => C#{
                                    conditional_alternatives =>
                                        [maps:without([node], Previous)]
                                }
                            };
                        error ->
                            A#{Symbol => C}
                    end
                end,
                Acc,
                classes(maps:get(nodes, M), Mod, <<>>, maps:get(file, M))
            )
        end,
        #{},
        Modules
    ),
    Db = #{modules => Modules, classes => Classes},
    Sync = walk(<<"openai._client.OpenAI">>, <<>>, Db, []),
    Async = walk(<<"openai._client.AsyncOpenAI">>, <<>>, Db, []),
    SyncPaths = lists:usort([maps:get(path, R) || R <- Sync]),
    AsyncPaths = lists:usort([maps:get(path, R) || R <- Async]),
    case SyncPaths =:= AsyncPaths of
        true ->
            ok;
        false ->
            throw({sync_async_resource_mismatch, SyncPaths -- AsyncPaths, AsyncPaths -- SyncPaths})
    end,
    {ok, Api} = file:read_file(filename:join(Root, "api.md")),
    Documented = api_paths(Api),
    Rows = [R#{documented => lists:member(maps:get(path, R), Documented)} || R <- Sync],
    ModuleData = [maps:without([nodes], M) || {_, M} <- lists:sort(maps:to_list(Modules))],
    ClassData = [
        maps:without([node], C#{
            resolved_bases =>
                [resolve(base_name(B), maps:get(module, C), Db, []) || B <- maps:get(bases, C)]
        })
     || {_, C} <- lists:sort(maps:to_list(Classes))
    ],
    Diagnostics =
        lists:flatmap(
            fun({_, M}) ->
                diagnostics(M)
            end,
            lists:sort(maps:to_list(Modules))
        ) ++
            [
                #{
                    kind => conditional_class_variants,
                    symbol => maps:get(symbol, C),
                    file => maps:get(file, C),
                    line => maps:get(line, C)
                }
             || C <- ClassData, maps:is_key(conditional_alternatives, C)
            ],
    {ok, #{
        format_version => 1,
        modules => ModuleData,
        classes => ClassData,
        resources => Rows,
        async_resources => Async,
        api_md_paths => Documented,
        missing_from_source => Documented -- SyncPaths,
        additional_source_paths => SyncPaths -- Documented,
        diagnostics => Diagnostics,
        api_md_sha256 => hex(crypto:hash(sha256, Api)),
        limitations => [
            <<"Declaration analysis, not Python execution or behavioral parity">>,
            <<"Function bodies are opaque except structural declarations and wrapper assignments">>,
            <<"Source hashes do not independently authenticate a reference commit">>
        ]
    }}.

read_module(File, Root) ->
    Rel = string:prefix(File, filename:join(Root, "src") ++ "/"),
    Parts0 = filename:split(filename:rootname(Rel)),
    Parts =
        case lists:last(Parts0) of
            "__init__" -> lists:droplast(Parts0);
            _ -> Parts0
        end,
    Mod = join([list_to_binary(P) || P <- Parts]),
    {ok, Bytes} = file:read_file(File),
    Nodes =
        try
            openai_python_surface:parse(Bytes)
        catch
            throw:R -> throw({File, R})
        end,
    IsPackage = filename:basename(File) =:= "__init__.py",
    Imports = imports(Nodes, Mod, IsPackage),
    Exports = [
        maps:get(tokens, N)
     || N <- non_function_nodes(Nodes),
        starts(maps:get(tokens, N), [<<"__all__">>])
    ],
    {Mod, #{
        module => Mod,
        file => list_to_binary(filename:join("src", Rel)),
        sha256 => hex(crypto:hash(sha256, Bytes)),
        imports => Imports,
        exports => Exports,
        declarations => members(Nodes),
        nodes => Nodes
    }}.

imports(Nodes, Mod, Package) ->
    lists:foldl(
        fun(N, Acc) ->
            case maps:get(tokens, N) of
                [<<"from">> | Ts] ->
                    {Origin, [<<"import">> | Names0]} = lists:splitwith(
                        fun(T) ->
                            T =/= <<"import">>
                        end,
                        Ts
                    ),
                    Names = unwrap(Names0),
                    Base = absolute(Origin, Mod, Package),
                    lists:foldl(
                        fun(Group, A) ->
                            case Group of
                                [] -> A;
                                [<<"*">>] -> A#{<<"*">> => Base};
                                [Name] -> A#{Name => dot(Base, Name)};
                                [Name, <<"as">>, Alias] -> A#{Alias => dot(Base, Name)};
                                _ -> throw({unsupported_import, Mod, Group})
                            end
                        end,
                        Acc,
                        openai_python_surface:split(Names, <<",">>)
                    );
                [<<"import">> | Ts] ->
                    lists:foldl(
                        fun(Group, A) ->
                            case openai_python_surface:split(Group, <<"as">>) of
                                [Target] ->
                                    [Name | _] = Target,
                                    A#{Name => Name};
                                [Target, [Alias]] ->
                                    A#{Alias => compact(Target)}
                            end
                        end,
                        Acc,
                        openai_python_surface:split(Ts, <<",">>)
                    );
                _ ->
                    case maps:get(kind, N) of
                        statement -> maps:merge(Acc, imports(maps:get(children, N), Mod, Package));
                        _ -> Acc
                    end
            end
        end,
        #{},
        Nodes
    ).

absolute([<<".">> | _] = Ts, Mod, Package) ->
    {Dots, Tail} = lists:splitwith(
        fun(T) ->
            T =:= <<".">>
        end,
        Ts
    ),
    Components = binary:split(Mod, <<".">>, [global]),
    Base =
        case Package of
            true -> Components;
            false -> lists:droplast(Components)
        end,
    Keep = length(Base) - length(Dots) + 1,
    case Keep >= 1 of
        true -> ok;
        false -> throw({invalid_relative_import, Mod, Ts})
    end,
    join(
        lists:sublist(Base, Keep) ++
            case Tail of
                [] -> [];
                _ -> [compact(Tail)]
            end
    );
absolute(Ts, _, _) ->
    compact(Ts).

classes(Nodes, Mod, Parent, File) ->
    lists:flatmap(
        fun(N) ->
            case maps:get(kind, N) of
                class ->
                    Name = dot(Parent, maps:get(name, N)),
                    Members = [
                        M#{origin_module => Mod, owner => dot(Mod, Name), file => File}
                     || M <- members(maps:get(children, N))
                    ],
                    [
                        #{
                            symbol => dot(Mod, Name),
                            module => Mod,
                            name => Name,
                            file => File,
                            line => maps:get(line, N),
                            bases => bases(maps:get(signature, N)),
                            members => Members,
                            node => N
                        }
                        | classes(maps:get(children, N), Mod, Name, File)
                    ];
                statement ->
                    classes(maps:get(children, N), Mod, Parent, File);
                _ ->
                    []
            end
        end,
        Nodes
    ).

bases([<<"(">> | Rest]) ->
    [
        B
     || B <- openai_python_surface:split(lists:sublist(Rest, length(Rest) - 2), <<",">>), B =/= []
    ];
bases([<<":">>]) ->
    [];
bases(Ts) ->
    throw({unsupported_class_header, Ts}).

members(Nodes) ->
    lists:flatmap(
        fun(N) ->
            case maps:get(kind, N) of
                function ->
                    [
                        #{
                            name => maps:get(name, N),
                            kind => function,
                            line => maps:get(line, N),
                            signature => maps:get(signature, N),
                            contract => contract(maps:get(signature, N)),
                            decorators => maps:get(decorators, N),
                            async => maps:get(async, N),
                            assignments => assignments(maps:get(children, N))
                        }
                    ];
                class ->
                    [];
                statement ->
                    case maps:get(children, N) of
                        [] ->
                            case assignment(N) of
                                none ->
                                    case field(N) of
                                        none -> [];
                                        F -> [F]
                                    end;
                                A ->
                                    [A]
                            end;
                        Children ->
                            members(Children)
                    end
            end
        end,
        Nodes
    ).

assignments(Nodes) ->
    lists:flatmap(
        fun(N) ->
            Own =
                case assignment(N) of
                    none -> [];
                    A -> [A]
                end,
            Own ++ assignments(maps:get(children, N))
        end,
        Nodes
    ).

assignment(#{tokens := Tokens, line := L}) ->
    case openai_python_surface:split(Tokens, <<"=">>) of
        [Left, Right] -> #{kind => assignment, name => compact(Left), value => Right, line => L};
        [_] -> none;
        _ -> none
    end.

walk(Symbol, Path, Db, Seen) ->
    case lists:member(Symbol, Seen) of
        true -> throw({resource_cycle, Symbol, Path});
        false -> ok
    end,
    C = maps:get(Symbol, maps:get(classes, Db)),
    static_resource_class(C),
    Mod = maps:get(module, C),
    Members = effective(Symbol, Db, []),
    case Path of
        <<>> -> reject_root_resource_attributes(Symbol, Members, Db);
        _ -> ok
    end,
    Groups = lists:foldl(
        fun(M, A) ->
            Name = maps:get(name, M),
            maps:update_with(
                Name,
                fun(V) ->
                    V ++ [M]
                end,
                [M],
                A
            )
        end,
        #{},
        Members
    ),
    lists:flatmap(
        fun({Name, Variants}) ->
            case
                public(Name) andalso Name =/= <<"with_raw_response">> andalso
                    Name =/= <<"with_streaming_response">>
            of
                false ->
                    [];
                true ->
                    Funs = [F || #{kind := function} = F <- Variants],
                    case Funs of
                        [] when Path =:= <<>> -> [];
                        [] ->
                            alias_resource(Variants, Mod, Path, Db);
                        _ ->
                            Last = lists:last(Funs),
                            IsProperty = lists:any(
                                fun(D) ->
                                    lists:member(<<"cached_property">>, D) orelse
                                        lists:member(<<"property">>, D)
                                end,
                                maps:get(decorators, Last)
                            ),
                            case IsProperty of
                                true ->
                                    Target = return_type(maps:get(signature, Last)),
                                    Resolved = resolve(
                                        Target, maps:get(origin_module, Last), Db, []
                                    ),
                                    case Resolved of
                                        <<"openai.resources.", _/binary>> ->
                                            walk(Resolved, dot(Path, Name), Db, [Symbol | Seen]);
                                        _ when Path =:= <<>> -> [];
                                        _ ->
                                            throw(
                                                {unresolved_resource_property, Symbol, Name, Target,
                                                    Resolved}
                                            )
                                    end;
                                false when Path =:= <<>> -> [];
                                false ->
                                    [
                                        #{
                                            path => dot(Path, Name),
                                            symbol => dot(maps:get(owner, Last), Name),
                                            file => maps:get(file, Last),
                                            line => maps:get(line, Last),
                                            variants => Funs
                                        }
                                    ]
                            end
                    end
            end
        end,
        lists:sort(maps:to_list(Groups))
    ).

reject_root_resource_attributes(Client, Members, Db) ->
    lists:foreach(
        fun
            (#{kind := field, annotation := Type} = M) ->
                reject_resource_attribute(Client, M, compact(Type), Db);
            (#{kind := assignment} = M) ->
                reject_resource_constructor(Client, M, Db);
            (#{kind := function, name := <<"__init__">>, assignments := Assignments} = M) ->
                lists:foreach(
                    fun(A) ->
                        case maps:get(name, A) of
                            <<"self.", Name/binary>> ->
                                reject_resource_constructor(
                                    Client,
                                    A#{
                                        name => Name,
                                        origin_module => maps:get(origin_module, M),
                                        file => maps:get(file, M)
                                    },
                                    Db
                                );
                            _ ->
                                ok
                        end
                    end,
                    Assignments
                );
            (_) ->
                ok
        end,
        Members
    ).

reject_resource_constructor(Client, M, Db) ->
    {Target, Rest} = lists:splitwith(
        fun(T) ->
            T =/= <<"(">>
        end,
        maps:get(value, M)
    ),
    case Rest of
        [] -> ok;
        _ -> reject_resource_attribute(Client, M, compact(Target), Db)
    end.

reject_resource_attribute(Client, M, Target, Db) ->
    [Name | _] = binary:split(maps:get(name, M), <<":">>),
    case public(Name) of
        false ->
            ok;
        true ->
            case resolve(Target, maps:get(origin_module, M), Db, []) of
                <<"openai.resources.", _/binary>> = Resolved ->
                    throw(
                        {unsupported_resource_attribute, #{
                            client => Client,
                            attribute => Name,
                            target => Resolved,
                            file => maps:get(file, M),
                            line => maps:get(line, M)
                        }}
                    );
                _ ->
                    ok
            end
    end.

alias_resource(Variants, Mod, Path, Db) ->
    case lists:last(Variants) of
        #{value := [Name]} = A ->
            Target = resolve(Name, maps:get(origin_module, A, Mod), Db, []),
            case find_function(Target, Db) of
                none ->
                    throw({unresolved_resource_alias, Mod, A});
                F ->
                    [
                        #{
                            path => dot(Path, maps:get(name, A)),
                            symbol => Target,
                            file => maps:get(file, A),
                            line => maps:get(line, A),
                            variants => [F]
                        }
                    ]
            end;
        A ->
            throw({unsupported_resource_assignment, Mod, A})
    end.

find_function(Symbol, Db) ->
    Parts = binary:split(Symbol, <<".">>, [global]),
    Name = lists:last(Parts),
    Mod = join(lists:droplast(Parts)),
    case maps:find(Mod, maps:get(modules, Db)) of
        {ok, M} ->
            case
                [
                    N
                 || N <- maps:get(nodes, M),
                    maps:get(kind, N) =:= function,
                    maps:get(name, N) =:= Name
                ]
            of
                [] ->
                    none;
                Fs ->
                    N = lists:last(Fs),
                    #{
                        name => Name,
                        signature => maps:get(signature, N),
                        contract => contract(maps:get(signature, N)),
                        line => maps:get(line, N)
                    }
            end;
        error ->
            none
    end.

effective(Symbol, Db, Seen) ->
    case lists:member(Symbol, Seen) of
        true -> throw({inheritance_cycle, Symbol});
        false -> ok
    end,
    C = maps:get(Symbol, maps:get(classes, Db)),
    case maps:is_key(conditional_alternatives, C) of
        true -> throw({conditional_class_unresolved, Symbol});
        false -> ok
    end,
    Own = maps:get(members, C),
    Names = [maps:get(name, M) || M <- Own],
    ResolvedBases = [resolve(base_name(B), maps:get(module, C), Db, []) || B <- maps:get(bases, C)],
    InternalBases = [B || B <- ResolvedBases, maps:is_key(B, maps:get(classes, Db))],
    case length(InternalBases) > 1 of
        true -> throw({unsupported_multiple_internal_bases, Symbol, InternalBases});
        false -> ok
    end,
    Inherited = lists:flatmap(
        fun(B) ->
            BaseName = base_name(B),
            Resolved = resolve(BaseName, maps:get(module, C), Db, []),
            case maps:is_key(Resolved, maps:get(classes, Db)) of
                true ->
                    [
                        M
                     || M <- effective(Resolved, Db, [Symbol | Seen]),
                        not lists:member(maps:get(name, M), Names)
                    ];
                false ->
                    case Resolved of
                        <<"openai.", _/binary>> ->
                            throw({unresolved_internal_base, Symbol, Resolved});
                        _ ->
                            []
                    end
            end
        end,
        maps:get(bases, C)
    ),
    Own ++ Inherited.

resolve(<<>>, _, _, _) ->
    <<>>;
resolve(Name, Mod, Db, Seen) ->
    Key = {Mod, Name},
    case lists:member(Key, Seen) of
        true -> throw({import_cycle, Key});
        false -> ok
    end,
    Classes = maps:get(classes, Db),
    Local = dot(Mod, Name),
    case maps:is_key(Name, Classes) orelse maps:is_key(Local, Classes) of
        true ->
            case maps:is_key(Name, Classes) of
                true -> Name;
                false -> Local
            end;
        false ->
            M = maps:get(Mod, maps:get(modules, Db)),
            [Head | Tail] = binary:split(Name, <<".">>, [global]),
            case maps:find(Head, maps:get(imports, M)) of
                {ok, Target} ->
                    Full = join([Target | Tail]),
                    resolve_full(Full, Db, [Key | Seen]);
                error ->
                    case find_function(Local, Db) of
                        none -> resolve_full(Name, Db, [Key | Seen]);
                        _ -> Local
                    end
            end
    end.

resolve_full(Full, Db, Seen) ->
    case maps:is_key(Full, maps:get(classes, Db)) of
        true ->
            Full;
        false ->
            Parts = binary:split(Full, <<".">>, [global]),
            case length(Parts) > 1 of
                false ->
                    Full;
                true ->
                    Mod = join(lists:droplast(Parts)),
                    case maps:is_key(Mod, maps:get(modules, Db)) of
                        true ->
                            M = maps:get(Mod, maps:get(modules, Db)),
                            Name = lists:last(Parts),
                            case maps:is_key(Name, maps:get(imports, M)) of
                                true -> resolve(Name, Mod, Db, Seen);
                                false -> Full
                            end;
                        false ->
                            Full
                    end
            end
    end.

return_type(Ts) ->
    case openai_python_surface:split(Ts, <<"->">>) of
        [_, Result] -> compact(lists:droplast(Result));
        _ -> <<>>
    end.

-doc "Extracts documented resource paths from generated api.md links; HTML syntax is distinct from source parsing.".
-spec api_paths(binary()) -> [binary()].
api_paths(Bytes) ->
    case
        re:run(Bytes, <<"client\\.([a-zA-Z0-9_.]+)\\.<a[^>]*>([a-zA-Z0-9_]+)</a>\\(">>, [
            global, {capture, [1, 2], binary}
        ])
    of
        nomatch -> throw(no_api_md_methods);
        {match, Pairs} -> lists:usort([dot(P, N) || [P, N] <- Pairs])
    end.

unwrap([<<"(">> | Rest]) ->
    lists:droplast(Rest);
unwrap(Ts) ->
    Ts.

public(<<"_", _/binary>>) ->
    false;
public(_) ->
    true.

starts(Tokens, Prefix) ->
    lists:prefix(Prefix, Tokens).

compact(Ts) ->
    iolist_to_binary(Ts).

join(Parts) ->
    iolist_to_binary(lists:join(<<".">>, Parts)).

dot(<<>>, B) ->
    B;
dot(A, B) ->
    <<A/binary, ".", B/binary>>.

hex(Bytes) ->
    binary:encode_hex(Bytes, lowercase).

%% Sort serialized keys explicitly; VM map iteration order is not a file format.
-doc "Canonical JSON object keys; list order is preserved.".
-spec encode(term()) -> iodata().
encode(Map) when is_map(Map) ->
    Pairs = lists:sort([{key(K), V} || {K, V} <- maps:to_list(Map)]),
    [${, lists:join($,, [[json:encode(K), $:, encode(V)] || {K, V} <- Pairs]), $}];
encode(List) when is_list(List) ->
    [$[, lists:join($,, [encode(V) || V <- List]), $]];
encode(Value) ->
    json:encode(Value).

-doc "Write only a new directory under local _checkout; reject traversal and symlink components.".
-spec write_outputs(file:filename(), [{string(), iodata()}]) -> ok.
write_outputs(Out, Files) ->
    Base = filename:absname("_checkout"),
    Absolute = filename:absname(Out),
    Parts = filename:split(Out),
    %% Compare components, not string prefixes such as _checkout-other.
    case
        not lists:member("..", Parts) andalso Absolute =/= Base andalso
            lists:prefix(filename:split(Base), filename:split(Absolute))
    of
        true -> ok;
        false -> throw({output_outside_checkout, Out})
    end,
    check_output_components(filename:split(Absolute), ""),
    case file:read_link_info(Absolute) of
        {error, enoent} -> ok;
        {ok, _} -> throw({output_exists, Out});
        {error, Reason} -> throw({output_error, Out, Reason})
    end,
    Bytes = [{Name, iolist_to_binary(Data)} || {Name, Data} <- Files],
    true = lists:all(
        fun({Name, _}) ->
            filename:basename(Name) =:= Name
        end,
        Bytes
    ),
    ok = filelib:ensure_dir(Absolute),
    ok = file:make_dir(Absolute),
    lists:foreach(
        fun({Name, Data}) ->
            ok = file:write_file(filename:join(Absolute, Name), Data, [exclusive])
        end,
        Bytes
    ),
    ok.

check_output_components([], _) ->
    ok;
check_output_components([Part | Rest], Parent) ->
    Path =
        case Parent of
            "" -> Part;
            _ -> filename:join(Parent, Part)
        end,
    case file:read_link(Path) of
        {ok, _} -> throw({output_symlink, Path});
        {error, einval} -> ok;
        {error, enoent} -> ok;
        {error, Reason} -> throw({output_error, Path, Reason})
    end,
    check_output_components(Rest, Path).

key(K) when is_atom(K) ->
    atom_to_binary(K);
key(K) when is_binary(K) ->
    K.

base_name(B) ->
    compact(
        lists:takewhile(
            fun(T) ->
                T =/= <<"[">>
            end,
            B
        )
    ).

field(#{tokens := [Name, <<":">> | Type], line := L}) ->
    #{kind => field, name => Name, annotation => Type, line => L};
field(_) ->
    none.

contract([<<"(">> | Rest]) ->
    {Args, Tail} = arguments(Rest, 0, []),
    Params = [parameter(P) || P <- openai_python_surface:split(Args, <<",">>), P =/= []],
    #{parameters => Params, returns => return_type([<<"(">>, <<")">> | Tail])};
contract(Other) ->
    throw({unsupported_function_header, Other}).

arguments([], _, _) ->
    throw(unclosed_function_header);
arguments([<<")">> | Rest], 0, Acc) ->
    {lists:reverse(Acc), Rest};
arguments([T | Rest], Depth, Acc) ->
    Delta =
        case T of
            <<"(">> -> 1;
            <<")">> -> -1;
            _ -> 0
        end,
    arguments(Rest, Depth + Delta, [T | Acc]).

parameter([<<"*">>]) ->
    #{kind => keyword_only_separator};
parameter([<<"/">>]) ->
    #{kind => positional_only_separator};
parameter(Tokens) ->
    Parts = openai_python_surface:split(Tokens, <<"=">>),
    {Left, Default} =
        case Parts of
            [A] -> {A, null};
            [A, B] -> {A, B};
            _ -> throw({unsupported_parameter_default, Tokens})
        end,
    {Name, Annotation} =
        case openai_python_surface:split(Left, <<":">>) of
            [N] -> {N, []};
            [N, Ty] -> {N, Ty};
            _ -> throw({unsupported_parameter_annotation, Tokens})
        end,
    Kind =
        case Name of
            [<<"*">>, <<"*">> | _] -> variadic_keyword;
            [<<"*">> | _] -> variadic_positional;
            _ -> parameter
        end,
    #{
        name => compact(Name),
        annotation => Annotation,
        default => Default,
        kind => Kind,
        required => Default =:= null andalso Kind =:= parameter
    }.

non_function_nodes(Nodes) ->
    lists:flatmap(
        fun(N) ->
            case maps:get(kind, N) of
                function -> [];
                class -> [];
                statement -> [N | non_function_nodes(maps:get(children, N))]
            end
        end,
        Nodes
    ).

diagnostics(#{nodes := Nodes, declarations := Declarations, file := File, imports := Imports}) ->
    Star =
        case maps:find(<<"*">>, Imports) of
            {ok, Origin} ->
                [
                    #{
                        file => File,
                        kind => unresolved_star_exports,
                        origin => Origin,
                        detail =>
                            <<"Wildcard export is recorded, not dynamically expanded; resource graph never resolves through it">>
                    }
                ];
            error ->
                []
        end,
    Dynamic = [
        #{
            file => File,
            line => maps:get(line, N),
            kind => conditional_declarations,
            detail => openai_python_surface:text(maps:get(tokens, N))
        }
     || N <- non_function_nodes(Nodes),
        maps:get(children, N) =/= [],
        not type_checking(maps:get(tokens, N))
    ],
    Getattr = [
        #{
            file => File,
            line => maps:get(line, N),
            kind => dynamic_module_exports,
            detail =>
                <<"__getattr__ body is not executed; static imports and __all__ expressions are preserved">>
        }
     || N <- Declarations, maps:get(kind, N) =:= function, maps:get(name, N) =:= <<"__getattr__">>
    ],
    Unknown = [
        #{
            file => File,
            line => maps:get(line, N),
            kind => uninterpreted_surface_statement,
            detail => openai_python_surface:text(maps:get(tokens, N))
        }
     || N <- surface_statements(Nodes), maps:get(children, N) =:= [], not known_statement(N)
    ],
    Star ++ Dynamic ++ Getattr ++ Unknown.

type_checking([<<"if">> | Ts]) ->
    lists:member(<<"TYPE_CHECKING">>, Ts);
type_checking(_) ->
    false.

static_resource_class(C) ->
    lists:foreach(
        fun(N) ->
            case maps:get(kind, N) of
                statement ->
                    Ts = maps:get(tokens, N),
                    case {Ts, maps:get(children, N)} of
                        {_, [_ | _]} ->
                            case type_checking(Ts) of
                                true ->
                                    ok;
                                false ->
                                    throw(
                                        {dynamic_resource_class, maps:get(symbol, C),
                                            maps:get(line, N), Ts}
                                    )
                            end;
                        {[<<"exec">> | _], _} ->
                            throw(
                                {dynamic_resource_class, maps:get(symbol, C), maps:get(line, N), Ts}
                            );
                        _ ->
                            case known_statement(N) of
                                true ->
                                    ok;
                                false ->
                                    throw(
                                        {dynamic_resource_class, maps:get(symbol, C),
                                            maps:get(line, N), Ts}
                                    )
                            end
                    end;
                _ ->
                    ok
            end
        end,
        maps:get(children, maps:get(node, C))
    ).

surface_statements(Nodes) ->
    lists:flatmap(
        fun(N) ->
            case maps:get(kind, N) of
                function -> [];
                class -> surface_statements(maps:get(children, N));
                statement -> [N | surface_statements(maps:get(children, N))]
            end
        end,
        Nodes
    ).

known_statement(#{tokens := [<<"from">> | _]}) ->
    true;
known_statement(#{tokens := [<<"import">> | _]}) ->
    true;
known_statement(#{tokens := [<<"pass">>]}) ->
    true;
known_statement(#{tokens := [<<".">>, <<".">>, <<".">>]}) ->
    true;
known_statement(#{tokens := [<<$", _/binary>>]}) ->
    true;
known_statement(#{tokens := [<<$', _/binary>>]}) ->
    true;
known_statement(N) ->
    assignment(N) =/= none orelse field(N) =/= none.
