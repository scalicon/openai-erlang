%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%%
%% Licensed under the Apache License, Version 2.0.
%% See LICENSE.md in the project root for the full license text.

-module(openai_headers).

-moduledoc "Internal Erlang SDK metadata and generated defaults; existing request code performs wire merging.".

-export([platform/0, defaults/0, merge_defaults/2, read_timeout/1]).

-spec platform() -> nonempty_list({<<_:64, _:_*8>>, binary()}).
platform() ->
    [
        {<<"X-Stainless-Lang">>, <<"erlang">>},
        {<<"X-Stainless-Package-Version">>, version()},
        {<<"X-Stainless-OS">>, os_name(os:type())},
        {<<"X-Stainless-Arch">>, architecture()},
        {<<"X-Stainless-Runtime">>, <<"Erlang/OTP">>},
        {<<"X-Stainless-Runtime-Version">>, list_to_binary(erlang:system_info(otp_release))}
    ].

-spec defaults() -> openai_request:headers().
defaults() ->
    [{<<"User-Agent">>, <<"OpenAI/Erlang ", (version())/binary>>} | platform()] ++
        [{<<"X-Stainless-Async">>, <<"false">>}].

-doc "Preserve case-sensitive dictionary positions before the existing final wire merge.".
-spec merge_defaults(openai_request:headers(), openai_request:headers()) ->
    openai_request:headers().
merge_defaults(Base, Custom) ->
    lists:foldl(
        fun
            ({_, undefined}, Acc) ->
                Acc;
            ({Name, _} = Pair, Acc) ->
                case lists:keymember(Name, 1, Acc) of
                    true -> lists:keyreplace(Name, 1, Acc, Pair);
                    false -> Acc ++ [Pair]
                end
        end,
        Base,
        Custom
    ).

-spec read_timeout(openai_timeout:duration()) -> openai_request:headers().
read_timeout(null) ->
    [];
read_timeout(Milliseconds) ->
    Seconds = integer_to_binary(Milliseconds div 1000),
    Digits = iolist_to_binary(io_lib:format("~3..0B", [Milliseconds rem 1000])),
    Value =
        case string:trim(Digits, trailing, "0") of
            <<>> -> Seconds;
            Fraction -> <<Seconds/binary, ".", Fraction/binary>>
        end,
    [{<<"x-stainless-read-timeout">>, Value}].

version() ->
    case application:get_key(openai, vsn) of
        {ok, V} -> unicode:characters_to_binary(V);
        undefined -> <<"unknown">>
    end.

os_name({unix, darwin}) ->
    <<"MacOS">>;
os_name({unix, linux}) ->
    <<"Linux">>;
os_name({unix, freebsd}) ->
    <<"FreeBSD">>;
os_name({unix, openbsd}) ->
    <<"OpenBSD">>;
os_name({win32, _}) ->
    <<"Windows">>;
os_name(_) ->
    <<"Unknown">>.

architecture() ->
    Machine = hd(string:split(erlang:system_info(system_architecture), "-")),
    case Machine of
        "x86_64" -> <<"x64">>;
        "aarch64" -> <<"arm64">>;
        "arm64" -> <<"arm64">>;
        "arm" ++ _ -> <<"arm">>;
        "i386" -> <<"x32">>;
        "i686" -> <<"x32">>;
        Other -> <<"other:", (list_to_binary(Other))/binary>>
    end.
