%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_responses_input_items).

-moduledoc "List stored Response input items with finite descriptors and lazy explicit pages.".

-export([list/3, list/4]).

-doc """
Fetch the first input-items page. Params: after/include/limit/order; ID is a nonempty unescaped
binary. Equivalent to `list(Client, ID, Params, #{})`.
""".
-spec list(openai:client(), binary(), map()) -> openai_page:result().
list(Client, ID, Params) ->
    list(Client, ID, Params, #{}).

-doc "Extras override named request query/body; raw mode preserves first-page bytes and metadata.".
-spec list(openai:client(), binary(), map(), openai_page:resource_options()) ->
    openai_page:result().
list(Client, ID, Params, Options) when is_binary(ID), byte_size(ID) > 0 ->
    case openai_request:escape_path_segment(ID) of
        {ok, Segment} ->
            openai_page:resource_request(
                Client,
                #{
                    path => <<"/responses/", Segment/binary, "/input_items">>,
                    item_mode => response_item,
                    allowed_query_params => ['after', include, limit, order]
                },
                Params,
                Options
            );
        Error ->
            Error
    end;
list(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid stored Response ID">>}}.
