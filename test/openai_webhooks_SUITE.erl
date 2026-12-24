%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_webhooks_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([suite/0, all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    reference_vectors/1,
    construction/1,
    validation/1,
    isolation/1,
    local_only/1,
    diagnostics/1,
    public_clock/1
]).

suite() ->
    [{timetrap, {seconds, 30}}].

all() ->
    [reference_vectors, construction, validation, isolation, local_only, diagnostics, public_clock].

init_per_testcase(_, Config) ->
    {ok, _} = application:ensure_all_started(openai),
    Config.

end_per_testcase(_, _) ->
    ok = application:stop(openai).

reference_vectors(Config) ->
    with_env(fun() ->
        Ref = reference(Config),
        Now = maps:get(<<"now">>, Ref),
        lists:foreach(
            fun(Case) ->
                try
                    {ok, C} = openai:new(options(maps:get(<<"client_secret">>, Case))),
                    try
                        Body = base64:decode(maps:get(<<"payload_base64">>, Case)),
                        Headers = [{K, V} || [K, V] <- maps:get(<<"headers">>, Case)],
                        O = verify_options(maps:get(<<"options">>, Case)),
                        Original = maps:get(<<"OpenAI">>, maps:get(<<"expected">>, Case)),
                        ?assertEqual(
                            Original, maps:get(<<"AsyncOpenAI">>, maps:get(<<"expected">>, Case))
                        ),
                        %% The old vectors predate rejection of zero-length signing keys.
                        Expected =
                            case maps:get(<<"name">>, Case) of
                                Name when
                                    Name =:= <<"empty_client">>; Name =:= <<"empty_override">>
                                ->
                                    #{
                                        <<"before_close">> => <<"invalid_argument">>,
                                        <<"after_close">> => <<"invalid_argument">>
                                    };
                                _ ->
                                    Original
                            end,
                        ?assertEqual(
                            maps:get(<<"before_close">>, Expected),
                            kind(
                                openai_webhooks:verify_at(C, Body, Headers, #{
                                    options => O, now_seconds => Now
                                })
                            )
                        ),
                        ok = openai:close(C),
                        ?assertEqual(
                            maps:get(<<"after_close">>, Expected),
                            kind(
                                openai_webhooks:verify_at(C, Body, Headers, #{
                                    options => O, now_seconds => Now
                                })
                            )
                        )
                    after
                        ok = openai:close(C)
                    end
                catch
                    _:_ -> error({webhook_reference_case, maps:get(<<"name">>, Case)})
                end
            end,
            maps:get(<<"verification">>, Ref)
        )
    end).

construction(Config) ->
    with_env(fun() ->
        lists:foreach(
            fun(Case) ->
                unset(),
                env(maps:get(<<"env">>, Case, null)),
                O =
                    case maps:find(<<"secret">>, Case) of
                        {ok, V} -> options(V);
                        error -> maps:remove(webhook_secret, options(null))
                    end,
                {ok, C} = openai:new(O),
                try
                    E = maps:get(<<"OpenAI">>, maps:get(<<"expected">>, Case)),
                    check_secret(C, maps:get(<<"original">>, E)),
                    env(maps:get(<<"later_env">>, Case, null)),
                    Copy =
                        case maps:find(<<"copy">>, Case) of
                            {ok, Value} -> #{webhook_secret => Value};
                            error -> #{}
                        end,
                    {ok, D} = openai:copy(C, Copy),
                    check_secret(D, maps:get(<<"derived">>, E)),
                    check_secret(C, maps:get(<<"original">>, E)),
                    ok = openai:close(D),
                    check_secret(D, maps:get(<<"derived">>, E)),
                    check_secret(C, maps:get(<<"original">>, E))
                after
                    ok = openai:close(C)
                end
            end,
            maps:get(<<"construction">>, reference(Config))
        )
    end).

validation(_) ->
    with_env(fun() ->
        {ok, C} = openai:new(options(<<"secret">>)),
        try
            Headers = signed(<<"payload">>, <<"secret">>, erlang:system_time(second)),
            Empty = signed(<<"payload">>, <<>>, erlang:system_time(second)),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_webhooks:verify_signature(C, <<"payload">>, Empty, #{secret => <<"whsec_">>})
            ),
            lists:foreach(
                fun(V) ->
                    ?assertMatch({error, #{kind := invalid_argument}}, openai:new(options(V))),
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai:with_options(C, #{webhook_secret => V})
                    )
                end,
                [
                    omit,
                    42,
                    [],
                    false,
                    fun() ->
                        <<"secret">>
                    end,
                    <<255>>
                ]
            ),
            lists:foreach(
                fun(V) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai_webhooks:verify_signature(C, <<"payload">>, Headers, V)
                    )
                end,
                [
                    [],
                    null,
                    <<"options">>,
                    42,
                    #{unknown => true},
                    #{secret => omit},
                    #{tolerance => null},
                    #{tolerance => undefined},
                    #{tolerance => 1.5},
                    #{tolerance => true}
                ]
            ),
            lists:foreach(
                fun({Payload, Incoming}) ->
                    ?assertMatch(
                        {error, #{kind := invalid_argument}},
                        openai_webhooks:verify_signature(C, Payload, Incoming)
                    )
                end,
                [{null, Headers}, {<<"payload">>, #{}}, {<<"payload">>, [{<<"x">>, null}]}]
            ),
            ?assertMatch(
                {error, #{kind := missing_credentials}},
                openai:new(#{
                    webhook_secret => <<"secret">>,
                    api_key => undefined,
                    admin_api_key => null,
                    trust_env => false
                })
            )
        after
            ok = openai:close(C)
        end
    end).

isolation(_) ->
    with_env(fun() ->
        {ok, C} = openai:new(options(<<"original">>)),
        try
            {ok, A} = openai:with_options(C, #{webhook_secret => <<"left">>}),
            {ok, B} = openai:copy(C, #{webhook_secret => <<"right">>}),
            {ok, EmptyCopy} = openai:copy(A, #{webhook_secret => <<>>}),
            {ok, Undefined} = openai:copy(A, #{webhook_secret => undefined}),
            check_secret(C, <<"original">>),
            check_secret(A, <<"left">>),
            check_secret(B, <<"right">>),
            check_secret(EmptyCopy, <<"left">>),
            check_secret(Undefined, <<"left">>),
            ok = openai:close(B),
            true = openai:is_closed(A),
            check_secret(A, <<"left">>),
            check_secret(C, <<"original">>),
            H = signed(<<"payload">>, <<>>, erlang:system_time(second)),
            ?assertMatch(
                {error, #{kind := invalid_argument}},
                openai_webhooks:verify_signature(A, <<"payload">>, H, #{secret => <<>>})
            ),
            H2 = signed(<<"payload">>, <<"left">>, erlang:system_time(second)),
            ok = openai_webhooks:verify_signature(A, <<"payload">>, H2, #{secret => undefined})
        after
            ok = openai:close(C)
        end
    end).

local_only(_) ->
    with_env(fun() ->
        Connections = supervisor:which_children(gun_conns_sup),
        Pools = supervisor:which_children(gun_pools_sup),
        Parent = self(),
        O = options(<<"local-secret">>),
        Before = children(),
        {ok, C} = openai:new(O#{
            api_key => fun() ->
                Parent ! unexpected_bearer_callback,
                <<"fake-key">>
            end
        }),
        [Pid] = children() -- Before,
        Monitor = monitor(process, Pid),
        try
            check_secret(C, <<"local-secret">>),
            ok = openai:close(C),
            receive
                {'DOWN', Monitor, process, Pid, {shutdown, {client_closed, _}}} -> ok
            after 1000 -> error(coordinator_cleanup_missing)
            end,
            check_secret(C, <<"local-secret">>),
            ?assertEqual(Connections, supervisor:which_children(gun_conns_sup)),
            ?assertEqual(Pools, supervisor:which_children(gun_pools_sup)),
            receive
                unexpected_bearer_callback -> error(callback_was_called)
            after 0 -> ok
            end
        after
            _ = demonitor(Monitor, [flush]),
            ok = openai:close(C)
        end
    end).

diagnostics(_) ->
    with_env(fun() ->
        Secret = <<"sensitive-webhook-secret">>,
        Before = children(),
        {ok, C} = openai:new(options(Secret)),
        [Pid] = children() -- Before,
        try
            {ok, D} = openai:copy(C, #{webhook_secret => <<"derived-sensitive">>}),
            Redacted = openai_client:format_status(#{
                state => #{context => make_ref(), status => running},
                message => D,
                log => [C],
                reason => {badmatch, Secret}
            }),
            Invalid = openai_webhooks:verify_signature(
                C,
                <<"private-payload">>,
                [{<<"webhook-signature">>, <<"private-header">>}]
            ),
            Binary = iolist_to_binary(
                io_lib:format("~p", [{sys:get_status(Pid), Redacted, Invalid}])
            ),
            lists:foreach(
                fun(Value) ->
                    ?assertEqual(nomatch, binary:match(Binary, Value))
                end,
                [Secret, <<"derived-sensitive">>, <<"private-payload">>, <<"private-header">>]
            )
        after
            ok = openai:close(C)
        end
    end).

public_clock(_) ->
    with_env(fun() ->
        {ok, C} = openai:new(options(<<"secret">>)),
        try
            Headers = signed(<<"payload">>, <<"secret">>, erlang:system_time(second)),
            ok = openai_webhooks:verify_signature(C, <<"payload">>, Headers),
            ok = openai:close(C),
            ok = openai_webhooks:verify_signature(C, <<"payload">>, Headers),
            ?assertMatch(
                {error, #{kind := invalid_webhook_signature}},
                openai_webhooks:verify_signature(C, <<"payload!">>, Headers)
            )
        after
            ok = openai:close(C)
        end
    end).

options(Secret) ->
    #{
        api_key => <<"fake-key">>,
        webhook_secret => Secret,
        trust_env => false,
        base_url => <<"https://example.invalid/v1">>
    }.

verify_options(Map) ->
    maps:from_list([
        {
            case K of
                <<"secret">> -> secret;
                <<"tolerance">> -> tolerance
            end,
            V
        }
     || {K, V} <- maps:to_list(Map)
    ]).

kind(ok) ->
    <<"ok">>;
kind({error, #{kind := invalid_argument}}) ->
    <<"invalid_argument">>;
kind({error, #{kind := invalid_webhook_signature}}) ->
    <<"invalid_webhook_signature">>.

check_secret(Client, null) ->
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        openai_webhooks:verify_signature(Client, <<"payload">>, [])
    );
check_secret(Client, <<>>) ->
    Headers = signed(<<"payload">>, <<>>, erlang:system_time(second)),
    ?assertMatch(
        {error, #{kind := invalid_argument}},
        openai_webhooks:verify_signature(Client, <<"payload">>, Headers)
    );
check_secret(Client, Secret) ->
    Headers = signed(<<"payload">>, Secret, erlang:system_time(second)),
    ok = openai_webhooks:verify_signature(Client, <<"payload">>, Headers).

signed(Payload, Secret, Now) ->
    Timestamp = integer_to_binary(Now),
    Signature = base64:encode(
        crypto:mac(
            hmac,
            sha256,
            Secret,
            [<<"evt_test.">>, Timestamp, <<".">>, Payload]
        )
    ),
    [
        {<<"webhook-id">>, <<"evt_test">>},
        {<<"webhook-timestamp">>, Timestamp},
        {<<"webhook-signature">>, <<"v1,", Signature/binary>>}
    ].

reference(Config) ->
    {ok, Bytes} = file:read_file(
        filename:join(proplists:get_value(data_dir, Config), "reference.json")
    ),
    json:decode(Bytes).

children() ->
    lists:sort([P || {_, P, _, _} <- supervisor:which_children(openai_sup), is_pid(P)]).

with_env(Fun) ->
    Names = ["OPENAI_WEBHOOK_SECRET", "OPENAI_API_KEY", "OPENAI_ADMIN_KEY"],
    Saved = [{Name, os:getenv(Name)} || Name <- Names],
    try
        lists:foreach(
            fun(Name) ->
                true = os:unsetenv(Name)
            end,
            Names
        ),
        Fun()
    after
        lists:foreach(
            fun
                ({Name, false}) ->
                    true = os:unsetenv(Name);
                ({Name, Value}) ->
                    true = os:putenv(Name, Value)
            end,
            Saved
        )
    end.

unset() ->
    true = os:unsetenv("OPENAI_WEBHOOK_SECRET").

env(null) ->
    ok;
env(Value) ->
    true = os:putenv("OPENAI_WEBHOOK_SECRET", unicode:characters_to_list(Value)),
    ok.
