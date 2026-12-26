%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_provider_client).

-moduledoc "Internal constructor/copy glue; existing Client owns all I/O and caches.".

-export([new/3, copy/3, query/2, validate/2, clean/1]).

-type adapter() :: openai_azure | openai_bedrock.

-type definition() :: openai_providers:definition().

-type copy_selection() :: #{
    adapter := adapter(), definition := definition(), config := openai_client:config()
}.

%% Provider/identity/header nulls inherit. Transport and budget nulls must reach
%% the common Client validator: some disable a setting, others are invalid.
-doc "Omit undefined fields while preserving meaningful null overrides on shared options.".
-spec clean(map()) -> map().
clean(Options) ->
    maps:filter(
        fun(Key, Value) ->
            Value =/= undefined andalso
                (Value =/= null orelse
                    lists:member(Key, [
                        timeout,
                        total_timeout_ms,
                        proxy,
                        proxy_resolver,
                        http_client,
                        max_retries,
                        max_redirects,
                        follow_redirects,
                        trust_env,
                        protocols,
                        event_hooks,
                        on_retry,
                        on_call_finished,
                        tls,
                        transport_limits
                    ]))
        end,
        Options
    ).

%% Validate names before omission filtering; unknown null keys remain invalid.
-doc "Check common client fields together with the adapter’s allowed keys.".
-spec validate(map(), [atom()]) -> ok.
validate(Options, Specific) ->
    Common = [
        timeout,
        total_timeout_ms,
        max_retries,
        follow_redirects,
        max_redirects,
        tls,
        trust_env,
        protocols,
        event_hooks,
        on_retry,
        on_call_finished,
        proxy,
        proxy_resolver,
        transport_limits,
        organization,
        project,
        webhook_secret,
        websocket_base_url,
        default_headers,
        set_default_headers,
        default_query,
        set_default_query,
        workload_identity,
        admin_api_key,
        data_residency
    ],
    true = is_map(Options),
    case maps:get(http_client, Options, null) of
        Value when Value =:= null; Value =:= undefined -> ok;
        Value -> true = openai_adapter_worker:valid(Value)
    end,
    true = lists:all(
        fun(Key) ->
            lists:member(Key, Specific ++ Common ++ [http_client])
        end,
        maps:keys(Options)
    ),
    lists:foreach(
        fun({Merge, Set}) ->
            Present = fun(Key) ->
                Given = maps:get(Key, Options, null),
                Given =/= null andalso Given =/= undefined
            end,
            false = Present(Merge) andalso Present(Set)
        end,
        [{default_headers, set_default_headers}, {default_query, set_default_query}]
    ),
    ok.

-doc "Attach a provider definition to a newly allocated client context.".
-spec new(adapter(), definition(), openai:options()) ->
    {ok, openai:client()} | {error, openai:error()}.
new(Adapter, Definition, Options) ->
    Provider = openai_providers:adapter(Definition),
    Identity = lists:foldl(
        fun({Key, Variable}, Acc) ->
            case {maps:is_key(Key, Acc), os:getenv(Variable)} of
                {false, Value} when is_list(Value) ->
                    Acc#{Key => unicode:characters_to_binary(Value)};
                _ ->
                    Acc
            end
        end,
        Options,
        [{organization, "OPENAI_ORG_ID"}, {project, "OPENAI_PROJECT_ID"}]
    ),
    mark(Adapter, openai_client:new(Identity#{provider => Provider})).

%% The required selection distinguishes existing config from the new definition.
%% No discovery/new context; copies retain the existing independent auth-view rules.
-doc "Derive a provider view using the existing shared context.".
-spec copy(openai:client(), openai:options(), copy_selection()) ->
    {ok, openai:client()} | {error, openai:error()}.
copy(Client, Options, #{adapter := Adapter, definition := Definition, config := Config}) ->
    {ok, Old} = openai_providers:definition(maps:get(provider, Config)),
    Provider =
        case Definition =:= Old of
            true -> maps:get(provider, Config);
            false -> openai_providers:adapter(Definition)
        end,
    Headers =
        case maps:is_key(set_default_headers, Options) of
            true ->
                #{};
            false ->
                #{
                    default_headers => maps:get(default_headers, Config, []) ++
                        maps:get(default_headers, Options, [])
                }
        end,
    Inherit = maps:with([organization, project], Config),
    Effective = maps:merge(maps:merge(Inherit, Options), Headers),
    mark(Adapter, openai_client:with_provider_options(Client, Effective#{provider => Provider})).

%% Tag successful clients so future copies retain provider routing.
-spec mark(adapter(), {ok, openai:client()} | {error, openai:error()}) ->
    {ok, openai:client()} | {error, openai:error()}.
mark(Adapter, {ok, Client}) ->
    {ok, openai_client:provider_adapter(Client, Adapter)};
mark(_, Error) ->
    Error.

-doc """
Merge supplied query values after omitting undefined or replace the whole set when requested.
""".
-spec query(openai_client:config(), map()) -> openai_request:query_defaults().
query(Config, Options) ->
    {Defaults, Overrides} =
        case maps:find(set_default_query, Options) of
            {ok, Replacement} ->
                {#{}, Replacement};
            error ->
                {maps:get(default_query, Config, #{}), maps:get(default_query, Options, #{})}
        end,
    true = is_map(Overrides),
    {ok, Query} = openai_request:merge_query(Defaults, Overrides),
    Query.
