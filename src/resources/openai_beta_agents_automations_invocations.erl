%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_automations_invocations).

-moduledoc "Finite beta.agents.automations.invocations resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([create/2, create/3, list/3, list/4, retrieve/2, retrieve/3]).

-export_type([options/0, list_params/0, retrieve_ids/0]).

-type options() :: openai_request:resource_options().

%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type retrieve_ids() :: #{automation_id := binary(), invocation_id := binary()}.

-spec create(openai:client(), binary()) -> openai:result().
create(Client, AutomationId) ->
    create(Client, AutomationId, #{}).

-doc "POST /agents/automations/{automation_id}/invocations; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec create(openai:client(), binary(), options()) -> openai:result().
create(Client, AutomationId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/agents/automations/">>, #{id => AutomationId}, <<"/invocations">>],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_automations_invocations_create,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, AutomationId, Params) ->
    list(Client, AutomationId, Params, #{}).

-doc "GET /agents/automations/{automation_id}/invocations; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, AutomationId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/agents/automations/">>, #{id => AutomationId}, <<"/invocations">>],
            keys => ['after', limit, order],
            required => [],
            schema =>
                <<"openai.types.beta.agents.automations.invocation_list_params:InvocationListParams">>,
            required_param_sets => [[]],
            mode => beta_agents_automations_invocations_list,
            page_kind => cursor,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => ['after', limit, order],
            encoding => json
        },
        Params,
        Options
    ).

-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /agents/automations/{automation_id}/invocations/{invocation_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(
    Client, #{automation_id := AutomationId, invocation_id := InvocationId} = IDs, Options
) when map_size(IDs) =:= 2 ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/agents/automations/">>,
                #{id => AutomationId},
                <<"/invocations/">>,
                #{id => InvocationId}
            ],
            keys => [],
            required => [],
            schema => raw,
            required_param_sets => [[]],
            mode => beta_agents_automations_invocations_retrieve,
            page_kind => none,
            beta => <<"agents=v1">>,
            stream => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
