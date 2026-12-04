%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_responses_input_items).

-moduledoc "Finite beta.responses.input_items resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([list/3, list/4]).

-export_type([options/0, list_params/0]).

-type options() :: openai_request:resource_options().

%% Wire enum values: ["file_search_call.results", "web_search_call.results", "web_search_call.action.sources", "message.input_image.image_url", "computer_call_output.output.image_url", "code_interpreter_call.outputs", "reasoning.encrypted_content", "message.output_text.logprobs"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["responses_multi_agent=v1"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    include => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    betas => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.

-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, ResponseId, Params) ->
    list(Client, ResponseId, Params, #{}).

-doc "GET /responses/{response_id}/input_items?beta=true; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), binary(), list_params(), options()) -> openai_page:result().
list(Client, ResponseId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/responses/">>, #{id => ResponseId}, <<"/input_items?beta=true">>],
            keys => ['after', include, limit, order, betas],
            required => [],
            schema => <<"openai.types.beta.responses.input_item_list_params:InputItemListParams">>,
            required_param_sets => [[]],
            mode => beta_responses_input_items_list,
            header_keys => [{betas, <<"OpenAI-Beta">>}],
            page_kind => cursor,
            beta => false,
            stream => false,
            query_keys => ['after', include, limit, order],
            encoding => json
        },
        Params,
        Options
    ).
