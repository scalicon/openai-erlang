%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_cookies).

-moduledoc "Context-owned cookie metadata and atomic clearing; values are never returned by entries/1.".

-export([entries/1, clear/1]).
-export([new/0, headers/3, store/3, metadata/1]).

-export_type([jar/0, entry/0]).

-doc "Cookie storage shared by copies of one client.".
-type jar() :: gun_cookies:store().
-doc "Stored cookie with its scope and expiration information.".
-type entry() :: #{
    name := binary(),
    domain := binary(),
    path := binary(),
    secure_only := boolean(),
    http_only := boolean(),
    host_only := boolean(),
    expiry_time := calendar:datetime() | infinity
}.

-doc "Read nonexpired cookie metadata without values or network traffic.".
-spec entries(openai:client()) -> {ok, [entry()]} | {error, openai:error()}.
entries(Client) ->
    call(Client, entries).

-doc "Discard all cookies shared by this client context without sending a request.".
-spec clear(openai:client()) -> ok | {error, openai:error()}.
clear(Client) ->
    call(Client, clear).

%% Route the local cookie operation through the client coordinator.
-spec call(openai:client(), entries | clear) -> term().
call(Client, Action) ->
    case openai_client:http_target(Client) of
        {ok, Coordinator, Context, _} ->
            try
                gen_server:call(Coordinator, {cookies, Context, Action}, infinity)
            catch
                exit:_ -> {error, #{kind => closed, message => <<"Cookie context is closed">>}}
            end;
        Error ->
            Error
    end.

%% Initialize a bounded jar with global and per-domain retention limits.
-doc false.
-spec new() -> jar().
new() ->
    gun_cookies_list:init(#{max_cookies => 50, max_cookies_per_domain => 20}).

%% Expire old entries and add matching cookies unless the caller supplied Cookie.
-doc false.
-spec headers(binary(), [{binary(), binary()}], jar()) -> {[{binary(), binary()}], jar()}.
headers(URL, Headers, Jar0) ->
    {ok, Jar} = gun_cookies:gc(Jar0),
    case lists:keymember(<<"cookie">>, 1, Headers) of
        true ->
            {Headers, Jar};
        false ->
            {Scheme, Authority, Path} = target(URL),
            {WithCookies, NewJar} = gun_cookies:add_cookie_header(
                Scheme, Authority, Path, Headers, Jar
            ),
            {[{Name, iolist_to_binary(Value)} || {Name, Value} <- WithCookies], NewJar}
    end.

%% Apply response cookies to the current origin within jar limits.
-doc false.
-spec store(binary(), [{binary(), binary()}], jar()) -> jar().
store(URL, Headers, Jar0) ->
    {ok, Jar} = gun_cookies:gc(Jar0),
    %% Finite header/entry limits also bound domain/path/attribute storage.
    Parsed = uri_string:parse(URL),
    Path =
        case maps:get(path, Parsed, <<>>) of
            <<>> -> <<"/">>;
            ExistingPath -> ExistingPath
        end,
    URI = uri_string:normalize((maps:with([scheme, host], Parsed))#{path => Path}, [return_map]),
    lists:foldl(
        fun
            ({<<"set-cookie">>, Value}, Current) when byte_size(Value) =< 8192 ->
                case cow_cookie:parse_set_cookie(Value) of
                    {ok, Name, CookieValue, Attributes} ->
                        case gun_cookies:set_cookie(Current, URI, Name, CookieValue, Attributes) of
                            {ok, Updated} -> Updated;
                            {error, _} -> Current
                        end;
                    ignore ->
                        Current
                end;
            (_, Current) ->
                Current
        end,
        Jar,
        Headers
    ).

%% Project the live jar to entries without exposing cookie values.
-doc false.
-spec metadata(jar()) -> {[entry()], jar()}.
metadata(Jar0) ->
    {ok, {gun_cookies_list, #{cookies := Cookies}} = Jar} = gun_cookies:gc(Jar0),
    {
        [
            maps:with([name, domain, path, secure_only, http_only, host_only, expiry_time], Cookie)
         || Cookie <- Cookies
        ],
        Jar
    }.

%% Resolve scheme, host and request path for cookie matching.
-spec target(binary()) -> {binary(), binary(), binary()}.
target(URL) ->
    #{scheme := Scheme, host := Host} = URI = uri_string:parse(URL),
    Absolute = uri_string:recompose((maps:with([scheme, host, port], URI))#{path => <<>>}),
    [_, Authority] = binary:split(Absolute, <<"://">>),
    true = byte_size(Host) > 0,
    Path =
        case maps:get(path, URI, <<>>) of
            <<>> -> <<"/">>;
            Value -> Value
        end,
    {Scheme, Authority, Path}.
