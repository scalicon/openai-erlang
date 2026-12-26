%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_ws_auth).

-moduledoc false.

-export([route/2, needs_context/1, asynchronous/1, credential/3, headers/3]).

-doc "Select the WebSocket endpoint and authentication route for this client.".
-spec route(openai_client:config(), openai_ws_request:options()) ->
    {openai_client:config(), openai_ws_request:options()}.
route(Config, Options) when is_map(Options) ->
    case definition(Config) of
        #{name := azure, api_version := Version} = Definition ->
            Base =
                case maps:get(azure_endpoint, Definition, null) of
                    null -> maps:get(base_url, Config);
                    Endpoint -> <<(string:trim(Endpoint, trailing, "/"))/binary, "/openai">>
                end,
            Extra = maps:get(extra_query, Options, #{}),
            Query =
                case Extra of
                    Map when is_map(Map) -> maps:to_list(Map);
                    List -> List
                end,
            Deployment =
                case maps:get(azure_deployment, Definition, null) of
                    null -> maps:get(model, Options, omit);
                    Value -> Value
                end,
            Selected =
                [{<<"api-version">>, Version}] ++
                    case Deployment of
                        omit -> [];
                        undefined -> [];
                        _ -> [{<<"deployment">>, Deployment}]
                    end,
            {Config#{base_url := Base}, Options#{
                model => omit,
                extra_query =>
                    [{Key, Value} || {Key, Value} <- Query, not lists:keymember(Key, 1, Selected)] ++
                    Selected
            }};
        _ ->
            {Config, Options}
    end;
route(Config, Options) ->
    {Config, Options}.

-doc "Determine whether the handshake requires a client authentication context.".
-spec needs_context(map()) -> boolean().
needs_context(Config) ->
    maps:get(workload_identity, Config, null) =/= null orelse
        case definition(Config) of
            #{source := #{type := Type}} ->
                lists:member(Type, [aws_default, aws_profile, google_default, google_credentials]);
            _ ->
                false
        end.

-doc "Identify credential sources that require asynchronous acquisition.".
-spec asynchronous(map()) -> boolean().
asynchronous(Config) ->
    maps:get(provider, Config, null) =/= null orelse
        maps:get(workload_identity, Config, null) =/= null orelse
        is_function(maps:get(api_key, Config), 0).

-doc "Fetch the handshake credential within the remaining open budget.".
-spec credential(map(), undefined | openai_client:client(), openai_timeout:deadline()) -> term().
credential(Config, Auth, Deadline) ->
    case definition(Config) of
        null ->
            case maps:get(workload_identity, Config, null) of
                null -> normalize((maps:get(api_key, Config))());
                _ -> workload(Config, Auth, Deadline)
            end;
        #{source := Source} = Definition ->
            source(Source, Definition, #{config => Config, auth => Auth, deadline => Deadline})
    end.

%% Resolve the provider selected for this connection attempt.
-spec source(map(), openai_providers:definition(), #{
    config := map(), deadline := openai_timeout:deadline(), atom() => term()
}) -> {ok, term()} | {error, term()}.
source(#{type := bearer, token := Token}, _, _) ->
    {ok, Token};
source(#{type := environment_bearer}, _, _) ->
    {ok,
        case os:getenv("AWS_BEARER_TOKEN_BEDROCK") of
            false -> <<>>;
            Value -> unicode:characters_to_binary(Value)
        end};
source(#{type := aws_static, credentials := Credentials}, _, _) ->
    {ok, Credentials};
source(#{type := Type, callback := Callback}, _, _) when
    Type =:= token_provider; Type =:= aws_provider
->
    normalize(Callback());
source(#{type := google_shared, auth := Auth}, _, #{deadline := Deadline}) ->
    openai_auth:get_token(Auth, #{total_timeout_ms => duration(Deadline)});
source(#{type := Type}, Definition, #{config := Config, auth := Auth, deadline := Deadline}) when
    Type =:= aws_default; Type =:= aws_profile; Type =:= google_default; Type =:= google_credentials
->
    openai_client:auth_token(
        Auth,
        #{
            provider_definition => Definition,
            timeout => openai_timeout:phases(maps:get(timeout, Config))
        },
        #{view => maps:get(auth_view, Config), total_deadline => Deadline, request_ref => undefined}
    );
source(_, _, _) ->
    {error, #{kind => unsupported_option, message => <<"Unsupported WSS credential source">>}}.

%% Acquire a workload token for the current handshake.
-spec workload(openai_client:config(), term(), openai_timeout:deadline()) ->
    {ok, binary() | openai_sigv4:credentials()} | {error, openai:error()}.
workload(Config, Auth, Deadline) ->
    Source = maps:get(auth_source, Config),
    case Source of
        #{borrowed := Borrowed} ->
            openai_auth:get_token(Borrowed, #{total_timeout_ms => duration(Deadline)});
        _ ->
            openai_client:auth_token(
                Auth,
                Source#{timeout => openai_timeout:phases(maps:get(timeout, Config))},
                #{
                    view => maps:get(auth_view, Config),
                    total_deadline => Deadline,
                    request_ref => undefined
                }
            )
    end.

%% Convert the available budget into a provider timeout.
-spec duration(infinity | integer()) -> null | non_neg_integer().
duration(Deadline) ->
    case openai_timeout:remaining(Deadline) of
        infinity -> null;
        Value -> Value
    end.

%% Read the configured handshake authentication descriptor.
-spec definition(openai_client:config()) -> null | openai_providers:definition().
definition(Config) ->
    case maps:get(provider, Config, null) of
        null ->
            null;
        Provider ->
            {ok, Definition} = openai_providers:definition(Provider),
            maps:get(provider_runtime, Config, Definition)
    end.

-doc "Build request headers while respecting explicit authentication overrides.".
-spec headers(openai_client:config(), term(), openai_ws_request:prepared()) ->
    {ok, [{binary(), binary()}]} | {error, openai:error()}.
headers(Config, Credential, Prepared) ->
    Definition = definition(Config),
    Token =
        case {Definition, Credential} of
            {null, #{google_token := Value}} -> Value;
            {null, Value} -> Value;
            _ -> null
        end,
    case openai_ws_request:headers(Config, Token, Prepared) of
        {ok, Headers} ->
            URL = uri_string:parse(maps:get(url, Prepared)),
            Full = uri_string:recompose(URL#{path => <<>>, query => <<>>}),
            Wire = #{
                url => <<
                    (string:trim(Full, trailing, "?"))/binary, (maps:get(target, Prepared))/binary
                >>,
                method => <<"GET">>,
                target => maps:get(target, Prepared),
                headers => Headers,
                body => <<>>
            },
            case Definition of
                null when is_map(Credential) ->
                    authorized(
                        openai_providers:authorize(
                            #{
                                name => vertex,
                                base_url => maps:get(base_url, Config),
                                source => #{type => google_shared}
                            },
                            Wire,
                            Credential
                        )
                    );
                null ->
                    {ok, Headers};
                #{name := azure} ->
                    authorized(
                        openai_azure:authorize(
                            Definition,
                            Wire,
                            Credential,
                            azure_request(Wire, maps:get(headers, Prepared))
                        )
                    );
                _ ->
                    authorized(openai_providers:authorize(Definition, Wire, Credential))
            end;
        Error ->
            Error
    end.

%% Check whether authorization has already been supplied.
-spec authorized({ok, map()} | {error, term()}) ->
    {ok, openai_request:headers()} | {error, openai:error()}.
authorized({ok, #{headers := Headers}}) -> {ok, Headers};
authorized(Error) -> Error.

%% Normalize authentication input before header selection.
-spec normalize(Value | {ok, Value} | {error, Reason}) -> {ok, Value} | {error, Reason}.
normalize({ok, _} = Result) -> Result;
normalize({error, _} = Result) -> Result;
normalize(Value) -> {ok, Value}.

%% Apply Azure deployment and version settings to the handshake.
-spec azure_request(openai_request:wire(), openai_request:headers()) -> openai_request:prepared().
azure_request(#{url := URL}, Headers) ->
    {ok, Request} = openai_request:prepare(#{ref => make_ref(), method => get, path => URL}),
    Request#{header_layers := [[], Headers, []]}.
