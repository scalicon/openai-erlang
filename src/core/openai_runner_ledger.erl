%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_runner_ledger).

-moduledoc false.

-export([restore/2, save/2, input/1, scrub_tools/1, input_size/1, boundary/1]).

-doc "Restore a saved run only when its ledger matches the requested context.".
-spec restore(null | map(), map()) -> map().
restore(null, State) ->
    case maps:get(ledger, State) =/= null orelse maps:get(context_budget, State) =/= null of
        true -> boundary(State);
        false -> ok
    end,
    State;
restore(Checkpoint, #{ledger := Ledger, history := Fresh} = State) when
    is_map(Checkpoint), is_map(Ledger)
->
    Keys = [
        version,
        run_id,
        revision,
        phase,
        max_steps,
        consumed_requests,
        tools,
        output_override_names,
        history,
        attempted_call_ids,
        returned_call_ids,
        pending_items,
        returned_outputs,
        final_response
    ],
    require(lists:sort(maps:keys(Checkpoint)) =:= lists:sort(Keys), invalid_checkpoint, State),
    require(
        maps:get(version, Checkpoint) =:= 1 andalso
            maps:get(run_id, Checkpoint) =:= maps:get(run_id, Ledger) andalso
            maps:get(phase, Checkpoint) =:= boundary andalso
            maps:get(max_steps, Checkpoint) =:= maps:get(max_steps, State) andalso
            maps:get(tools, Checkpoint) =:= scrub_tools(maps:get(tools, State)) andalso
            maps:get(output_override_names, Checkpoint) =:= maps:get(output_override_names, State) andalso
            maps:get(pending_items, Checkpoint) =:= [] andalso
            maps:get(returned_outputs, Checkpoint) =:= [] andalso
            maps:get(final_response, Checkpoint) =:= null,
        checkpoint_reconciliation_required,
        State
    ),
    require(openai_runner_contract:observation(Fresh), fresh_observation_required, State),
    Revision = maps:get(revision, Checkpoint),
    require(is_integer(Revision) andalso Revision >= 1, invalid_checkpoint, State),
    Restored = State#{
        history := maps:get(history, Checkpoint),
        attempted := maps:get(attempted_call_ids, Checkpoint),
        completed := maps:get(returned_call_ids, Checkpoint),
        revision := Revision,
        steps := maps:get(consumed_requests, Checkpoint)
    },
    try
        boundary(Restored)
    catch
        throw:{runner_error, Kind, _} -> fail(Kind, State)
    end,
    Restored#{history := maps:get(history, Restored) ++ Fresh};
restore(_, State) ->
    fail(invalid_checkpoint, State).

-doc """
Reject invalid step counters, duplicate attempts or unresolved tool receipts before saving or
restoring a checkpoint.
""".
-spec boundary(#{
    max_steps := pos_integer(),
    steps := non_neg_integer(),
    revision := non_neg_integer(),
    history := [map()],
    attempted := [binary()],
    completed := [binary()],
    atom() => term()
}) -> ok.
boundary(State) ->
    Max = maps:get(max_steps, State),
    Steps = maps:get(steps, State),
    Revision = maps:get(revision, State),
    require(
        is_integer(Max) andalso Max >= 1 andalso Max =< 9007199254740991 andalso
            is_integer(Steps) andalso Steps >= 0 andalso Steps =< Max andalso
            is_integer(Revision) andalso Revision >= 0 andalso Revision < 9007199254740991,
        invalid_checkpoint,
        State
    ),
    History = maps:get(history, State),
    openai_runner_contract:history(History, State),
    Attempted = maps:get(attempted, State),
    Completed = maps:get(completed, State),
    IDs = [
        maps:get(<<"call_id">>, Item, maps:get(<<"id">>, Item, null))
     || Item <- History,
        lists:member(maps:get(<<"type">>, Item, null), [
            <<"function_call">>, <<"computer_call">>, <<"mcp_approval_request">>
        ])
    ],
    require(
        is_list(Attempted) andalso Attempted =:= Completed andalso
            length(Attempted) =:= length(lists:usort(Attempted)) andalso
            lists:all(
                fun(ID) ->
                    is_binary(ID) andalso lists:member(ID, IDs)
                end,
                Completed
            ),
        unresolved_receipts,
        State
    ).

-doc "Save the current turn and its execution receipts to the configured ledger.".
-spec save(boundary | pending | final, map()) -> map().
save(_, #{ledger := null} = State) ->
    State;
save(Phase, #{ledger := #{run_id := ID, save := Recorder}} = State) ->
    case Phase of
        boundary -> boundary(State);
        _ -> ok
    end,
    Revision = maps:get(revision, State) + 1,
    require(Revision =< 9007199254740991, revision_exhausted, State),
    Final =
        case Phase of
            final ->
                Response = maps:get(response, State),
                Data = json:decode(openai_response:to_json(Response)),
                case maps:find(<<"tools">>, Data) of
                    error -> Data;
                    {ok, Tools} -> Data#{<<"tools">> := scrub_tools(Tools)}
                end;
            _ ->
                null
        end,
    Checkpoint = #{
        version => 1,
        run_id => ID,
        revision => Revision,
        phase => Phase,
        max_steps => maps:get(max_steps, State),
        consumed_requests => maps:get(steps, State),
        tools => scrub_tools(maps:get(tools, State)),
        output_override_names => maps:get(output_override_names, State),
        history => maps:get(history, State),
        attempted_call_ids => maps:get(attempted, State),
        returned_call_ids => maps:get(completed, State),
        pending_items =>
            case Phase of
                pending -> maps:get(current_output, State, []);
                _ -> []
            end,
        returned_outputs =>
            case Phase of
                pending -> maps:get(outputs, State);
                _ -> []
            end,
        final_response => Final
    },
    openai_responses_runner:check(State),
    case
        try
            Recorder(Checkpoint)
        catch
            _:_ -> {error, recorder_failed}
        end
    of
        ok -> State#{revision := Revision};
        _ -> fail(ledger_failed, State#{revision := Revision})
    end.

-doc "Remove private runtime settings from retained tool definitions.".
-spec scrub_tools([map()]) -> [map()].
scrub_tools(Tools) ->
    [scrub_tool(Tool) || Tool <- Tools].

%% Prepare one tool entry for persistence without local callbacks.
-spec scrub_tool(map()) -> map().
scrub_tool(#{<<"type">> := <<"mcp">>} = Tool) ->
    Clean = maps:without([<<"authorization">>, <<"headers">>], Tool),
    case maps:find(<<"server_url">>, Clean) of
        {ok, URL} when is_binary(URL) ->
            Fingerprint = binary:encode_hex(crypto:hash(sha256, safe_url(URL)), lowercase),
            Clean#{<<"server_url">> := <<"sha256:", Fingerprint/binary>>};
        _ ->
            Clean
    end;
scrub_tool(
    #{
        <<"type">> := <<"code_interpreter">>,
        <<"container">> := #{<<"network_policy">> := Policy} = Container
    } = Tool
) ->
    case Policy of
        #{<<"type">> := <<"allowlist">>, <<"domain_secrets">> := Secrets} when is_list(Secrets) ->
            case lists:all(fun is_map/1, Secrets) of
                true -> ok;
                false -> throw(runner_invalid_argument)
            end,
            Tool#{
                <<"container">> := Container#{
                    <<"network_policy">> := Policy#{
                        <<"domain_secrets">> := [Secret#{<<"value">> => <<>>} || Secret <- Secrets]
                    }
                }
            };
        _ ->
            Tool
    end;
scrub_tool(Tool) ->
    Tool.

%% Check whether the URL can be stored without credentials.
-spec safe_url(binary()) -> binary().
safe_url(URL) ->
    URI =
        case uri_string:parse(URL) of
            #{scheme := Scheme} = Parsed when byte_size(Scheme) > 0 ->
                case Scheme of
                    HTTP when HTTP =:= <<"http">>; HTTP =:= <<"https">> ->
                        case maps:get(host, Parsed, <<>>) of
                            Host when is_binary(Host), byte_size(Host) > 0 -> Parsed;
                            _ -> throw(runner_invalid_argument)
                        end;
                    _ ->
                        Parsed
                end;
            _ ->
                throw(runner_invalid_argument)
        end,
    Base = maps:without([userinfo, fragment], URI),
    Query = maps:get(query, URI, <<>>),
    Pairs =
        case uri_string:dissect_query(Query) of
            Values when is_list(Values) -> Values;
            _ -> throw(runner_invalid_argument)
        end,
    Clean = [
        {Name,
            case sensitive(Name) of
                true ->
                    <<"***">>;
                false ->
                    case Value of
                        true -> <<>>;
                        _ -> Value
                    end
            end}
     || {Name, Value} <- Pairs
    ],
    Changed = lists:any(
        fun({Name, _}) ->
            sensitive(Name)
        end,
        Pairs
    ),
    Final =
        case {Query, Changed} of
            {<<>>, _} ->
                maps:remove(query, Base);
            {_, false} ->
                Base;
            {_, true} ->
                Encoded = uri_string:compose_query(Clean),
                Base#{query => binary:replace(Encoded, <<"%2A">>, <<"*">>, [global])}
        end,
    uri_string:recompose(Final).

%% Identify input that must stay out of the saved ledger.
-spec sensitive(binary()) -> boolean().
sensitive(Name) ->
    Key = re:replace(string:lowercase(Name), <<"[-_]">>, <<>>, [global, {return, binary}]),
    Keys = [
        <<"apikey">>,
        <<"accesstoken">>,
        <<"refreshtoken">>,
        <<"sessiontoken">>,
        <<"sessionid">>,
        <<"idtoken">>,
        <<"authtoken">>,
        <<"authorization">>,
        <<"token">>,
        <<"password">>,
        <<"clientsecret">>,
        <<"signingsecret">>,
        <<"sig">>,
        <<"signature">>,
        <<"xgoogsignature">>,
        <<"xgoogcredential">>,
        <<"xamzsecuritytoken">>,
        <<"xamzsignature">>,
        <<"xamzcredential">>
    ],
    lists:member(Key, Keys) orelse
        case Key of
            <<"x", Rest/binary>> -> lists:member(Rest, Keys);
            _ -> false
        end.

-doc "Measure the retained input for context budget accounting.".
-spec input_size([map()]) -> {non_neg_integer(), non_neg_integer()}.
input_size(History) ->
    Bytes = iolist_size(json:encode(History)),
    Images = lists:sum([
        case maps:get(<<"type">>, Item, <<"message">>) of
            <<"computer_call_output">> ->
                1;
            Kind when Kind =:= <<"message">>; Kind =:= <<"function_call_output">> ->
                Key =
                    case Kind of
                        <<"message">> -> <<"content">>;
                        _ -> <<"output">>
                    end,
                case maps:get(Key, Item, null) of
                    Blocks when is_list(Blocks) ->
                        length([image || #{<<"type">> := <<"input_image">>} <- Blocks]);
                    _ ->
                        0
                end;
            _ ->
                0
        end
     || Item <- History
    ]),
    {Bytes, Images}.

-doc "Build the history used by the next request.".
-spec input(map()) -> [map()].
input(#{context_budget := null, history := History}) ->
    History;
input(#{context_budget := Budget, history := History} = State) ->
    boundary(State),
    {Bytes, Images} = input_size(History),
    case fits(Bytes, Images, Budget) of
        true ->
            History;
        false ->
            require(maps:is_key(compact, Budget), context_budget_exceeded, State),
            Eligible = eligible(State),
            Snapshot = #{
                history => History,
                eligible_call_ids => Eligible,
                input_bytes => Bytes,
                input_images => Images
            },
            openai_responses_runner:check(State),
            Decision =
                try
                    (maps:get(compact, Budget))(Snapshot)
                catch
                    _:_ -> fail(compaction_failed, State)
                end,
            openai_responses_runner:check(State),
            require(
                is_map(Decision) andalso maps:without([drop_call_ids, summary], Decision) =:= #{},
                invalid_compaction,
                State
            ),
            Drop = maps:get(drop_call_ids, Decision, invalid),
            require(
                is_list(Drop) andalso length(Drop) =:= length(lists:usort(Drop)) andalso
                    lists:all(
                        fun(ID) ->
                            lists:member(ID, Eligible)
                        end,
                        Drop
                    ) andalso
                    (not maps:is_key(summary, Decision) orelse
                        openai_runner_contract:text(maps:get(summary, Decision))),
                invalid_compaction,
                State
            ),
            Selected = fun(Item) ->
                lists:member(maps:get(<<"type">>, Item, null), [
                    <<"function_call">>,
                    <<"computer_call">>,
                    <<"function_call_output">>,
                    <<"computer_call_output">>
                ]) andalso
                    lists:member(maps:get(<<"call_id">>, Item, null), Drop)
            end,
            Retained = [Item || Item <- History, not Selected(Item)],
            Receipts = [
                receipt(Item)
             || Item <- History,
                Selected(Item),
                lists:member(maps:get(<<"type">>, Item), [<<"function_call">>, <<"computer_call">>])
            ],
            Summary =
                case maps:find(summary, Decision) of
                    error ->
                        [];
                    {ok, SummaryText} ->
                        [
                            #{
                                <<"role">> => <<"user">>,
                                <<"content">> =>
                                    <<"Caller summary of omitted completed tool results: ",
                                        SummaryText/binary>>
                            }
                        ]
                end,
            ReceiptMessages =
                case Receipts of
                    [] ->
                        [];
                    _ ->
                        ReceiptText = iolist_to_binary(json:encode(Receipts)),
                        [
                            #{
                                <<"role">> => <<"user">>,
                                <<"content">> =>
                                    <<"Omitted completed tool receipts: ", ReceiptText/binary,
                                        ". Output is present in the runner's full history; external success is unverified.">>
                            }
                        ]
                end,
            Projected = Summary ++ ReceiptMessages ++ Retained,
            openai_runner_contract:history(Projected, State),
            {NewBytes, NewImages} = input_size(Projected),
            require(fits(NewBytes, NewImages, Budget), context_budget_exceeded, State),
            Projected
    end.

%% Select entries eligible for context reduction.
-spec eligible(#{
    browser_names := [binary()], context_budget := map(), history := [map()], atom() => term()
}) -> [binary()].
eligible(#{history := History, browser_names := BrowserNames, context_budget := Budget}) ->
    Calls = [
        Item
     || Item <- History,
        lists:member(maps:get(<<"type">>, Item, null), [<<"function_call">>, <<"computer_call">>])
    ],
    Screenshots = [
        maps:get(<<"call_id">>, Item)
     || Item <- History,
        maps:get(<<"type">>, Item, null) =:= <<"computer_call_output">> orelse
            (maps:get(<<"type">>, Item, null) =:= <<"function_call_output">> andalso
                is_list(maps:get(<<"output">>, Item, null)) andalso
                lists:any(
                    fun
                        (#{<<"type">> := <<"input_image">>}) ->
                            true;
                        (_) ->
                            false
                    end,
                    maps:get(<<"output">>, Item)
                ))
    ],
    Computer = [
        maps:get(<<"call_id">>, Item)
     || Item <- Calls, maps:get(<<"type">>, Item) =:= <<"computer_call">>
    ],
    Browser = [
        maps:get(<<"call_id">>, Item)
     || Item <- Calls, lists:member(maps:get(<<"name">>, Item, null), BrowserNames)
    ],
    Recent = lists:sublist(
        lists:reverse(Screenshots), maps:get(keep_recent_screenshots, Budget, 1)
    ),
    Safety = [
        maps:get(<<"call_id">>, Item)
     || Item <- History,
        maps:get(<<"pending_safety_checks">>, Item, []) =/= [] orelse
            maps:get(<<"acknowledged_safety_checks">>, Item, []) =/= []
    ],
    Protected =
        Recent ++ lists:sublist(lists:reverse(Computer), 1) ++
            lists:sublist(lists:reverse(Browser), 1) ++ Safety,
    [
        maps:get(<<"call_id">>, Item)
     || Item <- Calls, not lists:member(maps:get(<<"call_id">>, Item), Protected)
    ].

%% Preserve a completed tool receipt when reducing history.
-spec receipt(#{binary() => term()}) -> map().
receipt(#{<<"type">> := <<"function_call">>, <<"call_id">> := ID, <<"name">> := Name}) ->
    #{<<"call_id">> => ID, <<"kind">> => <<"function_call">>, <<"name">> => Name};
receipt(#{<<"type">> := <<"computer_call">>, <<"call_id">> := ID}) ->
    #{<<"call_id">> => ID, <<"kind">> => <<"computer_call">>}.

%% Check whether the proposed request fits its remaining context budget.
-spec fits(non_neg_integer(), non_neg_integer(), #{atom() => term()}) -> boolean().
fits(Bytes, Images, Budget) ->
    Bytes =< maps:get(max_input_bytes, Budget) andalso Images =< maps:get(max_input_images, Budget).

%% Reject a ledger transition that would violate its consistency rules.
-spec require(
    boolean(),
    checkpoint_reconciliation_required
    | context_budget_exceeded
    | fresh_observation_required
    | invalid_checkpoint
    | invalid_compaction
    | revision_exhausted
    | unresolved_receipts,
    #{atom() => term()}
) -> ok.
require(true, _, _) ->
    ok;
require(false, Kind, State) ->
    fail(Kind, State).

%% Equivalent to `openai_runner_contract:fail(Kind, State)`.
-spec fail(atom(), map()) -> no_return().
fail(Kind, State) ->
    openai_runner_contract:fail(Kind, State).
