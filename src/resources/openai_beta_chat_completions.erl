%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_beta_chat_completions).

-moduledoc "Beta Chat parse is an alias of the same public Chat implementation, without a second lifecycle.".

-export([parse/2, parse/3]).

-doc "Equivalent to `openai_chat_completions:parse(Client, Params)`.".
-spec parse(openai:client(), openai_chat_completions:parse_params()) -> openai_parsing:result().
parse(Client, Params) ->
    openai_chat_completions:parse(Client, Params).

-doc "Equivalent to `openai_chat_completions:parse(C, P, O)`.".
-spec parse(
    openai:client(), openai_chat_completions:parse_params(), openai_chat_completions:parse_options()
) -> openai_parsing:result().
parse(Client, Params, Options) ->
    openai_chat_completions:parse(Client, Params, Options).
