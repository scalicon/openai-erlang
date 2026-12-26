%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_chat_completions_messages).

-moduledoc "Read stored Chat messages through the shared Client and immutable Page pipeline.".

-export([list/3, list/4]).

-doc """
Fetch the first stored-message page; ID is a nonempty unescaped binary. Optional Params:
after,limit,order. Equivalent to `list(Client, ID, Params, #{})`.
""".
-spec list(openai:client(), binary(), map()) -> openai_page:result().
list(Client, ID, Params) ->
    list(Client, ID, Params, #{}).

-doc "Request extras and raw-page mode; never modifies the stored Chat Completion.".
-spec list(openai:client(), binary(), map(), openai_page:resource_options()) ->
    openai_page:result().
list(Client, ID, Params, Options) when is_binary(ID), byte_size(ID) > 0 ->
    case openai_request:escape_path_segment(ID) of
        {ok, Segment} ->
            openai_page:resource_request(
                Client,
                #{
                    path => <<"/chat/completions/", Segment/binary, "/messages">>,
                    item_mode => chat_completion_store_message,
                    allowed_query_params => ['after', limit, order]
                },
                Params,
                Options
            );
        Error ->
            Error
    end;
list(_, _, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid stored Chat ID">>}}.
