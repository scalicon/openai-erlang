%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_aws_auth).

-moduledoc "Internal native STS exchanges over the existing private HTTP lifecycle.".

-include_lib("public_key/include/public_key.hrl").

-export([sts/4, sso/4, login/4, login_load/1, dpop/4, retry_plan/1, retryable/2, endpoint/3]).

-type auth_owner() :: #{target := {pid(), reference()}, view := reference()}.
%% Native AWS retry budget, distinct from public SDK max_retries. Quota is
%% request-local and sleeps remain in the existing cancellable auth job.
-type aws_retry() :: #{
    mode := legacy | standard,
    max_attempts := pos_integer(),
    attempts_taken := non_neg_integer(),
    retry_quota := integer()
}.

-type session() :: #{credentials := openai_sigv4:credentials(), expires := integer()}.

-doc "Load the cached login session for the selected profile.".
-spec login_load(file:filename_all()) -> {ok, map()} | {error, openai:error()}.
login_load(File) ->
    try
        {ok, Bytes} = file:read_file(File),
        Token = json:decode(Bytes),
        true = lists:all(
            fun(Key) ->
                maps:is_key(Key, Token)
            end,
            [<<"accessToken">>, <<"refreshToken">>, <<"dpopKey">>, <<"clientId">>]
        ),
        login_result(Token)
    catch
        _:_ -> failure()
    end.

-doc "Resolve login credentials within the remaining refresh budget.".
-spec login(map(), file:filename_all(), {pid(), reference()}, reference()) ->
    {ok, map()} | {error, openai:error()}.
login(Config, File, Target, View) ->
    try
        {ok, Bytes} = file:read_file(File),
        Token = json:decode(Bytes),
        true = lists:all(
            fun(Key) ->
                maps:is_key(Key, Token)
            end,
            [<<"accessToken">>, <<"refreshToken">>, <<"dpopKey">>, <<"clientId">>]
        ),
        Access0 = maps:get(<<"accessToken">>, Token),
        _ = login_result(Token),
        case maps:get(source_snapshot, Config, undefined) of
            undefined ->
                ok;
            Snapshot ->
                openai_auth_cache:publish(maps:get(source_sink, Config, undefined), Snapshot)
        end,
        _ =
            case
                maps:get(login_refresh, Config, false) orelse
                    iso(maps:get(<<"expiresAt">>, Access0)) - erlang:system_time(millisecond) =<
                        900000
            of
                true ->
                    [PrivateEntry] = public_key:pem_decode(maps:get(<<"dpopKey">>, Token)),
                    #'ECPrivateKey'{parameters = {namedCurve, ?secp256r1}} = public_key:pem_entry_decode(
                        PrivateEntry
                    );
                false ->
                    ok
            end,
        Updated =
            case
                iso(maps:get(<<"expiresAt">>, Access0)) - erlang:system_time(millisecond) > 300000
            of
                true ->
                    Token;
                false ->
                    Region = region(Config),
                    {Base, _} = endpoint(signin, Region, Config),
                    URL = <<Base/binary, "v1/token">>,
                    Proof = dpop(
                        maps:get(<<"dpopKey">>, Token),
                        URL,
                        binary:encode_hex(crypto:strong_rand_bytes(16)),
                        erlang:system_time(second)
                    ),
                    {ok, Client} = openai_client:auth_transport(
                        Target, View, URL, transport_options()
                    ),
                    {ok, #{status := 200, body := Body}} = aws_request(
                        Client,
                        #{
                            ref => make_ref(),
                            method => post,
                            path => URL,
                            security => #{},
                            headers => [{<<"DPoP">>, Proof}],
                            json => #{
                                <<"clientId">> => maps:get(<<"clientId">>, Token),
                                <<"refreshToken">> => maps:get(<<"refreshToken">>, Token),
                                <<"grantType">> => <<"refresh_token">>
                            }
                        },
                        #{
                            timeout => 60000,
                            total_timeout_ms => null,
                            max_retries => 0,
                            follow_redirects => false,
                            native_config => Config
                        }
                    ),
                    Output = json:decode(Body),
                    Expiry = erlang:system_time(second) + maps:get(<<"expiresIn">>, Output),
                    New = Token#{
                        <<"accessToken">> := (maps:get(<<"accessToken">>, Output))#{
                            <<"accountId">> => maps:get(<<"accountId">>, Access0),
                            <<"expiresAt">> => list_to_binary(
                                calendar:system_time_to_rfc3339(
                                    Expiry,
                                    [{unit, second}, {offset, "Z"}]
                                )
                            )
                        },
                        <<"refreshToken">> := maps:get(<<"refreshToken">>, Output)
                    },
                    Temporary =
                        File ++ "." ++ integer_to_list(erlang:unique_integer([positive])) ++ ".tmp",
                    try
                        {ok, Device} = file:open(Temporary, [write, binary, exclusive]),
                        try
                            ok = file:change_mode(Temporary, 8#600),
                            ok = file:write(Device, json:encode(New))
                        after
                            ok = file:close(Device)
                        end,
                        ok = file:rename(Temporary, File)
                    after
                        _ = file:delete(Temporary)
                    end,
                    New
            end,
        login_result(Updated)
    catch
        throw:unsupported ->
            {error, #{
                kind => unsupported_option, message => <<"Unsupported native credential setting">>
            }};
        _:_ ->
            failure()
    end.

%% Extract AWS credentials from a successful login response.
-spec login_result(#{binary() => term()}) -> {ok, session()}.
login_result(Token) ->
    AccessToken = maps:get(<<"accessToken">>, Token),
    _ = maps:get(<<"accountId">>, AccessToken),
    {ok, #{
        credentials => #{
            access_key_id => maps:get(<<"accessKeyId">>, AccessToken),
            secret_access_key => maps:get(<<"secretAccessKey">>, AccessToken),
            session_token => maps:get(<<"sessionToken">>, AccessToken)
        },
        expires => erlang:monotonic_time(millisecond) + iso(maps:get(<<"expiresAt">>, AccessToken)) -
            erlang:system_time(millisecond)
    }}.

-doc "Construct a proof of possession for the login request.".
-spec dpop(binary(), binary(), binary(), integer()) -> binary().
dpop(PEM, URL, ID, Now) ->
    [Entry] = public_key:pem_decode(PEM),
    #'ECPrivateKey'{
        parameters = {namedCurve, ?secp256r1}, publicKey = <<4, X:32/binary, Y:32/binary>>
    } = Key = public_key:pem_entry_decode(Entry),
    Header = json:encode(#{
        <<"typ">> => <<"dpop+jwt">>,
        <<"alg">> => <<"ES256">>,
        <<"jwk">> => #{
            <<"kty">> => <<"EC">>, <<"crv">> => <<"P-256">>, <<"x">> => b64(X), <<"y">> => b64(Y)
        }
    }),
    Payload = json:encode(#{
        <<"htm">> => <<"POST">>, <<"htu">> => URL, <<"iat">> => Now, <<"jti">> => ID
    }),
    Data = <<(b64(Header))/binary, ".", (b64(Payload))/binary>>,
    {'ECDSA-Sig-Value', RegionValue, S} = public_key:der_decode(
        'ECDSA-Sig-Value', public_key:sign(Data, sha256, Key)
    ),
    <<Data/binary, ".", (b64(<<RegionValue:256, S:256>>))/binary>>.

%% Encode a URL-safe token component without padding.
-spec b64(iodata()) -> binary().
b64(Bytes) ->
    base64:encode(iolist_to_binary(Bytes), #{mode => urlsafe, padding => false}).

-doc "Exchange the SSO token for credentials for the configured account and role.".
-spec sso(map(), file:filename_all(), map() | undefined, auth_owner()) ->
    {ok, map()} | {error, openai:error()}.
sso(Config, CacheFile, Cached, #{target := Target, view := View}) ->
    try
        Token = sso_token(Config, CacheFile, Cached, #{target => Target, view => View}),
        Access = maps:get(<<"accessToken">>, Token),
        Region = maps:get(<<"sso_region">>, Config),
        {URL, _} = endpoint(sso, Region, Config),
        {ok, Client} = openai_client:auth_transport(Target, View, URL, transport_options()),
        {ok, #{status := 200, body := Body}} = aws_request(
            Client,
            #{
                ref => make_ref(),
                method => get,
                path => <<URL/binary, "federation/credentials">>,
                security => #{},
                query => [
                    {<<"role_name">>, maps:get(<<"sso_role_name">>, Config)},
                    {<<"account_id">>, maps:get(<<"sso_account_id">>, Config)}
                ],
                headers => [{<<"x-amz-sso_bearer_token">>, Access}]
            },
            #{
                timeout => 60000,
                total_timeout_ms => null,
                max_retries => 0,
                native_config => Config,
                follow_redirects => false
            }
        ),
        #{
            <<"roleCredentials">> := #{
                <<"accessKeyId">> := AccessKeyID,
                <<"secretAccessKey">> := SecretAccessKey,
                <<"sessionToken">> := SessionToken,
                <<"expiration">> := Expiration
            }
        } = json:decode(Body),
        true = is_integer(Expiration),
        {ok, #{
            token_snapshot => Token,
            credentials => #{
                access_key_id => AccessKeyID,
                secret_access_key => SecretAccessKey,
                session_token => SessionToken
            },
            expires => erlang:monotonic_time(millisecond) + Expiration -
                erlang:system_time(millisecond)
        }}
    catch
        throw:unsupported ->
            {error, #{
                kind => unsupported_option, message => <<"Unsupported native credential setting">>
            }};
        _:_ ->
            failure()
    end.

%% Read the SSO cache and refresh the access token when required.
-spec sso_token(map(), file:filename_all(), map() | undefined, auth_owner()) -> map().
sso_token(Config, File, Cached, #{target := Target, view := View}) ->
    Now = erlang:system_time(millisecond),
    Session = maps:is_key(<<"sso_session">>, Config),
    Fresh =
        case Cached of
            #{<<"expiresAt">> := Expiry, next_refresh := Next} ->
                Next > Now orelse iso(Expiry) - Now >= 900000;
            _ ->
                false
        end,
    case Session andalso Fresh of
        true ->
            Cached;
        false ->
            try
                {ok, Bytes} = file:read_file(File),
                Token = json:decode(Bytes),
                Updated =
                    case Session andalso iso(maps:get(<<"expiresAt">>, Token)) - Now < 900000 of
                        true -> refresh_sso(Config, File, Token, #{target => Target, view => View});
                        false -> Token
                    end,
                true = iso(maps:get(<<"expiresAt">>, Updated)) > Now,
                Updated#{next_refresh => Now + 60000}
            catch
                _:_ ->
                    case Cached of
                        #{<<"expiresAt">> := OldExpiry} ->
                            true = iso(OldExpiry) - Now >= 600000,
                            Cached#{next_refresh => Now + 60000};
                        _ ->
                            error(sso_token_unavailable)
                    end
            end
    end.

%% Resolve registration details for an SSO token refresh.
-spec refresh_sso(map(), file:filename_all(), map(), auth_owner()) -> map().
refresh_sso(Config, File, Token, #{target := Target, view := View}) ->
    Required = [
        <<"refreshToken">>, <<"clientId">>, <<"clientSecret">>, <<"registrationExpiresAt">>
    ],
    case
        lists:all(
            fun(Key) ->
                maps:is_key(Key, Token)
            end,
            Required
        )
    of
        false ->
            Token;
        true ->
            case
                iso(maps:get(<<"registrationExpiresAt">>, Token)) > erlang:system_time(millisecond)
            of
                false -> Token;
                true -> refresh_sso_http(Config, File, Token, #{target => Target, view => View})
            end
    end.

%% Send the SSO refresh request within the existing deadline.
-spec refresh_sso_http(map(), file:filename_all(), map(), auth_owner()) -> map().
refresh_sso_http(Config, File, Token, #{target := Target, view := View}) ->
    Region = maps:get(<<"sso_region">>, Config),
    {URL, _} = endpoint(sso_oidc, Region, Config),
    {ok, Client} = openai_client:auth_transport(Target, View, URL, transport_options()),
    Result = aws_request(
        Client,
        #{
            ref => make_ref(),
            method => post,
            path => <<URL/binary, "token">>,
            security => #{},
            json => #{
                <<"grantType">> => <<"refresh_token">>,
                <<"clientId">> => maps:get(<<"clientId">>, Token),
                <<"clientSecret">> => maps:get(<<"clientSecret">>, Token),
                <<"refreshToken">> => maps:get(<<"refreshToken">>, Token)
            }
        },
        #{
            timeout => 60000,
            total_timeout_ms => null,
            max_retries => 0,
            follow_redirects => false,
            native_config => Config
        }
    ),
    case Result of
        {ok, #{status := Status, body := Body}} when Status >= 200, Status < 300 ->
            #{<<"accessToken">> := Access, <<"expiresIn">> := Seconds} = Data = json:decode(Body),
            Now = erlang:system_time(second),
            Expiry = unicode:characters_to_binary(
                calendar:system_time_to_rfc3339(
                    Now + Seconds,
                    [{unit, second}, {offset, "Z"}]
                )
            ),
            New = (maps:with(
                [<<"clientId">>, <<"clientSecret">>, <<"registrationExpiresAt">>], Token
            ))#{
                <<"startUrl">> => maps:get(<<"sso_start_url">>, Config),
                <<"region">> => Region,
                <<"accessToken">> => Access,
                <<"expiresAt">> => Expiry
            },
            Updated =
                case maps:find(<<"refreshToken">>, Data) of
                    {ok, Refresh} -> New#{<<"refreshToken">> => Refresh};
                    error -> New
                end,
            Temporary = unicode:characters_to_binary([
                File, ".openai-", integer_to_list(erlang:unique_integer([positive]))
            ]),
            try
                {ok, Device} = file:open(Temporary, [write, binary, exclusive]),
                try
                    ok = file:change_mode(Temporary, 8#600),
                    ok = file:write(Device, json:encode(Updated))
                after
                    ok = file:close(Device)
                end,
                ok = file:rename(Temporary, File)
            after
                _ = file:delete(Temporary)
            end,
            Updated;
        {ok, _} ->
            Token;
        _ ->
            error(sso_transport_failure)
    end.

%% Parse the timestamp used by the credential cache.
-spec iso(binary()) -> integer().
iso(Timestamp) ->
    calendar:rfc3339_to_system_time(
        binary_to_list(binary:replace(Timestamp, <<"UTC">>, <<"Z">>)), [
            {unit, millisecond}
        ]
    ).

%% Start the AWS request with the configured retry policy.
-spec aws_request(openai:client(), openai_http:request(), #{
    native_config := map(), atom() => term()
}) -> openai_http:result().
aws_request(Client, Request, Options) ->
    Config = maps:get(native_config, Options),
    {Mode, Attempts} = retry_plan(Config),
    aws_request(Client, Request, maps:remove(native_config, Options), #{
        mode => Mode, max_attempts => Attempts, attempts_taken => 0, retry_quota => 500
    }).

%% Retry eligible AWS failures while preserving the original budget.
-spec aws_request(openai:client(), openai_http:request(), openai_http:options(), aws_retry()) ->
    openai_http:result().
aws_request(Client, Request, Options, #{
    mode := Mode, max_attempts := Attempts, attempts_taken := Taken, retry_quota := Quota
}) ->
    Result = openai_http:request(Client, Request#{ref => make_ref()}, Options),
    Cost =
        case Result of
            {error, #{kind := timeout}} -> 10;
            _ -> 5
        end,
    case
        Taken + 1 < Attempts andalso retryable(Mode, Result) andalso
            (Mode =:= legacy orelse Quota >= Cost)
    of
        true ->
            Maximum =
                case Mode of
                    legacy -> math:pow(2, Taken);
                    standard -> min(20, math:pow(2, Taken))
                end,
            Delay = ceil(rand:uniform() * Maximum * 1000),
            receive
            after Delay ->
                aws_request(Client, Request, Options, #{
                    mode => Mode,
                    max_attempts => Attempts,
                    attempts_taken => Taken + 1,
                    retry_quota => Quota - Cost
                })
            end;
        false ->
            Result
    end.

-doc "Derive retry mode and attempt count from the selected configuration.".
-spec retry_plan(map()) -> {legacy | standard, pos_integer()}.
retry_plan(Config) ->
    New =
        case os:getenv("AWS_NEW_RETRIES_2026") of
            false -> false;
            Value -> string:lowercase(Value) =:= "true"
        end,
    case New of
        true -> throw(unsupported);
        false -> ok
    end,
    Default = <<"legacy">>,
    Mode =
        case setting("AWS_RETRY_MODE", <<"retry_mode">>, Config, Default) of
            <<"legacy">> -> legacy;
            <<"standard">> -> standard;
            _ -> throw(unsupported)
        end,
    Base =
        case Mode of
            legacy -> <<"5">>;
            standard -> <<"3">>
        end,
    Count = binary_to_integer(setting("AWS_MAX_ATTEMPTS", <<"max_attempts">>, Config, Base)),
    true = Count >= 1,
    {Mode, Count}.

%% Resolve an AWS setting using its configured precedence.
-spec setting(string(), binary(), map(), Default) -> binary() | Default.
setting(Name, Key, Config, Default) ->
    case os:getenv(Name) of
        false -> maps:get(Key, Config, Default);
        Value -> unicode:characters_to_binary(Value)
    end.

-doc "Check the HTTP status and AWS error code for retry eligibility.".
-spec retryable(legacy | standard, openai_http:result()) -> boolean().
retryable(_, {error, #{kind := connection_error}}) ->
    true;
retryable(_, {error, #{kind := timeout, phase := Phase}}) ->
    lists:member(Phase, [connect, read]);
retryable(Mode, {ok, #{status := Status, body := Body} = Response}) ->
    Code = error_code(Response, Body),
    Transient = lists:member(Status, [500, 502, 503, 504]),
    Throttle = lists:member(Code, [
        <<"Throttling">>,
        <<"ThrottlingException">>,
        <<"ThrottledException">>,
        <<"RequestThrottledException">>,
        <<"TooManyRequestsException">>,
        <<"ProvisionedThroughputExceededException">>,
        <<"RequestLimitExceeded">>,
        <<"BandwidthLimitExceeded">>,
        <<"LimitExceededException">>,
        <<"RequestThrottled">>,
        <<"SlowDown">>,
        <<"EC2ThrottledException">>,
        <<"TransactionInProgressException">>
    ]),
    case Mode of
        legacy ->
            Transient orelse Status =:= 429 orelse Status =:= 509 orelse
                (Status =:= 400 andalso Throttle);
        standard ->
            Transient orelse Throttle orelse
                lists:member(Code, [
                    <<"RequestTimeout">>,
                    <<"RequestTimeoutException">>,
                    <<"PriorRequestNotComplete">>
                ])
    end;
retryable(_, _) ->
    false.

%% Extract a service error identifier without exposing response data.
-spec error_code(openai_http:response(), term()) -> binary().
error_code(Response, Body) ->
    try
        Headers = maps:get(headers, Response, []),
        Raw =
            case proplists:get_value(<<"x-amzn-errortype">>, Headers) of
                undefined ->
                    case Body of
                        <<"<", _/binary>> ->
                            case
                                re:run(Body, <<"<Code>([^<]*)</Code>">>, [{capture, [1], binary}])
                            of
                                {match, [XMLCode]} -> XMLCode;
                                _ -> <<>>
                            end;
                        _ ->
                            Json = json:decode(Body),
                            maps:get(<<"__type">>, Json, maps:get(<<"code">>, Json, <<>>))
                    end;
                Header ->
                    Header
            end,
        lists:last(binary:split(hd(binary:split(Raw, <<":">>)), <<"#">>, [global]))
    catch
        _:_ -> <<>>
    end.

%% Set transport defaults for credential requests.
-spec transport_options() ->
    #{
        trust_env := false,
        tls => #{cacertfile := binary() | {error | incomplete, binary(), unicode:chardata()}}
    }.
transport_options() ->
    case os:getenv("AWS_CA_BUNDLE") of
        false -> #{trust_env => false};
        File -> #{trust_env => false, tls => #{cacertfile => unicode:characters_to_binary(File)}}
    end.

-doc "Exchange role parameters for temporary STS credentials.".
-spec sts(map(), openai_sigv4:credentials() | null, [{binary(), binary()}], auth_owner()) ->
    {ok, map()} | {error, openai:error()}.
sts(Config, Credentials, Fields, #{target := Target, view := View}) ->
    try
        Region = region(Config),
        {URL, SigningRegion} = endpoint(sts, Region, Config),
        Options =
            case os:getenv("AWS_CA_BUNDLE") of
                false ->
                    #{trust_env => false};
                File ->
                    #{
                        trust_env => false,
                        tls => #{cacertfile => unicode:characters_to_binary(File)}
                    }
            end,
        Signing =
            case Credentials of
                null -> null;
                _ -> #{credentials => Credentials, region => SigningRegion}
            end,
        {ok, Client} = openai_client:auth_transport(Target, View, URL, Options#{signing => Signing}),
        case
            aws_request(
                Client,
                #{
                    ref => make_ref(),
                    method => post,
                    path => URL,
                    security => #{},
                    body => uri_string:compose_query(Fields ++ [{<<"Version">>, <<"2011-06-15">>}]),
                    headers => [
                        {<<"Content-Type">>, <<"application/x-www-form-urlencoded; charset=utf-8">>}
                    ]
                },
                #{
                    timeout => 60000,
                    total_timeout_ms => null,
                    max_retries => 0,
                    native_config => Config,
                    follow_redirects => false
                }
            )
        of
            {ok, #{status := Status, body := Bytes}} when Status >= 200, Status < 300 ->
                parse(Bytes);
            {ok, _} ->
                failure();
            Error ->
                Error
        end
    catch
        throw:unsupported ->
            {error, #{
                kind => unsupported_option, message => <<"Unsupported native credential setting">>
            }};
        _:_ ->
            failure()
    end.

%% Select the signing region for this request.
-spec region(map()) -> binary().
region(Config) ->
    case os:getenv("AWS_DEFAULT_REGION") of
        false -> maps:get(<<"region">>, Config, <<"us-east-1">>);
        RegionValue -> unicode:characters_to_binary(RegionValue)
    end.

-doc "Resolve a service endpoint using overrides and region settings.".
-spec endpoint(sts | sso | sso_oidc | signin, binary(), #{binary() => term()}) ->
    {binary(), binary()}.
endpoint(Service, Region0, Config) ->
    {Region, RegionFips} =
        case Region0 of
            <<"fips-", RegionName/binary>> ->
                {RegionName, true};
            _ ->
                case binary:split(Region0, <<"-fips">>) of
                    [RegionName, <<>>] -> {RegionName, true};
                    _ -> {Region0, false}
                end
        end,
    Name =
        case Service of
            sts -> "STS";
            sso -> "SSO";
            sso_oidc -> "SSO_OIDC";
            signin -> "SIGNIN"
        end,
    Ignore = boolean_setting(
        "AWS_IGNORE_CONFIGURED_ENDPOINT_URLS", <<"ignore_configured_endpoint_urls">>, Config
    ),
    Override =
        case Ignore of
            true ->
                null;
            false ->
                setting(
                    "AWS_ENDPOINT_URL_" ++ Name,
                    <<"endpoint_url">>,
                    #{},
                    setting(
                        "AWS_ENDPOINT_URL",
                        <<"endpoint_url">>,
                        #{},
                        maps:get(
                            string:lowercase(list_to_binary(Name)),
                            maps:get(<<"service_endpoints">>, Config, #{}),
                            maps:get(<<"endpoint_url">>, Config, null)
                        )
                    )
                )
        end,
    case Override of
        EndpointURL when is_binary(EndpointURL) ->
            URL =
                case Service of
                    sts -> checked_endpoint(EndpointURL);
                    _ -> endpoint_url(EndpointURL)
                end,
            {URL, Region};
        null ->
            Fips =
                RegionFips orelse
                    boolean_setting("AWS_USE_FIPS_ENDPOINT", <<"use_fips_endpoint">>, Config),
            Dual = boolean_setting(
                "AWS_USE_DUALSTACK_ENDPOINT", <<"use_dualstack_endpoint">>, Config
            ),
            STSMode = setting(
                "AWS_STS_REGIONAL_ENDPOINTS", <<"sts_regional_endpoints">>, Config, <<"regional">>
            ),
            true = lists:member(STSMode, [<<"legacy">>, <<"regional">>]),
            Legacy = lists:member(Region, [
                <<"ap-northeast-1">>,
                <<"ap-south-1">>,
                <<"ap-southeast-1">>,
                <<"ap-southeast-2">>,
                <<"aws-global">>,
                <<"ca-central-1">>,
                <<"eu-central-1">>,
                <<"eu-north-1">>,
                <<"eu-west-1">>,
                <<"eu-west-2">>,
                <<"eu-west-3">>,
                <<"sa-east-1">>,
                <<"us-east-1">>,
                <<"us-east-2">>,
                <<"us-west-1">>,
                <<"us-west-2">>
            ]),
            case
                Service =:= sts andalso not Fips andalso not Dual andalso
                    ((STSMode =:= <<"legacy">> andalso Legacy) orelse Region =:= <<"aws-global">>)
            of
                true ->
                    {<<"https://sts.amazonaws.com/">>, <<"us-east-1">>};
                false ->
                    Prefix =
                        case Service of
                            sts -> <<"sts">>;
                            sso -> <<"portal.sso">>;
                            sso_oidc -> <<"oidc">>;
                            signin -> <<"signin">>
                        end,
                    Suffix = partition(Region, Dual),
                    Variant =
                        case Fips of
                            true -> <<Prefix/binary, "-fips">>;
                            false -> Prefix
                        end,
                    URL =
                        case {Service, Fips, Dual, Region} of
                            {signin, false, false, <<"cn-", _/binary>>} ->
                                <<"https://", Region/binary, ".signin.amazonaws.cn/">>;
                            {signin, false, false, <<"us-gov-", _/binary>>} ->
                                <<"https://", Region/binary, ".signin.amazonaws-us-gov.com/">>;
                            {signin, false, false, _} when Suffix =:= <<"amazonaws.com">> ->
                                <<"https://", Region/binary, ".signin.aws.amazon.com/">>;
                            _ ->
                                <<"https://", Variant/binary, ".", Region/binary, ".",
                                    Suffix/binary, "/">>
                        end,
                    {URL, Region}
            end
    end.

%% Interpret a boolean AWS setting or apply its default.
-spec boolean_setting(nonempty_string(), binary(), #{binary() => term()}) -> boolean().
boolean_setting(Name, Key, Config) ->
    case string:lowercase(setting(Name, Key, Config, <<"false">>)) of
        <<"true">> -> true;
        <<"false">> -> false;
        _ -> error(invalid_endpoint_setting)
    end.

%% Choose the endpoint suffix for the region's AWS partition.
-spec partition(nonempty_binary(), boolean()) -> nonempty_binary().
partition(<<"cn-", _/binary>>, false) ->
    <<"amazonaws.com.cn">>;
partition(<<"cn-", _/binary>>, true) ->
    <<"api.amazonwebservices.com.cn">>;
partition(<<"us-iso-", _/binary>>, false) ->
    <<"c2s.ic.gov">>;
partition(<<"us-isob-", _/binary>>, false) ->
    <<"sc2s.sgov.gov">>;
partition(<<"eu-isoe-", _/binary>>, false) ->
    <<"cloud.adc-e.uk">>;
partition(<<"us-isof-", _/binary>>, false) ->
    <<"csp.hci.ic.gov">>;
partition(<<"eusc-", _/binary>>, false) ->
    <<"amazonaws.eu">>;
partition(Region, true) ->
    false = lists:any(
        fun(Prefix) ->
            binary:match(Region, Prefix) =:= {0, byte_size(Prefix)}
        end,
        [<<"us-iso">>, <<"eu-iso">>, <<"eusc-">>]
    ),
    <<"api.aws">>;
partition(_, false) ->
    <<"amazonaws.com">>.

%% Read the configured endpoint override.
-spec endpoint_url(binary()) -> binary().
endpoint_url(URL) ->
    _ = checked_endpoint(URL),
    case binary:last(URL) of
        $/ -> URL;
        _ -> <<URL/binary, "/">>
    end.

%% Validate the endpoint before sending credentials.
-spec checked_endpoint(binary()) -> binary().
checked_endpoint(URL) ->
    #{scheme := <<"https">>, host := _} = URI = uri_string:parse(URL),
    true = maps:keys(maps:with([userinfo, query, fragment], URI)) =:= [],
    URL.

%% Decode the service response into credential fields.
-spec parse(binary()) -> {ok, session()}.
parse(Bytes) ->
    %% STS Query credentials contain only scalar key material and ISO timestamps.
    %% No XML parser/entity expansion, external entities or error-body diagnostics.
    {match, [Block]} = re:run(
        Bytes,
        <<"<Credentials(?:\\s[^>]*)?>(.*?)</Credentials>">>,
        [dotall, {capture, [1], binary}]
    ),
    AccessKeyID = field(<<"AccessKeyId">>, Block),
    SecretAccessKey = field(<<"SecretAccessKey">>, Block),
    SessionToken = field(<<"SessionToken">>, Block),
    Expiry = field(<<"Expiration">>, Block),
    Time = calendar:rfc3339_to_system_time(binary_to_list(Expiry), [{unit, millisecond}]),
    {ok, #{
        credentials => #{
            access_key_id => AccessKeyID,
            secret_access_key => SecretAccessKey,
            session_token => SessionToken
        },
        expires => erlang:monotonic_time(millisecond) + Time - erlang:system_time(millisecond)
    }}.

%% Extract the named value from the service response.
-spec field(binary(), binary()) -> binary().
field(Name, Bytes) ->
    {match, [Value]} = re:run(
        Bytes,
        <<"<", Name/binary, ">([^<&]*)</", Name/binary, ">">>,
        [{capture, [1], binary}]
    ),
    true = Value =/= <<>>,
    Value.

%% Return a sanitized AWS credential failure.
-spec failure() -> {error, #{kind := credential_provider_failed, message := <<_:240>>}}.
failure() ->
    {error, #{kind => credential_provider_failed, message => <<"AWS credential exchange failed">>}}.
