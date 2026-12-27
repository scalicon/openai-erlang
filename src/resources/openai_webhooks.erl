%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_webhooks).

-moduledoc "Project webhook endpoints and local verification/parsing of original signed bytes.".

-export([verify_signature/3, verify_signature/4]).
-export([unwrap/3, unwrap/4]).
-export([list/1, rotate_secret/2]).

-export_type([unwrap_options/0]).
-export_type([headers/0, options/0]).

%% Local only: null/undefined inherit the immutable Client secret. There is no
%% tolerance override here; verify_signature/4 retains its separate contract.
-doc "Per-call settings for the unwrap operation.".
-type unwrap_options() :: #{secret => binary() | null | undefined}.

-export([
    create/2, create/3,
    delete/2, delete/3,
    list/2, list/3,
    retrieve/2, retrieve/3,
    rotate_secret/3, rotate_secret/4,
    test/3, test/4,
    update/3, update/4
]).

-export_type([
    request_options/0,
    create_params/0,
    list_params/0,
    rotate_secret_params/0,
    test_params/0,
    update_params/0
]).

-ifdef(TEST).

-export([verify_at/4]).

-endif.

%% Test-injected clock is seconds, not milliseconds; public verify signatures
%% and timestamp leniency remain unchanged. No I/O or process ownership.
-type verification_clock() :: #{options := options(), now_seconds := integer()}.
-type signature_input() :: #{signature := binary(), timestamp := binary(), webhook_id := binary()}.
-type base64_progress() :: #{
    quartet_position := 0..3, carry := non_neg_integer(), padding_count := non_neg_integer()
}.

-doc "Delivery headers used to verify the signature of the original body bytes.".
-type headers() :: [{binary(), binary()}].
-doc "Per-call settings for webhooks requests, separate from resource parameters.".
-type options() :: #{secret => binary() | null | undefined, tolerance => integer()}.
-type result() :: ok | {error, openai:error()}.

-doc """
Verify with the Client secret and a 300-second replay tolerance. Works after HTTP close.
Equivalent to `verify_signature(Client, Payload, Headers, #{})`.
""".
-spec verify_signature(openai:client(), binary(), headers()) -> result().
verify_signature(Client, Payload, Headers) ->
    verify_signature(Client, Payload, Headers, #{}).

-doc """
Verify exact UTF-8 payload bytes using HMAC-SHA256, without parsing JSON.
secret overrides the Client snapshot. Empty decoded keys are invalid. null/undefined
inherit. tolerance is an integer in seconds, default 300; a negative value rejects
every timestamp. Invalid inputs return invalid_argument; stale/future timestamps
or mismatched signatures return invalid_webhook_signature. Errors contain no inputs.
""".
-spec verify_signature(openai:client(), binary(), headers(), options()) -> result().
verify_signature(Client, Payload, Headers, Options) ->
    verify_at(Client, Payload, Headers, #{
        options => Options, now_seconds => erlang:system_time(second)
    }).

%% Only exported in test builds: deterministic replay-window boundary assertions.
-doc "Verify the original payload against the supplied clock in Unix seconds.".
-spec verify_at(openai:client(), binary(), headers(), verification_clock()) -> result().
verify_at(Client, Payload, Headers, #{options := Options, now_seconds := Now}) ->
    try
        {ok, Inherited} = openai_client:webhook_secret(Client),
        true = is_map(Options),
        true = lists:all(
            fun(Key) ->
                Key =:= secret orelse Key =:= tolerance
            end,
            maps:keys(Options)
        ),
        Secret =
            case maps:get(secret, Options, null) of
                null -> Inherited;
                undefined -> Inherited;
                Given -> Given
            end,
        true = utf8(Secret),
        true = utf8(Payload),
        Tolerance = maps:get(tolerance, Options, 300),
        true = is_integer(Tolerance),
        true = is_list(Headers),
        true = lists:all(fun valid_header/1, Headers),
        Signature = header(<<"webhook-signature">>, Headers),
        Timestamp = header(<<"webhook-timestamp">>, Headers),
        ID = header(<<"webhook-id">>, Headers),
        Seconds = timestamp(Timestamp),
        case Now - Seconds > Tolerance orelse Seconds > Now + Tolerance of
            true ->
                failure(invalid_webhook_signature);
            false ->
                match(
                    Payload,
                    #{signature => Signature, timestamp => Timestamp, webhook_id => ID},
                    Secret
                )
        end
    catch
        throw:invalid_webhook_signature -> failure(invalid_webhook_signature);
        error:_ -> failure(invalid_argument)
    end.

%% Check the signed ID, timestamp and original payload against the supplied signatures.
-spec match(binary(), signature_input(), binary()) -> result().
match(Payload, #{signature := Signature, timestamp := Timestamp, webhook_id := ID}, Secret) ->
    Key =
        case Secret of
            <<"whsec_", Encoded/binary>> -> decode_secret(Encoded);
            _ -> Secret
        end,
    true = byte_size(Key) > 0,
    Expected = base64:encode(
        crypto:mac(hmac, sha256, Key, [ID, <<".">>, Timestamp, <<".">>, Payload])
    ),
    Candidates = string:lexemes(Signature, whitespace()),
    case
        lists:any(
            fun(Candidate) ->
                Value =
                    case Candidate of
                        <<"v1,", Rest/binary>> -> Rest;
                        _ -> Candidate
                    end,
                %% Python compare_digest(str, str) rejects non-ASCII candidates, in order.
                true = lists:all(
                    fun(Byte) ->
                        Byte < 128
                    end,
                    binary_to_list(Value)
                ),
                byte_size(Expected) =:= byte_size(Value) andalso crypto:hash_equals(Expected, Value)
            end,
            Candidates
        )
    of
        true -> ok;
        false -> failure(invalid_webhook_signature)
    end.

%% Decode a prefixed signing secret with permissive base64 padding and reject empty output.
-spec decode_secret(binary()) -> binary().
decode_secret(Encoded) ->
    %% Python b64decode(validate=False) ignores non-alphabet ASCII characters.
    true = lists:all(
        fun(Byte) ->
            Byte < 128
        end,
        binary_to_list(Encoded)
    ),
    decode_secret(Encoded, #{quartet_position => 0, carry => 0, padding_count => 0}, []).

%% Preserve Python's permissive padding: surplus '=' is ignored, completed
%% padding ends decoding, while a partial final quartet still needs padding.
-spec decode_secret(binary(), base64_progress(), [byte()]) -> binary().
decode_secret(<<>>, #{quartet_position := 0, carry := _, padding_count := _}, Acc) ->
    list_to_binary(lists:reverse(Acc));
decode_secret(<<>>, #{quartet_position := _, carry := _, padding_count := _}, _) ->
    error(badarg);
decode_secret(
    <<$=, Rest/binary>>, #{quartet_position := Position, carry := Carry, padding_count := Pads}, Acc
) ->
    case Position >= 2 andalso Position + Pads + 1 >= 4 of
        true ->
            list_to_binary(lists:reverse(Acc));
        false ->
            decode_secret(
                Rest,
                #{quartet_position => Position, carry => Carry, padding_count => Pads + 1},
                Acc
            )
    end;
decode_secret(
    <<Byte, Rest/binary>>,
    #{quartet_position := Position, carry := Carry, padding_count := Pads},
    Acc
) ->
    case base64_digit(Byte) of
        invalid ->
            decode_secret(
                Rest, #{quartet_position => Position, carry => Carry, padding_count => Pads}, Acc
            );
        Value ->
            case Position of
                0 ->
                    decode_secret(
                        Rest, #{quartet_position => 1, carry => Value, padding_count => 0}, Acc
                    );
                1 ->
                    decode_secret(
                        Rest,
                        #{quartet_position => 2, carry => Value band 15, padding_count => 0},
                        [(Carry bsl 2) bor (Value bsr 4) | Acc]
                    );
                2 ->
                    decode_secret(
                        Rest, #{quartet_position => 3, carry => Value band 3, padding_count => 0}, [
                            (Carry bsl 4) bor (Value bsr 2) | Acc
                        ]
                    );
                3 ->
                    decode_secret(Rest, #{quartet_position => 0, carry => 0, padding_count => 0}, [
                        (Carry bsl 6) bor Value | Acc
                    ])
            end
    end.

%% Map an ASCII base64 character to its six-bit value.
-spec base64_digit(byte()) -> 0..63 | invalid.
base64_digit(Byte) when Byte >= $A, Byte =< $Z ->
    Byte - $A;
base64_digit(Byte) when Byte >= $a, Byte =< $z ->
    Byte - $a + 26;
base64_digit(Byte) when Byte >= $0, Byte =< $9 ->
    Byte - $0 + 52;
base64_digit($+) ->
    62;
base64_digit($/) ->
    63;
base64_digit(_) ->
    invalid.

%% Parse the signed timestamp as decimal seconds with Unicode digit support.
-spec timestamp(binary()) -> integer().
timestamp(Value) ->
    %% Python int() excludes the four ASCII separators that str.split() treats as space.
    Trimmed = string:trim(Value, both, whitespace() -- [28, 29, 30, 31]),
    %% Python int() accepts Unicode decimal digits; preserve the original bytes
    %% for signing and normalize only the temporary numeric representation.
    Digits = unicode:characters_to_binary([
        decimal(Byte)
     || Byte <- unicode:characters_to_list(Trimmed)
    ]),
    case re:run(Digits, <<"^[+-]?[0-9](?:_?[0-9])*$">>, [{capture, none}]) of
        match -> binary_to_integer(binary:replace(Digits, <<"_">>, <<>>, [global]));
        nomatch -> throw(invalid_webhook_signature)
    end.

%% Convert a Unicode decimal digit to its ASCII equivalent for integer parsing.
-spec decimal(char()) -> char().
decimal(Byte) when Byte < 128 ->
    Byte;
decimal(Byte) ->
    case decimal_digit(Byte) of
        true -> $0 + decimal_offset(Byte - 1, 0) rem 10;
        false -> Byte
    end.

%% Unicode Nd blocks contain one or more contiguous runs of ten digits.
-spec decimal_offset(char(), non_neg_integer()) -> non_neg_integer().
decimal_offset(Byte, Acc) ->
    case decimal_digit(Byte) of
        true -> decimal_offset(Byte - 1, Acc + 1);
        false -> Acc
    end.

%% Recognize Unicode decimal digits independently of the current locale.
-spec decimal_digit(char()) -> boolean().
decimal_digit(Byte) ->
    re:run(<<Byte/utf8>>, <<"^\\p{Nd}$">>, [unicode, {capture, none}]) =:= match.

%% List separators accepted when splitting signature values.
-spec whitespace() -> nonempty_list(1..16#10ffff).
whitespace() ->
    [
        9,
        10,
        11,
        12,
        13,
        28,
        29,
        30,
        31,
        32,
        133,
        160,
        5760,
        8192,
        8193,
        8194,
        8195,
        8196,
        8197,
        8198,
        8199,
        8200,
        8201,
        8202,
        8232,
        8233,
        8239,
        8287,
        12288
    ].

%% Require UTF-8 binaries for both parts of a header pair.
-spec valid_header(term()) -> boolean().
valid_header({Name, Value}) ->
    utf8(Name) andalso utf8(Value);
valid_header(_) ->
    false.

%% Find the first matching header without regard to name casing.
-spec header(binary(), headers()) -> binary().
header(Name, [{Key, Value} | Rest]) ->
    case string:lowercase(Key) of
        Name -> Value;
        _ -> header(Name, Rest)
    end;
header(_, []) ->
    error(badarg).

%% Reject malformed or incomplete UTF-8 header bytes.
-spec utf8(term()) -> boolean().
utf8(Value) when is_binary(Value) ->
    unicode:characters_to_binary(Value) =:= Value;
utf8(_) ->
    false.

%% Return a verification error without exposing secret material.
-spec failure(invalid_argument | invalid_webhook_signature) -> {error, openai:error()}.
failure(Kind) ->
    {error, #{kind => Kind, message => <<"Webhook verification failed">>}}.

-doc "Per-call overrides for the request pipeline.".
-type request_options() :: openai_request:resource_options().

%% Wire enum values: ["batch.completed", "batch.failed", "batch.expired", "batch.cancelled", "response.completed", "response.failed", "response.cancelled", "response.incomplete", "eval.run.succeeded", "eval.run.failed", "eval.run.canceled", "fine_tuning.job.succeeded", "fine_tuning.job.failed", "fine_tuning.job.cancelled", "realtime.call.incoming", "video.completed", "video.failed", "agent.environment.ready", "agent.environment.failed", "agent.environment.suspended", "agent.environment.expired", "agent.session.created", "agent.session.action_required", "agent.session.in_progress", "agent.session.idle", "agent.session.failed", "safety.alert.created"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: event_types, name, url.
-doc """
Request fields for the create operation, separate from transport settings. Supported keys
include `event_types`, `name`, `url`.
""".
-type create_params() :: #{
    event_types => [binary()] | omit | undefined,
    name => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the list operation, separate from transport settings. Supported keys include
`limit`.
""".
-type list_params() :: #{
    'after' => binary() | null | omit | undefined,
    limit => integer() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Required across atom/binary spellings: none.
-doc """
Request fields for the rotate secret operation, separate from transport settings. Supported
keys include `keep_old_secret_active_for_24_hours`.
""".
-type rotate_secret_params() :: #{
    keep_old_secret_active_for_24_hours => boolean() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["batch.completed", "batch.failed", "batch.expired", "batch.cancelled", "response.completed", "response.failed", "response.cancelled", "response.incomplete", "eval.run.succeeded", "eval.run.failed", "eval.run.canceled", "fine_tuning.job.succeeded", "fine_tuning.job.failed", "fine_tuning.job.cancelled", "realtime.call.incoming", "video.completed", "video.failed", "agent.environment.ready", "agent.environment.failed", "agent.environment.suspended", "agent.environment.expired", "agent.session.created", "agent.session.action_required", "agent.session.in_progress", "agent.session.idle", "agent.session.failed", "safety.alert.created"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: event_type.
-doc """
Request fields for the test operation, separate from transport settings. Supported keys include
`event_type`.
""".
-type test_params() :: #{
    event_type => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.
%% Wire enum values: ["batch.completed", "batch.failed", "batch.expired", "batch.cancelled", "response.completed", "response.failed", "response.cancelled", "response.incomplete", "eval.run.succeeded", "eval.run.failed", "eval.run.canceled", "fine_tuning.job.succeeded", "fine_tuning.job.failed", "fine_tuning.job.cancelled", "realtime.call.incoming", "video.completed", "video.failed", "agent.environment.ready", "agent.environment.failed", "agent.environment.suspended", "agent.environment.expired", "agent.session.created", "agent.session.action_required", "agent.session.in_progress", "agent.session.idle", "agent.session.failed", "safety.alert.created"]. Erlang specs express JSON strings as binary().
%% Required across atom/binary spellings: none.
-doc """
Request fields for the update operation, separate from transport settings. Supported keys
include `event_types`, `name`, `url`.
""".
-type update_params() :: #{
    event_types => [binary()] | omit | undefined,
    name => binary() | omit | undefined,
    url => binary() | omit | undefined,
    binary() => openai_request:named_value()
}.

-doc "Equivalent to `create(Client, Params, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(Client, Params) ->
    create(Client, Params, #{}).

-doc """
`POST /webhook_endpoints`. Use bearer authentication and supply `event_types`, `name`, `url`.
In Body mode, close the handle after use.
""".
-spec create(openai:client(), create_params(), request_options()) -> openai:result().
create(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/webhook_endpoints">>],
            keys => [event_types, name, url],
            required => [event_types, name, url],
            schema => <<"openai.types.webhooks.webhook_create_params:WebhookCreateParams">>,
            mode => webhooks_create,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `delete(Client, WebhookEndpointId, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(Client, WebhookEndpointId) ->
    delete(Client, WebhookEndpointId, #{}).

-doc """
`DELETE /webhook_endpoints/{webhook_endpoint_id}`. Use bearer authentication. In Body mode,
close the handle after use.
""".
-spec delete(openai:client(), binary(), request_options()) -> openai:result().
delete(Client, WebhookEndpointId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => delete,
            path => [<<"/webhook_endpoints/">>, #{id => WebhookEndpointId}],
            keys => [],
            required => [],
            schema => raw,
            mode => webhooks_delete,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-doc "Equivalent to `list(Client, Params, #{})`.".
-spec list(openai:client(), list_params()) -> openai_page:result().
list(Client, Params) ->
    list(Client, Params, #{}).

-doc """
`GET /webhook_endpoints`. Use bearer authentication. Fetch one page without prefetching
subsequent pages. In Body mode, close the handle after use.
""".
-spec list(openai:client(), list_params(), request_options()) -> openai_page:result().
list(Client, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/webhook_endpoints">>],
            keys => ['after', limit],
            required => [],
            schema => <<"openai.types.webhooks.webhook_list_params:WebhookListParams">>,
            mode => webhooks_list,
            page_kind => cursor,
            beta => false,
            query_keys => ['after', limit],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `retrieve(Client, WebhookEndpointId, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(Client, WebhookEndpointId) ->
    retrieve(Client, WebhookEndpointId, #{}).

-doc """
`GET /webhook_endpoints/{webhook_endpoint_id}`. Use bearer authentication. In Body mode, close
the handle after use.
""".
-spec retrieve(openai:client(), binary(), request_options()) -> openai:result().
retrieve(Client, WebhookEndpointId, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => get,
            path => [<<"/webhook_endpoints/">>, #{id => WebhookEndpointId}],
            keys => [],
            required => [],
            schema => raw,
            mode => webhooks_retrieve,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        #{},
        Options
    ).

-doc "Equivalent to `rotate_secret(Client, WebhookEndpointId, Params, #{})`.".
-spec rotate_secret(openai:client(), binary(), rotate_secret_params()) -> openai:result().
rotate_secret(Client, WebhookEndpointId, Params) ->
    rotate_secret(Client, WebhookEndpointId, Params, #{}).

-doc """
`POST /webhook_endpoints/{webhook_endpoint_id}/rotate_secret`. Use bearer authentication. In
Body mode, close the handle after use.
""".
-spec rotate_secret(openai:client(), binary(), rotate_secret_params(), request_options()) ->
    openai:result().
rotate_secret(Client, WebhookEndpointId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/webhook_endpoints/">>, #{id => WebhookEndpointId}, <<"/rotate_secret">>],
            keys => [keep_old_secret_active_for_24_hours],
            required => [],
            schema =>
                <<"openai.types.webhooks.webhook_rotate_secret_params:WebhookRotateSecretParams">>,
            mode => webhooks_rotate_secret,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `test(Client, WebhookEndpointId, Params, #{})`.".
-spec test(openai:client(), binary(), test_params()) -> openai:result().
test(Client, WebhookEndpointId, Params) ->
    test(Client, WebhookEndpointId, Params, #{}).

-doc """
`POST /webhook_endpoints/{webhook_endpoint_id}/test`. Use bearer authentication and supply
`event_type`. In Body mode, close the handle after use.
""".
-spec test(openai:client(), binary(), test_params(), request_options()) -> openai:result().
test(Client, WebhookEndpointId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/webhook_endpoints/">>, #{id => WebhookEndpointId}, <<"/test">>],
            keys => [event_type],
            required => [event_type],
            schema => <<"openai.types.webhooks.webhook_test_params:WebhookTestParams">>,
            mode => webhooks_test,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc "Equivalent to `update(Client, WebhookEndpointId, Params, #{})`.".
-spec update(openai:client(), binary(), update_params()) -> openai:result().
update(Client, WebhookEndpointId, Params) ->
    update(Client, WebhookEndpointId, Params, #{}).

-doc """
`POST /webhook_endpoints/{webhook_endpoint_id}`. Use bearer authentication. In Body mode, close
the handle after use.
""".
-spec update(openai:client(), binary(), update_params(), request_options()) -> openai:result().
update(Client, WebhookEndpointId, Params, Options) ->
    openai_request:resource_call(
        Client,
        #{
            method => post,
            path => [<<"/webhook_endpoints/">>, #{id => WebhookEndpointId}],
            keys => [event_types, name, url],
            required => [],
            schema => <<"openai.types.webhooks.webhook_update_params:WebhookUpdateParams">>,
            mode => webhooks_update,
            page_kind => none,
            beta => false,
            query_keys => [],
            encoding => json
        },
        Params,
        Options
    ).

-doc """
Verify original signed bytes, then return an immutable event Response. No HTTP or owned handle.
Equivalent to `unwrap(Client, Payload, Headers, #{})`.
""".
-spec unwrap(openai:client(), binary(), headers()) ->
    {ok, openai_response:response()} | {error, openai:error()}.
unwrap(Client, Payload, Headers) ->
    unwrap(Client, Payload, Headers, #{}).

-doc "Signature errors precede JSON parsing. Signed malformed JSON returns invalid_response. No tolerance option.".
-spec unwrap(openai:client(), binary(), headers(), unwrap_options()) ->
    {ok, openai_response:response()} | {error, openai:error()}.
unwrap(Client, Payload, Headers, Options) when is_map(Options) ->
    case maps:keys(maps:without([secret], Options)) of
        [] ->
            case verify_signature(Client, Payload, Headers, Options) of
                ok ->
                    openai_response:from_decoded(Payload, Payload, webhook_event, #{
                        status => undefined, headers => [], request_id => undefined
                    });
                Error ->
                    Error
            end;
        _ ->
            failure(invalid_argument)
    end;
unwrap(_, _, _, _) ->
    failure(invalid_argument).

-doc """
List the first endpoint Page with omitted server pagination defaults; no prefetch. Equivalent
to `list(Client, #{})`.
""".
-spec list(openai:client()) -> openai_page:result().
list(Client) ->
    list(Client, #{}).

-doc """
Rotate an owned endpoint secret with omitted server defaults (old secret invalidated
immediately). Equivalent to `rotate_secret(Client, EndpointId, #{})`.
""".
-spec rotate_secret(openai:client(), binary()) -> openai:result().
rotate_secret(Client, EndpointId) ->
    rotate_secret(Client, EndpointId, #{}).
