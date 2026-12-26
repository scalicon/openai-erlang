%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_auth_exchange).

-moduledoc "Internal subject exchange over isolated requests in the existing HTTP context.".

-export([refresh/3]).

%% HTTPS subject-token exchange is owned by its existing auth context/view.
%% Options preserve their source-level TLS and phase budgets; no API credentials.
-type exchange_request() :: #{
    url := binary(),
    options := openai_auth:options(),
    target := {pid(), reference()},
    view := reference()
}.

-doc "Obtain the subject token and exchange it within the refresh budget.".
-spec refresh(map(), {pid(), reference()}, reference()) -> {ok, map()} | {error, map()}.
refresh(#{provider_definition := #{name := vertex, source := Definition}} = Source, Target, View) ->
    openai_google_auth:refresh(
        Definition#{source_sink => maps:get(source_sink, Source, undefined)},
        maps:get(native_state, Source, #{}),
        #{
            target => Target,
            view => View,
            phases => maps:get(timeout, Source, openai_timeout:default())
        }
    );
refresh(#{provider_definition := Definition} = Source, Target, View) ->
    Descriptor = maps:get(source, Definition),
    WithSink = Definition#{
        source := Descriptor#{source_sink => maps:get(source_sink, Source, undefined)}
    },
    openai_native_auth:refresh(WithSink, maps:get(native_state, Source, #{}), Target, View);
refresh(#{kind := native_google, google_source := Definition} = Source, Target, View) ->
    openai_google_auth:refresh(
        Definition#{source_sink => maps:get(source_sink, Source, undefined)},
        maps:get(native_state, Source, #{}),
        #{
            target => Target,
            view => View,
            phases => maps:get(timeout, Source, openai_timeout:default())
        }
    );
refresh(#{kind := x509} = Source, Target, View) ->
    openai_x509:refresh(Source, Target, View);
refresh(#{identity := Identity, exchange_url := URL, options := Options}, Target, View) ->
    try subject(maps:get(provider, Identity), Target, View) of
        Token when is_binary(Token), byte_size(Token) > 0 ->
            exchange(Identity, Token, #{
                url => URL, options => Options, target => Target, view => View
            });
        _ ->
            failure(subject_token_provider_failed)
    catch
        _:_ -> failure(subject_token_provider_failed)
    end.

%% Read the configured subject credential for this exchange.
-spec subject(map(), {pid(), reference()}, reference()) -> binary().
subject(#{metadata := Source}, Target, View) ->
    openai_metadata:subject(Source, Target, View);
subject(#{get_token := Callback}, _, _) ->
    Callback();
subject(#{token_file := Path}, _, _) ->
    {ok, Bytes} = file:read_file(Path),
    string:trim(Bytes).

%% Send a token exchange request with the selected subject and audience.
-spec exchange(openai_auth:identity(), binary(), exchange_request()) ->
    {ok, map()} | {error, openai:error()}.
exchange(Identity, Subject, #{url := URL, options := Options, target := Target, view := View}) ->
    Type =
        case maps:get(token_type, maps:get(provider, Identity)) of
            jwt -> <<"urn:ietf:params:oauth:token-type:jwt">>;
            id -> <<"urn:ietf:params:oauth:token-type:id_token">>
        end,
    case openai_client:auth_transport(Target, View, URL, Options) of
        {ok, Client} ->
            Request = #{
                ref => make_ref(),
                method => post,
                path => URL,
                security => #{},
                json => #{
                    <<"grant_type">> => <<"urn:ietf:params:oauth:grant-type:token-exchange">>,
                    <<"subject_token">> => Subject,
                    <<"subject_token_type">> => Type,
                    <<"identity_provider_id">> => maps:get(identity_provider_id, Identity),
                    <<"service_account_id">> => maps:get(service_account_id, Identity)
                }
            },
            case
                openai_http:request(Client, Request, #{
                    timeout => 10000,
                    max_retries => 0,
                    total_timeout_ms => null,
                    follow_redirects => false
                })
            of
                {ok, Response} ->
                    response(Response, maps:get(refresh_buffer_seconds, Identity, 1200));
                Error ->
                    Error
            end;
        Error ->
            Error
    end.

%% Interpret the exchange HTTP result without disclosing the subject token.
-spec response(openai_http:response(), number()) ->
    {ok, #{token := binary(), expires := integer(), refresh := integer()}}
    | {error, openai:error()}.
response(#{status := Status, body := Bytes}, Buffer) ->
    case Status of
        Code when Code =:= 400; Code =:= 401; Code =:= 403 ->
            Body =
                try
                    json:decode(Bytes)
                catch
                    _:_ -> null
                end,
            Error = #{
                kind => oauth_error,
                status => Status,
                message => <<"Token exchange rejected">>,
                body => Body,
                raw_body => Bytes
            },
            WithCode =
                case Body of
                    #{<<"error">> := Value} -> Error#{oauth_error => Value};
                    _ -> Error
                end,
            {error, WithCode};
        Code when Code >= 200, Code < 300 -> token(Bytes, Buffer);
        _ ->
            failure(credential_provider_failed)
    end.

%% Extract the access token and its lifetime from the response.
-spec token(binary(), number()) ->
    {ok, #{token := binary(), expires := integer(), refresh := integer()}}
    | {error, openai:error()}.
token(Bytes, Buffer) ->
    try
        #{<<"access_token">> := Token, <<"expires_in">> := Expires0} = json:decode(Bytes),
        true = is_binary(Token) andalso byte_size(Token) > 0,
        Expires =
            case Expires0 of
                true -> 1;
                false -> 0;
                _ when is_number(Expires0) -> Expires0
            end,
        Now = erlang:monotonic_time(millisecond),
        Delay = max(Expires - min(Buffer, Expires / 2), 0),
        {ok, #{
            token => Token,
            expires => Now + trunc(Expires * 1000),
            refresh => Now + trunc(Delay * 1000)
        }}
    catch
        _:_ -> failure(credential_provider_failed)
    end.

%% Report exchange failure without exposing credentials.
-spec failure(credential_provider_failed | subject_token_provider_failed) ->
    {error, #{
        kind := credential_provider_failed | subject_token_provider_failed, message := <<_:232>>
    }}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Credential acquisition failed">>}}.
