%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_credentials).

-moduledoc "Internal one-shot monitored credential evaluation, shared by HTTP and WSS.".

-export([start/1, start/2]).

-doc "Equivalent to `start(Provider, token)`.".
-spec start(fun(() -> binary())) -> {pid(), reference(), reference()}.
start(Provider) ->
    start(Provider, token).

-doc "Run the credential callback outside the request driver under a monitor.".
-spec start(
    fun(
        () ->
            binary()
            | openai_sigv4:credentials()
            | {ok, binary() | openai_sigv4:credentials() | openai_google_auth:credential()}
            | {error, openai:error()}
    ),
    token | aws | auth
) ->
    {pid(), reference(), reference()}.
start(Provider, Kind) ->
    Driver = self(),
    Ref = make_ref(),
    {Pid, Monitor} = spawn_opt(
        fun() ->
            Result =
                try
                    checked(Kind, Provider())
                catch
                    _:_ -> failed
                end,
            Driver ! {credential_result, self(), Ref, Result}
        end,
        [link, monitor]
    ),
    {Pid, Monitor, Ref}.

%% Check the provider result before returning it to the waiting process.
-spec checked(atom(), term()) ->
    failed
    | binary()
    | {error, openai:error()}
    | openai_sigv4:credentials()
    | #{google_token := binary(), atom() => term()}.
checked(auth, {ok, #{google_token := Token, quota_project := Quota} = Credential}) ->
    case checked(token, Token) of
        failed ->
            failed;
        Valid ->
            #{
                google_token => Valid,
                quota_project => Quota,
                usage_metric => maps:get(usage_metric, Credential, null)
            }
    end;
checked(auth, {ok, Credentials}) when is_map(Credentials) ->
    checked(aws, Credentials);
checked(auth, {ok, Key}) ->
    checked(token, Key);
checked(auth, {error, #{kind := _}} = Error) ->
    Error;
checked(token, Key) when is_binary(Key) ->
    case
        unicode:characters_to_binary(Key) =:= Key andalso
            binary:match(Key, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch
    of
        true -> Key;
        false -> failed
    end;
checked(
    aws, #{access_key_id := AccessKeyID, secret_access_key := SecretAccessKey} = Credentials
) when
    is_binary(AccessKeyID), is_binary(SecretAccessKey)
->
    case maps:get(session_token, Credentials, null) of
        SessionToken when is_binary(SessionToken); SessionToken =:= null ->
            #{
                access_key_id => AccessKeyID,
                secret_access_key => SecretAccessKey,
                session_token => SessionToken
            };
        _ ->
            failed
    end;
checked(_, _) ->
    failed.
