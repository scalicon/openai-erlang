%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_memory_stores_notes).

-moduledoc "Memory notes with optimistic revision checks and cursor metadata pages. No implicit conflict resolution or merge; ordinary HTTP retry policy applies.".

-export([
    create/3, create/4,
    retrieve/2, retrieve/3,
    update/3, update/4,
    list/2, list/3, list/4,
    delete/3, delete/4
]).

-export_type([ids/0, options/0, create_params/0, update_params/0, delete_params/0, list_params/0]).

-doc "Path identifiers supplied before URL escaping.".
-type ids() :: #{store_id := binary(), note_id := binary()}.

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `content`, `path`.
""".
-type create_params() :: #{
    content => binary() | omit | undefined,
    path => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `content`, `expected_revision`.
""".
-type update_params() :: #{
    content => binary() | omit | undefined,
    expected_revision => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request fields for the delete operation, separate from transport settings. Supported keys
include `expected_revision`.
""".
-type delete_params() :: #{
    expected_revision => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`.
""".
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Create a note with required content and logical path; the SDK does not read the local
filesystem. Equivalent to `create(Client, StoreID, Params, #{})`.
""".
-spec create(openai:client(), binary(), create_params()) -> openai:result().
create(Client, StoreID, Params) ->
    create(Client, StoreID, Params, #{}).

-doc "Create a memory stores note using the supplied fields and transport overrides.".
-spec create(openai:client(), binary(), create_params(), options()) -> openai:result().
create(Client, StoreID, Params, Options) ->
    request(Client, StoreID, post, [], Params, Options, #{
        keys => [content, path],
        required => [content, path],
        schema => <<"openai.types.beta.agents.memory_stores.note_create_params:NoteCreateParams">>
    }).

-doc """
Retrieve note content by store_id and note_id. Equivalent to `retrieve(Client, IDs, #{})`.
""".
-spec retrieve(openai:client(), ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "Fetch the selected memory stores note using per-call request options.".
-spec retrieve(openai:client(), ids(), options()) -> openai:result().
retrieve(Client, #{store_id := StoreID, note_id := NoteID} = IDs, Options) when
    map_size(IDs) =:= 2
->
    request(Client, StoreID, get, [<<"/">>, #{id => NoteID}], #{}, Options, #{});
retrieve(_, _, _) ->
    invalid_ids().

-doc """
Replace note content at expected_revision; remote conflicts are returned unchanged. Equivalent
to `update(Client, IDs, Params, #{})`.
""".
-spec update(openai:client(), ids(), update_params()) -> openai:result().
update(Client, IDs, Params) ->
    update(Client, IDs, Params, #{}).

-doc "Apply the supplied changes to the selected memory stores note.".
-spec update(openai:client(), ids(), update_params(), options()) -> openai:result().
update(Client, #{store_id := StoreID, note_id := NoteID} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    request(Client, StoreID, post, [<<"/">>, #{id => NoteID}], Params, Options, #{
        keys => [content, expected_revision],
        required => [content, expected_revision],
        schema => <<"openai.types.beta.agents.memory_stores.note_update_params:NoteUpdateParams">>
    });
update(_, _, _, _) ->
    invalid_ids().

-doc """
Fetch note metadata, excluding content, as a cursor Page. Equivalent to `list(Client, StoreID,
#{})`.
""".
-spec list(openai:client(), binary()) -> openai_page:result().
list(Client, StoreID) ->
    list(Client, StoreID, #{}).

-doc "Equivalent to `list(Client, StoreID, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, StoreID, Params) ->
    list(Client, StoreID, Params, #{}).

-doc "Fetch the first page of memory stores notes without prefetching later pages.".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, StoreID, Params, Options) ->
    request(Client, StoreID, get, [], Params, Options, #{
        keys => ['after', limit],
        query_keys => ['after', limit],
        schema => <<"openai.types.beta.agents.memory_stores.note_list_params:NoteListParams">>,
        mode => beta_agents_memory_notes_list,
        page_kind => cursor
    }).

-doc """
Delete a note at expected_revision in the query, without reading or reconciling conflicts.
Equivalent to `delete(Client, IDs, Params, #{})`.
""".
-spec delete(openai:client(), ids(), delete_params()) -> openai:result().
delete(Client, IDs, Params) ->
    delete(Client, IDs, Params, #{}).

-doc "Delete the selected memory stores note and return the service result.".
-spec delete(openai:client(), ids(), delete_params(), options()) -> openai:result().
delete(Client, #{store_id := StoreID, note_id := NoteID} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    request(Client, StoreID, delete, [<<"/">>, #{id => NoteID}], Params, Options, #{
        keys => [expected_revision],
        required => [expected_revision],
        query_keys => [expected_revision],
        schema => <<"openai.types.beta.agents.memory_stores.note_delete_params:NoteDeleteParams">>,
        mode => beta_agents_memory_note_deleted
    });
delete(_, _, _, _) ->
    invalid_ids().

%% Build the memory stores notes route and dispatch with the operation’s authentication and
%% response mode.
-spec request(
    openai:client(),
    binary(),
    get | post | delete,
    [binary() | #{id := binary()}],
    create_params() | update_params() | delete_params() | list_params(),
    options(),
    #{atom() => term()}
) -> openai:result() | openai_page:result().
request(Client, StoreID, Method, Suffix, Params, Options, Descriptor) ->
    openai_request:resource_call(
        Client,
        maps:merge(
            #{
                method => Method,
                path => [<<"/agents/memory_stores/">>, #{id => StoreID}, <<"/notes">> | Suffix],
                keys => [],
                required => [],
                schema => raw,
                mode => beta_agents_memory_note,
                page_kind => none,
                beta => <<"agents=v1">>,
                security => #{bearer_auth => true},
                query_keys => [],
                encoding => json
            },
            Descriptor
        ),
        Params,
        Options
    ).

%% Reject incomplete path identifiers before starting the request.
-spec invalid_ids() -> {error, #{kind := invalid_argument, message := <<_:224>>}}.
invalid_ids() ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
