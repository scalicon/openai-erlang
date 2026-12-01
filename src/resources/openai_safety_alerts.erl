%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_safety_alerts).

-moduledoc "Finite safety.alerts resource API; immutable results over shared Client/Response/Page/Body/Stream. No remote rollback or extra lifecycle process.".

-export([retrieve/2, retrieve/3]).

-export_type([options/0]).

-type options() :: openai_request:resource_options().

-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, Id) ->
    retrieve(Client, Id, #{}).

-doc "GET /safety/alerts/{id}; required Params none; bearer-only. Normal/raw/Body share existing lifecycle.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(Client, Id, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/safety/alerts/">>, #{id => Id}],
            keys => [],
            required => [],
            schema => raw,
            mode => safety_alert,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).
