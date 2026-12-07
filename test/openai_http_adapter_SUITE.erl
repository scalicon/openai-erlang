%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_http_adapter_SUITE).

-moduledoc "Trusted application HTTP adapter integration against local HTTPS; no external services, credentials or added SDK dependencies.".

-include_lib("stdlib/include/assert.hrl").

-export([
    provider_modes/1,
    all/0,
    suite/0,
    init_per_testcase/2,
    end_per_testcase/2,
    public_modes/1,
    borrowed_and_copy/1,
    callback_failures/1,
    pull_cancellation/1,
    streaming_upload/1,
    unconfirmed_cleanup/1
]).

all() ->
    [
        provider_modes,
        public_modes,
        borrowed_and_copy,
        callback_failures,
        pull_cancellation,
        streaming_upload,
        unconfirmed_cleanup
    ].

suite() -> [{timetrap, {seconds, 45}}].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    {ok, _} = application:ensure_all_started(cowboy),
    {ok, _} = application:ensure_all_started(inets),
    Config.

end_per_testcase(_, _) -> ok = application:stop(openai).

-doc "Public resource normal/raw/Body use a trusted callback adapter with real local HTTPS wire capture, verified TLS, metadata, repeated parse and session cleanup before owned close.".
public_modes(_) ->
    Data = #{<<"id">> => <<"resp_adapter">>, <<"output">> => []},
    Step = #{
        response => #{
            status => 200,
            headers => #{
                <<"content-type">> => <<"application/json">>,
                <<"x-request-id">> => <<"req_adapter">>
            },
            body => iolist_to_binary(json:encode(Data))
        }
    },
    Fixture = openai_https_fixture:start(#{
        observer => self(), routes => #{<<"/v1/responses">> => lists:duplicate(3, Step)}
    }),
    Parent = self(),
    Count = atomics:new(2, []),
    Driver = driver(Parent, Count),
    {ok, Client} = openai:new(#{
        api_key => <<"fake-adapter">>,
        trust_env => false,
        max_retries => 0,
        base_url => <<(maps:get(url, Fixture))/binary, "v1">>,
        tls => #{cacerts => maps:get(cacerts, Fixture)},
        http_client => #{driver => Driver, ownership => owned}
    }),
    try
        lists:foreach(
            fun(Mode) ->
                {ok, Wrapped} = openai_responses:create(
                    Client,
                    #{model => <<"fixture">>, input => <<"hello">>, store => false},
                    #{response_mode => Mode}
                ),
                Response =
                    case Mode of
                        {body, responses} ->
                            {ok, Parsed} = openai_body:parse(Wrapped),
                            ?assertEqual({ok, Parsed}, openai_body:parse(Wrapped)),
                            ok = openai_body:release(Wrapped),
                            Parsed;
                        {raw, responses} ->
                            {ok, Parsed} = openai_response:parse(Wrapped),
                            ?assertEqual({ok, Parsed}, openai_response:parse(Wrapped)),
                            Parsed;
                        responses ->
                            Wrapped
                    end,
                ?assertEqual(Data, openai_response:to_map(Response)),
                ?assertEqual(<<"req_adapter">>, openai_response:request_id(Response)),
                receive
                    {fixture_request, _, #{method := <<"POST">>, headers := Headers, body := Body}} ->
                        ?assertEqual(
                            <<"Bearer fake-adapter">>, maps:get(<<"authorization">>, Headers)
                        ),
                        ?assertEqual(
                            #{
                                <<"model">> => <<"fixture">>,
                                <<"input">> => <<"hello">>,
                                <<"store">> => false
                            },
                            json:decode(Body)
                        )
                after 2000 -> error(no_adapter_wire)
                end
            end,
            [responses, {raw, responses}, {body, responses}]
        ),
        ?assertEqual(3, atomics:get(Count, 1)),
        ?assertEqual(0, atomics:get(Count, 2)),
        ok = openai_https_fixture:assert_complete(Fixture)
    after
        ok = openai:close(Client),
        ok = openai_https_fixture:stop(Fixture)
    end,
    ?assertEqual(1, atomics:get(Count, 2)).

-doc "Copies share the trusted driver, replacement is rejected even with null, and borrowed driver close is never called.".
borrowed_and_copy(_) ->
    Count = atomics:new(2, []),
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        http_client => #{driver => driver(self(), Count), ownership => borrowed}
    }),
    try
        {ok, _} = openai:copy(Client, #{}),
        ?assertMatch(
            {error, #{kind := invalid_argument}}, openai:copy(Client, #{http_client => null})
        ),
        ?assertMatch(
            {error, #{kind := invalid_argument}},
            openai:copy(Client, #{http_client => #{driver => driver(self(), Count)}})
        )
    after
        ok = openai:close(Client)
    end,
    ?assertEqual(0, atomics:get(Count, 2)).

driver(Parent, Count) ->
    #{
        start => fun(Request, Control) ->
            ?assertEqual(verify_peer, proplists:get_value(verify, maps:get(tls, Control))),
            Ref = make_ref(),
            put(Ref, #{request => Request, body => []}),
            {ok, Ref}
        end,
        send => fun(Ref, Bytes, Fin, Control) ->
            State = get(Ref),
            Parts = [Bytes | maps:get(body, State)],
            case Fin of
                nofin ->
                    put(Ref, State#{body := Parts}),
                    ok;
                fin ->
                    #{request := #{url := URL, method := Method, headers := Headers}} = State,
                    Effective = [
                        {binary_to_list(Key), binary_to_list(Value)}
                     || {Key, Value} <- Headers,
                        Key =/= <<"content-type">>,
                        Key =/= <<"content-length">>
                    ],
                    Remaining =
                        case openai_timeout:remaining(maps:get(deadline, Control)) of
                            infinity -> 10000;
                            Ms -> Ms
                        end,
                    {ok, {{_, Code, _}, ResponseHeaders, Body}} = httpc:request(
                        binary_to_existing_atom(string:lowercase(Method)),
                        {
                            binary_to_list(URL),
                            Effective,
                            "application/json",
                            iolist_to_binary(lists:reverse(Parts))
                        },
                        [
                            {ssl, maps:get(tls, Control)},
                            {autoredirect, false},
                            {timeout, Remaining}
                        ],
                        [{body_format, binary}]
                    ),
                    put(Ref, State#{
                        response =>
                            {Code, [
                                {list_to_binary(Key), list_to_binary(Value)}
                             || {Key, Value} <- ResponseHeaders
                            ]},
                        chunks => [Body]
                    }),
                    ok
            end
        end,
        response => fun(Ref, _) ->
            {Code, Headers} = maps:get(response, get(Ref)),
            {ok, Code, Headers}
        end,
        next => fun(Ref, _) ->
            State = get(Ref),
            case maps:get(chunks, State) of
                [] ->
                    eof;
                [Bytes | Rest] ->
                    put(Ref, State#{chunks := Rest}),
                    {ok, Bytes}
            end
        end,
        cancel => fun(Ref) ->
            erase(Ref),
            ok
        end,
        await_closed => fun(_, 2000) ->
            atomics:add(Count, 1, 1),
            ok
        end,
        close => fun() ->
            atomics:add(Count, 2, 1),
            Parent ! adapter_closed,
            ok
        end
    }.

-doc "Exceptions and malformed callback results become safe errors with confirmed session cleanup; failure never leaks callback data or leaves request admission busy.".
callback_failures(_) ->
    lists:foreach(
        fun(Failure) ->
            Count = atomics:new(2, []),
            Base = synthetic(Count, <<"ok">>),
            Driver =
                case Failure of
                    exception ->
                        Base#{next := fun private_adapter_failure/2};
                    invalid_headers ->
                        Base#{
                            response := fun(_, _) ->
                                {ok, 200, [{<<"x-test">>, <<"bad\r\nvalue">>}]}
                            end
                        };
                    invalid_chunk ->
                        Base#{next := fun(_, _) -> {ok, not_binary} end}
                end,
            {ok, Client} = openai:new(#{
                api_key => <<"fake">>,
                trust_env => false,
                max_retries => 0,
                http_client => #{driver => Driver, ownership => borrowed}
            }),
            try
                lists:foreach(
                    fun(_) ->
                        Result = openai:get(Client, <<"/callback-failure">>, #{
                            response_mode => binary
                        }),
                        ?assertMatch({error, #{kind := connection_error}}, Result),
                        ?assertEqual(
                            nomatch,
                            binary:match(term_to_binary(Result), <<"fake-private-callback-value">>)
                        )
                    end,
                    lists:seq(1, 2)
                ),
                ?assertEqual(2, atomics:get(Count, 1))
            after
                ok = openai:close(Client)
            end
        end,
        [exception, invalid_headers, invalid_chunk]
    ).

-doc "Caller death is observed by the trusted pull callback; cancel and await_closed complete before shared context close, without native sockets or force-killing the callback.".
pull_cancellation(_) ->
    Parent = self(),
    Count = atomics:new(2, []),
    Base = synthetic(Count, <<"ok">>),
    Driver = Base#{
        next := fun(_, Control) ->
            Parent ! adapter_pull_waiting,
            wait_cancel(maps:get(cancelled, Control)),
            {error, cancelled}
        end
    },
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        timeout => null,
        http_client => #{driver => Driver, ownership => owned}
    }),
    {Caller, Monitor} = spawn_monitor(fun() ->
        openai:get(Client, <<"/cancel">>, #{response_mode => binary})
    end),
    try
        receive
            adapter_pull_waiting -> ok
        after 2000 -> error(no_pull)
        end,
        exit(Caller, kill),
        receive
            {'DOWN', Monitor, process, Caller, killed} -> ok
        after 2000 -> error(caller_alive)
        end,
        ?assertEqual(ok, openai:close(Client)),
        ?assertEqual(1, atomics:get(Count, 1)),
        ?assertEqual(1, atomics:get(Count, 2))
    after
        ok = openai:close(Client)
    end.

-doc "The trusted adapter accepts chunked upload with an exact byte count, returns bounded pull bytes, and confirms source/session cleanup. Gun-only HTTP/2 cannot silently select a different adapter protocol.".
streaming_upload(_) ->
    Parent = self(),
    Count = atomics:new(2, []),
    Driver = synthetic(Count, <<"result">>),
    Options = #{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        http_client => #{driver => Driver, ownership => borrowed}
    },
    ?assertMatch(
        {error, #{kind := unsupported_option}}, openai:new(Options#{protocols => [http2, http]})
    ),
    {ok, Client} = openai:new(Options),
    try
        {ok, Response} = openai:request(
            Client,
            #{
                method => post,
                path => <<"/upload">>,
                body =>
                    {producer, #{
                        length => 6,
                        open => fun() -> {ok, 0} end,
                        next => fun
                            (0, _) -> {ok, <<"abc">>, 1};
                            (1, _) -> {ok, <<"def">>, 2};
                            (2, _) -> {eof, 2}
                        end,
                        close => fun(_) ->
                            Parent ! source_closed,
                            ok
                        end
                    }}
            },
            #{response_mode => binary}
        ),
        ?assertEqual({ok, <<"result">>}, openai_response:read(Response)),
        receive
            {adapter_upload, <<"abcdef">>} -> ok
        after 2000 -> error(no_uploaded_bytes)
        end,
        receive
            source_closed -> ok
        after 2000 -> error(source_not_closed)
        end,
        ?assertEqual(1, atomics:get(Count, 1))
    after
        ok = openai:close(Client)
    end.

synthetic(Count, ResponseBytes) ->
    Parent = self(),
    #{
        start => fun(_, _) ->
            Ref = make_ref(),
            put(Ref, #{body => [], chunks => [ResponseBytes]}),
            {ok, Ref}
        end,
        send => fun(Ref, Bytes, Fin, _) ->
            State = get(Ref),
            Body = [Bytes | maps:get(body, State)],
            put(Ref, State#{body := Body}),
            _ =
                case Fin of
                    fin -> Parent ! {adapter_upload, iolist_to_binary(lists:reverse(Body))};
                    nofin -> ok
                end,
            ok
        end,
        response => fun(_, _) ->
            {ok, 200, [
                {<<"content-type">>, <<"application/octet-stream">>},
                {<<"content-length">>, integer_to_binary(byte_size(ResponseBytes))}
            ]}
        end,
        next => fun(Ref, _) ->
            State = get(Ref),
            case maps:get(chunks, State) of
                [] ->
                    eof;
                [Chunk | Rest] ->
                    put(Ref, State#{chunks := Rest}),
                    {ok, Chunk}
            end
        end,
        cancel => fun(Ref) ->
            erase(Ref),
            ok
        end,
        await_closed => fun(_, 2000) ->
            atomics:add(Count, 1, 1),
            ok
        end,
        close => fun() ->
            atomics:add(Count, 2, 1),
            ok
        end
    }.

wait_cancel(Cancelled) ->
    case Cancelled() of
        true -> ok;
        false -> receive
            after 1 -> wait_cancel(Cancelled)
            end
    end.

-doc "An adapter that cannot confirm session cleanup never returns its lease, never reports successful Client.close, never retries cleanup callbacks, and leaves no SDK bridge actor after application shutdown.".
unconfirmed_cleanup(_) ->
    Parent = self(),
    Count = atomics:new(2, []),
    Base = synthetic(Count, <<"pending">>),
    Start = maps:get(start, Base),
    Driver = Base#{
        start := fun(Request, Control) ->
            Parent ! {adapter_actor, self()},
            Start(Request, Control)
        end,
        await_closed := fun(_, 2000) ->
            atomics:add(Count, 1, 1),
            {error, unconfirmed}
        end
    },
    {ok, Client} = openai:new(#{
        api_key => <<"fake">>,
        trust_env => false,
        max_retries => 0,
        http_client => #{driver => Driver, ownership => borrowed}
    }),
    try
        Result = openai:get(Client, <<"/unconfirmed">>, #{response_mode => binary}),
        ?assertMatch({error, #{kind := cleanup_timeout}}, Result),
        receive
            {adapter_actor, Actor} ->
                Monitor = monitor(process, Actor),
                ?assertMatch({error, _}, openai:close(Client)),
                ?assertEqual(1, atomics:get(Count, 1)),
                ok = application:stop(openai),
                receive
                    {'DOWN', Monitor, process, Actor, _} -> ok
                after 2000 -> error(adapter_actor_leaked)
                end
        after 2000 -> error(no_actor)
        end
    after
        {ok, _} = application:ensure_all_started(openai)
    end.

-spec private_adapter_failure(term(), term()) -> no_return().
private_adapter_failure(_, _) -> error(<<"fake-private-callback-value">>).

-doc "Ordinary/Azure/Bedrock facade normal/raw/Body requests actually use the injected backend, preserve routing/auth and repeated parse, inherit through copies, reject replacement including null, and close an owned driver exactly once.".
provider_modes(_) ->
    lists:foreach(
        fun(Kind) ->
            Parent = self(),
            Tag = make_ref(),
            Count = atomics:new(2, []),
            Data = #{<<"id">> => <<"resp_provider_adapter">>, <<"output">> => []},
            Base = synthetic(Count, iolist_to_binary(json:encode(Data))),
            Start = maps:get(start, Base),
            Driver = Base#{
                start := fun(Request, Control) ->
                    Parent ! {Tag, Request},
                    Start(Request, Control)
                end,
                response := fun(_, _) ->
                    {ok, 200, [
                        {<<"content-type">>, <<"application/json">>},
                        {<<"x-request-id">>, <<"req_provider_adapter">>}
                    ]}
                end
            },
            Common = #{
                base_url => <<"https://localhost:1/v1">>,
                trust_env => false,
                max_retries => 0,
                http_client => #{driver => Driver, ownership => owned}
            },
            {ok, Client} =
                case Kind of
                    regular ->
                        openai:new(Common#{api_key => <<"fake-regular">>});
                    azure ->
                        openai_azure:new(Common#{
                            api_key => <<"fake-azure">>, api_version => <<"2026-fixture">>
                        });
                    bedrock ->
                        openai_bedrock:new(Common#{
                            bedrock_token_provider => fun() -> <<"fake-bedrock">> end,
                            aws_region => <<"us-east-1">>
                        })
                end,
            try
                {ok, Copy} = openai:copy(Client, #{
                    default_headers => [{<<"x-derived">>, <<"yes">>}]
                }),
                {ok, Inherited} = openai:copy(Copy, #{http_client => undefined}),
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai:copy(Client, #{http_client => null})
                ),
                ?assertMatch(
                    {error, #{kind := invalid_argument}},
                    openai:copy(Client, #{http_client => #{driver => Driver}})
                ),
                {ok, OriginalConfig} = openai_client:config(Client),
                ?assertNot(
                    lists:keymember(
                        <<"x-derived">>, 1, maps:get(default_headers, OriginalConfig, [])
                    )
                ),
                lists:foreach(
                    fun(Mode) ->
                        {ok, Wrapped} = openai_responses:create(
                            Inherited,
                            #{model => <<"fixture">>, input => <<"hello">>, store => false},
                            #{response_mode => Mode}
                        ),
                        Response =
                            case Mode of
                                responses ->
                                    Wrapped;
                                {raw, responses} ->
                                    {ok, Parsed} = openai_response:parse(Wrapped),
                                    ?assertEqual({ok, Parsed}, openai_response:parse(Wrapped)),
                                    Parsed;
                                {body, responses} ->
                                    {ok, Parsed} = openai_body:parse(Wrapped),
                                    ?assertEqual({ok, Parsed}, openai_body:parse(Wrapped)),
                                    ok = openai_body:release(Wrapped),
                                    Parsed
                            end,
                        ?assertEqual(Data, openai_response:to_map(Response)),
                        ?assertEqual(
                            <<"req_provider_adapter">>, openai_response:request_id(Response)
                        ),
                        receive
                            {Tag, #{url := URL, headers := Headers}} ->
                                ?assertEqual(
                                    <<"yes">>, proplists:get_value(<<"x-derived">>, Headers)
                                ),
                                URI = uri_string:parse(URL),
                                ?assertEqual(<<"/v1/responses">>, maps:get(path, URI)),
                                case Kind of
                                    azure ->
                                        ?assertEqual(
                                            <<"fake-azure">>,
                                            proplists:get_value(<<"api-key">>, Headers)
                                        ),
                                        ?assertNotEqual(
                                            nomatch,
                                            binary:match(
                                                maps:get(query, URI), <<"api-version=2026-fixture">>
                                            )
                                        );
                                    regular ->
                                        ?assertEqual(
                                            <<"Bearer fake-regular">>,
                                            proplists:get_value(<<"authorization">>, Headers)
                                        );
                                    bedrock ->
                                        ?assertEqual(
                                            <<"Bearer fake-bedrock">>,
                                            proplists:get_value(<<"authorization">>, Headers)
                                        )
                                end
                        after 2000 -> error(adapter_not_used_by_facade)
                        end
                    end,
                    [responses, {raw, responses}, {body, responses}]
                ),
                ?assertEqual(3, atomics:get(Count, 1))
            after
                ok = openai:close(Client)
            end,
            ?assertEqual(1, atomics:get(Count, 2))
        end,
        [regular, azure, bedrock]
    ).
