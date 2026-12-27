%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_sigv4).

-moduledoc "Internal Bedrock signing over final request bytes or a resettable upload prehash.".

-export([sign/2, sign_google/4, host_header/1]).

-export_type([credentials/0]).

%% Signing uses the exact final wire bytes and supplied UTC signing timestamp.
%% Credentials are never formatted into diagnostics by this immutable descriptor.
-type signing_context() :: #{
    credentials := credentials(),
    region := binary(),
    service := binary(),
    timestamp := binary(),
    style := aws | google
}.

-doc "AWS signing material with an optional session token.".
-type credentials() :: #{
    access_key_id := binary(),
    secret_access_key := binary(),
    session_token => binary() | null
}.

-doc "Sign the AWS identity request used by Google federation.".
-spec sign_google(openai_request:wire(), credentials(), binary(), binary()) ->
    {ok, openai_request:wire()} | {error, openai:error()}.
sign_google(Wire, Credentials, Region, Timestamp) ->
    #{host := Host} = uri_string:parse(maps:get(url, Wire)),
    [Service | _] = binary:split(Host, <<".">>, [global]),
    sign(Wire, #{
        credentials => Credentials,
        region => Region,
        service => Service,
        timestamp => Timestamp,
        style => google
    }).

-doc "Calculate the authorization header from the canonical request and credential scope.".
-spec sign(openai_request:wire(), signing_context()) ->
    {ok, openai_request:wire()} | {error, openai:error()}.
sign(Wire, #{
    credentials := Credentials,
    region := Region,
    service := Service,
    timestamp := Timestamp,
    style := Style
}) ->
    try
        #{access_key_id := Access, secret_access_key := Secret} = Credentials,
        true = valid(Access) andalso valid(Region),
        true =
            is_binary(Secret) andalso byte_size(Secret) > 0 andalso
                unicode:characters_to_binary(Secret) =:= Secret,
        true =
            Style =:= google orelse
                lists:member(Service, [<<"bedrock">>, <<"bedrock-mantle">>, <<"sts">>]),
        <<Date:8/binary, "T", _:6/binary, "Z">> = Timestamp,
        {match, _} = re:run(Timestamp, <<"^[0-9]{8}T[0-9]{6}Z$">>),
        #{scheme := Scheme, host := Host} = URL = uri_string:parse(maps:get(url, Wire)),
        true = lower(Scheme) =:= <<"https">>,
        Headers0 = [
            {lower(HeaderKey), Value}
         || {HeaderKey, Value} <- maps:get(headers, Wire), not signing_header(lower(HeaderKey))
        ],
        Headers1 = date_headers(Timestamp, Headers0),
        Headers2 =
            case maps:get(session_token, Credentials, null) of
                null ->
                    Headers1;
                Token ->
                    true = valid(Token),
                    Headers1 ++ [{<<"x-amz-security-token">>, Token}]
            end,
        Hash = hex(openai_upload:hash(maps:get(body, Wire))),
        Headers =
            case {Style, Service} of
                {google, _} -> Headers2;
                {_, <<"sts">>} -> Headers2;
                _ -> Headers2 ++ [{<<"x-amz-content-sha256">>, Hash}]
            end,
        ToSign = signed_headers(Headers, authority(lower(Host), URL)),
        Names = join([HeaderKey || {HeaderKey, _} <- ToSign], <<";">>),
        CanonicalHeaders = [[HeaderKey, $:, Value, $\n] || {HeaderKey, Value} <- ToSign],
        Canonical = [
            maps:get(method, Wire),
            $\n,
            signing_path(Style, maps:get(path, URL, <<"/">>)),
            $\n,
            signing_query(Style, maps:get(query, URL, <<>>)),
            $\n,
            CanonicalHeaders,
            $\n,
            Names,
            $\n,
            Hash
        ],
        Scope = join([Date, Region, Service, <<"aws4_request">>], <<"/">>),
        String = [
            <<"AWS4-HMAC-SHA256\n">>,
            Timestamp,
            $\n,
            Scope,
            $\n,
            hex(crypto:hash(sha256, Canonical))
        ],
        DateKey = hmac(<<"AWS4", Secret/binary>>, Date),
        RegionKey = hmac(DateKey, Region),
        ServiceKey = hmac(RegionKey, Service),
        Key = hmac(ServiceKey, <<"aws4_request">>),
        Authorization = iolist_to_binary([
            <<"AWS4-HMAC-SHA256 Credential=">>,
            Access,
            $/,
            Scope,
            <<", SignedHeaders=">>,
            Names,
            <<", Signature=">>,
            hex(hmac(Key, String))
        ]),
        {ok, Wire#{headers := Headers ++ [{<<"authorization">>, Authorization}]}}
    catch
        _:_ -> {error, #{kind => invalid_argument, message => <<"Invalid signing inputs">>}}
    end.

%% Select the path canonicalization rules for the signing service.
-spec signing_path(aws | google, binary()) -> binary().
signing_path(aws, Path) ->
    canonical_path(Path);
signing_path(google, Path) ->
    Normal = string:trim(uri_string:percent_decode(canonical_path(Path)), trailing, "/"),
    case {Path, Normal} of
        {_, <<>>} ->
            <<"/">>;
        {<<"//", Byte, _/binary>>, _} when Byte =/= $/ ->
            %% Python urljoin treats the normalized //segment as an authority.
            [<<>>, _Authority | Rest] = binary:split(Normal, <<"/">>, [global]),
            <<"/", (join(Rest, <<"/">>))/binary>>;
        _ ->
            Normal
    end.

%% Canonicalize query parameters for the selected signing operation.
-spec signing_query(aws | google, binary()) -> binary().
signing_query(aws, Query) ->
    canonical_query(Query);
signing_query(google, Query) ->
    Pairs = [
        {Key, Value}
     || {Key, Value} <- uri_string:dissect_query(Query), is_binary(Value), Value =/= <<>>
    ],
    canonical_query(
        binary:replace(iolist_to_binary(uri_string:compose_query(Pairs)), <<"+">>, <<"%20">>, [
            global
        ])
    ).

%% Check that signing credentials contain the required fields.
-spec valid(term()) -> boolean().
valid(Value) when is_binary(Value), byte_size(Value) > 0 ->
    lists:all(
        fun(Byte) ->
            Byte >= 32 andalso Byte =< 126
        end,
        binary_to_list(Value)
    );
valid(_) ->
    false.

%% Normalize header names before sorting.
-spec lower(binary()) -> binary().
lower(Value) ->
    string:lowercase(Value).

%% Select headers included in the canonical request.
-spec signing_header(binary()) -> boolean().
signing_header(Name) ->
    lists:member(Name, [
        <<"authorization">>,
        <<"x-amz-content-sha256">>,
        <<"x-amz-date">>,
        <<"x-amz-security-token">>
    ]).

%% Set the signing date using the available request timestamp.
-spec date_headers(binary(), [{binary(), binary()}]) -> [{binary(), binary()}].
date_headers(Timestamp, Headers) ->
    case lists:keymember(<<"date">>, 1, Headers) of
        false ->
            Headers ++ [{<<"x-amz-date">>, Timestamp}];
        true ->
            <<Year:4/binary, Month:2/binary, Day:2/binary, "T", Hour:2/binary, Minute:2/binary,
                Second:2/binary,
                "Z">> =
                Timestamp,
            Date = {{binary_to_integer(Year), binary_to_integer(Month), binary_to_integer(Day)}, {
                binary_to_integer(Hour), binary_to_integer(Minute), binary_to_integer(Second)
            }},
            lists:keyreplace(
                <<"date">>,
                1,
                Headers,
                {<<"date">>, http_date(Date)}
            )
    end.

%% Convert an HTTP date into the signing timestamp.
-spec http_date(calendar:datetime()) -> binary().
http_date({{Year, MonthNumber, DayNumber}, {Hour, Minute, Second}}) ->
    Day = element(
        calendar:day_of_the_week(Year, MonthNumber, DayNumber),
        {"Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"}
    ),
    Month = element(
        MonthNumber,
        {"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"}
    ),
    iolist_to_binary(
        io_lib:format(
            "~s, ~2..0B ~s ~4..0B ~2..0B:~2..0B:~2..0B -0000",
            [Day, DayNumber, Month, Year, Hour, Minute, Second]
        )
    ).

-doc "Derive the host header from the request authority.".
-spec host_header(binary()) -> binary().
host_header(URL) ->
    #{host := Host} = URI = uri_string:parse(URL),
    authority(lower(Host), URI).

%% Include the port when it is significant for signing.
-spec authority(binary(), uri_string:uri_map()) -> binary().
authority(Host0, URL) ->
    Host =
        case binary:match(Host0, <<":">>) of
            nomatch -> Host0;
            _ -> <<"[", Host0/binary, "]">>
        end,
    case maps:get(port, URL, 443) of
        443 -> Host;
        Port -> <<Host/binary, ":", (integer_to_binary(Port))/binary>>
    end.

%% Produce the canonical header block and ordered list of signed names.
-spec signed_headers([{binary(), binary()}], binary()) -> [{binary(), binary()}].
signed_headers(Headers, Host) ->
    All =
        case lists:keymember(<<"host">>, 1, Headers) of
            true -> Headers;
            false -> Headers ++ [{<<"host">>, Host}]
        end,
    Blacklist = [
        <<"baggage">>,
        <<"connection">>,
        <<"expect">>,
        <<"keep-alive">>,
        <<"proxy-authenticate">>,
        <<"proxy-authorization">>,
        <<"te">>,
        <<"traceparent">>,
        <<"tracestate">>,
        <<"trailer">>,
        <<"transfer-encoding">>,
        <<"upgrade">>,
        <<"user-agent">>,
        <<"x-amzn-trace-id">>
    ],
    Groups = lists:foldl(
        fun({Key, Value}, Acc) ->
            case lists:member(Key, Blacklist) of
                true ->
                    Acc;
                false ->
                    maps:update_with(
                        Key,
                        fun(Old) ->
                            <<Old/binary, ",", (trim_value(Value))/binary>>
                        end,
                        trim_value(Value),
                        Acc
                    )
            end
        end,
        #{},
        All
    ),
    lists:sort(maps:to_list(Groups)).

%% Normalize whitespace in a signed header value.
-spec trim_value(binary()) -> binary().
trim_value(Value) ->
    join(re:split(string:trim(Value), <<"\\s+">>, [{return, binary}, trim]), <<" ">>).

%% Sort encoded query keys and values for the canonical request.
-spec canonical_query(binary()) -> binary().
canonical_query(<<>>) ->
    <<>>;
canonical_query(Query) ->
    Pairs = [
        case binary:split(Pair, <<"=">>) of
            [Key, Value] -> {Key, Value};
            [Key] -> {Key, <<>>}
        end
     || Pair <- binary:split(Query, <<"&">>, [global])
    ],
    join([<<Key/binary, "=", Value/binary>> || {Key, Value} <- lists:sort(Pairs)], <<"&">>).

%% Normalize path segments before encoding the signed path.
-spec canonical_path(binary()) -> binary().
canonical_path(Path) ->
    Parts = binary:split(Path, <<"/">>, [global]),
    Segments = lists:reverse(
        lists:foldl(
            fun
                (<<>>, Acc) ->
                    Acc;
                (<<".">>, Acc) ->
                    Acc;
                (<<"..">>, [_ | Rest]) ->
                    Rest;
                (<<"..">>, []) ->
                    [];
                (Part, Acc) ->
                    [Part | Acc]
            end,
            [],
            Parts
        )
    ),
    Base = <<"/", (join(Segments, <<"/">>))/binary>>,
    Normalized =
        case Path =/= <<>> andalso binary:last(Path) =:= $/ andalso Base =/= <<"/">> of
            true -> <<Base/binary, "/">>;
            false -> Base
        end,
    iolist_to_binary([quote(Byte) || <<Byte>> <= Normalized]).

%% Percent-encode a component for the canonical request.
-spec quote(byte()) -> nonempty_binary() | 1..255.
quote(Byte) when
    Byte >= $a, Byte =< $z;
    Byte >= $A, Byte =< $Z;
    Byte >= $0, Byte =< $9;
    Byte =:= $-;
    Byte =:= $_;
    Byte =:= $.;
    Byte =:= $~;
    Byte =:= $/
->
    Byte;
quote(Byte) ->
    <<$%, (binary:encode_hex(<<Byte>>))/binary>>.

%% Compute one SHA-256 step in the signing key chain.
-spec hmac(binary(), iodata()) -> binary().
hmac(Key, Data) ->
    crypto:mac(hmac, sha256, Key, Data).

%% Encode a signature or digest as hexadecimal.
-spec hex(binary()) -> <<_:_*16>>.
hex(Bytes) ->
    binary:encode_hex(Bytes, lowercase).

%% Join canonical components with the required delimiter.
-spec join([binary()], binary()) -> binary().
join(Values, Separator) ->
    iolist_to_binary(lists:join(Separator, Values)).
