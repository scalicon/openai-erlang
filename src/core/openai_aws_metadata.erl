%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_aws_metadata).

-moduledoc "Internal container/instance metadata credentials, with the narrow metadata transport.".

-export([select/1, select/2, refresh/3, expiration/4]).

-type auth_owner() :: #{target := {pid(), reference()}, view := reference()}.
%% Source-specific retries count remaining attempts. Allowlist/budgets are still
%% taken from source(), not arbitrary API request configuration.
-type metadata_request() :: #{url := binary(), headers := openai_request:headers()}.

-type source() :: #{
    kind := aws_ecs | aws_imds,
    url := binary(),
    timeout := non_neg_integer(),
    attempts := non_neg_integer(),
    test_peer => term(),
    v1_disabled => boolean()
}.

%% Only an individual metadata HTTP attempt adds method/JSON validation flags.
-type attempt_source() :: #{
    kind := aws_ecs | aws_imds,
    url := binary(),
    timeout := non_neg_integer(),
    attempts := non_neg_integer(),
    test_peer => term(),
    method => get | put,
    json_response => boolean(),
    v1_disabled => boolean()
}.

-doc "Choose the available container or instance metadata source.".
-spec select(map()) -> {ok, source()} | absent.
select(Config) ->
    case select(ecs, Config) of
        absent -> select(imds, Config);
        Result -> Result
    end.

-doc "Resolve the metadata endpoint from the selected settings.".
-spec select(ecs | imds, map()) -> {ok, source()} | absent.
select(ecs, Config) ->
    case
        {
            os:getenv("AWS_CONTAINER_CREDENTIALS_RELATIVE_URI"),
            os:getenv("AWS_CONTAINER_CREDENTIALS_FULL_URI")
        }
    of
        {Relative, _} when is_list(Relative) ->
            {ok,
                routing(Config, #{
                    kind => aws_ecs,
                    url => <<"http://169.254.170.2", (bytes(Relative))/binary>>,
                    timeout => 2000,
                    attempts => 3
                })};
        {false, Full} when is_list(Full) ->
            {ok,
                routing(Config, #{
                    kind => aws_ecs,
                    url => bytes(Full),
                    timeout => 2000,
                    attempts => 3
                })};
        _ ->
            absent
    end;
select(imds, Config) ->
    case string:lowercase(env("AWS_EC2_METADATA_DISABLED", <<"false">>)) of
        <<"true">> ->
            absent;
        _ ->
            Base =
                case os:getenv("AWS_EC2_METADATA_SERVICE_ENDPOINT") of
                    false ->
                        case
                            string:lowercase(
                                env("AWS_EC2_METADATA_SERVICE_ENDPOINT_MODE", <<"ipv4">>)
                            )
                        of
                            <<"ipv4">> -> <<"http://169.254.169.254">>;
                            <<"ipv6">> -> <<"http://[fd00:ec2::254]">>
                        end;
                    Given ->
                        string:trim(bytes(Given), trailing, "/")
                end,
            {ok,
                routing(Config, #{
                    kind => aws_imds,
                    url => Base,
                    timeout => setting(
                        "AWS_METADATA_SERVICE_TIMEOUT", <<"metadata_service_timeout">>, Config, 1
                    ) * 1000,
                    attempts => setting(
                        "AWS_METADATA_SERVICE_NUM_ATTEMPTS",
                        <<"metadata_service_num_attempts">>,
                        Config,
                        1
                    ),
                    v1_disabled => string:lowercase(
                        env(
                            "AWS_EC2_METADATA_V1_DISABLED",
                            maps:get(<<"ec2_metadata_v1_disabled">>, Config, <<"false">>)
                        )
                    ) =:= <<"true">>
                })}
    end.

-doc "Fetch temporary credentials within the current refresh budget.".
-spec refresh(map(), {pid(), reference()}, reference()) -> {ok, map()} | {error, openai:error()}.
refresh(#{kind := Kind} = Source, Target, View) ->
    try
        Data =
            case Kind of
                aws_ecs ->
                    Headers = container_headers(),
                    response(Source, #{url => maps:get(url, Source), headers => Headers}, #{
                        target => Target, view => View
                    });
                aws_imds ->
                    Token = token(Source, Target, View),
                    true = Token =/= null orelse not maps:get(v1_disabled, Source),
                    Headers =
                        case Token of
                            null -> [];
                            _ -> [{<<"x-aws-ec2-metadata-token">>, Token}]
                        end,
                    Root = <<
                        (maps:get(url, Source))/binary,
                        "/latest/meta-data/iam/security-credentials/"
                    >>,
                    {ok, #{status := 200, body := Roles}} = attempt(
                        Source,
                        #{url => Root, headers => Headers},
                        #{target => Target, view => View},
                        maps:get(attempts, Source)
                    ),
                    Role = Roles,
                    true =
                        re:run(Role, <<"\\A[A-Za-z0-9_+=,.@-]+\\z">>, [{capture, none}]) =:= match,
                    Result = response(
                        Source, #{url => <<Root/binary, Role/binary>>, headers => Headers}, #{
                            target => Target, view => View
                        }
                    ),
                    <<"Success">> = maps:get(<<"Code">>, Result),
                    Result
            end,
        #{
            <<"AccessKeyId">> := AccessKeyID,
            <<"SecretAccessKey">> := SecretAccessKey,
            <<"Token">> := TokenValue,
            <<"Expiration">> := Expiration
        } = Data,
        Time = calendar:rfc3339_to_system_time(binary_to_list(Expiration), [{unit, millisecond}]),
        {ok, #{
            credentials => #{
                access_key_id => AccessKeyID,
                secret_access_key => SecretAccessKey,
                session_token => TokenValue
            },
            expires => erlang:monotonic_time(millisecond) +
                expiration(Kind, Time, erlang:system_time(millisecond), 119 + rand:uniform(481)) -
                erlang:system_time(millisecond)
        }}
    catch
        _:_ -> failure()
    end.

%% Request a metadata session token before reading instance credentials.
-spec token(#{kind := aws_ecs | aws_imds, atom() => term()}, {pid(), reference()}, reference()) ->
    null | binary().
token(Source, Target, View) ->
    URL = <<(maps:get(url, Source))/binary, "/latest/api/token">>,
    Headers = [
        {<<"x-aws-ec2-metadata-token-ttl-seconds">>, <<"21600">>}, {<<"Content-Type">>, omit}
    ],
    Result = attempt(
        Source#{method => put},
        #{url => URL, headers => Headers},
        #{target => Target, view => View},
        maps:get(attempts, Source)
    ),
    case Result of
        {ok, #{status := 200, body := Token}} -> Token;
        {ok, #{status := 400}} -> error(invalid_imds_token_request);
        _ -> null
    end.

%% Decode the metadata result and check its expiration.
-spec response(attempt_source(), metadata_request(), auth_owner()) -> openai_request:json_value().
response(Source, #{url := URL, headers := Headers}, #{target := Target, view := View}) ->
    {ok, #{status := 200, body := Body}} = attempt(
        Source#{json_response => true},
        #{url => URL, headers => Headers},
        #{target => Target, view => View},
        maps:get(attempts, Source)
    ),
    json:decode(Body).

%% Perform one metadata request with the remaining timeout.
-spec attempt(attempt_source(), metadata_request(), auth_owner(), non_neg_integer()) ->
    openai_http:result().
attempt(_, #{url := _, headers := _}, #{target := _, view := _}, 0) ->
    failure();
attempt(Source, #{url := URL, headers := Headers}, #{target := Target, view := View}, Count) ->
    Result = openai_metadata:fetch(Source, #{url => URL, headers => Headers, query => []}, #{
        target => Target, view => View
    }),
    Valid =
        case Result of
            {ok, #{status := 200, body := ResponseBody}} ->
                case maps:get(json_response, Source, false) of
                    true ->
                        try
                            _ = json:decode(ResponseBody),
                            true
                        catch
                            _:_ -> false
                        end;
                    false ->
                        maps:get(method, Source, get) =:= put orelse ResponseBody =/= <<>>
                end;
            _ ->
                false
        end,
    case {Valid, Result} of
        {true, _} ->
            Result;
        {_, {ok, #{status := Status}}} when
            map_get(method, Source) =:= put,
            (Status =:= 400 orelse Status =:= 403 orelse Status =:= 404 orelse Status =:= 405)
        ->
            Result;
        {_, {error, #{kind := Kind}}} when
            Kind =:= cancelled; Kind =:= closed; Kind =:= cleanup_timeout
        ->
            Result;
        _ when Count > 1 ->
            Delay =
                case maps:get(kind, Source) of
                    aws_ecs -> 1000;
                    aws_imds -> 0
                end,
            receive
            after Delay ->
                attempt(
                    Source,
                    #{url => URL, headers => Headers},
                    #{target => Target, view => View},
                    Count - 1
                )
            end;
        _ ->
            Result
    end.

%% Prepare container authentication headers only when configured.
-spec container_headers() -> [{<<_:104>>, binary()}].
container_headers() ->
    Token =
        case os:getenv("AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE") of
            false ->
                env("AWS_CONTAINER_AUTHORIZATION_TOKEN", null);
            File ->
                {ok, Bytes} = file:read_file(File),
                Bytes
        end,
    case Token of
        null ->
            [];
        _ ->
            true = binary:match(Token, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch,
            [{<<"Authorization">>, Token}]
    end.

%% Read a metadata setting with its fallback.
-spec setting(nonempty_string(), binary(), #{binary() => binary()}, 1) -> non_neg_integer().
setting(Name, Key, Config, Default) ->
    Number = binary_to_integer(env(Name, maps:get(Key, Config, integer_to_binary(Default)))),
    true = Number >= 0,
    Number.

%% Use the fallback when the environment setting is absent.
-spec env(nonempty_string(), binary() | null) -> binary() | null.
env(Name, Default) ->
    case os:getenv(Name) of
        false -> Default;
        Value -> bytes(Value)
    end.

%% Convert environment text to bytes for the metadata request.
-spec bytes(string()) -> binary().
bytes(Value) ->
    Bytes = unicode:characters_to_binary(Value),
    true = is_binary(Bytes),
    Bytes.

-ifdef(TEST).

%% Pass the configured metadata peer to the local test transport.
-spec routing(map(), source()) -> source().
routing(Config, Source) ->
    case maps:find(test_metadata_peer, Config) of
        {ok, Peer} -> Source#{test_peer => Peer};
        error -> Source
    end.

-else.

%% Preserve the validated production route without applying endpoint overrides.
-spec routing(map(), source()) -> source().
routing(_, Source) ->
    Source.

-endif.

%% Report failure without including metadata contents.
-spec failure() -> {error, #{kind := credential_provider_failed, message := <<_:248>>}}.
failure() ->
    {error, #{kind => credential_provider_failed, message => <<"AWS metadata acquisition failed">>}}.

-doc "Determine the lifetime of credentials returned by the metadata service.".
-spec expiration(aws_ecs | aws_imds, integer(), integer(), 120..600) -> integer().
expiration(aws_imds, Expires, Now, Jitter) ->
    Window = (900 + Jitter) * 1000,
    case Now >= Expires - Window of
        true -> Now + Window;
        false -> Expires
    end;
expiration(aws_ecs, Expires, _, _) ->
    Expires.
