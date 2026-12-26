%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_responses_input_items).

-moduledoc "Operations on beta.responses.input_items: list. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([list/3, list/4]).

-export_type([options/0, list_params/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

%% Wire enum values: ["file_search_call.results", "web_search_call.results", "web_search_call.action.sources", "message.input_image.image_url", "computer_call_output.output.image_url", "code_interpreter_call.outputs", "reasoning.encrypted_content", "message.output_text.logprobs"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["asc", "desc"]. Erlang specs express JSON strings as binary().
%% Wire enum values: ["responses_multi_agent=v1"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`include`, `limit`, `order`, `betas`.
""".
-type list_params() :: #{
    'after' => binary() | omit | undefined,
    include => [binary()] | omit | undefined,
    limit => integer() | omit | undefined,
    order => binary() | omit | undefined,
    betas => [binary()] | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `list(Client, ResponseId, Params, #{})`.".
-spec list(openai:client(), binary(), list_params()) -> openai_page:result().
list(Client, ResponseId, Params) ->
    list(Client, ResponseId, Params, #{}).

-doc """
`GET /responses/{response_id}/input_items?beta=true`. Use bearer authentication. Fetch one page
without prefetching subsequent pages. In Body mode, close the handle after use.
""".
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
