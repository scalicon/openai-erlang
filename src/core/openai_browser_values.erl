%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_browser_values).

-moduledoc false.

-export([state/2, result/2, origin/2]).

-type observation() :: #{binary() => boolean() | [map()] | non_neg_integer()}.
-type projected_state() :: #{binary() => [map()] | observation()}.

-doc "Validate the driver's current browser snapshot against the configured policy.".
-spec state(term(), null | map()) -> projected_state().
state(Value, Previous) when is_map(Value) ->
    Tabs = maps:get(<<"tabs">>, Value, invalid),
    need(is_list(Tabs)),
    Observation =
        case maps:find(<<"observation">>, Value) of
            error -> null;
            {ok, Raw} -> observation(Raw)
        end,
    monotonic_observation(Previous, Observation),
    Projected = [tab(Tab, Observation =/= null) || Tab <- Tabs],
    IDs = [maps:get(<<"id">>, Tab) || Tab <- Projected],
    need(length(IDs) =:= length(lists:usort(IDs))),
    need(Tabs =:= [] orelse length([true || #{<<"active">> := true} <- Projected]) =:= 1),
    Base = #{<<"tabs">> => Projected},
    case Observation of
        null ->
            Base;
        _ ->
            Truncated = lists:any(
                fun({RawTab, Tab}) ->
                    maps:get(<<"title">>, RawTab) =/= maps:get(<<"title">>, Tab)
                end,
                lists:zip(Tabs, Projected)
            ),
            Base#{
                <<"observation">> => Observation#{
                    <<"title_truncated">> :=
                        maps:get(<<"title_truncated">>, Observation) orelse Truncated
                }
            }
    end;
state(_, _) ->
    invalid().

%% Check the referenced tab and its current identity.
-spec tab(#{binary() => term()}, boolean()) -> #{binary() => term()}.
tab(#{<<"id">> := ID, <<"title">> := Title, <<"url">> := URL, <<"active">> := Active}, Modern) ->
    need(
        text(
            ID,
            case Modern of
                true -> 128;
                false -> infinity
            end,
            not Modern
        )
    ),
    need(text(Title, infinity, true) andalso is_boolean(Active)),
    #{
        <<"id">> => ID,
        <<"title">> =>
            case Modern of
                true -> truncate(Title, 1024);
                false -> Title
            end,
        <<"url">> => origin(URL, Modern),
        <<"active">> => Active
    };
tab(_, _) ->
    invalid().

-doc "Validate the target origin before allowing driver access.".
-spec origin(binary(), boolean()) -> binary().
origin(<<"about:blank">>, _) ->
    <<"about:blank">>;
origin(URL, Modern) ->
    need(text(URL, infinity, false)),
    try uri_string:parse(URL) of
        #{scheme := RawScheme} = URI ->
            Scheme = string:lowercase(RawScheme),
            case lists:member(Scheme, [<<"http">>, <<"https">>]) of
                false when not Modern -> <<Scheme/binary, ":">>;
                false ->
                    invalid();
                true ->
                    RawHost = string:lowercase(maps:get(host, URI, <<>>)),
                    Host =
                        case Modern of
                            true -> modern_host(RawHost);
                            false -> RawHost
                        end,
                    need(byte_size(Host) > 0),
                    need(
                        re:run(Host, <<"[%\\\\\\x00-\\x20\\x7f]">>, [{capture, none}]) =:= nomatch
                    ),
                    Port = maps:get(
                        port,
                        URI,
                        case Scheme of
                            <<"http">> -> 80;
                            _ -> 443
                        end
                    ),
                    need(is_integer(Port) andalso Port >= 0 andalso Port =< 65535),
                    Authority =
                        case binary:match(Host, <<":">>) of
                            nomatch -> Host;
                            _ -> <<"[", Host/binary, "]">>
                        end,
                    Suffix =
                        case {Scheme, Port} of
                            {<<"http">>, 80} -> <<>>;
                            {<<"https">>, 443} -> <<>>;
                            _ -> <<":", (integer_to_binary(Port))/binary>>
                        end,
                    Result = <<Scheme/binary, "://", Authority/binary, Suffix/binary>>,
                    need(text(Result, 2048, false)),
                    Result
            end;
        _ ->
            invalid()
    catch
        error:badarg -> invalid()
    end.

%% Validate DNS labels or an IP literal before accepting the navigation host.
-spec modern_host(binary()) -> binary().
modern_host(Host) ->
    case binary:match(Host, <<":">>) of
        nomatch ->
            Labels = binary:split(string:trim(Host, trailing, "."), <<".">>, [global]),
            need(
                Labels =/= [] andalso
                    lists:all(
                        fun(Label) ->
                            re:run(Label, <<"^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$">>, [
                                {capture, none}
                            ]) =:= match
                        end,
                        Labels
                    )
            ),
            case re:run(lists:last(Labels), <<"^(?:[0-9]+|0x[0-9a-f]*)$">>, [{capture, none}]) of
                match ->
                    case inet:parse_ipv4strict_address(binary_to_list(Host)) of
                        {ok, Address} ->
                            Canonical = list_to_binary(inet:ntoa(Address)),
                            need(Canonical =:= Host),
                            Canonical;
                        _ ->
                            invalid()
                    end;
                nomatch ->
                    Host
            end;
        _ ->
            case inet:parse_ipv6strict_address(binary_to_list(Host)) of
                {ok, Address} -> list_to_binary(inet:ntoa(Address));
                _ -> invalid()
            end
    end.

%% Validate the observation supplied by the browser driver.
-spec observation(#{binary() => term()}) -> observation().
observation(#{
    <<"version">> := 1,
    <<"sequence">> := Sequence,
    <<"dropped_changes">> := Dropped,
    <<"title_truncated">> := Truncated,
    <<"changes">> := Changes
}) ->
    need(
        counter(Sequence) andalso counter(Dropped) andalso is_boolean(Truncated) andalso
            is_list(Changes)
    ),
    need(Sequence =:= Dropped + length(Changes)),
    Projected = [
        change(Change, Dropped + Index)
     || {Change, Index} <- lists:zip(Changes, lists:seq(1, length(Changes)))
    ],
    #{
        <<"version">> => 1,
        <<"sequence">> => Sequence,
        <<"dropped_changes">> => Dropped,
        <<"title_truncated">> => Truncated,
        <<"changes">> => Projected
    };
observation(_) ->
    invalid().

%% Compare the latest browser state with the previous snapshot.
-spec change(#{binary() => term()}, non_neg_integer()) -> map().
change(#{<<"type">> := Kind, <<"sequence">> := Position, <<"tab_id">> := Tab} = Value, Position) ->
    need(counter(Position)),
    Nullable = lists:member(Kind, [<<"navigation_refused">>, <<"download">>]),
    need((Nullable andalso Tab =:= null) orelse text(Tab, 128, false)),
    Base = maps:with([<<"type">>, <<"sequence">>, <<"tab_id">>], Value),
    case Kind of
        <<"navigation_refused">> ->
            enum_field(Base, Value, <<"reason">>, [<<"policy">>, <<"unsupported">>]);
        <<"download">> ->
            enum_field(Base, Value, <<"status">>, [
                <<"blocked">>, <<"started">>, <<"completed">>, <<"failed">>
            ]);
        <<"dialog_dismissed">> ->
            enum_field(Base, Value, <<"kind">>, [
                <<"alert">>, <<"confirm">>, <<"prompt">>, <<"beforeunload">>, <<"other">>
            ]);
        _ ->
            need(
                lists:member(Kind, [
                    <<"tab_opened">>, <<"tab_closed">>, <<"tab_switched">>, <<"navigation">>
                ])
            ),
            Base
    end;
change(_, _) ->
    invalid().

%% Validate a selected field against its supported values.
-spec enum_field(#{binary() => term()}, #{binary() => term()}, binary(), nonempty_list(binary())) ->
    map().
enum_field(Base, Value, Key, Choices) ->
    Field = maps:get(Key, Value, invalid),
    need(lists:member(Field, Choices)),
    Base#{Key => Field}.

%% Reject observations that move backwards in version.
-spec monotonic_observation(null | observation(), null | observation()) -> ok.
monotonic_observation(null, _) ->
    ok;
monotonic_observation(_, null) ->
    invalid();
monotonic_observation(Previous, Current) ->
    OldSequence = maps:get(<<"sequence">>, Previous),
    OldDropped = maps:get(<<"dropped_changes">>, Previous),
    Sequence = maps:get(<<"sequence">>, Current),
    Dropped = maps:get(<<"dropped_changes">>, Current),
    need(Sequence >= OldSequence andalso Dropped >= OldDropped),
    OldChanges = maps:get(<<"changes">>, Previous),
    Changes = maps:get(<<"changes">>, Current),
    Overlap = max(0, OldSequence - Dropped),
    need(
        lists:sublist(Changes, Overlap) =:=
            lists:sublist(
                lists:nthtail(min(length(OldChanges), Dropped - OldDropped), OldChanges), Overlap
            )
    ).

-doc "Validate a member's return value before exposing it as tool output.".
-spec result(binary(), term()) -> term().
result(Member, Value) ->
    case lists:member(Member, openai_browser_schema:rich_reads()) of
        true ->
            report(Member, Value);
        false ->
            case Member of
                <<"screenshot">> ->
                    image(Value);
                <<"zoom">> ->
                    image(Value);
                <<"run_script">> ->
                    need(text(Value, infinity, true)),
                    Value;
                <<"upload_file">> ->
                    file_result(Value);
                <<"download_file">> ->
                    file_result(Value);
                _ ->
                    need(Value =:= ok orelse Value =:= null orelse text(Value, infinity, true)),
                    case Value of
                        ok -> null;
                        _ -> Value
                    end
            end
    end.

%% Build the permitted observation report for this operation.
-spec report(binary(), null | binary() | map()) -> null | binary() | map().
report(Member, Value) when Value =:= null; is_binary(Value) ->
    need(Member =/= <<"read_page_scoped">> andalso Member =/= <<"read_diagnostics">>),
    need(Value =:= null orelse text(Value, infinity, true)),
    Value;
report(
    Member,
    #{<<"version">> := 1, <<"text">> := Text, <<"elements">> := Elements, <<"omitted">> := Omitted} =
        Value
) ->
    need(text(Text, infinity, true) andalso is_list(Elements) andalso is_list(Omitted)),
    need(
        not lists:member(Member, [<<"get_page_text">>, <<"read_diagnostics">>]) orelse
            Elements =:= []
    ),
    Projected = [element_report(Element) || Element <- Elements],
    Refs = [maps:get(<<"ref">>, Element) || Element <- Projected],
    need(length(Refs) =:= length(lists:usort(Refs))),
    Codes = [
        <<"report_limit">>,
        <<"text_limit">>,
        <<"target_limit">>,
        <<"work_limit">>,
        <<"frame_limit">>,
        <<"unsupported_root">>,
        <<"unsupported_control">>,
        <<"remote_action">>,
        <<"private">>,
        <<"value">>,
        <<"name_limit">>
    ],
    need(
        length(Omitted) =:= length(lists:usort(Omitted)) andalso
            lists:all(
                fun(Code) ->
                    lists:member(Code, Codes)
                end,
                Omitted
            )
    ),
    Base = #{
        <<"version">> => 1,
        <<"text">> => Text,
        <<"elements">> => Projected,
        <<"omitted">> => Omitted
    },
    case Member of
        <<"read_page_scoped">> ->
            Scopes = maps:get(<<"scopes">>, Value, invalid),
            need(is_list(Scopes)),
            Clean = [scope(Scope) || Scope <- Scopes],
            AllRefs = Refs ++ [maps:get(<<"ref">>, Scope) || Scope <- Clean],
            need(length(AllRefs) =:= length(lists:usort(AllRefs))),
            Base#{<<"scopes">> => Clean};
        _ ->
            Base
    end;
report(_, _) ->
    invalid().

%% Select the reportable fields of an observed element.
-spec element_report(#{binary() => term()}) -> #{binary() => term()}.
element_report(#{<<"ref">> := Ref, <<"role">> := Role, <<"label">> := Label} = Value) ->
    need(text(Ref, 256, false) andalso text(Label, 256, false)),
    need(
        lists:member(Role, [
            <<"button">>,
            <<"textbox">>,
            <<"combobox">>,
            <<"checkbox">>,
            <<"radio">>,
            <<"slider">>,
            <<"listbox">>
        ])
    ),
    Base = #{<<"ref">> => Ref, <<"role">> => Role, <<"label">> => Label},
    WithChecked =
        case {lists:member(Role, [<<"checkbox">>, <<"radio">>]), maps:find(<<"checked">>, Value)} of
            {true, {ok, Checked}} ->
                need(is_boolean(Checked)),
                Base#{<<"checked">> => Checked};
            _ ->
                Base
        end,
    WithValue =
        case maps:find(<<"value">>, Value) of
            {ok, Text} ->
                need(text(Text, 512, true)),
                WithChecked#{<<"value">> => Text};
            error ->
                WithChecked
        end,
    case maps:find(<<"options">>, Value) of
        {ok, Options} ->
            need(is_list(Options)),
            WithValue#{<<"options">> => [option(Option, Role) || Option <- Options]};
        error ->
            WithValue
    end;
element_report(_) ->
    invalid().

%% Apply the configured reporting option or its default.
-spec option(#{binary() => term()}, binary()) -> map().
option(#{<<"label">> := Label, <<"value">> := Value} = Raw, Role) ->
    need(text(Label, 256, false) andalso text(Value, 512, true)),
    Base = #{<<"label">> => Label, <<"value">> => Value},
    case {Role, maps:find(<<"selected">>, Raw)} of
        {<<"listbox">>, {ok, Selected}} ->
            need(is_boolean(Selected)),
            Base#{<<"selected">> => Selected};
        _ ->
            Base
    end;
option(_, _) ->
    invalid().

%% Validate the scope of a browser reference.
-spec scope(#{binary() => term()}) -> #{binary() => term()}.
scope(#{<<"ref">> := Ref, <<"label">> := Label}) ->
    need(text(Ref, 256, false) andalso text(Label, 256, false)),
    #{<<"ref">> => Ref, <<"label">> => Label};
scope(_) ->
    invalid().

%% Check screenshot data before including it in a result.
-spec image(#{binary() => term()}) -> #{binary() => term()}.
image(#{<<"type">> := <<"input_image">>} = Value) ->
    Keys = [
        <<"type">>, <<"image_url">>, <<"file_id">>, <<"detail">>, <<"prompt_cache_breakpoint">>
    ],
    need(maps:without(Keys, Value) =:= #{}),
    URL = maps:get(<<"image_url">>, Value, null),
    File = maps:get(<<"file_id">>, Value, null),
    need((URL =:= null orelse nonblank(URL)) andalso (File =:= null orelse nonblank(File))),
    need(URL =/= null orelse File =/= null),
    Detail = maps:get(<<"detail">>, Value, null),
    need(lists:member(Detail, [null, <<"auto">>, <<"low">>, <<"high">>, <<"original">>])),
    Breakpoint = maps:get(<<"prompt_cache_breakpoint">>, Value, null),
    need(Breakpoint =:= null orelse Breakpoint =:= #{<<"mode">> => <<"explicit">>}),
    Value;
image(_) ->
    invalid().

%% Validate the file grant result without exposing unrelated files.
-spec file_result(#{binary() => term()}) -> #{binary() => term()}.
file_result(
    #{<<"version">> := 1, <<"status">> := Status, <<"effect">> := Effect, <<"cleanup">> := Cleanup} =
        Value
) ->
    need(map_size(Value) =:= 4),
    need(
        lists:member({Status, Effect}, [
            {<<"completed">>, <<"completed">>},
            {<<"refused">>, <<"none">>},
            {<<"unknown">>, <<"unknown">>},
            {<<"interrupted">>, <<"none">>},
            {<<"interrupted">>, <<"unknown">>}
        ])
    ),
    need(lists:member(Cleanup, [<<"not_started">>, <<"pending">>, <<"completed">>])),
    Value;
file_result(_) ->
    invalid().

%% Require a nonblank identifier or label.
-spec nonblank(openai_request:json_value()) -> boolean().
nonblank(Value) ->
    text(Value, infinity, false) andalso string:trim(Value) =/= <<>>.

%% Apply the field's text validation and length policy.
-spec text(openai_request:json_value(), timeout(), boolean()) -> boolean().
text(Value, Limit, Empty) when is_binary(Value) ->
    (Empty orelse byte_size(Value) > 0) andalso
        (Limit =:= infinity orelse byte_size(Value) =< Limit) andalso
        is_binary(unicode:characters_to_binary(Value, utf8, utf8));
text(_, _, _) ->
    false.

%% Trim text at the configured reporting limit.
-spec truncate(binary(), 1024) -> binary().
truncate(Value, Limit) when byte_size(Value) =< Limit ->
    Value;
truncate(Value, Limit) ->
    case unicode:characters_to_binary(binary:part(Value, 0, Limit)) of
        Binary when is_binary(Binary) -> Binary;
        {incomplete, Good, _} -> Good;
        {error, _, _} -> invalid()
    end.

%% Check a nonnegative version or counter.
-spec counter(openai_request:json_value()) -> boolean().
counter(Value) ->
    is_integer(Value) andalso Value >= 0 andalso Value =< 9007199254740991.

%% Reject a failed browser value check.
-spec need(true) -> ok.
need(true) ->
    ok;
need(false) ->
    invalid().

%% Return a sanitized invalid browser value failure.
-spec invalid() -> no_return().
invalid() ->
    throw(browser_invalid_report).
