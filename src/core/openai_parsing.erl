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
            Parser = fun(Response) ->
                parse(Response, Context)
            end,
            case Wrapper of
                normal ->
                    case openai:post(Client, Path, Prepared) of
                        {ok, Response} ->
                            case openai_response:is_raw(Response) of
                                true ->
                                    openai_body:cached(
                                        Response, Cast, Parser, maps:get(body_limits, Prepared, #{})
                                    );
                                false ->
                                    Parser(Response)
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
                        {ok, Body} when Wrapper =:= raw ->
                            case openai_body:read(Body) of
                                {ok, _} ->
                                    case openai_body:close(Body) of
                                        ok -> {ok, Body};
                                        Error -> release_error(Body, Error)
                                    end;
                                Error ->
                                    release_error(Body, Error)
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
release_error(Body, Error) ->
    case openai_body:release(Body) of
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
        NamedParams = named(Params),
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
        {Wire, Context} = context(Kind, NamedParams, Options),
        {PreparedWire, RequestOptions} =
            case {Kind, maps:find(verbosity, Wire)} of
                {responses, {ok, Value}} when Value =/= omit, Value =/= undefined ->
                    Extra = optional(maps:get(extra_body, Options, undefined), #{}),
                    {maps:remove(verbosity, Wire), Options#{
                        response_mode => Cast,
                        extra_body => maps:merge(#{<<"verbosity">> => Value}, Extra)
                    }};
                {responses, {ok, _}} ->
                    {maps:remove(verbosity, Wire), Options#{response_mode => Cast}};
                _ ->
                    {Wire, Options#{response_mode => Cast}}
            end,
        Prepared =
            case Kind of
                chat ->
                    openai_chat_completions:prepare(PreparedWire, RequestOptions, create);
                responses ->
                    {Body, Options1} = wire_history(PreparedWire, RequestOptions),
                    openai_responses:prepare_body(Body, Options1, responses)
            end,
        case Prepared of
            {ok, Query} ->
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
                InitialHeaders = openai_headers:merge_defaults(
                    DefaultHeaders, maps:get(headers, Query)
                ),
                Headers =
                    case Wrapper of
                        normal ->
                            InitialHeaders;
                        _ ->
                            Marker =
                                case Wrapper of
                                    raw -> <<"true">>;
                                    body -> <<"stream">>
                                end,
                            %% Wrapper selection overrides its canonical marker, as in reference decorators.
                            lists:keydelete(<<"X-Stainless-Raw-Response">>, 1, InitialHeaders) ++
                                [{<<"X-Stainless-Raw-Response">>, Marker}]
                    end,
                ok = openai_request:validate_headers(Headers),
                %% Reference parse is buffered even when Responses wire stream=true.
                {ok, Path, Query#{headers := Headers, stream := false}, Cast, Wrapper, Context};
            Error ->
                Error
        end
    catch
        throw:Key when Key =:= invalid_argument; Key =:= unsupported_option -> failure(Key);
        _:_ -> failure(invalid_argument)
    end.

%% Check whether the supplied definition provides a name.
-spec named(#{atom() => term()}) -> map().
named(Params) ->
    maps:fold(
        fun(FieldKey, Value, Acc) ->
            Key =
                case FieldKey of
                    AtomKey when is_atom(AtomKey) -> AtomKey;
                    AtomKey when is_binary(AtomKey) -> binary_to_existing_atom(AtomKey);
                    _ -> throw(invalid_argument)
                end,
            true = not maps:is_key(Key, Acc),
            Acc#{Key => Value}
        end,
        #{},
        Params
    ).

%% Retain the selected tools and output parser for response handling.
-spec context(chat | responses, map(), map()) -> {map(), context()}.
context(chat, Params, _) ->
    true = not maps:is_key(stream, Params),
    Format = maps:get(response_format, Params, undefined),
    {WireFormat, Parser} =
        case Format of
            {typed, Descriptor} -> {format(Descriptor, chat), descriptor(Descriptor)};
            Value when is_map(Value); Value =:= undefined; Value =:= omit -> {Format, undefined};
            _ -> throw(invalid_argument)
        end,
    Tools = tools(maps:get(tools, Params, undefined)),
    true = is_list(Tools),
    lists:foreach(
        fun(Tool) ->
            true = maps:get(<<"type">>, Tool) =:= <<"function">>,
            true = maps:get(<<"strict">>, maps:get(<<"function">>, Tool), false) =:= true
        end,
        Tools
    ),
    Fields =
        case maps:is_key(response_format, Params) of
            true -> Params#{response_format := WireFormat};
            false -> Params
        end,
    {wire_tools(Fields#{stream => false}), #{kind => chat, parser => Parser, tools => Tools}};
context(responses, Params, Options) ->
    Descriptor = maps:get(text_format, Params, undefined),
    DescriptorParser =
        case Descriptor of
            undefined -> undefined;
            omit -> undefined;
            _ -> descriptor(Descriptor)
        end,
    Text = optional(maps:get(text, Params, undefined), #{}),
    true = is_map(Text),
    true = DescriptorParser =:= undefined orelse not maps:is_key(<<"format">>, Text),
    PreparedText =
        case DescriptorParser of
            undefined -> Text;
            _ -> Text#{<<"format">> => format(Descriptor, responses)}
        end,
    InitialFields = maps:without([text_format, output_parser], Params),
    Fields =
        case DescriptorParser of
            undefined -> InitialFields;
            _ -> InitialFields#{text => PreparedText}
        end,
    Override = maps:get(output_parser, Params, undefined),
    true = Override =:= undefined orelse Override =:= null orelse is_function(Override, 1),
    Extra = optional(maps:get(extra_body, Options, undefined), #{}),
    Input = maps:get(<<"input">>, Extra, maps:get(input, Params, undefined)),
    Parser = select_parser(Input, PreparedText, DescriptorParser, Override),
    Tools = effective_tools(Input, Extra, maps:get(tools, Params, undefined)),
    true = is_list(Tools),
    lists:foreach(fun response_tool/1, Tools),
    {wire_tools(Fields), #{kind => responses, parser => Parser, tools => Tools}}.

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
            Start = lists:foldl(
                fun(Tool, CurrentSelection) -> select_tool(declare, Tool, CurrentSelection) end,
                {#{}, #{}, #{}},
                Base
            ),
            {Known, Active, Members} = lists:foldl(fun apply_change/2, Start, Changes),
            maps:values(
                maps:fold(
                    fun(Key, Selection, Acc) ->
                        Group = maps:get(Key, Known),
                        Default = maps:is_key(Key, Active),
                        Selected = [
                            Tool
                         || Tool <- maps:get(<<"tools">>, Group, []),
                            maps:get(maps:get(<<"name">>, Tool, undefined), Selection, Default)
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
    <<"type">> := <<"additional_tools">>, <<"role">> := <<"developer">>, <<"tools">> := ToolEntries
}) when is_list(ToolEntries) ->
    [{declare, ToolEntries}];
tool_changes(#{<<"type">> := <<"configuration_update">>, <<"tools">> := Ops}) when is_map(Ops) ->
    [
        {Op, ToolEntries}
     || Op <- [<<"remove">>, <<"add">>, <<"replace">>],
        ToolEntries <- [maps:get(Op, Ops, undefined)],
        is_list(ToolEntries)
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
            (Entry, Selection) when Op =:= <<"remove">> -> select_tool(remove, Entry, Selection);
            (Entry, Selection) when Op =:= declare -> select_tool(declare, Entry, Selection);
            (#{<<"definition">> := Tool}, Selection) -> select_tool(declare, Tool, Selection);
            (#{<<"reference">> := Tool}, Selection) -> select_tool(enable, Tool, Selection);
            (_, Selection) -> Selection
        end,
        Start,
        Entries
    ).

%% Select a parser for the tool identified by this request.
-spec select_tool(declare | enable | remove, map(), {map(), map(), map()}) -> {map(), map(), map()}.
select_tool(
    Op,
    #{<<"type">> := <<"function">>, <<"namespace">> := NS, <<"name">> := Name},
    {Kind, Available, Selected} = Selection
) when is_binary(NS) ->
    Key = {<<"namespace">>, NS},
    case maps:is_key(Key, Kind) of
        true ->
            {Kind, Available, Selected#{
                Key => (maps:get(Key, Selected, #{}))#{Name => Op =/= remove}
            }};
        false ->
            Selection
    end;
select_tool(
    Op, #{<<"type">> := Type, <<"name">> := Name} = Tool, {Kind, Available, Selected} = Selection
) when
    is_binary(Name), (Type =:= <<"function">> orelse Type =:= <<"namespace">>)
->
    Key = {Type, Name},
    Rest = maps:remove(Key, Selected),
    case Op of
        remove -> {Kind, maps:remove(Key, Available), Rest};
        declare -> {Kind#{Key => Tool}, Available#{Key => Tool}, Rest};
        enable when is_map_key(Key, Kind) -> {Kind, Available#{Key => maps:get(Key, Kind)}, Rest};
        enable -> Selection
    end;
select_tool(_, _, Selection) ->
    Selection.

%% Read an optional parsing parameter using its default.
-spec optional(Value | undefined | omit, [] | #{}) -> Value | [] | #{}.
optional(Value, Default) when Value =:= undefined; Value =:= omit; Value =:= null ->
    Default;
optional(Value, _) ->
    Value.

%% Normalize the collection of registered tool parsers.
-spec tools(omit | undefined | maybe_improper_list()) -> maybe_improper_list().
tools(Value) when Value =:= undefined; Value =:= omit ->
    [];
tools(Value) when is_list(Value) ->
    Value;
tools(_) ->
    throw(invalid_argument).

%% Build a tool descriptor for the Responses API.
-spec response_tool(#{term() => term()}) -> ok.
response_tool(#{<<"type">> := <<"function">>, <<"function">> := _}) ->
    throw(unsupported_option);
response_tool(#{<<"type">> := <<"namespace">>, <<"tools">> := ToolEntries}) when
    is_list(ToolEntries)
->
    lists:foreach(fun response_tool/1, ToolEntries);
response_tool(Tool) when is_map(Tool) ->
    ok;
response_tool(_) ->
    throw(invalid_argument).

%% Separate a parser callback from its wire declaration.
-spec descriptor(descriptor()) -> validator().
descriptor(#{name := Name, schema := Schema, parse := Parser} = Descriptor) when
    is_binary(Name), is_map(Schema), is_function(Parser, 1), map_size(Descriptor) =:= 3
->
    Parser;
descriptor(_) ->
    throw(invalid_argument).

%% Normalize the requested structured output format.
-spec format(descriptor(), chat | responses) -> #{binary() => term()}.
format(Descriptor, Kind) ->
    _ = descriptor(Descriptor),
    Format = #{
        <<"name">> => maps:get(name, Descriptor),
        <<"schema">> => maps:get(schema, Descriptor),
        <<"strict">> => true
    },
    case Kind of
        chat -> #{<<"type">> => <<"json_schema">>, <<"json_schema">> => Format};
        responses -> Format#{<<"type">> => <<"json_schema">>}
    end.

%% Resolve the effective parser after applying request options.
-spec select_parser(term(), term(), undefined | validator(), term()) -> undefined | validator().
select_parser(_, _, _, null) ->
    undefined;
select_parser(Input, Text, Parser, Override) ->
    Update = last_format(Input),
    case Update of
        #{<<"type">> := <<"text">>} ->
            true = Override =:= undefined,
            undefined;
        UserFormat when is_map(UserFormat), Parser =/= undefined, Override =:= undefined ->
            true = UserFormat =:= maps:get(<<"format">>, Text, undefined),
            Parser;
        _ ->
            case Override of
                undefined -> Parser;
                _ -> Override
            end
    end.

-doc "Find the last applicable output format declaration.".
-spec last_format(term()) -> map() | undefined.
last_format(Input) when is_list(Input) ->
    lists:foldl(
        fun
            (
                #{
                    <<"type">> := <<"configuration_update">>,
                    <<"text">> := #{<<"format">> := ConfiguredFormat}
                },
                _
            ) when is_map(ConfiguredFormat) ->
                ConfiguredFormat;
            (_, Acc) ->
                Acc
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
                Entries = clean_list(<<"tools">>, Extra, fun wire_tool/1),
                Options#{extra_body := clean_list(<<"input">>, Entries, fun wire_item/1)};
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
wire_tools(Params) ->
    case maps:find(tools, Params) of
        {ok, ToolEntries} when is_list(ToolEntries) ->
            Params#{tools := [wire_tool(Tool) || Tool <- ToolEntries]};
        _ ->
            Params
    end.

%% Remove local parser metadata from a tool definition.
-spec wire_tool(#{term() => term()}) -> map().
wire_tool(Tool) when is_map(Tool) ->
    case maps:find(parse, Tool) of
        {ok, Parser} -> true = is_function(Parser, 1);
        error -> ok
    end,
    Fields = maps:remove(parse, Tool),
    case Fields of
        #{<<"type">> := <<"namespace">>, <<"tools">> := ToolEntries} ->
            Fields#{<<"tools">> := [wire_tool(Item) || Item <- ToolEntries]};
        _ ->
            Fields
    end;
wire_tool(_) ->
    throw(invalid_argument).

%% Apply the configured output and argument parsers to a response.
-spec parse(openai_response:response(), context()) ->
    {ok, openai_response:response()} | {error, openai:error()}.
parse(Response, Context) ->
    try
        %% Read unprojected JSON, not model-coerced data. Retain original R unchanged.
        Data = openai_response:source_data(Response),
        true = is_map(Data),
        Values =
            case maps:get(kind, Context) of
                chat -> chat_values(Data, Context);
                responses -> response_values(Data, Context)
            end,
        openai_response:with_parsed(Response, Values)
    catch
        throw:Finish when
            Finish =:= length_finish_reason; Finish =:= content_filter_finish_reason
        ->
            {error, Error} = failure(Finish),
            {error, Error#{completion => Response}};
        throw:Key when
            Key =:= validator_failed;
            Key =:= invalid_response
        ->
            failure(Key);
        _:_ ->
            failure(invalid_response)
    end.

%% Attach parsed values to chat choices and their tool calls.
-spec chat_values(map(), context()) -> [parsed_field()].
chat_values(#{<<"choices">> := Choices}, Context) when is_list(Choices) ->
    lists:append(
        indexed(
            fun(Choice, ChoiceIndex) ->
                case maps:get(<<"finish_reason">>, Choice, null) of
                    <<"length">> -> throw(length_finish_reason);
                    <<"content_filter">> -> throw(content_filter_finish_reason);
                    _ -> ok
                end,
                Message = maps:get(<<"message">>, Choice),
                Path = [<<"choices">>, ChoiceIndex, <<"message">>],
                Content = maps:get(<<"content">>, Message, null),
                Parsed =
                    case
                        truthy(Content) andalso not truthy(maps:get(<<"refusal">>, Message, null))
                    of
                        true -> validate(maps:get(parser, Context), Content);
                        false -> null
                    end,
                [{Path ++ [<<"content">>], Parsed}] ++
                    lists:append(
                        indexed(
                            fun(Tool, ToolIndex) ->
                                case Tool of
                                    #{<<"type">> := <<"function">>, <<"function">> := Function} ->
                                        [
                                            {
                                                Path ++
                                                    [
                                                        <<"tool_calls">>,
                                                        ToolIndex,
                                                        <<"function">>,
                                                        <<"arguments">>
                                                    ],
                                                tool(Function, null, Context)
                                            }
                                        ];
                                    _ ->
                                        []
                                end
                            end,
                            optional(maps:get(<<"tool_calls">>, Message, null), [])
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
response_values(#{<<"output">> := Output}, Context) when is_list(Output) ->
    lists:append(
        indexed(
            fun(Item, OutputIndex) ->
                Path = [<<"output">>, OutputIndex],
                case Item of
                    #{<<"type">> := <<"message">>, <<"content">> := Parts} ->
                        lists:append(
                            indexed(
                                fun
                                    (
                                        #{<<"type">> := <<"output_text">>, <<"text">> := Text},
                                        PartIndex
                                    ) ->
                                        Value =
                                            case maps:get(<<"phase">>, Item, null) of
                                                Phase when
                                                    Phase =:= null; Phase =:= <<"final_answer">>
                                                ->
                                                    validate(maps:get(parser, Context), Text);
                                                _ ->
                                                    null
                                            end,
                                        [{Path ++ [<<"content">>, PartIndex, <<"text">>], Value}];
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
                                tool(Item, maps:get(<<"namespace">>, Item, null), Context)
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
tool(Function, Namespace, Context) ->
    Name = maps:get(<<"name">>, Function),
    Tools = maps:get(tools, Context),
    Tool =
        case maps:get(kind, Context) of
            chat ->
                first([
                    Candidate
                 || Candidate <- Tools,
                    maps:get(<<"name">>, maps:get(<<"function">>, Candidate, #{}), undefined) =:=
                        Name
                ]);
            responses ->
                find_tool(Tools, Name, Namespace)
        end,
    case Tool of
        undefined ->
            null;
        #{parse := Parser} ->
            validate(Parser, maps:get(<<"arguments">>, Function));
        _ ->
            Def = maps:get(<<"function">>, Tool, Tool),
            case truthy(maps:get(<<"strict">>, Def, false)) of
                true ->
                    case openai_partial_json:decode(maps:get(<<"arguments">>, Function)) of
                        {ok, Value} -> Value;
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
        Tool
     || Tool <- Tools,
        maps:get(<<"type">>, Tool, undefined) =:= <<"namespace">>,
        maps:get(<<"name">>, Tool, undefined) =:= Namespace
    ],
    case Nested of
        [Tool | _] when Namespace =/= null ->
            first([
                Candidate
             || Candidate <- maps:get(<<"tools">>, Tool),
                maps:get(<<"type">>, Candidate, undefined) =:= <<"function">>,
                maps:get(<<"name">>, Candidate, undefined) =:= Name
            ]);
        _ when Namespace =:= null; Namespace =:= Name ->
            first([
                Tool
             || Tool <- Tools,
                maps:get(<<"type">>, Tool, undefined) =:= <<"function">>,
                maps:get(<<"name">>, Tool, undefined) =:= Name
            ]);
        _ ->
            undefined
    end.

%% Select the first available value from the supplied candidates.
-spec first([map()]) -> undefined | map().
first([Tool | _]) ->
    Tool;
first([]) ->
    undefined.

%% Associate parsed values with their original positions.
-spec indexed(fun((term(), non_neg_integer()) -> [parsed_field()]), [term()]) -> [[parsed_field()]].
indexed(Callback, List) ->
    [Callback(Value, Index) || {Value, Index} <- lists:zip(List, lists:seq(0, length(List) - 1))].

%% Validate a parsed value against its declared representation.
-spec validate(undefined | validator(), binary()) -> openai_partial_json:value().
validate(undefined, _) ->
    null;
validate(Parser, Bytes) when is_binary(Bytes) ->
    try
        Value =
            case Parser(Bytes) of
                {ok, Parsed} -> Parsed;
                _ -> throw(validator_failed)
            end,
        true = json_value(Value),
        Value
    catch
        _:_ -> throw(validator_failed)
    end;
validate(_, _) ->
    throw(invalid_response).

%% Check the supported JSON value shapes.
-spec json_value(term()) -> boolean().
json_value(Value) when is_binary(Value) ->
    utf8(Value);
json_value(Value) when
    is_integer(Value);
    is_float(Value);
    Value =:= null;
    Value =:= true;
    Value =:= false;
    Value =:= json_nan;
    Value =:= json_positive_infinity;
    Value =:= json_negative_infinity
->
    true;
json_value(Value) when is_list(Value) ->
    lists:all(fun json_value/1, Value);
json_value(Value) when is_map(Value) ->
    lists:all(
        fun({Key, Item}) ->
            is_binary(Key) andalso utf8(Key) andalso json_value(Item)
        end,
        maps:to_list(Value)
    );
json_value(_) ->
    false.

%% Require valid UTF-8 for a JSON string.
-spec utf8(unicode:chardata()) -> boolean().
utf8(Bytes) ->
    is_binary(unicode:characters_to_binary(Bytes, utf8, utf8)).

%% Reject values that cannot be represented in the JSON payload.
-doc false.
-spec validate_json_value(term()) -> boolean().
validate_json_value(Value) ->
    json_value(Value).

%% Interpret optional parsing flags using the supported truth values.
-spec truthy(openai_partial_json:value() | undefined) -> boolean().
truthy(Value) when
    Value =:= null;
    Value =:= false;
    Value =:= undefined;
    Value =:= <<>>;
    Value =:= [];
    Value =:= #{}
->
    false;
truthy(Value) when is_number(Value), Value == 0 ->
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
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Structured parsing failed">>}}.
