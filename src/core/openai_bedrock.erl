%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_bedrock).

-moduledoc "Legacy Bedrock constructor/copy mapping over the existing modern provider.".

-export([new/1, copy/2, with_options/2]).

-export_type([options/0]).

-doc "AWS endpoint, region and credential selection for a Bedrock client.".
-type options() :: #{
    api_key => binary() | null | undefined,
    bedrock_token_provider => fun(() -> binary()) | null | undefined,
    aws_region => binary() | null | undefined,
    aws_profile => binary() | null | undefined,
    aws_access_key_id => binary() | null | undefined,
    aws_secret_access_key => binary() | null | undefined,
    aws_session_token => binary() | null | undefined,
    aws_credentials_provider => fun(() -> openai_sigv4:credentials()) | null | undefined,
    mfa_token_provider => openai_providers:mfa_token_provider() | null | undefined,
    base_url => binary() | null | undefined,
    websocket_base_url => binary() | null | undefined,
    http_client => openai_adapter_worker:definition() | null | undefined,
    webhook_secret => binary() | null | undefined,
    organization => binary() | null | omit | undefined,
    project => binary() | null | omit | undefined,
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

-doc "Capture legacy Bedrock options without invoking callbacks; resources use existing modules.".
-spec new(options()) -> {ok, openai:client()} | {error, openai:error()}.
new(Options) ->
    protect(fun() ->
        {Definition, Common} = configuration(Options),
        openai_provider_client:new(?MODULE, Definition, Common)
    end).

-doc "Immutable legacy mode/routing overrides with a shared context and isolated changed auth view.".
-spec copy(openai:client(), options()) -> {ok, openai:client()} | {error, openai:error()}.
copy(Client, Options) ->
    protect(fun() ->
        {ok, Config} = openai_client:config(Client),
        #{provider_runtime := #{name := bedrock, adapter_options := Old} = Definition} = Config,
        validate(Options),
        check(maps:get(provider, Options, undefined) =:= undefined),
        Given = clean(Options),
        allowed(Given),
        Keys = [
            api_key,
            bedrock_token_provider,
            aws_profile,
            aws_access_key_id,
            aws_secret_access_key,
            aws_session_token,
            aws_credentials_provider
        ],
        ChangedAuth = lists:any(
            fun(Key) ->
                maps:is_key(Key, Given)
            end,
            Keys
        ),
        ChangedRoute = maps:is_key(aws_region, Given) orelse maps:is_key(base_url, Given),
        New =
            case ChangedAuth orelse ChangedRoute orelse maps:is_key(mfa_token_provider, Given) of
                false ->
                    Definition;
                true ->
                    Inherited =
                        case ChangedAuth of
                            true ->
                                Cleared = maps:without(Keys, Old),
                                OtherMode = lists:any(
                                    fun(Key) ->
                                        Key =/= aws_profile andalso maps:is_key(Key, Given)
                                    end,
                                    Keys
                                ),
                                case OtherMode of
                                    true -> maps:remove(mfa_token_provider, Cleared);
                                    false -> Cleared
                                end;
                            false ->
                                Old
                        end,
                    Next0 = maps:merge(Inherited, Given),
                    ExplicitRegion =
                        maps:is_key(aws_region, Given) orelse
                            maps:get(legacy_region_explicit, Definition),
                    Derived = maps:get(legacy_region_derived, Definition),
                    NextBase = maps:get(
                        base_url,
                        Given,
                        case Derived of
                            true -> <<>>;
                            false -> maps:get(base_url, Config)
                        end
                    ),
                    NextRegion = maps:get(aws_region, Given, maps:get(region, Definition, null)),
                    Bearer =
                        maps:is_key(api_key, Next0) orelse
                            maps:is_key(bedrock_token_provider, Next0),
                    ClearRegion =
                        (Bearer andalso not ExplicitRegion andalso
                            (maps:is_key(base_url, Given) orelse not Derived) andalso
                            string:trim(NextBase) =/= <<>>) orelse
                            (maps:is_key(aws_profile, Given) andalso not ExplicitRegion),
                    Next = Next0#{
                        base_url => NextBase,
                        aws_region =>
                            case ClearRegion of
                                true -> null;
                                false -> NextRegion
                            end
                    },
                    {Configured, _} = configuration(Next),
                    Configured#{legacy_region_explicit := ExplicitRegion}
            end,
        openai_provider_client:copy(Client, common(Given), #{
            adapter => ?MODULE, definition => New, config => Config
        })
    end).

-doc "Derive a view that shares the client context and preserves inherited Bedrock credentials.".
-spec with_options(openai:client(), options()) -> {ok, openai:client()} | {error, openai:error()}.
with_options(Client, Options) ->
    copy(Client, Options).

%% Resolve the runtime route, region and credential source for Bedrock.
-spec configuration(options()) -> {openai_providers:definition(), openai:options()}.
configuration(Options0) ->
    validate(Options0),
    check(is_map(Options0)),
    check(maps:get(provider, Options0, undefined) =:= undefined),
    Options = clean(Options0),
    allowed(Options),
    ProviderOptions0 = maps:from_list([
        {Target, maps:get(Key, Options)}
     || {Key, Target} <- names(), maps:is_key(Key, Options)
    ]),
    Base = maps:get(base_url, ProviderOptions0, undefined),
    ProviderOptions =
        case Base of
            Value when is_binary(Value) ->
                case string:trim(Value) of
                    <<>> -> ProviderOptions0#{base_url => null};
                    _ -> ProviderOptions0
                end;
            _ ->
                ProviderOptions0
        end,
    AuthKeys = [
        api_key,
        token_provider,
        access_key_id,
        secret_access_key,
        session_token,
        profile,
        credential_provider
    ],
    Explicit = lists:any(
        fun(Key) ->
            maps:is_key(Key, ProviderOptions)
        end,
        AuthKeys
    ),
    CapturedOptions =
        case {Explicit, env("AWS_BEARER_TOKEN_BEDROCK")} of
            {false, Token} when is_binary(Token), byte_size(Token) > 0 ->
                ProviderOptions#{api_key => Token};
            _ ->
                ProviderOptions
        end,
    {ok, Provider} = openai_providers:bedrock(CapturedOptions),
    {ok, Definition} = openai_providers:definition(Provider),
    Source = maps:get(source, Definition),
    ProviderState = maps:with([Key || {Key, _} <- names()], Options),
    Captured =
        case Source of
            #{type := bearer, token := TokenValue} -> ProviderState#{api_key => TokenValue};
            _ -> ProviderState
        end,
    HasValue = fun(Value) ->
        is_binary(Value) andalso string:trim(Value) =/= <<>>
    end,
    Derived = not HasValue(Base) andalso not HasValue(env("AWS_BEDROCK_BASE_URL")),
    {
        Definition#{
            adapter_options => Captured,
            legacy_region_explicit => HasValue(maps:get(aws_region, Options, null)),
            legacy_region_derived => Derived
        },
        common(Options)
    }.

-type legacy_option() ::
    api_key
    | bedrock_token_provider
    | aws_region
    | aws_profile
    | aws_access_key_id
    | aws_secret_access_key
    | aws_session_token
    | aws_credentials_provider
    | base_url
    | mfa_token_provider.

-type provider_option() ::
    api_key
    | token_provider
    | region
    | profile
    | access_key_id
    | secret_access_key
    | session_token
    | credential_provider
    | base_url
    | mfa_token_provider.

%% List provider-specific fields separated from ordinary client settings.
-spec names() -> nonempty_list({legacy_option(), provider_option()}).
names() ->
    [
        {api_key, api_key},
        {bedrock_token_provider, token_provider},
        {aws_region, region},
        {aws_profile, profile},
        {aws_access_key_id, access_key_id},
        {aws_secret_access_key, secret_access_key},
        {aws_session_token, session_token},
        {aws_credentials_provider, credential_provider},
        {base_url, base_url},
        {mfa_token_provider, mfa_token_provider}
    ].

%% Extract settings handled by the shared HTTP client.
-spec common(options()) -> openai:options().
common(Options) ->
    maps:without(
        [Key || {Key, _} <- names()] ++
            [provider, workload_identity, admin_api_key, data_residency],
        Options
    ).

%% Validate shared client settings together with the supported Bedrock option names.
-spec validate(map()) -> ok.
validate(Options) ->
    openai_provider_client:validate(Options, [Key || {Key, _} <- names()]).

%% Reject unsupported constructor and copy options.
-spec allowed(map()) -> ok.
allowed(Options) ->
    check(not maps:is_key(provider, Options)),
    lists:foreach(
        fun(Key) ->
            check(maps:get(Key, Options, null) =:= null)
        end,
        [workload_identity, admin_api_key, data_residency]
    ).

%% Equivalent to `openai_provider_client:clean(Options)`.
-spec clean(map()) -> map().
clean(Options) ->
    openai_provider_client:clean(Options).

%% Read Bedrock environment defaults without exposing credential values.
-spec env(string()) -> binary() | null.
env(Name) ->
    case os:getenv(Name) of
        false -> null;
        Value -> unicode:characters_to_binary(Value)
    end.

%% Success requires true; false is the exceptional validation branch below.
-spec check(true) -> ok.
check(true) ->
    ok;
check(false) ->
    throw(invalid).

%% Normalize invalid provider settings into a public error.
-spec protect(fun(() -> {ok, openai:client()} | {error, openai:error()})) ->
    {ok, openai:client()} | {error, openai:error()}.
protect(Fun) ->
    try
        Fun()
    catch
        throw:unsupported_option ->
            {error, #{
                kind => unsupported_option, message => <<"Custom HTTP clients are not supported">>
            }};
        error:{badmatch, {error, #{kind := _} = Error}} ->
            {error, Error};
        _:_ ->
            {error, #{kind => invalid_argument, message => <<"Invalid Bedrock configuration">>}}
    end.
