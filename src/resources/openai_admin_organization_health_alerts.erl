%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_health_alerts).

-moduledoc "Retrieve organization health alert snapshots using admin credentials.".

-export([retrieve/2, retrieve/3]).

-export_type([options/0]).

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc """
Retrieve one alert and its measurement, dimensions and evaluation window. Equivalent to
`retrieve(Client, AlertID, #{})`.
""".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, AlertID) ->
    retrieve(Client, AlertID, #{}).

-doc "Fetch the selected organization health alert using per-call request options.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, AlertID, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/organization/health/alerts/">>, #{id => AlertID}],
            keys => [],
            required => [],
            schema => raw,
            mode => admin_health_alert,
            page_kind => none,
            beta => false,
            security => #{admin_api_key_auth => true},
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).
