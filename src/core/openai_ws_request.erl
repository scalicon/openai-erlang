%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_ws_request).

-moduledoc "Pure Realtime WSS route, query and header preparation; no HTTP foreign-origin policy.".

-export([valid_url/1, prepare/2, prepare/3, headers/3]).

-export_type([options/0, prepared/0]).

-type options() :: #{
    model => binary() | omit | undefined,
    call_id => binary() | omit | undefined,
    session_id => binary(),
    graceful_close => boolean() | omit | undefined,
    max_queue_size => pos_integer(),
    extra_query => openai_request:query(),
    extra_headers => openai_request:headers(),
    websocket_connection_options => openai_ws_options:options(),
    on_reconnecting =>
        null
        | fun(
            (openai_realtime:reconnecting_event()) ->
                openai_realtime:reconnecting_overrides() | null
        ),
    max_retries => non_neg_integer(),
    initial_delay_ms => non_neg_integer(),
    max_delay_ms => non_neg_integer(),
    total_timeout_ms => openai_timeout:duration() | undefined
}.

-type prepared() :: #{
    wire_headers => [{binary(), binary()}],
    url := binary(),
    target := binary(),
    headers := openai_request:headers(),
    total := openai_timeout:duration(),
    transport := openai_client:transport(),
    reconnect := openai_ws_reconnect:policy(),
    send_bytes := pos_integer(),
    native := openai_ws_options:normalized(),
    original_options := options(),
    namespace := openai_ws_event_schema:namespace()
}.

-type failure() :: {error, openai:error()}.

-spec valid_url(term()) -> boolean().
valid_url(null) ->
    true;
valid_url(<<>>) ->
    true;
valid_url(URL) when is_binary(URL) ->
    try
        true = unicode:characters_to_binary(URL) =:= URL,
        U = uri_string:parse(URL),
        Scheme = string:lowercase(maps:get(scheme, U)),
        true = lists:member(Scheme, [<<"https">>, <<"wss">>]),
        true = byte_size(maps:get(host, U)) > 0,
        Port = maps:get(port, U, 443),
        true = is_integer(Port) andalso Port > 0 andalso Port < 65536,
        false = maps:is_key(userinfo, U) orelse maps:is_key(fragment, U),
        %% Reuse checked escaping/dot-segment rules without imposing account policy.
        {ok, _} = openai_request:prepare(#{ref => make_ref(), method => get, path => as_https(U)}),
        true
    catch
        _:_ -> false
    end;
valid_url(_) ->
    false.

-spec prepare(openai_client:config(), options()) -> {ok, prepared()} | failure().
prepare(Config, Options) ->
    prepare(Config, Options, realtime).

-doc false.
-spec prepare(openai_client:config(), options(), openai_ws_event_schema:namespace()) ->
    {ok, prepared()} | failure().
prepare(Config0, Options0, Namespace) ->
    try
        {Config, Options} = openai_ws_auth:route(Config0, Options0),
        case lists:member(http, maps:get(protocols, maps:get(transport, Config), [http])) of
            true -> ok;
            false -> throw(unsupported_option)
        end,
        Suffix =
            case Namespace of
                realtime ->
                    <<"/realtime">>;
                responses ->
                    <<"/responses">>;
                beta_responses ->
                    <<"/responses">>;
                translations ->
                    true = is_binary(maps:get(model, Options0)),
                    <<"/realtime/translations">>;
                live ->
                    <<"/live/sessions">>;
                live_forks ->
                    session_path(Options, <<"/fork">>);
                live_sideband ->
                    session_path(Options, <<"/attach">>)
            end,
        true = is_map(Options),
        Named =
            case Namespace of
                realtime -> [model, call_id];
                translations -> [model];
                live_forks -> [session_id];
                live_sideband -> [session_id, graceful_close];
                _ -> []
            end,
        false = lists:any(
            fun(Key) -> maps:is_key(Key, Options0) andalso not lists:member(Key, Named) end,
            [model, call_id, session_id, graceful_close]
        ),
        case
            lists:all(
                fun(K) ->
                    lists:member(K, [
                        model,
                        call_id,
                        session_id,
                        graceful_close,
                        max_queue_size,
                        extra_query,
                        extra_headers,
                        websocket_connection_options,
                        on_reconnecting,
                        max_retries,
                        initial_delay_ms,
                        max_delay_ms,
                        total_timeout_ms
                    ])
                end,
                maps:keys(Options)
            )
        of
            true -> ok;
            false -> throw(unsupported_option)
        end,
        Policy = openai_ws_reconnect:options(Options),
        Native =
            case
                openai_ws_options:normalize(maps:get(websocket_connection_options, Options, #{}))
            of
                {ok, Normalized} -> Normalized;
                {error, #{kind := unsupported_option}} -> throw(unsupported_option);
                {error, _} -> error(badarg)
            end,
        Base =
            case maps:get(websocket_base_url, Config, null) of
                null -> maps:get(base_url, Config);
                <<>> -> maps:get(base_url, Config);
                Value -> Value
            end,
        U = uri_string:parse(Base),
        Path = string:trim(maps:get(path, U, <<>>), trailing, "/"),
        {ok, P} = openai_request:prepare(#{
            ref => make_ref(),
            method => get,
            path => as_https(U#{path => <<Path/binary, Suffix/binary>>})
        }),
        ExtraBase = maps:get(extra_query, Options, #{}),
        Extra0 =
            case maps:get(graceful_close, Options, omit) of
                Absent when Absent =:= omit; Absent =:= undefined -> ExtraBase;
                Graceful when is_boolean(Graceful), Namespace =:= live_sideband ->
                    [{<<"graceful_close">>, Graceful} | pairs(ExtraBase)];
                _ ->
                    error(badarg)
            end,
        ok = openai_request:validate_query(Extra0),
        Extra1 = add_model(Options, Extra0),
        Extra =
            case maps:get(call_id, Options, omit) of
                V when V =:= omit; V =:= undefined -> Extra1;
                ID when is_binary(ID) -> replace(<<"call_id">>, ID, Extra1);
                _ -> error(badarg)
            end,
        Q = ws_query(maps:get(default_query, Config, #{}), maps:get(query, U, <<>>), Extra),
        EncodedPath = maps:get(path, P),
        Target =
            case Q of
                <<>> -> EncodedPath;
                _ -> <<EncodedPath/binary, "?", Q/binary>>
            end,
        H = maps:get(extra_headers, Options, []),
        ok = openai_request:validate_headers(H),
        case openai_x509:is_identity(maps:get(workload_identity, Config, null)) of
            true ->
                {ok, Checked} = headers(Config, null, #{headers => H}),
                ok = openai_x509:preflight(maps:get(base_url, Config), #{
                    url => as_https(U), headers => Checked
                });
            false ->
                ok
        end,
        Total =
            case maps:get(total_timeout_ms, Options, undefined) of
                undefined -> maps:get(total_timeout_ms, Config, null);
                T -> T
            end,
        true = openai_timeout:valid_duration(Total),
        QueueBytes = maps:get(
            max_queue_size,
            Options,
            case Namespace of
                live -> 2097152;
                live_forks -> 2097152;
                live_sideband -> 2097152;
                _ -> 1048576
            end
        ),
        true = is_integer(QueueBytes) andalso QueueBytes > 0,
        {ok, #{
            url => uri_string:recompose((maps:with([scheme, host, port], U))#{
                scheme => <<"https">>, path => <<"/">>
            }),
            target => Target,
            headers => H,
            total => Total,
            transport => openai_proxy_routes:select(as_https(U), maps:get(transport, Config)),
            reconnect => Policy,
            send_bytes => QueueBytes,
            native => Native,
            original_options => Options0,
            namespace => Namespace
        }}
    catch
        throw:unsupported_option -> failure(unsupported_option);
        _:_ -> failure(invalid_argument)
    end.

-spec headers(openai_client:config(), binary() | null, #{
    headers := openai_request:headers(), _ => _
}) ->
    {ok, [{binary(), binary()}]} | failure().
headers(Config, Key, #{headers := Extra}) ->
    Auth =
        case Key of
            K when is_binary(K), byte_size(K) > 0 ->
                [{<<"Authorization">>, <<"Bearer ", K/binary>>}];
            _ ->
                []
        end,
    Custom = maps:get(default_headers, Config, []),
    Identities = [
        {N,
            case maps:get(K, Config, null) of
                null -> omit;
                V -> V
            end}
     || {K, N} <- [{organization, <<"OpenAI-Organization">>}, {project, <<"OpenAI-Project">>}]
    ],
    Super = openai_headers:merge_defaults(
        [
            {<<"Accept">>, <<"application/json">>},
            {<<"Content-Type">>, <<"application/json">>}
        ] ++ lists:keydelete(<<"X-Stainless-Async">>, 1, openai_headers:defaults()),
        Custom
    ),
    %% Python's subclass adds account fields after super().default_headers,
    %% then updates custom fields in place. Casing/order matters before WS merge.
    Defaults = openai_headers:merge_defaults(
        Super,
        [{<<"X-Stainless-Async">>, <<"false">>}] ++ Identities ++ Custom
    ),
    %% Realtime builds headers without HTTP's missing-auth admission check.
    %% Admin-only/empty-provider may reach the configured WS endpoint unauthenticated.
    openai_request:merge_headers([Auth, Defaults, Extra]).

add_model(Options, Extra) ->
    case maps:get(model, Options, omit) of
        V when V =:= omit; V =:= undefined -> pairs(Extra);
        Model when is_binary(Model) ->
            case lists:keymember(<<"model">>, 1, pairs(Extra)) of
                true -> pairs(Extra);
                false -> [{<<"model">>, Model} | pairs(Extra)]
            end;
        _ ->
            error(badarg)
    end.

replace(K, V, Pairs) ->
    [{N, X} || {N, X} <- pairs(Pairs), N =/= K] ++ [{K, V}].

ws_query(Defaults, Raw, Extra) ->
    {ok, Checked} = openai_request:merge_query(#{}, Extra),
    E = [{K, V} || {K, V} <- pairs(Checked), V =/= undefined],
    D = maps:without([K || {K, _} <- E], Defaults),
    B = merge_encoded(decode(openai_request:encode_query(D)), decode(Raw)),
    B1 = [{K, V} || {K, V} <- B, not lists:keymember(K, 1, E)],
    Encoded = lists:append([extra_item(K, V) || {K, V} <- E]),
    iolist_to_binary(uri_string:compose_query(merge_encoded(B1, Encoded))).

extra_item(_, omit) ->
    [];
extra_item(K, null) ->
    [{K, <<>>}];
extra_item(K, List) when is_list(List) ->
    lists:append([extra_item(K, V) || V <- List]);
extra_item(K, V) ->
    decode(openai_request:encode_query([{K, V}])).

merge_encoded(Left, Right) ->
    [{K, V} || {K, V} <- Left, not lists:keymember(K, 1, Right)] ++ Right.

pairs(Map) when is_map(Map) ->
    lists:sort(maps:to_list(Map));
pairs(List) ->
    List.

decode(<<>>) ->
    [];
decode(Binary) when is_binary(Binary) ->
    uri_string:dissect_query(Binary).

as_https(U) ->
    URL = uri_string:recompose(U#{scheme => <<"https">>}),
    true = is_binary(URL),
    URL.

failure(Kind) ->
    {error, #{kind => Kind, message => <<"Invalid or unsupported Realtime connection settings">>}}.

session_path(Options, Suffix) ->
    ID = maps:get(session_id, Options),
    true = is_binary(ID),
    {ok, Escaped} = openai_request:escape_path_segment(ID),
    <<"/live/sessions/", Escaped/binary, Suffix/binary>>.
