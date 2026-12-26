%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_azure).

-moduledoc "Azure HTTP constructor and immutable copy over the existing Client/context.".

-export([new/1, copy/2, with_options/2]).
-export([prepare/3, authorize/4]).

-export_type([options/0]).

-doc "Azure routing, authentication and shared HTTP client settings.".
-type options() :: #{
    azure_endpoint => binary() | null | undefined,
    azure_deployment => binary() | null | undefined,
    api_version => binary() | null | undefined,
    api_key => binary() | fun(() -> binary()) | null | undefined,
    azure_ad_token => binary() | null | undefined,
    azure_ad_token_provider => fun(() -> binary()) | null | undefined,
    workload_identity => null | undefined,
    admin_api_key => binary() | null | undefined,
    base_url => binary() | null | undefined,
    organization => binary() | null | omit | undefined,
    project => binary() | null | omit | undefined,
    webhook_secret => binary() | null | undefined,
    websocket_base_url => binary() | null | undefined,
    http_client => openai_adapter_worker:definition() | null | undefined,
    timeout => openai:request_timeout() | undefined,
    total_timeout_ms => openai:duration_ms() | undefined,
    max_retries => non_neg_integer() | undefined,
    follow_redirects => boolean() | undefined,
    max_redirects => non_neg_integer() | undefined,
    tls => openai_tls:settings() | undefined,
    trust_env => boolean() | undefined,
    proxy => openai_client:proxy() | undefined,
    proxy_resolver => fun((map()) -> {ok, [map()]} | {error, term()}) | null | undefined,
    protocols => [http | http2] | undefined,
    event_hooks => openai_hooks:options() | undefined,
    on_retry => fun((map()) -> term()) | null | undefined,
    on_call_finished => fun((map()) -> term()) | null | undefined,
    transport_limits => openai_limits:options() | undefined,
    default_headers => openai_request:headers() | null | undefined,
    set_default_headers => openai_request:headers() | null | undefined,
    default_query => openai_request:query_defaults() | null | undefined,
    set_default_query => openai_request:query_defaults() | null | undefined
}.

-type auth_source() ::
    #{type := bearer, header := binary(), token := binary()}
    | #{type := token_provider, header := binary(), callback := fun(() -> binary())}.

-type definition() :: #{
    name := azure,
    base_url := binary(),
    source := auth_source(),
    adapter_options := options(),
    azure_endpoint := binary() | null,
    azure_deployment := binary() | null,
    api_version := binary()
}.

-doc "Create without credential callbacks or HTTP; non-null workload_identity is unsupported.".
-spec new(options()) -> {ok, openai:client()} | {error, openai:error()}.
new(Options) ->
    protect(fun() ->
        {Definition, Common} = configuration(Options),
        openai_provider_client:new(?MODULE, Definition, Common)
    end).

-doc "Derive Azure overrides over the same context; no new context or cloud resources.".
-spec copy(openai:client(), options()) -> {ok, openai:client()} | {error, openai:error()}.
copy(Client, Options) ->
    protect(fun() ->
        {ok, Config} = openai_client:config(Client),
        #{provider_runtime := #{name := azure, adapter_options := Old} = Definition} = Config,
        validate(Options),
        check(maps:get(provider, Options, undefined) =:= undefined),
        Given = clean(Options),
        check(not maps:is_key(provider, Given)),
        check(not maps:is_key(azure_endpoint, Given)),
        check(not maps:is_key(azure_deployment, Given)),
        AuthKeys = [api_key, azure_ad_token, azure_ad_token_provider],
        HasAuth = lists:any(
            fun(Key) ->
                maps:get(Key, Given, null) =/= null
            end,
            AuthKeys
        ),
        Inherited =
            case HasAuth of
                true -> maps:without(AuthKeys, Old);
                false -> Old
            end,
        NonNull = maps:filter(
            fun(Key, Value) ->
                Value =/= null andalso not (Key =:= api_version andalso Value =:= <<>>)
            end,
            Given
        ),
        Next0 = maps:merge(Inherited, NonNull),
        Next =
            case maps:get(base_url, NonNull, null) of
                null -> Next0;
                _ -> maps:without([azure_endpoint, azure_deployment], Next0)
            end,
        Query = openai_provider_client:query(Config, Given),
        Construct = maps:without([set_default_headers, set_default_query], Next),
        {New0, _} = configuration(Construct#{default_query => Query}),
        New =
            case maps:get(base_url, NonNull, null) of
                null ->
                    New0#{
                        azure_endpoint := maps:get(azure_endpoint, Definition),
                        azure_deployment := maps:get(azure_deployment, Definition)
                    };
                _ ->
                    New0
            end,
        Common = (maps:remove(default_query, common(Given)))#{
            set_default_query =>
                Query#{<<"api-version">> => maps:get(api_version, New)}
        },
        openai_provider_client:copy(Client, Common, #{
            adapter => ?MODULE, definition => New, config => Config
        })
    end).

-doc "Copy the client while preserving its HTTP context and Azure routing defaults.".
-spec with_options(openai:client(), options()) -> {ok, openai:client()} | {error, openai:error()}.
with_options(Client, Options) ->
    copy(Client, Options).

%% Resolve endpoint, deployment and API version before constructing common client options.
-spec configuration(options()) -> {definition(), openai:options()}.
configuration(Options0) ->
    validate(Options0),
    check(is_map(Options0)),
    check(maps:get(provider, Options0, undefined) =:= undefined),
    Options = clean(Options0),
    check(not maps:is_key(provider, Options)),
    case maps:get(workload_identity, Options, null) of
        null -> ok;
        _ -> throw(unsupported_workload_identity)
    end,
    check(maps:get(data_residency, Options, null) =:= null),
    case maps:get(admin_api_key, Options, null) of
        null -> ok;
        AdminKey -> text(AdminKey)
    end,
    Version = fallback(api_version, Options, "OPENAI_API_VERSION"),
    utf8(Version),
    {Endpoint0, Base0} =
        case maps:get(base_url, Options, null) of
            null ->
                Resource = fallback(azure_endpoint, Options, "AZURE_OPENAI_ENDPOINT"),
                text(Resource),
                Deployment = maps:get(azure_deployment, Options, null),
                Suffix =
                    case Deployment of
                        null ->
                            <<>>;
                        _ ->
                            text(Deployment),
                            <<"/deployments/", Deployment/binary>>
                    end,
                {Resource, <<
                    (string:trim(Resource, trailing, "/"))/binary, "/openai", Suffix/binary
                >>};
            URL ->
                check(maps:get(azure_endpoint, Options, null) =:= null),
                {null, URL}
        end,
    Base = openai_providers:root_url(url(Base0)),
    Endpoint =
        case Endpoint0 of
            null -> null;
            _ -> url(Endpoint0)
        end,
    Source = auth(Options),
    Captured = (maps:with(
        [api_key, azure_ad_token, azure_ad_token_provider, admin_api_key], Options
    ))#{
        api_version => Version, base_url => Base
    },
    Definition = #{
        name => azure,
        base_url => Base,
        source => Source,
        adapter_options => maps:merge(Captured, source_options(Source)),
        azure_endpoint => Endpoint,
        azure_deployment =>
            case Endpoint of
                null -> null;
                _ -> maps:get(azure_deployment, Options, null)
            end,
        api_version => Version
    },
    Query = maps:get(default_query, Options, #{}),
    check(is_map(Query)),
    Common = (common(Options))#{default_query => Query#{<<"api-version">> => Version}},
    {Definition, Common}.

%% Choose the API key, AD token or token provider and reject conflicting sources.
-spec auth(options()) -> auth_source().
auth(Options) ->
    Keys = [api_key, azure_ad_token, azure_ad_token_provider],
    Selected = [
        {Key, Value}
     || Key <- Keys, Value <- [maps:get(Key, Options, null)], Value =/= null
    ],
    check(length(Selected) =< 1),
    case Selected of
        [] ->
            case env("AZURE_OPENAI_AD_TOKEN") of
                null -> source(api_key, env("AZURE_OPENAI_API_KEY"));
                Token -> source(azure_ad_token, Token)
            end;
        [{Key, Value}] ->
            source(Key, Value)
    end.

%% Build a credential source for the selected Azure authentication method.
-spec source(
    api_key | azure_ad_token | azure_ad_token_provider, binary() | fun(() -> binary()) | null
) -> auth_source().
source(api_key, Value) when is_function(Value, 0) ->
    #{type => token_provider, callback => Value, header => <<"api-key">>};
source(azure_ad_token_provider, Value) when is_function(Value, 0) ->
    #{type => token_provider, callback => Value, header => <<"authorization">>};
source(Key, Value) when Key =:= api_key; Key =:= azure_ad_token ->
    utf8(Value),
    Header =
        case Key of
            api_key -> <<"api-key">>;
            _ -> <<"authorization">>
        end,
    #{type => bearer, token => Value, header => Header};
source(_, _) ->
    throw(invalid).

%% Collect authentication overrides for client copies.
-spec source_options(auth_source()) -> options().
source_options(#{type := token_provider, header := Header, callback := Callback}) ->
    Key =
        case Header of
            <<"api-key">> -> api_key;
            _ -> azure_ad_token_provider
        end,
    #{Key => Callback};
source_options(#{header := Header, token := Token}) ->
    Key =
        case Header of
            <<"api-key">> -> api_key;
            _ -> azure_ad_token
        end,
    #{Key => Token}.

%% Only provider-specific routing; the common builder still validates origin,
%% encodes query and owns upload/replay bytes. Absolute requests retain their path.
-doc false.
-spec prepare(definition(), openai_client:config(), openai_request:prepared()) ->
    {binary(), openai_request:prepared()} | {error, openai:error()}.
prepare(Definition, Config, Request) ->
    try
        route(Definition, Config, Request)
    catch
        error:{badmatch, _} ->
            {error, #{kind => invalid_argument, message => <<"Invalid Azure deployment model">>}}
    end.

%% Insert the deployment segment only for eligible API paths without an existing deployment.
-spec route(definition(), openai_client:config(), openai_request:prepared()) ->
    {binary(), openai_request:prepared()}.
route(
    #{base_url := Base, azure_endpoint := Endpoint, azure_deployment := Deployment},
    _,
    #{path := Path} = Request
) ->
    DeploymentPath = lists:member(Path, [
        <<"/completions">>,
        <<"/chat/completions">>,
        <<"/embeddings">>,
        <<"/audio/transcriptions">>,
        <<"/audio/speech">>,
        <<"/images/generations">>,
        <<"/images/edits">>
    ]),
    case maps:is_key(origin, Request) of
        true ->
            {Base, Request};
        false when DeploymentPath ->
            Json = maps:get(multipart_data, Request, undefined),
            Model =
                case Json of
                    #{<<"model">> := Value} -> Value;
                    _ -> null
                end,
            BasePath = maps:get(path, uri_string:parse(Base), <<>>),
            case Model =/= null andalso binary:match(BasePath, <<"/deployments">>) =:= nomatch of
                true ->
                    {ok, Segment} = openai_request:escape_path_segment(Model),
                    {Base, Request#{path := <<"/deployments/", Segment/binary, Path/binary>>}};
                false ->
                    {Base, Request}
            end;
        false when Endpoint =/= null, Deployment =/= null ->
            {<<(string:trim(Endpoint, trailing, "/"))/binary, "/openai">>, Request};
        false ->
            {Base, Request}
    end.

%% Apply Azure credentials without overwriting explicit authentication headers.
-doc false.
-spec authorize(definition(), openai_request:wire(), binary(), openai_request:prepared()) ->
    {ok, openai_request:wire()} | {error, openai:error()}.
authorize(
    #{source := #{header := Header, type := Type}},
    #{headers := Headers} = Wire,
    Token,
    #{header_layers := [_, Custom, _]}
) ->
    try
        check(is_binary(Token)),
        check(binary:match(Token, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch),
        check(
            not (Type =:= token_provider andalso Header =:= <<"authorization">> andalso
                Token =:= <<>>)
        ),
        Value =
            case Header of
                <<"authorization">> -> <<"Bearer ", Token/binary>>;
                _ -> Token
            end,
        Override = lists:any(
            fun({Key, Given}) ->
                string:lowercase(Key) =:= Header andalso Given =/= undefined
            end,
            Custom
        ),
        EmptyKey = Header =:= <<"api-key">> andalso Token =:= <<>>,
        ExistingAuth = lists:any(
            fun({Key, _}) ->
                lists:member(string:lowercase(Key), [<<"authorization">>, <<"api-key">>])
            end,
            Headers ++ [{Key, Given} || {Key, Given} <- Custom, Given =:= omit]
        ),
        check(not EmptyKey orelse ExistingAuth),
        Layers =
            case Override orelse EmptyKey of
                true -> [Headers];
                false -> [Headers, [{Header, Value}]]
            end,
        case openai_request:merge_headers(Layers) of
            {ok, Final} -> {ok, Wire#{headers := Final}};
            _ -> throw(invalid)
        end
    catch
        _:_ ->
            {error, #{
                kind => credential_provider_failed,
                message => <<"Azure credential resolution failed">>
            }}
    end.

%% Strip Azure-specific keys before common client validation.
-spec common(options()) -> openai:options().
common(Options) ->
    maps:without(
        [
            api_key,
            admin_api_key,
            base_url,
            workload_identity,
            data_residency,
            azure_endpoint,
            azure_deployment,
            api_version,
            azure_ad_token,
            azure_ad_token_provider
        ],
        Options
    ).

%% Check mutually exclusive endpoints and unsupported identity settings.
-spec validate(map()) -> ok.
validate(Options) ->
    openai_provider_client:validate(
        Options,
        [
            base_url,
            azure_endpoint,
            azure_deployment,
            api_version,
            api_key,
            azure_ad_token,
            azure_ad_token_provider
        ]
    ).

%% Equivalent to `openai_provider_client:clean(Options)`.
-spec clean(map()) -> map().
clean(Options) ->
    openai_provider_client:clean(Options).

%% Resolve an option before its environment variable and fallback.
-spec fallback(api_version | azure_endpoint, options(), string()) -> binary() | null.
fallback(Key, Options, Variable) ->
    maps:get(Key, Options, env(Variable)).

%% Read an optional environment setting as UTF-8.
-spec env(string()) -> binary() | null.
env(Variable) ->
    case os:getenv(Variable) of
        false -> null;
        Value -> unicode:characters_to_binary(Value)
    end.

%% Reject malformed Unicode in Azure configuration.
-spec utf8(binary()) -> ok.
utf8(Value) ->
    check(is_binary(Value) andalso unicode:characters_to_binary(Value) =:= Value).

%% Require a nonempty binary option.
-spec text(binary()) -> ok.
text(Value) ->
    utf8(Value),
    check(byte_size(Value) > 0).

%% Validate the endpoint before constructing a deployment URL.
-spec url(binary()) -> binary().
url(Value) ->
    utf8(Value),
    uri_string:quote(Value, ":/?#[]@!$&'()*+,;=-._~%").

%% Success requires true; false is the exceptional validation branch below.
-spec check(true) -> ok.
check(true) ->
    ok;
check(false) ->
    throw(invalid).

%% Convert invalid Azure options into a safe argument error.
-spec protect(fun(() -> {ok, openai:client()} | {error, openai:error()})) ->
    {ok, openai:client()} | {error, openai:error()}.
protect(Fun) ->
    try
        Fun()
    catch
        throw:unsupported_workload_identity ->
            {error, #{
                kind => unsupported_option,
                message => <<"Azure workload_identity is not supported">>
            }};
        throw:unsupported_option ->
            {error, #{
                kind => unsupported_option, message => <<"Custom HTTP clients are not supported">>
            }};
        error:{badmatch, {error, #{kind := _} = Error}} ->
            {error, Error};
        _:_ ->
            {error, #{kind => invalid_argument, message => <<"Invalid Azure configuration">>}}
    end.
