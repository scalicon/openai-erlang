%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_google_auth).

-moduledoc "Internal non-executable Google file credentials, using context-owned auth I/O.".

-include_lib("public_key/include/public_key.hrl").

-export([refresh/3, valid_descriptor/1]).

-export_type([credential/0]).

%% A selected refresh has a published snapshot and cancellation sink. These
%% fields are distinct from transport options; no credential values are logged.
-type transport_options() :: #{
    tls => openai_tls:settings(),
    trust_env => boolean(),
    proxy => openai_client:proxy(),
    headers => openai_request:headers(),
    redirect_limit => pos_integer(),
    oauth_retry => boolean(),
    source_nested => boolean(),
    test_peer =>
        {inet:ip_address(), inet:port_number()}
        | #{binary() => {inet:ip_address(), inet:port_number()}},
    test_mds_files => {file:filename_all(), file:filename_all()},
    test_dmi_file => file:filename_all(),
    test_gke_bundle => file:filename_all()
}.
-type selected_refresh() :: #{
    source_ready := boolean(),
    source_sink := {pid(), reference(), reference()} | undefined,
    source_snapshot := #{config := map(), type := google, options := transport_options()},
    tls => openai_tls:settings(),
    trust_env => boolean(),
    proxy => openai_client:proxy(),
    headers => openai_request:headers(),
    redirect_limit => pos_integer(),
    oauth_retry => boolean(),
    source_nested => boolean(),
    test_peer =>
        {inet:ip_address(), inet:port_number()}
        | #{binary() => {inet:ip_address(), inet:port_number()}},
    test_mds_files => {file:filename_all(), file:filename_all()},
    test_dmi_file => file:filename_all(),
    test_gke_bundle => file:filename_all()
}.
-type auth_owner() :: #{target := {pid(), reference()}, view := reference()}.
-type auth_scope() :: #{
    target := {pid(), reference()}, view := reference(), phases := openai_timeout:phases()
}.
%% Phase timers belong to HTTP, callback/discovery cancellation to the existing
%% auth job. No implicit total timer, scope eviction or changed refresh state.
-type auth_http_request() :: #{
    method := get | post,
    url := binary(),
    headers := openai_request:headers(),
    body := iodata() | undefined
}.
-type metadata_request() :: #{
    url := binary(), headers := openai_request:headers(), query := openai_request:query()
}.
-type metadata_retry() :: #{remaining_attempts := integer(), attempts_taken := non_neg_integer()}.
-type project_lookup() :: #{url := binary(), headers := openai_request:headers()}.
-type token_form() :: #{url := binary(), fields := [{binary(), binary()}]}.

-doc "Google bearer credential with quota and usage metadata.".
-type credential() :: #{
    google_token := binary(), quota_project := binary() | null, usage_metric => binary() | null
}.

-define(SCOPE, <<"https://www.googleapis.com/auth/cloud-platform">>).
-define(TOKEN, <<"https://oauth2.googleapis.com/token">>).

-type metadata_options() :: #{
    kind := gcp_adc, timeout := openai_timeout:phases(), source_snapshot := map(), atom() => term()
}.
-type account() :: #{adc_file_quota => binary() | null, atom() | binary() => term()}.

-doc "Validate the credential descriptor before attempting discovery.".
-spec valid_descriptor(term()) -> boolean().
valid_descriptor(Descriptor) when is_map(Descriptor) ->
    maps:keys(Descriptor) -- [file, info, tls, trust_env, proxy] =:= [] andalso
        maps:is_key(file, Descriptor) =/= maps:is_key(info, Descriptor) andalso
        openai_tls:valid(maps:get(tls, Descriptor, #{})) andalso
        is_boolean(maps:get(trust_env, Descriptor, true)) andalso
        case Descriptor of
            #{file := Path} ->
                is_binary(Path) andalso Path =/= <<>> andalso
                    unicode:characters_to_binary(Path) =:= Path;
            #{info := Info} ->
                is_map(Info)
        end;
valid_descriptor(_) ->
    false.

-doc "Resolve Google credentials and refresh them within the caller's budget.".
-spec refresh(map(), map(), auth_scope()) ->
    {ok, map()} | {error, openai:error()}.
refresh(Source, State, #{target := Target, view := View, phases := Phases}) ->
    try
        {Loaded, Options0} = selected(Source, State),
        BaseOptions = test_options(Source, Options0),
        Quota =
            case maps:get(type, State, undefined) of
                google ->
                    maps:get(<<"quota_project_id">>, Loaded, null);
                _ ->
                    case os:getenv("GOOGLE_CLOUD_QUOTA_PROJECT") of
                        false -> maps:get(<<"quota_project_id">>, Loaded, null);
                        Value -> unicode:characters_to_binary(Value)
                    end
            end,
        true = Quota =:= null orelse is_binary(Quota),
        Config = Loaded#{
            <<"quota_project_id">> => Quota,
            adc_file_quota => maps:get(
                adc_file_quota, Loaded, maps:get(<<"quota_project_id">>, Loaded, null)
            )
        },
        Snapshot = #{type => google, config => Config, options => BaseOptions},
        Ready = not maps:get(adc_lookup, Config, false) orelse maps:get(adc_checked, Config, false),
        Options = BaseOptions#{
            source_sink => maps:get(source_sink, Source, undefined),
            source_snapshot => Snapshot,
            source_ready => Ready
        },
        Discovery = initial_project_lookup(Config),
        {Token0, Expiry0, Updated0} = credentials(Config, Options, #{
            target => Target, view => View, phases => Phases
        }),
        {Token, Expiry, Updated} =
            case Discovery of
                null ->
                    {Token0, Expiry0, Updated0};
                ProjectURL ->
                    QuotaHeaders =
                        case maps:get(adc_file_quota, Config, null) of
                            QuotaProject when is_binary(QuotaProject), QuotaProject =/= <<>> ->
                                [{<<"x-goog-user-project">>, QuotaProject}];
                            _ ->
                                []
                        end,
                    _ = optional_project(
                        #{
                            url => ProjectURL,
                            headers => [
                                {<<"authorization">>, <<"Bearer ", Token0/binary>>} | QuotaHeaders
                            ]
                        },
                        Options,
                        #{target => Target, view => View, phases => Phases}
                    ),
                    Discovered = Updated0#{adc_checked => true},
                    Following = selected_options(Options#{source_ready := true}, Discovered),
                    publish_selection(Following),
                    case
                        is_number(Expiry0) andalso
                            Expiry0 - erlang:monotonic_time(millisecond) =< 225000
                    of
                        true ->
                            credentials(Discovered, Following, #{
                                target => Target, view => View, phases => Phases
                            });
                        false ->
                            {Token0, Expiry0, Discovered}
                    end
            end,
        {ok, #{
            token => #{
                google_token => Token, quota_project => Quota, usage_metric => usage_metric(Updated)
            },
            expires => Expiry,
            refresh => earlier(Expiry, 225000),
            source_state => #{
                type => google,
                config => Updated#{<<"quota_project_id">> => Quota},
                options => BaseOptions
            }
        }}
    catch
        throw:{auth_error, Error} -> Error;
        throw:unsupported -> failure(unsupported_option);
        _:_ -> failure(credential_provider_failed)
    end.

%% Select the credential usage label for the authentication request.
-spec usage_metric(account()) -> null | binary().
usage_metric(#{<<"type">> := <<"authorized_user">>}) ->
    <<"cred-type/u">>;
usage_metric(#{<<"type">> := <<"compute_engine">>}) ->
    <<"cred-type/mds">>;
usage_metric(#{<<"type">> := <<"impersonated_service_account">>}) ->
    <<"cred-type/imp">>;
usage_metric(#{<<"type">> := <<"service_account">>} = Config) ->
    case maps:get(<<"universe_domain">>, Config, <<"googleapis.com">>) of
        <<"googleapis.com">> -> <<"cred-type/sa">>;
        _ -> <<"cred-type/jwt">>
    end;
usage_metric(_) ->
    null.

%% Reuse the selected source when the descriptor still matches.
-spec selected(map(), map()) -> {map(), transport_options()}.
selected(_, #{type := google, config := Config, options := Options}) ->
    {Config, Options};
selected(#{type := google_credentials, credentials := Descriptor}, _) ->
    true = maps:keys(Descriptor) -- [file, info, tls, trust_env, proxy] =:= [],
    true = maps:is_key(file, Descriptor) =/= maps:is_key(info, Descriptor),
    Config =
        case Descriptor of
            #{file := Path} ->
                credential_config(read(Path));
            #{info := Given} when is_map(Given) ->
                credential_config(Given#{<<"scopes">> => [?SCOPE]})
        end,
    {Config, maps:with([tls, trust_env, proxy], Descriptor)};
selected(#{type := google_default}, _) ->
    case os:getenv("GOOGLE_APPLICATION_CREDENTIALS") of
        false ->
            Directory =
                case os:getenv("CLOUDSDK_CONFIG") of
                    false -> filename:join([os:getenv("HOME"), ".config", "gcloud"]);
                    Descriptor -> Descriptor
                end,
            Path = filename:join(Directory, "application_default_credentials.json"),
            case filelib:is_regular(Path) of
                true -> {(credential_config(read(Path)))#{adc_lookup => true}, #{}};
                false -> {#{<<"type">> => <<"compute_engine">>, <<"scopes">> => [?SCOPE]}, #{}}
            end;
        File ->
            {(credential_config(read(File)))#{adc_lookup => true}, #{}}
    end.

%% Read and decode a credential document without returning its contents in errors.
-spec read(file:filename_all()) -> #{binary() => openai_request:json_value()}.
read(Path) ->
    {ok, Bytes} = file:read_file(Path),
    Config = json:decode(Bytes),
    true = is_map(Config),
    Config#{<<"scopes">> => [?SCOPE]}.

%% Extract the configuration needed to refresh the selected credential.
-spec credential_config(#{binary() => term()}) -> map().
credential_config(Config) ->
    true = lists:all(fun is_binary/1, maps:keys(Config)),
    _ =
        case maps:get(<<"type">>, Config, null) of
            <<"impersonated_service_account">> ->
                Nested = maps:get(<<"source_credentials">>, Config),
                true = lists:member(maps:get(<<"type">>, Nested, null), [
                    <<"authorized_user">>,
                    <<"service_account">>,
                    <<"external_account_authorized_user">>
                ]),
                _ = credential_config(Nested);
            _ ->
                ok
        end,
    case
        lists:member(maps:get(<<"type">>, Config, null), [
            <<"authorized_user">>,
            <<"service_account">>,
            <<"external_account">>,
            <<"external_account_authorized_user">>,
            <<"impersonated_service_account">>,
            <<"gdch_service_account">>
        ])
    of
        true -> Config;
        false -> throw(unsupported)
    end.

%% Combine source selection with transport options for refresh.
-spec selected_options(selected_refresh(), map()) -> selected_refresh().
selected_options(#{source_snapshot := Snapshot, source_nested := true} = Options, Config) ->
    Parent = maps:get(config, Snapshot),
    Options#{source_snapshot := Snapshot#{config := Parent#{<<"source_credentials">> := Config}}};
selected_options(#{source_snapshot := Snapshot} = Options, Config) ->
    Options#{source_snapshot := Snapshot#{config := Config}}.

%% Publish the resolved source for subsequent refresh attempts.
-spec publish_selection(selected_refresh()) -> ok.
publish_selection(#{source_ready := true, source_snapshot := Snapshot} = Options) ->
    openai_auth_cache:publish(maps:get(source_sink, Options, undefined), Snapshot);
publish_selection(_) ->
    ok.

%% Resolve credentials embedded in an impersonation configuration.
-spec nested_credentials(map(), map(), auth_scope()) -> {binary(), number() | infinity, map()}.
nested_credentials(Config, Options, #{target := Target, view := View, phases := Phases}) ->
    case Config of
        #{nested_token := Token, nested_expiry := Expiry} when Expiry =:= infinity ->
            {Token, Expiry, Config};
        #{nested_token := Token, nested_expiry := Expiry} ->
            case Expiry - erlang:monotonic_time(millisecond) > 225000 of
                true ->
                    {Token, Expiry, Config};
                false ->
                    nested_refresh(Config, Options, #{
                        target => Target, view => View, phases => Phases
                    })
            end;
        _ ->
            nested_refresh(Config, Options, #{target => Target, view => View, phases => Phases})
    end.

%% Refresh the nested source before requesting an impersonated token.
-spec nested_refresh(map(), map(), auth_scope()) -> {binary(), number() | infinity, map()}.
nested_refresh(Config, Options, #{target := Target, view := View, phases := Phases}) ->
    Nested = selected_options(Options#{source_nested => true}, Config),
    {Token, Expiry, Updated} = credentials(Config, Nested, #{
        target => Target, view => View, phases => Phases
    }),
    {Token, Expiry, Updated#{nested_token => Token, nested_expiry => Expiry}}.

%% Determine whether project discovery is needed on first use.
-spec initial_project_lookup(account()) -> null | binary().
initial_project_lookup(#{<<"type">> := <<"external_account">>, adc_lookup := true} = Config) ->
    Number =
        case
            re:run(maps:get(<<"audience">>, Config, <<>>), <<"(?:^|/)projects/([^/]+)">>, [
                {capture, [1], binary}
            ])
        of
            {match, [ProjectNumber]} -> ProjectNumber;
            nomatch -> maps:get(<<"workforce_pool_user_project">>, Config, null)
        end,
    case maps:get(adc_checked, Config, false) orelse Number =:= null orelse Number =:= <<>> of
        true ->
            null;
        false ->
            Domain = maps:get(<<"universe_domain">>, Config, <<"googleapis.com">>),
            <<"https://cloudresourcemanager.", Domain/binary, "/v1/projects/", Number/binary>>
    end;
initial_project_lookup(_) ->
    null.

%% Attempt project discovery while retaining usable credentials.
-spec optional_project(project_lookup(), map(), auth_scope()) -> ok.
optional_project(#{url := URL, headers := Headers}, Options, #{
    target := Target, view := View, phases := Phases
}) ->
    {ok, Client} = openai_client:auth_transport(Target, View, URL, Options),
    case
        openai_http:request(
            Client,
            #{
                ref => make_ref(),
                method => get,
                path => URL,
                security => #{},
                headers => Headers
            },
            #{
                timeout => Phases,
                total_timeout_ms => null,
                max_retries => 0,
                follow_redirects => true
            }
        )
    of
        {ok, #{body := Body}} ->
            _ = json:decode(Body),
            ok;
        Error ->
            throw({auth_error, Error})
    end.

%% Dispatch according to the credential document's type.
-spec credentials(map(), map(), auth_scope()) -> {binary(), number() | infinity, map()}.
credentials(#{<<"type">> := <<"authorized_user">>} = Config, Options, #{
    target := Target, view := View, phases := Phases
}) ->
    case cached_user(Config) of
        {ok, Token, Expiry} ->
            {Token, Expiry, Config};
        absent ->
            authorized_refresh(Config, Options, #{target => Target, view => View, phases => Phases})
    end;
credentials(#{<<"type">> := <<"compute_engine">>} = Config, Options, #{
    target := Target, view := View, phases := Phases
}) ->
    compute_engine(Config, Options, #{target => Target, view => View, phases => Phases});
credentials(
    #{<<"type">> := <<"service_account">>, <<"universe_domain">> := Domain} = Config, _, #{
        target := _, view := _, phases := _
    }
) when
    Domain =/= <<"googleapis.com">>
->
    Email = required(<<"client_email">>, Config),
    Now = erlang:system_time(second),
    Token = jwt(
        #{
            <<"iss">> => Email,
            <<"sub">> => Email,
            <<"iat">> => Now,
            <<"exp">> => Now + 3600,
            <<"scope">> => scope(Config)
        },
        Config,
        rsa
    ),
    {Token, erlang:monotonic_time(millisecond) + 3600000, Config};
credentials(#{<<"type">> := <<"service_account">>} = Config, Options, #{
    target := Target, view := View, phases := Phases
}) ->
    service_account(Config, Options, #{target => Target, view => View, phases => Phases});
credentials(#{<<"type">> := <<"external_account_authorized_user">>} = Config, Options, #{
    target := Target, view := View, phases := Phases
}) ->
    external_user(Config, Options, #{target => Target, view => View, phases => Phases});
credentials(#{<<"type">> := <<"impersonated_service_account">>} = Config, Options, #{
    target := Target, view := View, phases := Phases
}) ->
    validate_impersonation(Config),
    Source = maps:get(<<"source_credentials">>, Config),
    true = lists:member(maps:get(<<"type">>, Source, null), [
        <<"authorized_user">>, <<"service_account">>, <<"external_account_authorized_user">>
    ]),
    Scoped =
        case maps:get(<<"type">>, Source) of
            <<"authorized_user">> -> Source;
            _ -> Source#{<<"scopes">> => [<<"https://www.googleapis.com/auth/iam">>]}
        end,
    {Access, _, Updated} = nested_credentials(Scoped, Options, #{
        target => Target, view => View, phases => Phases
    }),
    Parent = Config#{<<"source_credentials">> := Updated},
    NextOptions = selected_options(Options, Parent),
    publish_selection(NextOptions),
    impersonate(Parent, Access, NextOptions, #{target => Target, view => View, phases => Phases});
credentials(#{<<"type">> := <<"external_account">>} = Config, Options, #{
    target := Target, view := View, phases := Phases
}) ->
    external_account(Config, Options, #{target => Target, view => View, phases => Phases});
credentials(#{<<"type">> := <<"gdch_service_account">>} = Config, Options, #{
    target := Target, view := View, phases := Phases
}) ->
    gdch(Config, Options, #{target => Target, view => View, phases => Phases});
credentials(_, _, #{target := _, view := _, phases := _}) ->
    throw(unsupported).

%% Acquire a compute identity using the metadata service.
-spec compute_engine(account(), selected_refresh(), auth_scope()) ->
    {binary(), integer() | infinity, map()}.
compute_engine(Config, Options, #{target := Target, view := View, phases := Phases}) ->
    true = env("NO_GCE_CHECK", <<>>) =/= <<"true">>,
    %% These overrides cannot widen the SDK's narrow metadata peer allowlist.
    lists:foreach(
        fun(Name) ->
            case os:getenv(Name) of
                false -> ok;
                Value when Value =:= "metadata.google.internal"; Value =:= "169.254.169.254" -> ok;
                _ -> throw(unsupported)
            end
        end,
        ["GCE_METADATA_HOST", "GCE_METADATA_ROOT", "GCE_METADATA_IP"]
    ),
    Source = metadata_tls(Options#{kind => gcp_adc, timeout => Phases}),
    Headers = [{<<"Metadata-Flavor">>, <<"Google">>}],
    _ =
        case maps:get(metadata_selected, Config, false) of
            false ->
                Ping = metadata_fetch(
                    Source#{metadata_ping => true},
                    #{url => <<"http://169.254.169.254/">>, headers => Headers, query => []},
                    #{target => Target, view => View}
                ),
                Detected =
                    case Ping of
                        {ok, #{status := 200, headers := PingHeaders}} ->
                            proplists:get_value(<<"metadata-flavor">>, PingHeaders) =:=
                                <<"Google">>;
                        _ ->
                            false
                    end,
                true = Detected orelse gce_residency(Source),
                {ok, _} = metadata_fetch(
                    Source,
                    #{
                        url =>
                            <<"http://metadata.google.internal/computeMetadata/v1/project/project-id">>,
                        headers => Headers,
                        query => []
                    },
                    #{target => Target, view => View}
                );
            true ->
                ok
        end,
    Root =
        <<"http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/">>,
    InfoURL =
        <<"http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/",
            (maps:get(metadata_email, Config, <<"default">>))/binary, "/">>,
    MetadataOptions = selected_options(Options, Config#{metadata_selected => true}),
    publish_selection(MetadataOptions),
    {ok, #{status := 200, body := InfoBody}} = metadata_fetch(
        Source, #{url => InfoURL, headers => Headers, query => [{<<"recursive">>, <<"true">>}]}, #{
            target => Target, view => View
        }
    ),
    #{<<"email">> := Email} = json:decode(InfoBody),
    Scopes = maps:get(<<"scopes">>, Config),
    publish_selection(
        selected_options(Options, Config#{metadata_selected => true, metadata_email => Email})
    ),
    {TokenSource, TokenHeaders} = agent_request(Source, Headers),
    {ok, #{status := 200, body := TokenBody}} = metadata_fetch(
        TokenSource,
        #{
            url => <<Root/binary, "token">>,
            headers => TokenHeaders,
            query => [{<<"scopes">>, iolist_to_binary(lists:join(<<",">>, Scopes))}]
        },
        #{target => Target, view => View}
    ),
    token(json:decode(TokenBody), Config#{metadata_selected => true, metadata_email => Email}).

%% Apply runtime-bound token settings to the metadata request.
-spec agent_request(metadata_options(), openai_request:headers()) ->
    {metadata_options(), openai_request:headers()}.
agent_request(Source, Headers) ->
    Enabled0 = string:trim(env("GOOGLE_API_ENABLE_RUNTIME_BOUND_TOKEN", <<>>)),
    Enabled =
        case Enabled0 of
            <<>> -> env("GOOGLE_API_PREVENT_AGENT_TOKEN_SHARING_FOR_GCP_SERVICES", <<"true">>);
            _ -> Enabled0
        end,
    CertOption =
        case env("GOOGLE_API_USE_CLIENT_CERTIFICATE", <<>>) of
            <<>> -> env("CLOUDSDK_CONTEXT_AWARE_USE_CLIENT_CERTIFICATE", <<>>);
            Value -> Value
        end,
    Allowed =
        string:lowercase(string:trim(Enabled)) =/= <<"false">> andalso
            (CertOption =:= <<>> orelse string:lowercase(CertOption) =:= <<"true">>),
    case Allowed andalso agent_certificate() of
        false ->
            {Source, Headers};
        {ok, Chain} ->
            {
                Source#{
                    method => post,
                    body => iolist_to_binary(json:encode(#{<<"certificate_chain">> => Chain}))
                },
                [{<<"Content-Type">>, <<"application/json">>} | Headers]
            }
    end.

%% Locate the agent certificate required for a bound token.
-spec agent_certificate() -> false | {ok, binary()}.
agent_certificate() ->
    try
        Path =
            case nonempty_env("GOOGLE_API_CERTIFICATE_CONFIG") of
                null ->
                    true =
                        nonempty_env("CLOUDSDK_CONTEXT_AWARE_CERTIFICATE_CONFIG_FILE_PATH") =:=
                            null,
                    false = filelib:is_regular(
                        filename:join(cloud_directory(), "certificate_config.json")
                    ),
                    "/var/run/secrets/workload-spiffe-credentials/x509.credential-bundle.private-key.pem";
                ConfigPath ->
                    agent_path(ConfigPath, lists:duplicate(50, 100) ++ lists:duplicate(50, 500))
            end,
        {ok, Bytes} = file:read_file(Path),
        {match, Matches} = re:run(
            Bytes,
            <<"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----">>,
            [global, dotall, {capture, first, binary}]
        ),
        Blocks = [Block || [Block] <- Matches],
        true = length(binary:matches(Bytes, <<"-----BEGIN CERTIFICATE-----">>)) =:= length(Blocks),
        true = length(binary:matches(Bytes, <<"-----END CERTIFICATE-----">>)) =:= length(Blocks),
        Chain = iolist_to_binary(lists:join(<<"\n">>, Blocks) ++ [<<"\n">>]),
        [Leaf | _] = [
            public_key:pkix_decode_cert(Der, otp)
         || {'Certificate', Der, _} <- public_key:pem_decode(Chain)
        ],
        #'OTPCertificate'{tbsCertificate = #'OTPTBSCertificate'{extensions = Extensions}} = Leaf,
        URIs = lists:append([
            Names
         || #'Extension'{extnID = ?'id-ce-subjectAltName', extnValue = Names} <- Extensions
        ]),
        true = lists:any(
            fun
                ({uniformResourceIdentifier, URI}) ->
                    case uri_string:parse(URI) of
                        #{scheme := "spiffe", host := Host} ->
                            re:run(
                                Host,
                                "\\Aagents(?:-nonprod)?\\.global\\.(?:org|proj)-[0-9]+\\.system\\.id\\.goog\\z",
                                [{capture, none}]
                            ) =:= match;
                        _ ->
                            false
                    end;
                (_) ->
                    false
            end,
            URIs
        ),
        {ok, Chain}
    catch
        _:_ -> false
    end.

%% Resolve an agent file under the selected directory.
-spec agent_path(file:filename_all(), [non_neg_integer()]) -> file:filename_all().
agent_path(_, []) ->
    error(agent_certificate_not_ready);
agent_path(ConfigPath, [Delay | Rest]) ->
    try
        #{<<"cert_configs">> := #{<<"workload">> := #{<<"cert_path">> := Path}}} = read(ConfigPath),
        case filelib:is_regular(Path) andalso filelib:file_size(Path) > 0 of
            true ->
                Path;
            false ->
                true = agent_directory(ConfigPath) andalso agent_directory(Path),
                receive
                after Delay -> agent_path(ConfigPath, Rest)
                end
        end
    catch
        error:{badmatch, {error, enoent}} ->
            true = agent_directory(ConfigPath),
            receive
            after Delay -> agent_path(ConfigPath, Rest)
            end
    end.

%% Select the directory for runtime-bound credentials.
-spec agent_directory(file:filename_all()) -> boolean().
agent_directory(Path) ->
    Absolute = filename:split(filename:absname(Path)),
    Root = filename:split("/var/run/secrets/workload-spiffe-credentials"),
    case lists:prefix(Root, Absolute) of
        false ->
            false;
        true ->
            filelib:safe_relative_path(
                filename:join(lists:nthtail(length(Root), Absolute)),
                "/var/run/secrets/workload-spiffe-credentials"
            ) =/= unsafe
    end.

%% Read an environment setting or use its supplied default.
-spec env(nonempty_list($A..$Z | $_ | $0..$9), binary()) ->
    binary() | {error | incomplete, binary(), unicode:chardata()}.
env(Name, Default) ->
    case os:getenv(Name) of
        false -> Default;
        Value -> unicode:characters_to_binary(Value)
    end.

%% Select TLS options for the metadata endpoint.
-spec metadata_tls(metadata_options()) -> metadata_options().
metadata_tls(Options) ->
    Mode = string:lowercase(
        case os:getenv("GCE_METADATA_MTLS_MODE") of
            false -> "none";
            EnvValue -> EnvValue
        end
    ),
    true = lists:member(Mode, ["none", "default", "strict"]),
    {CA, Combined} = metadata_files(Options),
    Exists = filelib:is_regular(CA) andalso filelib:is_regular(Combined),
    case {Mode, Exists} of
        {"none", _} ->
            maps:remove(tls, Options);
        {"default", false} ->
            maps:remove(tls, Options);
        {_, true} ->
            Options#{
                mds_mtls => true,
                mds_fallback => Mode =:= "default",
                tls => #{
                    cacertfile => list_to_binary(CA),
                    certfile => list_to_binary(Combined),
                    keyfile => list_to_binary(Combined)
                }
            };
        {"strict", false} ->
            error(metadata_certificates_unavailable)
    end.

%% Begin a metadata fetch with the configured retry limit.
-spec metadata_fetch(map(), metadata_request(), auth_owner()) -> openai_http:result().
metadata_fetch(Source, #{url := URL, headers := Headers, query := Query}, #{
    target := Target, view := View
}) ->
    Count =
        case maps:get(metadata_ping, Source, false) of
            true ->
                try
                    binary_to_integer(env("GCE_METADATA_DETECT_RETRIES", <<"3">>))
                catch
                    _:_ -> 3
                end;
            false ->
                5
        end,
    metadata_fetch(
        Source,
        #{url => URL, headers => Headers, query => Query},
        #{target => Target, view => View},
        #{remaining_attempts => Count, attempts_taken => 0}
    ).

%% Continue metadata attempts within the original timeout budget.
-spec metadata_fetch(map(), metadata_request(), auth_owner(), metadata_retry()) ->
    openai_http:result().
metadata_fetch(_, #{url := _, headers := _, query := _}, #{target := _, view := _}, #{
    remaining_attempts := Count, attempts_taken := _
}) when Count =< 0 ->
    failure(credential_provider_failed);
metadata_fetch(
    Source, #{url := URL, headers := Headers, query := Query}, #{target := Target, view := View}, #{
        remaining_attempts := Count, attempts_taken := Attempt
    }
) ->
    Actual =
        case maps:get(mds_mtls, Source, false) of
            true ->
                URI = uri_string:parse(URL),
                uri_string:recompose(URI#{
                    scheme := <<"https">>, host := <<"metadata.google.internal">>
                });
            false ->
                URL
        end,
    Result = openai_metadata:fetch(Source, #{url => Actual, headers => Headers, query => Query}, #{
        target => Target, view => View
    }),
    Current =
        case {maps:get(mds_fallback, Source, false), Result} of
            {true, {ok, #{status := Status}}} when Status >= 400 ->
                openai_metadata:fetch(
                    maps:remove(tls, Source), #{url => URL, headers => Headers, query => Query}, #{
                        target => Target, view => View
                    }
                );
            {true, {error, #{kind := Kind}}} when Kind =:= connection_error; Kind =:= timeout ->
                openai_metadata:fetch(
                    maps:remove(tls, Source), #{url => URL, headers => Headers, query => Query}, #{
                        target => Target, view => View
                    }
                );
            _ ->
                Result
        end,
    Retry =
        case Current of
            {error, #{kind := Key}} ->
                Key =:= connection_error orelse Key =:= timeout;
            {ok, #{status := Status0}} ->
                not maps:get(metadata_ping, Source, false) andalso
                    lists:member(Status0, [500, 503, 504, 408, 429])
        end,
    case Retry andalso Count > 1 of
        true ->
            Delay = ceil(math:pow(2, Attempt) * (0.9 + 0.2 * rand:uniform()) * 1000),
            receive
            after Delay ->
                metadata_fetch(
                    Source,
                    #{url => URL, headers => Headers, query => Query},
                    #{target => Target, view => View},
                    #{remaining_attempts => Count - 1, attempts_taken => Attempt + 1}
                )
            end;
        false ->
            Current
    end.

%% Identify the standard metadata certificate locations.
-spec default_metadata_files() -> {nonempty_list(1..127), nonempty_list(1..127)}.
default_metadata_files() ->
    case os:type() of
        {win32, _} ->
            {"C:/ProgramData/Google/ComputeEngine/mds-mtls-root.crt",
                "C:/ProgramData/Google/ComputeEngine/mds-mtls-client.key"};
        _ ->
            {"/run/google-mds-mtls/root.crt", "/run/google-mds-mtls/client.key"}
    end.

-ifdef(TEST).

%% Apply test defaults and local metadata fixtures to the request options.
-spec test_options(map(), transport_options()) -> transport_options().
test_options(Source, Options) ->
    maps:merge(
        maps:merge(Options, maps:get(test_default_options, Source, #{})),
        maps:with([test_peer, test_mds_files, test_dmi_file, test_gke_bundle], Source)
    ).

%% Choose fixture paths for the metadata certificate and key.
-spec metadata_files(metadata_options()) -> {file:filename_all(), file:filename_all()}.
metadata_files(Options) ->
    maps:get(test_mds_files, Options, default_metadata_files()).

%% Read the product name from the selected DMI fixture.
-spec gce_residency(metadata_options()) -> boolean().
gce_residency(Source) ->
    gce_product(maps:get(test_dmi_file, Source, "/sys/class/dmi/id/product_name")).

%% Resolve the test override for the GKE trust bundle.
-spec gke_bundle(selected_refresh()) -> file:filename_all().
gke_bundle(Options) ->
    maps:get(
        test_gke_bundle,
        Options,
        <<"/var/run/secrets/workload-spiffe-credentials/x509.credential-bundle.private-key.pem">>
    ).

-else.

%% Keep the production request options unchanged.
-spec test_options(map(), Options) -> Options.
test_options(_, Options) ->
    Options.

%% Select certificate paths for the detected runtime.
-spec metadata_files(metadata_options()) -> {file:filename_all(), file:filename_all()}.
metadata_files(_) ->
    default_metadata_files().

%% Check whether the host advertises Compute Engine residency.
-spec gce_residency(metadata_options()) -> boolean().
gce_residency(_) ->
    case os:type() of
        {unix, linux} -> gce_product("/sys/class/dmi/id/product_name");
        _ -> false
    end.

%% Locate the managed Kubernetes certificate bundle.
-spec gke_bundle(selected_refresh()) -> file:filename_all().
gke_bundle(_) ->
    <<"/var/run/secrets/workload-spiffe-credentials/x509.credential-bundle.private-key.pem">>.

-endif.

%% Check the product identifier exposed by the compute host.
-spec gce_product(nonempty_string()) -> boolean().
gce_product(File) ->
    case file:read_file(File) of
        {ok, Bytes} ->
            case string:trim(Bytes) of
                <<"Google", _/binary>> -> true;
                _ -> false
            end;
        _ ->
            false
    end.

%% Reuse the user token only while it is valid.
-spec cached_user(account()) -> absent | {ok, binary(), integer()}.
cached_user(#{<<"token">> := Token, <<"expiry">> := Time}) when is_binary(Token), is_binary(Time) ->
    Expiry = calendar:rfc3339_to_system_time(binary_to_list(Time), [{unit, millisecond}]),
    Remaining = Expiry - erlang:system_time(millisecond),
    case Remaining > 225000 of
        true -> {ok, checked_token(Token), erlang:monotonic_time(millisecond) + Remaining};
        false -> absent
    end;
cached_user(_) ->
    absent.

%% Exchange an authorized user's refresh token for access credentials.
-spec authorized_refresh(map(), selected_refresh(), auth_scope()) ->
    {binary(), integer() | infinity, map()}.
authorized_refresh(Config, Options, #{target := Target, view := View, phases := Phases}) ->
    %% google-auth intentionally uses the standard OAuth endpoint for this type,
    %% ignoring an arbitrary token_uri in the ADC file.
    Fields =
        [
            {<<"grant_type">>, <<"refresh_token">>},
            {<<"client_id">>, required(<<"client_id">>, Config)},
            {<<"client_secret">>, required(<<"client_secret">>, Config)},
            {<<"refresh_token">>, required(<<"refresh_token">>, Config)}
        ] ++
            case scope(Config) of
                null -> [];
                <<>> -> [];
                SC -> [{<<"scope">>, SC}]
            end ++
            case maps:find(<<"rapt_token">>, Config) of
                error -> [];
                {ok, RAPT} -> [{<<"rapt">>, RAPT}]
            end,
    Data = post(#{url => ?TOKEN, fields => Fields}, Options#{oauth_retry => true}, #{
        target => Target, view => View, phases => Phases
    }),
    token(Data, Config).

%% Sign the service account assertion and request an access token.
-spec service_account(map(), selected_refresh(), auth_scope()) ->
    {binary(), integer() | infinity, map()}.
service_account(Config, Options, #{target := Target, view := View, phases := Phases}) ->
    Email = required(<<"client_email">>, Config),
    URL = required(<<"token_uri">>, Config),
    Now = erlang:system_time(second),
    Claims = #{
        <<"iss">> => Email,
        <<"aud">> => ?TOKEN,
        <<"iat">> => Now,
        <<"exp">> => Now + 3600,
        <<"scope">> => scope(Config)
    },
    JWT = jwt(Claims, Config, rsa),
    Data = post(
        #{
            url => URL,
            fields => [
                {<<"grant_type">>, <<"urn:ietf:params:oauth:grant-type:jwt-bearer">>},
                {<<"assertion">>, JWT}
            ]
        },
        Options#{oauth_retry => true},
        #{target => Target, view => View, phases => Phases}
    ),
    token(Data, Config).

%% Refresh an external authorized user's credentials.
-spec external_user(map(), selected_refresh(), auth_scope()) ->
    {binary(), integer() | infinity, map()}.
external_user(Config, Options, #{target := Target, view := View, phases := Phases}) ->
    URL = required(<<"token_url">>, Config),
    ID = required(<<"client_id">>, Config),
    Secret = required(<<"client_secret">>, Config),
    Basic = <<"Basic ", (base64:encode(<<ID/binary, ":", Secret/binary>>))/binary>>,
    Data = post(
        #{
            url => URL,
            fields => [
                {<<"grant_type">>, <<"refresh_token">>},
                {<<"refresh_token">>, required(<<"refresh_token">>, Config)}
            ]
        },
        Options#{headers => [{<<"authorization">>, Basic}]},
        #{target => Target, view => View, phases => Phases}
    ),
    token(Data, Config).

%% Resolve the subject token for an external account.
-spec external_account(map(), selected_refresh(), auth_scope()) ->
    {binary(), integer() | infinity, map()}.
external_account(
    #{sts_token := Token, sts_expiry := Expires, <<"service_account_impersonation_url">> := _} =
        Config,
    RefreshOptions,
    #{target := Target, view := View, phases := Phases}
) ->
    case Expires =:= infinity orelse Expires - erlang:monotonic_time(millisecond) > 225000 of
        true ->
            CredentialSource = maps:get(<<"credential_source">>, Config),
            Options =
                case maps:find(<<"certificate">>, CredentialSource) of
                    {ok, Certificate} ->
                        {_, WithCertificate} = certificate_subject(Certificate, RefreshOptions),
                        WithCertificate;
                    error ->
                        RefreshOptions
                end,
            impersonate(Config, Token, Options, #{target => Target, view => View, phases => Phases});
        false ->
            external_exchange(Config, RefreshOptions, #{
                target => Target, view => View, phases => Phases
            })
    end;
external_account(Config, Options, #{target := Target, view := View, phases := Phases}) ->
    external_exchange(Config, Options, #{target => Target, view => View, phases => Phases}).

%% Exchange the external subject for Google access credentials.
-spec external_exchange(map(), selected_refresh(), auth_scope()) ->
    {binary(), integer() | infinity, map()}.
external_exchange(Config, Options, #{target := Target, view := View, phases := Phases}) ->
    case maps:is_key(<<"service_account_impersonation_url">>, Config) of
        true -> validate_impersonation(Config);
        false -> ok
    end,
    Source = maps:get(<<"credential_source">>, Config),
    true =
        length([
            Key
         || Key <- [
                <<"file">>, <<"url">>, <<"certificate">>, <<"executable">>, <<"environment_id">>
            ],
            maps:get(Key, Source, null) =/= null
        ]) =:= 1,
    {Subject, ExchangeOptions} =
        case maps:find(<<"certificate">>, Source) of
            {ok, Certificate} ->
                certificate_subject(Certificate, Options);
            error ->
                SelectedSubject =
                    case maps:is_key(<<"environment_id">>, Source) of
                        true ->
                            Now = erlang:system_time(second),
                            Date = calendar:system_time_to_rfc3339(Now, [
                                {unit, second}, {offset, "Z"}
                            ]),
                            Timestamp = binary:replace(
                                binary:replace(list_to_binary(Date), <<"-">>, <<>>, [global]),
                                <<":">>,
                                <<>>,
                                [global]
                            ),
                            openai_google_aws:subject(
                                Source, required(<<"audience">>, Config), Options, #{
                                    target => Target,
                                    view => View,
                                    phases => Phases,
                                    signing_timestamp => Timestamp
                                }
                            );
                        false ->
                            subject(Source, Options, #{
                                target => Target, view => View, phases => Phases
                            })
                    end,
                {SelectedSubject, Options}
        end,
    Audience = required(<<"audience">>, Config),
    Fields0 = [
        {<<"grant_type">>, <<"urn:ietf:params:oauth:grant-type:token-exchange">>},
        {<<"requested_token_type">>, <<"urn:ietf:params:oauth:token-type:access_token">>},
        {<<"subject_token_type">>, required(<<"subject_token_type">>, Config)},
        {<<"subject_token">>, Subject},
        {<<"audience">>, Audience},
        {<<"scope">>,
            case maps:is_key(<<"service_account_impersonation_url">>, Config) of
                true -> <<"https://www.googleapis.com/auth/iam">>;
                false -> scope(Config)
            end}
    ],
    {ExtraFields, AuthOptions} =
        case maps:get(<<"client_id">>, Config, null) of
            ID when is_binary(ID), ID =/= <<>> ->
                Secret =
                    case maps:get(<<"client_secret">>, Config, null) of
                        null -> <<>>;
                        Value -> Value
                    end,
                Basic = <<"Basic ", (base64:encode(<<ID/binary, ":", Secret/binary>>))/binary>>,
                {[], ExchangeOptions#{headers => [{<<"Authorization">>, Basic}]}};
            _ ->
                Extra =
                    case maps:get(<<"workforce_pool_user_project">>, Config, null) of
                        null ->
                            [];
                        <<>> ->
                            [];
                        Project ->
                            [
                                {<<"options">>,
                                    iolist_to_binary(json:encode(#{<<"userProject">> => Project}))}
                            ]
                    end,
                {Extra, ExchangeOptions}
        end,
    Fields = [
        {Key, Value}
     || {Key, Value} <- Fields0 ++ ExtraFields, Value =/= null, Value =/= <<>>
    ],
    Data = post(#{url => required(<<"token_url">>, Config), fields => Fields}, AuthOptions, #{
        target => Target, view => View, phases => Phases
    }),
    {Access, Expiry, Updated} = token(Data, Config),
    case maps:is_key(<<"service_account_impersonation_url">>, Config) of
        true ->
            Cached = Updated#{sts_token => Access, sts_expiry => Expiry},
            Following = selected_options(ExchangeOptions, Cached),
            publish_selection(Following),
            impersonate(Cached, Access, Following, #{
                target => Target, view => View, phases => Phases
            });
        false ->
            {Access, Expiry, Updated}
    end.

%% Use the configured distributed cloud identity to request a token.
-spec gdch(map(), selected_refresh(), auth_scope()) -> {binary(), integer() | infinity, map()}.
gdch(Config, Options, #{target := Target, view := View, phases := Phases}) ->
    <<"1">> = maps:get(<<"format_version">>, Config),
    _ = required(<<"private_key_id">>, Config),
    %% Vertex does not invent a GDCH audience; the unconfigured value is null.
    Audience = maps:get(<<"audience">>, Config, null),
    URL = required(<<"token_uri">>, Config),
    Name =
        <<"system:serviceaccount:", (required(<<"project">>, Config))/binary, ":",
            (required(<<"name">>, Config))/binary>>,
    Now = erlang:system_time(second),
    JWT = jwt(
        #{
            <<"iss">> => Name,
            <<"sub">> => Name,
            <<"aud">> => URL,
            <<"iat">> => Now,
            <<"exp">> => Now + 3600
        },
        Config,
        ec
    ),
    Data = request(
        #{
            method => post,
            url => URL,
            headers => [{<<"content-type">>, <<"application/json">>}],
            body => json:encode(#{
                <<"grant_type">> => <<"urn:ietf:params:oauth:grant-type:token-exchange">>,
                <<"audience">> => Audience,
                <<"requested_token_type">> => <<"urn:ietf:params:oauth:token-type:access_token">>,
                <<"subject_token">> => JWT,
                <<"subject_token_type">> => <<"urn:ietf:params:oauth:token-type:jwt">>
            })
        },
        case maps:get(<<"ca_cert_path">>, Config, null) of
            null -> Options#{oauth_retry => true};
            CAFile -> Options#{tls => #{cacertfile => CAFile}, oauth_retry => true}
        end,
        #{target => Target, view => View, phases => Phases}
    ),
    token(json:decode(Data), Config).

%% Validate the impersonation endpoint before sending credentials.
-spec validate_impersonation(account()) -> ok.
validate_impersonation(Config) ->
    URL = required(<<"service_account_impersonation_url">>, Config),
    {LastSlash, _} = lists:last(binary:matches(URL, <<"/">>)),
    {Action, _} = binary:match(URL, <<":generateAccessToken">>),
    true = LastSlash < Action,
    ok.

%% Request a scoped access token for the target principal.
-spec impersonate(map(), binary(), selected_refresh(), auth_scope()) ->
    {binary(), integer(), map()}.
impersonate(Config, Access, RefreshOptions, #{target := Target, view := View, phases := Phases}) ->
    URL = maps:get(<<"service_account_impersonation_url">>, Config),
    External = maps:get(<<"type">>, Config) =:= <<"external_account">>,
    Options =
        case External of
            true -> maps:get(<<"service_account_impersonation">>, Config, #{});
            false -> #{}
        end,
    Lifetime = maps:get(<<"token_lifetime_seconds">>, Options, 3600),
    Body = json:encode(#{
        <<"delegates">> =>
            case External of
                true -> null;
                false -> maps:get(<<"delegates">>, Config, null)
            end,
        <<"scope">> => [?SCOPE],
        <<"lifetime">> => <<(integer_to_binary(Lifetime))/binary, "s">>
    }),
    Bytes = request(
        #{
            method => post,
            url => URL,
            headers => [
                {<<"content-type">>, <<"application/json">>},
                {<<"authorization">>, <<"Bearer ", Access/binary>>}
            ],
            body => Body
        },
        RefreshOptions,
        #{target => Target, view => View, phases => Phases}
    ),
    #{<<"accessToken">> := Token, <<"expireTime">> := Time} = json:decode(Bytes),
    Expires = calendar:rfc3339_to_system_time(binary_to_list(Time), [{unit, millisecond}]),
    {
        checked_token(Token),
        erlang:monotonic_time(millisecond) + Expires - erlang:system_time(millisecond),
        Config
    }.

%% Select the configured source of the federation subject.
-spec subject(map(), map(), auth_scope()) -> binary().
subject(#{<<"executable">> := _}, _, #{target := _, view := _, phases := _}) ->
    %% Fail before process launch until the OS-child cleanup gate is resolved.
    throw(unsupported);
subject(#{<<"environment_id">> := _}, _, #{target := _, view := _, phases := _}) ->
    throw(unsupported);
subject(#{<<"file">> := Path} = CredentialSource, _, #{target := _, view := _, phases := _}) ->
    {ok, Bytes} = file:read_file(Path),
    subject_bytes(Bytes, CredentialSource);
subject(#{<<"url">> := URL} = CredentialSource, Options, #{
    target := Target, view := View, phases := Phases
}) ->
    Headers = maps:to_list(maps:get(<<"headers">>, CredentialSource, #{})),
    Bytes =
        case uri_string:parse(URL) of
            #{scheme := <<"http">>, host := Host} = URI ->
                Kind =
                    case {Host, maps:get(path, URI, <<>>)} of
                        {<<"169.254.169.254">>, <<"/computeMetadata/", _/binary>>} -> gcp;
                        {<<"169.254.169.254">>, _} -> azure;
                        {<<"metadata.google.internal">>, _} -> gcp;
                        _ -> throw(unsupported)
                    end,
                Allowed =
                    case Kind of
                        azure -> {<<"metadata">>, <<"true">>};
                        gcp -> {<<"metadata-flavor">>, <<"Google">>}
                    end,
                true = lists:all(
                    fun({Key, Value}) ->
                        {string:lowercase(Key), Value} =:= Allowed
                    end,
                    Headers
                ),
                Query = uri_string:dissect_query(maps:get(query, URI, <<>>)),
                CleanURL = uri_string:recompose(maps:remove(query, URI)),
                MetadataOptions = (maps:with([test_peer], Options))#{
                    kind => Kind, timeout => Phases
                },
                {ok, #{status := 200, body := Body}} = openai_metadata:fetch(
                    MetadataOptions, #{url => CleanURL, headers => Headers, query => Query}, #{
                        target => Target, view => View
                    }
                ),
                Body;
            _ ->
                request(
                    #{method => get, url => URL, headers => Headers, body => undefined}, Options, #{
                        target => Target, view => View, phases => Phases
                    }
                )
        end,
    subject_bytes(Bytes, CredentialSource);
subject(_, _, #{target := _, view := _, phases := _}) ->
    throw(unsupported).

%% Resolve the certificate-backed subject token.
-spec certificate_subject(map(), selected_refresh()) ->
    {binary(), #{resolved_tls := [ssl:tls_client_option()], atom() => term()}}.
certificate_subject(Certificate, Options) ->
    Explicit = maps:get(<<"certificate_config_location">>, Certificate, null),
    Default = maps:get(<<"use_default_certificate_config">>, Certificate, false),
    true = (Explicit =/= null andalso not Default) orelse (Explicit =:= null andalso Default),
    Path =
        case Explicit of
            null ->
                case nonempty_env("GOOGLE_API_CERTIFICATE_CONFIG") of
                    null ->
                        case nonempty_env("CLOUDSDK_CONTEXT_AWARE_CERTIFICATE_CONFIG_FILE_PATH") of
                            null -> filename:join(cloud_directory(), "certificate_config.json");
                            Context -> Context
                        end;
                    Environment ->
                        Environment
                end;
            Given ->
                Given
        end,
    {CertFile, KeyFile} = certificate_paths(Path, Default, Options),
    {Certs, Snapshot} = certificate_snapshot(CertFile, KeyFile, Options),
    [Leaf | _] = Certs,
    Trust =
        case maps:get(<<"trust_chain_path">>, Certificate, null) of
            null -> [];
            TrustFile -> certificates(TrustFile)
        end,
    Chain =
        case Trust of
            [] ->
                [Leaf];
            [Leaf | Rest] ->
                true = not lists:member(Leaf, Rest),
                [Leaf | Rest];
            [First | Rest] ->
                true = not lists:member(Leaf, Rest),
                [Leaf, First | Rest]
        end,
    %% Match Python json.dumps spacing inside the opaque subject-token string.
    Token = iolist_to_binary([
        "[", lists:join(", ", [json:encode(base64:encode(Der)) || Der <- Chain]), "]"
    ]),
    {Token, Options#{resolved_tls => Snapshot}}.

%% Capture a consistent certificate configuration for this exchange.
-spec certificate_snapshot(binary(), binary(), selected_refresh()) ->
    {[binary()], [{atom(), term()}]}.
certificate_snapshot(CertFile, KeyFile, Options) ->
    {ok, CertBytes} = file:read_file(CertFile),
    KeyBytes =
        case CertFile =:= KeyFile of
            true ->
                CertBytes;
            false ->
                {ok, PrivateKey} = file:read_file(KeyFile),
                PrivateKey
        end,
    Certs = [Der || {'Certificate', Der, _} <- public_key:pem_decode(CertBytes)],
    true = Certs =/= [],
    [Entry | _] = [
        PemEntry
     || {EntryType, _, _} = PemEntry <- public_key:pem_decode(KeyBytes),
        EntryType =:= 'ECPrivateKey' orelse EntryType =:= 'RSAPrivateKey' orelse
            EntryType =:= 'PrivateKeyInfo'
    ],
    Settings = maps:get(tls, Options, #{}),
    Key = public_key:pem_entry_decode(Entry, binary_to_list(maps:get(password, Settings, <<>>))),
    Type = element(1, Key),
    {ok, Trust} = openai_tls:resolve(
        maps:without([certfile, keyfile, password], Settings), maps:get(trust_env, Options, true)
    ),
    {Certs, [
        {certs_keys, [#{cert => Certs, key => {Type, public_key:der_encode(Type, Key)}}]} | Trust
    ]}.

%% Determine the certificate paths from configuration and environment.
-spec certificate_paths(file:filename_all(), term(), selected_refresh()) -> {binary(), binary()}.
certificate_paths(Path, Default, Options) ->
    Config =
        case filelib:is_regular(Path) of
            true -> read(Path);
            false -> #{}
        end,
    Workload = maps:get(<<"workload">>, maps:get(<<"cert_configs">>, Config, #{}), null),
    Home = filename:join(cloud_directory(), "certificate_config.json"),
    case Workload of
        WorkloadConfig when is_map(WorkloadConfig) ->
            {required(<<"cert_path">>, WorkloadConfig), required(<<"key_path">>, WorkloadConfig)};
        null when Default ->
            case Path =/= Home andalso filelib:is_regular(Home) of
                true ->
                    certificate_paths(Home, false, Options);
                false ->
                    true = not filelib:is_regular(Path),
                    true = nonempty_env("GOOGLE_API_CERTIFICATE_CONFIG") =:= null,
                    true =
                        nonempty_env("CLOUDSDK_CONTEXT_AWARE_CERTIFICATE_CONFIG_FILE_PATH") =:=
                            null,
                    Bundle = gke_bundle(Options),
                    true = filelib:is_regular(Bundle),
                    {Bundle, Bundle}
            end;
        _ ->
            error(certificate_configuration_unavailable)
    end.

%% Load certificate material for mutual TLS.
-spec certificates(file:filename_all()) -> [binary()].
certificates(Path) ->
    {ok, Bytes} = file:read_file(Path),
    [
        begin
            _ = public_key:pkix_decode_cert(Der, otp),
            Der
        end
     || {'Certificate', Der, _} <- public_key:pem_decode(Bytes)
    ].

%% Treat an empty environment variable as unset.
-spec nonempty_env(nonempty_list($A..$Z | $_ | $0..$9)) -> null | nonempty_string().
nonempty_env(Name) ->
    case os:getenv(Name) of
        false -> null;
        "" -> null;
        Value -> Value
    end.

%% Locate the application default credentials directory.
-spec cloud_directory() -> binary() | string().
cloud_directory() ->
    case os:getenv("CLOUDSDK_CONFIG") of
        false -> filename:join([os:getenv("HOME"), ".config", "gcloud"]);
        Directory -> Directory
    end.

%% Decode the subject source according to its declared format.
-spec subject_bytes(binary(), #{binary() => term()}) -> binary().
subject_bytes(Bytes, CredentialSource) ->
    Format = maps:get(<<"format">>, CredentialSource, #{}),
    case maps:get(<<"type">>, Format, <<"text">>) of
        <<"text">> ->
            checked_token(Bytes);
        <<"json">> ->
            checked_token(
                maps:get(maps:get(<<"subject_token_field_name">>, Format), json:decode(Bytes))
            )
    end.

%% Select the scopes requested by this credential.
-spec scope(account()) -> null | binary().
scope(Config) ->
    case maps:get(<<"scopes">>, Config, null) of
        null -> null;
        Scope when is_binary(Scope) -> Scope;
        Scopes when is_list(Scopes) -> iolist_to_binary(lists:join(<<" ">>, Scopes))
    end.

%% Extract the access token and expiration from the token response.
-spec token(#{binary() => openai_request:json_value()}, account()) ->
    {binary(), integer() | infinity, account()}.
token(#{<<"access_token">> := Token} = Data, Config) ->
    Expiry =
        case maps:get(<<"expires_in">>, Data, null) of
            null ->
                infinity;
            Value ->
                Seconds =
                    case Value of
                        ExpiryBytes when is_binary(ExpiryBytes) ->
                            binary_to_integer(string:trim(ExpiryBytes));
                        true ->
                            1;
                        false ->
                            0;
                        ExpiryNumber when is_number(ExpiryNumber) -> ExpiryNumber
                    end,
                erlang:monotonic_time(millisecond) + trunc(Seconds * 1000)
        end,
    Updated =
        case maps:find(<<"refresh_token">>, Data) of
            {ok, New} -> Config#{<<"refresh_token">> => New};
            error -> Config
        end,
    {checked_token(Token), Expiry, Updated}.

%% Reject missing or unusable access credentials.
-spec checked_token(binary()) -> binary().
checked_token(Token) ->
    true =
        is_binary(Token) andalso
            binary:match(Token, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch,
    Token.

%% Require a credential field without echoing its value.
-spec required(binary(), account()) -> binary().
required(Key, Config) ->
    Value = maps:get(Key, Config),
    true = is_binary(Value) andalso byte_size(Value) > 0,
    Value.

%% Bound the token lifetime by the earlier expiration.
-spec earlier(infinity | integer(), 225000) -> infinity | integer().
earlier(infinity, _) ->
    infinity;
earlier(Time, Buffer) ->
    Time - Buffer.

%% Submit a token request using the configured authentication transport.
-spec post(token_form(), map(), auth_scope()) -> openai_request:json_value().
post(#{url := URL, fields := Fields}, Options, #{target := Target, view := View, phases := Phases}) ->
    Bytes = request(
        #{
            method => post,
            url => URL,
            headers => [
                {<<"content-type">>, <<"application/x-www-form-urlencoded">>}
                | maps:get(headers, Options, [])
            ],
            body => uri_string:compose_query(Fields)
        },
        maps:remove(headers, Options),
        #{target => Target, view => View, phases => Phases}
    ),
    json:decode(Bytes).

%% Start the credential request with the original timeout budget.
-spec request(auth_http_request(), selected_refresh(), auth_scope()) -> binary().
request(#{method := Method, url := URL, headers := Headers, body := Body}, Options, #{
    target := Target, view := View, phases := Phases
}) ->
    request(
        #{method => Method, url => URL, headers => Headers, body => Body},
        Options,
        #{target => Target, view => View, phases => Phases},
        0
    ).

%% Execute the authentication exchange with the remaining retry budget.
-spec request(auth_http_request(), map(), auth_scope(), non_neg_integer()) -> binary().
request(
    #{method := Method, url := URL, headers := Headers, body := Body},
    Options,
    #{target := Target, view := View, phases := Phases},
    Attempt
) ->
    publish_selection(Options),
    case openai_client:auth_transport(Target, View, URL, Options#{redirect_limit => 30}) of
        {ok, Client} ->
            OriginalRequest = #{
                ref => make_ref(),
                method => Method,
                path => URL,
                security => #{},
                headers => Headers
            },
            Request =
                case Body of
                    undefined -> OriginalRequest;
                    _ -> OriginalRequest#{body => iolist_to_binary(Body)}
                end,
            case
                openai_http:request(Client, Request, #{
                    timeout => Phases,
                    total_timeout_ms => null,
                    max_retries => 0,
                    follow_redirects => true
                })
            of
                {ok, #{status := 200, body := Bytes}} ->
                    Bytes;
                {ok, #{status := Status, body := Bytes}} ->
                    case
                        maps:get(oauth_retry, Options, false) andalso Attempt < 2 andalso
                            oauth_retryable(Status, Bytes)
                    of
                        true ->
                            Delay = ceil(
                                math:pow(2, Attempt) * (0.9 + 0.2 * rand:uniform()) * 1000
                            ),
                            receive
                            after Delay ->
                                request(
                                    #{
                                        method => Method,
                                        url => URL,
                                        headers => Headers,
                                        body => Body
                                    },
                                    Options,
                                    #{target => Target, view => View, phases => Phases},
                                    Attempt + 1
                                )
                            end;
                        false ->
                            throw({auth_error, failure(credential_provider_failed)})
                    end;
                Error ->
                    throw({auth_error, Error})
            end;
        Error ->
            throw({auth_error, Error})
    end.

%% Check whether an OAuth failure is eligible for another attempt.
-spec oauth_retryable(100..599, binary()) -> boolean().
oauth_retryable(Status, _) when
    Status =:= 500; Status =:= 503; Status =:= 504; Status =:= 408; Status =:= 429
->
    true;
oauth_retryable(_, Bytes) ->
    try
        Data = json:decode(Bytes),
        Code = maps:get(<<"error">>, Data, <<>>),
        Desc = maps:get(<<"error_description">>, Data, <<>>),
        is_binary(Code) andalso is_binary(Desc) andalso
            lists:any(
                fun(Value) ->
                    lists:member(Value, [
                        <<"internal_failure">>, <<"server_error">>, <<"temporarily_unavailable">>
                    ])
                end,
                [Code, Desc]
            )
    catch
        _:_ -> false
    end.

%% Serialize and sign the claims used in the token exchange.
-spec jwt(#{binary() => null | binary() | integer()}, account(), ec | rsa) -> nonempty_binary().
jwt(Claims, Config, Algorithm) ->
    Alg =
        case Algorithm of
            rsa -> <<"RS256">>;
            ec -> <<"ES256">>
        end,
    BaseHeader = #{<<"typ">> => <<"JWT">>, <<"alg">> => Alg},
    Header =
        case maps:find(<<"private_key_id">>, Config) of
            {ok, ID} -> BaseHeader#{<<"kid">> => ID};
            error -> BaseHeader
        end,
    Bytes = <<(b64(json:encode(Header)))/binary, ".", (b64(json:encode(Claims)))/binary>>,
    [Entry | _] = public_key:pem_decode(required(<<"private_key">>, Config)),
    Key = public_key:pem_entry_decode(Entry),
    Signature0 = public_key:sign(Bytes, sha256, Key),
    Signature =
        case Algorithm of
            rsa ->
                Signature0;
            ec ->
                {'ECDSA-Sig-Value', R, S} = public_key:der_decode('ECDSA-Sig-Value', Signature0),
                <<R:256, S:256>>
        end,
    <<Bytes/binary, ".", (b64(Signature))/binary>>.

%% Encode a JWT component without padding.
-spec b64(iodata()) -> binary().
b64(Bytes) ->
    base64:encode(iolist_to_binary(Bytes), #{mode => urlsafe, padding => false}).

%% Return a sanitized credential error.
-spec failure(credential_provider_failed | unsupported_option) ->
    {error, #{kind := credential_provider_failed | unsupported_option, message := <<_:288>>}}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Google credential acquisition failed">>}}.
