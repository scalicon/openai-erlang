%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_request).

-moduledoc "Pure internal request serialization; no processes or network operations.".

-export([
    resource_params/2,
    typed_json/2,
    prepare_media_request/3,
    resource_options/3,
    without_raw_header/1,
    resource_call/4,
    validate_resource_ids/1,
    prepare/1,
    validate_origin/2,
    foreign/2,
    destination/2,
    redirect/3,
    build/2,
    build_unsigned/2,
    escape_path_segment/1,
    merge_headers/1,
    validate_headers/1,
    validate_query/1,
    merge_query/2,
    encode_query/1,
    float_string/1
]).

-export_type([
    request/0,
    prepared/0,
    headers/0,
    query/0,
    query_defaults/0,
    json_value/0,
    wire/0,
    security/0,
    resource_options/0,
    resource_endpoint/0,
    named_value/0,
    media_endpoint/0,
    media_params/0
]).

-doc "Per-request headers, query overrides, response mode and transport settings.".
-type resource_options() :: #{
    stream_limits => openai_sse:limits(),
    response_mode => openai_response:mode() | page | {raw, page} | {body, page},
    extra_headers => headers() | null | undefined,
    extra_query => query() | null | undefined,
    extra_body => map() | null | undefined,
    timeout => openai_timeout:request_timeout() | undefined,
    total_timeout_ms => non_neg_integer() | null | undefined,
    max_retries => non_neg_integer() | undefined,
    follow_redirects => boolean(),
    body_limits => openai_body:limits()
}.

%% Finite resource facades supply this descriptor; it is never a user option.
%% Parent identifiers are escaped exactly once. JSON TypedDict omission uses
%% static schema positions; arbitrary JSON dictionaries remain untouched.
-doc "Resource argument before field naming and omission rules are applied.".
-type named_value() ::
    json_value()
    | omit
    | undefined
    | [named_value()]
    | #{atom() | binary() => named_value()}.
-doc "HTTP route, field selection and response mode for a resource operation.".
-type resource_endpoint() :: #{
    method := get | post | delete,
    path := [binary() | #{id := binary()}],
    keys := [atom()],
    required := [atom()],
    schema := openai_resource_schema:shape(),
    mode := openai_response:resource_mode() | none | media_bytes,
    page_kind := none | single | cursor | conversation_cursor | next_cursor | token,
    security => security(),
    required_param_sets => [[atom()]],
    beta := boolean() | binary(),
    stream => false | always | optional,
    event_mode => openai_response:resource_mode(),
    header_keys => [{atom(), binary()}],
    query_keys => [atom()],
    encoding => json | {multipart, [atom()]} | sdp,
    accept => binary()
}.

%% Invoke a resource operation with separated parameters and transport options.
-doc false.
-spec resource_call(
    openai:client(),
    resource_endpoint(),
    #{atom() | binary() => named_value()},
    resource_options()
) ->
    openai:result() | openai_page:result().
resource_call(
    Client,
    #{
        method := Method,
        path := Pieces,
        keys := Keys,
        required := Required,
        schema := Schema,
        mode := ItemMode,
        page_kind := PageKind,
        beta := Beta
    } = Endpoint,
    Params,
    Options
) ->
    Prepared =
        try
            true = openai_body:valid_limits(maps:get(body_limits, Options, #{})),
            {ok, Named} = resource_params(Params, Keys),
            true = required_group(Named, maps:get(required_param_sets, Endpoint, [Required])),
            Path = iolist_to_binary([resource_segment(Piece) || Piece <- Pieces]),
            Encoding = maps:get(encoding, Endpoint, json),
            FileKeys =
                case Encoding of
                    {multipart, Multipart} -> Multipart;
                    _ -> []
                end,
            HeaderKeys = maps:get(header_keys, Endpoint, []),
            Data = maps:without(
                [atom_to_binary(Key) || {Key, _} <- HeaderKeys],
                typed_resource_json(
                    maps:without([atom_to_binary(FieldTag) || FieldTag <- FileKeys], Named), Schema
                )
            ),
            QueryKeys =
                case Method of
                    get ->
                        maps:keys(Data);
                    _ ->
                        [atom_to_binary(FieldTag) || FieldTag <- maps:get(query_keys, Endpoint, [])]
                end,
            Mode =
                case PageKind of
                    none when ItemMode =:= media_bytes -> binary;
                    none -> ItemMode;
                    _ -> page
                end,
            Input =
                case Method of
                    get -> #{};
                    _ -> Data
                end,
            BodyData = maps:without(
                QueryKeys ++ [atom_to_binary(FieldTag) || {FieldTag, _} <- HeaderKeys], Input
            ),
            BaseOptions =
                case maps:get(stream, Endpoint, false) of
                    false -> Options;
                    _ -> maps:remove(stream_limits, Options)
                end,
            {ok, InitialOptions} = resource_options(BodyData, BaseOptions, Mode),
            Headers =
                case Beta of
                    true ->
                        [
                            {<<"OpenAI-Beta">>, <<"assistants=v2">>}
                            | resource_accept(Endpoint, maps:get(headers, InitialOptions))
                        ];
                    BetaValue when is_binary(BetaValue) ->
                        [
                            {<<"OpenAI-Beta">>, BetaValue}
                            | resource_accept(Endpoint, maps:get(headers, InitialOptions))
                        ];
                    false ->
                        resource_accept(Endpoint, maps:get(headers, InitialOptions))
                end,
            NamedHeaders = lists:filtermap(
                fun({Key, Header}) ->
                    case maps:get(atom_to_binary(Key), Named, undefined) of
                        undefined ->
                            false;
                        omit ->
                            false;
                        Values when is_list(Values) ->
                            {true, {Header, iolist_to_binary(lists:join(<<",">>, Values))}};
                        Value ->
                            {true, {Header, Value}}
                    end
                end,
                HeaderKeys
            ),
            {ok, Query} =
                case {Method, QueryKeys} of
                    {get, _} ->
                        merge_query(maps:with(QueryKeys, Data), maps:get(query, InitialOptions));
                    {_, []} ->
                        {ok, maps:get(query, InitialOptions)};
                    _ ->
                        merge_query(maps:with(QueryKeys, Data), maps:get(query, InitialOptions))
                end,
            Wire0 = #{
                method => Method, path => Path, headers => NamedHeaders ++ Headers, query => Query
            },
            BodyKeys =
                (Keys -- [Key || {Key, _} <- HeaderKeys]) --
                    maps:get(query_keys, Endpoint, []),
            HasBody = Method =/= get andalso BodyKeys =/= [],
            Wire = resource_payload(
                #{
                    encoding => Encoding,
                    named => Named,
                    data => maps:get(json, InitialOptions),
                    has_body => HasBody,
                    extra => maps:get(extra_body, Options, undefined)
                },
                Wire0
            ),
            Selected =
                case maps:get(response_mode, InitialOptions) of
                    binary when ItemMode =:= media_bytes -> media_bytes;
                    {FieldTag, binary} when ItemMode =:= media_bytes -> {FieldTag, media_bytes};
                    ResponseMode -> ResponseMode
                end,
            EndpointStream =
                case maps:get(stream, Endpoint, false) of
                    always -> true;
                    optional -> resource_stream_flag(maps:get(<<"stream">>, Named, false));
                    false -> false
                end,
            EventMode = maps:get(event_mode, Endpoint, ItemMode),
            EffectiveSelected =
                case {EndpointStream, Selected} of
                    {true, {Kind, _}} -> {Kind, EventMode};
                    {true, _} -> EventMode;
                    {false, _} -> Selected
                end,
            EffectiveStream =
                case EndpointStream of
                    true -> (maps:with([stream_limits], Options))#{stream => true};
                    false -> #{}
                end,
            {ok, Wire, (maps:merge(
                maps:without([headers, query, json], InitialOptions), EffectiveStream
            ))#{
                response_mode => EffectiveSelected,
                security => maps:get(security, Endpoint, #{bearer_auth => true})
            }}
        catch
            _:_ -> invalid()
        end,
    %% Never catch exceptions around a live request and turn them into validation
    %% errors; input checks and network execution have separate boundaries.
    case Prepared of
        {ok, Request, HTTPOptions} when PageKind =:= none ->
            openai:request_media(Client, Request, HTTPOptions);
        {ok, #{path := PagePath} = Request, HTTPOptions} ->
            openai_page:request(Client, PagePath, (maps:merge(
                HTTPOptions,
                maps:without([path], Request)
            ))#{
                page_kind => PageKind, item_mode => ItemMode
            });
        Error ->
            Error
    end.

%% Select streaming from the resource parameters.
-spec resource_stream_flag(boolean() | null | omit | undefined) -> boolean().
resource_stream_flag(true) ->
    true;
resource_stream_flag(Value) when
    Value =:= false; Value =:= null; Value =:= omit; Value =:= undefined
->
    false;
resource_stream_flag(_) ->
    error(invalid_stream).

%% OR between required groups, AND within each group. Null is supplied;
%% omission/undefined is absent. This is presence validation, not server policy.
-spec required_group(#{binary() => media_value()}, [[atom()]]) -> boolean().
required_group(Named, Groups) ->
    lists:any(
        fun(Group) ->
            lists:all(
                fun(Key) ->
                    Value = maps:get(atom_to_binary(Key), Named, undefined),
                    Value =/= undefined andalso Value =/= omit
                end,
                Group
            )
        end,
        Groups
    ).

%% Endpoint defaults remain before caller headers, including omission markers.
-spec resource_accept(resource_endpoint(), headers()) -> headers().
resource_accept(#{accept := Accept}, Headers) ->
    [{<<"Accept">>, Accept} | Headers];
resource_accept(_, Headers) ->
    Headers.

-type resource_payload() :: #{
    encoding := json | {multipart, [atom()]} | sdp,
    named := map(),
    data := map(),
    has_body := boolean(),
    extra := map() | null | undefined
}.

%% JSON fields and file sources have separate ownership; preparing never opens I/O.
-spec resource_payload(resource_payload(), map()) -> map().
resource_payload(#{encoding := json, has_body := false, extra := Extra}, Wire) when
    Extra =:= undefined; Extra =:= null
->
    Wire;
resource_payload(#{encoding := json, data := Data}, Wire) ->
    Wire#{json => Data};
resource_payload(
    #{encoding := {multipart, Keys}, named := Named, data := Data, has_body := HasBody},
    #{headers := Headers} = Wire
) ->
    Files = lists:flatmap(
        fun(Key) ->
            resource_file(Key, maps:get(atom_to_binary(Key), Named, omit))
        end,
        Keys
    ),
    case Files of
        [] ->
            case {HasBody, map_size(Data)} of
                {false, 0} -> Wire;
                _ -> Wire#{json => Data}
            end;
        _ ->
            Wire#{
                json => Data,
                files => Files,
                headers => [{<<"Content-Type">>, <<"multipart/form-data">>} | Headers]
            }
    end;
resource_payload(#{encoding := sdp, data := Data}, #{headers := Headers} = Wire) ->
    {ok, Encoded} = openai_upload:encode_fields(Data, null, #{
        encodings => [
            {<<"sdp">>, <<"application/sdp">>, text}, {<<"session">>, <<"application/json">>, json}
        ],
        raw_field => <<"sdp">>,
        files => []
    }),
    WithoutType = [
        {Key, Value}
     || {Key, Value} <- Headers, string:lowercase(Key) =/= <<"content-type">>
    ],
    maps:merge(Wire, Encoded#{headers => WithoutType ++ maps:get(headers, Encoded)}).

%% Prepare a resource file value for multipart encoding.
-spec resource_file(atom(), openai_upload:part() | [openai_upload:part()] | omit | undefined) ->
    [{binary(), openai_upload:part()}].
resource_file(_, Value) when Value =:= omit; Value =:= undefined ->
    [];
resource_file(files, Files) when is_list(Files) ->
    [{<<"files[]">>, File} || File <- Files];
resource_file(Key, File) ->
    [{atom_to_binary(Key), File}].

%% Escape one identifier without letting it introduce another path segment.
-spec resource_segment(binary() | #{id := binary(), term() => term()}) -> binary().
resource_segment(#{id := ID}) when is_binary(ID), byte_size(ID) > 0 ->
    {ok, Escaped} = escape_path_segment(ID),
    Escaped;
resource_segment(Segment) when is_binary(Segment) ->
    Segment.

%% Internal early gate for helpers that create Files before their parent request.
%% Reuse exactly the same segment validation/escaping as resource_call/4.
-doc false.
-spec validate_resource_ids([binary()]) -> ok | failure().
validate_resource_ids(IDs) ->
    try
        lists:foreach(
            fun(ID) ->
                _ = resource_segment(#{id => ID}),
                ok
            end,
            IDs
        ),
        ok
    catch
        _:_ -> invalid()
    end.

%% Encode JSON according to the declared request type.
-doc false.
-spec typed_json(named_value(), openai_resource_schema:shape()) -> {ok, json_value()} | failure().
typed_json(Value, Shape) ->
    try
        JSON = typed_resource_json(Value, Shape),
        true = openai_parsing:validate_json_value(JSON),
        {ok, JSON}
    catch
        _:_ -> invalid()
    end.

%% Apply resource field rules before encoding the JSON request.
-spec typed_resource_json(named_value(), raw | binary() | tuple()) -> json_value().
typed_resource_json(Value, raw) ->
    Value;
typed_resource_json(Values, {list, Shape}) when is_list(Values) ->
    [typed_resource_json(Value, Shape) || Value <- Values];
typed_resource_json(Value, {union, Shapes}) ->
    lists:foldl(
        fun(Shape, Element) ->
            typed_resource_json(Element, Shape)
        end,
        Value,
        Shapes
    );
typed_resource_json(Value, Schema) when is_map(Value), is_binary(Schema) ->
    Fields = openai_resource_schema:fields(Schema),
    maps:fold(
        fun(Key, FieldValue, Acc) ->
            FieldKey =
                case Key of
                    AtomKey when is_atom(AtomKey) -> atom_to_binary(AtomKey);
                    BinaryKey when is_binary(BinaryKey) -> BinaryKey
                end,
            false = maps:is_key(FieldKey, Acc),
            case FieldValue of
                Absent when Absent =:= omit; Absent =:= undefined -> Acc;
                _ ->
                    Acc#{
                        FieldKey => typed_resource_json(FieldValue, maps:get(FieldKey, Fields, raw))
                    }
            end
        end,
        #{},
        Value
    );
typed_resource_json(Value, _) ->
    Value.

%% Required endpoint fields fully describe one media resource request. resource_id
%% is absent/undefined for collection endpoints; no policy is inferred from a URL.
-doc "Request and response rules for a media operation.".
-type media_endpoint() :: #{
    method := method(),
    path := binary() | {binary(), binary()},
    resource_id => binary() | undefined,
    allowed_params := [atom()],
    required_param_sets := [[atom()]],
    response_kind := openai_response:resource_mode() | image_edit,
    file_fields := [atom()],
    encoding := json | multipart | multipart_if_files,
    body_policy := always | extras_only
}.
-type media_value() ::
    json_value()
    | openai_upload:part()
    | [media_value()]
    | #{atom() | binary() => media_value()}
    | omit
    | undefined.
-doc "Request fields for the media operation, separate from transport settings.".
-type media_params() :: #{atom() | binary() => media_value()}.

%% All layers are required, even if empty. They are intentionally merged only
%% inside build_wire; map grouping must not alter header/query precedence.
-type builder_config() :: #{
    base_url := binary(),
    api_key := binary() | null,
    client_headers := headers(),
    default_query := query_defaults(),
    sdk_headers := headers()
}.
%% No api_key field exists in the unsigned auth-only path.
-type unsigned_builder_config() :: #{
    base_url := binary(),
    client_headers := headers(),
    default_query := query_defaults(),
    sdk_headers := headers()
}.

-doc "Authentication schemes the endpoint accepts.".
-type security() :: #{bearer_auth => boolean(), admin_api_key_auth => boolean()}.

-type method() :: get | head | post | put | patch | delete | options.
-doc "Ordered header overrides. Undefined inherits a value and omit removes it.".
-type headers() :: [{binary(), binary() | omit | undefined}].
-type wire_headers() :: [{binary(), binary()}].
-type query_value() ::
    binary()
    | integer()
    | float()
    | boolean()
    | null
    | [query_value()]
    | #{binary() => query_value()}.
-doc "Query parameters before encoding, including explicit omission markers.".
-type query() ::
    [{binary(), query_value() | omit | undefined}]
    | #{binary() => query_value() | omit | undefined}.
-doc "Client query values inherited by individual requests.".
-type query_defaults() :: #{binary() => query_value() | omit | undefined}.
-doc "JSON-compatible value with binary object keys and explicit null.".
-type json_value() ::
    binary()
    | integer()
    | float()
    | boolean()
    | null
    | [json_value()]
    | #{binary() => json_value()}.
-doc "HTTP request before URL, header and body preparation.".
-type request() :: #{
    ref := reference(),
    security => security(),
    method := method(),
    path := binary(),
    query => query(),
    headers => headers(),
    body => openai_upload:source(),
    files => [{binary(), openai_upload:part()}],
    json => json_value() | omit | undefined
}.
-doc "Validated request retained across eligible transport attempts.".
-type prepared() :: #{
    internal_unsigned => boolean(),
    url_query => binary(),
    origin => {binary(), binary(), inet:port_number()},
    ref := reference(),
    method := binary(),
    path := binary(),
    query := query(),
    security := security(),
    header_layers := [headers()],
    raw_body => boolean(),
    multipart_data => json_value() | omit | undefined,
    body := openai_upload:body()
}.
-doc "Effective URL, headers and payload for a single HTTP attempt.".
-type wire() :: #{
    url := binary(),
    method := binary(),
    target := binary(),
    headers := wire_headers(),
    body := openai_upload:body()
}.
-type failure() :: {error, openai:error()}.

-doc """
Validate request inputs before admission; encode query after logical merging.
Query pairs preserve order
and repetitions; maps use sorted binary keys, unlike Python insertion order.
HTTP query maps and arrays use brackets; explicit ordered pairs may repeat keys.
Null query values vanish after logical defaults/request merging.
Only top-level query/header merge positions and the whole JSON-body position
accept SDK sentinels. Arbitrary JSON dictionaries/arrays are never pruned.
GET ignores raw and JSON bodies and removes Content-Type. Other methods start
with application/json Content-Type, subject to Client/request override or omission.
The assembled path preserves existing percent escapes; use escape_path_segment/1
for a raw identifier first. A foreign HTTPS origin requires explicit per-request
Authorization omission. Embedded query follows the reference Mapping merge;
userinfo and fragments remain unsupported.
""".
-spec prepare(request()) -> {ok, prepared()} | failure().
prepare(#{ref := Ref, method := Method, path := Path} = Request) ->
    safely(fun() ->
        check(is_reference(Ref)),
        check(lists:member(Method, [get, head, post, put, patch, delete, options])),
        check(
            lists:all(
                fun(Key) ->
                    lists:member(Key, [
                        ref, method, path, query, headers, body, json, security, files
                    ])
                end,
                maps:keys(Request)
            )
        ),
        Security = maps:get(security, Request, #{bearer_auth => true, admin_api_key_auth => true}),
        check(is_map(Security)),
        check(
            lists:all(
                fun({Key, Value}) ->
                    (Key =:= bearer_auth orelse Key =:= admin_api_key_auth) andalso
                        is_boolean(Value)
                end,
                maps:to_list(Security)
            )
        ),
        check(binary:match(Path, <<"#">>) =:= nomatch),
        [PathOnly | RawQuery] = binary:split(Path, <<"?">>),
        {Encoded, Origin} = request_location(PathOnly),
        URLQuery =
            case RawQuery of
                [] ->
                    <<>>;
                [QueryString] ->
                    check(utf8(QueryString) andalso percent_escapes(QueryString)),
                    check(
                        binary:match(QueryString, [<<0>>, <<"\r">>, <<"\n">>, <<"\\">>]) =:= nomatch
                    ),
                    uri_string:quote(QueryString, ":/?[]@!$&'()*+,;=-._~%")
            end,
        Query = maps:get(query, Request, []),
        check(validate_query(Query) =:= ok),
        {Body, _} = body(Request, Method),
        Custom = maps:get(headers, Request, []),
        check(validate_headers(Custom) =:= ok),
        Defaults = [
            {<<"Accept-Encoding">>, <<"gzip, deflate">>},
            {<<"Accept">>, <<"application/json">>},
            {<<"Content-Type">>, <<"application/json">>}
        ],
        Final =
            case Method of
                get -> [{<<"content-type">>, omit}];
                _ -> []
            end,
        Prepared = #{
            security => Security,
            url_query => URLQuery,
            ref => Ref,
            method => iolist_to_binary(string:uppercase(atom_to_binary(Method))),
            path => Encoded,
            query => Query,
            header_layers => [Defaults, Custom, Final],
            raw_body => Method =/= get andalso maps:is_key(body, Request),
            multipart_data => maps:get(json, Request, undefined),
            body => Body
        },
        case Origin of
            undefined -> Prepared;
            _ -> Prepared#{origin => Origin}
        end
    end);
prepare(_) ->
    invalid().

-doc "Pure builder with explicit SDK metadata defaults, separate from account/custom Client headers.".
-spec build(builder_config(), prepared()) ->
    wire() | failure().
build(
    #{
        base_url := Base,
        api_key := Key,
        client_headers := ClientHeaders,
        default_query := ClientQuery,
        sdk_headers := SDKHeaders
    },
    Prepared
) ->
    %% The driver checks before credentials; this also protects direct builder use.
    case validate_origin(Base, Prepared) of
        ok ->
            try
                build_wire(
                    #{
                        base_url => Base,
                        api_key => Key,
                        client_headers => ClientHeaders,
                        default_query => ClientQuery,
                        sdk_headers => SDKHeaders
                    },
                    Prepared
                )
            catch
                throw:invalid_argument -> invalid()
            end;
        Error ->
            Error
    end.

%% Internal auth preparation only: provider/exchange code owns final auth.
%% This is not an anonymous request option accepted by prepare/1.
-doc "Prepare request components before provider signing.".
-spec build_unsigned(unsigned_builder_config(), prepared()) ->
    wire() | failure().
build_unsigned(
    #{
        base_url := Base,
        client_headers := ClientHeaders,
        default_query := ClientQuery,
        sdk_headers := SDKHeaders
    },
    Prepared
) ->
    build(
        #{
            base_url => Base,
            api_key => null,
            client_headers => ClientHeaders,
            default_query => ClientQuery,
            sdk_headers => SDKHeaders
        },
        Prepared#{internal_unsigned => true}
    ).

%% Assemble the final URL, headers and encoded request body.
-spec build_wire(builder_config(), prepared()) ->
    wire() | failure().
build_wire(
    #{
        base_url := Base,
        api_key := Key,
        client_headers := ClientHeaders,
        default_query := ClientQuery,
        sdk_headers := SDKHeaders
    },
    #{
        method := Method,
        path := Path,
        query := RequestQuery,
        body := Body,
        header_layers := [Defaults, Custom, Final]
    } = Prepared
) ->
    EffectiveHeaders =
        case foreign(Base, Prepared) of
            true -> [];
            false -> ClientHeaders
        end,
    Auth =
        case Key of
            null -> [];
            %% Preserve the empty credential's field value without trailing HTTP whitespace.
            <<>> -> [{<<"authorization">>, <<"Bearer">>}];
            _ -> [{<<"authorization">>, <<"Bearer ", Key/binary>>}]
        end,
    MergedHeaders = headers([
        Auth,
        openai_headers:merge_defaults(Defaults ++ SDKHeaders, EffectiveHeaders),
        Custom,
        Final
    ]),
    case
        {
            maps:get(internal_unsigned, Prepared, false),
            maps:get(raw_body, Prepared, false),
            lists:keyfind(<<"content-type">>, 1, MergedHeaders)
        }
    of
        {false, true, {_, <<"multipart/form-data", _/binary>>}} -> throw(invalid_argument);
        _ -> ok
    end,
    %% HTTPX supplies its own Accept default after an SDK POST/DELETE omission.
    Headers =
        case
            (Method =:= <<"DELETE">> orelse Method =:= <<"POST">>) andalso
                not lists:keymember(<<"accept">>, 1, MergedHeaders)
        of
            true -> MergedHeaders ++ [{<<"accept">>, <<"*/*">>}];
            false -> MergedHeaders
        end,
    Query = combined_query(maps:get(url_query, Prepared, <<>>), ClientQuery, RequestQuery),
    %% The base URL was checked by Client; prepare/1 encoded the request path.
    %% Joining these URI paths must not re-encode either one's percent escapes.
    Joined =
        case maps:is_key(origin, Prepared) of
            true ->
                Path;
            false ->
                BasePath = maps:get(path, uri_string:parse(Base), <<>>),
                Prefix =
                    case BasePath of
                        <<>> ->
                            <<"/">>;
                        _ ->
                            case binary:last(BasePath) of
                                $/ -> BasePath;
                                _ -> <<BasePath/binary, "/">>
                            end
                    end,
                <<Prefix/binary, (string:trim(Path, leading, "/"))/binary>>
        end,
    Target =
        case Query of
            <<>> -> Joined;
            _ -> <<Joined/binary, "?", Query/binary>>
        end,
    %% Python permits missing authentication only when explicitly omitted per request.
    RequestOmit = lists:any(
        fun({Name, Value}) ->
            string:lowercase(Name) =:= <<"authorization">> andalso Value =:= omit
        end,
        Custom
    ),
    case
        lists:keymember(<<"authorization">>, 1, Headers) orelse RequestOmit orelse
            maps:get(internal_unsigned, Prepared, false)
    of
        true ->
            #{
                url => <<(destination(Base, Prepared))/binary, Target/binary>>,
                method => Method,
                target => Target,
                headers => Headers,
                body => Body
            };
        false ->
            {error, #{
                kind => missing_credentials,
                message => <<"Could not resolve HTTP authentication">>
            }}
    end.

-doc "Quote one raw path segment, including literal percent signs and embedded slashes.".
-spec escape_path_segment(binary()) -> {ok, binary()} | failure().
escape_path_segment(Value) ->
    safely(fun() ->
        check(utf8(Value)),
        Encoded = uri_string:quote(Value, ":@!$&'()*+,;=-._~"),
        no_dot_segments(Encoded),
        Encoded
    end).

-doc "Merge ordered header layers case-insensitively; later values win, omit removes, undefined inherits.".
-spec merge_headers([headers()]) -> {ok, wire_headers()} | failure().
merge_headers(Layers) ->
    safely(fun() ->
        headers(Layers)
    end).

-doc "Validate header pairs without consuming omission markers; framing headers remain reserved.".
-spec validate_headers(headers()) -> ok | failure().
validate_headers(Value) ->
    case
        safely(fun() ->
            check(is_list(Value)),
            lists:foreach(
                fun({Key, _}) ->
                    check(is_binary(Key)),
                    check(
                        not lists:member(string:lowercase(Key), [
                            <<"host">>,
                            <<"content-length">>,
                            <<"transfer-encoding">>,
                            <<"connection">>
                        ])
                    )
                end,
                Value
            ),
            headers([Value])
        end)
    of
        {ok, _} -> ok;
        Error -> Error
    end.

%% Normalize and validate caller-supplied HTTP header entries.
-spec headers([headers()]) -> wire_headers().
headers(Layers) ->
    Merged = lists:foldl(
        fun(Layer, Acc) ->
            lists:foldl(
                fun({Key, Value}, Map) ->
                    check(is_binary(Key) andalso byte_size(Key) > 0),
                    check(lists:all(fun token/1, binary_to_list(Key))),
                    Name = string:lowercase(Key),
                    case Value of
                        omit ->
                            maps:remove(Name, Map);
                        undefined ->
                            Map;
                        _ ->
                            check(is_binary(Value)),
                            check(binary:match(Value, [<<0>>, <<"\r">>, <<"\n">>]) =:= nomatch),
                            Map#{Name => Value}
                    end
                end,
                Acc,
                Layer
            )
        end,
        #{},
        Layers
    ),
    lists:sort(maps:to_list(Merged)).

-doc "Check absolute origin against effective Client configuration before credentials or checkout.".
-spec validate_origin(binary(), prepared()) -> ok | failure().
validate_origin(Base, #{origin := Expected} = Prepared) ->
    try url_origin(uri_string:parse(Base)) of
        Expected ->
            ok;
        {<<"http">>, _, _} ->
            invalid();
        _ when element(1, Expected) =:= <<"http">> ->
            invalid();
        _ ->
            case request_omit(Prepared) of
                true -> ok;
                false -> invalid()
            end
    catch
        error:_ -> invalid()
    end;
validate_origin(_, _) ->
    ok.

%% Recognize a value that suppresses an inherited request option.
-spec request_omit(prepared()) -> boolean().
request_omit(#{header_layers := [_, Custom, _]}) ->
    lists:any(
        fun({Key, Value}) ->
            string:lowercase(Key) =:= <<"authorization">> andalso Value =:= omit
        end,
        Custom
    ) andalso not lists:keymember(<<"authorization">>, 1, headers([Custom])).

-doc "Compare the target origin with the client's configured origin.".
-spec foreign(binary(), prepared()) -> boolean().
foreign(Base, #{origin := Origin}) ->
    url_origin(uri_string:parse(Base)) =/= Origin;
foreign(_, _) ->
    false.

-doc "Trusted destination authority; the absolute path never inherits the base path.".
-spec destination(binary(), prepared()) -> binary().
destination(Base, Prepared) ->
    {Scheme, Host, Port} = maps:get(origin, Prepared, url_origin(uri_string:parse(Base))),
    uri_string:recompose(#{scheme => Scheme, host => Host, port => Port, path => <<>>}).

%% Combine URL parameters, client defaults and explicit query overrides.
-spec combined_query(binary(), query_defaults(), query()) -> binary().
combined_query(Raw, Defaults, Request) ->
    Effective = [
        {Key, Value}
     || {Key, Value} <- merged_query(Defaults, Request),
        Value =/= omit,
        Value =/= undefined
    ],
    case {Raw, Effective} of
        {_, []} ->
            Raw;
        {<<>>, _} ->
            query(Effective);
        _ ->
            {URLPairs, _} = lists:foldl(
                fun({Key, Value}, {Acc, Seen}) ->
                    case maps:is_key(Key, Seen) of
                        true ->
                            {Acc, Seen};
                        false ->
                            {
                                Acc ++
                                    [
                                        {Key,
                                            case Value of
                                                true -> <<>>;
                                                _ -> Value
                                            end}
                                    ],
                                Seen#{Key => true}
                            }
                    end
                end,
                {[], #{}},
                uri_string:dissect_query(Raw)
            ),
            Keys = [Key || {Key, _} <- Effective],
            query(
                [{Key, Value} || {Key, Value} <- URLPairs, not lists:member(Key, Keys)] ++ Effective
            )
    end.

-doc "Build one redirect hop from the previous wire request, never reapplying Client auth/query.".
-spec redirect(wire(), 301 | 302 | 303 | 307 | 308, binary()) -> wire() | failure().
redirect(#{url := URL, method := Method, headers := Headers, body := Body}, Status, Location) ->
    Result = safely(fun() ->
        true = utf8(Location),
        Absolute = uri_string:resolve(uri_string:quote(Location, ":/?#[]@!$&'()*+,;=-._~%"), URL),
        NewMethod =
            case {Status, Method} of
                {301, <<"POST">>} ->
                    <<"GET">>;
                {302, RedirectMethod} when
                    RedirectMethod =/= <<"HEAD">>, RedirectMethod =/= <<"QUERY">>
                ->
                    <<"GET">>;
                {303, RedirectMethod} when RedirectMethod =/= <<"HEAD">> -> <<"GET">>;
                _ ->
                    Method
            end,
        {ok, Prepared} = prepare(#{
            ref => make_ref(),
            method => get,
            path => Absolute,
            headers => [{<<"authorization">>, omit}]
        }),
        Wire = build(
            #{
                base_url => destination(Absolute, Prepared),
                api_key => <<>>,
                client_headers => [],
                default_query => #{},
                sdk_headers => []
            },
            Prepared
        ),
        {ok, BaseP} = prepare(#{ref => make_ref(), method => get, path => URL}),
        Cross = maps:get(origin, BaseP) =/= maps:get(origin, Prepared),
        check(
            not Cross orelse
                (element(1, maps:get(origin, BaseP)) =:= <<"https">> andalso
                    element(1, maps:get(origin, Prepared)) =:= <<"https">>)
        ),
        Changed = NewMethod =/= Method andalso NewMethod =:= <<"GET">>,
        Clean = [
            {Key, Value}
         || {Key, Value} <- Headers,
            Key =/= <<"cookie">>,
            not (Cross andalso Key =:= <<"authorization">>),
            not (Changed andalso
                (Key =:= <<"content-length">> orelse Key =:= <<"transfer-encoding">>))
        ],
        Wire#{
            method := NewMethod,
            headers := Clean,
            body :=
                case Changed of
                    true -> <<>>;
                    false -> Body
                end
        }
    end),
    case Result of
        {error, _} -> {error, #{kind => invalid_redirect, message => <<"Invalid HTTPS redirect">>}};
        {ok, Wire} -> Wire
    end.

%% Extract the normalized scheme, host and port for origin checks.
-spec url_origin(#{scheme := binary(), host := binary(), port => inet:port_number()}) ->
    {binary(), binary(), inet:port_number()}.
url_origin(#{scheme := Scheme, host := Host} = URI) ->
    Protocol = string:lowercase(Scheme),
    Default =
        case Protocol of
            <<"http">> -> 80;
            _ -> 443
        end,
    {Protocol, string:lowercase(Host), maps:get(port, URI, Default)}.

%% Select the URL or relative path supplied by the operation.
-spec request_location(binary()) ->
    {binary(), {binary(), binary(), inet:port_number()} | undefined}.
request_location(Path) ->
    check(utf8(Path)),
    check(binary:match(Path, [<<"\\">>, <<0>>, <<"\r">>, <<"\n">>]) =:= nomatch),
    case binary:match(Path, <<"://">>) of
        nomatch ->
            {request_path(Path, relative), undefined};
        _ ->
            %% Encode Unicode for URI parsing, preserving delimiters and escapes.
            URIText = uri_string:quote(Path, ":/?#[]@!$&'()*+,;=-._~%"),
            #{scheme := Scheme, host := Host} = URI = uri_string:parse(URIText),
            check(
                lists:member(string:lowercase(Scheme), [<<"http">>, <<"https">>]) andalso
                    byte_size(Host) > 0
            ),
            {_, _, Port} = Origin = url_origin(URI),
            check(is_integer(Port) andalso Port > 0 andalso Port =< 65535),
            check(
                not lists:any(
                    fun(Key) ->
                        maps:is_key(Key, URI)
                    end,
                    [userinfo, query, fragment]
                )
            ),
            AbsolutePath =
                case maps:get(path, URI, <<>>) of
                    <<>> -> <<"/">>;
                    Value -> Value
                end,
            {request_path(AbsolutePath, absolute), Origin}
    end.

%% Join the request path to the configured base path.
-spec request_path(binary(), relative | absolute) -> binary().
request_path(Path, Kind) ->
    check(utf8(Path)),
    check(
        binary:match(Path, [<<"://">>, <<"?">>, <<"#">>, <<"\\">>, <<0>>, <<"\r">>, <<"\n">>]) =:=
            nomatch
    ),
    %% A leading // is ambiguous only before an absolute authority was parsed.
    check(Kind =:= absolute orelse not has_double_slash(Path)),
    check(percent_escapes(Path)),
    no_dot_segments(Path),
    uri_string:quote(Path, "/:@!$&'()*+,;=-._~%").

%% Detect ambiguous repeated separators in a path.
-spec has_double_slash(binary()) -> boolean().
has_double_slash(<<"//", _/binary>>) ->
    true;
has_double_slash(_) ->
    false.

%% Reject incomplete or malformed percent escapes.
-spec percent_escapes(binary()) -> boolean().
percent_escapes(<<"%", High, Low, Rest/binary>>) ->
    hex(High) andalso hex(Low) andalso percent_escapes(Rest);
percent_escapes(<<"%", _/binary>>) ->
    false;
percent_escapes(<<_, Rest/binary>>) ->
    percent_escapes(Rest);
percent_escapes(<<>>) ->
    true.

%% Recognize one hexadecimal digit in a URL escape.
-spec hex(byte()) -> boolean().
hex(Byte) ->
    (Byte >= $0 andalso Byte =< $9) orelse (Byte >= $a andalso Byte =< $f) orelse
        (Byte >= $A andalso Byte =< $F).

%% Reject path segments that would change the target directory.
-spec no_dot_segments(binary()) -> ok.
no_dot_segments(Path) ->
    lists:foreach(
        fun(Segment) ->
            Dots = binary:replace(string:lowercase(Segment), <<"%2e">>, <<".">>, [global]),
            check(Dots =/= <<".">> andalso Dots =/= <<"..">>)
        end,
        binary:split(Path, <<"/">>, [global])
    ).

%% Validate a query collection before merging defaults.
-spec query(query()) -> binary().
query(Query) ->
    iolist_to_binary(uri_string:compose_query(query_pairs(Query))).

-doc "Internal checked HTTP query encoding, reused for WebSocket default/nested values.".
-spec encode_query(query()) -> binary() | failure().
encode_query(Value) ->
    try
        query(Value)
    catch
        _:_ -> invalid()
    end.

-doc "Validate logical query values without encoding or discarding caller omission markers.".
-spec validate_query(query()) -> ok | failure().
validate_query(Query) ->
    case
        safely(fun() ->
            query_pairs(merged_query(#{}, Query))
        end)
    of
        {ok, _} -> ok;
        Error -> Error
    end.

-doc "Merge logical query layers, retaining omission markers until Client merge and encoding.".
-spec merge_query(query(), query()) -> {ok, query()} | failure().
merge_query(Defaults, Request) ->
    safely(fun() ->
        Pairs = merged_query(Defaults, Request),
        _ = query_pairs(Pairs),
        case {is_map(Request), is_map(Defaults)} of
            {true, true} -> maps:from_list(Pairs);
            _ -> Pairs
        end
    end).

%% Apply query overrides while preserving omission semantics.
-spec merged_query(query(), query()) -> [{binary(), query_value() | omit | undefined}].
merged_query(Defaults, Request) ->
    Pairs = checked_pairs(Request),
    lists:foreach(
        fun({QueryKey, Value}) ->
            case Value =:= omit orelse Value =:= undefined of
                true -> check(length([Key || {Key, _} <- Pairs, Key =:= QueryKey]) =:= 1);
                false -> ok
            end
        end,
        Pairs
    ),
    Overrides = [{QueryKey, Value} || {QueryKey, Value} <- Pairs, Value =/= undefined],
    case {is_map(Request), is_map(Defaults)} of
        {true, true} ->
            checked_pairs(maps:merge(Defaults, maps:from_list(Overrides)));
        _ ->
            Keys = [QueryKey || {QueryKey, _} <- Overrides],
            [
                {QueryKey, Value}
             || {QueryKey, Value} <- checked_pairs(Defaults), not lists:member(QueryKey, Keys)
            ] ++ Overrides
    end.

%% Convert a query collection to ordered key and value pairs.
-spec query_pairs(query()) -> [{binary(), binary()}].
query_pairs(Query) ->
    lists:append([
        case Value of
            undefined -> [];
            omit -> [];
            _ -> query_item(Key, Value)
        end
     || {Key, Value} <- checked_pairs(Query)
    ]).

%% Check each query pair before encoding the URL.
-spec checked_pairs(query()) -> [{binary(), query_value() | undefined | omit}].
checked_pairs(Map) when is_map(Map) ->
    checked_pairs(lists:sort(maps:to_list(Map)));
checked_pairs(Pairs) when is_list(Pairs) ->
    lists:foreach(
        fun({Key, _}) ->
            check(utf8(Key))
        end,
        Pairs
    ),
    Pairs;
checked_pairs(_) ->
    throw(invalid_argument).

%% Convert one supported query value to its wire representation.
-spec query_item(binary(), query_value()) -> [{binary(), binary()}].
query_item(Key, Map) when is_map(Map) ->
    lists:append([
        query_item(<<Key/binary, "[", Sub/binary, "]">>, Value)
     || {Sub, Value} <- checked_pairs(Map)
    ]);
query_item(Key, List) when is_list(List) ->
    lists:append([query_item(<<Key/binary, "[]">>, Value) || Value <- List]);
query_item(_, null) ->
    [];
query_item(Key, Value) when is_binary(Value) ->
    check(utf8(Value)),
    [{Key, Value}];
query_item(Key, true) ->
    [{Key, <<"true">>}];
query_item(Key, false) ->
    [{Key, <<"false">>}];
query_item(Key, Value) when is_integer(Value) ->
    [{Key, integer_to_binary(Value)}];
query_item(Key, Value) when is_float(Value) ->
    [{Key, float_string(Value)}];
query_item(_, _) ->
    throw(invalid_argument).

%% Match Python str(float)'s fixed/scientific threshold and exponent spelling.
-doc "Internal finite float spelling shared by query, JSON and Page continuation coercion.".
-spec float_string(float()) -> binary().
float_string(Value) ->
    case binary:split(float_to_binary(Value, [short]), <<"e">>) of
        [Fixed] ->
            Fixed;
        [Mantissa, Exponent] ->
            Exp = binary_to_integer(Exponent),
            case Exp >= -4 andalso Exp < 16 of
                true ->
                    fixed_float(Mantissa, Exp);
                false ->
                    Significand =
                        case binary:split(Mantissa, <<".">>) of
                            [Whole, <<"0">>] -> Whole;
                            _ -> Mantissa
                        end,
                    Sign =
                        case Exp < 0 of
                            true -> <<"-">>;
                            false -> <<"+">>
                        end,
                    Digits = integer_to_binary(abs(Exp)),
                    Padding =
                        case byte_size(Digits) of
                            1 -> <<"0">>;
                            _ -> <<>>
                        end,
                    <<Significand/binary, "e", Sign/binary, Padding/binary, Digits/binary>>
            end
    end.

%% Render a floating point query value in fixed notation.
-spec fixed_float(binary(), integer()) -> nonempty_binary().
fixed_float(<<"-", Rest/binary>>, Exp) ->
    <<"-", (fixed_float(Rest, Exp))/binary>>;
fixed_float(Mantissa, Exp) ->
    Digits = binary:replace(Mantissa, <<".">>, <<>>),
    Position = Exp + 1,
    case Position of
        DecimalPosition when DecimalPosition =< 0 ->
            <<"0.", (binary:copy(<<"0">>, -DecimalPosition))/binary, Digits/binary>>;
        DecimalPosition when DecimalPosition >= byte_size(Digits) ->
            <<Digits/binary, (binary:copy(<<"0">>, DecimalPosition - byte_size(Digits)))/binary,
                ".0">>;
        DecimalPosition ->
            <<
                (binary:part(Digits, 0, DecimalPosition))/binary,
                ".",
                (binary:part(Digits, DecimalPosition, byte_size(Digits) - DecimalPosition))/binary
            >>
    end.

%% Separate resource fields from request-level options.
-doc false.
-spec resource_params(map(), [atom()]) -> {ok, map()} | failure().
resource_params(Params, Names) when is_map(Params) ->
    try
        Canonical = maps:fold(
            fun(Key, Value, Acc) ->
                Name =
                    case Key of
                        AtomKey when is_atom(AtomKey) -> atom_to_binary(AtomKey);
                        BinaryKey when is_binary(BinaryKey) -> BinaryKey
                    end,
                true = lists:member(Name, [atom_to_binary(FieldName) || FieldName <- Names]),
                false = maps:is_key(Name, Acc),
                Acc#{Name => Value}
            end,
            #{},
            Params
        ),
        {ok, Canonical}
    catch
        _:_ -> invalid()
    end;
resource_params(_, _) ->
    invalid().

%% Build request options for the selected resource and HTTP method.
-doc false.
-spec resource_options(map(), map(), atom()) -> {ok, map()} | failure().
resource_options(Data, Options, DefaultMode) when is_map(Data), is_map(Options) ->
    try
        true = lists:all(
            fun(Key) ->
                lists:member(Key, [
                    response_mode,
                    extra_headers,
                    extra_query,
                    extra_body,
                    timeout,
                    total_timeout_ms,
                    max_retries,
                    follow_redirects,
                    body_limits
                ])
            end,
            maps:keys(Options)
        ),
        Mode = maps:get(response_mode, Options, DefaultMode),
        true = lists:member(Mode, [DefaultMode, {raw, DefaultMode}, {body, DefaultMode}]),
        Extra =
            case maps:get(extra_body, Options, null) of
                Absent when Absent =:= null; Absent =:= undefined -> #{};
                ExtraFields when is_map(ExtraFields) ->
                    maps:fold(
                        fun(Key, Value, Acc) ->
                            BinaryKey =
                                case Key of
                                    Name when is_atom(Name) -> atom_to_binary(Name);
                                    Name when is_binary(Name) -> Name
                                end,
                            false = maps:is_key(BinaryKey, Acc),
                            Acc#{BinaryKey => Value}
                        end,
                        #{},
                        ExtraFields
                    )
            end,
        Body = maps:filter(
            fun(_, Value) ->
                Value =/= omit andalso Value =/= undefined
            end,
            maps:merge(Data, Extra)
        ),
        Headers =
            case maps:get(extra_headers, Options, null) of
                InitialHeaders when InitialHeaders =:= null; InitialHeaders =:= undefined -> [];
                InitialHeaders -> InitialHeaders
            end,
        Query =
            case maps:get(extra_query, Options, null) of
                InitialQuery when InitialQuery =:= null; InitialQuery =:= undefined -> [];
                InitialQuery -> InitialQuery
            end,
        true = validate_headers(Headers) =:= ok,
        true = validate_query(Query) =:= ok,
        Inherited = maps:filter(
            fun(_, Value) ->
                Value =/= undefined
            end,
            maps:with(
                [timeout, total_timeout_ms, max_retries, follow_redirects, body_limits], Options
            )
        ),
        {ok, Inherited#{json => Body, headers => Headers, query => Query, response_mode => Mode}}
    catch
        _:_ -> invalid()
    end;
resource_options(_, _, _) ->
    invalid().

%% Select the body encoder for this request.
-spec body(request(), method()) -> {binary() | openai_upload:plan(), boolean()}.
body(_, get) ->
    {<<>>, false};
body(#{files := _} = Request, _) ->
    {openai_upload:plan(Request), false};
body(#{body := Source} = Request, _) when not is_binary(Source) ->
    Json = maps:get(json, Request, undefined),
    check(Json =:= undefined orelse Json =:= omit orelse Json =:= null),
    {openai_upload:plan(Request), false};
body(Request, Method) ->
    Json = maps:get(json, Request, undefined),
    Present = Json =/= undefined andalso Json =/= omit andalso Json =/= null,
    check(not (maps:is_key(body, Request) andalso Present)),
    case {maps:find(body, Request), Present, Method} of
        {{ok, Raw}, _, _} ->
            check(is_binary(Raw)),
            {Raw, false};
        {error, false, _} ->
            {<<>>, false};
        {error, true, _} ->
            check_json(Json),
            {iolist_to_binary(json:encode(Json, fun encode_json/2)), true}
    end.

%% Serialize a validated JSON payload with its encoding options.
-spec encode_json(json_value(), json:encoder()) -> iodata().
encode_json(Value, _) when is_float(Value) ->
    float_string(Value);
encode_json(Value, Encode) ->
    json:encode_value(Value, Encode).

%% Validate nested values before invoking the JSON encoder.
-spec check_json(json_value()) -> ok.
check_json(Map) when is_map(Map) ->
    maps:foreach(
        fun(Key, Value) ->
            check(utf8(Key)),
            check_json(Value)
        end,
        Map
    );
check_json(List) when is_list(List) ->
    lists:foreach(fun check_json/1, List);
check_json(Bin) when is_binary(Bin) ->
    check(utf8(Bin));
check_json(Value) when
    is_integer(Value); is_float(Value); Value =:= true; Value =:= false; Value =:= null
->
    ok;
check_json(_) ->
    throw(invalid_argument).

%% Reject malformed UTF-8 before constructing a request.
-spec utf8(binary()) -> boolean().
utf8(Bin) when is_binary(Bin) ->
    unicode:characters_to_binary(Bin, utf8, utf8) =:= Bin;
utf8(_) ->
    false.

%% Check whether a name is a valid HTTP token.
-spec token(binary()) -> boolean().
token(Byte) when Byte >= $a, Byte =< $z; Byte >= $A, Byte =< $Z; Byte >= $0, Byte =< $9 ->
    true;
token(Byte) ->
    lists:member(Byte, "!#$%&'*+-.^_`|~").

%% Fail request validation when a required invariant is false.
-spec check(true) -> ok.
check(true) ->
    ok;
check(false) ->
    throw(invalid_argument).

%% Translate request validation failures into public errors.
-spec safely(fun(() -> prepared() | wire() | binary() | wire_headers() | query())) ->
    {ok, prepared() | wire() | binary() | wire_headers() | query()} | failure().
safely(Fun) ->
    try
        {ok, Fun()}
    catch
        throw:invalid_argument -> invalid();
        error:_ -> invalid()
    end.

%% Return an argument failure without including request contents.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:280>>}}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid request serialization input">>}}.

%% Endpoint descriptor is immutable; preparing it never invokes credentials or HTTP.
%% Required sets are OR groups, fields within a group are AND. Omitted fields are
%% absent; null remains a supplied value. Errors use the existing safe tuple.
-doc false.
-spec prepare_media_request(media_endpoint(), media_params(), resource_options()) ->
    {ok, openai:request(), openai:request_options()} | failure().
prepare_media_request(
    #{
        method := Method,
        path := Path0,
        allowed_params := Names,
        required_param_sets := RequiredSets,
        response_kind := Mode0,
        file_fields := FileFields,
        encoding := Encoding,
        body_policy := BodyPolicy
    } = Endpoint,
    Params,
    Options
) ->
    ID = maps:get(resource_id, Endpoint, undefined),
    try
        true = openai_body:valid_limits(maps:get(body_limits, Options, #{})),
        {ok, Named} = openai_request:resource_params(Params, Names),
        true = required_group(Named, RequiredSets),
        Path = path(Path0, ID),
        {Mode, Streaming} = response_type(Mode0, Named),
        BaseOptions = maps:remove(stream_limits, Options),
        PublicMode =
            case Mode of
                file_bytes -> binary;
                _ -> Mode
            end,
        {ok, Prepared0} = openai_request:resource_options(
            canonical(maps:without([atom_to_binary(Key) || Key <- FileFields], Named)),
            BaseOptions,
            PublicMode
        ),
        Prepared =
            case {Mode, maps:get(response_mode, Prepared0)} of
                {file_bytes, binary} -> Prepared0#{response_mode := media_bytes};
                {file_bytes, {Key, binary}} -> Prepared0#{response_mode := {Key, media_bytes}};
                _ -> Prepared0
            end,
        Data = canonical(maps:get(json, Prepared)),
        Sources = lists:flatmap(
            fun(Key) ->
                extract(Key, maps:get(atom_to_binary(Key), Named, omit))
            end,
            FileFields
        ),
        %% A JSON reference is not a file; retain its field in form data.
        References = maps:from_list([
            {atom_to_binary(Key), canonical(Value)}
         || Key <- FileFields,
            Value <- [maps:get(atom_to_binary(Key), Named, omit)],
            is_map(Value)
        ]),
        Payload = maps:merge(References, Data),
        InitialHeaders = maps:get(headers, Prepared),
        Headers =
            case Mode of
                file_bytes ->
                    Mime =
                        case Path of
                            <<"/audio/speech">> -> <<"application/octet-stream">>;
                            _ -> <<"application/binary">>
                        end,
                    case
                        lists:any(
                            fun({Key, _}) ->
                                string:lowercase(Key) =:= <<"accept">>
                            end,
                            InitialHeaders
                        )
                    of
                        true -> InitialHeaders;
                        false -> [{<<"Accept">>, Mime} | InitialHeaders]
                    end;
                _ ->
                    InitialHeaders
            end,
        EffectiveEncoding =
            case {Encoding, Sources} of
                {multipart_if_files, []} -> json;
                {multipart_if_files, _} -> multipart;
                _ -> Encoding
            end,
        Wire =
            case EffectiveEncoding of
                multipart ->
                    #{
                        json => Payload,
                        files => Sources,
                        headers => [{<<"Content-Type">>, <<"multipart/form-data">>} | Headers]
                    };
                json when BodyPolicy =:= always -> #{json => Payload, headers => Headers};
                json ->
                    case maps:get(extra_body, Options, undefined) of
                        Value when Value =:= undefined; Value =:= null -> #{headers => Headers};
                        _ -> #{json => Payload, headers => Headers}
                    end
            end,
        Query =
            case Method of
                get ->
                    {ok, PreparedQuery} = openai_request:merge_query(
                        Named, maps:get(query, Prepared)
                    ),
                    PreparedQuery;
                _ ->
                    maps:get(query, Prepared)
            end,
        Request = Wire#{method => Method, path => Path, query => Query},
        Opt = (maps:without([json, headers, query], Prepared))#{
            stream => Streaming, security => #{bearer_auth => true}
        },
        Limits = maps:with([stream_limits], Options),
        {ok, Request, maps:merge(Opt, Limits)}
    catch
        throw:unsupported_option -> media_failure(unsupported_option);
        _:_ -> media_failure(invalid_argument)
    end.

%% Substitute encoded resource identifiers into a route.
-spec path(binary() | {binary(), binary()}, undefined | binary()) -> binary().
path(Path, undefined) ->
    Path;
path({Prefix, Suffix}, ID) when is_binary(ID), byte_size(ID) > 0 ->
    {ok, Encoded} = openai_request:escape_path_segment(ID),
    <<Prefix/binary, Encoded/binary, Suffix/binary>>.

%% Take a named resource value out of the parameter map.
-spec extract(atom(), media_value()) -> [{binary(), media_value()}].
extract(_, Value) when Value =:= omit; Value =:= undefined ->
    [];
extract(_, Value) when is_map(Value) ->
    [];
extract(image, Value) when is_list(Value) ->
    [{<<"image[]">>, Image} || Image <- Value];
extract(Key, Value) ->
    [{atom_to_binary(Key), Value}].

%% Normalize a field name for matching declared parameters.
-spec canonical(media_value() | media_params()) -> media_value().
canonical(Fields) when is_map(Fields) ->
    All = maps:fold(
        fun(Key, Value, Acc) ->
            BinaryKey =
                case Key of
                    Name when is_atom(Name) -> atom_to_binary(Name);
                    Name when is_binary(Name) -> Name
                end,
            false = maps:is_key(BinaryKey, Acc),
            Acc#{BinaryKey => canonical(Value)}
        end,
        #{},
        Fields
    ),
    maps:filter(
        fun(_, Value) ->
            Value =/= omit andalso Value =/= undefined
        end,
        All
    );
canonical(Items) when is_list(Items) ->
    [canonical(Value) || Value <- Items];
canonical(Value) ->
    Value.

%% Choose the response decoder from the resource and requested format.
-spec response_type(atom(), media_params()) -> {atom(), boolean()}.
response_type(transcription, Params) ->
    case maps:get(<<"stream">>, Params, false) of
        true ->
            {transcription_event, true};
        Value when Value =:= false; Value =:= null; Value =:= omit; Value =:= undefined ->
            {audio_format(Params), false};
        _ ->
            throw(invalid_argument)
    end;
response_type(images_response, Params) ->
    case maps:get(<<"stream">>, Params, false) of
        true ->
            {image_gen_event, true};
        Value when Value =:= false; Value =:= null; Value =:= omit; Value =:= undefined ->
            {images_response, false};
        _ ->
            throw(invalid_argument)
    end;
response_type(image_edit, Params) ->
    case response_type(images_response, Params) of
        {image_gen_event, true} -> {image_edit_event, true};
        Other -> Other
    end;
response_type(Mode, _) ->
    {Mode, false}.

%% Resolve the transcription format used for response decoding.
-spec audio_format(media_params()) -> atom().
audio_format(Params) ->
    case maps:get(<<"response_format">>, Params, undefined) of
        <<"text">> -> text;
        <<"srt">> -> text;
        <<"vtt">> -> text;
        <<"verbose_json">> -> transcription_verbose;
        <<"diarized_json">> -> transcription_diarized;
        _ -> transcription
    end.

%% Return the media-specific validation failure.
-spec media_failure(invalid_argument | unsupported_option) ->
    {error, #{kind := invalid_argument | unsupported_option, message := <<_:240>>}}.
media_failure(Kind) ->
    {error, #{kind => Kind, message => <<"Invalid media resource request">>}}.

%% Fixed-representation workflow steps must not inherit caller raw selection.
%% Keep invalid headers intact for the normal endpoint validation/error path.
%% An omission marker masks Client defaults without reaching the wire.
-doc false.
-spec without_raw_header(resource_options()) -> resource_options().
without_raw_header(Options) ->
    Headers =
        case maps:get(extra_headers, Options, undefined) of
            Empty when Empty =:= null; Empty =:= undefined -> [];
            Supplied -> Supplied
        end,
    case validate_headers(Headers) of
        ok ->
            Options#{
                extra_headers => [
                    {<<"X-Stainless-Raw-Response">>, omit}
                    | [
                        {Key, Value}
                     || {Key, Value} <- Headers,
                        string:lowercase(Key) =/= <<"x-stainless-raw-response">>
                    ]
                ]
            };
        {error, _} ->
            Options
    end.
