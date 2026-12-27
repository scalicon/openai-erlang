%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_fine_tuning_checkpoints_permissions).

-moduledoc """
Fine-tuning checkpoint permissions. Deprecated by OpenAI.
Retained for compatibility with 0.1.0. Availability depends on the provider.
""".

-export([create/3, create/4, retrieve/3, retrieve/4, list/3, list/4, delete/2, delete/3]).

-deprecated([
    {create, 3, "Deprecated by OpenAI."},
    {create, 4, "Deprecated by OpenAI."},
    {retrieve, 3, "Deprecated by OpenAI. Prefer list for pagination."},
    {retrieve, 4, "Deprecated by OpenAI. Prefer list for pagination."},
    {list, 3, "Deprecated by OpenAI."},
    {list, 4, "Deprecated by OpenAI."},
    {delete, 2, "Deprecated by OpenAI."},
    {delete, 3, "Deprecated by OpenAI."}
]).

-export_type([options/0, ids/0, create_params/0, retrieve_params/0, list_params/0]).

-doc "Request overrides including headers, timeout and response mode.".
-type options() :: openai_request:resource_options().

-doc "Checkpoint and permission identifiers for deletion.".
-type ids() :: #{fine_tuned_model_checkpoint := binary(), permission_id := binary()}.

-doc "Creation parameters for fine-tuning checkpoint permissions. Required keys (atom or binary): project_ids.".
-type create_params() :: #{
    project_ids => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Filters for the single-response permissions alias.".
-type retrieve_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    order => binary() | null | omit | undefined,
    project_id => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Page size, cursor and optional filters.".
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    order => binary() | null | omit | undefined,
    project_id => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Deprecated by OpenAI. Create with default request options.".
-spec create(openai:client(), binary(), create_params()) -> openai_page:result().
create(Client, FineTunedModelCheckpoint, Params) ->
    create(Client, FineTunedModelCheckpoint, Params, #{}).

-doc "Deprecated by OpenAI. POST /fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions; normal/raw/Body share the Client pipeline. Required Params: project_ids.".
-spec create(openai:client(), binary(), create_params(), options()) -> openai_page:result().
create(Client, FineTunedModelCheckpoint, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [
                <<"/fine_tuning/checkpoints/">>,
                #{id => FineTunedModelCheckpoint},
                <<"/permissions">>
            ],
            keys => [project_ids],
            required => [project_ids],
            schema =>
                <<"openai.types.fine_tuning.checkpoints.permission_create_params:PermissionCreateParams">>,
            mode => permission_create_response,
            page_kind => single,
            beta => false
        },
        Params,
        Options
    ).

-doc "Deprecated by OpenAI. Retrieve a single response with default request options.".
-spec retrieve(openai:client(), binary(), retrieve_params()) -> openai:result().
retrieve(Client, FineTunedModelCheckpoint, Params) ->
    retrieve(Client, FineTunedModelCheckpoint, Params, #{}).

-doc "Deprecated by OpenAI. Return a single permissions response. Prefer list/3,4 for pagination.".
-spec retrieve(openai:client(), binary(), retrieve_params(), options()) -> openai:result().
retrieve(Client, FineTunedModelCheckpoint, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/fine_tuning/checkpoints/">>,
                #{id => FineTunedModelCheckpoint},
                <<"/permissions">>
            ],
            keys => ['after', limit, order, project_id],
            required => [],
            schema =>
                <<"openai.types.fine_tuning.checkpoints.permission_retrieve_params:PermissionRetrieveParams">>,
            mode => permission_retrieve_response,
            page_kind => none,
            beta => false
        },
        Params,
        Options
    ).

-doc "Deprecated by OpenAI. List with default request options.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, FineTunedModelCheckpoint, Params) ->
    list(Client, FineTunedModelCheckpoint, Params, #{}).

-doc "Deprecated by OpenAI. GET /fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, FineTunedModelCheckpoint, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/fine_tuning/checkpoints/">>,
                #{id => FineTunedModelCheckpoint},
                <<"/permissions">>
            ],
            keys => ['after', limit, order, project_id],
            required => [],
            schema =>
                <<"openai.types.fine_tuning.checkpoints.permission_list_params:PermissionListParams">>,
            mode => permission_list_response,
            page_kind => conversation_cursor,
            beta => false
        },
        Params,
        Options
    ).

-doc "Deprecated by OpenAI. Delete with default request options.".
-spec delete(openai:client(), ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc "Deprecated by OpenAI. DELETE /fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions/{permission_id}; normal/raw/Body share the Client pipeline. Required Params: none.".
-spec delete(openai:client(), ids(), options()) -> openai:result().
delete(
    Client,
    #{fine_tuned_model_checkpoint := FineTunedModelCheckpoint, permission_id := PermissionId} = IDs,
    Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [
                <<"/fine_tuning/checkpoints/">>,
                #{id => FineTunedModelCheckpoint},
                <<"/permissions/">>,
                #{id => PermissionId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => permission_delete_response,
            page_kind => none,
            beta => false
        },
        #{},
        Options
    );
delete(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
