%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_history_stores).

-moduledoc "Agents history store configuration, deletion and lazy token pages using the existing bearer HTTP pipeline.".

-export([
    create/2, create/3,
    retrieve/2, retrieve/3,
    update/3, update/4,
    list/1, list/2, list/3,
    delete/2, delete/3
]).

-export_type([params/0, list_params/0, options/0]).

-doc "Resource arguments for beta agents history stores requests before wire encoding.".
-type params() :: openai_beta_agents_memory_stores:params().

-doc "Request fields for the list operation, separate from transport settings.".
-type list_params() :: openai_beta_agents_memory_stores:list_params().

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc """
Create a history store with optional metadata/name. Equivalent to `create(Client, Params,
#{})`.
""".
-spec create(openai:client(), params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc "Create a history store using the supplied fields and transport overrides.".
-spec create(openai:client(), params(), options()) -> openai:result().
create(Client, Params, Options) ->
    request(Client, post, [], Params, Options, #{
        keys => [metadata, name],
        schema =>
            <<"openai.types.beta.agents.history_store_create_params:HistoryStoreCreateParams">>
    }).

-doc "Retrieve a history store by store ID. Equivalent to `retrieve(Client, StoreID, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, StoreID) ->
    retrieve(Client, StoreID, #{}).

-doc "Fetch the selected history store using per-call request options.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, StoreID, Options) ->
    request(Client, get, [<<"/">>, #{id => StoreID}], #{}, Options, #{}).

-doc """
Update supplied history store configuration; no session is created or changed locally.
Equivalent to `update(Client, StoreID, Params, #{})`.
""".
-spec update(openai:client(), binary(), params()) -> openai:result().
update(Client, StoreID, Params) ->
    update(Client, StoreID, Params, #{}).

-doc "Apply the supplied changes to the selected history store.".
-spec update(openai:client(), binary(), params(), options()) -> openai:result().
update(Client, StoreID, Params, Options) ->
    request(Client, post, [<<"/">>, #{id => StoreID}], Params, Options, #{
        keys => [metadata, name],
        schema =>
            <<"openai.types.beta.agents.history_store_update_params:HistoryStoreUpdateParams">>
    }).

-doc """
Fetch the first history store token page; traversal is explicit. Equivalent to `list(Client,
#{})`.
""".
-spec list(openai:client()) -> openai_page:result().
list(Client) ->
    list(Client, #{}).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc "Fetch the first page of history stores without prefetching later pages.".
-spec list(openai:client(), list_params(), options()) -> openai_page:result().
list(Client, Params, Options) ->
    request(Client, get, [], Params, Options, #{
        keys => [limit, page],
        query_keys => [limit, page],
        schema => <<"openai.types.beta.agents.history_store_list_params:HistoryStoreListParams">>,
        mode => beta_agents_history_stores_list,
        page_kind => token
    }).

-doc """
Delete a history store. Remote deletion is separate from Client cleanup. Equivalent to
`delete(Client, StoreID, #{})`.
""".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, StoreID) ->
    delete(Client, StoreID, #{}).

-doc "Delete the selected history store and return the service result.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(Client, StoreID, Options) ->
    request(Client, delete, [<<"/">>, #{id => StoreID}], #{}, Options, #{
        mode => beta_agents_history_store_deleted
    }).

%% Build the history stores route and dispatch with the operation’s authentication and response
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
                path => [<<"/agents/history_stores">> | Suffix],
                keys => [],
                required => [],
                schema => raw,
                mode => beta_agents_history_store,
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
