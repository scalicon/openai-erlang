%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_memory_stores).

-moduledoc "Agents memory store configuration and explicit lazy token pages; no implicit note operations.".

-export([create/2, create/3, retrieve/2, retrieve/3, update/3, update/4, list/1, list/2, list/3]).

-export_type([params/0, list_params/0, options/0]).

-doc """
Resource arguments for beta agents memory stores requests before wire encoding. Supported keys
include `metadata`, `name`.
""".
-type params() :: #{
    metadata => #{binary() => binary()} | omit | undefined,
    name => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `page`.
""".
-type list_params() :: #{
    limit => integer() | null | omit | undefined,
    page => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc """
Create a memory store; both metadata and name may be omitted. Equivalent to `create(Client,
Params, #{})`.
""".
-spec create(openai:client(), params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "Create a memory store using the supplied fields and transport overrides.".
-spec create(openai:client(), params(), options()) -> openai:result().
create(Client, Params, Options) ->
    request(Client, post, [], Params, Options, #{
        keys => [metadata, name],
        schema => <<"openai.types.beta.agents.memory_store_create_params:MemoryStoreCreateParams">>
    }).

-doc "Retrieve a memory store by store ID. Equivalent to `retrieve(Client, StoreID, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, StoreID) ->
    retrieve(Client, StoreID, #{}).

-doc "Fetch the selected memory store using per-call request options.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, StoreID, Options) ->
    request(Client, get, [<<"/">>, #{id => StoreID}], #{}, Options, #{}).

-doc """
Update supplied memory store fields; omission does not clear metadata or name. Equivalent to
`update(Client, StoreID, Params, #{})`.
""".
-spec update(openai:client(), binary(), params()) -> openai:result().
update(Client, StoreID, Params) ->
    update(Client, StoreID, Params, #{}).

-doc "Apply the supplied changes to the selected memory store.".
-spec update(openai:client(), binary(), params(), options()) -> openai:result().
update(Client, StoreID, Params, Options) ->
    request(Client, post, [<<"/">>, #{id => StoreID}], Params, Options, #{
        keys => [metadata, name],
        schema => <<"openai.types.beta.agents.memory_store_update_params:MemoryStoreUpdateParams">>
    }).

-doc """
Fetch one token page; an explicit next token with has_more=true may follow an empty page.
Equivalent to `list(Client, #{})`.
""".
-spec list(openai:client()) -> openai_page:result().
list(Client) ->
    list(Client, #{}).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "Fetch the first page of memory stores without prefetching later pages.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    request(Client, get, [], Params, Options, #{
        keys => [limit, page],
        query_keys => [limit, page],
        schema => <<"openai.types.beta.agents.memory_store_list_params:MemoryStoreListParams">>,
        mode => beta_agents_memory_stores_list,
        page_kind => token
    }).

%% Build the memory stores route and dispatch with the operation’s authentication and response
%% mode.
-spec request(
    openai:client(),
    get | post | delete,
    [binary() | #{id := binary()}],
    params() | list_params(),
    options(),
    #{atom() => term()}
) -> openai:result() | openai_page:result().
request(Client, Method, Suffix, Params, Options, Descriptor) ->
    openai_request:resource_call(
        Client,
        maps:merge(
            #{
                method => Method,
                path => [<<"/agents/memory_stores">> | Suffix],
                keys => [],
                required => [],
                schema => raw,
                mode => beta_agents_memory_store,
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
