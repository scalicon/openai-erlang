%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_parsing).

-moduledoc "Finite buffered structured parsing shared by public resource helpers. No tool execution.".

-export([request/4]).
-export([effective_tools/3, last_format/1, wire_history/2]).
-export([validate_json_value/1]).

-export_type([descriptor/0, validator/0, options/0, result/0]).

-doc "Application parser receiving encoded text and returning a value or validation failure.".
-type validator() :: fun((binary()) -> {ok, openai_partial_json:value()} | {error, term()}).
-doc "Named schema and local validator for structured outputs.".
-type descriptor() :: #{name := binary(), schema := map(), parse := validator()}.
-doc "Request settings for structured chat or Responses parsing.".
-type options() :: openai_chat_completions:parse_options() | openai_responses:parse_options().
-doc "Successful parsing operation in the requested response mode or a public error.".
-type result() :: {ok, openai_response:response() | openai_body:body()} | {error, openai:error()}.

-type context() :: #{kind := chat | responses, parser := validator() | undefined, tools := [map()]}.
-type parsed_field() :: {[binary() | non_neg_integer()], openai_partial_json:value()}.

%% Prepare structured parsing and dispatch the requested resource call.
-doc false.
-spec request(openai:client(), chat | responses, map(), map()) -> result().
request(Client, Kind, Params, Options) when is_map(Params), is_map(Options) ->
    case prepare(Kind, Params, Options) of
        {ok, Path, Prepared, Cast, Wrapper, Context} ->
            Parser = fun(R) ->
                parse(R, Context)
            end,
            case Wrapper of
                normal ->
                    case openai:post(Client, Path, Prepared) of
                        {ok, R} ->
                            case openai_response:is_raw(R) of
                                true ->
                                    openai_body:cached(
                                        R, Cast, Parser, maps:get(body_limits, Prepared, #{})
                                    );
                                false ->
                                    Parser(R)
                            end;
                        Error ->
                            Error
                    end;
                _ ->
                    Request = (maps:with([json, headers, query, security], Prepared))#{
                        method => post, path => Path, ref => make_ref()
                    },
                    BodyOptions = maps:with(
                        [
                            response_mode,
                            security,
                            timeout,
                            total_timeout_ms,
                            max_retries,
                            follow_redirects,
                            body_limits,
                            stream_limits,
                            stream
                        ],
                        Prepared
                    ),
                    case
                        openai_body:open(Client, Request, BodyOptions, {structured, Cast, Parser})
                    of
                        {ok, B} when Wrapper =:= raw ->
                            case openai_body:read(B) of
                                {ok, _} ->
                                    case openai_body:close(B) of
                                        ok -> {ok, B};
                                        Error -> release_error(B, Error)
                                    end;
                                Error ->
                                    release_error(B, Error)
                            end;
                        Result ->
                            Result
                    end
            end;
        Error ->
            Error
    end;
request(_, _, _, _) ->
    failure(invalid_argument).

%% Release resources acquired before parsing failed.
-spec release_error(openai_body:body(), {error, openai:error()}) -> {error, openai:error()}.
release_error(B, Error) ->
    case openai_body:release(B) of
        ok -> Error;
        Cleanup -> Cleanup
    end.

%% Separate application parsers from the JSON request.
-spec prepare(chat | responses, map(), options()) ->
    {ok, binary(), openai:verb_options(), chat_completion | responses, body | normal | raw,
        context()}
    | {error, openai:error()}.
prepare(Kind, Params, Options) ->
    try
        true = openai_body:valid_limits(maps:get(body_limits, Options, #{})),
        P = named(Params),
        Cast =
            case Kind of
                chat -> chat_completion;
                responses -> responses
            end,
        ParsedCast =
            case Kind of
                chat -> parsed_chat_completion;
                responses -> parsed_responses
            end,
        Mode = maps:get(response_mode, Options, ParsedCast),
        Wrapper =
            case Mode of
                ParsedCast -> normal;
                {raw, ParsedCast} -> raw;
                {body, ParsedCast} when Kind =:= chat -> body;
                _ -> throw(unsupported_option)
            end,
        {Wire, Context} = context(Kind, P, Options),
        {PreparedWire, O} =
            case {Kind, maps:find(verbosity, Wire)} of
                {responses, {ok, V}} when V =/= omit, V =/= undefined ->
                    Extra = optional(maps:get(extra_body, Options, undefined), #{}),
                    {maps:remove(verbosity, Wire), Options#{
                        response_mode => Cast,
                        extra_body => maps:merge(#{<<"verbosity">> => V}, Extra)
                    }};
                {responses, {ok, _}} ->
                    {maps:remove(verbosity, Wire), Options#{response_mode => Cast}};
                _ ->
                    {Wire, Options#{response_mode => Cast}}
            end,
        Prepared =
            case Kind of
                chat ->
                    openai_chat_completions:prepare(PreparedWire, O, create);
                responses ->
                    {Body, Options1} = wire_history(PreparedWire, O),
                    openai_responses:prepare_body(Body, Options1, responses)
            end,
        case Prepared of
            {ok, Q} ->
                Path =
                    case Kind of
                        chat -> <<"/chat/completions">>;
                        responses -> <<"/responses">>
                    end,
                DefaultHeaders =
                    (case Kind of
                        chat -> [{<<"X-Stainless-Helper-Method">>, <<"chat.completions.parse">>}];
                        responses -> []
                    end) ++
                        case Wrapper of
                            raw -> [{<<"X-Stainless-Raw-Response">>, <<"true">>}];
                            body -> [{<<"X-Stainless-Raw-Response">>, <<"stream">>}];
                            _ -> []
                        end,
                H0 = openai_headers:merge_defaults(
                    DefaultHeaders, maps:get(headers, Q)
                ),
                H =
                    case Wrapper of
                        normal ->
                            H0;
                        _ ->
                            Marker =
                                case Wrapper of
                                    raw -> <<"true">>;
                                    body -> <<"stream">>
                                end,
                            %% Wrapper selection overrides its canonical marker, as in reference decorators.
                            lists:keydelete(<<"X-Stainless-Raw-Response">>, 1, H0) ++
                                [{<<"X-Stainless-Raw-Response">>, Marker}]
                    end,
                ok = openai_request:validate_headers(H),
                %% Reference parse is buffered even when Responses wire stream=true.
                {ok, Path, Q#{headers := H, stream := false}, Cast, Wrapper, Context};
            Error ->
                Error
        end
    catch
        throw:K when K =:= invalid_argument; K =:= unsupported_option -> failure(K);
        _:_ -> failure(invalid_argument)
    end.

%% Check whether the supplied definition provides a name.
-spec named(#{atom() => term()}) -> map().
named(P) ->
    maps:fold(
        fun(K, V, A) ->
            Key =
                case K of
                    X when is_atom(X) -> X;
                    X when is_binary(X) -> binary_to_existing_atom(X);
                    _ -> throw(invalid_argument)
                end,
            true = not maps:is_key(Key, A),
            A#{Key => V}
        end,
        #{},
        P
    ).

%% Retain the selected tools and output parser for response handling.
-spec context(chat | responses, map(), map()) -> {map(), context()}.
context(chat, P, _) ->
    true = not maps:is_key(stream, P),
    Format = maps:get(response_format, P, undefined),
    {WireFormat, F} =
        case Format of
            {typed, D} -> {format(D, chat), descriptor(D)};
            V when is_map(V); V =:= undefined; V =:= omit -> {Format, undefined};
            _ -> throw(invalid_argument)
        end,
    Tools = tools(maps:get(tools, P, undefined)),
    true = is_list(Tools),
    lists:foreach(
        fun(T) ->
            true = maps:get(<<"type">>, T) =:= <<"function">>,
            true = maps:get(<<"strict">>, maps:get(<<"function">>, T), false) =:= true
        end,
        Tools
    ),
    W =
        case maps:is_key(response_format, P) of
            true -> P#{response_format := WireFormat};
            false -> P
        end,
    {wire_tools(W#{stream => false}), #{kind => chat, parser => F, tools => Tools}};
context(responses, P, Options) ->
    D = maps:get(text_format, P, undefined),
    F0 =
        case D of
            undefined -> undefined;
            omit -> undefined;
            _ -> descriptor(D)
        end,
    Text = optional(maps:get(text, P, undefined), #{}),
    true = is_map(Text),
    true = F0 =:= undefined orelse not maps:is_key(<<"format">>, Text),
    Text1 =
        case F0 of
            undefined -> Text;
            _ -> Text#{<<"format">> => format(D, responses)}
        end,
    W0 = maps:without([text_format, output_parser], P),
    W =
        case F0 of
            undefined -> W0;
            _ -> W0#{text => Text1}
        end,
    Override = maps:get(output_parser, P, undefined),
    true = Override =:= undefined orelse Override =:= null orelse is_function(Override, 1),
    Extra = optional(maps:get(extra_body, Options, undefined), #{}),
    Input = maps:get(<<"input">>, Extra, maps:get(input, P, undefined)),
    F = select_parser(Input, Text1, F0, Override),
    Tools = effective_tools(Input, Extra, maps:get(tools, P, undefined)),
    true = is_list(Tools),
    lists:foreach(fun response_tool/1, Tools),
    {wire_tools(W), #{kind => responses, parser => F, tools => Tools}}.

%% Removal changes selection but keeps definitions available for later references.
-doc "Resolve tool declarations after request overrides.".
-spec effective_tools(term(), map(), term()) -> [map()].
effective_tools(Input, Extra, Initial) ->
    Base = tools(optional(maps:get(<<"tools">>, Extra, Initial), [])),
    History =
        case is_list(Input) of
            true -> Input;
            false -> []
        end,
    Changes = lists:flatmap(fun tool_changes/1, History),
    case Changes of
        [] ->
            Base;
        _ ->
            Start = lists:foldl(fun(T, S) -> select_tool(declare, T, S) end, {#{}, #{}, #{}}, Base),
            {Known, Active, Members} = lists:foldl(fun apply_change/2, Start, Changes),
            maps:values(
                maps:fold(
                    fun(Key, Selection, Acc) ->
                        Group = maps:get(Key, Known),
                        Default = maps:is_key(Key, Active),
                        Selected = [
                            T
                         || T <- maps:get(<<"tools">>, Group, []),
                            maps:get(maps:get(<<"name">>, T, undefined), Selection, Default)
                        ],
                        Acc#{Key => Group#{<<"tools">> => Selected}}
                    end,
                    Active,
                    Members
                )
            )
    end.

%% Extract changes that affect the tools available to the parser.
-spec tool_changes(openai_request:json_value() | undefined) -> [{declare | binary(), [map()]}].
tool_changes(#{
    <<"type">> := <<"additional_tools">>, <<"role">> := <<"developer">>, <<"tools">> := Ts
}) when is_list(Ts) ->
    [{declare, Ts}];
tool_changes(#{<<"type">> := <<"configuration_update">>, <<"tools">> := Ops}) when is_map(Ops) ->
    [
        {Op, Ts}
     || Op <- [<<"remove">>, <<"add">>, <<"replace">>],
        Ts <- [maps:get(Op, Ops, undefined)],
        is_list(Ts)
    ];
tool_changes(_) ->
    [].

%% Apply a tool change to the active parser context.
-spec apply_change({atom() | binary(), [map()]}, {map(), map(), map()}) -> {map(), map(), map()}.
apply_change({Op, Entries}, {Known, _, _} = State) ->
    Start =
        case Op of
            <<"replace">> -> {Known, #{}, #{}};
            _ -> State
        end,
    lists:foldl(
        fun
            (Entry, S) when Op =:= <<"remove">> -> select_tool(remove, Entry, S);
            (Entry, S) when Op =:= declare -> select_tool(declare, Entry, S);
            (#{<<"definition">> := T}, S) -> select_tool(declare, T, S);
            (#{<<"reference">> := T}, S) -> select_tool(enable, T, S);
            (_, S) -> S
        end,
        Start,
        Entries
    ).

%% Select a parser for the tool identified by this request.
-spec select_tool(declare | enable | remove, map(), {map(), map(), map()}) -> {map(), map(), map()}.
select_tool(
    Op, #{<<"type">> := <<"function">>, <<"namespace">> := NS, <<"name">> := N}, {K, A, M} = S
) when is_binary(NS) ->
    Key = {<<"namespace">>, NS},
    case maps:is_key(Key, K) of
        true -> {K, A, M#{Key => (maps:get(Key, M, #{}))#{N => Op =/= remove}}};
        false -> S
    end;
select_tool(Op, #{<<"type">> := Type, <<"name">> := N} = Tool, {K, A, M} = S) when
    is_binary(N), (Type =:= <<"function">> orelse Type =:= <<"namespace">>)
->
    Key = {Type, N},
    Rest = maps:remove(Key, M),
    case Op of
        remove -> {K, maps:remove(Key, A), Rest};
        declare -> {K#{Key => Tool}, A#{Key => Tool}, Rest};
        enable when is_map_key(Key, K) -> {K, A#{Key => maps:get(Key, K)}, Rest};
        enable -> S
    end;
select_tool(_, _, S) ->
    S.

%% Read an optional parsing parameter using its default.
-spec optional(Value | undefined | omit, [] | #{}) -> Value | [] | #{}.
optional(V, D) when V =:= undefined; V =:= omit; V =:= null ->
    D;
optional(V, _) ->
    V.

%% Normalize the collection of registered tool parsers.
-spec tools(omit | undefined | maybe_improper_list()) -> maybe_improper_list().
tools(V) when V =:= undefined; V =:= omit ->
    [];
tools(V) when is_list(V) ->
    V;
tools(_) ->
    throw(invalid_argument).

%% Build a tool descriptor for the Responses API.
-spec response_tool(#{term() => term()}) -> ok.
response_tool(#{<<"type">> := <<"function">>, <<"function">> := _}) ->
    throw(unsupported_option);
response_tool(#{<<"type">> := <<"namespace">>, <<"tools">> := Ts}) when is_list(Ts) ->
    lists:foreach(fun response_tool/1, Ts);
response_tool(T) when is_map(T) ->
    ok;
response_tool(_) ->
    throw(invalid_argument).

%% Separate a parser callback from its wire declaration.
-spec descriptor(descriptor()) -> validator().
descriptor(#{name := N, schema := S, parse := F} = D) when
    is_binary(N), is_map(S), is_function(F, 1), map_size(D) =:= 3
->
    F;
descriptor(_) ->
    throw(invalid_argument).

%% Normalize the requested structured output format.
-spec format(descriptor(), chat | responses) -> #{binary() => term()}.
format(D, Kind) ->
    _ = descriptor(D),
    F = #{
        <<"name">> => maps:get(name, D), <<"schema">> => maps:get(schema, D), <<"strict">> => true
    },
    case Kind of
        chat -> #{<<"type">> => <<"json_schema">>, <<"json_schema">> => F};
        responses -> F#{<<"type">> => <<"json_schema">>}
    end.

%% Resolve the effective parser after applying request options.
-spec select_parser(term(), term(), undefined | validator(), term()) -> undefined | validator().
select_parser(_, _, _, null) ->
    undefined;
select_parser(Input, Text, F, Override) ->
    Update = last_format(Input),
    case Update of
        #{<<"type">> := <<"text">>} ->
            true = Override =:= undefined,
            undefined;
        U when is_map(U), F =/= undefined, Override =:= undefined ->
            true = U =:= maps:get(<<"format">>, Text, undefined),
            F;
        _ ->
            case Override of
                undefined -> F;
                _ -> Override
            end
    end.

-doc "Find the last applicable output format declaration.".
-spec last_format(term()) -> map() | undefined.
last_format(Input) when is_list(Input) ->
    lists:foldl(
        fun
            (
                #{<<"type">> := <<"configuration_update">>, <<"text">> := #{<<"format">> := F}}, _
            ) when is_map(F) ->
                F;
            (_, A) ->
                A
        end,
        undefined,
        Input
    );
last_format(_) ->
    undefined.

%% Keep local parsers in the selection context only.
-doc "Strip application-only fields from request history.".
-spec wire_history(map(), map()) -> {map(), map()}.
wire_history(Params, Options) ->
    Clean =
        case Options of
            #{extra_body := Extra} when is_map(Extra) ->
                E = clean_list(<<"tools">>, Extra, fun wire_tool/1),
                Options#{extra_body := clean_list(<<"input">>, E, fun wire_item/1)};
            _ ->
                Options
        end,
    {clean_list(input, Params, fun wire_item/1), Clean}.

%% Clean nested entries while preserving their order.
-spec clean_list(input | binary(), map(), fun((map()) -> map())) -> map().
clean_list(Key, Map, Clean) ->
    case Map of
        #{Key := Values} when is_list(Values) -> Map#{Key := lists:map(Clean, Values)};
        _ -> Map
    end.

%% Convert one history entry into its wire representation.
-spec wire_item(openai_request:json_value()) -> openai_request:json_value().
wire_item(#{<<"type">> := <<"additional_tools">>} = Item) ->
    clean_list(<<"tools">>, Item, fun wire_tool/1);
wire_item(#{<<"type">> := <<"configuration_update">>, <<"tools">> := Ops} = Item) when
    is_map(Ops)
->
    Clean = fun
        (#{<<"definition">> := Tool} = Entry) -> Entry#{<<"definition">> := wire_tool(Tool)};
        (Entry) -> Entry
    end,
    Item#{<<"tools">> := clean_list(<<"replace">>, clean_list(<<"add">>, Ops, Clean), Clean)};
wire_item(Item) ->
    Item.

%% Build the tool list sent to the service.
-spec wire_tools(#{term() => term()}) -> map().
wire_tools(P) ->
    case maps:find(tools, P) of
        {ok, Ts} when is_list(Ts) -> P#{tools := [wire_tool(T) || T <- Ts]};
        _ -> P
    end.

%% Remove local parser metadata from a tool definition.
-spec wire_tool(#{term() => term()}) -> map().
wire_tool(T) when is_map(T) ->
    case maps:find(parse, T) of
        {ok, F} -> true = is_function(F, 1);
        error -> ok
    end,
    W = maps:remove(parse, T),
    case W of
        #{<<"type">> := <<"namespace">>, <<"tools">> := Ts} ->
            W#{<<"tools">> := [wire_tool(X) || X <- Ts]};
        _ ->
            W
    end;
wire_tool(_) ->
    throw(invalid_argument).

%% Apply the configured output and argument parsers to a response.
-spec parse(openai_response:response(), context()) ->
    {ok, openai_response:response()} | {error, openai:error()}.
parse(R, Context) ->
    try
        %% Read unprojected JSON, not model-coerced data. Retain original R unchanged.
        Data = openai_response:source_data(R),
        true = is_map(Data),
        Values =
            case maps:get(kind, Context) of
                chat -> chat_values(Data, Context);
                responses -> response_values(Data, Context)
            end,
        openai_response:with_parsed(R, Values)
    catch
        throw:Finish when
            Finish =:= length_finish_reason; Finish =:= content_filter_finish_reason
        ->
            {error, E} = failure(Finish),
            {error, E#{completion => R}};
        throw:K when
            K =:= validator_failed;
            K =:= invalid_response
        ->
            failure(K);
        _:_ ->
            failure(invalid_response)
    end.

%% Attach parsed values to chat choices and their tool calls.
-spec chat_values(map(), context()) -> [parsed_field()].
chat_values(#{<<"choices">> := Choices}, C) when is_list(Choices) ->
    lists:append(
        indexed(
            fun(Choice, I) ->
                case maps:get(<<"finish_reason">>, Choice, null) of
                    <<"length">> -> throw(length_finish_reason);
                    <<"content_filter">> -> throw(content_filter_finish_reason);
                    _ -> ok
                end,
                M = maps:get(<<"message">>, Choice),
                Path = [<<"choices">>, I, <<"message">>],
                Content = maps:get(<<"content">>, M, null),
                Parsed =
                    case truthy(Content) andalso not truthy(maps:get(<<"refusal">>, M, null)) of
                        true -> validate(maps:get(parser, C), Content);
                        false -> null
                    end,
                [{Path ++ [<<"content">>], Parsed}] ++
                    lists:append(
                        indexed(
                            fun(T, J) ->
                                case T of
                                    #{<<"type">> := <<"function">>, <<"function">> := F} ->
                                        [
                                            {
                                                Path ++
                                                    [
                                                        <<"tool_calls">>,
                                                        J,
                                                        <<"function">>,
                                                        <<"arguments">>
                                                    ],
                                                tool(F, null, C)
                                            }
                                        ];
                                    _ ->
                                        []
                                end
                            end,
                            optional(maps:get(<<"tool_calls">>, M, null), [])
                        )
                    )
            end,
            Choices
        )
    );
chat_values(_, _) ->
    throw(invalid_response).

%% Attach parsed values to Responses output items.
-spec response_values(map(), context()) -> [parsed_field()].
response_values(#{<<"output">> := Output}, C) when is_list(Output) ->
    lists:append(
        indexed(
            fun(Item, I) ->
                Path = [<<"output">>, I],
                case Item of
                    #{<<"type">> := <<"message">>, <<"content">> := Parts} ->
                        lists:append(
                            indexed(
                                fun
                                    (#{<<"type">> := <<"output_text">>, <<"text">> := Text}, J) ->
                                        V =
                                            case maps:get(<<"phase">>, Item, null) of
                                                Phase when
                                                    Phase =:= null; Phase =:= <<"final_answer">>
                                                ->
                                                    validate(maps:get(parser, C), Text);
                                                _ ->
                                                    null
                                            end,
                                        [{Path ++ [<<"content">>, J, <<"text">>], V}];
                                    (_, _) ->
                                        []
                                end,
                                Parts
                            )
                        );
                    #{<<"type">> := <<"function_call">>} ->
                        [
                            {
                                Path ++ [<<"arguments">>],
                                tool(Item, maps:get(<<"namespace">>, Item, null), C)
                            }
                        ];
                    _ ->
                        []
                end
            end,
            Output
        )
    );
response_values(_, _) ->
    throw(invalid_response).

%% Parse tool arguments using the matching registration.
-spec tool(map(), null | binary() | undefined, context()) -> openai_partial_json:value().
tool(F, Namespace, C) ->
    Name = maps:get(<<"name">>, F),
    Tools = maps:get(tools, C),
    T =
        case maps:get(kind, C) of
            chat ->
                first([
                    X
                 || X <- Tools,
                    maps:get(<<"name">>, maps:get(<<"function">>, X, #{}), undefined) =:= Name
                ]);
            responses ->
                find_tool(Tools, Name, Namespace)
        end,
    case T of
        undefined ->
            null;
        #{parse := Parser} ->
            validate(Parser, maps:get(<<"arguments">>, F));
        _ ->
            Def = maps:get(<<"function">>, T, T),
            case truthy(maps:get(<<"strict">>, Def, false)) of
                true ->
                    case openai_partial_json:decode(maps:get(<<"arguments">>, F)) of
                        {ok, V} -> V;
                        _ -> throw(invalid_response)
                    end;
                false ->
                    null
            end
    end.

%% Look up the registered tool by name.
-spec find_tool([map()], binary(), binary() | undefined | null) -> undefined | map().
find_tool(Tools, Name, Namespace) ->
    Nested = [
        T
     || T <- Tools,
        maps:get(<<"type">>, T, undefined) =:= <<"namespace">>,
        maps:get(<<"name">>, T, undefined) =:= Namespace
    ],
    case Nested of
        [T | _] when Namespace =/= null ->
            first([
                X
             || X <- maps:get(<<"tools">>, T),
                maps:get(<<"type">>, X, undefined) =:= <<"function">>,
                maps:get(<<"name">>, X, undefined) =:= Name
            ]);
        _ when Namespace =:= null; Namespace =:= Name ->
            first([
                T
             || T <- Tools,
                maps:get(<<"type">>, T, undefined) =:= <<"function">>,
                maps:get(<<"name">>, T, undefined) =:= Name
            ]);
        _ ->
            undefined
    end.

%% Select the first available value from the supplied candidates.
-spec first([map()]) -> undefined | map().
first([T | _]) ->
    T;
first([]) ->
    undefined.

%% Associate parsed values with their original positions.
-spec indexed(fun((term(), non_neg_integer()) -> [parsed_field()]), [term()]) -> [[parsed_field()]].
indexed(F, List) ->
    [F(V, I) || {V, I} <- lists:zip(List, lists:seq(0, length(List) - 1))].

%% Validate a parsed value against its declared representation.
-spec validate(undefined | validator(), binary()) -> openai_partial_json:value().
validate(undefined, _) ->
    null;
validate(F, B) when is_binary(B) ->
    try
        V =
            case F(B) of
                {ok, X} -> X;
                _ -> throw(validator_failed)
            end,
        true = json_value(V),
        V
    catch
        _:_ -> throw(validator_failed)
    end;
validate(_, _) ->
    throw(invalid_response).

%% Check the supported JSON value shapes.
-spec json_value(term()) -> boolean().
json_value(V) when is_binary(V) ->
    utf8(V);
json_value(V) when
    is_integer(V);
    is_float(V);
    V =:= null;
    V =:= true;
    V =:= false;
    V =:= json_nan;
    V =:= json_positive_infinity;
    V =:= json_negative_infinity
->
    true;
json_value(V) when is_list(V) ->
    lists:all(fun json_value/1, V);
json_value(V) when is_map(V) ->
    lists:all(
        fun({K, X}) ->
            is_binary(K) andalso utf8(K) andalso json_value(X)
        end,
        maps:to_list(V)
    );
json_value(_) ->
    false.

%% Require valid UTF-8 for a JSON string.
-spec utf8(unicode:chardata()) -> boolean().
utf8(B) ->
    is_binary(unicode:characters_to_binary(B, utf8, utf8)).

%% Reject values that cannot be represented in the JSON payload.
-doc false.
-spec validate_json_value(term()) -> boolean().
validate_json_value(Value) ->
    json_value(Value).

%% Interpret optional parsing flags using the supported truth values.
-spec truthy(openai_partial_json:value() | undefined) -> boolean().
truthy(V) when V =:= null; V =:= false; V =:= undefined; V =:= <<>>; V =:= []; V =:= #{} ->
    false;
truthy(V) when is_number(V), V == 0 ->
    false;
truthy(_) ->
    true.

%% Return a sanitized structured parsing failure.
-spec failure(
    content_filter_finish_reason
    | invalid_argument
    | invalid_response
    | length_finish_reason
    | unsupported_option
    | validator_failed
) ->
    {error, #{
        kind :=
            content_filter_finish_reason
            | invalid_argument
            | invalid_response
            | length_finish_reason
            | unsupported_option
            | validator_failed,
        message := <<_:200>>
    }}.
failure(K) ->
    {error, #{kind => K, message => <<"Structured parsing failed">>}}.
