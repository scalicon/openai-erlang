%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_providers).

-moduledoc "Immutable Vertex and Bedrock provider definitions; factories perform no discovery.".

-export([vertex/1, bedrock/1, definition/1, configure/1, preflight/2, authorize/3]).
-export([adapter/1, root_url/1]).

-export_type([provider/0, vertex_options/0, bedrock_options/0, definition/0, mfa_token_provider/0]).

-type optional_binary() :: binary() | null | undefined.
-doc "Endpoint, project and Google credential discovery for Vertex.".
-type vertex_options() :: #{
    project => optional_binary(),
    location => optional_binary(),
    base_url => optional_binary(),
    token_provider => fun(() -> binary()) | null | undefined,
    credentials => map() | openai_auth:auth() | null | undefined
}.
%% Opt-in, noninteractive MFA: device ARN in; secret token binary out.
-doc "Application callback returning the MFA token for the requested serial number.".
-type mfa_token_provider() :: fun((binary()) -> binary()).
-doc "AWS region and credential sources for Bedrock.".
-type bedrock_options() :: #{
    mfa_token_provider => mfa_token_provider() | null | undefined,
    endpoint => mantle | runtime | null | undefined,
    region => optional_binary(),
    base_url => optional_binary(),
    api_key => optional_binary(),
    token_provider => fun(() -> binary()) | null | undefined,
    access_key_id => optional_binary(),
    secret_access_key => optional_binary(),
    session_token => optional_binary(),
    profile => optional_binary(),
    credential_provider => fun(() -> openai_sigv4:credentials()) | null | undefined
}.
-doc "Resolved provider authentication and routing policy for request preparation.".
-type definition() :: #{
    name := vertex | bedrock | azure,
    adapter_options => map(),
    legacy_region_explicit => boolean(),
    legacy_region_derived => boolean(),
    azure_endpoint => binary() | null,
    azure_deployment => binary() | null,
    api_version => binary(),
    base_url := binary() | null,
    source := map(),
    endpoint => mantle | runtime,
    region => binary() | null,
    region_source => explicit | environment | profile | null
}.
-doc "Provider selection supplied when constructing a client.".
-opaque provider() :: {openai_provider, reference(), definition()}.

-doc "Capture Vertex routing and a lazy token/Google credential source without invoking it.".
-spec vertex(vertex_options()) -> {ok, provider()} | {error, openai:error()}.
vertex(Options) ->
    protect(fun() ->
        keys(Options, [project, location, base_url, token_provider, credentials]),
        Token = optional_fun(token_provider, Options),
        Credentials = optional(credentials, Options),
        Shared =
            case openai_auth:borrowed(Credentials) of
                {ok, _, _, #{kind := native_google}} -> true;
                _ -> false
            end,
        check(
            Credentials =:= null orelse Shared orelse
                openai_google_auth:valid_descriptor(Credentials)
        ),
        check(Token =:= null orelse Credentials =:= null),
        Base =
            case optional_binary(base_url, Options) of
                null -> vertex_url(Options);
                URL -> root_url(URL)
            end,
        Source =
            case {Token, Credentials} of
                {null, null} -> #{type => google_default};
                {null, Given} when Shared -> #{type => google_shared, auth => Given};
                {null, Given} -> #{type => google_credentials, credentials => Given};
                {Fun, null} -> #{type => token_provider, callback => Fun}
            end,
        {ok, {openai_provider, make_ref(), #{name => vertex, base_url => Base, source => Source}}}
    end).

-doc "Capture Bedrock endpoint/authentication selection without obtaining AWS credentials.".
-spec bedrock(bedrock_options()) -> {ok, provider()} | {error, openai:error()}.
bedrock(Options) ->
    protect(fun() ->
        keys(Options, [
            endpoint,
            region,
            base_url,
            api_key,
            token_provider,
            access_key_id,
            secret_access_key,
            session_token,
            profile,
            credential_provider,
            mfa_token_provider
        ]),
        Base = bedrock_base(Options),
        Canonical = canonical_endpoint(Base),
        Endpoint =
            case optional(endpoint, Options) of
                null ->
                    case Canonical of
                        null -> mantle;
                        {Family, _} -> Family
                    end;
                Given ->
                    check(Given =:= mantle orelse Given =:= runtime),
                    Given
            end,
        Source0 = bedrock_source(Options),
        MFA = optional(mfa_token_provider, Options),
        check(MFA =:= null orelse is_function(MFA, 1)),
        Source =
            case MFA of
                null ->
                    Source0;
                _ ->
                    check(lists:member(maps:get(type, Source0), [aws_default, aws_profile])),
                    Source0#{mfa_token_provider => MFA}
            end,
        {Region, RegionSource} = bedrock_region(Options, Base, Source),
        case Canonical of
            null -> ok;
            {Endpoint, CanonicalRegion} -> check(Region =:= null orelse Region =:= CanonicalRegion);
            _ -> throw(invalid)
        end,
        URL =
            case {Base, Region} of
                {null, null} -> null;
                {null, RegionName} -> bedrock_url(Endpoint, RegionName);
                {ExplicitURL, _} -> ExplicitURL
            end,
        {ok,
            {openai_provider, make_ref(), #{
                name => bedrock,
                base_url => URL,
                source => Source,
                endpoint => Endpoint,
                region => Region,
                region_source => RegionSource
            }}}
    end).

%% Internal constructor/copy adapters retain opaque ownership in this module.
-doc false.
-spec adapter(definition()) -> provider().
adapter(Definition) ->
    {openai_provider, make_ref(), Definition}.

%% Internal decomposition of an opaque factory value, never an extensible hook.
-doc "Recover a validated provider definition from its opaque handle.".
-spec definition(provider()) -> {ok, definition()} | {error, openai:error()}.
definition({openai_provider, Ref, #{name := Name, base_url := _, source := _} = Definition}) when
    is_reference(Ref), (Name =:= vertex orelse Name =:= bedrock orelse Name =:= azure)
->
    {ok, Definition};
definition(_) ->
    failure().

-doc "Resolve routing and credentials before starting provider requests.".
-spec configure(provider()) -> {ok, definition()} | {error, openai:error()}.
configure(Provider) ->
    case definition(Provider) of
        {ok, #{name := bedrock, region := null, source := Source} = Definition} ->
            case lists:member(maps:get(type, Source), [aws_default, aws_profile]) of
                false ->
                    {ok, Definition};
                true ->
                    case openai_native_auth:region(Source) of
                        {ok, Region} ->
                            try
                                region(Region),
                                Base =
                                    case maps:get(base_url, Definition) of
                                        null -> bedrock_url(maps:get(endpoint, Definition), Region);
                                        URL -> URL
                                    end,
                                case canonical_endpoint(Base) of
                                    null ->
                                        ok;
                                    {Family, RegionName} ->
                                        check(
                                            Family =:= maps:get(endpoint, Definition) andalso
                                                RegionName =:= Region
                                        )
                                end,
                                {ok, Definition#{
                                    base_url := Base, region := Region, region_source := profile
                                }}
                            catch
                                _:_ -> failure()
                            end;
                        Error ->
                            Error
                    end
            end;
        Result ->
            Result
    end.

%% Final wire validation precedes every credential callback or native lookup.
-doc "Reject endpoints outside the provider’s allowed origin before signing.".
-spec preflight(definition(), openai_request:wire()) -> ok | {error, openai:error()}.
preflight(#{name := Name, base_url := Base}, #{url := URL, headers := Headers}) ->
    try
        check(origin(Base) =:= origin(URL)),
        Forbidden =
            case Name of
                azure ->
                    [];
                vertex ->
                    [
                        <<"authorization">>,
                        <<"api-key">>,
                        <<"openai-organization">>,
                        <<"openai-project">>
                    ];
                bedrock ->
                    [<<"authorization">>]
            end,
        check(
            not lists:any(
                fun({Key, _}) ->
                    lists:member(string:lowercase(Key), Forbidden)
                end,
                Headers
            )
        ),
        ok
    catch
        _:_ -> failure()
    end.

-doc "Apply the selected provider’s credentials to the final wire request.".
-spec authorize(
    definition(),
    openai_request:wire(),
    binary()
    | openai_sigv4:credentials()
    | #{google_token := binary(), quota_project := binary() | null, usage_metric => binary() | null}
) ->
    {ok, openai_request:wire()} | {error, openai:error()}.
authorize(
    #{name := vertex},
    #{headers := Headers} = Wire,
    #{
        google_token := Token, quota_project := Quota
    } = Credential
) ->
    Extra =
        case Quota of
            Query when Query =:= null; Query =:= <<>> -> [];
            _ -> [{<<"x-goog-user-project">>, Quota}]
        end,
    Metric =
        case maps:get(usage_metric, Credential, null) of
            null -> [];
            UsageMetric -> [{<<"x-goog-api-client">>, UsageMetric}]
        end,
    case
        openai_request:merge_headers([
            Headers, [{<<"authorization">>, <<"Bearer ", Token/binary>>} | Extra ++ Metric]
        ])
    of
        {ok, Final} -> {ok, Wire#{headers := Final}};
        Error -> Error
    end;
authorize(#{source := #{type := Type}} = Definition, Wire, Credentials) when
    Type =:= aws_static; Type =:= aws_provider; Type =:= aws_default; Type =:= aws_profile
->
    #{endpoint := Endpoint, region := Region} = Definition,
    Service =
        case Endpoint of
            runtime -> <<"bedrock">>;
            mantle -> <<"bedrock-mantle">>
        end,
    case is_map(Credentials) of
        true ->
            Headers = maps:get(headers, Wire),
            WithHost =
                case lists:keymember(<<"host">>, 1, Headers) of
                    true ->
                        Wire;
                    false ->
                        Wire#{
                            headers := Headers ++
                                [{<<"host">>, openai_sigv4:host_header(maps:get(url, Wire))}]
                        }
                end,
            openai_sigv4:sign(WithHost, #{
                credentials => Credentials,
                region => Region,
                service => Service,
                timestamp => timestamp(),
                style => aws
            });
        false ->
            credential_failure()
    end;
authorize(#{name := Name}, #{headers := Headers} = Wire, Token) when is_binary(Token) ->
    Valid =
        case Name of
            vertex ->
                byte_size(Token) > 0 andalso
                    lists:all(
                        fun(TokenByte) ->
                            TokenByte >= 33 andalso TokenByte =< 126
                        end,
                        binary_to_list(Token)
                    );
            bedrock ->
                string:trim(Token) =/= <<>> andalso
                    lists:all(
                        fun(TokenByte) ->
                            TokenByte >= 32 andalso TokenByte =< 126
                        end,
                        binary_to_list(Token)
                    )
        end,
    case Valid of
        true ->
            {ok, Wire#{headers := Headers ++ [{<<"authorization">>, <<"Bearer ", Token/binary>>}]}};
        false ->
            credential_failure()
    end;
authorize(_, _, _) ->
    credential_failure().

%% Extract a normalized scheme, host and port for credential isolation.
-spec origin(binary()) -> {binary(), binary(), inet:port_number()}.
origin(URL) ->
    #{scheme := Scheme, host := Host} = ParsedURL = uri_string:parse(URL),
    {string:lowercase(Scheme), string:lowercase(Host), maps:get(port, ParsedURL, 443)}.

%% Get the wall-clock timestamp for signing.
-spec timestamp() -> binary().
timestamp() ->
    {{Year, Month, Day}, {Hour, Minute, Second}} = calendar:universal_time(),
    iolist_to_binary(
        io_lib:format("~4..0B~2..0B~2..0BT~2..0B~2..0B~2..0BZ", [
            Year, Month, Day, Hour, Minute, Second
        ])
    ).

%% Report unavailable provider credentials without including token values.
-spec credential_failure() -> {error, #{kind := credential_provider_failed, message := <<_:296>>}}.
credential_failure() ->
    {error, #{
        kind => credential_provider_failed, message => <<"Provider credential resolution failed">>
    }}.

%% Construct the regional Vertex endpoint from the configured project and location.
-spec vertex_url(vertex_options()) -> binary().
vertex_url(Options) ->
    Project = truthy(optional_binary(project, Options), env("GOOGLE_CLOUD_PROJECT")),
    Location = truthy(optional_binary(location, Options), env("GOOGLE_CLOUD_LOCATION")),
    match(Project, <<"^[a-zA-Z0-9_-][a-zA-Z0-9_.:-]*$">>),
    match(Location, <<"^[a-z0-9-]+$">>),
    Host =
        case Location of
            <<"global">> -> <<"aiplatform.googleapis.com">>;
            _ -> <<Location/binary, "-aiplatform.googleapis.com">>
        end,
    <<"https://", Host/binary, "/v1/projects/", Project/binary, "/locations/", Location/binary,
        "/publishers/openai/v1">>.

%% Resolve an explicit runtime endpoint or the regional default.
-spec bedrock_base(map()) -> binary() | null.
bedrock_base(Options) ->
    Given =
        case maps:get(base_url, Options, undefined) of
            undefined -> trimmed(env("AWS_BEDROCK_BASE_URL"));
            Value -> Value
        end,
    case Given of
        null ->
            null;
        _ ->
            check(is_binary(Given) andalso string:trim(Given) =/= <<>>),
            URL = uri_string:parse(root_url(Given)),
            Path = string:trim(maps:get(path, URL, <<>>), trailing, "/"),
            WithoutResponses = re:replace(
                Path,
                <<"/responses(?:/.*)?$">>,
                <<>>,
                [{return, binary}]
            ),
            Root =
                case WithoutResponses of
                    <<>> -> <<"/">>;
                    _ -> WithoutResponses
                end,
            uri_string:recompose(URL#{path => Root})
    end.

%% Choose the Bedrock bearer or AWS credential source.
-spec bedrock_source(bedrock_options()) -> #{type := atom(), atom() => term()}.
bedrock_source(Options) ->
    Access = optional_binary(access_key_id, Options),
    Secret = optional_binary(secret_access_key, Options),
    Session = optional_binary(session_token, Options),
    check((Access =:= null) =:= (Secret =:= null)),
    check(Session =:= null orelse Access =/= null),
    lists:foreach(fun nonempty_or_null/1, [Access, Secret, Session]),
    Profile0 = optional_binary(profile, Options),
    nonempty_or_null(Profile0),
    Profile = trimmed(Profile0),
    CredentialProvider = optional_fun(credential_provider, Options),
    Modes = [Source || Source <- [Access, Profile, CredentialProvider], Source =/= null],
    check(length(Modes) =< 1),
    Key = optional_binary(api_key, Options),
    nonempty_or_null(Key),
    TokenProvider = optional_fun(token_provider, Options),
    check(Key =:= null orelse TokenProvider =:= null),
    Bearer = Key =/= null orelse TokenProvider =/= null,
    check(not Bearer orelse Modes =:= []),
    Environment =
        not Bearer andalso Modes =:= [] andalso
            maps:get(api_key, Options, undefined) =/= null andalso
            truthy(env("AWS_BEARER_TOKEN_BEDROCK"), null) =/= null,
    case {Key, TokenProvider, Environment, Access, Profile, CredentialProvider} of
        {OptionKey, _, _, _, _, _} when OptionKey =/= null -> #{type => bearer, token => OptionKey};
        {_, Fun, _, _, _, _} when Fun =/= null ->
            #{type => token_provider, callback => Fun};
        {_, _, true, _, _, _} ->
            #{type => environment_bearer};
        {_, _, _, AccessKey, _, _} when AccessKey =/= null ->
            #{
                type => aws_static,
                credentials => #{
                    access_key_id => AccessKey,
                    secret_access_key => Secret,
                    session_token => Session
                }
            };
        {_, _, _, _, ProfileName, _} when ProfileName =/= null ->
            #{type => aws_profile, profile => ProfileName};
        {_, _, _, _, _, Provider} when Provider =/= null ->
            #{type => aws_provider, callback => Provider};
        _ ->
            #{type => aws_default}
    end.

%% Resolve signing region from explicit options, environment or endpoint.
-spec bedrock_region(bedrock_options(), binary() | null, #{
    type :=
        aws_default
        | aws_profile
        | aws_provider
        | aws_static
        | bearer
        | environment_bearer
        | token_provider,
    callback => null | fun(() -> binary() | map()),
    credentials => #{
        access_key_id := binary(), secret_access_key := binary(), session_token := binary() | null
    },
    mfa_token_provider => mfa_token_provider() | null,
    profile => binary() | null,
    token => binary() | null
}) -> {binary() | null, environment | explicit | null}.
bedrock_region(Options, Base, #{type := Type}) ->
    case optional_binary(region, Options) of
        null ->
            Bearer = lists:member(Type, [bearer, token_provider, environment_bearer]),
            case Base =:= null orelse not Bearer of
                true ->
                    Region = trimmed(truthy(env("AWS_REGION"), env("AWS_DEFAULT_REGION"))),
                    region(Region),
                    case Region of
                        null -> {null, null};
                        _ -> {Region, environment}
                    end;
                false ->
                    {null, null}
            end;
        Given ->
            nonempty_or_null(Given),
            Region = trimmed(Given),
            region(Region),
            {Region, explicit}
    end.

%% Validate a region before including it in a service hostname.
-spec region(nonempty_binary() | null) -> ok.
region(null) ->
    ok;
region(Region) ->
    match(Region, <<"^[a-z]{2,8}(?:-[a-z0-9]+)+-[0-9]+$">>).

%% Construct the Bedrock service endpoint for the selected region and route.
-spec bedrock_url(mantle | runtime, nonempty_binary()) -> <<_:64, _:_*8>>.
bedrock_url(mantle, Region) ->
    <<"https://bedrock-mantle.", Region/binary, ".api.aws/openai/v1">>;
bedrock_url(runtime, Region) ->
    {Suffix, _} = runtime_suffix(Region),
    <<"https://bedrock-runtime.", Region/binary, ".", Suffix/binary, "/openai/v1">>.

%% Separate the regional runtime prefix from its DNS suffix.
-spec runtime_suffix(binary()) -> {binary(), binary()}.
runtime_suffix(<<"cn-", _/binary>>) ->
    {<<"amazonaws.com.cn">>, <<"api.amazonwebservices.com.cn">>};
runtime_suffix(<<"eusc-", _/binary>>) ->
    {<<"amazonaws.eu">>, <<"api.amazonwebservices.eu">>};
runtime_suffix(<<"us-iso-", _/binary>>) ->
    {<<"c2s.ic.gov">>, <<"api.aws.ic.gov">>};
runtime_suffix(<<"us-isob-", _/binary>>) ->
    {<<"sc2s.sgov.gov">>, <<"api.aws.scloud">>};
runtime_suffix(<<"eu-isoe-", _/binary>>) ->
    {<<"cloud.adc-e.uk">>, <<"api.cloud-aws.adc-e.uk">>};
runtime_suffix(<<"us-isof-", _/binary>>) ->
    {<<"csp.hci.ic.gov">>, <<"api.aws.hci.ic.gov">>};
runtime_suffix(_) ->
    {<<"amazonaws.com">>, <<"api.aws">>}.

%% Validate and normalize an explicit provider endpoint.
-spec canonical_endpoint(binary() | null) -> null | {mantle | runtime, binary()}.
canonical_endpoint(null) ->
    null;
canonical_endpoint(Base) ->
    #{host := Host0} = uri_string:parse(Base),
    Host = string:trim(string:lowercase(Host0), trailing, "."),
    case binary:split(Host, <<".">>, [global]) of
        [Service, Region | SuffixParts] ->
            case re:run(Region, <<"^[a-z]{2,8}(?:-[a-z0-9]+)+-[0-9]+$">>) of
                nomatch ->
                    null;
                {match, _} ->
                    Suffix = iolist_to_binary(lists:join(<<".">>, SuffixParts)),
                    {Legacy, Dual} = runtime_suffix(Region),
                    case {Service, Suffix} of
                        {<<"bedrock-mantle">>, <<"api.aws">>} ->
                            {mantle, Region};
                        {Scheme, Tail} when
                            (Scheme =:= <<"bedrock-runtime">> orelse
                                Scheme =:= <<"bedrock-runtime-fips">>) andalso
                                (Tail =:= Legacy orelse Tail =:= Dual)
                        ->
                            {runtime, Region};
                        _ ->
                            null
                    end
            end;
        _ ->
            null
    end.

%% Require a service root without ambiguous path or authority components.
-doc false.
-spec root_url(binary()) -> binary().
root_url(Value) ->
    #{scheme := Scheme, host := Host} = URL = uri_string:parse(Value),
    check(string:lowercase(Scheme) =:= <<"https">> andalso Host =/= <<>>),
    check(
        not lists:any(
            fun(Key) ->
                maps:is_key(Key, URL)
            end,
            [userinfo, query, fragment]
        )
    ),
    Port = maps:get(port, URL, 443),
    check(is_integer(Port) andalso Port > 0 andalso Port =< 65535),
    Value.

%% Reject unknown provider configuration keys.
-spec keys(vertex_options() | bedrock_options(), [atom()]) -> ok.
keys(Options, Allowed) ->
    check(is_map(Options)),
    check(
        lists:all(
            fun(Key) ->
                lists:member(Key, Allowed)
            end,
            maps:keys(Options)
        )
    ).

%% Read an optional field while respecting omission.
-spec optional(atom(), vertex_options() | bedrock_options()) -> term().
optional(Key, Options) ->
    case maps:get(Key, Options, null) of
        undefined -> null;
        Value -> Value
    end.

%% Require a binary when an optional provider string is supplied.
-spec optional_binary(atom(), map()) -> binary() | null.
optional_binary(Key, Options) ->
    Value = optional(Key, Options),
    check(
        Value =:= null orelse
            (is_binary(Value) andalso
                unicode:characters_to_binary(Value) =:= Value)
    ),
    Value.

%% Check callback arity for a supplied provider function.
-spec optional_fun(atom(), map()) -> fun(() -> term()) | null.
optional_fun(Key, Options) ->
    Value = optional(Key, Options),
    check(Value =:= null orelse is_function(Value, 0)),
    Value.

%% Read a nonempty environment setting as bytes.
-spec env(string()) -> binary() | null.
env(Name) ->
    case os:getenv(Name) of
        false -> null;
        Value -> unicode:characters_to_binary(Value)
    end.

%% Resolve a boolean setting with a supplied default.
-spec truthy(binary() | null, binary() | null) -> binary() | null.
truthy(null, Fallback) ->
    Fallback;
truthy(<<>>, Fallback) ->
    Fallback;
truthy(Value, _) ->
    Value.

%% Reject surrounding whitespace in provider identifiers.
-spec trimmed(binary() | null) -> binary() | null.
trimmed(null) ->
    null;
trimmed(Value) ->
    truthy(string:trim(Value), null).

%% Accept an absent credential or a nonempty value.
-spec nonempty_or_null(binary() | null) -> ok.
nonempty_or_null(null) ->
    ok;
nonempty_or_null(Value) ->
    check(string:trim(Value) =/= <<>>).

%% Require the endpoint component to match its expected pattern.
-spec match(nonempty_binary(), nonempty_binary()) -> ok.
match(Value, Pattern) ->
    check(is_binary(Value)),
    check(re:run(Value, Pattern) =/= nomatch).

%% Stop provider construction when a prerequisite fails.
-spec check(true) -> ok.
check(true) ->
    ok;
check(false) ->
    throw(invalid).

%% Normalize validation failures without leaking provider configuration.
-spec protect(fun(() -> {ok, provider()})) -> {ok, provider()} | {error, openai:error()}.
protect(Fun) ->
    try
        Fun()
    catch
        _:_ -> failure()
    end.

%% Return a safe error for an unsupported provider configuration.
-spec failure() -> {error, openai:error()}.
failure() ->
    {error, #{kind => invalid_argument, message => <<"Invalid provider configuration">>}}.
