%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_proxy).

-moduledoc false.

-export([valid/1, resolve/2]).

-export_type([resolved/0]).

-doc "Validated proxy endpoint with its own authentication and transport settings.".
-type resolved() :: #{
    url := binary(),
    headers := [{binary(), binary()}],
    tls := [ssl:tls_client_option()]
}.

-doc "Check explicit proxy settings without making network requests.".
-spec valid(term()) -> boolean().
valid(null) ->
    true;
valid(URL) when is_binary(URL) ->
    valid(#{url => URL});
valid(#{url := URL} = Proxy) ->
    try
        true = utf8(URL),
        true = lists:all(
            fun(Key) ->
                lists:member(Key, [url, auth, headers, tls])
            end,
            maps:keys(Proxy)
        ),
        #{scheme := RawScheme, host := Host} = URI = uri_string:parse(URL),
        Scheme = string:lowercase(RawScheme),
        %% Gun 2.8.0 cannot parse fragmented SOCKS handshakes and exposes its
        %% auth options in crash reports. Reject before callbacks or networking.
        true = lists:member(Scheme, [<<"https">>, <<"http">>]),
        true = byte_size(Host) > 0,
        Port = maps:get(port, URI, 443),
        true = is_integer(Port) andalso Port > 0 andalso Port =< 65535,
        true = lists:member(maps:get(path, URI, <<>>), [<<>>, <<"/">>]),
        false = maps:is_key(query, URI) orelse maps:is_key(fragment, URI),
        TLS = maps:get(tls, Proxy, #{}),
        true = openai_tls:valid(TLS),
        true = Scheme =:= <<"https">> orelse TLS =:= #{},
        {ok, Headers} = openai_request:merge_headers([maps:get(headers, Proxy, [])]),
        false = lists:any(
            fun({Name, _}) ->
                lists:member(Name, [
                    <<"authorization">>,
                    <<"cookie">>,
                    <<"api-key">>,
                    <<"x-api-key">>,
                    <<"openai-organization">>,
                    <<"openai-project">>
                ])
            end,
            Headers
        ),
        Auth = auth(Proxy, URI),
        true = valid_auth(Auth),
        true
    catch
        _:_ -> false
    end;
valid(_) ->
    false.

-doc "Resolve proxy credentials and transport independently of the target.".
-spec resolve(openai_client:proxy(), boolean()) -> {ok, null | resolved()} | {error, invalid_proxy}.
resolve(null, _) ->
    {ok, null};
resolve(URL, Env) when is_binary(URL) ->
    resolve(#{url => URL}, Env);
resolve(#{url := URL} = Proxy, Env) ->
    try
        true = valid(Proxy),
        #{scheme := RawScheme} = RawURI = uri_string:parse(URL),
        Scheme = string:lowercase(RawScheme),
        URI = RawURI#{scheme := Scheme},
        Auth = auth(Proxy, URI),
        CleanURL = uri_string:recompose(maps:remove(userinfo, URI)),
        Basic =
            case Auth of
                undefined ->
                    [];
                {User, Password} ->
                    [
                        {<<"proxy-authorization">>,
                            <<"Basic ",
                                (base64:encode(<<User/binary, ":", Password/binary>>))/binary>>}
                    ]
            end,
        {ok, Headers} = openai_request:merge_headers([Basic, maps:get(headers, Proxy, [])]),
        {ok, TLS} = openai_tls:resolve(maps:get(tls, Proxy, #{}), Env),
        {ok, #{url => CleanURL, headers => Headers, tls => TLS}}
    catch
        _:_ -> {error, invalid_proxy}
    end;
resolve(_, _) ->
    {error, invalid_proxy}.

-type parsed_uri() :: #{
    scheme := unicode:chardata(),
    host => unicode:chardata(),
    path => unicode:chardata(),
    port => non_neg_integer() | undefined,
    userinfo => unicode:chardata(),
    query => unicode:chardata(),
    fragment => unicode:chardata()
}.

%% Prepare proxy authorization for the CONNECT leg.
-spec auth(#{url := term(), atom() => term()}, parsed_uri()) -> term().
auth(Proxy, URI) ->
    case maps:find(auth, Proxy) of
        {ok, Value} ->
            Value;
        error ->
            case maps:find(userinfo, URI) of
                error ->
                    undefined;
                {ok, Info} ->
                    case binary:split(Info, <<":">>) of
                        [User] ->
                            {uri_string:percent_decode(User), <<>>};
                        [User, Password] ->
                            {uri_string:percent_decode(User), uri_string:percent_decode(Password)}
                    end
            end
    end.

%% Check the supported proxy credential representation.
-spec valid_auth(term()) -> boolean().
valid_auth(undefined) ->
    true;
valid_auth({User, Password}) ->
    utf8(User) andalso utf8(Password);
valid_auth(_) ->
    false.

%% Require complete UTF-8 proxy text.
-spec utf8(term()) -> boolean().
utf8(Value) when is_binary(Value) ->
    unicode:characters_to_binary(Value) =:= Value andalso
        binary:match(Value, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch;
utf8(_) ->
    false.
