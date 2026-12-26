%% Copyright (c) 2026 SCALICON INC.
%% SPDX-License-Identifier: Apache-2.0

-module(openai_files).

-moduledoc "Files resources and in-caller processing wait over existing upload/HTTP/Page/Body mechanisms.".

-export([
    create/2, create/3,
    retrieve/2, retrieve/3,
    delete/2, delete/3,
    list/2, list/3,
    content/2, content/3,
    retrieve_content/2, retrieve_content/3,
    wait_for_processing/2, wait_for_processing/3
]).

-export_type([create_params/0, options/0, poll_options/0]).

-export([prepare_create/2]).

%% Existing-object operation: ID escaping remains in existing/4, headers are
%% defaults only; request options keep their later override/omission precedence.
-type existing_endpoint() :: #{
    method := get | delete,
    response_mode := openai_response:mode(),
    suffix := binary(),
    headers := openai_request:headers()
}.
%% Monotonic milliseconds and a monitor owned by wait_for_processing's finally.
%% No deadline is added to each HTTP request; the reference checking order is kept.
-type processing_wait() :: #{
    started_at_ms := integer(),
    poll_interval_ms := non_neg_integer(),
    max_wait_ms := non_neg_integer(),
    coordinator_monitor := reference()
}.

-doc "Request fields for the create operation, separate from transport settings.".
-type create_params() :: #{
    atom() | binary() =>
        openai_upload:part() | openai_request:json_value() | map() | omit | undefined
}.
-doc """
Request overrides including response mode, timeouts and extra headers. Omitted settings inherit
client defaults where applicable.
""".
-type options() :: openai_request:resource_options().
-doc "Polling cadence and timeout settings for a resource workflow.".
-type poll_options() :: #{poll_interval_ms => non_neg_integer(), max_wait_ms => non_neg_integer()}.

-doc "Equivalent to `create(C, P, #{})`.".
-spec create(openai:client(), create_params()) -> openai:result().
create(C, P) ->
    create(C, P, #{}).

-doc "Required file/purpose; optional expires_after. File is a finite source/part descriptor, not a filename string.".
-spec create(openai:client(), create_params(), options()) -> openai:result().
create(C, P, Options) ->
    case prepare_create(P, Options) of
        {ok, Request, Effective} -> openai:request(C, Request, Effective);
        Error -> Error
    end.

%% The bulk helper starts these same prepared uploads with the existing async
%% HTTP driver, retaining its request ref for cancellation/cleanup confirmation.
-doc false.
-spec prepare_create(create_params(), options()) ->
    {ok, openai:request(), openai:request_options()} | {error, openai:error()}.
prepare_create(P, Options) ->
    try
        {ok, #{<<"file">> := File, <<"purpose">> := _} = Params} = openai_request:resource_params(
            P, [file, purpose, expires_after]
        ),
        Data = maps:map(
            fun(K, V) ->
                case {K, V} of
                    {<<"expires_after">>, M} when is_map(M) -> canonical(M);
                    _ -> V
                end
            end,
            maps:remove(<<"file">>, Params)
        ),
        Files =
            case File of
                Absent when Absent =:= omit; Absent =:= undefined -> [];
                _ -> [{<<"file">>, File}]
            end,
        case openai_request:resource_options(Data, Options, file_object) of
            {ok, O} ->
                {ok,
                    #{
                        method => post,
                        path => <<"/files">>,
                        json => maps:get(json, O),
                        query => maps:get(query, O),
                        files => Files,
                        headers => [
                            {<<"Content-Type">>, <<"multipart/form-data">>} | maps:get(headers, O)
                        ]
                    },
                    (maps:without([json, query, headers], O))#{security => #{bearer_auth => true}}};
            Error ->
                Error
        end
    catch
        _:_ -> invalid()
    end.

-doc "Equivalent to `retrieve(C, ID, #{})`.".
-spec retrieve(openai:client(), binary()) -> openai:result().
retrieve(C, ID) ->
    retrieve(C, ID, #{}).

-doc "Fetch file metadata by ID using the requested response representation.".
-spec retrieve(openai:client(), binary(), options()) -> openai:result().
retrieve(C, ID, O) ->
    existing(
        C, ID, #{method => get, response_mode => file_object, suffix => <<>>, headers => []}, O
    ).

-doc "Equivalent to `delete(C, ID, #{})`.".
-spec delete(openai:client(), binary()) -> openai:result().
delete(C, ID) ->
    delete(C, ID, #{}).

-doc "Delete an explicitly selected file; parsed result is FileDeleted.".
-spec delete(openai:client(), binary(), options()) -> openai:result().
delete(C, ID, O) ->
    existing(
        C, ID, #{method => delete, response_mode => file_deleted, suffix => <<>>, headers => []}, O
    ).

-doc "Equivalent to `list(C, P, #{})`.".
-spec list(openai:client(), map()) -> openai_page:result().
list(C, P) ->
    list(C, P, #{}).

-doc "CursorPage<FileObject>; optional after/limit/order/purpose, no eager continuation.".
-spec list(openai:client(), map(), options()) -> openai_page:result().
list(C, P, O) ->
    openai_page:resource_request(
        C,
        #{
            path => <<"/files">>,
            item_mode => file_object,
            allowed_query_params => [
                'after', limit, order, purpose
            ]
        },
        P,
        O
    ).

-doc "Equivalent to `content(C, ID, #{})`.".
-spec content(openai:client(), binary()) -> openai:result().
content(C, ID) ->
    content(C, ID, #{}).

-doc "Decoded binary bytes by default. Raw retains original entity bytes; Body exposes incremental decoding and helpers.".
-spec content(openai:client(), binary(), options()) -> openai:result().
content(C, ID, O) ->
    existing(
        C,
        ID,
        #{
            method => get,
            response_mode => binary,
            suffix => <<"/content">>,
            headers => [{<<"Accept">>, <<"application/binary">>}]
        },
        O
    ).

-doc "Equivalent to `retrieve_content(C, ID, #{})`.".
-spec retrieve_content(openai:client(), binary()) -> openai:result().
retrieve_content(C, ID) ->
    retrieve_content(C, ID, #{}).

-doc "Deprecated reference text contract: decoded UTF-8 binary, with ordinary Accept defaults.".
-spec retrieve_content(openai:client(), binary(), options()) -> openai:result().
retrieve_content(C, ID, O) ->
    existing(
        C, ID, #{method => get, response_mode => text, suffix => <<"/content">>, headers => []}, O
    ).

%% Escape the file ID and combine the endpoint suffix and headers before dispatch.
-spec existing(openai:client(), binary(), existing_endpoint(), options()) -> openai:result().
existing(
    C, ID, #{method := Method, response_mode := Mode, suffix := Suffix, headers := Headers}, Options
) when is_binary(ID), byte_size(ID) > 0 ->
    case
        {
            openai_request:escape_path_segment(ID),
            openai_request:resource_options(#{}, Options, Mode)
        }
    of
        {{ok, Segment}, {ok, O}} ->
            Public = maps:get(response_mode, O),
            Effective =
                case {Mode, Public} of
                    {binary, binary} -> file_bytes;
                    {binary, {K, binary}} -> {K, file_bytes};
                    _ -> Public
                end,
            openai:request(
                C,
                #{
                    method => Method,
                    path => <<"/files/", Segment/binary, Suffix/binary>>,
                    json => maps:get(json, O),
                    headers => Headers ++ maps:get(headers, O),
                    query => maps:get(query, O)
                },
                (maps:without([json, headers, query], O))#{
                    response_mode := Effective, security => #{bearer_auth => true}
                }
            );
        {{error, _} = Error, _} ->
            Error;
        {_, Error} ->
            Error
    end;
existing(_, _, #{method := _, response_mode := _, suffix := _, headers := _}, _) ->
    invalid().

%% Normalize atom and binary file fields into a single wire map.
-spec canonical(#{atom() | binary() => term()}) -> map().
canonical(M) ->
    maps:fold(
        fun(K, V, A) ->
            Name =
                case K of
                    Atom when is_atom(Atom) -> atom_to_binary(Atom);
                    Bin when is_binary(Bin) -> Bin
                end,
            false = maps:is_key(Name, A),
            case V of
                Absent when Absent =:= omit; Absent =:= undefined -> A;
                _ -> A#{Name => V}
            end
        end,
        #{},
        M
    ).

-doc "Equivalent to `wait_for_processing(C, ID, #{})`.".
-spec wait_for_processing(openai:client(), binary()) -> openai:result().
wait_for_processing(C, ID) ->
    wait_for_processing(C, ID, #{}).

-doc "Polling milliseconds, defaults interval5000/wait1800000; wait is checked after subsequent retrieves, not a hidden HTTP deadline.".
-spec wait_for_processing(openai:client(), binary(), poll_options()) -> openai:result().
wait_for_processing(C, ID, Options) when is_binary(ID), byte_size(ID) > 0, is_map(Options) ->
    try
        true = lists:all(
            fun(K) ->
                lists:member(K, [poll_interval_ms, max_wait_ms])
            end,
            maps:keys(Options)
        ),
        Interval = maps:get(poll_interval_ms, Options, 5000),
        Max = maps:get(max_wait_ms, Options, 1800000),
        true = is_integer(Interval) andalso Interval >= 0,
        true = is_integer(Max) andalso Max >= 0,
        {ok, Coordinator, _, _} = openai_client:http_target(C),
        M = monitor(process, Coordinator),
        try
            Start = erlang:monotonic_time(millisecond),
            poll(C, ID, retrieve(C, ID), #{
                started_at_ms => Start,
                poll_interval_ms => Interval,
                max_wait_ms => Max,
                coordinator_monitor => M
            })
        after
            demonitor(M, [flush])
        end
    catch
        _:_ -> invalid()
    end;
wait_for_processing(_, _, _) ->
    invalid().

%% Propagate retrieval errors and repeat status reads within the original polling budget.
-spec poll(openai:client(), binary(), openai:result(), processing_wait()) -> openai:result().
poll(_, _, {error, _} = Error, #{
    started_at_ms := _, poll_interval_ms := _, max_wait_ms := _, coordinator_monitor := _
}) ->
    Error;
poll(C, ID, {ok, Value}, #{
    started_at_ms := Start,
    poll_interval_ms := Interval,
    max_wait_ms := Max,
    coordinator_monitor := M
}) ->
    case openai_response:to_map(Value) of
        #{<<"status">> := Status} ->
            case lists:member(Status, [<<"processed">>, <<"error">>, <<"deleted">>]) of
                true ->
                    {ok, Value};
                false ->
                    receive
                        {'DOWN', M, process, _, _} ->
                            {error, #{kind => closed, message => <<"Client is closed">>}}
                    after Interval ->
                        Next = retrieve(C, ID),
                        case Next of
                            {error, _} ->
                                Next;
                            _ ->
                                case erlang:monotonic_time(millisecond) - Start > Max of
                                    true ->
                                        {error, #{
                                            kind => timeout,
                                            phase => file_processing,
                                            message => <<"File processing wait expired">>
                                        }};
                                    false ->
                                        poll(C, ID, Next, #{
                                            started_at_ms => Start,
                                            poll_interval_ms => Interval,
                                            max_wait_ms => Max,
                                            coordinator_monitor => M
                                        })
                                end
                        end
                    end
            end;
        _ ->
            {error, #{kind => invalid_response, message => <<"Invalid file processing response">>}}
    end.

%% Reject malformed file parameters or options before dispatch.
-spec invalid() -> {error, #{kind := invalid_argument, message := <<_:272>>}}.
invalid() ->
    {error, #{kind => invalid_argument, message => <<"Invalid file parameters or options">>}}.
