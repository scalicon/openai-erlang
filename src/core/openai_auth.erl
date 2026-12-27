%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_auth).

-moduledoc "Explicit workload auth lifetime, with one context-owned cache and interruptible refresh.".

-export([
    new/1, new/2,
    get_token/1, get_token/2,
    invalidate_token/1,
    invalidate_token/2,
    close/1,
    k8s_service_account_token_provider/0,
    k8s_service_account_token_provider/1,
    gcp_id_token_provider/0,
    gcp_id_token_provider/1,
    azure_managed_identity_token_provider/0,
    azure_managed_identity_token_provider/1,
    source/2,
    borrowed/1
]).

-export_type([auth/0, identity/0, x509_identity/0, subject_provider/0, file_provider/0, options/0]).

-export_type([gcp_options/0, azure_options/0]).

-export_type([google_identity/0]).

-doc "Google credential descriptor used as a workload identity source.".
-type google_identity() :: #{google_credentials := map()}.

-doc "Google metadata subject token settings.".
-type gcp_options() :: #{audience => binary(), timeout => openai_timeout:duration()}.
-doc "Azure metadata subject token settings.".
-type azure_options() :: #{
    resource => binary(),
    api_version => binary(),
    object_id => binary() | null,
    client_id => binary() | null,
    msi_res_id => binary() | null,
    timeout => openai_timeout:duration()
}.

-doc "Application-supplied subject token and its declared token type.".
-type subject_provider() ::
    #{token_type := jwt | id, get_token := fun(() -> binary())}
    | #{token_type := jwt | id, metadata := map()}
    | file_provider().
-doc "File-backed subject token read during credential refresh.".
-type file_provider() :: #{token_type := jwt, token_file := binary()}.
-doc "Certificate identity used to exchange a signed request for credentials.".
-type x509_identity() :: #{
    type := x509,
    identity_provider_id := binary(),
    service_account_id := binary(),
    refresh_buffer_seconds => non_neg_integer() | float()
}.
-doc "Workload identity and its configured source of subject credentials.".
-type identity() ::
    x509_identity()
    | #{
        identity_provider_id := binary(),
        service_account_id := binary(),
        provider := subject_provider(),
        refresh_buffer_seconds => number()
    }.
-doc "Credential source and exchange settings for workload authentication.".
-type options() :: #{
    token_exchange_url => binary(),
    tls => openai_tls:settings(),
    trust_env => boolean(),
    proxy => openai_client:proxy()
}.
-doc "Borrowed credential view whose lifetime is tied to the source client.".
-opaque auth() :: {openai_auth, openai:client(), reference(), map()}.

-doc """
Create an explicitly owned lazy auth context; no subject callback or exchange occurs.
Equivalent to `new(Identity, #{})`.
""".
-spec new(identity() | google_identity()) -> {ok, auth()} | {error, openai:error()}.
new(Identity) ->
    new(Identity, #{}).

-doc "Configure an isolated HTTPS subject exchange; TLS options do not configure API requests.".
-spec new(identity() | google_identity(), options()) -> {ok, auth()} | {error, openai:error()}.
new(Identity, Options) ->
    case source(Identity, Options) of
        {ok, Source} ->
            case openai_client:new_auth() of
                {ok, Client} -> {ok, {openai_auth, Client, make_ref(), Source}};
                Error -> Error
            end;
        Error ->
            Error
    end.

-doc """
Return the cached token or share one refresh. No implicit total deadline. Equivalent to
`get_token(Auth, #{})`.
""".
-spec get_token(auth()) -> {ok, binary()} | {error, openai:error()}.
get_token(Auth) ->
    get_token(Auth, #{}).

-doc "Wait with optional total_timeout_ms (milliseconds or null), without changing source phase budgets.".
-spec get_token(auth(), #{total_timeout_ms => openai_timeout:duration()}) ->
    {ok, binary()} | {error, openai:error()}.
get_token({openai_auth, _, _, #{kind := native_google}}, _) ->
    invalid();
get_token({openai_auth, Client, View, Source}, Options) when is_map(Options) ->
    Total = maps:get(total_timeout_ms, Options, null),
    case
        maps:keys(Options) -- [total_timeout_ms] =:= [] andalso openai_timeout:valid_duration(Total)
    of
        true ->
            Deadline = openai_timeout:deadline(erlang:monotonic_time(millisecond), Total),
            case
                openai_client:auth_token(Client, Source, #{
                    view => View, total_deadline => Deadline, request_ref => undefined
                })
            of
                {ok, Token} when is_binary(Token) -> {ok, Token};
                {error, _} = Error -> Error;
                _ -> invalid()
            end;
        false ->
            invalid()
    end;
get_token(_, _) ->
    invalid().

-doc """
Invalidate the current token without starting an exchange. Equivalent to
`invalidate_token(Auth, null)`.
""".
-spec invalidate_token(auth()) -> ok | {error, openai:error()}.
invalidate_token(Auth) ->
    invalidate_token(Auth, null).

-doc "Invalidate only a matching token; null invalidates unconditionally.".
-spec invalidate_token(auth(), binary() | null) -> ok | {error, openai:error()}.
invalidate_token({openai_auth, _, _, #{kind := native_google}}, _) ->
    invalid();
invalidate_token({openai_auth, Client, View, _}, Expected) when
    is_binary(Expected); Expected =:= null
->
    openai_client:auth_invalidate(Client, View, Expected);
invalidate_token(_, _) ->
    invalid().

-doc "Close owned refresh/I/O resources with the normal confirmed context-close protocol.".
-spec close(auth()) -> ok | {error, openai:error()}.
close({openai_auth, Client, _, _}) ->
    openai_client:auth_close(Client);
close(_) ->
    invalid().

-doc "Describe the default Kubernetes JWT file; reading is deferred until refresh.".
-spec k8s_service_account_token_provider() -> {ok, file_provider()}.
k8s_service_account_token_provider() ->
    {ok, Provider} = k8s_service_account_token_provider(
        <<"/var/run/secrets/kubernetes.io/serviceaccount/token">>
    ),
    {ok, Provider}.

-doc "Describe a UTF-8 file path. Refresh reads/strips current bytes; cached access tokens do not re-read it.".
-spec k8s_service_account_token_provider(binary()) ->
    {ok, file_provider()} | {error, openai:error()}.
k8s_service_account_token_provider(Path) ->
    case text(Path) of
        true -> {ok, #{token_type => jwt, token_file => Path}};
        false -> invalid()
    end.

%% Internal mapping used for explicit opt-in sharing; it transfers no ownership.
-doc "Recover the client, view and source from a borrowed authentication handle or reject it.".
-spec borrowed(term()) -> {ok, openai:client(), reference(), map()} | {error, openai:error()}.
borrowed({openai_auth, Client, View, Source}) when is_reference(View), is_map(Source) ->
    {ok, Client, View, Source};
borrowed(_) ->
    invalid().

%% Immutable definition only: no cache allocation, callback, file or network I/O.
-doc "Select credentials using the explicit options and the configured defaults.".
-spec source(identity() | google_identity(), options()) -> {ok, map()} | {error, openai:error()}.
source(#{google_credentials := Descriptor} = Identity, Options) ->
    case
        maps:keys(Identity) =:= [google_credentials] andalso Options =:= #{} andalso
            openai_google_auth:valid_descriptor(Descriptor)
    of
        true ->
            {ok, #{
                kind => native_google,
                google_source => #{type => google_credentials, credentials => Descriptor}
            }};
        false ->
            invalid()
    end;
source(#{type := x509} = Identity, Options) ->
    openai_x509:source(Identity, Options);
source(Identity, Options) ->
    try
        true = is_map(Identity) andalso is_map(Options),
        true =
            maps:keys(Identity) --
                [
                    identity_provider_id,
                    service_account_id,
                    provider,
                    refresh_buffer_seconds
                ] =:= [],
        true = maps:keys(Options) -- [token_exchange_url, tls, trust_env, proxy] =:= [],
        #{identity_provider_id := Id, service_account_id := Account, provider := Provider} =
            Identity,
        true = text(Id) andalso text(Account) andalso provider(Provider),
        true = is_number(maps:get(refresh_buffer_seconds, Identity, 1200)),
        URL = maps:get(token_exchange_url, Options, <<"https://auth.openai.com/oauth/token">>),
        #{scheme := <<"https">>, host := Host} = URI = uri_string:parse(URL),
        true = Host =/= <<>> andalso maps:keys(maps:with([userinfo, query, fragment], URI)) =:= [],
        true = openai_tls:valid(maps:get(tls, Options, #{})),
        true = is_boolean(maps:get(trust_env, Options, true)),
        {ok, #{identity => Identity, exchange_url => URL, options => Options}}
    catch
        _:_ -> invalid()
    end.

%% Check the callback shape before requesting credentials.
-spec provider(map() | function()) -> boolean().
provider(#{token_type := Type, get_token := Fun} = Provider) when Type =:= jwt; Type =:= id ->
    is_function(Fun, 0) andalso maps:keys(Provider) -- [token_type, get_token] =:= [];
provider(#{token_type := jwt, token_file := Path} = Provider) ->
    text(Path) andalso maps:keys(Provider) -- [token_type, token_file] =:= [];
provider(#{token_type := Type, metadata := Source} = Provider) ->
    maps:keys(Provider) -- [token_type, metadata] =:= [] andalso
        case metadata_provider(maps:get(kind, Source, undefined), maps:remove(kind, Source)) of
            {ok, #{token_type := Type, metadata := Source}} -> true;
            _ -> false
        end;
provider(_) ->
    false.

%% Validate credential text without including it in an error.
-spec text(binary()) -> boolean().
text(Value) ->
    is_binary(Value) andalso unicode:characters_to_binary(Value) =:= Value.

%% Return a diagnostic that omits credential material.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:280>>}}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid workload auth configuration">>}}.

-doc """
Describe the fixed GCP instance identity endpoint; no metadata request at construction.
Equivalent to `gcp_id_token_provider(#{})`.
""".
-spec gcp_id_token_provider() -> {ok, subject_provider()} | {error, openai:error()}.
gcp_id_token_provider() ->
    gcp_id_token_provider(#{}).

-doc "Set binary audience and timeout in milliseconds (or null); no arbitrary endpoint/proxy option.".
-spec gcp_id_token_provider(map()) ->
    {ok, subject_provider()} | {error, openai:error()}.
gcp_id_token_provider(Options) ->
    metadata_provider(gcp, Options).

-doc """
Describe the fixed Azure managed identity endpoint, without discovery or token acquisition.
Equivalent to `azure_managed_identity_token_provider(#{})`.
""".
-spec azure_managed_identity_token_provider() -> {ok, subject_provider()} | {error, openai:error()}.
azure_managed_identity_token_provider() ->
    azure_managed_identity_token_provider(#{}).

-doc "Configure resource, API version, optional identity selectors and millisecond/null timeout.".
-spec azure_managed_identity_token_provider(map()) ->
    {ok, subject_provider()} | {error, openai:error()}.
azure_managed_identity_token_provider(Options) ->
    metadata_provider(azure, Options).

%% Construct the metadata-backed credential provider for this source.
-spec metadata_provider(atom(), map()) -> {ok, map()} | {error, openai:error()}.
metadata_provider(Kind, Options) ->
    try
        {Type, Defaults, Allowed} =
            case Kind of
                gcp ->
                    {id, #{audience => <<"https://api.openai.com/v1">>, timeout => 10000}, [
                        audience, timeout
                    ]};
                azure ->
                    {jwt,
                        #{
                            resource => <<"https://management.azure.com/">>,
                            api_version => <<"2018-02-01">>,
                            timeout => 10000
                        },
                        [resource, api_version, object_id, client_id, msi_res_id, timeout]}
            end,
        true = is_map(Options) andalso maps:keys(Options) -- Allowed =:= [],
        Effective = maps:merge(Defaults, Options),
        true = openai_timeout:valid_duration(maps:get(timeout, Effective)),
        true = maps:fold(
            fun
                (timeout, _, Good) ->
                    Good;
                (Key, null, Good) ->
                    Good andalso lists:member(Key, [object_id, client_id, msi_res_id]);
                (_, Value, Good) ->
                    Good andalso text(Value)
            end,
            true,
            Effective
        ),
        {ok, #{token_type => Type, metadata => Effective#{kind => Kind}}}
    catch
        _:_ -> invalid()
    end.
