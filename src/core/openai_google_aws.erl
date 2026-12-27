%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_google_aws).

-moduledoc "Internal AWS subject assertion for Google federation; no AWS API request is sent.".

-export([subject/4, assertion/2]).

%% Google AWS federation only queries the selected IMDS source, never arbitrary
%% metadata endpoints. The existing allowlist still validates every request.
-type federation_metadata() :: #{
    kind := aws_imds,
    timeout := openai_timeout:phases(),
    test_peer =>
        {inet:ip_address(), inet:port_number()}
        | #{binary() => {inet:ip_address(), inet:port_number()}}
}.
-type auth_owner() :: #{target := {pid(), reference()}, view := reference()}.
%% Federation assertion and metadata I/O share the existing auth-owned context.
-type federation_runtime() :: #{
    target := {pid(), reference()},
    view := reference(),
    phases := openai_timeout:phases(),
    signing_timestamp := binary()
}.
-type metadata_request() :: #{url := binary(), headers := openai_request:headers()}.
-type assertion_scope() :: #{
    verification_url := binary(),
    region := binary(),
    audience := binary(),
    timestamp := binary()
}.

-doc "Build a signed AWS subject token for Google federation.".
-spec subject(map(), binary(), map(), federation_runtime()) ->
    binary().
subject(CredentialSource, Audience, Options, #{
    target := Target, view := View, phases := Phases, signing_timestamp := Timestamp
}) ->
    <<"aws1">> = maps:get(<<"environment_id">>, CredentialSource),
    MetadataOptions = (maps:with([test_peer], Options))#{kind => aws_imds, timeout => Phases},
    Region =
        case os:getenv("AWS_REGION") of
            false ->
                case os:getenv("AWS_DEFAULT_REGION") of
                    false ->
                        Zone = get(
                            MetadataOptions,
                            #{
                                url => maps:get(<<"region_url">>, CredentialSource),
                                headers => headers(CredentialSource, MetadataOptions, Target, View)
                            },
                            #{target => Target, view => View}
                        ),
                        binary:part(Zone, 0, byte_size(Zone) - 1);
                    Default ->
                        bytes(Default)
                end;
            Given ->
                bytes(Given)
        end,
    Credentials =
        case {os:getenv("AWS_ACCESS_KEY_ID"), os:getenv("AWS_SECRET_ACCESS_KEY")} of
            {AccessKeyID, SecretAccessKey} when
                is_list(AccessKeyID),
                AccessKeyID =/= [],
                is_list(SecretAccessKey),
                SecretAccessKey =/= []
            ->
                #{
                    access_key_id => bytes(AccessKeyID),
                    secret_access_key => bytes(SecretAccessKey),
                    session_token =>
                        case os:getenv("AWS_SESSION_TOKEN") of
                            false -> null;
                            Value -> bytes(Value)
                        end
                };
            _ ->
                Headers = headers(CredentialSource, MetadataOptions, Target, View),
                Root = maps:get(<<"url">>, CredentialSource),
                Role = get(MetadataOptions, #{url => Root, headers => Headers}, #{
                    target => Target, view => View
                }),
                URL = <<(string:trim(Root, trailing, "/"))/binary, "/", Role/binary>>,
                Data = json:decode(
                    get(MetadataOptions, #{url => URL, headers => Headers}, #{
                        target => Target, view => View
                    })
                ),
                #{
                    access_key_id => maps:get(<<"AccessKeyId">>, Data),
                    secret_access_key => maps:get(<<"SecretAccessKey">>, Data),
                    session_token => maps:get(<<"Token">>, Data, null)
                }
        end,
    Verification = binary:replace(
        maps:get(<<"regional_cred_verification_url">>, CredentialSource), <<"{region}">>, Region, [
            global
        ]
    ),
    assertion(
        #{
            verification_url => Verification,
            region => Region,
            audience => Audience,
            timestamp => Timestamp
        },
        Credentials
    ).

-doc "Serialize the signed identity request as a federation assertion.".
-spec assertion(assertion_scope(), openai_sigv4:credentials()) -> binary().
assertion(
    #{verification_url := URL, region := Region, audience := Audience, timestamp := Timestamp},
    Credentials0
) ->
    #{scheme := <<"https">>} = uri_string:parse(URL),
    Credentials =
        case maps:get(session_token, Credentials0, null) of
            null -> maps:remove(session_token, Credentials0);
            _ -> Credentials0
        end,
    Wire = #{
        method => <<"POST">>,
        target => <<"/">>,
        url => URL,
        body => <<>>,
        headers => [{<<"host">>, maps:get(host, uri_string:parse(URL))}]
    },
    {ok, Signed} = openai_sigv4:sign_google(Wire, Credentials, Region, Timestamp),
    Headers = [{<<"x-goog-cloud-target-resource">>, Audience} | maps:get(headers, Signed)],
    Data = iolist_to_binary(
        json:encode(#{
            <<"url">> => URL,
            <<"method">> => <<"POST">>,
            <<"headers">> => [#{<<"key">> => Key, <<"value">> => Value} || {Key, Value} <- Headers]
        })
    ),
    %% Python quote preserves slash; this value is encoded again by the STS form.
    iolist_to_binary([
        case Char of
            Byte when Byte >= $a, Byte =< $z; Byte >= $A, Byte =< $Z; Byte >= $0, Byte =< $9 ->
                <<Byte>>;
            Byte when Byte =:= $-; Byte =:= $_; Byte =:= $.; Byte =:= $~; Byte =:= $/ -> <<Byte>>;
            Byte ->
                <<$%, (hex(Byte bsr 4)), (hex(Byte band 15))>>
        end
     || <<Char>> <= Data
    ]).

%% Include the Google target resource in the signed headers.
-spec headers(map(), map(), {pid(), reference()}, reference()) -> openai_request:headers().
headers(CredentialSource, MetadataOptions, Target, View) ->
    case maps:find(<<"imdsv2_session_token_url">>, CredentialSource) of
        error ->
            [];
        {ok, URL} ->
            {ok, #{status := 200, body := Token}} = openai_metadata:fetch(
                MetadataOptions#{method => put},
                #{
                    url => URL,
                    headers => [{<<"X-aws-ec2-metadata-token-ttl-seconds">>, <<"300">>}],
                    query => []
                },
                #{target => Target, view => View}
            ),
            [{<<"X-aws-ec2-metadata-token">>, Token}]
    end.

%% Read a credential field using the supplied default.
-spec get(federation_metadata(), metadata_request(), auth_owner()) -> binary().
get(MetadataOptions, #{url := URL, headers := Headers}, #{target := Target, view := View}) ->
    {ok, #{status := 200, body := Body}} = openai_metadata:fetch(
        MetadataOptions, #{url => URL, headers => Headers, query => []}, #{
            target => Target, view => View
        }
    ),
    Body.

%% Convert text to bytes before signing.
-spec bytes(string()) -> binary().
bytes(Value) ->
    Bytes = unicode:characters_to_binary(Value),
    true = is_binary(Bytes),
    Bytes.

%% Encode digest bytes as hexadecimal.
-spec hex(byte()) -> integer().
hex(Nibble) when Nibble < 10 ->
    $0 + Nibble;
hex(Nibble) ->
    $A + Nibble - 10.
