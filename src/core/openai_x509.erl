%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_x509).

-moduledoc "Internal protected X.509 exchange and API authority checks; no subject callback.".

-export([source/2, is_identity/1, base_url/1, preflight/2, refresh/3, retry_delay/3]).

%% Token authentication, separate from transport mTLS. Phase deadlines are ms;
%% exchange retry count does not alter coordinator ownership/cleanup acknowledgement.
-type exchange_security() :: #{
    phases := openai_timeout:phases(), identity := openai_auth:x509_identity()
}.

-type exchange_retry() :: #{
    max_attempts := non_neg_integer(),
    attempts_taken := non_neg_integer(),
    budget := none | {initial | pending | issuer, integer()}
}.

-define(EXCHANGE, <<"https://mtls.auth.openai.com/oauth/token">>).

-doc "Recognize a certificate identity descriptor.".
-spec is_identity(term()) -> boolean().
is_identity(#{type := x509}) ->
    true;
is_identity(Auth) ->
    case openai_auth:borrowed(Auth) of
        {ok, _, _, #{kind := x509}} -> true;
        _ -> false
    end.

-doc "Resolve the service URL for certificate authentication.".
-spec base_url(null | <<_:16, _:_*32>>) -> <<_:192, _:_*24>>.
base_url(null) ->
    <<"https://mtls.api.openai.com/v1">>;
base_url(<<"global">>) ->
    base_url(null);
base_url(<<"us">>) ->
    <<"https://mtls-us.api.openai.com/v1">>;
base_url(<<"eu">>) ->
    <<"https://mtls-eu.api.openai.com/v1">>.

-doc "Build an exchange source for the configured identity and endpoint.".
-spec source(map(), openai_auth:options()) -> {ok, map()} | {error, openai:error()}.
source(Identity, Options) ->
    try
        #{type := x509, identity_provider_id := Id, service_account_id := Account} = Identity,
        true =
            maps:keys(Identity) --
                [type, identity_provider_id, service_account_id, refresh_buffer_seconds] =:= [],
        true = text(Id) andalso text(Account),
        Buffer = maps:get(refresh_buffer_seconds, Identity, 1200),
        true = is_number(Buffer) andalso Buffer >= 0,
        true = maps:keys(Options) -- [tls, trust_env, proxy] =:= [],
        true = openai_tls:valid(maps:get(tls, Options, #{})),
        true = is_boolean(maps:get(trust_env, Options, true)),
        {ok, #{kind => x509, identity => Identity, options => Options}}
    catch
        _:_ -> invalid()
    end.

%% Require nonempty text for certificate options.
-spec text(binary()) -> boolean().
text(Bytes) ->
    is_binary(Bytes) andalso byte_size(Bytes) > 0 andalso
        unicode:characters_to_binary(Bytes) =:= Bytes.

-doc "Check the identity and target before initiating the exchange.".
-spec preflight(binary(), #{url := binary(), headers := [{binary(), binary()}], _ => _}) ->
    ok | {error, openai:error()}.
preflight(Base, #{url := URL, headers := Headers}) ->
    try
        true = origin(Base) =:= origin(URL),
        true =
            not lists:any(
                fun({Key, _}) ->
                    Name = binary:replace(string:lowercase(Key), <<"_">>, <<"-">>, [global]),
                    lists:member(Name, [<<"api-key">>, <<"x-api-key">>, <<"proxy-authorization">>]) orelse
                        binary:at(Key, 0) =:= $:
                end,
                Headers
            ),
        case [Value || {<<"host">>, Value} <- Headers] of
            [] ->
                ok;
            [Host] ->
                true =
                    binary:match(Host, [<<"/">>, <<"?">>, <<"#">>, <<"@">>, <<"\\">>]) =:= nomatch,
                true = origin(<<"https://", Host/binary>>) =:= origin(URL)
        end,
        ok
    catch
        _:_ -> invalid()
    end.

%% Reduce the service URL to its authentication origin.
-spec origin(binary()) -> {binary(), inet:port_number()}.
origin(URL) ->
    #{scheme := Scheme, host := Host} = URI = uri_string:parse(URL),
    true = string:lowercase(Scheme) =:= <<"https">>,
    true = maps:keys(maps:with([userinfo, fragment], URI)) =:= [],
    {string:lowercase(Host), maps:get(port, URI, 443)}.

-doc "Request new credentials for the selected identity.".
-spec refresh(
    #{
        kind := x509,
        identity := map(),
        options := map(),
        timeout => openai_timeout:request_timeout(),
        retry_budget => none | {initial | pending, integer()},
        max_retries => non_neg_integer()
    },
    {pid(), reference()},
    reference()
) ->
    {ok, #{token := binary(), expires := integer(), refresh := integer()}} | {error, map()}.
refresh(#{identity := Identity, options := Options} = Source, Target, View) ->
    case openai_client:auth_transport(Target, View, ?EXCHANGE, Options) of
        {ok, Client} ->
            Payload = #{
                <<"grant_type">> => <<"urn:ietf:params:oauth:grant-type:token-exchange">>,
                <<"subject_token_type">> => <<"urn:openai:params:oauth:token-type:x509">>,
                <<"identity_provider_id">> => maps:get(identity_provider_id, Identity),
                <<"service_account_id">> => maps:get(service_account_id, Identity)
            },
            Phases = maps:map(
                fun(_, Value) ->
                    case Value of
                        null -> 10000;
                        _ -> min(Value, 10000)
                    end
                end,
                openai_timeout:phases(maps:get(timeout, Source, 10000))
            ),
            exchange(Client, Payload, #{phases => Phases, identity => Identity}, #{
                budget => maps:get(retry_budget, Source, none),
                max_attempts => min(maps:get(max_retries, Source, 2), 2),
                attempts_taken => 0
            });
        Error ->
            Error
    end.

%% Perform a certificate exchange with bounded retries.
-spec exchange(openai:client(), openai_request:json_value(), exchange_security(), exchange_retry()) ->
    {ok, map()} | {error, openai:error()}.
exchange(Client, Payload, #{phases := Timeout, identity := Identity}, #{
    max_attempts := Max, attempts_taken := Attempt, budget := Budget
}) ->
    Result = openai_http:request(
        Client,
        #{ref => make_ref(), method => post, path => ?EXCHANGE, security => #{}, json => Payload},
        #{timeout => Timeout, total_timeout_ms => null, max_retries => 0, follow_redirects => false}
    ),
    case {Attempt < Max, retry_delay(Result, Attempt, erlang:system_time(millisecond))} of
        {true, {retry, Delay}} ->
            %% This is the monitored refresh job, never the coordinator/driver.
            %% Last waiter death cancels it and its tracked HTTP I/O.
            Limit =
                case {Budget, Result} of
                    {{initial, End}, {ok, #{status := 429}}} -> {issuer, End};
                    {{initial, _}, _} -> none;
                    _ -> Budget
                end,
            case wait_retry(Limit, Delay) of
                ok ->
                    exchange(Client, Payload, #{phases => Timeout, identity => Identity}, #{
                        max_attempts => Max, attempts_taken => Attempt + 1, budget => Limit
                    });
                pending ->
                    {error, #{
                        kind => credential_provider_failed,
                        message => <<"API retry budget expired">>,
                        retry_refused => true
                    }};
                issuer ->
                    case Result of
                        {ok, #{status := Status}} ->
                            {error, Fault} = failure(credential_provider_failed, true),
                            {error, Fault#{status => Status}};
                        _ ->
                            response(Result, Identity)
                    end
            end;
        _ ->
            response(Result, Identity)
    end.

%% Wait for the retry delay within the remaining budget.
-spec wait_retry(none | {atom(), integer()}, non_neg_integer()) -> atom().
wait_retry(none, Delay) ->
    receive
    after Delay -> ok
    end;
wait_retry({Kind, End}, Delay) ->
    case erlang:monotonic_time(millisecond) + Delay >= End of
        true ->
            Kind;
        false ->
            ok = wait_retry(none, Delay),
            case erlang:monotonic_time(millisecond) >= End of
                true -> Kind;
                false -> ok
            end
    end.

-doc "Select a server delay or the retry policy fallback.".
-spec retry_delay(openai_http:result(), non_neg_integer(), integer()) ->
    stop | {retry, non_neg_integer()}.
retry_delay({ok, #{status := Status, headers := Headers}}, Attempt, Now) ->
    Hint = proplists:get_value(<<"x-should-retry">>, Headers),
    case
        Status =/= 400 andalso Status =/= 401 andalso Status =/= 403 andalso
            Hint =/= <<"false">> andalso
            (Hint =:= <<"true">> orelse lists:member(Status, [408, 409, 429]) orelse Status >= 500)
    of
        true -> delay(Headers, Attempt, Now);
        false -> stop
    end;
retry_delay({error, #{kind := Kind}}, Attempt, Now) when
    Kind =:= connection_error; Kind =:= timeout
->
    delay([], Attempt, Now);
retry_delay(_, _, _) ->
    stop.

%% Calculate the delay for this attempt.
-spec delay(openai_http:headers(), non_neg_integer(), integer()) -> stop | {retry, integer()}.
delay(Headers, Attempt, Now) ->
    case number(proplists:get_value(<<"retry-after-ms">>, Headers), 1) of
        {ok, MS} when MS >= 0, MS =< 120000 -> {retry, ceil(MS)};
        excessive ->
            stop;
        {ok, MS} when MS > 120000 -> stop;
        _ ->
            case seconds(proplists:get_value(<<"retry-after">>, Headers), Now) of
                {ok, MS} when MS >= 0, MS =< 120000 -> {retry, ceil(MS)};
                excessive -> stop;
                {ok, MS} when MS > 120000 -> stop;
                _ -> {retry, min(500 * (1 bsl Attempt), 8000)}
            end
    end.

%% Parse a numeric setting with a fallback.
-spec number(undefined | binary(), number()) -> excessive | invalid | {ok, number()}.
number(undefined, _) ->
    invalid;
number(Bytes, Scale) ->
    case string:lowercase(string:trim(Bytes)) of
        Positive when
            Positive =:= <<"inf">>;
            Positive =:= <<"+inf">>;
            Positive =:= <<"infinity">>;
            Positive =:= <<"+infinity">>
        ->
            excessive;
        _ ->
            case openai_retry:numeric(Bytes, Scale) of
                Number when is_number(Number) -> {ok, Number};
                excessive -> excessive;
                _ -> invalid
            end
    end.

%% Convert the configured duration to seconds.
-spec seconds(undefined | binary(), number()) -> excessive | invalid | {ok, number()}.
seconds(undefined, _) ->
    invalid;
seconds(Bytes, Now) ->
    case number(Bytes, 1000) of
        invalid ->
            case openai_retry:date_delay(Bytes, Now) of
                Number when is_number(Number) -> {ok, Number};
                _ -> invalid
            end;
        Number ->
            Number
    end.

%% Extract credentials from a successful exchange response.
-spec response(openai_http:result(), map()) ->
    {ok, #{token := binary(), expires := integer(), refresh := integer()}}
    | {error, openai:error()}.
response({ok, #{status := Status, body := Bytes} = HTTP}, Identity) when
    Status >= 200, Status < 300
->
    try
        Data = json:decode(Bytes),
        #{<<"access_token">> := Token, <<"expires_in">> := Expires} = Data,
        true =
            is_binary(Token) andalso
                re:run(Token, <<"\\A[A-Za-z0-9._~+/-]+=*\\z">>, [{capture, none}]) =:= match,
        true = is_number(Expires) andalso Expires > 0,
        Type = maps:get(<<"token_type">>, Data, <<"bearer">>),
        true = is_binary(Type) andalso string:lowercase(Type) =:= <<"bearer">>,
        Now = erlang:monotonic_time(millisecond),
        Buffer = maps:get(refresh_buffer_seconds, Identity, 1200),
        {ok, #{
            token => Token,
            expires => Now + trunc(Expires * 1000),
            refresh => Now + trunc(max(Expires - min(Buffer, Expires / 2), 0) * 1000)
        }}
    catch
        _:_ -> failure(credential_provider_failed, transient(HTTP))
    end;
response({ok, #{status := Status, body := Bytes} = HTTP}, _) when
    Status =:= 400; Status =:= 401; Status =:= 403
->
    Body =
        try
            case json:decode(Bytes) of
                #{<<"error">> := Error} when is_binary(Error) -> #{<<"error">> => Error};
                _ -> null
            end
        catch
            _:_ -> null
        end,
    {error, #{
        kind => oauth_error,
        message => <<"Token exchange rejected">>,
        status => maps:get(status, HTTP),
        body => Body,
        raw_body => Bytes
    }};
response({ok, HTTP}, _) ->
    failure(credential_provider_failed, transient(HTTP));
response({error, #{kind := Kind}} = Error, _) when Kind =:= connection_error; Kind =:= timeout ->
    {error, (element(2, Error))#{auth_transient => true}};
response(Error, _) ->
    Error.

%% Identify exchange errors eligible for another attempt.
-spec transient(openai_http:response()) -> boolean().
transient(#{status := Status, headers := Headers}) ->
    lists:member(Status, [408, 409, 429]) orelse Status >= 500 orelse
        (not lists:member(Status, [400, 401, 403]) andalso
            proplists:get_value(<<"x-should-retry">>, Headers) =:= <<"true">>).

%% Construct a sanitized failure with the retry classification.
-spec failure(credential_provider_failed, boolean()) ->
    {error, #{
        auth_transient := boolean(), kind := credential_provider_failed, message := <<_:232>>
    }}.
failure(Kind, Transient) ->
    {error, #{
        kind => Kind, message => <<"Credential acquisition failed">>, auth_transient => Transient
    }}.

%% Reject an invalid certificate configuration without exposing key material.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:392>>}}.
invalid() ->
    {error, #{
        kind => invalid_argument, message => <<"Invalid X.509 workload configuration or authority">>
    }}.
