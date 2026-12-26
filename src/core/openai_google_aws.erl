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
subject(S, Audience, Options, #{
    target := Target, view := View, phases := Phases, signing_timestamp := Timestamp
}) ->
    <<"aws1">> = maps:get(<<"environment_id">>, S),
    M = (maps:with([test_peer], Options))#{kind => aws_imds, timeout => Phases},
    Region =
        case os:getenv("AWS_REGION") of
            false ->
                case os:getenv("AWS_DEFAULT_REGION") of
                    false ->
                        Zone = get(
                            M,
                            #{
                                url => maps:get(<<"region_url">>, S),
                                headers => headers(S, M, Target, View)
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
            {A, B} when is_list(A), A =/= [], is_list(B), B =/= [] ->
                #{
                    access_key_id => bytes(A),
                    secret_access_key => bytes(B),
                    session_token =>
                        case os:getenv("AWS_SESSION_TOKEN") of
                            false -> null;
                            V -> bytes(V)
                        end
                };
            _ ->
                H = headers(S, M, Target, View),
                Root = maps:get(<<"url">>, S),
                Role = get(M, #{url => Root, headers => H}, #{target => Target, view => View}),
                URL = <<(string:trim(Root, trailing, "/"))/binary, "/", Role/binary>>,
                Data = json:decode(
                    get(M, #{url => URL, headers => H}, #{target => Target, view => View})
                ),
                #{
                    access_key_id => maps:get(<<"AccessKeyId">>, Data),
                    secret_access_key => maps:get(<<"SecretAccessKey">>, Data),
                    session_token => maps:get(<<"Token">>, Data, null)
                }
        end,
    Verification = binary:replace(
        maps:get(<<"regional_cred_verification_url">>, S), <<"{region}">>, Region, [global]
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
    H = [{<<"x-goog-cloud-target-resource">>, Audience} | maps:get(headers, Signed)],
    Data = iolist_to_binary(
        json:encode(#{
            <<"url">> => URL,
            <<"method">> => <<"POST">>,
            <<"headers">> => [#{<<"key">> => K, <<"value">> => V} || {K, V} <- H]
        })
    ),
    %% Python quote preserves slash; this value is encoded again by the STS form.
    iolist_to_binary([
        case C of
            X when X >= $a, X =< $z; X >= $A, X =< $Z; X >= $0, X =< $9 -> <<X>>;
            X when X =:= $-; X =:= $_; X =:= $.; X =:= $~; X =:= $/ -> <<X>>;
            X -> <<$%, (hex(X bsr 4)), (hex(X band 15))>>
        end
     || <<C>> <= Data
    ]).

%% Include the Google target resource in the signed headers.
-spec headers(map(), map(), {pid(), reference()}, reference()) -> openai_request:headers().
headers(S, M, Target, View) ->
    case maps:find(<<"imdsv2_session_token_url">>, S) of
        error ->
            [];
        {ok, URL} ->
            {ok, #{status := 200, body := Token}} = openai_metadata:fetch(
                M#{method => put},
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
get(M, #{url := URL, headers := H}, #{target := Target, view := View}) ->
    {ok, #{status := 200, body := Body}} = openai_metadata:fetch(
        M, #{url => URL, headers => H, query => []}, #{target => Target, view => View}
    ),
    Body.

%% Convert text to bytes before signing.
-spec bytes(string()) -> binary().
bytes(Value) ->
    B = unicode:characters_to_binary(Value),
    true = is_binary(B),
    B.

%% Encode digest bytes as hexadecimal.
-spec hex(byte()) -> integer().
hex(N) when N < 10 ->
    $0 + N;
hex(N) ->
    $A + N - 10.
