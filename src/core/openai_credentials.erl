%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0
%% See LICENSE.md in the project root for the full license text.

-module(openai_credentials).

-moduledoc "Internal one-shot monitored credential evaluation, shared by HTTP and WSS.".

-export([start/1]).

-spec start(fun(() -> binary())) -> {pid(), reference(), reference()}.
start(Provider) ->
    Driver = self(),
    Ref = make_ref(),
    {Pid, Monitor} = spawn_opt(
        fun() ->
            Result =
                try Provider() of
                    Key when is_binary(Key) ->
                        case
                            unicode:characters_to_binary(Key) =:= Key andalso
                                binary:match(Key, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch
                        of
                            true -> Key;
                            false -> failed
                        end;
                    _ ->
                        failed
                catch
                    _:_ -> failed
                end,
            Driver ! {credential_result, self(), Ref, Result}
        end,
        [link, monitor]
    ),
    {Pid, Monitor, Ref}.
