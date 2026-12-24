%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_sessions_outcome_evaluations).

-moduledoc "Read-only Agents outcome evaluations and lazy cursor pages; no evaluation is started or polled automatically.".

-export([retrieve/2, retrieve/3, list/2, list/3, list/4]).

-export_type([retrieve_ids/0, list_ids/0, list_params/0, options/0]).

-type retrieve_ids() :: #{
    session_id := binary(), outcome_id := binary(), evaluation_id := binary()
}.

-type list_ids() :: #{session_id := binary(), outcome_id := binary()}.

-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-type options() :: openai_request:resource_options().

-doc "Retrieve one evaluation using session_id, outcome_id and evaluation_id.".
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(
    Client,
    #{session_id := SessionID, outcome_id := OutcomeID, evaluation_id := EvaluationID} = IDs,
    Options
) when map_size(IDs) =:= 3 ->
    request(Client, SessionID, OutcomeID, [<<"/">>, #{id => EvaluationID}], #{}, Options, #{});
retrieve(_, _, _) ->
    invalid_ids().

-doc "Fetch one outcome evaluation page. Optional order/limit are left to the service when omitted.".
-spec list(openai:client(), list_ids()) -> openai_page:result().
list(Client, IDs) ->
    list(Client, IDs, #{}).

-spec list(openai:client(), list_ids(), list_params()) -> openai_page:result().
list(Client, IDs, Params) ->
    list(Client, IDs, Params, #{}).

-spec list(openai:client(), list_ids(), list_params(), options()) -> openai_page:result().
list(Client, #{session_id := SessionID, outcome_id := OutcomeID} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    request(Client, SessionID, OutcomeID, [], Params, Options, #{
        keys => ['after', limit, order],
        query_keys => ['after', limit, order],
        schema =>
            <<"openai.types.beta.agents.sessions.outcome_evaluation_list_params:OutcomeEvaluationListParams">>,
        mode => beta_agents_outcome_evaluations_list,
        page_kind => cursor
    });
list(_, _, _, _) ->
    invalid_ids().

request(Client, SessionID, OutcomeID, Suffix, Params, Options, Descriptor) ->
    openai_request:resource_call(
        Client,
        maps:merge(
            #{
                method => get,
                path => [
                    <<"/agents/sessions/">>,
                    #{id => SessionID},
                    <<"/outcomes/">>,
                    #{id => OutcomeID},
                    <<"/evaluations">>
                    | Suffix
                ],
                keys => [],
                required => [],
                schema => raw,
                mode => beta_agents_outcome_evaluation,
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

invalid_ids() ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
