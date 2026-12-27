%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_proxy_routes).

-moduledoc "Frozen environment proxy mounts. Native system discovery is an explicit application callback, not an automatic OS integration.".

-export([configure/3, select/2, environment/1, mounts/1]).

-export_type([route/0]).

-doc "Frozen proxy match and its selected route.".
-type route() :: #{match := binary(), proxy := null | openai_proxy:resolved(), pattern := map()}.

-doc "Freeze environment and explicit routing choices at client creation.".
-spec configure(map(), map(), map()) -> {ok, [route()]} | {error, invalid_proxy}.
configure(Existing, Given, Effective) ->
    try
        IsNew = map_size(Existing) =:= 0,
        false = not IsNew andalso maps:is_key(proxy_resolver, Given),
        Routes =
            case maps:find(proxy, Given) of
                {ok, Proxy} ->
                    resolve_mounts([#{match => <<"all://">>, proxy => Proxy}], Effective);
                error when not IsNew -> maps:get(proxy_routes, maps:get(transport, Existing), []);
                error ->
                    Environment = environment(os:env()),
                    Selection =
                        case
                            {
                                maps:get(trust_env, Effective),
                                maps:get(proxy_resolver, Effective, undefined)
                            }
                        of
                            {false, _} ->
                                [];
                            {true, Absent} when Absent =:= undefined; Absent =:= null ->
                                mounts(Environment);
                            {true, Resolver} ->
                                Platform =
                                    case os:type() of
                                        {unix, darwin} -> darwin;
                                        {win32, _} -> win32;
                                        _ -> unix
                                    end,
                                {ok, Resolved} = Resolver(#{
                                    platform => Platform, environment => Environment
                                }),
                                Resolved
                        end,
                    resolve_mounts(Selection, Effective)
            end,
        {ok, Routes}
    catch
        _:_ -> {error, invalid_proxy}
    end.

-doc "Build a proxy snapshot from the permitted environment variables.".
-spec environment([{string(), string()}]) -> map().
environment(Pairs) ->
    Relevant = [
        {unicode:characters_to_binary(Name), unicode:characters_to_binary(Value)}
     || {Name, Value} <- Pairs,
        lists:member(
            string:lowercase(Name),
            ["http_proxy", "https_proxy", "all_proxy", "no_proxy", "request_method"]
        )
    ],
    First = lists:foldl(
        fun({Name, Value}, Acc) ->
            Lower = string:lowercase(Name),
            case proxy_name(Lower) of
                undefined -> Acc;
                Key when Value =/= <<>> -> Acc#{Key => Value};
                _ -> Acc
            end
        end,
        #{},
        Relevant
    ),
    CGI =
        case lists:keymember(<<"REQUEST_METHOD">>, 1, Relevant) of
            true -> maps:remove(<<"http">>, First);
            false -> First
        end,
    lists:foldl(
        fun({Name, Value}, Acc) ->
            case
                {proxy_name(string:lowercase(Name)), lists:suffix("_proxy", binary_to_list(Name))}
            of
                {undefined, _} -> Acc;
                {Key, true} when Value =:= <<>> -> maps:remove(Key, Acc);
                {Key, true} -> Acc#{Key => Value};
                _ -> Acc
            end
        end,
        CGI,
        Relevant
    ).

%% Identify environment settings that define a proxy route.
-spec proxy_name(binary()) -> undefined | binary().
proxy_name(<<"http_proxy">>) -> <<"http">>;
proxy_name(<<"https_proxy">>) -> <<"https">>;
proxy_name(<<"all_proxy">>) -> <<"all">>;
proxy_name(<<"no_proxy">>) -> <<"no">>;
proxy_name(_) -> undefined.

-doc "Construct ordered origin patterns and bypass entries.".
-spec mounts(map()) -> [#{match := binary(), proxy := null | binary()}].
mounts(Environment) ->
    Bypass = [
        string:trim(Host)
     || Host <- binary:split(maps:get(<<"no">>, Environment, <<>>), <<",">>, [global])
    ],
    case lists:member(<<"*">>, Bypass) of
        true ->
            [];
        false ->
            Proxies = [
                #{match => <<Scheme/binary, "://">>, proxy => proxy_url(URL)}
             || Scheme <- [<<"http">>, <<"https">>, <<"all">>],
                URL <- [maps:get(Scheme, Environment, <<>>)],
                URL =/= <<>>
            ],
            Proxies ++
                [
                    #{match => Match, proxy => null}
                 || Host <- Bypass,
                    Host =/= <<>>,
                    Match <- [bypass(Host)],
                    Match =/= undefined,
                    pattern(Match) =/= invalid
                ]
    end.

%% Normalize an environment proxy URL before validation.
-spec proxy_url(binary()) -> binary().
proxy_url(URL) ->
    case binary:match(URL, <<"://">>) of
        nomatch -> <<"http://", URL/binary>>;
        _ -> URL
    end.

%% Interpret exclusions from the no-proxy setting.
-spec bypass(binary()) -> undefined | binary().
bypass(Host) ->
    case binary:match(Host, <<"://">>) of
        nomatch ->
            [Address | Prefix] = binary:split(Host, <<"/">>),
            case inet:parse_address(binary_to_list(Address)) of
                {ok, IP} when tuple_size(IP) =:= 8 ->
                    Tail =
                        case Prefix of
                            [] -> <<>>;
                            [Bits] -> <<"/", Bits/binary>>
                        end,
                    <<"all://[", Address/binary, "]", Tail/binary>>;
                {ok, _} ->
                    <<"all://", Host/binary>>;
                _ ->
                    case {string:lowercase(Host), Host, Prefix} of
                        {<<"localhost">>, _, []} -> <<"all://", Host/binary>>;
                        {_, <<"[", _/binary>>, _} -> <<"all://", Host/binary>>;
                        {_, <<"*.", _/binary>>, []} -> <<"all://", Host/binary>>;
                        {_, _, []} -> <<"all://*", Host/binary>>;
                        _ -> undefined
                    end
            end;
        _ ->
            Host
    end.

%% Resolve each proxy entry without silently falling back to direct access.
-spec resolve_mounts([map()], map()) -> [map()].
resolve_mounts(Mounts, Effective) when is_list(Mounts), length(Mounts) =< 1024 ->
    Routes = [
        begin
            true = lists:sort(maps:keys(Mount)) =:= [match, proxy],
            #{match := Match, proxy := Proxy} = Mount,
            Pattern = pattern(Match),
            true = is_map(Pattern),
            {ok, Resolved} = openai_proxy:resolve(Proxy, maps:get(trust_env, Effective)),
            #{match => Match, proxy => Resolved, pattern => Pattern}
        end
     || Mount <- Mounts
    ],
    lists:sort(
        fun(Left, Right) ->
            maps:get(priority, maps:get(pattern, Left)) =<
                maps:get(priority, maps:get(pattern, Right))
        end,
        Routes
    ).

-doc "Choose the first applicable route for the destination.".
-spec select(binary(), map()) -> map().
select(URL, #{proxy_routes := Routes} = Transport) ->
    URI = uri_string:parse(URL),
    Selected = [maps:get(proxy, Route) || Route <- Routes, matches(URI, maps:get(pattern, Route))],
    Proxy =
        case Selected of
            [First | _] -> First;
            [] -> null
        end,
    Transport#{proxy := Proxy};
select(_, Transport) ->
    Transport.

%% Parse an exclusion into host, scheme and port constraints.
-spec pattern(binary()) -> invalid | map().
pattern(Match) when is_binary(Match) ->
    try
        URI = uri_string:parse(Match),
        Scheme0 = maps:get(scheme, URI),
        Scheme =
            case Scheme0 of
                <<"all">> -> <<>>;
                _ -> string:lowercase(Scheme0)
            end,
        Host0 = string:lowercase(maps:get(host, URI, <<>>)),
        Host =
            case Host0 of
                <<"*">> -> <<>>;
                _ -> Host0
            end,
        Port0 = maps:get(port, URI, undefined),
        Port =
            case {Scheme, Port0} of
                {<<"https">>, 443} -> undefined;
                {<<"http">>, 80} -> undefined;
                _ -> Port0
            end,
        true = Port =:= undefined orelse (is_integer(Port) andalso Port > 0 andalso Port =< 65535),
        Path = maps:get(path, URI, <<>>),
        Network =
            case {inet:parse_address(binary_to_list(Host)), Path} of
                {{ok, IP}, <<"/", Bits/binary>>} when Bits =/= <<>> ->
                    false =
                        maps:is_key(userinfo, URI) orelse maps:is_key(query, URI) orelse
                            maps:is_key(fragment, URI),
                    nomatch = binary:match(Match, <<"%">>),
                    Prefix = binary_to_integer(Bits),
                    Width =
                        tuple_size(IP) *
                            case tuple_size(IP) of
                                4 -> 8;
                                8 -> 16
                            end,
                    true = Prefix >= 0 andalso Prefix =< Width,
                    {ip_number(IP), Width, Prefix};
                _ ->
                    undefined
            end,
        Priority = {
            case Port of
                undefined -> 1;
                _ -> 0
            end,
            case Network of
                undefined when Host =/= <<>> -> 0;
                undefined -> 2;
                _ -> 1
            end,
            case Network of
                undefined -> 0;
                {_, Width1, Prefix1} -> 1 bsl (Width1 - Prefix1)
            end,
            case Network of
                undefined -> -byte_size(Host);
                _ -> 0
            end,
            -byte_size(Scheme)
        },
        #{scheme => Scheme, host => Host, port => Port, network => Network, priority => Priority}
    catch
        _:_ -> invalid
    end;
pattern(_) ->
    invalid.

%% Check all applicable origin constraints against a destination.
-spec matches(#{host := binary(), scheme := binary(), atom() => term()}, #{
    host := binary(), scheme := binary(), port := term(), network := term(), atom() => term()
}) -> boolean().
matches(URI, #{scheme := Scheme, host := Host, port := Port, network := Network}) ->
    TargetScheme = string:lowercase(maps:get(scheme, URI)),
    TargetHost = string:lowercase(maps:get(host, URI)),
    TargetPort = maps:get(
        port,
        URI,
        case TargetScheme of
            <<"https">> -> 443;
            <<"wss">> -> 443;
            _ -> 80
        end
    ),
    (Scheme =:= <<>> orelse Scheme =:= TargetScheme) andalso
        (Port =:= undefined orelse Port =:= TargetPort) andalso
        case Network of
            undefined ->
                host_matches(TargetHost, Host);
            {Address, Width, Prefix} ->
                case inet:parse_address(binary_to_list(TargetHost)) of
                    {ok, IP} when
                        tuple_size(IP) =:= 4, Width =:= 32;
                        tuple_size(IP) =:= 8, Width =:= 128
                    ->
                        Shift = Width - Prefix,
                        ip_number(IP) bsr Shift =:= Address bsr Shift;
                    _ ->
                        false
                end
        end.

%% Distinguish exact host matches from subdomain exclusions.
-spec host_matches(binary(), binary()) -> boolean().
host_matches(_, <<>>) ->
    true;
host_matches(Target, <<"*.", Domain/binary>>) ->
    suffix(Target, <<".", Domain/binary>>);
host_matches(Target, <<"*", Domain/binary>>) ->
    Target =:= Domain orelse suffix(Target, <<".", Domain/binary>>);
host_matches(Target, Host) ->
    Target =:= Host.

%% Require a host-label boundary when matching a domain suffix.
-spec suffix(binary(), binary()) -> boolean().
suffix(Target, Suffix) ->
    byte_size(Target) > byte_size(Suffix) andalso
        binary:part(Target, byte_size(Target) - byte_size(Suffix), byte_size(Suffix)) =:= Suffix.

%% Parse a numeric IP address for address-specific matching.
-spec ip_number(
    {byte(), byte(), byte(), byte()}
    | {char(), char(), char(), char(), char(), char(), char(), char()}
) -> integer().
ip_number(IP) ->
    Width =
        case tuple_size(IP) of
            4 -> 8;
            8 -> 16
        end,
    lists:foldl(fun(Part, Acc) -> (Acc bsl Width) bor Part end, 0, tuple_to_list(IP)).
