%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_admin_organization_projects_health_alerts).

-moduledoc "Retrieve project health alert snapshots using admin credentials and escaped resource identifiers.".

-export([retrieve/2, retrieve/3]).

-export_type([ids/0, options/0]).

-doc "Path identifiers supplied before URL escaping.".
-type ids() :: #{project_id := binary(), alert_id := binary()}.

-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().

-doc "Retrieve an alert by project_id and alert_id. Equivalent to `retrieve(Client, IDs, #{})`.".
-spec retrieve(openai:client(), ids()) -> openai:result().
retrieve(Client, IDs) ->
    retrieve(Client, IDs, #{}).

-doc "Fetch the selected organization project health alert using per-call request options.".
-spec retrieve(openai:client(), ids(), options()) -> openai:result().
retrieve(Client, #{project_id := ProjectID, alert_id := AlertID} = IDs, Options) when
    map_size(IDs) =:= 2
->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [
                <<"/organization/projects/">>,
                #{id => ProjectID},
                <<"/health/alerts/">>,
                #{id => AlertID}
            ],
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
    );
retrieve(_, _, _) ->
    {error, #{kind => invalid_argument, message => <<"Invalid resource identifiers">>}}.
