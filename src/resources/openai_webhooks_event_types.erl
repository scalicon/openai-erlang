%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_webhooks_event_types).

-moduledoc "Finite webhooks.event_types resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([list/1, list/2]).

-export_type([options/0]).

-type options() :: openai_request:resource_options().

-spec list(openai:client()) -> openai:result().
list(Client) ->
    list(Client, #{}).

-doc "GET /webhook_event_types; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec list(openai:client(), options()) -> openai:result().
list(Client, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/webhook_event_types">>],
            keys => [],
            required => [],
            schema => raw,
            mode => webhooks_event_types_list,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).
