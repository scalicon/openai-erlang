%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_webhooks_event_types).

-moduledoc "Organization webhook event-type discovery through the admin-authenticated HTTP pipeline.".

-export([list/1, list/2]).

-export_type([options/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc """
Retrieve the event types available to the authenticated organization. Equivalent to
`list(Client, #{})`.
""".
-spec list(openai:client()) -> openai:result().
list(Client) ->
    list(Client, #{}).

-doc """
Retrieve the webhook event types available to the authenticated organization. This response is
not paginated.
""".
-spec list(openai:client(), options()) -> openai:result().
list(Client, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/webhook_event_types">>],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_webhooks_event_types_list,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).
