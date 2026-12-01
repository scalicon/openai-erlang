%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_fine_tuning_checkpoints_permissions).

-moduledoc "Finite pinned fine_tuning.checkpoints.permissions API over existing Client/Response/Page/Body; no extra transport.".

-export([create/3, create/4, retrieve/3, retrieve/4, list/3, list/4, delete/2, delete/3]).

-export_type([options/0, ids/0, create_params/0, retrieve_params/0, list_params/0]).

-type options() :: openai_request:resource_options().
-type ids() :: #{fine_tuned_model_checkpoint := binary(), permission_id := binary()}.

%% Required keys across atom/binary spellings: project_ids.
-type create_params() :: #{
    project_ids => openai_request:named_value() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: none.
-type retrieve_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    order => binary() | null | omit | undefined,
    project_id => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required keys across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | null | omit | undefined,
    order => binary() | null | omit | undefined,
    project_id => binary() | null | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec create(openai:client(), binary(), create_params()) -> openai_page:result().
create(Client, FineTunedModelCheckpoint, Params) ->
    create(Client, FineTunedModelCheckpoint, Params, #{}).

-doc "POST /fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions; normal/raw/Body share the Client pipeline. Required Params: project_ids.".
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

-spec retrieve(openai:client(), binary(), retrieve_params()) -> openai:result().
retrieve(Client, FineTunedModelCheckpoint, Params) ->
    retrieve(Client, FineTunedModelCheckpoint, Params, #{}).

-doc "GET /fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions; normal/raw/Body share the Client pipeline. Required Params: none.".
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

-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, FineTunedModelCheckpoint, Params) ->
    list(Client, FineTunedModelCheckpoint, Params, #{}).

-doc "GET /fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions; normal/raw/Body share the Client pipeline. Required Params: none.".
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

-spec delete(openai:client(), ids()) -> openai:result().
delete(Client, IDs) ->
    delete(Client, IDs, #{}).

-doc "DELETE /fine_tuning/checkpoints/{fine_tuned_model_checkpoint}/permissions/{permission_id}; normal/raw/Body share the Client pipeline. Required Params: none.".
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
