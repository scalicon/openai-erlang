%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_native_auth).

-moduledoc "Internal native credential acquisition; executable sources are never launched.".

-export([refresh/2, refresh/4, region/1]).

-type auth_owner() :: #{
    target := {pid(), reference()} | {select, {pid(), reference()} | undefined} | undefined,
    view := reference() | undefined
}.
-type acquired() :: #{
    state := map(),
    credentials := openai_sigv4:credentials() | null,
    expires := integer() | infinity | pending
}.

%% Native discovery carries one auth owner/view while recursive profile traversal
%% retains its own visited set; executable/MFA gates are unchanged.

-type target() :: {pid(), reference()} | undefined | {select, {pid(), reference()} | undefined}.
-type acquisition() :: {ok, acquired()} | {error, openai:error()}.

-doc "Start a refresh using the configured provider chain.".
-spec refresh(openai_providers:definition(), map()) -> {ok, map()} | {error, openai:error()}.
refresh(#{name := bedrock} = Definition, State) ->
    refresh(Definition, State, undefined, undefined);
refresh(_, _) ->
    failure(unsupported_option).

-doc "Refresh the selected provider under the caller's timeout and ownership rules.".
-spec refresh(
    openai_providers:definition(),
    map(),
    {pid(), reference()} | undefined,
    reference() | undefined
) ->
    {ok, map()} | {error, openai:error()}.
refresh(#{name := bedrock, source := Source}, State, Target, View) ->
    try
        Credential = acquire(
            Source, with_sink(State, maps:get(source_sink, Source, undefined)), Target, View
        ),
        case Credential of
            {ok, #{credentials := Value, expires := Expires, state := Selected}} ->
                Refresh =
                    case Expires of
                        infinity -> infinity;
                        _ -> Expires - 900000
                    end,
                {ok, #{
                    token => Value, expires => Expires, refresh => Refresh, source_state => Selected
                }};
            Error ->
                Error
        end
    catch
        _:_ -> failure(credential_provider_failed)
    end;
refresh(_, _, _, _) ->
    failure(unsupported_option).

%% Dispatch credential acquisition to the configured source.
-spec acquire(map(), map(), target(), reference() | undefined) -> acquisition().
acquire(_, #{type := aws_remote} = State, Target, View) ->
    remote(State, Target, View);
acquire(_, #{type := aws_env}, _, _) ->
    case environment() of
        absent -> failure(credential_provider_failed);
        Result -> Result
    end;
acquire(_, #{type := aws_static, credentials := Credentials} = State, _, _) ->
    {ok, #{credentials => Credentials, expires => infinity, state => State}};
acquire(Source, _, Target, View) ->
    {Profile, Explicit} = profile(Source),
    ConfigBytes = file("AWS_CONFIG_FILE", ".aws/config"),
    SharedBytes = file("AWS_SHARED_CREDENTIALS_FILE", ".aws/credentials"),
    Config = service_config(
        source_config(Source, section(ConfigBytes, config_profile(Profile))), ConfigBytes
    ),
    true =
        not Explicit orelse has_section(ConfigBytes, config_profile(Profile)) orelse
            has_section(SharedBytes, Profile),
    case Explicit of
        true ->
            profile_credentials(Profile, Config, #{target => Target, view => View}, []);
        false ->
            case environment() of
                {ok, Env} ->
                    {ok, Env};
                absent ->
                    case nonempty_env("AWS_WEB_IDENTITY_TOKEN_FILE", null) of
                        null ->
                            profile_credentials(
                                Profile, Config, #{target => Target, view => View}, []
                            );
                        TokenFile ->
                            Web = Config#{
                                <<"web_identity_token_file">> => TokenFile,
                                <<"role_arn">> => nonempty_env(
                                    "AWS_ROLE_ARN", maps:get(<<"role_arn">>, Config, null)
                                ),
                                <<"role_session_name">> => nonempty_env(
                                    "AWS_ROLE_SESSION_NAME",
                                    maps:get(<<"role_session_name">>, Config, session_name())
                                )
                            },
                            remote(#{type => aws_remote, mode => web, config => Web}, Target, View)
                    end
            end
    end.

-doc "Resolve the AWS region from configuration and environment.".
-spec region(map()) -> {ok, binary()} | {error, openai:error()}.
region(Source) ->
    try
        {Profile, _} = profile(Source),
        Config = section(file("AWS_CONFIG_FILE", ".aws/config"), config_profile(Profile)),
        Shared = section(file("AWS_SHARED_CREDENTIALS_FILE", ".aws/credentials"), Profile),
        case maps:get(<<"region">>, maps:merge(Config, Shared), <<>>) of
            <<>> -> failure(credential_provider_failed);
            Region -> {ok, Region}
        end
    catch
        _:_ -> failure(credential_provider_failed)
    end.

%% Select the AWS profile used for discovery.
-spec profile(map()) -> {binary(), boolean()}.
profile(#{type := aws_profile, profile := Profile}) ->
    {Profile, true};
profile(_) ->
    Value = env("AWS_DEFAULT_PROFILE", env("AWS_PROFILE", <<"default">>)),
    {
        case Value of
            <<>> -> <<"default">>;
            _ -> Value
        end,
        false
    }.

%% Locate the profile in the shared AWS configuration.
-spec config_profile(nonempty_binary()) -> nonempty_binary().
config_profile(<<"default">>) ->
    <<"default">>;
config_profile(Profile) ->
    <<"profile ", Profile/binary>>.

%% Collect the static credentials provided by the environment.
-spec environment() -> absent | {ok, acquired()}.
environment() ->
    case env("AWS_ACCESS_KEY_ID", <<>>) of
        <<>> ->
            absent;
        Access ->
            Secret = env("AWS_SECRET_ACCESS_KEY", <<>>),
            true = Secret =/= <<>>,
            Token = nonempty_env("AWS_SECURITY_TOKEN", nonempty_env("AWS_SESSION_TOKEN", null)),
            Expires = expiry(nonempty_env("AWS_CREDENTIAL_EXPIRATION", null)),
            {ok, #{
                state => #{type => aws_env},
                credentials => #{
                    access_key_id => Access,
                    secret_access_key => Secret,
                    session_token => Token
                },
                expires => Expires
            }}
    end.

%% Resolve profile credentials while tracking nested role lookups.
-spec profile_credentials(binary(), map(), auth_owner(), [binary()]) ->
    {ok, acquired()} | {error, openai:error()}.
profile_credentials(Profile, Config, #{target := Target, view := View}, Visited) ->
    Shared = section(file("AWS_SHARED_CREDENTIALS_FILE", ".aws/credentials"), Profile),
    Full = maps:merge(Config, Shared),
    %% Higher-priority role/web-identity/SSO modes must not silently fall through
    %% to a lower-priority static credential. They remain explicit open modes.
    case Full of
        #{<<"web_identity_token_file">> := _} ->
            remote(
                #{
                    type => aws_remote,
                    mode => web,
                    config => Full#{
                        <<"role_session_name">> => maps:get(
                            <<"role_session_name">>, Full, session_name()
                        )
                    }
                },
                Target,
                View
            );
        #{<<"role_arn">> := _} ->
            role(Profile, Full, #{target => Target, view => View}, Visited);
        #{<<"sso_session">> := _} ->
            sso(Full, Target, View);
        #{<<"sso_start_url">> := _} ->
            sso(Full, Target, View);
        _ ->
            case static(Shared) of
                absent -> lower_profile(Full, Config, Target, View);
                Result -> Result
            end
    end.

%% Acquire source credentials and exchange them for the configured role.
-spec role(binary(), map(), auth_owner(), [binary()]) ->
    {ok, acquired()} | {error, openai:error()}.
role(Profile, Full, #{target := Target, view := View}, Visited) ->
    case
        maps:is_key(<<"mfa_serial">>, Full) andalso
            not is_function(maps:get(mfa_token_provider, Full, undefined), 1)
    of
        true ->
            failure(unsupported_option);
        false ->
            Source = maps:get(<<"source_profile">>, Full, null),
            Named = maps:get(<<"credential_source">>, Full, null),
            true = (Source =/= null) =/= (Named =/= null),
            Base =
                case {Source, Named} of
                    {null, <<"Environment">>} ->
                        environment();
                    {null, <<"EcsContainer">>} ->
                        metadata(
                            ecs, maps:remove(source_sink, Full), selection_target(Target), View
                        );
                    {null, <<"Ec2InstanceMetadata">>} ->
                        metadata(
                            imds, maps:remove(source_sink, Full), selection_target(Target), View
                        );
                    {null, _} ->
                        failure(unsupported_option);
                    {Profile, null} ->
                        static(Full);
                    {SourceProfile, null} ->
                        true = not lists:member(SourceProfile, [Profile | Visited]),
                        Config0 = section(
                            file("AWS_CONFIG_FILE", ".aws/config"), config_profile(SourceProfile)
                        ),
                        Config = service_config(
                            source_config(maps:remove(source_sink, Full), Config0),
                            file("AWS_CONFIG_FILE", ".aws/config")
                        ),
                        profile_credentials(
                            SourceProfile,
                            Config,
                            #{target => selection_target(Target), view => View},
                            [
                                Profile | Visited
                            ]
                        )
                end,
            case Base of
                {ok, Snapshot} ->
                    remote(
                        #{
                            type => aws_remote,
                            mode => role,
                            base => Snapshot,
                            config => Full#{
                                <<"role_session_name">> => maps:get(
                                    <<"role_session_name">>, Full, session_name()
                                )
                            }
                        },
                        Target,
                        View
                    );
                {error, _} = Error ->
                    Error;
                absent ->
                    failure(credential_provider_failed)
            end
    end.

%% Run the remote credential exchange for the selected provider.
-spec remote(map(), target(), reference() | undefined) -> acquisition().
remote(State, {select, Target}, View) ->
    case maps:get(mode, State) of
        metadata ->
            remote_state(State, Target, View);
        login ->
            case openai_aws_auth:login_load(maps:get(cache_file, State)) of
                {ok, Value} -> {ok, Value#{state => State#{loaded => true}}};
                Error -> Error
            end;
        _ ->
            {ok, #{credentials => null, expires => pending, state => State}}
    end;
remote(State, Target, View) ->
    Sink = maps:get(source_sink, State, maps:get(source_sink, maps:get(config, State), undefined)),
    case maps:get(mode, State) of
        metadata -> ok;
        login -> ok;
        _ -> openai_auth_cache:publish(Sink, State)
    end,
    remote_state(State, Target, View).

%% Find the recipient for source selection updates.
-spec selection_target(target()) -> {select, {pid(), reference()} | undefined}.
selection_target({select, _} = Target) ->
    Target;
selection_target(Target) ->
    {select, Target}.

%% Keep selection notifications scoped to the acquisition call.
-spec with_sink(map(), undefined | {pid(), reference(), reference()}) -> map().
with_sink(#{type := aws_remote} = State, Sink) ->
    State#{source_sink => Sink};
with_sink(State, _) ->
    State.

%% Retain refresh state for the chosen remote provider.
-spec remote_state(map(), {pid(), reference()} | undefined, reference() | undefined) ->
    acquisition().
remote_state(_, undefined, _) ->
    failure(unsupported_option);
remote_state(#{mode := login, config := Config, cache_file := File} = State, Target, View) ->
    Sink = maps:get(source_sink, State, maps:get(source_sink, Config, undefined)),
    Extra = #{
        source_sink => Sink,
        source_snapshot => State#{loaded => true},
        login_refresh => maps:get(loaded, State, false)
    },
    case openai_aws_auth:login(maps:merge(Config, Extra), File, Target, View) of
        {ok, Value} -> {ok, Value#{state => State#{loaded => true}}};
        Error -> Error
    end;
remote_state(#{mode := metadata, config := Config} = State, Target, View) ->
    case openai_aws_metadata:refresh(Config, Target, View) of
        {ok, Value} -> {ok, Value#{state => State}};
        Error -> Error
    end;
remote_state(#{mode := sso, config := Config, cache_file := CacheFile} = State, Target, View) ->
    case
        openai_aws_auth:sso(Config, CacheFile, maps:get(token_snapshot, State, undefined), #{
            target => Target, view => View
        })
    of
        {ok, #{token_snapshot := Token} = Value} ->
            {ok, (maps:remove(token_snapshot, Value))#{state => State#{token_snapshot => Token}}};
        Error ->
            Error
    end;
remote_state(#{mode := Mode, config := Config} = State, {_, _} = Target, View) ->
    {Action, Authentication, Extra, New} =
        case Mode of
            web ->
                {ok, Bytes} = file:read_file(maps:get(<<"web_identity_token_file">>, Config)),
                true = unicode:characters_to_binary(Bytes) =:= Bytes,
                {<<"AssumeRoleWithWebIdentity">>, null, [{<<"WebIdentityToken">>, Bytes}], State};
            role ->
                Base = maps:get(base, State),
                Now = erlang:monotonic_time(millisecond),
                Current =
                    case maps:get(expires, Base) of
                        pending ->
                            {ok, Updated} = acquire(#{}, maps:get(state, Base), Target, View),
                            Updated;
                        Expiry when is_number(Expiry), Expiry - Now =< 900000 ->
                            {ok, Updated} = acquire(#{}, maps:get(state, Base), Target, View),
                            Updated;
                        _ ->
                            Base
                    end,
                UpdatedState = State#{base := Current},
                openai_auth_cache:publish(
                    maps:get(source_sink, State, maps:get(source_sink, Config, undefined)),
                    UpdatedState
                ),
                {MFAFields, FinalState} = mfa_fields(Config, UpdatedState),
                {<<"AssumeRole">>, maps:get(credentials, Current), MFAFields, FinalState}
        end,
    Optional =
        case Mode of
            role ->
                optional_fields(Config, [
                    {<<"external_id">>, <<"ExternalId">>},
                    {<<"duration_seconds">>, <<"DurationSeconds">>}
                ]);
            web ->
                []
        end,
    Fields =
        [
            {<<"Action">>, Action},
            {<<"RoleArn">>, maps:get(<<"role_arn">>, Config)},
            {<<"RoleSessionName">>, maps:get(<<"role_session_name">>, Config)}
        ] ++ Extra ++
            Optional,
    case openai_aws_auth:sts(Config, Authentication, Fields, #{target => Target, view => View}) of
        {ok, Value} -> {ok, Value#{state => New}};
        Error -> Error
    end.

%% Publish the once-only state before application code or STS. Failure and
%% cancellation must not cause an automatic second token request on this view.
-spec mfa_fields(map(), map()) -> {[{binary(), binary()}], map()}.
mfa_fields(#{<<"mfa_serial">> := Serial, mfa_token_provider := Callback} = Config, State) ->
    false = maps:get(mfa_attempted, State, false),
    Attempted = State#{mfa_attempted => true},
    openai_auth_cache:publish(
        maps:get(source_sink, State, maps:get(source_sink, Config, undefined)), Attempted
    ),
    Token = Callback(Serial),
    true = is_binary(Token) andalso byte_size(Token) > 0,
    true = unicode:characters_to_binary(Token) =:= Token,
    nomatch = binary:match(Token, [<<0>>, <<"\r">>, <<"\n">>]),
    {[{<<"SerialNumber">>, Serial}, {<<"TokenCode">>, Token}], Attempted};
mfa_fields(_, State) ->
    {[], State}.

%% Copy optional credential fields when present.
-spec optional_fields(#{binary() => term()}, nonempty_list({binary(), binary()})) ->
    [{binary(), binary()}].
optional_fields(Config, Keys) ->
    [
        {Wire, Value}
     || {Key, Wire} <- Keys, Value <- [maps:get(Key, Config, null)], is_binary(Value)
    ].

%% Generate a role session name when none is configured.
-spec session_name() -> <<_:64, _:_*8>>.
session_name() ->
    <<"botocore-session-", (integer_to_binary(erlang:system_time(second)))/binary>>.

%% Resolve the SSO session referenced by the selected profile.
-spec sso(map(), target(), reference() | undefined) -> acquisition().
sso(Full, Target, View) ->
    Session = maps:get(<<"sso_session">>, Full, null),
    {ProfileConfig, CacheKey} =
        case Session of
            null ->
                {Full, maps:get(<<"sso_start_url">>, Full)};
            Name ->
                Config = section(
                    file("AWS_CONFIG_FILE", ".aws/config"), <<"sso-session ", Name/binary>>
                ),
                lists:foreach(
                    fun(Key) ->
                        case maps:find(Key, Full) of
                            {ok, Value} -> true = Value =:= maps:get(Key, Config);
                            error -> ok
                        end
                    end,
                    [<<"sso_start_url">>, <<"sso_region">>]
                ),
                {maps:merge(Full, Config), Name}
        end,
    true = lists:all(
        fun(Key) ->
            Value = maps:get(Key, ProfileConfig),
            is_binary(Value) andalso Value =/= <<>>
        end,
        [<<"sso_start_url">>, <<"sso_region">>, <<"sso_account_id">>, <<"sso_role_name">>]
    ),
    Hash = string:lowercase(binary:encode_hex(crypto:hash(sha, CacheKey))),
    CacheFile = filename:join([
        sso_home(ProfileConfig), ".aws", "sso", "cache", binary_to_list(<<Hash/binary, ".json">>)
    ]),
    remote(
        #{type => aws_remote, mode => sso, config => ProfileConfig, cache_file => CacheFile},
        Target,
        View
    ).

-ifdef(TEST).

%% Merge the test source overrides into the credential lookup configuration.
-spec source_config(map(), #{binary() => binary() | map()}) -> map().
source_config(Source, Config) ->
    maps:merge(
        Config, maps:with([test_home, test_metadata_peer, source_sink, mfa_token_provider], Source)
    ).

%% Read SSO cache files relative to the configured fixture home.
-spec sso_home(map()) -> string().
sso_home(Config) ->
    maps:get(test_home, Config, default_home()).

-else.

%% Prepare the source profile used to assume a role.
-spec source_config(map(), map()) -> map().
source_config(Source, Config) ->
    maps:merge(Config, maps:with([source_sink, mfa_token_provider], Source)).

%% Find the SSO token cache under the selected home directory.
-spec sso_home(map()) -> string().
sso_home(_) ->
    default_home().

-endif.

%% Continue with lower priority profile credential sources.
-spec lower_profile(map(), map(), target(), reference() | undefined) -> acquisition().
lower_profile(#{<<"login_session">> := Session} = Full, _, Target, View) ->
    Directory =
        case os:getenv("AWS_LOGIN_CACHE_DIRECTORY") of
            false -> filename:join([default_home(), ".aws", "login", "cache"]);
            Given -> expand(Given)
        end,
    Hash = string:lowercase(binary:encode_hex(crypto:hash(sha256, Session))),
    File = filename:join(Directory, binary_to_list(<<Hash/binary, ".json">>)),
    remote(#{type => aws_remote, mode => login, config => Full, cache_file => File}, Target, View);
lower_profile(Full, Config, Target, View) ->
    case
        maps:is_key(<<"login_session">>, Full) orelse
            maps:is_key(<<"credential_process">>, Full)
    of
        true ->
            failure(unsupported_option);
        false ->
            case static(Config) of
                absent ->
                    case legacy() of
                        absent -> metadata(default, Full, Target, View);
                        Credentials -> Credentials
                    end;
                Result ->
                    Result
            end
    end.

%% Resolve instance or container metadata credentials.
-spec metadata(default | ecs | imds, map(), target(), reference() | undefined) -> acquisition().
metadata(_, _, undefined, _) ->
    failure(unsupported_option);
metadata(Mode, Config, Target, View) ->
    Selected =
        case Mode of
            default -> openai_aws_metadata:select(Config);
            _ -> openai_aws_metadata:select(Mode, Config)
        end,
    case Selected of
        absent ->
            failure(credential_provider_failed);
        {ok, Source} ->
            remote(#{type => aws_remote, mode => metadata, config => Source}, Target, View)
    end.

%% Check the legacy credential file selected by the environment.
-spec legacy() -> absent | {ok, acquired()}.
legacy() ->
    case os:getenv("AWS_CREDENTIAL_FILE") of
        false ->
            boto_files();
        Path ->
            {ok, Bytes} = file:read_file(expand(Path)),
            Pairs = lists:foldl(
                fun(Line, Acc) ->
                    case binary:split(Line, <<"=">>) of
                        [Key, Value] -> Acc#{string:trim(Key) => string:trim(Value)};
                        _ -> Acc
                    end
                end,
                #{},
                binary:split(Bytes, <<"\n">>, [global])
            ),
            case maps:find(<<"AWSAccessKeyId">>, Pairs) of
                error ->
                    boto_files();
                {ok, Access} ->
                    static(#{
                        <<"aws_access_key_id">> => Access,
                        <<"aws_secret_access_key">> => maps:get(<<"AWSSecretKey">>, Pairs)
                    })
            end
    end.

%% List the default Boto credential file locations.
-spec boto_files() -> absent | {ok, acquired()}.
boto_files() ->
    Paths =
        case os:getenv("BOTO_CONFIG") of
            false -> ["/etc/boto.cfg", filename:join(default_home(), ".boto")];
            Path -> [expand(Path)]
        end,
    boto_files(Paths).

%% Search the supplied Boto files for credentials.
-spec boto_files([file:filename_all()]) -> absent | {ok, acquired()}.
boto_files([]) ->
    absent;
boto_files([Path | Rest]) ->
    case file:read_file(Path) of
        {ok, Bytes} ->
            Config = maps:without(
                [<<"aws_session_token">>, <<"aws_security_token">>],
                section(Bytes, <<"Credentials">>)
            ),
            case static(Config) of
                absent -> boto_files(Rest);
                Credentials -> Credentials
            end;
        {error, enoent} ->
            boto_files(Rest);
        {error, _} ->
            error(credential_file_unavailable)
    end.

%% Resolve home and environment references in a configured path.
-spec expand(binary() | string()) -> binary() | string().
expand(Path) ->
    Expanded = expand_variables(unicode:characters_to_list(Path)),
    case Expanded of
        "~/" ++ Rest -> filename:join(default_home(), Rest);
        _ -> Expanded
    end.

%% Expand environment references embedded in the path.
-spec expand_variables(string()) -> string().
expand_variables([]) ->
    [];
expand_variables([$$, ${ | Rest]) ->
    {Name, Tail} = lists:splitwith(
        fun(Char) ->
            Char =/= $}
        end,
        Rest
    ),
    case Tail of
        [$} | Next] -> variable(Name, "${" ++ Name ++ "}") ++ expand_variables(Next);
        [] -> "${" ++ Rest
    end;
expand_variables([$$ | Rest]) ->
    {Name, Next} = lists:splitwith(
        fun(Char) ->
            (Char >= $a andalso Char =< $z) orelse (Char >= $A andalso Char =< $Z) orelse
                (Char >= $0 andalso Char =< $9) orelse Char =:= $_
        end,
        Rest
    ),
    variable(Name, "$" ++ Name) ++ expand_variables(Next);
expand_variables([Char | Rest]) ->
    [Char | expand_variables(Rest)].

%% Read a variable name and retain the unconsumed path.
-spec variable(string(), nonempty_string()) -> string().
variable(Name, Original) ->
    case Name of
        [] ->
            Original;
        _ ->
            case os:getenv(Name) of
                false -> Original;
                Value -> Value
            end
    end.

%% Construct credentials from static key material.
-spec static(map()) -> absent | {ok, acquired()}.
static(Config) ->
    case maps:get(<<"aws_access_key_id">>, Config, <<>>) of
        <<>> ->
            absent;
        Access ->
            Secret = maps:get(<<"aws_secret_access_key">>, Config, <<>>),
            true = Secret =/= <<>>,
            Token = maps:get(
                <<"aws_security_token">>,
                Config,
                maps:get(<<"aws_session_token">>, Config, null)
            ),
            Credentials = #{
                access_key_id => Access,
                secret_access_key => Secret,
                session_token => Token
            },
            {ok, #{
                credentials => Credentials,
                expires => infinity,
                state => #{type => aws_static, credentials => Credentials}
            }}
    end.

%% Interpret an optional credential expiration.
-spec expiry(null | binary()) -> infinity | integer().
expiry(null) ->
    infinity;
expiry(Value) ->
    At = calendar:rfc3339_to_system_time(binary_to_list(Value), [{unit, millisecond}]),
    erlang:monotonic_time(millisecond) + At - erlang:system_time(millisecond).

%% Read the selected credentials or configuration file.
-spec file(nonempty_list($A..$Z | $_), nonempty_list(1..127)) -> binary().
file(Environment, Relative) ->
    Path =
        case os:getenv(Environment) of
            false -> filename:join(default_home(), Relative);
            Given -> Given
        end,
    case file:read_file(expand(Path)) of
        {ok, Bytes} -> Bytes;
        {error, enoent} -> <<>>;
        {error, _} -> erlang:error(credential_file_unavailable)
    end.

%% Determine the default directory for user credentials.
-spec default_home() -> string().
default_home() ->
    case os:getenv("HOME") of
        false ->
            {ok, [[Home]]} = init:get_argument(home),
            Home;
        Home ->
            Home
    end.

%% Check whether the requested profile section exists.
-spec has_section(binary(), nonempty_binary()) -> boolean().
has_section(Bytes, Wanted) ->
    lists:any(
        fun(Line) ->
            case string:trim(Line) of
                <<"[", Rest/binary>> -> section_name(Rest) =:= Wanted;
                _ -> false
            end
        end,
        binary:split(Bytes, <<"\n">>, [global])
    ).

%% Keep nested profile/service dictionaries nested, never credential aliases.
-spec section(binary(), binary()) -> #{binary() => binary() | map()}.
section(Bytes, Wanted) ->
    {_, Result, _, _} = lists:foldl(
        fun(Line0, {Current, Acc, Parent, Seen}) ->
            Line = string:trim(Line0),
            case Line of
                <<>> ->
                    {Current, Acc, Parent, Seen};
                <<"#", _/binary>> ->
                    {Current, Acc, Parent, Seen};
                <<";", _/binary>> ->
                    {Current, Acc, Parent, Seen};
                <<"[", Rest/binary>> ->
                    Name = section_name(Rest),
                    false = maps:is_key(Rest, Seen),
                    Next =
                        case Name =:= Wanted of
                            true -> #{};
                            false -> Acc
                        end,
                    {Name, Next, null, Seen#{Rest => true}};
                _ when Current =:= Wanted ->
                    {ParentKey, ParentIndent} =
                        case Parent of
                            null -> {null, 0};
                            SectionName -> SectionName
                        end,
                    Indent = byte_size(Line0) - byte_size(string:trim(Line0, leading)),
                    Indented = Indent > ParentIndent,
                    case Indented andalso Parent =/= null of
                        true ->
                            Previous = maps:get(ParentKey, Acc),
                            Value =
                                case Previous of
                                    <<>> ->
                                        {Key, FieldValue} = ini_pair(Line),
                                        #{Key => FieldValue};
                                    SectionMap when is_map(SectionMap) ->
                                        {Key, FieldValue} = ini_pair(Line),
                                        SectionMap#{Key => FieldValue};
                                    PreviousValue when is_binary(PreviousValue) ->
                                        <<PreviousValue/binary, "\n", Line/binary>>
                                end,
                            {Current, Acc#{ParentKey := Value}, Parent, Seen};
                        false ->
                            {Key, FieldValue} = ini_pair(Line),
                            false = maps:is_key(Key, Acc),
                            {Current, Acc#{Key => FieldValue}, {Key, Indent}, Seen}
                    end;
                _ ->
                    {Current, Acc, Parent, Seen}
            end
        end,
        {undefined, #{}, null, #{}},
        binary:split(Bytes, <<"\n">>, [global])
    ),
    Result.

%% Split a configuration assignment into key and value.
-spec ini_pair(binary()) -> {binary(), binary()}.
ini_pair(Line) ->
    [RawKey, Value] = re:split(Line, <<"[=:]">>, [{parts, 2}, {return, binary}]),
    Key = string:lowercase(string:trim(RawKey)),
    true = Key =/= <<>>,
    {Key, string:trim(Value)}.

%% Normalize the profile section header.
-spec section_name(binary()) -> binary().
section_name(Rest) ->
    true = byte_size(Rest) > 0 andalso binary:last(Rest) =:= $],
    Name = binary:part(Rest, 0, byte_size(Rest) - 1),
    case binary:split(Name, <<" ">>) of
        [Prefix, <<Quote, Tail/binary>>] when Quote =:= $"; Quote =:= $' ->
            true = byte_size(Tail) > 0 andalso binary:last(Tail) =:= Quote,
            <<Prefix/binary, " ", (binary:part(Tail, 0, byte_size(Tail) - 1))/binary>>;
        _ ->
            Name
    end.

%% Extract per-service settings from the shared configuration.
-spec service_config(map(), binary()) -> map().
service_config(Config, Bytes) ->
    case maps:find(<<"services">>, Config) of
        {ok, Name} when is_binary(Name) ->
            Services = section(Bytes, <<"services ", Name/binary>>),
            Config#{
                <<"service_endpoints">> => maps:from_list([
                    {Key, URL}
                 || {Key, #{<<"endpoint_url">> := URL}} <- maps:to_list(Services)
                ])
            };
        _ ->
            Config
    end.

%% Fall back when an environment variable is missing or empty.
-spec nonempty_env(nonempty_list($A..$Z | $_ | $0..$9), binary() | null) -> binary() | null.
nonempty_env(Name, Default) ->
    case env(Name, Default) of
        <<>> -> Default;
        Value -> Value
    end.

%% Read an optional environment setting with a default.
-spec env(nonempty_string(), binary() | null) -> binary() | null.
env(Name, Default) ->
    case os:getenv(Name) of
        false -> Default;
        Value -> unicode:characters_to_binary(Value)
    end.

%% Report provider failure without leaking credential values.
-spec failure(credential_provider_failed | unsupported_option) ->
    {error, #{kind := credential_provider_failed | unsupported_option, message := <<_:368>>}}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Native credential acquisition did not complete">>}}.
