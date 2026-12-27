%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_metadata).

-moduledoc "Internal source-specific plaintext metadata exception; never API credentials, redirects or proxies.".

-export([subject/3, endpoint/2, fetch/3]).

-type auth_owner() :: #{target := {pid(), reference()}, view := reference()}.
%% Only the existing source-specific allowlist may authorize this endpoint.
%% No public HTTPS policy, proxy or redirect exception is introduced here.
-type metadata_request() :: #{
    url := binary(), headers := openai_request:headers(), query := openai_request:query()
}.
-type metadata_endpoint() :: #{
    scheme := binary(), host := binary(), port := inet:port_number(), path := binary()
}.

-doc "Obtain a subject token from a permitted metadata source.".
-spec subject(#{kind := azure | gcp, atom() => term()}, {pid(), reference()}, reference()) ->
    binary().
subject(#{kind := Kind} = Source, Target, View) ->
    {URL, Headers, Query} =
        case Kind of
            azure ->
                QueryParams =
                    [
                        {<<"api-version">>, maps:get(api_version, Source)},
                        {<<"resource">>, maps:get(resource, Source)}
                    ] ++
                        [
                            {atom_to_binary(Key), Value}
                         || Key <- [object_id, client_id, msi_res_id],
                            Value <- [maps:get(Key, Source, null)],
                            Value =/= null
                        ],
                {<<"http://169.254.169.254/metadata/identity/oauth2/token">>,
                    [{<<"Metadata">>, <<"true">>}], QueryParams};
            gcp ->
                {<<"http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/identity">>,
                    [{<<"Metadata-Flavor">>, <<"Google">>}], [
                        {<<"audience">>, maps:get(audience, Source)}
                    ]}
        end,
    case
        fetch(Source, #{url => URL, headers => Headers, query => Query}, #{
            target => Target, view => View
        })
    of
        {ok, #{status := Status, body := Body}} when Status >= 200, Status < 300 ->
            Token =
                case Kind of
                    azure -> maps:get(<<"access_token">>, json:decode(Body));
                    gcp -> string:trim(Body)
                end,
            true = is_binary(Token) andalso byte_size(Token) > 0,
            Token;
        _ ->
            error(metadata_failed)
    end.

-doc "Perform the metadata request with the remaining authentication budget.".
-spec fetch(map(), metadata_request(), auth_owner()) -> openai_http:result().
fetch(Source, #{url := URL, headers := Headers, query := Query}, #{target := Target, view := View}) ->
    Kind = maps:get(kind, Source),
    {ok, #{scheme := Scheme, host := Host, port := Port, path := Path, peer := IP}} = endpoint(
        Kind, URL
    ),
    Method = maps:get(method, Source, get),
    true = valid_method(Kind, Method, hd(binary:split(Path, <<"?">>))),
    {Peer, ActualPort} = test_peer(Source, Scheme, IP, Port),
    %% A synthetic HTTPS builder base keeps the public HTTPS URL parser intact.
    %% Only this tracked private request rewrites its already-built wire URL.
    Base = uri_string:recompose(#{
        scheme => <<"https">>, host => Host, port => ActualPort, path => <<>>
    }),
    {ok, TLS} =
        case Scheme of
            <<"http">> -> {ok, []};
            <<"https">> -> openai_tls:resolve(maps:get(tls, Source, #{}), false)
        end,
    Transport =
        case Peer of
            dns ->
                #{tls => TLS, proxy => null};
            _ ->
                #{
                    tls => TLS,
                    proxy => null,
                    metadata_peer => Peer,
                    metadata_secure => Scheme =:= <<"https">>,
                    metadata_origin => {Host, ActualPort}
                }
        end,
    Options = #{resolved_transport => Transport},
    {ok, Client} = openai_client:auth_transport(Target, View, Base, Options),
    openai_http:request(
        Client,
        #{
            ref => make_ref(),
            method => maps:get(method, Source, get),
            path => Path,
            query => Query,
            headers => Headers,
            security => #{},
            body => maps:get(body, Source, <<>>)
        },
        #{
            timeout => maps:get(timeout, Source),
            total_timeout_ms => null,
            max_retries => 0,
            follow_redirects => false
        }
    ).

-doc "Resolve the metadata URL before checking its authority.".
-spec endpoint(azure | gcp | gcp_adc | aws_imds | aws_ecs, binary()) ->
    {ok, map()} | {error, invalid_metadata_endpoint}.
endpoint(Kind, URL) ->
    try
        #{scheme := Scheme, host := Host} = URI = uri_string:parse(URL),
        Path0 = maps:get(path, URI, <<"/">>),
        true = maps:keys(maps:with([userinfo, fragment], URI)) =:= [],
        true = Kind =:= aws_ecs orelse not maps:is_key(query, URI),
        Port = maps:get(
            port,
            URI,
            case Scheme of
                <<"https">> -> 443;
                <<"http">> -> 80
            end
        ),
        true = Port > 0 andalso Port =< 65535,
        Peer = allowed(Kind, #{scheme => Scheme, host => Host, port => Port, path => Path0}),
        Path =
            case maps:find(query, URI) of
                error -> Path0;
                {ok, Query} -> <<Path0/binary, "?", Query/binary>>
            end,
        {ok, #{scheme => Scheme, host => Host, port => Port, path => Path, peer => Peer}}
    catch
        _:_ -> {error, invalid_metadata_endpoint}
    end.

%% Check the destination against the metadata allowlist.
-spec allowed(azure | gcp | gcp_adc | aws_imds | aws_ecs, metadata_endpoint()) ->
    inet:ip_address() | dns.
allowed(azure, #{
    scheme := <<"http">>,
    host := <<"169.254.169.254">>,
    port := 80,
    path := <<"/metadata/identity/oauth2/token">>
}) ->
    {169, 254, 169, 254};
allowed(gcp, #{
    scheme := <<"http">>,
    host := Host,
    port := 80,
    path := <<"/computeMetadata/v1/instance/service-accounts/default/identity">>
}) when
    Host =:= <<"metadata.google.internal">>; Host =:= <<"169.254.169.254">>
->
    {169, 254, 169, 254};
allowed(gcp_adc, #{scheme := Scheme, host := Host, port := Port, path := Path}) ->
    true =
        (Scheme =:= <<"http">> andalso Port =:= 80 andalso
            lists:member(Host, [<<"metadata.google.internal">>, <<"169.254.169.254">>])) orelse
            (Scheme =:= <<"https">> andalso Port =:= 443 andalso
                Host =:= <<"metadata.google.internal">>),
    true =
        lists:member(Path, [
            <<"/">>,
            <<"/computeMetadata/v1/project/project-id">>,
            <<"/computeMetadata/v1/instance/service-accounts/default/">>,
            <<"/computeMetadata/v1/instance/service-accounts/default/token">>
        ]) orelse
            re:run(
                Path,
                <<"\\A/computeMetadata/v1/instance/service-accounts/[A-Za-z0-9_.@+-]+/\\z">>,
                [{capture, none}]
            ) =:= match,
    {169, 254, 169, 254};
allowed(aws_imds, #{scheme := <<"http">>, host := Host, port := 80, path := Path}) ->
    IP = address(Host),
    true = lists:member(IP, [{169, 254, 169, 254}, {16#fd00, 16#ec2, 0, 0, 0, 0, 0, 16#254}]),
    true =
        lists:member(Path, [
            <<"/latest/api/token">>,
            <<"/latest/meta-data/placement/availability-zone">>,
            <<"/latest/meta-data/iam/security-credentials/">>
        ]) orelse
            re:run(
                Path, <<"\\A/latest/meta-data/iam/security-credentials/[A-Za-z0-9_+=,.@-]+\\z">>, [
                    {capture, none}
                ]
            ) =:= match,
    IP;
allowed(aws_ecs, #{scheme := <<"http">>, host := Host, port := _, path := <<"/", _/binary>>}) ->
    IP = address(Host),
    true =
        case IP of
            {127, _, _, _} ->
                true;
            _ ->
                lists:member(IP, [
                    {0, 0, 0, 0, 0, 0, 0, 1},
                    {169, 254, 170, 2},
                    {169, 254, 170, 23},
                    {16#fd00, 16#ec2, 0, 0, 0, 0, 0, 16#23}
                ])
        end,
    IP;
allowed(aws_ecs, #{scheme := <<"https">>, host := Host, port := _, path := <<"/", _/binary>>}) when
    byte_size(Host) > 0
->
    dns.

%% Parse the host address for endpoint validation.
-spec address(binary()) -> inet:ip_address().
address(<<"localhost">>) ->
    {127, 0, 0, 1};
address(Host) ->
    {ok, IP} = inet:parse_address(binary_to_list(string:trim(Host, both, "[]"))),
    IP.

%% Restrict the method and headers allowed for this metadata request.
-spec valid_method(atom(), atom(), binary()) -> boolean().
valid_method(aws_imds, put, <<"/latest/api/token">>) ->
    true;
valid_method(gcp_adc, post, <<"/computeMetadata/v1/instance/service-accounts/default/token">>) ->
    true;
valid_method(_, get, _) ->
    true;
valid_method(_, _, _) ->
    false.

-ifdef(TEST).

%% Internal post-validation routing seam: production has no endpoint override.
%% Tests set it only on the coordinator's already-validated immutable source.
%% Validate the local metadata peer before replacing the destination.
-spec test_peer(map(), binary(), dns | inet:ip_address(), inet:port_number()) ->
    {dns | inet:ip_address(), inet:port_number()}.
test_peer(Source, Scheme, IP, Port) ->
    case maps:get(test_peer, Source, {IP, Port}) of
        PeerMap when is_map(PeerMap) -> maps:get(Scheme, PeerMap);
        Peer -> Peer
    end.

-else.

%% Keep the resolved destination and port in production.
-spec test_peer(map(), binary(), dns | inet:ip_address(), inet:port_number()) ->
    {dns | inet:ip_address(), inet:port_number()}.
test_peer(_, _, IP, Port) ->
    {IP, Port}.

-endif.
