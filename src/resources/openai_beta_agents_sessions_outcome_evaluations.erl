%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_agents_sessions_outcome_evaluations).

-moduledoc "Read-only Agents outcome evaluations and lazy cursor pages; no evaluation is started or polled automatically.".

-export([retrieve/2, retrieve/3, list/2, list/3, list/4]).

-export_type([retrieve_ids/0, list_ids/0, list_params/0, options/0]).

-doc "Path identifiers supplied before URL escaping for retrieve.".
-type retrieve_ids() :: #{
    session_id := binary(), outcome_id := binary(), evaluation_id := binary()
}.

-doc "Path identifiers supplied before URL escaping for list.".
-type list_ids() :: #{session_id := binary(), outcome_id := binary()}.

-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`, `order`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc """
Retrieve one evaluation using session_id, outcome_id and evaluation_id. Equivalent to
`retrieve(Client, IDs, #{})`.
""".
-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "Fetch the selected sessions outcome evaluation using per-call request options.".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(
    Client,
    #{session_id := SessionID, outcome_id := OutcomeID, evaluation_id := EvaluationID} = IDs,
    Options
) when map_size(IDs) =:= 3 ->
    request(Client, SessionID, OutcomeID, [<<"/">>, #{id => EvaluationID}], #{}, Options, #{});
retrieve(_, _, _) ->
    invalid_ids().

-doc """
Fetch one outcome evaluation page. Optional order/limit are left to the service when omitted.
Equivalent to `list(Client, IDs, #{})`.
""".
-spec list(openai:client(), list_ids()) -> openai_page:result().
list(Client, IDs) ->
    list(Client, IDs, #{}).

-doc "Equivalent to `list(Client, IDs, Params, #{})`.".
-spec list(openai:client(), list_ids(), list_params()) -> openai_page:result().
list(Client, IDs, Params) ->
    list(Client, IDs, Params, #{}).

-doc "Fetch the first page of sessions outcome evaluations without prefetching later pages.".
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

%% Build the sessions outcome evaluations route and dispatch with the operation’s
%% authentication and response mode.
-spec request(
    openai:client(),
    binary(),
    binary(),
    [binary() | #{id := binary()}],
    list_params(),
    options(),
    #{atom() => term()}
) -> openai:result() | openai_page:result().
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

%% Reject incomplete path identifiers before starting the request.
-spec invalid_ids() -> {error, #{kind := invalid_argument, message := <<_:224>>}}.
invalid_ids() ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
