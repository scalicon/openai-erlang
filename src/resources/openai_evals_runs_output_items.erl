%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
-module(openai_evals_runs_output_items).

-moduledoc "Finite evals.runs.output_items resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([list/3, list/4, retrieve/2, retrieve/3]).

-export_type([options/0, list_params/0, list_ids/0, retrieve_ids/0]).

-type options() :: openai_request:resource_options().

%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    status => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
-type list_ids() :: #{eval_id := binary(), run_id := binary()}.
-type retrieve_ids() :: #{
    eval_id := binary(), run_id := binary(), output_item_id := binary()
}.

-spec list(openai:client(), list_ids(), list_params()) -> openai_page:result().
list(Client, IDs, Params) ->
    list(Client, IDs, Params, #{}).

-doc "GET /evals/{eval_id}/runs/{run_id}/output_items; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), list_ids(), list_params(), options()) -> openai_page:result().
list(Client, #{eval_id := EvalId, run_id := RunId} = IDs, Params, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/evals/">>, #{id => EvalId}, <<"/runs/">>, #{id => RunId}, <<"/output_items">>
            ],
            keys => ['after', limit, order, status],
            required => [],
            schema => <<"openai.types.evals.runs.output_item_list_params:OutputItemListParams">>,
            mode => output_item_list_response,
            page_kind => cursor,
            beta => false,
            query_keys => ['after', limit, order, status],
            encoding => json
        },
        Params,
        Options
    );
list(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.

-spec retrieve(openai:client(), retrieve_ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "GET /evals/{eval_id}/runs/{run_id}/output_items/{output_item_id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), retrieve_ids(), options()) -> openai:result().
retrieve(
    Client,
    #{eval_id := EvalId, run_id := RunId, output_item_id := OutputItemId} = IDs,
    Options
) when map_size(IDs) =:= 3 ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/evals/">>,
                #{id => EvalId},
                <<"/runs/">>,
                #{id => RunId},
                <<"/output_items/">>,
                #{id => OutputItemId}
            ],
            keys => [],
            required => [],
            schema => raw,
            mode => output_item_retrieve_response,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
