%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_webhooks_event_types).

-moduledoc "Operations on webhooks.event_types: list. Calls share the client context. Closing a local handle does not roll back remote changes.".

-export([list/1, list/2]).

-export_type([options/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc "Equivalent to `list(Client, #{})`.".
-spec list(openai:client()) -> openai:result().
list(Client) ->
    list(Client, #{}).

-doc """
`GET /webhook_event_types`. Use bearer authentication. In Body mode, close the handle after
use.
""".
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
