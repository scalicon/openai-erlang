%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_reference).

-moduledoc "Offline reference manifest, structural inventory diff and read-only mapping audit.".

-export([main/1, manifest/4, diff/2, mappings/2]).

-doc "CLI extensions of generate_api_inventory.escript; all outputs require a new _checkout directory.".
-spec main([string()]) -> ok | {error, term()}.
main(Args) ->
    try
        run(Args)
    catch
        throw:Reason -> {error, Reason};
        error:Reason -> {error, {invalid_input, Reason}}
    end.

run([
    "--manifest",
    "--reference",
    Root,
    "--version",
    Version,
    "--commit",
    Commit,
    "--source-url",
    Url,
    "--output",
    Out
]) ->
    {ok, C} = openai_inventory:catalog(Root),
    case maps:get(missing_from_source, C) of
        [] -> ok;
        Missing -> throw({api_md_mismatch, Missing})
    end,
    M = manifest(C, list_to_binary(Version), list_to_binary(Commit), list_to_binary(Url)),
    write(Out, [{"inventory.json", C}, {"reference.json", M}]);
run(["--diff", Before, After, "--output", Out]) ->
    write(Out, [{"diff.json", diff(read(Before), read(After))}]);
run(["--check-mappings", Inventory, Mappings, "--output", Out]) ->
    write(Out, [{"mappings-report.json", mappings(read(Inventory), read(Mappings))}]);
run(["--init-mappings", "--output", Out]) ->
    write(Out, [{"mappings.json", #{format_version => 1, entries => []}}]);
run(_) ->
    throw(
        {usage,
            <<"--manifest --reference ROOT --version VERSION --commit SHA --source-url URL --output NEW_DIR; --diff BEFORE.json AFTER.json --output NEW_DIR; --check-mappings INVENTORY.json MAPPINGS.json --output NEW_DIR; --init-mappings --output NEW_DIR">>}
    ).

read(File) ->
    case file:read_file(File) of
        {ok, Bytes} ->
            try
                json:decode(Bytes)
            catch
                error:_ -> throw({invalid_json, File})
            end;
        {error, Reason} ->
            throw({input_error, File, Reason})
    end.

write(Out, Files) ->
    openai_inventory:write_outputs(
        Out,
        [{Name, openai_inventory:encode(Value)} || {Name, Value} <- Files]
    ).

%% Use the same binary keys for in-memory catalogs and decoded JSON inputs.
json_value(Value) ->
    json:decode(iolist_to_binary(openai_inventory:encode(Value))).

-doc "Record declared identity separately from hashes of bytes read by catalog/1. Does not authenticate Git identity.".
-spec manifest(map(), binary(), binary(), binary()) -> map().
manifest(Catalog, Version, Commit, Url) ->
    C = inventory(Catalog),
    require(is_binary(Version) andalso byte_size(Version) > 0, invalid_reference_version),
    require(
        is_binary(Commit) andalso re:run(Commit, <<"^[0-9a-f]{40}$">>) =/= nomatch,
        invalid_commit_sha
    ),
    require(is_binary(Url) andalso byte_size(Url) > 0, invalid_source_url),
    Hashes = [
        #{file => maps:get(<<"file">>, M), sha256 => maps:get(<<"sha256">>, M)}
     || M <- maps:get(<<"modules">>, C)
    ],
    Files = lists:sort([
        #{file => <<"api.md">>, sha256 => maps:get(<<"api_md_sha256">>, C)} | Hashes
    ]),
    lists:foreach(
        fun(#{file := File, sha256 := Hash}) ->
            require(
                is_binary(File) andalso filename:pathtype(File) =:= relative andalso
                    not lists:member(<<"..">>, filename:split(File)),
                invalid_source_path
            ),
            require(
                is_binary(Hash) andalso re:run(Hash, <<"^[0-9a-f]{64}$">>) =/= nomatch,
                invalid_source_hash
            )
        end,
        Files
    ),
    unique([maps:get(file, F) || F <- Files], source_file),
    #{
        format_version => 1,
        reference_version => Version,
        commit_sha => Commit,
        source_url => Url,
        commit_verification => unverified,
        hash_scope => <<"src/openai/**/*.py and api.md; excludes other repository files">>,
        source_files => Files,
        source_sha256 => hash(openai_inventory:encode(Files)),
        inventory_sha256 => hash(openai_inventory:encode(C)),
        limitations => [
            <<"Version, commit and URL are supplied claims; hashes identify locally analyzed bytes, not authenticated Git objects">>
        ]
    }.

hash(Bytes) ->
    binary:encode_hex(crypto:hash(sha256, Bytes), lowercase).

-doc "Compare extracted contracts and declarations, ignoring source locations; never infer renames or behavior.".
-spec diff(map(), map()) -> map().
diff(Before, After) ->
    B = inventory(Before),
    A = inventory(After),
    #{
        format_version => 1,
        resources => changes(
            resource_index(B, <<"resources">>), resource_index(A, <<"resources">>)
        ),
        async_resources => changes(
            resource_index(B, <<"async_resources">>), resource_index(A, <<"async_resources">>)
        ),
        modules => changes(
            index(maps:get(<<"modules">>, B), <<"module">>),
            index(maps:get(<<"modules">>, A), <<"module">>)
        ),
        classes => changes(
            index(maps:get(<<"classes">>, B), <<"symbol">>),
            index(maps:get(<<"classes">>, A), <<"symbol">>)
        ),
        diagnostics => diagnostic_changes(B, A),
        limitations => [
            <<"Only declarations extracted by inventory format 1 are compared; unresolved diagnostics remain unresolved">>,
            <<"Dynamic exports, Python execution and behavioral changes are unsupported; rename appears as removed/added">>
        ]
    }.

resource_index(C, Key) ->
    index(maps:get(Key, C), <<"path">>).

diagnostic_changes(B, A) ->
    Old = lists:usort(semantic(maps:get(<<"diagnostics">>, B))),
    New = lists:usort(semantic(maps:get(<<"diagnostics">>, A))),
    #{added => New -- Old, removed => Old -- New}.

index(Rows, Key) ->
    Ids = [maps:get(Key, R) || R <- Rows],
    require(lists:all(fun is_binary/1, Ids), {invalid_identifiers, Key}),
    unique(Ids, Key),
    maps:from_list([{maps:get(Key, R), semantic(R)} || R <- Rows]).

changes(B, A) ->
    Added = lists:sort(maps:keys(A) -- maps:keys(B)),
    Removed = lists:sort(maps:keys(B) -- maps:keys(A)),
    Changed = [
        #{id => K, before => maps:get(K, B), 'after' => maps:get(K, A)}
     || K <- lists:sort(maps:keys(B)), maps:is_key(K, A), maps:get(K, B) =/= maps:get(K, A)
    ],
    #{added => Added, removed => Removed, changed => Changed}.

%% Declaration identity groups are unordered; variants within a group, token
%% sequences, parameters, defaults, decorators and base precedence stay ordered.
semantic(M) when is_map(M) ->
    maps:from_list([
        {K,
            case K of
                <<"members">> -> declarations(V);
                <<"declarations">> -> declarations(V);
                <<"imports">> -> V;
                <<"contract">> -> V;
                _ -> semantic(V)
            end}
     || {K, V} <- maps:to_list(maps:without([<<"line">>, <<"file">>, <<"sha256">>], M))
    ]);
semantic(L) when is_list(L) ->
    [semantic(V) || V <- L];
semantic(V) ->
    V.

declarations(Rows) ->
    %% Stable keys retain order of repeated names (overloads/assignments).
    [
        V
     || {_, V} <- lists:keysort(
            1,
            [{{maps:get(<<"name">>, R), maps:get(<<"kind">>, R)}, semantic(R)} || R <- Rows]
        )
    ].

-doc "Audit manual mappings without changing or inventing entries. Null manual fields remain unassigned.".
-spec mappings(map(), map()) -> map().
mappings(Catalog, Manual) ->
    C = inventory(Catalog),
    M = json_value(Manual),
    version(M),
    Entries = maps:get(<<"entries">>, M, invalid),
    require(is_list(Entries), invalid_mapping_entries),
    lists:foreach(fun mapping_entry/1, Entries),
    Ids = [maps:get(<<"python">>, E) || E <- Entries],
    unique(Ids, mapping),
    Paths = maps:keys(resource_index(C, <<"resources">>)),
    #{
        format_version => 1,
        missing_mappings => lists:sort(Paths -- Ids),
        stale_mappings => lists:sort(Ids -- Paths)
    }.

mapping_entry(E) when is_map(E) ->
    require(is_binary(maps:get(<<"python">>, E, null)), invalid_mapping_path),
    lists:foreach(
        fun(K) ->
            require(maps:is_key(K, E), {missing_mapping_field, K})
        end,
        [<<"erlang">>, <<"phase">>, <<"status">>, <<"tests">>, <<"differences">>]
    ),
    lists:foreach(
        fun(K) ->
            V = maps:get(K, E),
            require(V =:= null orelse is_binary(V), {invalid_mapping_field, K})
        end,
        [<<"phase">>, <<"status">>]
    ),
    lists:foreach(
        fun(K) ->
            V = maps:get(K, E),
            require(
                V =:= null orelse (is_list(V) andalso lists:all(fun is_binary/1, V)),
                {invalid_mapping_field, K}
            )
        end,
        [<<"tests">>, <<"differences">>]
    ),
    case maps:get(<<"erlang">>, E) of
        null ->
            ok;
        #{<<"module">> := Mod, <<"function">> := Fun, <<"arity">> := Arity} ->
            require(
                is_binary(Mod) andalso is_binary(Fun) andalso
                    (Arity =:= null orelse (is_integer(Arity) andalso Arity >= 0)),
                invalid_erlang_mapping
            );
        _ ->
            throw(invalid_erlang_mapping)
    end;
mapping_entry(_) ->
    throw(invalid_mapping_entry).

inventory(Value) ->
    C = json_value(Value),
    version(C),
    lists:foreach(
        fun(K) ->
            require(is_list(maps:get(K, C, invalid)), {invalid_inventory_field, K})
        end,
        [<<"resources">>, <<"async_resources">>, <<"modules">>, <<"classes">>, <<"diagnostics">>]
    ),
    %% Validate identities even when the caller only needs the manifest/mappings.
    resource_index(C, <<"resources">>),
    resource_index(C, <<"async_resources">>),
    index(maps:get(<<"modules">>, C), <<"module">>),
    index(maps:get(<<"classes">>, C), <<"symbol">>),
    C.

version(#{<<"format_version">> := 1}) ->
    ok;
version(_) ->
    throw(unsupported_format_version).

unique(Ids, Kind) ->
    require(length(Ids) =:= length(lists:usort(Ids)), {duplicate_identifiers, Kind}).

require(true, _) ->
    ok;
require(false, Reason) ->
    throw(Reason).
